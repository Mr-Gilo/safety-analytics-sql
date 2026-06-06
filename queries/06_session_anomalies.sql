-- ============================================================
-- Query 6: Session-Level Anomaly Detection
-- Identify anomalous session patterns indicative of
-- coordinated abuse, automated attacks, or unusual behaviour
-- ============================================================

WITH
-- Step 1: Session-level interaction metrics
session_metrics AS (
    SELECT
        s.session_id,
        s.user_id,
        s.duration_minutes,
        s.is_vpn,
        s.is_suspicious_session,
        s.ip_country,
        u.country                                               AS profile_country,
        COUNT(i.interaction_id)                                 AS n_interactions,
        SUM(i.is_flagged)                                       AS n_flagged,
        ROUND(
            100.0 * SUM(i.is_flagged) / NULLIF(COUNT(*), 0), 1
        )                                                       AS session_flag_rate,
        -- Interaction velocity: interactions per minute
        ROUND(
            CAST(COUNT(i.interaction_id) AS REAL) /
            NULLIF(s.duration_minutes, 0), 2
        )                                                       AS interactions_per_min,
        -- Average time between interactions (seconds)
        ROUND(
            s.duration_minutes * 60.0 /
            NULLIF(COUNT(i.interaction_id) - 1, 0), 1
        )                                                       AS avg_secs_between
    FROM sessions s
    JOIN users u ON s.user_id = u.user_id
    LEFT JOIN interactions i ON s.session_id = i.session_id
    GROUP BY s.session_id, s.user_id, s.duration_minutes,
             s.is_vpn, s.is_suspicious_session, s.ip_country, u.country
),

-- Step 2a: Compute means first (Because SQLite cannot nest window functions)
mean_stats AS (
    SELECT
        AVG(interactions_per_min)       AS avg_velocity,
        AVG(session_flag_rate)          AS avg_flag_rate,
        AVG(n_interactions)             AS avg_interactions
    FROM session_metrics
    WHERE n_interactions > 0
),

-- Step 2b: Compute approximate std using pre-computed means
platform_stats AS (
    SELECT
        m.avg_velocity,
        m.avg_flag_rate,
        m.avg_interactions,
        AVG(ABS(sm.interactions_per_min - m.avg_velocity))
                                        AS approx_std_velocity
    FROM session_metrics sm
    CROSS JOIN mean_stats m
    WHERE sm.n_interactions > 0
    GROUP BY m.avg_velocity, m.avg_flag_rate, m.avg_interactions
),

-- Step 3: Score each session for anomalousness
session_scores AS (
    SELECT
        sm.*,
        -- Geographic mismatch between profile and session IP
        CASE WHEN sm.ip_country != sm.profile_country THEN 1 ELSE 0 END
                                                                AS geo_mismatch,
        -- Anomaly indicators
        CASE WHEN sm.interactions_per_min > ps.avg_velocity * 3 THEN 1 ELSE 0 END
                                                                AS high_velocity,
        CASE WHEN sm.session_flag_rate > ps.avg_flag_rate * 5 THEN 1 ELSE 0 END
                                                                AS high_flag_rate,
        CASE WHEN sm.n_interactions > ps.avg_interactions * 4 THEN 1 ELSE 0 END
                                                                AS high_volume,
        ps.avg_velocity,
        ps.avg_flag_rate
    FROM session_metrics sm
    CROSS JOIN platform_stats ps
    WHERE sm.n_interactions >= 2
),

-- Step 4: Compute composite anomaly score using window functions
ranked_sessions AS (
    SELECT
        *,
        (high_velocity + high_flag_rate + high_volume + is_vpn + geo_mismatch)
                                                                AS anomaly_score,
        -- Rank by anomaly score within each user
        RANK() OVER (
            PARTITION BY user_id
            ORDER BY session_flag_rate DESC
        )                                                       AS rank_in_user,
        -- Running total of flagged interactions per user
        SUM(n_flagged) OVER (
            PARTITION BY user_id
            ORDER BY session_id
        )                                                       AS cumulative_user_flags
    FROM session_scores
)

SELECT
    session_id,
    user_id,
    duration_minutes,
    n_interactions,
    n_flagged,
    session_flag_rate,
    interactions_per_min,
    ROUND(avg_velocity, 3)          AS platform_avg_velocity,
    is_vpn,
    geo_mismatch,
    ip_country,
    profile_country,
    high_velocity,
    high_flag_rate,
    high_volume,
    anomaly_score,
    cumulative_user_flags,
    CASE
        WHEN anomaly_score >= 4     THEN 'CRITICAL - Block'
        WHEN anomaly_score >= 3     THEN 'HIGH - Immediate Review'
        WHEN anomaly_score >= 2     THEN 'MEDIUM - Flag for Review'
        WHEN anomaly_score >= 1     THEN 'LOW - Monitor'
        ELSE                             'NORMAL'
    END                             AS session_verdict
FROM ranked_sessions
WHERE anomaly_score >= 1
ORDER BY anomaly_score DESC, session_flag_rate DESC
LIMIT 200;