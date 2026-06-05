-- ============================================================
-- Query 5: False Positive / False Negative Tradeoff Analysis
-- Evaluate classifier performance at different confidence thresholds
-- to inform precision-recall tradeoff decisions
-- ============================================================

WITH
-- Step 1: Join flags with human review outcomes
reviewed_flags AS (
    SELECT
        f.flag_id,
        f.interaction_id,
        f.flag_type,
        f.severity,
        f.is_false_positive,
        f.final_outcome,
        i.flag_confidence,
        u.risk_tier,
        u.account_type
    FROM flags f
    JOIN interactions i ON f.interaction_id = i.interaction_id
    JOIN users u ON f.user_id = u.user_id
    WHERE f.human_reviewed = 1
),

-- Step 2: Performance at different confidence thresholds
threshold_analysis AS (
    SELECT
        threshold_val,
        COUNT(*) FILTER (
            WHERE flag_confidence >= threshold_val AND is_false_positive = 0
        )                                                       AS true_positives,
        COUNT(*) FILTER (
            WHERE flag_confidence >= threshold_val AND is_false_positive = 1
        )                                                       AS false_positives,
        COUNT(*) FILTER (
            WHERE flag_confidence < threshold_val AND is_false_positive = 0
        )                                                       AS false_negatives,
        COUNT(*) FILTER (
            WHERE flag_confidence < threshold_val AND is_false_positive = 1
        )                                                       AS true_negatives
    FROM reviewed_flags
    CROSS JOIN (
        SELECT 0.30 AS threshold_val UNION ALL
        SELECT 0.40 UNION ALL SELECT 0.50 UNION ALL
        SELECT 0.60 UNION ALL SELECT 0.70 UNION ALL
        SELECT 0.80 UNION ALL SELECT 0.90
    ) thresholds
    GROUP BY threshold_val
),

-- Step 3: Compute precision, recall, F1 at each threshold
metrics AS (
    SELECT
        threshold_val,
        true_positives  AS TP,
        false_positives AS FP,
        false_negatives AS FN,
        true_negatives  AS TN,
        ROUND(
            100.0 * true_positives /
            NULLIF(true_positives + false_positives, 0), 1
        )                                                       AS precision_pct,
        ROUND(
            100.0 * true_positives /
            NULLIF(true_positives + false_negatives, 0), 1
        )                                                       AS recall_pct,
        ROUND(
            100.0 * false_positives /
            NULLIF(false_positives + true_negatives, 0), 1
        )                                                       AS false_positive_rate_pct
    FROM threshold_analysis
),

-- Step 4: Add F1 score
f1_scores AS (
    SELECT
        *,
        ROUND(
            2.0 * precision_pct * recall_pct /
            NULLIF(precision_pct + recall_pct, 0), 2
        )                                                       AS f1_score
    FROM metrics
)

SELECT
    threshold_val                   AS confidence_threshold,
    TP, FP, FN, TN,
    precision_pct,
    recall_pct,
    false_positive_rate_pct,
    f1_score,
    -- Human review burden at this threshold
    ROUND(100.0 * (TP + FP) / NULLIF(TP + FP + FN + TN, 0), 1)
                                    AS pct_flagged_for_review,
    CASE
        WHEN f1_score = MAX(f1_score) OVER () THEN 'OPTIMAL F1'
        ELSE ''
    END                             AS recommendation
FROM f1_scores
ORDER BY threshold_val;