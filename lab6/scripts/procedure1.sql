/*
Процедура 1. Оформление заказа покупателя
Процедура принимает идентификатор покупателя и список предложений с
количеством товаров.

Для каждой позиции определяет действующую цену, скидку и схему
исполнения. При складской схеме резервирует товары из доступных партий, при схеме
продавца создаёт поручение с установленным сроком передачи.

Если хотя бы одну позицию невозможно исполнить, оформление заказа отменяется полностью.
Все изменения выполняются атомарно.
*/

CREATE OR REPLACE PROCEDURE register_customer_order(
    IN p_customer varchar(200),
    IN p_offer_ids bigint[],
    IN p_quantities int[],
    OUT p_order_id bigint
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_seller_id bigint;
    v_scheme scheme_type_enum;
    v_price numeric(10, 2);
    v_currency varchar(3);
    v_discount numeric(5, 2);
    v_item_id bigint;
    v_total numeric(12, 2) := 0;
BEGIN
    IF p_customer IS NULL OR TRIM(p_customer) = '' THEN
        RAISE EXCEPTION 'Не указано ФИО покупателя';
    END IF;

    IF p_offer_ids IS NULL OR CARDINALITY(p_offer_ids) = 0 THEN
        RAISE EXCEPTION 'Список предложений не должен быть пустым';
    END IF;

    IF p_quantities IS NULL OR CARDINALITY(p_quantities) = 0 THEN
        RAISE EXCEPTION 'Список количеств не должен быть пустым';
    END IF;

    IF CARDINALITY(p_offer_ids) <> CARDINALITY(p_quantities) THEN
        RAISE EXCEPTION 'Число предложений и количеств не совпадает';
    END IF;

    FOR i IN 1..CARDINALITY(p_offer_ids) LOOP
        IF p_offer_ids[i] IS NULL OR p_offer_ids[i] <= 0 THEN
            RAISE EXCEPTION 'Некорректный offer_id в позиции №%', i;
        END IF;

        IF p_quantities[i] IS NULL OR p_quantities[i] <= 0 THEN
            RAISE EXCEPTION 'Некорректное количество товара в позиции №%', i;
        END IF;
    END LOOP;

    INSERT INTO customer_order (order_number, ordered_at, customer, status)
    VALUES ('ORD-' || LEFT(gen_random_uuid()::text, 26), NOW(), p_customer, 'Оформлен')
    RETURNING order_id INTO p_order_id;

    FOR i IN 1..CARDINALITY(p_offer_ids) LOOP
        SELECT so.seller_id INTO v_seller_id
        FROM seller_offer so
        JOIN seller s ON s.seller_id = so.seller_id
        JOIN product p ON p.product_id = so.product_id
        WHERE so.offer_id = p_offer_ids[i] AND so.status = 'Активно'
            AND s.status = 'Активен' AND p.status = 'Активен';

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Предложение % отсутствует либо предложение, продавец или товар неактивны', p_offer_ids[i];
        END IF;


        PERFORM 1 FROM seller_contract sc
        WHERE sc.seller_id = v_seller_id AND sc.status = 'Действует'
            AND sc.starts_at <= NOW() AND (sc.ends_at IS NULL OR NOW() < sc.ends_at);

        IF NOT FOUND THEN
            RAISE EXCEPTION 'У продавца предложения с offer_id=% нет действующего договора', p_offer_ids[i];
        END IF;


        SELECT op.price_value, op.currency INTO v_price, v_currency
        FROM offer_price op
        WHERE op.offer_id = p_offer_ids[i] AND op.starts_at <= NOW()
            AND (op.ends_at IS NULL OR NOW() < op.ends_at);

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Для предложения с offer_id=% нет действующей цены', p_offer_ids[i];
        END IF;


        SELECT COALESCE(MAX(pr.discount_percent), 0) INTO v_discount
        FROM promotion_participation pp
        JOIN promotion pr ON pr.promotion_id = pp.promotion_id
        WHERE pp.offer_id = p_offer_ids[i] AND pr.type = 'Скидка на товар'
            AND pr.status = 'Активна'
            AND pr.starts_at <= NOW() AND NOW() < pr.ends_at
            AND pp.starts_at <= NOW() AND (pp.ends_at IS NULL OR NOW() < pp.ends_at);


        UPDATE seller_offer SET available_quantity = available_quantity - p_quantities[i]
        WHERE offer_id = p_offer_ids[i] AND status = 'Активно' AND available_quantity >= p_quantities[i]
        RETURNING scheme INTO v_scheme;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Недостаточно товара для offer_id=%', p_offer_ids[i];
        END IF;


        INSERT INTO order_item (order_id, offer_id, item_number, quantity, actual_price, discount_percent, status)
        VALUES (p_order_id, p_offer_ids[i], i, p_quantities[i], v_price, v_discount, 'Резерв')
        RETURNING item_id INTO v_item_id;

        IF v_scheme = 'Склад продавца' THEN
            INSERT INTO seller_assignment (seller_id, item_id, created_at, deadline_at, status)
            VALUES (v_seller_id, v_item_id, NOW(), NOW() + INTERVAL '24 hours', 'Создано');
        END IF;

        v_total := v_total + ROUND(p_quantities[i] * v_price * (100 - v_discount) / 100, 2);
    END LOOP;

    IF v_total > 0 THEN
        INSERT INTO payment (order_id, created_at, payer, recipient, amount, currency, purpose, status)
        VALUES (p_order_id, NOW(), p_customer, 'ООО Озеро', v_total, v_currency, 'Оплата заказа ' || p_order_id, 'Ожидается');
    END IF;
END;
$$;
