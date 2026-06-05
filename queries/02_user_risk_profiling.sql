-- ============================================================
-- Query 2: User Risk Profiling
-- Identify users with anomalous behaviour patterns
-- using window functions for percentile ranking
-- ============================================================

WITH
-- Step 1: Per-user behavioural metrics
user_metrics AS (
    SELECT
        u.user_id,
        u.risk_tier,
        u.account_type,
        u.country,
        u.prior_violations,
        COUNT(DISTINCT s.session_id)                        AS n_sessions,
        COUNT(i.interaction_id)                             AS n_interactions,
        SUM(i.is_flagged)                                   AS n_flagged,
        ROUND(AVG(i.flag_confidence), 3)                    AS avg_flag_confidence,
        ROUND(
            100.0 * SUM(i.is_flagged) / NULLIF(COUNT(i.interaction_id), 0), 2
        )                                                   AS user_flag_rate_pct,
        SUM(s.is_suspicious_session)                        AS n_suspicious_sessions,
        SUM(s.is_vpn)                                       AS n_vpn_sessions,
        MAX(i.timestamp)                                    AS last_active
    FROM users u
    LEFT JOIN sessions s ON u.user_id = s.user_id
    LEFT JOIN interactions i ON u.user_id = i.user_id
    GROUP BY u.user_id, u.risk_tier, u.account_type, u.country, u.prior_violations
),

-- Step 2: Compute percentile ranks using window functions
ranked_users AS (
    SELECT
        *,
        ROUND(
            100.0 * RANK() OVER (ORDER BY user_flag_rate_pct DESC)
            / COUNT(*) OVER (), 1
        )                                                   AS flag_rate_percentile,
        ROUND(
            100.0 * RANK() OVER (ORDER BY n_interactions DESC)
            / COUNT(*) OVER (), 1
        )                                                   AS volume_percentile,
        AVG(user_flag_rate_pct) OVER ()                     AS platform_avg_flag_rate,
        -- Deviation from platform average
        ROUND(user_flag_rate_pct - AVG(user_flag_rate_pct) OVER (), 2)
                                                            AS flag_rate_deviation
    FROM user_metrics
    WHERE n_interactions >= 5  -- Minimum activity threshold
),

-- Step 3: Composite risk score
risk_scored AS (
    SELECT
        *,
        ROUND(
            (user_flag_rate_pct * 0.40) +
            (n_suspicious_sessions * 2.0) +
            (n_vpn_sessions * 1.5) +
            (prior_violations * 3.0) +
            (CASE WHEN flag_rate_percentile <= 5 THEN 10 ELSE 0 END)
        , 2)                                                AS composite_risk_score
    FROM ranked_users
)

SELECT
    user_id,
    risk_tier,
    account_type,
    country,
    n_sessions,
    n_interactions,
    n_flagged,
    user_flag_rate_pct,
    flag_rate_percentile,
    flag_rate_deviation,
    n_suspicious_sessions,
    n_vpn_sessions,
    prior_violations,
    composite_risk_score,
    CASE
        WHEN composite_risk_score >= 20  THEN 'CRITICAL - Immediate Review'
        WHEN composite_risk_score >= 10  THEN 'HIGH - Priority Queue'
        WHEN composite_risk_score >= 5   THEN 'MEDIUM - Monitor'
        ELSE                                  'LOW - Normal'
    END                                                     AS recommended_action
FROM risk_scored
WHERE composite_risk_score > 0
ORDER BY composite_risk_score DESC
LIMIT 100;