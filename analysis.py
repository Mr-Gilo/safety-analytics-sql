"""
Safety Analytics Pipeline
Runs all SQL queries and produces visualisations.
"""

import sqlite3
import pandas as pd
import matplotlib.pyplot as plt
import matplotlib.gridspec as gridspec
import os

DB_PATH = "data/safety_analytics.db"
QUERIES_DIR = "queries"
OUTPUT_DIR = "data/outputs"


def run_query(conn, filename, label=""):
    """Load and execute a SQL query file."""
    path = os.path.join(QUERIES_DIR, filename)
    with open(path, "r") as f:
        sql = f.read()
    df = pd.read_sql_query(sql, conn)
    if label:
        print(f"\n{'='*60}")
        print(f"  {label}")
        print(f"{'='*60}")
        print(df.to_string(index=False, max_rows=15))
    return df


def plot_dashboard(conn):
    """Generate a safety analytics monitoring dashboard."""
    os.makedirs(OUTPUT_DIR, exist_ok=True)

    fig = plt.figure(figsize=(18, 12))
    fig.patch.set_facecolor('#0f0f0f')
    gs = gridspec.GridSpec(2, 3, figure=fig, hspace=0.45, wspace=0.35)

    text_color = '#e0e0e0'
    grid_color = '#333333'

    def style_ax(ax, title):
        ax.set_facecolor('#1a1a1a')
        ax.tick_params(colors=text_color, labelsize=8)
        ax.title.set_color(text_color)
        ax.title.set_fontsize(10)
        ax.title.set_fontweight('bold')
        ax.set_title(title, pad=8)
        for spine in ax.spines.values():
            spine.set_color(grid_color)
        ax.yaxis.label.set_color(text_color)
        ax.xaxis.label.set_color(text_color)
        ax.grid(True, color=grid_color, linewidth=0.5, alpha=0.7)

    # Plot 1: Daily flag rate trend
    ax1 = fig.add_subplot(gs[0, :2])
    df_temporal = pd.read_sql_query(
        open(os.path.join(QUERIES_DIR, "03_temporal_analysis.sql")).read(), conn
    )
    if not df_temporal.empty:
        dates = pd.to_datetime(df_temporal["activity_date"])
        ax1.plot(dates, df_temporal["flag_rate_pct"], color='#ff4444',
                 linewidth=1.5, alpha=0.7, label='Daily flag rate')
        ax1.plot(dates, df_temporal["rolling_7d_avg_pct"], color='#ff8800',
                 linewidth=2.5, label='7-day rolling avg')
        anomaly_days = df_temporal[df_temporal["day_status"] == "ANOMALY - Investigate"]
        if not anomaly_days.empty:
            ax1.scatter(pd.to_datetime(anomaly_days["activity_date"]),
                       anomaly_days["flag_rate_pct"],
                       color='#ff0000', s=60, zorder=5, label='Anomaly detected')
        ax1.set_ylabel('Flag Rate (%)')
        ax1.legend(fontsize=8, labelcolor=text_color, facecolor='#1a1a1a',
                  edgecolor=grid_color)
    style_ax(ax1, 'Daily Flag Rate with Anomaly Detection (90 days)')
    ax1.tick_params(axis='x', rotation=30)

    # Plot 2: Flag rate by risk tier
    ax2 = fig.add_subplot(gs[0, 2])
    df_prev = pd.read_sql_query(
        open(os.path.join(QUERIES_DIR, "01_prevalence_estimation.sql")).read(), conn
    )
    if not df_prev.empty:
        tier_data = df_prev.groupby("risk_tier")["raw_flag_rate_pct"].mean()
        colors = {'low': '#44aa44', 'medium': '#ffaa00',
                  'high': '#ff6600', 'critical': '#ff0000'}
        tier_colors = [colors.get(t, '#888888') for t in tier_data.index]
        bars = ax2.bar(tier_data.index, tier_data.values, color=tier_colors,
                      edgecolor=grid_color, linewidth=0.5)
        for bar, val in zip(bars, tier_data.values):
            ax2.text(bar.get_x() + bar.get_width()/2., bar.get_height() + 0.1,
                    f'{val:.1f}%', ha='center', va='bottom',
                    color=text_color, fontsize=8)
        ax2.set_ylabel('Avg Flag Rate (%)')
        ax2.set_xlabel('Risk Tier')
    style_ax(ax2, 'Flag Rate by Risk Tier')

    # Plot 3: Precision-Recall tradeoff
    ax3 = fig.add_subplot(gs[1, 0])
    df_fp = pd.read_sql_query(
        open(os.path.join(QUERIES_DIR, "05_false_positive_analysis.sql")).read(), conn
    )
    if not df_fp.empty and len(df_fp) > 1:
        ax3.plot(df_fp["recall_pct"], df_fp["precision_pct"],
                'o-', color='#4488ff', linewidth=2, markersize=6)
        for _, row in df_fp.iterrows():
            ax3.annotate(f'{row["confidence_threshold"]:.1f}',
                        (row["recall_pct"], row["precision_pct"]),
                        textcoords="offset points", xytext=(5, 5),
                        fontsize=7, color=text_color)
        if "recommendation" in df_fp.columns:
            optimal = df_fp[df_fp["recommendation"] == "OPTIMAL F1"]
            if not optimal.empty:
                ax3.scatter(optimal["recall_pct"], optimal["precision_pct"],
                          color='#ffff00', s=120, zorder=5, marker='*',
                          label='Optimal F1')
                ax3.legend(fontsize=8, labelcolor=text_color,
                          facecolor='#1a1a1a', edgecolor=grid_color)
        ax3.set_xlabel('Recall (%)')
        ax3.set_ylabel('Precision (%)')
    style_ax(ax3, 'Precision-Recall Tradeoff')

    # Plot 4: Flag types distribution
    ax4 = fig.add_subplot(gs[1, 1])
    df_flags = pd.read_sql_query(
        "SELECT flag_type, COUNT(*) as n FROM flags GROUP BY flag_type ORDER BY n DESC",
        conn
    )
    if not df_flags.empty:
        flag_colors = plt.cm.Reds(
            [0.4 + 0.5 * i/len(df_flags) for i in range(len(df_flags))]
        )
        bars2 = ax4.barh(df_flags["flag_type"], df_flags["n"],
                        color=flag_colors, edgecolor=grid_color, linewidth=0.5)
        ax4.set_xlabel('Count')
        ax4.invert_yaxis()
    style_ax(ax4, 'Flag Volume by Type')

    # Plot 5: F1 score vs threshold
    ax5 = fig.add_subplot(gs[1, 2])
    if not df_fp.empty and "f1_score" in df_fp.columns:
        ax5.plot(df_fp["confidence_threshold"], df_fp["f1_score"],
                's-', color='#44ff88', linewidth=2, markersize=7)
        ax5.plot(df_fp["confidence_threshold"], df_fp["pct_flagged_for_review"],
                '^--', color='#ffaa00', linewidth=1.5, markersize=6,
                label='% flagged for review')
        ax5.set_xlabel('Confidence Threshold')
        ax5.set_ylabel('F1 Score / Review Rate')
        ax5.legend(fontsize=8, labelcolor=text_color,
                  facecolor='#1a1a1a', edgecolor=grid_color)
    style_ax(ax5, 'F1 Score and Review Burden vs Threshold')

    fig.suptitle('Safety Analytics Dashboard — Platform Overview',
                color=text_color, fontsize=14, fontweight='bold', y=0.98)

    output_path = os.path.join(OUTPUT_DIR, "safety_dashboard.png")
    plt.savefig(output_path, dpi=150, bbox_inches='tight',
               facecolor=fig.get_facecolor())
    plt.close()
    print(f"\nDashboard saved to: {output_path}")
    return output_path


def main():
    if not os.path.exists(DB_PATH):
        print("Database not found. Running data generator first...")
        import data_generator
        data_generator.create_database()

    conn = sqlite3.connect(DB_PATH)

    print("\nRunning safety analytics queries...\n")

    run_query(conn, "01_prevalence_estimation.sql",
              "Q1: Prevalence Estimation by Risk Tier")
    run_query(conn, "02_user_risk_profiling.sql",
              "Q2: Top High-Risk Users (Composite Score)")
    run_query(conn, "03_temporal_analysis.sql",
              "Q3: Temporal Analysis (last 10 days)")
    run_query(conn, "04_cohort_analysis.sql",
              "Q4: Cohort Analysis by Account Type")
    run_query(conn, "05_false_positive_analysis.sql",
              "Q5: FP/FN Tradeoff at Confidence Thresholds")
    run_query(conn, "06_session_anomalies.sql",
              "Q6: Session Anomaly Detection (top results)")

    print("\nGenerating dashboard...")
    plot_dashboard(conn)

    conn.close()
    print("\nAnalysis complete.")


if __name__ == "__main__":
    main()