-- ============================================================
-- Query 4: Cohort Analysis
-- Compare flag rates and violation patterns across user segments
-- to identify high-risk cohorts for targeted intervention
-- ============================================================

WITH
-- Step 1: User-level summary
user_summary AS (
    SELECT
        u.user_id,
        u.account_type,
        u.country,
        u.risk_tier,
        u.is_verified,
        CASE
            WHEN DATE(u.created_at) < DATE('2024-01-31') THEN 'Jan_cohort'
            WHEN DATE(u.created_at) < DATE('2024-02-29') THEN 'Feb_cohort'
            ELSE 'Mar_cohort'
        END                                                     AS signup_cohort,
        COUNT(i.interaction_id)                                 AS n_interactions,
        SUM(i.is_flagged)                                       AS n_flagged,
        ROUND(
            100.0 * SUM(i.is_flagged) / NULLIF(COUNT(*), 0), 2
        )                                                       AS user_flag_rate,
        COUNT(DISTINCT DATE(i.timestamp))                       AS active_days
    FROM users u
    LEFT JOIN interactions i ON u.user_id = i.user_id
    GROUP BY u.user_id, u.account_type, u.country,
             u.risk_tier, u.is_verified, signup_cohort
),

-- Step 2: Cohort-level aggregation
cohort_stats AS (
    SELECT
        account_type,
        signup_cohort,
        is_verified,
        COUNT(DISTINCT user_id)                                 AS n_users,
        SUM(n_interactions)                                     AS total_interactions,
        SUM(n_flagged)                                          AS total_flagged,
        ROUND(AVG(user_flag_rate), 3)                           AS avg_user_flag_rate,
        ROUND(
            100.0 * SUM(n_flagged) / NULLIF(SUM(n_interactions), 0), 3
        )                                                       AS cohort_flag_rate,
        ROUND(AVG(active_days), 1)                              AS avg_active_days,
        -- High-risk user concentration
        ROUND(
            100.0 * SUM(CASE WHEN risk_tier IN ('high','critical') THEN 1 ELSE 0 END)
            / NULLIF(COUNT(*), 0), 1
        )                                                       AS pct_high_risk_users
    FROM user_summary
    GROUP BY account_type, signup_cohort, is_verified
),

-- Step 3: Rank cohorts by flag rate within account type
ranked_cohorts AS (
    SELECT
        *,
        RANK() OVER (
            PARTITION BY account_type
            ORDER BY cohort_flag_rate DESC
        )                                                       AS rank_within_type,
        -- Flag rate relative to overall platform average
        ROUND(
            cohort_flag_rate - AVG(cohort_flag_rate) OVER (), 3
        )                                                       AS vs_platform_avg
    FROM cohort_stats
)

SELECT
    account_type,
    signup_cohort,
    CASE WHEN is_verified = 1 THEN 'Verified' ELSE 'Unverified' END AS verification_status,
    n_users,
    total_interactions,
    total_flagged,
    cohort_flag_rate                AS flag_rate_pct,
    avg_active_days,
    pct_high_risk_users,
    vs_platform_avg,
    rank_within_type,
    CASE
        WHEN cohort_flag_rate > 10  THEN 'High Priority'
        WHEN cohort_flag_rate > 5   THEN 'Medium Priority'
        ELSE                             'Normal'
    END                             AS intervention_priority
FROM ranked_cohorts
ORDER BY account_type, cohort_flag_rate DESC;