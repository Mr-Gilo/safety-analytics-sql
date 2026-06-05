-- ============================================================
-- Query 3: Temporal Analysis and Trend Detection
-- Track daily flag rates and detect significant changes
-- using window functions for rolling averages and trend signals
-- ============================================================

WITH
-- Step 1: Daily interaction and flag counts
daily_stats AS (
    SELECT
        DATE(timestamp)                                         AS activity_date,
        COUNT(*)                                                AS n_interactions,
        SUM(is_flagged)                                         AS n_flagged,
        ROUND(100.0 * SUM(is_flagged) / COUNT(*), 3)            AS daily_flag_rate,
        COUNT(DISTINCT user_id)                                 AS n_active_users,
        AVG(flag_confidence)                                    AS avg_confidence
    FROM interactions
    GROUP BY DATE(timestamp)
),

-- Step 2: Rolling 7-day average using window functions
rolling_stats AS (
    SELECT
        activity_date,
        n_interactions,
        n_flagged,
        daily_flag_rate,
        n_active_users,
        -- 7-day rolling average flag rate
        ROUND(AVG(daily_flag_rate) OVER (
            ORDER BY activity_date
            ROWS BETWEEN 6 PRECEDING AND CURRENT ROW
        ), 3)                                                   AS rolling_7d_avg,
        -- 7-day rolling total interactions
        SUM(n_interactions) OVER (
            ORDER BY activity_date
            ROWS BETWEEN 6 PRECEDING AND CURRENT ROW
        )                                                       AS rolling_7d_interactions,
        -- Previous day for day-over-day comparison
        LAG(daily_flag_rate, 1) OVER (ORDER BY activity_date)  AS prev_day_flag_rate,
        -- Previous week same day
        LAG(daily_flag_rate, 7) OVER (ORDER BY activity_date)  AS prev_week_flag_rate,
        -- Cumulative flags to date
        SUM(n_flagged) OVER (ORDER BY activity_date)            AS cumulative_flags
    FROM daily_stats
),

-- Step 3: Anomaly detection on daily flag rates
-- Flag days where rate deviates significantly from rolling average
anomaly_detection AS (
    SELECT
        *,
        -- Standard deviation over 14-day window
        ROUND(
            (daily_flag_rate - rolling_7d_avg) /
            NULLIF(
                AVG(ABS(daily_flag_rate - rolling_7d_avg)) OVER (
                    ORDER BY activity_date
                    ROWS BETWEEN 13 PRECEDING AND CURRENT ROW
                ), 0
            ), 2
        )                                                       AS z_score_approx,
        -- Day-over-day change
        ROUND(daily_flag_rate - COALESCE(prev_day_flag_rate, daily_flag_rate), 3)
                                                                AS dod_change,
        -- Week-over-week change
        ROUND(daily_flag_rate - COALESCE(prev_week_flag_rate, daily_flag_rate), 3)
                                                                AS wow_change
    FROM rolling_stats
)

SELECT
    activity_date,
    n_interactions,
    n_flagged,
    ROUND(daily_flag_rate, 3)       AS flag_rate_pct,
    ROUND(rolling_7d_avg, 3)        AS rolling_7d_avg_pct,
    dod_change,
    wow_change,
    z_score_approx,
    cumulative_flags,
    CASE
        WHEN ABS(z_score_approx) > 2.5  THEN 'ANOMALY - Investigate'
        WHEN ABS(z_score_approx) > 1.5  THEN 'ELEVATED - Monitor'
        ELSE                                  'NORMAL'
    END                             AS day_status
FROM anomaly_detection
WHERE activity_date IS NOT NULL
ORDER BY activity_date;