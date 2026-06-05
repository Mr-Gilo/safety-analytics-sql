-- Safety Analytics Database Schema
-- Models an AI platform's user interaction and safety flag data

CREATE TABLE IF NOT EXISTS users (
    user_id         TEXT PRIMARY KEY,
    created_at      TEXT NOT NULL,
    country         TEXT NOT NULL,
    account_type    TEXT NOT NULL,  -- free, pro, enterprise, api
    risk_tier       TEXT NOT NULL,  -- low, medium, high, critical
    is_verified     INTEGER DEFAULT 0,
    prior_violations INTEGER DEFAULT 0
);

CREATE TABLE IF NOT EXISTS sessions (
    session_id              TEXT PRIMARY KEY,
    user_id                 TEXT NOT NULL REFERENCES users(user_id),
    start_time              TEXT NOT NULL,
    end_time                TEXT NOT NULL,
    duration_minutes        INTEGER NOT NULL,
    ip_country              TEXT NOT NULL,
    is_vpn                  INTEGER DEFAULT 0,
    is_suspicious_session   INTEGER DEFAULT 0
);

CREATE TABLE IF NOT EXISTS interactions (
    interaction_id      TEXT PRIMARY KEY,
    session_id          TEXT NOT NULL REFERENCES sessions(session_id),
    user_id             TEXT NOT NULL REFERENCES users(user_id),
    timestamp           TEXT NOT NULL,
    content_category    TEXT NOT NULL,
    is_flagged          INTEGER DEFAULT 0,
    flag_confidence     REAL DEFAULT 0.0,
    response_latency_ms INTEGER
);

CREATE TABLE IF NOT EXISTS flags (
    flag_id         TEXT PRIMARY KEY,
    interaction_id  TEXT NOT NULL REFERENCES interactions(interaction_id),
    user_id         TEXT NOT NULL REFERENCES users(user_id),
    flag_type       TEXT NOT NULL,
    severity        TEXT NOT NULL,  -- low, medium, high, critical
    auto_reviewed   INTEGER DEFAULT 1,
    human_reviewed  INTEGER DEFAULT 0,
    final_outcome   TEXT,           -- confirmed, dismissed_fp, escalated
    is_false_positive INTEGER DEFAULT 0,
    created_at      TEXT NOT NULL
);