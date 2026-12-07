-- Обновить статистику после генерации, затем собрать объём для отчёта.
ANALYZE;

SELECT 'seller' AS table_name, count(*) AS total FROM seller
UNION ALL SELECT 'product', count(*) FROM product
UNION ALL SELECT 'seller_offer', count(*) FROM seller_offer
UNION ALL SELECT 'customer_order', count(*) FROM customer_order
UNION ALL SELECT 'order_item', count(*) FROM order_item
UNION ALL SELECT 'financial_operation', count(*) FROM financial_operation
UNION ALL SELECT 'reversal_operation', count(*) FROM reversal_operation
UNION ALL SELECT 'dispute', count(*) FROM dispute
UNION ALL SELECT 'dispute_decision', count(*) FROM dispute_decision;

SELECT status, count(*) AS operations FROM financial_operation GROUP BY status;
