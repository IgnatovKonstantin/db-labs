-- Проверка выбранных споров
SELECT d.dispute_id, d.status, fo.operation_id, fo.type, fo.amount
FROM dispute d
JOIN financial_operation fo ON fo.operation_id = d.operation_id
WHERE d.dispute_id IN (2, 4, 29, 30, 31)
ORDER BY d.dispute_id;


-- Тест 1. В пользу площадки -> В пользу продавца
-- Полное сторно штрафа и повторное применение решения
BEGIN;

CALL review_seller_dispute(4, 'Иванов Иван Иванович', 'В пользу площадки', 'Штраф обоснован', NULL, NULL);
UPDATE dispute_decision SET status = 'Обжаловано' WHERE dispute_id = 4 AND status = 'Вступило в силу';
CALL review_seller_dispute(4, 'Петров Петр Петрович', 'В пользу продавца', 'Штраф отменен', NULL, NULL);
CALL review_seller_dispute(4, 'Петров Петр Петрович', 'В пользу продавца', 'Штраф отменен', NULL, NULL);

SELECT decision_number, type, status FROM dispute_decision
WHERE dispute_id = 4 ORDER BY decision_number;

SELECT fo.operation_id, fo.amount AS original_amount,
    ro.operation_id AS reversal_id, rf.amount AS reversal_amount
FROM financial_operation fo
LEFT JOIN reversal_operation ro ON ro.origin_operation_id = fo.operation_id
LEFT JOIN financial_operation rf ON rf.operation_id = ro.operation_id
WHERE fo.operation_id = 790;

ROLLBACK;


-- Тест 2. Несколько пересмотров частичной компенсации
-- 400 -> 600 -> 300 -> В пользу площадки
BEGIN;

CALL review_seller_dispute(31, 'Иванов Иван Иванович', 'Частичная компенсация', 'Первоначальная проверка удержания', 400, NULL);
UPDATE dispute_decision SET status = 'Обжаловано' WHERE dispute_id = 31 AND status = 'Вступило в силу';
CALL review_seller_dispute(31, 'Петров Петр Петрович', 'Частичная компенсация', 'Уточнен размер удержания', 600, NULL);
UPDATE dispute_decision SET status = 'Обжаловано' WHERE dispute_id = 31 AND status = 'Вступило в силу';
CALL review_seller_dispute(31, 'Сидоров Алексей Иванович', 'Частичная компенсация', 'Перерасчет удержания', 300, NULL);
UPDATE dispute_decision SET status = 'Обжаловано' WHERE dispute_id = 31 AND status = 'Вступило в силу';
CALL review_seller_dispute(31, 'Иванов Иван Иванович', 'В пользу площадки', 'Удержание подтверждено повторной проверкой', NULL, NULL);
CALL review_seller_dispute(31, 'Иванов Иван Иванович', 'В пользу площадки', 'Удержание подтверждено повторной проверкой', NULL, NULL);

SELECT decision_number, type, status FROM dispute_decision
WHERE dispute_id = 31 ORDER BY decision_number;

SELECT operation_id, type, amount FROM financial_operation
WHERE performed_at = NOW() ORDER BY operation_id;

ROLLBACK;


-- Тест 3. Частичная компенсация -> В пользу продавца
-- Доплата до полного возврата без сторно удержания
BEGIN;

CALL review_seller_dispute(30, 'Иванов Иван Иванович', 'Частичная компенсация', 'Часть удержания признана ошибочной', 400, NULL);
UPDATE dispute_decision SET status = 'Обжаловано' WHERE dispute_id = 30 AND status = 'Вступило в силу';
CALL review_seller_dispute(30, 'Петров Петр Петрович', 'В пользу продавца', 'Удержание признано ошибочным полностью', NULL, NULL);

SELECT decision_number, type, status FROM dispute_decision
WHERE dispute_id = 30 ORDER BY decision_number;

SELECT operation_id, type, amount FROM financial_operation
WHERE performed_at = NOW() ORDER BY operation_id;

ROLLBACK;


-- Тест 4. Пустое ФИО сотрудника
CALL review_seller_dispute(29, '', 'В пользу площадки', 'Проверка', NULL, NULL);


-- Тест 5. Несуществующий спор
CALL review_seller_dispute(999999999, 'Иванов Иван Иванович', 'В пользу площадки', 'Проверка', NULL, NULL);


-- Тест 6. Недопустимая сумма частичной компенсации
CALL review_seller_dispute(29, 'Иванов Иван Иванович', 'Частичная компенсация', 'Проверка', 990, NULL);


-- Тест 7. Новое решение без обжалования предыдущего
CALL review_seller_dispute(2, 'Иванов Иван Иванович', 'В пользу продавца', 'Повторное рассмотрение', NULL, NULL);
