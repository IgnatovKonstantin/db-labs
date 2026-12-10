CREATE OR REPLACE PROCEDURE reserve_order_naive(
    IN p_order_number varchar(30),
    IN p_customer varchar(200)
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_available int;
    v_order_id bigint;
BEGIN
    SELECT available_quantity INTO v_available
    FROM seller_offer
    WHERE offer_id = 5 AND status = 'Активно';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Предложение недоступно';
    END IF;

    RAISE NOTICE 'Прочитанный остаток: %', v_available;

    IF v_available < 1 THEN
        RAISE EXCEPTION 'Недостаточно товара для резервирования';
    END IF;

    UPDATE seller_offer
    SET available_quantity = v_available - 1
    WHERE offer_id = 5;

    INSERT INTO customer_order (order_number, ordered_at, customer, status)
    VALUES (p_order_number, NOW(), p_customer, 'Оформлен')
    RETURNING order_id INTO v_order_id;

    INSERT INTO order_item (order_id, offer_id, item_number, quantity, actual_price, discount_percent, status)
    VALUES (v_order_id, 5, 1, 1, 5300.00, 0, 'Резерв');

    RAISE NOTICE 'Заказ успешно создан: order_id=%, order_number=%', v_order_id, p_order_number;
END;
$$;