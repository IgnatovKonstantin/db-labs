BEGIN;

DELETE FROM customer_order
WHERE order_number LIKE 'LAB8-%';

UPDATE seller_offer
SET available_quantity = 1
WHERE offer_id IN (5, 7);

COMMIT;