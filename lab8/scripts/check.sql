-- проверка доступного количества
SELECT offer_id, available_quantity
FROM seller_offer
WHERE offer_id IN (5, 7)
ORDER BY offer_id;

-- проверка создан ли заказ
SELECT
    co.order_id,
    co.order_number,
    co.customer,
    co.status AS order_status,
    oi.offer_id,
    oi.quantity,
    oi.status AS order_item_status
FROM customer_order co
JOIN order_item oi ON co.order_id = oi.order_id
WHERE co.order_number LIKE 'LAB8-%'
ORDER BY co.order_number;