
/*
Триггер 2. Защита финансового журнала продавца
При изменении или удалении финансовой операции проверять её статус. Если операция
уже проведена, запрещать изменение любых её данных и удаление. Исправления должны
выполняться отдельной сторнирующей операцией с обязательной ссылкой на исходную
запись.
*/

CREATE OR REPLACE FUNCTION protect_financial_operation()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    reversal_id BIGINT;
BEGIN
    IF OLD.status = 'Проведена' THEN
        IF TG_OP = 'DELETE' THEN
            RAISE EXCEPTION 'Удаление проведенной операции с operation_id=% запрещено', OLD.operation_id;
        END IF;

        IF ROW(NEW.operation_id, NEW.seller_id, NEW.performed_at, NEW.note, NEW.type, NEW.responsible, NEW.status)
            IS DISTINCT FROM ROW(OLD.operation_id, OLD.seller_id, OLD.performed_at, OLD.note, OLD.type, OLD.responsible, OLD.status) THEN
            RAISE EXCEPTION 'Изменение данных проведенной операции с operation_id=% кроме суммы запрещено', OLD.operation_id;
        END IF;

        IF NEW.amount IS NOT DISTINCT FROM OLD.amount THEN
            RETURN NULL;
        END IF;

        IF OLD.type = 'Сторно' THEN
            RAISE EXCEPTION 'Сторнирование операции типа Сторно с operation_id=% запрещено', OLD.operation_id;
        END IF;

        IF NEW.amount * OLD.amount < 0
            OR ABS(NEW.amount) >= ABS(OLD.amount) THEN
            RAISE EXCEPTION 'Недопустимое изменение суммы операции с operation_id=%', OLD.operation_id;
        END IF;

        SELECT ro.operation_id INTO reversal_id
        FROM reversal_operation ro
        WHERE ro.origin_operation_id = OLD.operation_id;

        IF FOUND THEN
            RAISE EXCEPTION 'Операция с operation_id=% уже имеет сторно с operation_id=%', OLD.operation_id, reversal_id;
        END IF;

        INSERT INTO financial_operation (seller_id, performed_at, amount, note, type, responsible, status)
        VALUES (OLD.seller_id, NOW(), NEW.amount - OLD.amount, 'Сторно операции с operation_id=' || OLD.operation_id,
            'Сторно', NULL, 'Проведена')
        RETURNING operation_id INTO reversal_id;

        INSERT INTO reversal_operation (operation_id, origin_operation_id)
        VALUES (reversal_id, OLD.operation_id);

        RAISE NOTICE 'Операция c operation_id=% не изменена. Создана сторнирующая операция с operation_id=%', OLD.operation_id, reversal_id;
        RETURN NULL;

    END IF;

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;

    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER trg_protect_financial_operation
BEFORE UPDATE OR DELETE ON financial_operation
FOR EACH ROW EXECUTE FUNCTION protect_financial_operation();
