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

-- ARTEX-EXT(recon) M5: durable distributed reactive recon tables.
CREATE TABLE IF NOT EXISTS ext_recon_wordlists (
    id          bigserial PRIMARY KEY,
    name        text NOT NULL UNIQUE,
    kind        text NOT NULL DEFAULT 'dir',
    path        text NOT NULL DEFAULT '',
    url         text NOT NULL DEFAULT '',
    tier        text NOT NULL DEFAULT 'default'
                CHECK (tier IN ('light','default','deep','full')),
    sha256      text NOT NULL DEFAULT '',
    size_bytes  bigint NOT NULL DEFAULT 0,
    description text NOT NULL DEFAULT '',
    enabled     boolean NOT NULL DEFAULT true,
    created_at  timestamptz NOT NULL DEFAULT now(),
    updated_at  timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS ext_recon_profiles (
    id          bigserial PRIMARY KEY,
    name        text NOT NULL UNIQUE,
    description text NOT NULL DEFAULT '',
    tool_set    jsonb NOT NULL DEFAULT '{}'::jsonb,
    tier        text NOT NULL DEFAULT 'default'
                CHECK (tier IN ('light','default','deep','full')),
    concurrency integer NOT NULL DEFAULT 4,
    rate_limit  integer NOT NULL DEFAULT 50,
    max_depth   integer NOT NULL DEFAULT 2,
    wordlist_id bigint REFERENCES ext_recon_wordlists (id) ON DELETE SET NULL,
    config      jsonb NOT NULL DEFAULT '{}'::jsonb,
    enabled     boolean NOT NULL DEFAULT true,
    created_at  timestamptz NOT NULL DEFAULT now(),
    updated_at  timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS ext_recon_proxies (
    id              bigserial PRIMARY KEY,
    label           text NOT NULL DEFAULT '',
    class           text NOT NULL DEFAULT 'server'
                    CHECK (class IN ('residential','server','mobile','direct')),
    endpoint        text NOT NULL DEFAULT '',
    auth_ref        text NOT NULL DEFAULT '',
    region          text NOT NULL DEFAULT '',
    max_concurrency integer NOT NULL DEFAULT 1,
    health_score    double precision NOT NULL DEFAULT 1.0,
    cooldown_until  timestamptz,
    enabled         boolean NOT NULL DEFAULT true,
    last_checked_at timestamptz,
    last_error      text NOT NULL DEFAULT '',
    created_at      timestamptz NOT NULL DEFAULT now(),
    updated_at      timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS ext_recon_jobs (
    id              bigserial PRIMARY KEY,
    job_type        text NOT NULL,
    target          text NOT NULL DEFAULT '',
    profile_id      bigint,
    profile         text NOT NULL DEFAULT '',
    task_id         text NOT NULL DEFAULT '',
    company_id      bigint NOT NULL DEFAULT 0,
    state           text NOT NULL DEFAULT 'pending'
                    CHECK (state IN ('pending','queued','running','done','failed','cancelled')),
    priority        integer NOT NULL DEFAULT 0,
    attempts        integer NOT NULL DEFAULT 0,
    max_attempts    integer NOT NULL DEFAULT 3,
    next_run        timestamptz NOT NULL DEFAULT now(),
    dedupe_key      text NOT NULL DEFAULT '',
    params          jsonb NOT NULL DEFAULT '{}'::jsonb,
    checkpoint      jsonb NOT NULL DEFAULT '{}'::jsonb,
    budget_requests integer NOT NULL DEFAULT 0,
    budget_used     integer NOT NULL DEFAULT 0,
    worker          text NOT NULL DEFAULT '',
    lease_until     timestamptz,
    last_error      text NOT NULL DEFAULT '',
    source          text NOT NULL DEFAULT '',
    created_at      timestamptz NOT NULL DEFAULT now(),
    updated_at      timestamptz NOT NULL DEFAULT now(),
    started_at      timestamptz,
    finished_at     timestamptz
);
CREATE UNIQUE INDEX IF NOT EXISTS ext_recon_jobs_dedupe_idx
    ON ext_recon_jobs (dedupe_key) WHERE dedupe_key <> '';
CREATE INDEX IF NOT EXISTS ext_recon_jobs_state_next_idx
    ON ext_recon_jobs (state, next_run);
CREATE INDEX IF NOT EXISTS ext_recon_jobs_task_state_idx
    ON ext_recon_jobs (task_id, state);

CREATE TABLE IF NOT EXISTS ext_recon_runs (
    id          bigserial PRIMARY KEY,
    job_id      bigint NOT NULL REFERENCES ext_recon_jobs (id) ON DELETE CASCADE,
    attempt     integer NOT NULL DEFAULT 1,
    tool        text NOT NULL DEFAULT '',
    state       text NOT NULL DEFAULT 'running',
    exit_code   integer NOT NULL DEFAULT 0,
    elapsed_ms  bigint NOT NULL DEFAULT 0,
    items_count integer NOT NULL DEFAULT 0,
    proxy_id    bigint,
    error       text NOT NULL DEFAULT '',
    output      text NOT NULL DEFAULT '',
    started_at  timestamptz,
    finished_at timestamptz,
    created_at  timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS ext_recon_runs_job_idx
    ON ext_recon_runs (job_id, created_at DESC);

CREATE TABLE IF NOT EXISTS ext_recon_results (
    id          bigserial PRIMARY KEY,
    run_id      bigint REFERENCES ext_recon_runs (id) ON DELETE SET NULL,
    job_id      bigint REFERENCES ext_recon_jobs (id) ON DELETE SET NULL,
    task_id     text NOT NULL DEFAULT '',
    company_id  bigint NOT NULL DEFAULT 0,
    result_type text NOT NULL,
    canonical   text NOT NULL,
    target      text NOT NULL DEFAULT '',
    data        jsonb NOT NULL DEFAULT '{}'::jsonb,
    created_at  timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX IF NOT EXISTS ext_recon_results_canonical_idx
    ON ext_recon_results (result_type, canonical, task_id, company_id);
CREATE INDEX IF NOT EXISTS ext_recon_results_job_idx
    ON ext_recon_results (job_id, created_at DESC);

INSERT INTO ext_settings (key, value) VALUES
    ('ext.recon.enabled', 'false'),
    ('ext.recon.max_concurrency', '4'),
    ('ext.recon.upstream.enabled', 'false'),
    ('ext.recon.reactive.enabled', 'true')
ON CONFLICT (key) DO NOTHING;
