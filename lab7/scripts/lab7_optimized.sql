/*
Запрос 3. Анализ финансового баланса продавцов
Для каждого продавца по месяцам рассчитать суммы продаж, комиссий, логистических услуг, штрафов, компенсаций и выплат. Учитывать только проведённые операции, включая сторнирования. Определить чистое изменение баланса за месяц, накопительный баланс и разницу с предыдущим месяцем. Дополнительно рассчитать средний финансовый результат за текущий и два предыдущих месяца. Вывести продавцов с отрицательным балансом или снижением финансового результата более чем на 20%.
*/

EXPLAIN (ANALYZE, BUFFERS)
WITH reversal_types AS MATERIALIZED (
    SELECT
        ro.operation_id,
        (
            SELECT ofo.type
            FROM financial_operation ofo
            WHERE ofo.operation_id = ro.origin_operation_id
        ) AS original_type
    FROM reversal_operation ro
),
operation_rows AS (
    SELECT
        fo.seller_id,
        DATE_TRUNC('month', fo.performed_at)::date AS month,
        CASE
            WHEN fo.type = 'Сторно' THEN rt.original_type
            ELSE fo.type
        END AS operation_type,
        fo.amount
    FROM financial_operation fo
    LEFT JOIN reversal_types rt ON rt.operation_id = fo.operation_id
    WHERE fo.status = 'Проведена'
),
monthly_financial AS (
    SELECT
        seller_id,
        month,
        COALESCE(SUM(amount) FILTER (WHERE operation_type = 'Продажа'), 0) AS sales_amount,
        COALESCE(SUM(amount) FILTER (WHERE operation_type = 'Комиссия'), 0) AS commission_amount,
        COALESCE(SUM(amount) FILTER (WHERE operation_type = 'Логистика'), 0) AS logistics_amount,
        COALESCE(SUM(amount) FILTER (WHERE operation_type = 'Штраф'), 0) AS penalty_amount,
        COALESCE(SUM(amount) FILTER (WHERE operation_type = 'Удержание'), 0) AS withholding_amount,
        COALESCE(SUM(amount) FILTER (WHERE operation_type = 'Компенсация'), 0) AS compensation_amount,
        COALESCE(SUM(amount) FILTER (WHERE operation_type = 'Выплата'), 0) AS payout_amount,
        SUM(amount) AS monthly_balance_change
    FROM operation_rows
    GROUP BY seller_id, month
), financial_dynamics AS (
    SELECT
        seller_id,
        month,
        sales_amount,
        commission_amount,
        logistics_amount,
        penalty_amount,
        withholding_amount,
        compensation_amount,
        payout_amount,
        monthly_balance_change,
        SUM(monthly_balance_change) OVER (PARTITION BY seller_id ORDER BY month
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS cumulative_balance,
        monthly_balance_change - LAG(monthly_balance_change) OVER (
            PARTITION BY seller_id ORDER BY month
        ) AS result_diff,
        AVG(monthly_balance_change) OVER (PARTITION BY seller_id ORDER BY month
            ROWS BETWEEN 2 PRECEDING AND CURRENT ROW) AS avg_3_month_result
    FROM monthly_financial
)
SELECT
    fd.seller_id,
    s.name AS seller_name,
    fd.month,
    ROUND(fd.sales_amount, 2) AS sales_amount,
    ROUND(fd.commission_amount, 2) AS commission_amount,
    ROUND(fd.logistics_amount, 2) AS logistics_amount,
    ROUND(fd.penalty_amount, 2) AS penalty_amount,
    ROUND(fd.withholding_amount, 2) AS withholding_amount,
    ROUND(fd.compensation_amount, 2) AS compensation_amount,
    ROUND(fd.payout_amount, 2) AS payout_amount,
    ROUND(fd.monthly_balance_change, 2) AS monthly_balance_change,
    ROUND(fd.cumulative_balance, 2) AS cumulative_balance,
    ROUND(fd.result_diff, 2) AS result_diff,
    ROUND(fd.result_diff * 100.0 /
        NULLIF(ABS(fd.monthly_balance_change - fd.result_diff), 0), 2) AS result_change_pct,
    ROUND(fd.avg_3_month_result, 2) AS avg_3_month_result
FROM financial_dynamics fd
JOIN seller s ON s.seller_id = fd.seller_id
WHERE fd.cumulative_balance < 0
   OR fd.result_diff * 100.0 /
        NULLIF(ABS(fd.monthly_balance_change - fd.result_diff), 0) < -20
ORDER BY fd.seller_id, fd.month;


/*
Запрос 5. Рейтинг продавцов по спорам
Для каждого продавца определить количество открытых, завершённых и повторно рассмотренных споров, общую оспариваемую сумму и среднюю продолжительность рассмотрения. Для каждого спора сравнить первоначальное и последнее решения, определить количество изменённых решений и сумму связанных сторнирований. Рассчитать процент решений в пользу продавца и количество споров на 100 исполненных позиций. Сформировать рейтинг продавцов по частоте споров, доле повторных рассмотрений и средней продолжительности рассмотрения.
*/

CREATE INDEX IF NOT EXISTS lab7_fo_storno_cover_idx
ON financial_operation (operation_id)
INCLUDE (amount)
WHERE type = 'Сторно' AND status = 'Проведена';

ANALYZE financial_operation;

EXPLAIN (ANALYZE, BUFFERS)
WITH decision_rows AS (
    SELECT DISTINCT
        dd.dispute_id,
        COUNT(*) OVER (PARTITION BY dd.dispute_id) AS decision_count,
        FIRST_VALUE(dd.type) OVER (PARTITION BY dd.dispute_id ORDER BY dd.decided_at, dd.decision_number
            ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING) AS first_decision,
        LAST_VALUE(dd.type) OVER (PARTITION BY dd.dispute_id ORDER BY dd.decided_at, dd.decision_number
            ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING) AS last_decision,
        LAST_VALUE(dd.decided_at) OVER (PARTITION BY dd.dispute_id ORDER BY dd.decided_at, dd.decision_number
            ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING) AS last_decision_at
    FROM dispute_decision dd
),
dispute_base AS MATERIALIZED (
    SELECT
        d.dispute_id,
        d.operation_id,
        d.seller_id,
        d.status,
        d.opened_at,
        (
            SELECT ABS(fo.amount)
            FROM financial_operation fo
            WHERE fo.operation_id = d.operation_id
        ) AS disputed_amount
    FROM dispute d
), dispute_rows AS (
    SELECT
        d.dispute_id,
        d.seller_id,
        d.status,
        d.opened_at,
        d.disputed_amount,
        COALESCE(dr.decision_count, 0) AS decision_count,
        dr.first_decision,
        dr.last_decision,
        dr.last_decision_at,
        COALESCE(ABS(rfo.amount), 0) AS reversal_amount
    FROM dispute_base d
    LEFT JOIN decision_rows dr ON dr.dispute_id = d.dispute_id
    LEFT JOIN reversal_operation ro ON ro.origin_operation_id = d.operation_id
    LEFT JOIN financial_operation rfo ON rfo.operation_id = ro.operation_id
       AND rfo.type = 'Сторно' AND rfo.status = 'Проведена'
), seller_dispute_stats AS (
    SELECT
        seller_id,
        COUNT(*) AS total_disputes,
        COUNT(*) FILTER (WHERE status IN ('Открыт', 'На рассмотрении')) AS open_disputes,
        COUNT(*) FILTER (WHERE status = 'Решен') AS completed_disputes,
        COUNT(*) FILTER (WHERE decision_count > 1) AS repeated_disputes,
        SUM(disputed_amount) AS disputed_amount,
        AVG(EXTRACT(EPOCH FROM (last_decision_at - opened_at)) / 86400.0)
            FILTER (WHERE status = 'Решен' AND last_decision_at IS NOT NULL) AS avg_review_days,
        COUNT(*) FILTER (WHERE decision_count > 1 AND first_decision <> last_decision) AS changed_decisions,
        SUM(reversal_amount) AS total_reversal_amount,
        COUNT(*) FILTER (WHERE last_decision IN ('В пользу продавца', 'Частичная компенсация')) AS favorable_decisions,
        COUNT(*) FILTER (WHERE last_decision IS NOT NULL) AS decided_disputes
    FROM dispute_rows
    GROUP BY seller_id
), executed_positions AS (
    SELECT
        so.seller_id,
        COUNT(oi.item_id) AS executed_positions
    FROM order_item oi
    JOIN seller_offer so ON so.offer_id = oi.offer_id
    WHERE oi.status IN ('Доставлена', 'Возвращена')
    GROUP BY so.seller_id
), seller_metrics AS (
    SELECT
        s.seller_id,
        s.name AS seller_name,
        COALESCE(sds.open_disputes, 0) AS open_disputes,
        COALESCE(sds.completed_disputes, 0) AS completed_disputes,
        COALESCE(sds.repeated_disputes, 0) AS repeated_disputes,
        COALESCE(sds.disputed_amount, 0) AS disputed_amount,
        sds.avg_review_days,
        COALESCE(sds.changed_decisions, 0) AS changed_decisions,
        COALESCE(sds.total_reversal_amount, 0) AS total_reversal_amount,
        100.0 * sds.favorable_decisions / NULLIF(sds.decided_disputes, 0) AS seller_favorable_pct,
        100.0 * COALESCE(sds.total_disputes, 0) / NULLIF(ep.executed_positions, 0) AS disputes_per_100,
        100.0 * sds.repeated_disputes / NULLIF(sds.total_disputes, 0) AS repeated_review_pct
    FROM seller s
    LEFT JOIN seller_dispute_stats sds ON sds.seller_id = s.seller_id
    LEFT JOIN executed_positions ep ON ep.seller_id = s.seller_id
)
SELECT
    sm.seller_id,
    sm.seller_name,
    sm.open_disputes,
    sm.completed_disputes,
    sm.repeated_disputes,
    ROUND(sm.disputed_amount, 2) AS disputed_amount,
    ROUND(sm.avg_review_days, 2) AS avg_review_days,
    sm.changed_decisions,
    ROUND(sm.total_reversal_amount, 2) AS total_reversal_amount,
    ROUND(sm.seller_favorable_pct, 2) AS seller_favorable_pct,
    ROUND(sm.disputes_per_100, 2) AS disputes_per_100,
    ROUND(sm.repeated_review_pct, 2) AS repeated_review_pct,
    RANK() OVER (ORDER BY sm.disputes_per_100 DESC NULLS LAST) AS dispute_frequency_rank,
    RANK() OVER (ORDER BY sm.repeated_review_pct DESC NULLS LAST) AS repeated_review_rank,
    RANK() OVER (ORDER BY sm.avg_review_days DESC NULLS LAST) AS avg_review_duration_rank
FROM seller_metrics sm
ORDER BY dispute_frequency_rank, repeated_review_rank, avg_review_duration_rank, sm.seller_id;
