-- Просмотр подходящих предложений для оформления заказа
SELECT so.offer_id, so.scheme, so.available_quantity, op.currency
FROM seller_offer so
JOIN seller s ON s.seller_id = so.seller_id
JOIN product p ON p.product_id = so.product_id
JOIN offer_price op ON op.offer_id = so.offer_id
WHERE so.status = 'Активно' AND s.status = 'Активен' AND p.status = 'Активен'
    AND so.available_quantity >= 1
    AND op.starts_at <= NOW() AND (op.ends_at IS NULL OR NOW() < op.ends_at)
    AND EXISTS (
        SELECT 1 FROM seller_contract sc
        WHERE sc.seller_id = so.seller_id AND sc.status = 'Действует'
            AND sc.starts_at <= NOW() AND (sc.ends_at IS NULL OR NOW() < sc.ends_at)
    )
ORDER BY so.scheme, so.offer_id;

-- Тест 1 Успешное оформление заказа
BEGIN;

CALL register_customer_order('Комаров Тимофей Ильич', ARRAY[16, 11, 10]::bigint[], ARRAY[10, 2, 3]::int[], NULL);

SELECT * FROM customer_order WHERE order_id = 201;
SELECT * FROM order_item WHERE order_id = 201;
SELECT * FROM payment WHERE order_id = 201;

SELECT * FROM seller_assignment
WHERE item_id IN (SELECT item_id FROM order_item WHERE order_id = 201);

ROLLBACK;


-- Тест 2 Граничное значение остатка

BEGIN;

UPDATE seller_offer SET available_quantity = 5 WHERE offer_id = 12;

CALL register_customer_order('Иванов Иван Иванович', ARRAY[12]::bigint[], ARRAY[5]::int[], NULL);

SELECT offer_id, available_quantity FROM seller_offer WHERE offer_id = 12;

ROLLBACK;


-- Тест 3 Недостаточное количество и полный откат

BEGIN;

UPDATE seller_offer SET available_quantity = 5 WHERE offer_id = 18;

CALL register_customer_order('Петров Петр Петрович', ARRAY[18, 18]::bigint[], ARRAY[3, 3]::int[], NULL);

ROLLBACK;

SELECT offer_id, available_quantity FROM seller_offer WHERE offer_id = 18;
SELECT COUNT(*) FROM customer_order WHERE customer = 'Петров Петр Петровича';


-- Тест 4. Пустое ФИО покупателя
CALL register_customer_order('', ARRAY[16]::bigint[], ARRAY[1]::int[], NULL);


-- Тест 5. Разное число предложений и количеств
CALL register_customer_order('Тест', ARRAY[16, 11]::bigint[], ARRAY[1]::int[], NULL);


-- Тест 6. Некорректное количество товара
CALL register_customer_order('Тест', ARRAY[16]::bigint[], ARRAY[-1]::int[], NULL);


-- Тест 7. Несуществующее предложение
CALL register_customer_order('Тест', ARRAY[999999]::bigint[], ARRAY[1]::int[], NULL);


-- Тест 8. Пустой список предложений
CALL register_customer_order('Тест', ARRAY[]::bigint[], ARRAY[]::int[], NULL);