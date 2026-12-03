/*
Процедура 2. Рассмотрение спора продавца
Процедура принимает идентификатор спора, идентификатор ответственного
сотрудника, решение и его основание.

Проверяет допустимость рассмотрения и сохраняет
новое решение без удаления предыдущих.

Если решение предусматривает отмену или
изменение финансового удержания, создаёт соответствующую сторнирующую или
компенсирующую операцию.

Повторное применение одного решения не должно создавать
дополнительные начисления. Все изменения выполняются атомарно.
*/

CREATE OR REPLACE PROCEDURE review_seller_dispute(
    p_dispute_id bigint,
    p_employee varchar(100),
    p_decision decision_type_enum,
    p_basis text,
    p_compensation_amount numeric(10, 2),
    OUT p_decision_number bigint
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_seller_id bigint;
    v_dispute_status dispute_status_enum;
    v_operation_id bigint;
    v_amount numeric(10, 2);
    v_last_status decision_status_enum;
    v_returned numeric(12, 2);
    v_extra numeric(12, 2);
    v_new_operation_id bigint;
BEGIN
    -- Проверка входных параметров
    IF p_dispute_id IS NULL OR p_dispute_id <= 0 THEN
        RAISE EXCEPTION 'Идентификатор спора должен быть положительным';
    END IF;

    IF p_employee IS NULL OR TRIM(p_employee) = '' THEN
        RAISE EXCEPTION 'Не указано ФИО сотрудника';
    END IF;

    IF p_decision IS NULL THEN
        RAISE EXCEPTION 'Не указан тип решения';
    END IF;

    IF p_basis IS NULL OR TRIM(p_basis) = '' THEN
        RAISE EXCEPTION 'Не указано основание решения';
    END IF;

    -- Проверка существовавания спора и оспариваемой операции
    SELECT seller_id, status, operation_id INTO v_seller_id, v_dispute_status, v_operation_id
    FROM dispute WHERE dispute_id = p_dispute_id FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Спор % не найден', p_dispute_id;
    END IF;

    SELECT amount INTO v_amount
    FROM financial_operation
    WHERE operation_id = v_operation_id AND seller_id = v_seller_id
        AND status = 'Проведена' AND type IN ('Удержание', 'Штраф') AND amount < 0
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Спор % должен ссылаться на проведённое удержание или штраф этого продавца', p_dispute_id;
    END IF;

    -- Проверка суммы частичной компенсации
    IF p_decision = 'Частичная компенсация' THEN
        IF p_compensation_amount IS NULL THEN
            RAISE EXCEPTION 'Не указана сумма частичной компенсации';
        ELSIF p_compensation_amount <= 0 THEN
            RAISE EXCEPTION 'Сумма частичной компенсации должна быть положительной';
        ELSIF p_compensation_amount >= ABS(v_amount) THEN
            RAISE EXCEPTION 'Компенсация должна быть меньше удержанной суммы %', ABS(v_amount);
        END IF;
    ELSIF p_compensation_amount IS NOT NULL THEN
        RAISE EXCEPTION 'Сумму можно указывать только для частичной компенсации';
    END IF;

    -- Расчет уже возвращенной суммы с учетом сторно
    SELECT COALESCE(SUM(fo.amount), 0) INTO v_returned
    FROM compensation_operation co
    JOIN financial_operation fo ON fo.operation_id = co.operation_id
    JOIN dispute_decision dd ON dd.decision_number = co.decision_number
    JOIN dispute d ON d.dispute_id = dd.dispute_id
    WHERE d.operation_id = v_operation_id
        AND NOT EXISTS (
            SELECT 1 FROM reversal_operation ro WHERE ro.origin_operation_id = co.operation_id
        );

    SELECT v_returned + COALESCE(SUM(fo.amount), 0) INTO v_returned
    FROM reversal_operation ro
    JOIN financial_operation fo ON fo.operation_id = ro.operation_id
    WHERE ro.origin_operation_id = v_operation_id;

    -- Проверка повторного применения решения
    SELECT dd.decision_number INTO p_decision_number
    FROM dispute_decision dd
    WHERE dd.dispute_id = p_dispute_id AND dd.type = p_decision AND dd.basis = p_basis
        AND dd.status = 'Вступило в силу'
        AND dd.decision_number = (
            SELECT MAX(decision_number) FROM dispute_decision WHERE dispute_id = p_dispute_id
        )
        AND (p_decision <> 'Частичная компенсация' OR v_returned = p_compensation_amount);

    IF FOUND THEN
        RAISE NOTICE 'По спору % уже существует такое решение №%. Новых начислений нет', p_dispute_id, p_decision_number;
        RETURN;
    END IF;

    -- Проверка допустимости нового рассмотрения
    SELECT status INTO v_last_status
    FROM dispute_decision WHERE dispute_id = p_dispute_id
    ORDER BY decision_number DESC LIMIT 1;

    IF v_last_status IS NULL AND v_dispute_status = 'Решен' THEN
        RAISE EXCEPTION 'Спор % уже закрыт', p_dispute_id;
    ELSIF v_last_status IS NOT NULL AND v_last_status NOT IN ('Обжаловано', 'Отменено') THEN
        RAISE EXCEPTION 'По спору % уже существует решение со статусом %', p_dispute_id, v_last_status;
    END IF;

    -- Расчет суммы доплаты или отмены компенсации
    IF p_decision = 'В пользу продавца' THEN
        v_extra := ABS(v_amount) - v_returned;
    ELSIF p_decision = 'Частичная компенсация' THEN
        v_extra := p_compensation_amount - v_returned;
    ELSE
        v_extra := -v_returned;
    END IF;

    -- Сохранение нового решения
    INSERT INTO dispute_decision (dispute_id, decided_at, type, basis, author, responsible, status)
    VALUES (p_dispute_id, NOW(), p_decision, p_basis, p_employee, p_employee, 'Вступило в силу')
    RETURNING decision_number INTO p_decision_number;

    -- Сторнирование действующих компенсаций при уменьшении возврата
    IF v_extra < 0 THEN
        UPDATE financial_operation fo SET amount = 0
        WHERE fo.operation_id IN (
            SELECT co.operation_id
            FROM compensation_operation co
            JOIN dispute_decision dd ON dd.decision_number = co.decision_number
            JOIN dispute d ON d.dispute_id = dd.dispute_id
            WHERE d.operation_id = v_operation_id
        )
        AND NOT EXISTS (
            SELECT 1 FROM reversal_operation ro WHERE ro.origin_operation_id = fo.operation_id
        );

        IF p_decision = 'Частичная компенсация' THEN
            v_extra := p_compensation_amount;
        ELSE
            v_extra := 0;
        END IF;
    END IF;

    -- Создание полного сторно удержания или дополнительной компенсации
    IF v_extra > 0 THEN
        IF p_decision = 'В пользу продавца' AND v_returned = 0 THEN

            UPDATE financial_operation SET amount = 0 WHERE operation_id = v_operation_id;

            PERFORM 1 FROM reversal_operation ro
            JOIN financial_operation fo ON fo.operation_id = ro.operation_id
            WHERE ro.origin_operation_id = v_operation_id AND fo.amount = v_extra;

            IF NOT FOUND THEN
                RAISE EXCEPTION 'Не удалось создать сторно на сумму % по операции %', v_extra, v_operation_id;
            END IF;
        ELSE
            INSERT INTO financial_operation (seller_id, performed_at, amount, note, type, responsible, status)
            VALUES (v_seller_id, NOW(), v_extra, 'Компенсация по решению ' || p_decision_number, 'Компенсация', p_employee, 'Проведена')
            RETURNING operation_id INTO v_new_operation_id;

            INSERT INTO compensation_operation (operation_id, decision_number)
            VALUES (v_new_operation_id, p_decision_number);
        END IF;
    END IF;

    -- Завершение рассмотрения спора
    UPDATE dispute SET status = 'Решен', responsible = p_employee WHERE dispute_id = p_dispute_id;
END;
$$;
