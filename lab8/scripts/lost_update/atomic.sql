CREATE OR REPLACE PROCEDURE reserve_order_atomic(
    IN p_order_number varchar(30),
    IN p_customer varchar(200)
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_available int;
    v_order_id bigint;
BEGIN
    UPDATE seller_offer
    SET available_quantity = available_quantity - 1
    WHERE offer_id = 5 AND status = 'Активно' AND available_quantity >= 1
    RETURNING available_quantity INTO v_available;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Недостаточно товара для резервирования';
    END IF;

    RAISE NOTICE 'Остаток после резервирования: %', v_available;

    INSERT INTO customer_order (order_number, ordered_at, customer, status)
    VALUES (p_order_number, NOW(), p_customer, 'Оформлен')
    RETURNING order_id INTO v_order_id;

    INSERT INTO order_item (order_id, offer_id, item_number, quantity, actual_price, discount_percent, status)
    VALUES (v_order_id, 5, 1, 1, 5300.00, 0, 'Резерв');

    RAISE NOTICE 'Заказ успешно создан: order_id=%, order_number=%', v_order_id, p_order_number;
END;
$$;