# Safety Analytics SQL

A safety data analytics pipeline modelling the kind of analysis 
performed by Trust & Safety and AI Safety data science teams.

Demonstrates advanced SQL, Python data engineering, and safety-specific 
analytical patterns including prevalence estimation, risk profiling, 
temporal anomaly detection, cohort analysis, and FP/FN tradeoff evaluation.

![Python](https://img.shields.io/badge/Python-3.11-blue)
![SQLite](https://img.shields.io/badge/SQLite-3-lightgrey)
![Pandas](https://img.shields.io/badge/Pandas-2.x-green)
![Matplotlib](https://img.shields.io/badge/Matplotlib-3.x-orange)

## Dataset

Synthetic platform safety data: 5,000 users, ~90 days, ~100k+ interactions, 
realistic flag rates by risk tier, human review sampling, and false positive rates.

| Table | Description |
|-------|-------------|
| users | User profiles with risk tier, account type, country |
| sessions | Session metadata including VPN and geo-mismatch signals |
| interactions | Individual AI interactions with flag confidence scores |
| flags | Safety flags with human review outcomes and FP labels |

## SQL Techniques Demonstrated

| Query | Techniques |
|-------|-----------|
| Prevalence Estimation | CTEs, precision-adjusted rate estimation, LEFT JOIN |
| User Risk Profiling | Window functions (RANK, PERCENT_RANK), composite scoring, CASE |
| Temporal Analysis | Rolling averages, LAG/LEAD, cumulative sums, anomaly z-scores |
| Cohort Analysis | FILTER aggregations, PARTITION BY, cohort segmentation |
| FP/FN Tradeoff | CROSS JOIN thresholds, precision/recall/F1, MAX OVER () |
| Session Anomalies | Velocity metrics, geo-mismatch detection, SUM OVER PARTITION |

## Analytical Patterns

**Prevalence Estimation:** Estimates true violation rates by combining 
raw flag rates with classifier precision from human review samples, 
correcting for sampling bias in manual review workflows.

**Risk Profiling:** Computes composite risk scores per user using 
flag rate percentile rank, suspicious session count, VPN usage, 
and prior violations with window function-based normalisation.

**Temporal Anomaly Detection:** Uses rolling 7-day averages and 
approximate z-scores to detect days with statistically unusual 
flagging activity, enabling early warning of misuse campaigns.

**Cohort Analysis:** Segments users by signup cohort, account type, 
and verification status to identify high-risk user populations 
for targeted intervention.

**FP/FN Tradeoff:** Evaluates safety classifier performance at 
multiple confidence thresholds, computing precision, recall, 
F1, and human review burden to support threshold-setting decisions.

**Session Anomaly Detection:** Identifies anomalous sessions using 
interaction velocity, flag rate, geographic mismatch, and VPN 
signals with a composite anomaly score.

## Setup

```bash
git clone https://github.com/Mr-Gilo/safety-analytics-sql.git
cd safety-analytics-sql

conda create -n safety-analytics python=3.11 -y
conda activate safety-analytics
pip install pandas matplotlib
```

## Running

```bash
# Generate synthetic database
python data_generator.py

# Run all queries and generate dashboard
python analysis.py
```

## Output

- Query results printed to console
- Dashboard saved to `data/outputs/safety_dashboard.png`

## Relevance to AI Safety Data Science

This project directly models the analytical work described in 
AI Safety data science roles:

- **Prevalence estimation** - quantifying violation rates across products
- **Risk profiling** - identifying high-risk users for review prioritisation  
- **Temporal monitoring** - detecting spikes in harmful behaviour
- **FP/FN analysis** - navigating false positive / false negative tradeoffs
- **Cohort analysis** - understanding which user segments drive safety risk
- **Session anomalies** - detecting coordinated or automated misuse

## Other/Related Projects

- [pdf-extractor](https://github.com/Mr-Gilo/pdf-extractor)
- [rag-document-assistant](https://github.com/Mr-Gilo/rag-document-assistant)  
- [multimodal-risk-pipeline](https://github.com/Mr-Gilo/multimodal-risk-pipeline)