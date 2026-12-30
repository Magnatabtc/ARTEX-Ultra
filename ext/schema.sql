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

-- =====================================================================
-- M3: evidence gate, curation, intel miner, redaction/tuning settings
-- =====================================================================
CREATE TABLE IF NOT EXISTS ext_evidence_validations (
    id          bigserial PRIMARY KEY,
    finding_id  bigint NOT NULL DEFAULT 0,
    valid       boolean NOT NULL DEFAULT false,
    gate        text NOT NULL DEFAULT 'pending',
    errors      jsonb NOT NULL DEFAULT '[]'::jsonb,
    checks      jsonb NOT NULL DEFAULT '{}'::jsonb,
    result      jsonb NOT NULL DEFAULT '{}'::jsonb,
    created_at  timestamptz NOT NULL DEFAULT now(),
    updated_at  timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS ext_evidence_validations_finding_idx
    ON ext_evidence_validations (finding_id, created_at DESC);

CREATE TABLE IF NOT EXISTS ext_curation_fingerprints (
    finding_id      bigint PRIMARY KEY,
    task_id         bigint NOT NULL DEFAULT 0,
    route           text NOT NULL DEFAULT '',
    method          text NOT NULL DEFAULT '',
    vulnclass       text NOT NULL DEFAULT '',
    params          jsonb NOT NULL DEFAULT '[]'::jsonb,
    auth_context    text NOT NULL DEFAULT '',
    fingerprint     text NOT NULL DEFAULT '',
    merged_into     bigint,
    raw_http_request  text NOT NULL DEFAULT '',
    raw_http_response text NOT NULL DEFAULT '',
    updated_at      timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS ext_curation_fingerprints_task_idx
    ON ext_curation_fingerprints (task_id, fingerprint);

CREATE TABLE IF NOT EXISTS ext_curation_retests (
    id          bigserial PRIMARY KEY,
    finding_id  bigint NOT NULL,
    status      text NOT NULL DEFAULT 'completed',
    verdict     text NOT NULL DEFAULT '',
    notes       text NOT NULL DEFAULT '',
    run_id      text NOT NULL DEFAULT '',
    created_at  timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS ext_curation_retests_finding_idx
    ON ext_curation_retests (finding_id, created_at DESC);

CREATE TABLE IF NOT EXISTS ext_intel_candidates (
    id          bigserial PRIMARY KEY,
    candidate_key text NOT NULL UNIQUE,
    task_id     text NOT NULL DEFAULT '',
    pattern_id  text NOT NULL DEFAULT '',
    category    text NOT NULL DEFAULT '',
    severity    text NOT NULL DEFAULT '',
    signal      text NOT NULL DEFAULT '',
    excerpt     text NOT NULL DEFAULT '',
    source_kind text NOT NULL DEFAULT '',
    source_id   text NOT NULL DEFAULT '',
    offset      integer NOT NULL DEFAULT 0,
    suggestion  text NOT NULL DEFAULT '',
    status      text NOT NULL DEFAULT 'candidate',
    created_at  timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS ext_intel_candidates_task_idx
    ON ext_intel_candidates (task_id, created_at DESC);

INSERT INTO ext_settings (key, value) VALUES
    ('ext.evidence.enabled', 'false'),
    ('ext.curation.enabled', 'false'),
    ('ext.intel.enabled', 'false'),
    ('ext.redact.enabled', 'false'),
    ('ext.tuning.enabled', 'false')
ON CONFLICT (key) DO NOTHING;
