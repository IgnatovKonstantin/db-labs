-- Тест 1: изменение подготовленной операции | успешное изменение

BEGIN;

UPDATE financial_operation
SET amount = amount - 100
WHERE operation_id = (
    SELECT operation_id
    FROM financial_operation
    WHERE status = 'Подготовлена'
    ORDER BY operation_id
    LIMIT 1
);

ROLLBACK;

-- Тест 2: удаление подготовленной операции | успешное удаление

BEGIN;

DELETE FROM financial_operation
WHERE operation_id = (
    SELECT operation_id
    FROM financial_operation
    WHERE status = 'Подготовлена'
    ORDER BY operation_id
    LIMIT 1
);

ROLLBACK;

-- Тест 3: проведение подготовленной операции | успешное изменение

BEGIN;

UPDATE financial_operation
SET status = 'Проведена', performed_at = NOW()
WHERE operation_id = (
    SELECT operation_id
    FROM financial_operation
    WHERE status = 'Подготовлена'
    ORDER BY operation_id
    LIMIT 1
);

ROLLBACK;

-- Тест 4: удаление проведенной операции | ошибка

BEGIN;

DELETE FROM financial_operation
WHERE operation_id = (
    SELECT operation_id
    FROM financial_operation
    WHERE status = 'Проведена'
    ORDER BY operation_id
    LIMIT 1
);

ROLLBACK;

-- Тест 5: обновление проведенной операции без изменения значений | изменений нет, сторно не создается

BEGIN;

UPDATE financial_operation
SET amount = amount
WHERE operation_id = (
    SELECT operation_id
    FROM financial_operation
    WHERE status = 'Проведена' AND type = 'Продажа'
    ORDER BY operation_id
    LIMIT 1
);

ROLLBACK;

-- Тест 6: уменьшение суммы операции до нуля | полное сторно
-- для успешного создания сторно операция не должна быть сторнирующей и не должна иметь сторно

BEGIN;

UPDATE financial_operation
SET amount = 0
WHERE operation_id = (
    SELECT fo.operation_id
    FROM financial_operation fo
    WHERE fo.status = 'Проведена' AND fo.type <> 'Сторно' AND fo.amount <> 0
        AND NOT EXISTS (
            SELECT 1
            FROM reversal_operation ro
            WHERE ro.origin_operation_id = fo.operation_id
        )
    ORDER BY fo.operation_id
    LIMIT 1
);

SELECT
    fo.operation_id AS original_id,
    fo.amount AS original_amount,
    rfo.operation_id AS reversal_id,
    rfo.amount AS reversal_amount,
    fo.amount + rfo.amount AS result_amount
FROM reversal_operation ro
JOIN financial_operation fo ON fo.operation_id = ro.origin_operation_id
JOIN financial_operation rfo ON rfo.operation_id = ro.operation_id
ORDER BY ro.operation_id DESC
LIMIT 1;

ROLLBACK;

-- Тест 7: уменьшение суммы проведенной операции по модулю | частичное сторно
-- для успешного создания сторно операция не должна быть сторнирующей и не должна иметь сторно

BEGIN;

UPDATE financial_operation
SET amount = amount * 0.8
WHERE operation_id = (
    SELECT fo.operation_id
    FROM financial_operation fo
    WHERE fo.status = 'Проведена' AND fo.type <> 'Сторно' AND fo.amount <> 0
        AND NOT EXISTS (
            SELECT 1
            FROM reversal_operation ro
            WHERE ro.origin_operation_id = fo.operation_id
        )
    ORDER BY fo.operation_id
    LIMIT 1
);

SELECT
    fo.operation_id AS original_id,
    fo.amount AS original_amount,
    rfo.operation_id AS reversal_id,
    rfo.amount AS reversal_amount,
    fo.amount + rfo.amount AS result_amount
FROM reversal_operation ro
JOIN financial_operation fo ON fo.operation_id = ro.origin_operation_id
JOIN financial_operation rfo ON rfo.operation_id = ro.operation_id
ORDER BY ro.operation_id DESC
LIMIT 1;

ROLLBACK;

-- Тест 8: увеличение суммы проведенной операции | ошибка

BEGIN;

UPDATE financial_operation
SET amount = amount * 1.5
WHERE operation_id = (
    SELECT operation_id
    FROM financial_operation
    WHERE status = 'Проведена' AND type = 'Продажа'
    ORDER BY operation_id
    LIMIT 1
);

ROLLBACK;

-- Тест 9: изменение описания (полей кроме суммы) проведенной операции | ошибка

BEGIN;

UPDATE financial_operation
SET note = 'Измененное описание'
WHERE operation_id = (
    SELECT operation_id
    FROM financial_operation
    WHERE status = 'Проведена'
    ORDER BY operation_id
    LIMIT 1
);

ROLLBACK;

-- Тест 10: повторное сторно одной операции | ошибка при втором UPDATE
-- исходная операция после первого UPDATE остается неизменной, а новое сторно появляется в таблице reversal_operation
-- для успешного создания сторно операция не должна быть сторнирующей и не должна иметь сторно

BEGIN;

UPDATE financial_operation
SET amount = amount * 0.8
WHERE operation_id = (
    SELECT fo.operation_id
    FROM financial_operation fo
    WHERE fo.status = 'Проведена' AND fo.type <> 'Сторно' AND fo.amount <> 0
        AND NOT EXISTS (
            SELECT 1
            FROM reversal_operation ro
            WHERE ro.origin_operation_id = fo.operation_id
        )
    ORDER BY fo.operation_id
    LIMIT 1
);

UPDATE financial_operation
SET amount = amount * 0.6
WHERE operation_id = (
    SELECT origin_operation_id
    FROM reversal_operation
    ORDER BY operation_id DESC
    LIMIT 1
);

ROLLBACK;
