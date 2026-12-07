/*
Для каждого продавца по месяцам и типам операций определить количество
проведенных штрафов и удержаний, их общую сумму по модулю и среднюю сумму операции.

Учитывать операции начиная с 01.01.2026.
Отсортировать результаты по продавцам, убыванию общей суммы и месяцам.
*/

EXPLAIN (ANALYZE, BUFFERS)
SELECT
    s.seller_id,
    s.name AS seller_name,
    fo.type AS operation_type,
    DATE_TRUNC('month', fo.performed_at)::date AS month,
    COUNT(*) AS operation_count,
    SUM(ABS(fo.amount)) AS total_amount,
    AVG(ABS(fo.amount)) AS avg_amount
FROM financial_operation fo
JOIN seller s ON s.seller_id = fo.seller_id
WHERE fo.type IN ('Штраф', 'Удержание') AND fo.status = 'Проведена' AND fo.performed_at >= '2026-01-01 00:00:00+03'
GROUP BY s.seller_id, s.name, fo.type, DATE_TRUNC('month', fo.performed_at)::date
ORDER BY s.seller_id, total_amount DESC, month;