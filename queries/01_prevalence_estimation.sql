-- ============================================================
-- Query 1: Prevalence Estimation
-- Estimate the true rate of policy violations across the platform
-- accounting for sampling bias in human review
-- ============================================================

WITH
-- Step 1: Overall flagging rates by risk tier
tier_flag_rates AS (
    SELECT
        u.risk_tier,
        u.account_type,
        COUNT(DISTINCT u.user_id)                               AS n_users,
        COUNT(i.interaction_id)                                 AS n_interactions,
        SUM(i.is_flagged)                                       AS n_flagged,
        ROUND(100.0 * SUM(i.is_flagged) / COUNT(*), 2)         AS flag_rate_pct
    FROM users u
    JOIN interactions i ON u.user_id = i.user_id
    GROUP BY u.risk_tier, u.account_type
),

-- Step 2: Precision from human-reviewed flags (where ground truth is known)
precision_by_tier AS (
    SELECT
        u.risk_tier,
        COUNT(f.flag_id)                                            AS n_human_reviewed,
        SUM(CASE WHEN f.final_outcome = 'confirmed' THEN 1 ELSE 0 END) AS true_positives,
        SUM(f.is_false_positive)                                    AS false_positives,
        ROUND(
            100.0 * SUM(CASE WHEN f.final_outcome = 'confirmed' THEN 1 ELSE 0 END)
            / NULLIF(COUNT(f.flag_id), 0), 2
        )                                                           AS precision_pct
    FROM users u
    JOIN flags f ON u.user_id = f.user_id
    WHERE f.human_reviewed = 1
    GROUP BY u.risk_tier
),

-- Step 3: Adjusted prevalence estimate
-- True violation rate = flag_rate * precision
prevalence_estimate AS (
    SELECT
        t.risk_tier,
        t.account_type,
        t.n_users,
        t.n_interactions,
        t.flag_rate_pct,
        p.precision_pct,
        ROUND(t.flag_rate_pct * COALESCE(p.precision_pct, 50) / 100.0, 3)
            AS estimated_true_violation_rate_pct
    FROM tier_flag_rates t
    LEFT JOIN precision_by_tier p ON t.risk_tier = p.risk_tier
)

SELECT
    risk_tier,
    account_type,
    n_users,
    n_interactions,
    flag_rate_pct                       AS raw_flag_rate_pct,
    precision_pct                       AS classifier_precision_pct,
    estimated_true_violation_rate_pct,
    -- Platform-level estimated violation volume
    ROUND(n_interactions * estimated_true_violation_rate_pct / 100.0)
                                        AS est_true_violations
FROM prevalence_estimate
ORDER BY risk_tier DESC, estimated_true_violation_rate_pct DESC;