CREATE OR REPLACE PROCEDURE reserve_order_for_update(
    IN p_order_number varchar(30),
    IN p_customer varchar(200),
    IN p_offer_id bigint DEFAULT 5
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_available int;
    v_order_id bigint;
    v_price numeric(10,2);
BEGIN
    SELECT available_quantity INTO v_available
    FROM seller_offer
    WHERE offer_id = p_offer_id AND status = 'Активно'
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Предложение недоступно';
    END IF;

    RAISE NOTICE 'Прочитанный остаток: %', v_available;

    IF v_available < 1 THEN
        RAISE EXCEPTION 'Недостаточно товара для резервирования';
    END IF;

    SELECT price_value INTO v_price
    FROM offer_price
    WHERE offer_id = p_offer_id AND starts_at <= NOW()
        AND (ends_at IS NULL OR ends_at > NOW())
    ORDER BY starts_at DESC
    LIMIT 1;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Действующая цена не найдена';
    END IF;

    UPDATE seller_offer
    SET available_quantity = v_available - 1
    WHERE offer_id = p_offer_id;

    INSERT INTO customer_order (order_number, ordered_at, customer, status)
    VALUES (p_order_number, NOW(), p_customer, 'Оформлен')
    RETURNING order_id INTO v_order_id;

    INSERT INTO order_item (order_id, offer_id, item_number, quantity, actual_price, discount_percent, status)
    VALUES (v_order_id, p_offer_id, 1, 1, v_price, 0, 'Резерв');

    RAISE NOTICE 'Заказ успешно создан: order_id=%, offer_id=%', v_order_id, p_offer_id;
END;
$$;