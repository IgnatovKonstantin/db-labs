CREATE OR REPLACE PROCEDURE reserve_order_unsafe(
    IN p_orders_id varchar[],
    IN p_customer varchar(200),
    IN p_offers_id bigint[]
)
LANGUAGE plpgsql
AS $$
BEGIN
    IF array_length(p_offers_id, 1) IS NULL OR array_length(p_orders_id, 1) IS DISTINCT FROM array_length(p_offers_id, 1) THEN
        RAISE EXCEPTION 'Некорректные входные данные';
    END IF;

    FOR i IN 1..array_length(p_offers_id, 1) LOOP
        CALL reserve_order_for_update(p_orders_id[i], p_customer, p_offers_id[i]);

        IF i = 1 THEN
            PERFORM pg_sleep(10);
        END IF;
    END LOOP;
END;
$$;