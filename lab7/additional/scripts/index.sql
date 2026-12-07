CREATE INDEX lab7_dop_idx
ON financial_operation (performed_at)
INCLUDE (seller_id, type, amount)
WHERE status = 'Проведена' AND type IN ('Штраф', 'Удержание');

ANALYZE financial_operation;

-- DROP INDEX IF EXISTS lab7_dop_idx;