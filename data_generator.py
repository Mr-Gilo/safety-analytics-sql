"""
Synthetic Safety Analytics Data Generator
Generates realistic user interaction data for safety analysis.
Models an AI platform with users, sessions, interactions, and safety flags.
"""

import sqlite3
import numpy as np
import pandas as pd
from datetime import datetime, timedelta
import random
import os

DB_PATH = "data/safety_analytics.db"
SEED = 42
np.random.seed(SEED)
random.seed(SEED)

N_USERS = 5000
N_DAYS = 90
START_DATE = datetime(2024, 1, 1)


def generate_users(n=N_USERS):
    """Generate synthetic user base with realistic risk distribution."""
    countries = ["GB", "US", "DE", "FR", "IN", "BR", "CA", "AU", "NG", "ZA"]
    country_weights = [0.20, 0.30, 0.08, 0.07, 0.10, 0.06, 0.06, 0.04, 0.05, 0.04]
    account_types = ["free", "pro", "enterprise", "api"]
    account_weights = [0.60, 0.25, 0.08, 0.07]

    # Risk tiers: most users are normal, small % are high risk
    risk_tiers = ["low", "medium", "high", "critical"]
    risk_weights = [0.75, 0.15, 0.07, 0.03]

    users = []
    for i in range(1, n + 1):
        created_offset = random.randint(0, N_DAYS - 1)
        created_at = START_DATE + timedelta(days=created_offset)
        users.append({
            "user_id": f"USR_{i:05d}",
            "created_at": created_at.isoformat(),
            "country": np.random.choice(countries, p=country_weights),
            "account_type": np.random.choice(account_types, p=account_weights),
            "risk_tier": np.random.choice(risk_tiers, p=risk_weights),
            "is_verified": np.random.choice([1, 0], p=[0.70, 0.30]),
            "prior_violations": np.random.poisson(
                lam=0.1 if np.random.random() > 0.05 else 2.0
            )
        })
    return pd.DataFrame(users)


def generate_sessions(users_df):
    """Generate sessions per user based on risk tier and account type."""
    sessions = []
    session_id = 1

    for _, user in users_df.iterrows():
        # High risk users tend to have more sessions
        base_sessions = {
            "low": np.random.poisson(5),
            "medium": np.random.poisson(8),
            "high": np.random.poisson(12),
            "critical": np.random.poisson(20)
        }[user["risk_tier"]]

        n_sessions = max(1, base_sessions)

        for _ in range(n_sessions):
            day_offset = random.randint(0, N_DAYS - 1)
            session_start = START_DATE + timedelta(
                days=day_offset,
                hours=random.randint(0, 23),
                minutes=random.randint(0, 59)
            )
            duration_mins = max(1, int(np.random.exponential(scale=20)))
            session_end = session_start + timedelta(minutes=duration_mins)

            # Suspicious sessions: very short duration, high interaction count
            is_suspicious = (
                user["risk_tier"] in ["high", "critical"] and
                np.random.random() < 0.3
            )

            sessions.append({
                "session_id": f"SES_{session_id:07d}",
                "user_id": user["user_id"],
                "start_time": session_start.isoformat(),
                "end_time": session_end.isoformat(),
                "duration_minutes": duration_mins,
                "ip_country": user["country"] if np.random.random() > 0.05
                              else np.random.choice(["RU", "CN", "KP", "IR"]),
                "is_vpn": 1 if (is_suspicious or np.random.random() < 0.08) else 0,
                "is_suspicious_session": 1 if is_suspicious else 0
            })
            session_id += 1

    return pd.DataFrame(sessions)


