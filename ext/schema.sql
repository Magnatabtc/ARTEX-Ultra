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

-- ARTEX-EXT(catalog): curated MCP/tool/skill profiles per agent.
CREATE TABLE IF NOT EXISTS ext_catalog_profiles (
    id          bigserial PRIMARY KEY,
    name        text NOT NULL UNIQUE,
    description text NOT NULL DEFAULT '',
    agent_key   text NOT NULL DEFAULT '',
    tools       jsonb NOT NULL DEFAULT '[]'::jsonb,
    skills      jsonb NOT NULL DEFAULT '[]'::jsonb,
    mcp_servers jsonb NOT NULL DEFAULT '[]'::jsonb,
    enabled     boolean NOT NULL DEFAULT true,
    created_at  timestamptz NOT NULL DEFAULT now(),
    updated_at  timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS ext_catalog_profiles_agent_idx
    ON ext_catalog_profiles (agent_key);

-- ARTEX-EXT(audit): immutable audit export snapshots (optional metadata).
CREATE TABLE IF NOT EXISTS ext_audit_exports (
    id         bigserial PRIMARY KEY,
    kind       text NOT NULL,
    subject_id text NOT NULL DEFAULT '',
    format     text NOT NULL DEFAULT 'json',
    payload    jsonb NOT NULL DEFAULT '{}'::jsonb,
    created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS ext_audit_exports_subject_idx
    ON ext_audit_exports (kind, subject_id, created_at DESC);

-- Kernel/module flags default OFF; rollback is flipping the flag.
INSERT INTO ext_settings (key, value) VALUES
    ('ext.kernel.enabled', 'false'),
    ('ext.executor.enabled', 'false'),
    ('ext.catalog.enabled', 'false'),
    ('ext.audit.enabled', 'false')
ON CONFLICT (key) DO NOTHING;

-- =====================================================================
-- ARTEX-EXT(graph) schema: hints, verified completion, evidence gate,
-- deterministic seeding (M2). Append-only, idempotent.
-- =====================================================================

CREATE TABLE IF NOT EXISTS ext_graph_hints (
    id             bigserial PRIMARY KEY,
    exploration_id bigint NOT NULL REFERENCES explorations(id) ON DELETE CASCADE,
    task_id        bigint,
    node_id        bigint REFERENCES exploration_nodes(id) ON DELETE SET NULL,
    text           text NOT NULL,
    asset_ids      jsonb NOT NULL DEFAULT '[]'::jsonb,
    origin         text NOT NULL DEFAULT 'operator',
    author         text NOT NULL DEFAULT '',
    state          text NOT NULL DEFAULT 'active',
    created_at     timestamptz NOT NULL DEFAULT now(),
    updated_at     timestamptz NOT NULL DEFAULT now(),
    deleted_at     timestamptz
);
CREATE INDEX IF NOT EXISTS ext_graph_hints_exp_idx
    ON ext_graph_hints (exploration_id, created_at DESC);
CREATE INDEX IF NOT EXISTS ext_graph_hints_task_idx
    ON ext_graph_hints (task_id, created_at DESC) WHERE task_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS ext_graph_hints_node_idx
    ON ext_graph_hints (node_id);

CREATE TABLE IF NOT EXISTS ext_graph_validations (
    id          bigserial PRIMARY KEY,
    task_id     bigint NOT NULL,
    scope       text NOT NULL DEFAULT 'completion',
    approved    boolean NOT NULL DEFAULT false,
    validator   text NOT NULL DEFAULT '',
    independent boolean NOT NULL DEFAULT true,
    reason      text NOT NULL DEFAULT '',
    created_at  timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS ext_graph_validations_task_idx
    ON ext_graph_validations (task_id, scope, created_at DESC);

CREATE TABLE IF NOT EXISTS ext_graph_finding_evidence (
    finding_id       bigint PRIMARY KEY REFERENCES findings(id) ON DELETE CASCADE,
    raw_http_request text NOT NULL DEFAULT '',
    raw_http_response text NOT NULL DEFAULT '',
    impact           text NOT NULL DEFAULT '',
    poc_attack       text NOT NULL DEFAULT '',
    poc_control      text NOT NULL DEFAULT '',
    poc_attack_runs  integer NOT NULL DEFAULT 0,
    poc_control_runs integer NOT NULL DEFAULT 0,
    poc_script       text NOT NULL DEFAULT '',
    reproduction_steps text NOT NULL DEFAULT '',
    updated_at       timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS ext_graph_seed_intents (
    id             bigserial PRIMARY KEY,
    exploration_id bigint NOT NULL REFERENCES explorations(id) ON DELETE CASCADE,
    seed_key       text NOT NULL,
    node_id        bigint REFERENCES exploration_nodes(id) ON DELETE SET NULL,
    family         text NOT NULL DEFAULT '',
    surface_key    text NOT NULL DEFAULT '',
    created_at     timestamptz NOT NULL DEFAULT now(),
    UNIQUE (exploration_id, seed_key)
);
CREATE INDEX IF NOT EXISTS ext_graph_seed_intents_exp_idx
    ON ext_graph_seed_intents (exploration_id, created_at DESC);

CREATE TABLE IF NOT EXISTS ext_graph_routes (
    id             bigserial PRIMARY KEY,
    exploration_id bigint NOT NULL REFERENCES explorations(id) ON DELETE CASCADE,
    asset_id       bigint REFERENCES assets(id) ON DELETE SET NULL,
    method         text NOT NULL DEFAULT '',
    path           text NOT NULL DEFAULT '',
    label          text NOT NULL DEFAULT '',
    created_at     timestamptz NOT NULL DEFAULT now(),
    UNIQUE (exploration_id, method, path)
);

INSERT INTO ext_settings (key, value) VALUES
    ('ext.graph.enabled', 'false'),
    ('ext.graph.verify.enabled', 'false'),
    ('ext.graph.seed.enabled', 'false'),
    ('ext.graph.budget.enabled', 'false')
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

-- =====================================================================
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
