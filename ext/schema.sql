-- ARTEX-EXT(kernel) schema. Append-only, idempotent, PostgreSQL.
-- Executed after the upstream db/schema.sql on every boot (see db/db.go hook).
-- Every table is prefixed `ext_` so upstream migrations never collide with it.

CREATE TABLE IF NOT EXISTS ext_settings (
    key        text PRIMARY KEY,
    value      text NOT NULL DEFAULT '',
    updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS ext_events (
    id         bigserial PRIMARY KEY,
    event_type text NOT NULL,
    task_id    text NOT NULL DEFAULT '',
    session_id text NOT NULL DEFAULT '',
    payload    jsonb NOT NULL DEFAULT '{}'::jsonb,
    created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS ext_events_type_created_idx
    ON ext_events (event_type, created_at DESC);
CREATE INDEX IF NOT EXISTS ext_events_task_created_idx
    ON ext_events (task_id, created_at DESC);

CREATE TABLE IF NOT EXISTS ext_executor_profiles (
    id         bigserial PRIMARY KEY,
    name       text NOT NULL UNIQUE,
    adapter    text NOT NULL,
    enabled    boolean NOT NULL DEFAULT true,
    config     jsonb NOT NULL DEFAULT '{}'::jsonb,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS ext_executor_runs (
    id          bigserial PRIMARY KEY,
    session_id  text NOT NULL UNIQUE,
    profile_id  bigint,
    profile     text NOT NULL DEFAULT '',
    task_id     text NOT NULL DEFAULT '',
    intent_id   text NOT NULL DEFAULT '',
    adapter     text NOT NULL DEFAULT '',
    status      text NOT NULL DEFAULT 'pending',
    exit_code   integer NOT NULL DEFAULT 0,
    elapsed_ms  bigint NOT NULL DEFAULT 0,
    spec        jsonb NOT NULL DEFAULT '{}'::jsonb,
    result      jsonb NOT NULL DEFAULT '{}'::jsonb,
    error       text NOT NULL DEFAULT '',
    started_at  timestamptz,
    finished_at timestamptz,
    created_at  timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS ext_executor_runs_task_idx
    ON ext_executor_runs (task_id, created_at DESC);
CREATE INDEX IF NOT EXISTS ext_executor_runs_profile_idx
    ON ext_executor_runs (profile, created_at DESC);

CREATE TABLE IF NOT EXISTS ext_executor_messages (
    id         bigserial PRIMARY KEY,
    run_id     bigint REFERENCES ext_executor_runs (id) ON DELETE CASCADE,
    session_id text NOT NULL DEFAULT '',
    seq        integer NOT NULL DEFAULT 0,
    role       text NOT NULL DEFAULT '',
    kind       text NOT NULL DEFAULT '',
    content    text NOT NULL DEFAULT '',
    created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS ext_executor_messages_run_idx
    ON ext_executor_messages (run_id, seq);

-- Kernel/module flags default OFF; rollback is flipping the flag.
INSERT INTO ext_settings (key, value) VALUES
    ('ext.kernel.enabled', 'false'),
    ('ext.executor.enabled', 'false')
ON CONFLICT (key) DO NOTHING;

-- ARTEX-EXT(policy): M4 hard platform controls (egress scope, rate limits, action caps, audit).
CREATE TABLE IF NOT EXISTS ext_policy_rules (
    id         bigserial PRIMARY KEY,
    scope      text NOT NULL DEFAULT 'global',
    scope_id   text NOT NULL DEFAULT '',
    kind       text NOT NULL,
    value      text NOT NULL,
    note       text NOT NULL DEFAULT '',
    created_at timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX IF NOT EXISTS ext_policy_rules_uniq
    ON ext_policy_rules (scope, scope_id, kind, value);

CREATE TABLE IF NOT EXISTS ext_policy_limits (
    id             bigserial PRIMARY KEY,
    scope          text NOT NULL DEFAULT 'global',
    scope_id       text NOT NULL DEFAULT '',
    target         text NOT NULL DEFAULT '*',
    rate_per_sec   double precision NOT NULL DEFAULT 0,
    burst          integer NOT NULL DEFAULT 0,
    max_concurrent integer NOT NULL DEFAULT 0,
    window_seconds integer NOT NULL DEFAULT 60,
    created_at     timestamptz NOT NULL DEFAULT now(),
    updated_at     timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX IF NOT EXISTS ext_policy_limits_uniq
    ON ext_policy_limits (scope, scope_id, target);

CREATE TABLE IF NOT EXISTS ext_policy_caps (
    id             bigserial PRIMARY KEY,
    scope          text NOT NULL DEFAULT 'global',
    scope_id       text NOT NULL DEFAULT '',
    name           text NOT NULL DEFAULT '',
    metric         text NOT NULL,
    threshold      double precision NOT NULL,
    window_seconds integer NOT NULL DEFAULT 60,
    enabled        boolean NOT NULL DEFAULT true,
    created_at     timestamptz NOT NULL DEFAULT now(),
    updated_at     timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS ext_policy_events (
    id         bigserial PRIMARY KEY,
    event_type text NOT NULL,
    task_id    text NOT NULL DEFAULT '',
    company_id text NOT NULL DEFAULT '',
    target     text NOT NULL DEFAULT '',
    action     text NOT NULL DEFAULT '',
    decision   text NOT NULL,
    reason     text NOT NULL DEFAULT '',
    payload    jsonb NOT NULL DEFAULT '{}'::jsonb,
    created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS ext_policy_events_created_idx
    ON ext_policy_events (created_at DESC);
CREATE INDEX IF NOT EXISTS ext_policy_events_task_idx
    ON ext_policy_events (task_id, created_at DESC);

INSERT INTO ext_settings (key, value) VALUES
    ('ext.policy.enabled', 'false')
ON CONFLICT (key) DO NOTHING;