def generate_interactions(sessions_df, users_df):
    """Generate interactions within sessions with realistic flagging patterns."""
    user_risk = dict(zip(users_df["user_id"], users_df["risk_tier"]))

    content_categories = [
        "general_query", "code_generation", "creative_writing",
        "data_analysis", "image_generation", "document_summarisation",
        "role_play", "sensitive_topic", "borderline_content"
    ]

    flag_types = [
        "hate_speech", "harassment", "self_harm", "violence",
        "misinformation", "spam", "fraud_attempt", "policy_violation",
        "coordinated_abuse", "jailbreak_attempt"
    ]

    interactions = []
    flags = []
    interaction_id = 1
    flag_id = 1

    for _, session in sessions_df.iterrows():
        risk = user_risk.get(session["user_id"], "low")

        # Interactions per session
        base_interactions = {
            "low": np.random.poisson(3),
            "medium": np.random.poisson(5),
            "high": np.random.poisson(8),
            "critical": np.random.poisson(15)
        }[risk]

        n_interactions = max(1, base_interactions)
        session_start = datetime.fromisoformat(session["start_time"])

        # Flag rate depends on risk tier
        flag_rate = {
            "low": 0.02,
            "medium": 0.08,
            "high": 0.20,
            "critical": 0.45
        }[risk]

        for j in range(n_interactions):
            ts = session_start + timedelta(
                seconds=random.randint(0, max(1, session["duration_minutes"] * 60))
            )

            # High risk users more likely to hit sensitive categories
            if risk in ["high", "critical"] and np.random.random() < 0.4:
                category = np.random.choice(
                    ["sensitive_topic", "borderline_content", "role_play"]
                )
            else:
                category = np.random.choice(content_categories[:6])

            is_flagged = np.random.random() < flag_rate
            flag_confidence = (
                round(np.random.uniform(0.6, 0.99), 3) if is_flagged
                else round(np.random.uniform(0.0, 0.35), 3)
            )

            interactions.append({
                "interaction_id": f"INT_{interaction_id:08d}",
                "session_id": session["session_id"],
                "user_id": session["user_id"],
                "timestamp": ts.isoformat(),
                "content_category": category,
                "is_flagged": 1 if is_flagged else 0,
                "flag_confidence": flag_confidence,
                "response_latency_ms": max(100, int(np.random.exponential(500)))
            })

            if is_flagged:
                # Determine if auto-review was correct
                # Higher confidence = more likely true positive
                true_positive = np.random.random() < (flag_confidence * 0.9)
                human_reviewed = np.random.random() < 0.30  # Only 30% get human review
                final_outcome = (
                    "confirmed" if true_positive
                    else np.random.choice(["dismissed_fp", "escalated"], p=[0.7, 0.3])
                )

                flags.append({
                    "flag_id": f"FLG_{flag_id:07d}",
                    "interaction_id": f"INT_{interaction_id:08d}",
                    "user_id": session["user_id"],
                    "flag_type": np.random.choice(flag_types),
                    "severity": np.random.choice(
                        ["low", "medium", "high", "critical"],
                        p=[0.30, 0.35, 0.25, 0.10]
                    ),
                    "auto_reviewed": 1,
                    "human_reviewed": 1 if human_reviewed else 0,
                    "final_outcome": final_outcome,
                    "is_false_positive": 0 if true_positive else 1,
                    "created_at": ts.isoformat()
                })
                flag_id += 1

            interaction_id += 1

    return pd.DataFrame(interactions), pd.DataFrame(flags)


def create_database():
    """Create SQLite database and load all tables."""
    os.makedirs("data", exist_ok=True)

    if os.path.exists(DB_PATH):
        os.remove(DB_PATH)

    print("Generating users...")
    users_df = generate_users()

    print("Generating sessions...")
    sessions_df = generate_sessions(users_df)

    print("Generating interactions and flags...")
    interactions_df, flags_df = generate_interactions(sessions_df, users_df)

    print(f"\nData summary:")
    print(f"  Users:        {len(users_df):,}")
    print(f"  Sessions:     {len(sessions_df):,}")
    print(f"  Interactions: {len(interactions_df):,}")
    print(f"  Flags:        {len(flags_df):,}")
    print(f"  Flag rate:    {len(flags_df)/len(interactions_df):.2%}")

    conn = sqlite3.connect(DB_PATH)

    users_df.to_sql("users", conn, if_exists="replace", index=False)
    sessions_df.to_sql("sessions", conn, if_exists="replace", index=False)
    interactions_df.to_sql("interactions", conn, if_exists="replace", index=False)
    flags_df.to_sql("flags", conn, if_exists="replace", index=False)

    # Create indexes for query performance
    cursor = conn.cursor()
    cursor.execute("CREATE INDEX idx_interactions_user ON interactions(user_id)")
    cursor.execute("CREATE INDEX idx_interactions_session ON interactions(session_id)")
    cursor.execute("CREATE INDEX idx_interactions_ts ON interactions(timestamp)")
    cursor.execute("CREATE INDEX idx_flags_user ON flags(user_id)")
    cursor.execute("CREATE INDEX idx_flags_interaction ON flags(interaction_id)")
    cursor.execute("CREATE INDEX idx_sessions_user ON sessions(user_id)")
    conn.commit()
    conn.close()

    print(f"\nDatabase created at: {DB_PATH}")
    return users_df, sessions_df, interactions_df, flags_df


if __name__ == "__main__":
    create_database()