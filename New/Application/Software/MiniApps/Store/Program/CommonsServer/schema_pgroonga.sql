-- ============================================================================
-- TohoStudio Open Commons - Production PostgreSQL 17 + PGroonga Schema
-- Target Hardware: 64GB Mac mini (shared_buffers = 16GB) + 24TB CMR HDD
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS pgroonga;

CREATE SEQUENCE IF NOT EXISTS ts_commons_id_seq START WITH 1;
CREATE SEQUENCE IF NOT EXISTS catalog_changelog_seq START WITH 1;

CREATE TABLE IF NOT EXISTS cas_blobs (
    sha256_hash     CHAR(64) PRIMARY KEY,
    size_bytes      BIGINT NOT NULL,
    vault_rel_path  TEXT NOT NULL,
    mime_type       TEXT NOT NULL,
    ref_count       INTEGER NOT NULL DEFAULT 1,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS commons_items (
    ts_id               TEXT PRIMARY KEY,
    owner_user_id       TEXT NOT NULL,
    creator_name        TEXT NOT NULL,
    asset_kind          TEXT NOT NULL, -- video | se | bgm | image | character_psd | extension | base_app | mini_app
    target_software     TEXT NOT NULL, -- MovieMaker | SoundMaker | CharacterMaker | GameMaker | SlidesScenarioMaker | MiniApps | All
    pricing_type        TEXT NOT NULL DEFAULT 'free_open', -- free_open | trial_ad | paid | commercial
    price_jpy           INTEGER NOT NULL DEFAULT 0,
    review_status       TEXT NOT NULL DEFAULT 'AI_CHECKED', -- QUARANTINED | AI_CHECKED | APPROVED | REJECTED | SUSPENDED
    title               TEXT NOT NULL,
    description         TEXT NOT NULL,
    tags_text           TEXT NOT NULL DEFAULT '',
    tags_json           JSONB NOT NULL DEFAULT '[]'::jsonb,
    spec_meta           JSONB NOT NULL DEFAULT '{}'::jsonb,
    latest_version      TEXT NOT NULL DEFAULT '1.0.0',
    latest_sha256       CHAR(64) REFERENCES cas_blobs(sha256_hash),
    file_size_bytes     BIGINT NOT NULL DEFAULT 0,
    ed25519_code_sig    TEXT,
    ai_risk_score       INTEGER NOT NULL DEFAULT 0,
    ai_review_note      TEXT NOT NULL DEFAULT '',
    clamav_status       TEXT NOT NULL DEFAULT '',
    downloads_count     BIGINT NOT NULL DEFAULT 0,
    catalog_seq         BIGINT NOT NULL DEFAULT 0,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Ultra-fast Japanese full-text index via PGroonga (covers 1M+ items in milliseconds)
CREATE INDEX IF NOT EXISTS idx_commons_pgroonga_search
    ON commons_items USING pgroonga (title, description, tags_text, creator_name);

CREATE INDEX IF NOT EXISTS idx_commons_filter
    ON commons_items (review_status, asset_kind, target_software, catalog_seq DESC);

CREATE TABLE IF NOT EXISTS item_licenses (
    ts_id                   TEXT PRIMARY KEY REFERENCES commons_items(ts_id) ON DELETE CASCADE,
    usage_scope             TEXT NOT NULL DEFAULT 'anywhere',
    citation_rule           TEXT NOT NULL DEFAULT 'recommended',
    credit_rule             TEXT NOT NULL DEFAULT 'recommended',
    monetization_personal   TEXT NOT NULL DEFAULT 'ok',
    monetization_corp       TEXT NOT NULL DEFAULT 'permission',
    custom_rule_text        TEXT NOT NULL DEFAULT ''
);

CREATE TABLE IF NOT EXISTS item_citations (
    parent_ts_id        TEXT NOT NULL REFERENCES commons_items(ts_id),
    child_ts_id         TEXT NOT NULL REFERENCES commons_items(ts_id),
    creator_notified    BOOLEAN NOT NULL DEFAULT FALSE,
    registered_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (parent_ts_id, child_ts_id)
);

CREATE INDEX IF NOT EXISTS idx_citations_parent ON item_citations(parent_ts_id);
CREATE INDEX IF NOT EXISTS idx_citations_child ON item_citations(child_ts_id);

CREATE TABLE IF NOT EXISTS catalog_changelog (
    seq_id          BIGINT PRIMARY KEY DEFAULT nextval('catalog_changelog_seq'),
    ts_id           TEXT NOT NULL,
    op_type         TEXT NOT NULL, -- UPSERT | REMOVE
    item_snapshot   JSONB,
    changed_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS delivery_audit_logs (
    log_id                  BIGSERIAL PRIMARY KEY,
    ts_id                   TEXT NOT NULL,
    downloader_user_id      TEXT NOT NULL,
    device_hardware_uuid    TEXT NOT NULL,
    remote_ip               TEXT NOT NULL,
    access_type             TEXT NOT NULL,
    prev_log_hash           CHAR(64) NOT NULL,
    entry_hash              CHAR(64) NOT NULL,
    delivered_at            TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
