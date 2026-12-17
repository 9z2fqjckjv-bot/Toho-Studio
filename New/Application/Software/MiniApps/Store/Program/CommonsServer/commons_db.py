#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
TohoStudio Open Commons - Core Database, Ed25519 Signing & CAS Storage Engine
- Runs immediately with SQLite WAL + FTS5 + 2GB mmap RAM cache (Phase 1)
- Supports Ed25519 snapshot/delta signing & extension code signing (compatible with macOS CryptoKit)
- Implements SHA-256 Content-Addressable Storage (CAS) & Hash-Chain Delivery Audit Logs
"""

import os
import json
import zlib
import time
import shutil
import sqlite3
import hashlib
import threading
from datetime import datetime, timezone
from typing import Dict, Any, List, Optional, Tuple

BASE_DIR = os.environ.get("COMMONS_BASE_DIR", os.path.dirname(os.path.abspath(__file__)))
STORAGE_ROOT = os.environ.get("COMMONS_STORAGE_ROOT", os.path.join(BASE_DIR, "storage"))
DB_PATH = os.environ.get("COMMONS_DB_PATH", os.path.join(STORAGE_ROOT, "db", "open_commons.db"))
QUARANTINE_DIR = os.environ.get("COMMONS_QUARANTINE_DIR", os.path.join(STORAGE_ROOT, "quarantine"))
VAULT_DIR = os.environ.get("COMMONS_VAULT_DIR", os.path.join(STORAGE_ROOT, "vault"))
SNAPSHOT_DIR = os.environ.get("COMMONS_SNAPSHOT_DIR", os.path.join(STORAGE_ROOT, "snapshots"))

for d in (os.path.dirname(DB_PATH), QUARANTINE_DIR, VAULT_DIR, SNAPSHOT_DIR):
    os.makedirs(d, exist_ok=True)

def _load_or_create_secret(env_name: str, filename: str, nbytes: int = 32) -> str:
    val = os.environ.get(env_name, "").strip()
    if val:
        return val
    key_path = os.path.join(STORAGE_ROOT, filename)
    if os.path.exists(key_path):
        with open(key_path, "r", encoding="utf-8") as f:
            return f.read().strip()
    import secrets
    val = secrets.token_hex(nbytes)
    with open(key_path, "w", encoding="utf-8") as f:
        f.write(val)
    os.chmod(key_path, 0o600)
    return val


SEED_HEX = _load_or_create_secret("COMMONS_ED25519_SEED_HEX", ".ed25519_seed.hex", 32)

try:
    from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
    from cryptography.hazmat.primitives import serialization

    _PRIV_KEY = Ed25519PrivateKey.from_private_bytes(bytes.fromhex(SEED_HEX[:64]))
    PUBLIC_KEY_HEX = _PRIV_KEY.public_key().public_bytes(
        encoding=serialization.Encoding.Raw,
        format=serialization.PublicFormat.Raw,
    ).hex()

    def sign_bytes_ed25519(payload: bytes) -> str:
        return _PRIV_KEY.sign(payload).hex()

except ImportError:
    # Pure-Python RFC 8032 Ed25519 fallback (bit-for-bit identical to CryptoKit & OpenSSL)
    _B = 256
    _Q = 2**255 - 19
    _L = 2**252 + 27742317777372353535851937790883648493
    _D = -121665 * pow(121666, _Q - 2, _Q) % _Q
    _I = pow(2, (_Q - 1) // 4, _Q)

    def _xrecover(y: int) -> int:
        xx = (y * y - 1) * pow(_D * y * y + 1, _Q - 2, _Q) % _Q
        x = pow(xx, (_Q + 3) // 8, _Q)
        if (x * x - xx) % _Q != 0:
            x = (x * _I) % _Q
        if x % 2 != 0:
            x = _Q - x
        return x

    _BY = 4 * pow(5, _Q - 2, _Q) % _Q
    _BX = _xrecover(_BY)
    _BASE = (_BX % _Q, _BY % _Q, 1, (_BX * _BY) % _Q)

    def _edwards_add(p, q):
        x1, y1, z1, t1 = p
        x2, y2, z2, t2 = q
        a = (y1 - x1) * (y2 - x2) % _Q
        b = (y1 + x1) * (y2 + x2) % _Q
        c = t1 * 2 * _D * t2 % _Q
        d = z1 * 2 * z2 % _Q
        e = (b - a) % _Q
        f = (d - c) % _Q
        g = (d + c) % _Q
        h = (b + a) % _Q
        return (e * f % _Q, g * h % _Q, f * g % _Q, e * h % _Q)

    def _scalarmult(p, e: int):
        res = (0, 1, 1, 0)
        cur = p
        while e > 0:
            if e & 1:
                res = _edwards_add(res, cur)
            cur = _edwards_add(cur, cur)
            e >>= 1
        return res

    def _encodepoint(p) -> bytes:
        x, y, z, _ = p
        zi = pow(z, _Q - 2, _Q)
        x = (x * zi) % _Q
        y = (y * zi) % _Q
        out = bytearray(y.to_bytes(32, "little"))
        out[31] |= (x & 1) << 7
        return bytes(out)

    _SEED_BYTES = bytes.fromhex(SEED_HEX[:64])
    _H = hashlib.sha512(_SEED_BYTES).digest()
    _A = int.from_bytes(_H[:32], "little")
    _A &= (1 << 254) - 8
    _A |= 1 << 254
    _PUB_BYTES = _encodepoint(_scalarmult(_BASE, _A))
    PUBLIC_KEY_HEX = _PUB_BYTES.hex()

    def sign_bytes_ed25519(payload: bytes) -> str:
        r = int.from_bytes(hashlib.sha512(_H[32:] + payload).digest(), "little") % _L
        R = _encodepoint(_scalarmult(_BASE, r))
        k = int.from_bytes(hashlib.sha512(R + _PUB_BYTES + payload).digest(), "little") % _L
        S = ((r + k * _A) % _L).to_bytes(32, "little")
        return (R + S).hex()

# Client HMAC shared key for authenticating genuine TohoStudio macOS clients
CLIENT_HMAC_SECRET = _load_or_create_secret("COMMONS_CLIENT_HMAC_SECRET", ".client_hmac_secret", 32)

_DB_WRITE_LOCK = threading.Lock()


def utc_iso() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def sign_code_package(ts_id: str, semver: str, blob_sha256: str) -> str:
    msg = f"TOHO-CODE-SIG-V1|{ts_id}|{semver}|{blob_sha256}".encode("utf-8")
    return sign_bytes_ed25519(msg)


def compress_raw_deflate(data: bytes) -> bytes:
    """Raw deflate stream compatible with Apple Compression framework (.zlib) and Python zlib (-15)."""
    compressor = zlib.compressobj(level=6, method=zlib.DEFLATED, wbits=-15)
    return compressor.compress(data) + compressor.flush()


def get_conn() -> sqlite3.Connection:
    conn = sqlite3.connect(DB_PATH, timeout=20.0)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA journal_mode=WAL;")
    conn.execute("PRAGMA synchronous=NORMAL;")
    conn.execute("PRAGMA foreign_keys=ON;")
    conn.execute("PRAGMA temp_store=MEMORY;")
    conn.execute("PRAGMA cache_size=-262144;")   # ~256MB page cache per connection
    conn.execute("PRAGMA mmap_size=2147483648;")  # 2GB memory-mapped I/O
    return conn


def init_commons_db() -> None:
    with _DB_WRITE_LOCK, get_conn() as conn:
        conn.executescript(
            """
            CREATE TABLE IF NOT EXISTS meta_counters (
                name TEXT PRIMARY KEY,
                val INTEGER NOT NULL
            );
            INSERT OR IGNORE INTO meta_counters (name, val) VALUES ('ts_id_seq', 0);
            INSERT OR IGNORE INTO meta_counters (name, val) VALUES ('catalog_seq', 0);

            CREATE TABLE IF NOT EXISTS cas_blobs (
                sha256_hash TEXT PRIMARY KEY,
                size_bytes INTEGER NOT NULL,
                vault_rel_path TEXT NOT NULL,
                mime_type TEXT NOT NULL,
                ref_count INTEGER NOT NULL DEFAULT 1,
                created_at TEXT NOT NULL
            );

            CREATE TABLE IF NOT EXISTS commons_items (
                ts_id TEXT PRIMARY KEY,
                owner_user_id TEXT NOT NULL,
                creator_name TEXT NOT NULL,
                asset_kind TEXT NOT NULL,
                target_software TEXT NOT NULL,
                pricing_type TEXT NOT NULL DEFAULT 'free_open',
                price_jpy INTEGER NOT NULL DEFAULT 0,
                review_status TEXT NOT NULL DEFAULT 'AI_CHECKED',
                title TEXT NOT NULL,
                description TEXT NOT NULL,
                tags_json TEXT NOT NULL DEFAULT '[]',
                spec_meta_json TEXT NOT NULL DEFAULT '{}',
                latest_version TEXT NOT NULL DEFAULT '1.0.0',
                latest_sha256 TEXT,
                file_name TEXT NOT NULL DEFAULT '',
                file_size_bytes INTEGER NOT NULL DEFAULT 0,
                ed25519_code_sig TEXT,
                ai_risk_score INTEGER NOT NULL DEFAULT 0,
                ai_review_note TEXT NOT NULL DEFAULT '',
                clamav_status TEXT NOT NULL DEFAULT '',
                downloads_count INTEGER NOT NULL DEFAULT 0,
                catalog_seq INTEGER NOT NULL DEFAULT 0,
                created_at TEXT NOT NULL,
                updated_at TEXT NOT NULL
            );

            CREATE VIRTUAL TABLE IF NOT EXISTS commons_fts USING fts5(
                ts_id UNINDEXED,
                title,
                description,
                tags_text,
                creator_name,
                tokenize='trigram'
            );

            CREATE TABLE IF NOT EXISTS item_licenses (
                ts_id TEXT PRIMARY KEY REFERENCES commons_items(ts_id) ON DELETE CASCADE,
                usage_scope TEXT NOT NULL DEFAULT 'anywhere',
                citation_rule TEXT NOT NULL DEFAULT 'recommended',
                credit_rule TEXT NOT NULL DEFAULT 'recommended',
                monetization_personal TEXT NOT NULL DEFAULT 'ok',
                monetization_corp TEXT NOT NULL DEFAULT 'permission',
                custom_rule_text TEXT NOT NULL DEFAULT ''
            );

            CREATE TABLE IF NOT EXISTS item_citations (
                parent_ts_id TEXT NOT NULL,
                child_ts_id TEXT NOT NULL,
                creator_notified INTEGER NOT NULL DEFAULT 0,
                registered_at TEXT NOT NULL,
                PRIMARY KEY (parent_ts_id, child_ts_id)
            );

            CREATE TABLE IF NOT EXISTS catalog_changelog (
                seq_id INTEGER PRIMARY KEY,
                ts_id TEXT NOT NULL,
                op_type TEXT NOT NULL,
                item_json TEXT,
                changed_at TEXT NOT NULL
            );

            CREATE TABLE IF NOT EXISTS upload_sessions (
                session_id TEXT PRIMARY KEY,
                owner_user_id TEXT NOT NULL,
                creator_name TEXT NOT NULL,
                device_uuid TEXT NOT NULL,
                title TEXT NOT NULL,
                description TEXT NOT NULL,
                asset_kind TEXT NOT NULL,
                target_software TEXT NOT NULL,
                pricing_type TEXT NOT NULL,
                price_jpy INTEGER NOT NULL,
                file_name TEXT NOT NULL,
                expected_size INTEGER NOT NULL,
                expected_sha256 TEXT NOT NULL,
                received_bytes INTEGER NOT NULL DEFAULT 0,
                tags_json TEXT NOT NULL DEFAULT '[]',
                license_json TEXT NOT NULL DEFAULT '{}',
                parent_ids_json TEXT NOT NULL DEFAULT '[]',
                spec_meta_json TEXT NOT NULL DEFAULT '{}',
                temp_path TEXT NOT NULL,
                status TEXT NOT NULL DEFAULT 'UPLOADING',
                created_at TEXT NOT NULL
            );

            CREATE TABLE IF NOT EXISTS delivery_audit_logs (
                log_id INTEGER PRIMARY KEY AUTOINCREMENT,
                ts_id TEXT NOT NULL,
                downloader_user_id TEXT NOT NULL,
                device_hardware_uuid TEXT NOT NULL,
                remote_ip TEXT NOT NULL,
                access_type TEXT NOT NULL,
                prev_log_hash TEXT NOT NULL,
                entry_hash TEXT NOT NULL,
                delivered_at TEXT NOT NULL
            );

            CREATE TABLE IF NOT EXISTS banned_entities (
                entity_key TEXT PRIMARY KEY, -- 'uuid:<id>' or 'ip:<ip>' or 'user:<id>'
                reason TEXT NOT NULL,
                banned_at TEXT NOT NULL
            );

            CREATE TABLE IF NOT EXISTS user_entitlements (
                user_id TEXT NOT NULL,
                ts_id TEXT NOT NULL,
                grant_type TEXT NOT NULL, -- 'purchased' | 'trial_ad_ticket' | 'partner_pass'
                expires_at TEXT,
                granted_at TEXT NOT NULL,
                PRIMARY KEY (user_id, ts_id)
            );

            CREATE TABLE IF NOT EXISTS users (
                user_id TEXT PRIMARY KEY,
                google_sub TEXT UNIQUE,
                email TEXT,
                account_type TEXT NOT NULL DEFAULT 'Google',
                hd TEXT,
                role TEXT NOT NULL DEFAULT 'user',
                created_at TEXT NOT NULL,
                updated_at TEXT NOT NULL
            );

            CREATE TABLE IF NOT EXISTS auth_sessions (
                token_hash TEXT PRIMARY KEY,
                user_id TEXT NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
                expires_at TEXT NOT NULL,
                revoked INTEGER NOT NULL DEFAULT 0,
                created_at TEXT NOT NULL
            );
            CREATE INDEX IF NOT EXISTS idx_commons_auth_sessions_user ON auth_sessions(user_id);
            """
        )

    _seed_initial_catalog_if_empty()


def _next_counter(conn: sqlite3.Connection, name: str) -> int:
    conn.execute("UPDATE meta_counters SET val = val + 1 WHERE name = ?", (name,))
    row = conn.execute("SELECT val FROM meta_counters WHERE name = ?", (name,)).fetchone()
    return int(row["val"])


def store_blob_in_vault(src_path: str, sha256_hex: str, mime_type: str, size_bytes: int, conn: sqlite3.Connection) -> str:
    existing = conn.execute("SELECT vault_rel_path FROM cas_blobs WHERE sha256_hash = ?", (sha256_hex,)).fetchone()
    if existing:
        conn.execute("UPDATE cas_blobs SET ref_count = ref_count + 1 WHERE sha256_hash = ?", (sha256_hex,))
        if os.path.exists(src_path):
            os.remove(src_path)
        return existing["vault_rel_path"]

    rel_dir = os.path.join(sha256_hex[:2], sha256_hex[2:4])
    abs_dir = os.path.join(VAULT_DIR, rel_dir)
    os.makedirs(abs_dir, exist_ok=True)
    rel_path = os.path.join(rel_dir, f"{sha256_hex}.blob")
    abs_path = os.path.join(VAULT_DIR, rel_path)
    shutil.move(src_path, abs_path)
    conn.execute(
        """
        INSERT INTO cas_blobs (sha256_hash, size_bytes, vault_rel_path, mime_type, ref_count, created_at)
        VALUES (?, ?, ?, ?, 1, ?)
        """,
        (sha256_hex, size_bytes, rel_path, mime_type, utc_iso()),
    )
    return rel_path


def serialize_item_dict(conn: sqlite3.Connection, row: sqlite3.Row) -> Dict[str, Any]:
    lic = conn.execute("SELECT * FROM item_licenses WHERE ts_id = ?", (row["ts_id"],)).fetchone()
    parents = [
        r["parent_ts_id"]
        for r in conn.execute("SELECT parent_ts_id FROM item_citations WHERE child_ts_id = ?", (row["ts_id"],)).fetchall()
    ]
    children_count = conn.execute(
        "SELECT COUNT(*) AS cnt FROM item_citations WHERE parent_ts_id = ?", (row["ts_id"],)
    ).fetchone()["cnt"]

    return {
        "ts_id": row["ts_id"],
        "owner_user_id": row["owner_user_id"],
        "creator_name": row["creator_name"],
        "asset_kind": row["asset_kind"],
        "target_software": row["target_software"],
        "pricing_type": row["pricing_type"],
        "price_jpy": row["price_jpy"],
        "review_status": row["review_status"],
        "title": row["title"],
        "description": row["description"],
        "tags": json.loads(row["tags_json"] or "[]"),
        "spec_meta": json.loads(row["spec_meta_json"] or "{}"),
        "latest_version": row["latest_version"],
        "sha256": row["latest_sha256"] or "",
        "file_name": row["file_name"],
        "file_size_bytes": row["file_size_bytes"],
        "ed25519_code_sig": row["ed25519_code_sig"],
        "downloads_count": row["downloads_count"],
        "catalog_seq": row["catalog_seq"],
        "parent_ts_ids": parents,
        "children_count": children_count,
        "license": {
            "usage_scope": lic["usage_scope"] if lic else "anywhere",
            "citation_rule": lic["citation_rule"] if lic else "recommended",
            "credit_rule": lic["credit_rule"] if lic else "recommended",
            "monetization_personal": lic["monetization_personal"] if lic else "ok",
            "monetization_corp": lic["monetization_corp"] if lic else "permission",
            "custom_rule_text": lic["custom_rule_text"] if lic else "",
        },
        "updated_at": row["updated_at"],
    }


def _sync_fts(conn: sqlite3.Connection, ts_id: str) -> None:
    conn.execute("DELETE FROM commons_fts WHERE ts_id = ?", (ts_id,))
    row = conn.execute("SELECT * FROM commons_items WHERE ts_id = ?", (ts_id,)).fetchone()
    if row and row["review_status"] == "APPROVED":
        tags_str = " ".join(json.loads(row["tags_json"] or "[]"))
        conn.execute(
            "INSERT INTO commons_fts (ts_id, title, description, tags_text, creator_name) VALUES (?, ?, ?, ?, ?)",
            (ts_id, f"{ts_id} {row['title']}", row["description"], tags_str, row["creator_name"]),
        )


def rebuild_signed_snapshot(conn: Optional[sqlite3.Connection] = None) -> Dict[str, Any]:
    """Builds canonical JSON catalog + raw-deflate snapshot signed by server Ed25519 private key."""
    own_conn = conn is None
    if own_conn:
        conn = get_conn()
    try:
        seq_row = conn.execute("SELECT val FROM meta_counters WHERE name = 'catalog_seq'").fetchone()
        current_seq = int(seq_row["val"]) if seq_row else 0
        rows = conn.execute(
            "SELECT * FROM commons_items WHERE review_status = 'APPROVED' ORDER BY catalog_seq DESC"
        ).fetchall()
        items = [serialize_item_dict(conn, r) for r in rows]

        payload_obj = {
            "schema_version": "3.0",
            "catalog_seq": current_seq,
            "generated_at": utc_iso(),
            "items_count": len(items),
            "items": items,
        }
        canonical_bytes = json.dumps(payload_obj, ensure_ascii=False, separators=(",", ":"), sort_keys=True).encode("utf-8")
        sig_hex = sign_bytes_ed25519(canonical_bytes)
        sha256_hex = hashlib.sha256(canonical_bytes).hexdigest()
        compressed = compress_raw_deflate(canonical_bytes)

        snap_path = os.path.join(SNAPSHOT_DIR, "catalog_latest.zlib")
        json_path = os.path.join(SNAPSHOT_DIR, "catalog_latest.json")
        manifest_path = os.path.join(SNAPSHOT_DIR, "manifest.json")

        with open(snap_path, "wb") as f:
            f.write(compressed)
        with open(json_path, "wb") as f:
            f.write(canonical_bytes)

        manifest = {
            "catalog_seq": current_seq,
            "items_count": len(items),
            "ed25519_pubkey_hex": PUBLIC_KEY_HEX,
            "canonical_sha256": sha256_hex,
            "ed25519_signature_hex": sig_hex,
            "uncompressed_bytes": len(canonical_bytes),
            "compressed_bytes": len(compressed),
            "generated_at": payload_obj["generated_at"],
        }
        with open(manifest_path, "w", encoding="utf-8") as f:
            json.dump(manifest, f, ensure_ascii=False, indent=2)
        return manifest
    finally:
        if own_conn and conn is not None:
            conn.close()


def approve_item(ts_id: str) -> Dict[str, Any]:
    with _DB_WRITE_LOCK, get_conn() as conn:
        row = conn.execute("SELECT * FROM commons_items WHERE ts_id = ?", (ts_id,)).fetchone()
        if not row:
            raise KeyError(f"Item {ts_id} not found")

        code_sig = row["ed25519_code_sig"]
        if row["asset_kind"] in ("extension", "base_app", "mini_app") and row["latest_sha256"]:
            code_sig = sign_code_package(ts_id, row["latest_version"], row["latest_sha256"])

        new_seq = _next_counter(conn, "catalog_seq")
        now = utc_iso()
        conn.execute(
            """
            UPDATE commons_items
            SET review_status = 'APPROVED', ed25519_code_sig = ?, catalog_seq = ?, updated_at = ?
            WHERE ts_id = ?
            """,
            (code_sig, new_seq, now, ts_id),
        )
        _sync_fts(conn, ts_id)
        updated_row = conn.execute("SELECT * FROM commons_items WHERE ts_id = ?", (ts_id,)).fetchone()
        item_dict = serialize_item_dict(conn, updated_row)
        conn.execute(
            "INSERT INTO catalog_changelog (seq_id, ts_id, op_type, item_json, changed_at) VALUES (?, ?, 'UPSERT', ?, ?)",
            (new_seq, ts_id, json.dumps(item_dict, ensure_ascii=False), now),
        )
        # Mark parent creators notified
        conn.execute("UPDATE item_citations SET creator_notified = 1 WHERE child_ts_id = ?", (ts_id,))
        manifest = rebuild_signed_snapshot(conn)
        return {"item": item_dict, "manifest": manifest}


def reject_or_suspend_item(ts_id: str, new_status: str, reason: str) -> Dict[str, Any]:
    with _DB_WRITE_LOCK, get_conn() as conn:
        row = conn.execute("SELECT * FROM commons_items WHERE ts_id = ?", (ts_id,)).fetchone()
        if not row:
            raise KeyError(f"Item {ts_id} not found")
        new_seq = _next_counter(conn, "catalog_seq")
        now = utc_iso()
        conn.execute(
            """
            UPDATE commons_items
            SET review_status = ?, ai_review_note = ?, catalog_seq = ?, updated_at = ?
            WHERE ts_id = ?
            """,
            (new_status, reason, new_seq, now, ts_id),
        )
        _sync_fts(conn, ts_id)
        conn.execute(
            "INSERT INTO catalog_changelog (seq_id, ts_id, op_type, item_json, changed_at) VALUES (?, ?, 'REMOVE', NULL, ?)",
            (new_seq, ts_id, now),
        )
        manifest = rebuild_signed_snapshot(conn)
        return {"ts_id": ts_id, "status": new_status, "manifest": manifest}


def append_delivery_audit_log(ts_id: str, user_id: str, device_uuid: str, remote_ip: str, access_type: str) -> Dict[str, Any]:
    with _DB_WRITE_LOCK, get_conn() as conn:
        last = conn.execute("SELECT entry_hash FROM delivery_audit_logs ORDER BY log_id DESC LIMIT 1").fetchone()
        prev_hash = last["entry_hash"] if last else ("0" * 64)
        now = utc_iso()
        raw_record = f"{prev_hash}|{ts_id}|{user_id}|{device_uuid}|{remote_ip}|{access_type}|{now}".encode("utf-8")
        entry_hash = hashlib.sha256(raw_record).hexdigest()
        conn.execute(
            """
            INSERT INTO delivery_audit_logs
            (ts_id, downloader_user_id, device_hardware_uuid, remote_ip, access_type, prev_log_hash, entry_hash, delivered_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (ts_id, user_id, device_uuid, remote_ip, access_type, prev_hash, entry_hash, now),
        )
        conn.execute("UPDATE commons_items SET downloads_count = downloads_count + 1 WHERE ts_id = ?", (ts_id,))
        return {"ts_id": ts_id, "delivered_at": now, "entry_hash": entry_hash}


def verify_audit_hash_chain() -> Dict[str, Any]:
    with get_conn() as conn:
        rows = conn.execute("SELECT * FROM delivery_audit_logs ORDER BY log_id ASC").fetchall()
        expected_prev = "0" * 64
        for r in rows:
            if r["prev_log_hash"] != expected_prev:
                return {"valid": False, "checked_count": len(rows), "broken_at_log_id": r["log_id"]}
            raw = f"{r['prev_log_hash']}|{r['ts_id']}|{r['downloader_user_id']}|{r['device_hardware_uuid']}|{r['remote_ip']}|{r['access_type']}|{r['delivered_at']}".encode("utf-8")
            calc = hashlib.sha256(raw).hexdigest()
            if calc != r["entry_hash"]:
                return {"valid": False, "checked_count": len(rows), "broken_at_log_id": r["log_id"]}
            expected_prev = calc
        return {"valid": True, "checked_count": len(rows), "head_hash": expected_prev}


def _seed_initial_catalog_if_empty() -> None:
    with get_conn() as conn:
        cnt = conn.execute("SELECT COUNT(*) AS cnt FROM commons_items").fetchone()["cnt"]
        if cnt > 0:
            if not os.path.exists(os.path.join(SNAPSHOT_DIR, "manifest.json")):
                rebuild_signed_snapshot(conn)
            return

    seed_items = [
        {
            "owner": "official_tohostudio",
            "creator": "東方スタジオ公式",
            "kind": "image",
            "soft": "MovieMaker",
            "pricing": "free_open",
            "price": 0,
            "title": "紅魔館 大広間・図書館 背景高解像度セット (10枚)",
            "desc": "ムービーメーカー・スライド＆シナリオメーカー・ゲームメーカー共通の16:9高解像度背景パッケージ。",
            "tags": ["東方Project", "紅魔館", "背景", "16:9", "公式素材"],
            "file_name": "koumakan_bg_pack_v1.zip",
            "spec": {"resolution": "1920x1080", "count": 10},
            "scope": "anywhere",
            "citation": "recommended",
            "parents": [],
            "content": b"PK\x03\x04TohoStudioOfficialKoumakanBackgroundPackSamplePayload",
        },
        {
            "owner": "nanndemoya_studio",
            "creator": "何でも屋素材工房",
            "kind": "character_psd",
            "soft": "CharacterMaker",
            "pricing": "free_open",
            "price": 0,
            "title": "博麗霊夢 表情差分32種 PSDTool準拠立ち絵パッケージ",
            "desc": "キャラクターメーカーおよびPSDToolから直接パーツ切替可能なレイヤー構造付き立ち絵データ。",
            "tags": ["博麗霊夢", "立ち絵", "PSD", "PSDTool準拠", "キャラクターメーカー"],
            "file_name": "reimu_tachie_32diff.psd",
            "spec": {"layers": 48, "expressions": 32, "psdtool_ready": True},
            "scope": "ts_not_ai",
            "citation": "required",
            "parents": [],
            "content": b"8BPS\x00\x01TohoStudioReimuPSDLayerSamplePayload",
        },
        {
            "owner": "studio_phantasm",
            "creator": "Studio Phantasm",
            "kind": "bgm",
            "soft": "SoundMaker",
            "pricing": "free_open",
            "price": 0,
            "title": "妖々夢風 和風オーケストラBGM『桜花幻想』ループ対応版",
            "desc": "サウンドメーカーの複数シーン跨ぎBGM挿入に最適化されたシームレスループ音源。",
            "tags": ["BGM", "和風", "オーケストラ", "ループ音源", "東方アレンジ"],
            "file_name": "ouka_gensou_loop.wav",
            "spec": {"bpm": 138, "duration_sec": 124, "loop_start_sec": 12.5},
            "scope": "anywhere",
            "citation": "required",
            "parents": [],
            "content": b"RIFF\x24\x00\x00\x00WAVEfmt TohoStudioSampleBGMWave",
        },
        {
            "owner": "official_tohostudio",
            "creator": "東方スタジオ公式",
            "kind": "se",
            "soft": "SoundMaker",
            "pricing": "free_open",
            "price": 0,
            "title": "ゆっくり茶番・RPG汎用 効果音ベスト50選（決定音・ツッコミ・弾幕SE）",
            "desc": "動画のテンポ出しやゲームメーカーのイベント演出にそのまま使えるクリーン効果音集。",
            "tags": ["SE", "効果音", "ゆっくり実況", "弾幕", "RPG"],
            "file_name": "yukkurise_best50.zip",
            "spec": {"files": 50, "sample_rate": 48000},
            "scope": "anywhere",
            "citation": "none",
            "parents": [],
            "content": b"ID3\x04\x00TohoStudioSoundEffectsSample",
        },
        {
            "owner": "zuyasi",
            "creator": "zuyasi (公式サンプル作品)",
            "kind": "video",
            "soft": "MovieMaker",
            "pricing": "free_open",
            "price": 0,
            "title": "東方惑情録 オープニング演出テンプレート動画＆編集プロジェクト",
            "desc": "紅魔館背景パック(ts0000001)と霊夢立ち絵(ts0000002)、桜花幻想BGM(ts0000003)を引用構築した完成OPテンプレート。",
            "tags": ["オープニング", "動画作品", "テンプレート", "ムービーメーカー"],
            "file_name": "wakujouroku_op_template.mp4",
            "spec": {"fps": 60, "duration_sec": 45, "resolution": "1920x1080"},
            "scope": "ts_only",
            "citation": "required",
            "parents": ["ts0000001", "ts0000002", "ts0000003"],
            "content": b"\x00\x00\x00\x18ftypmp42TohoStudioOpeningMovieSample",
        },
        {
            "owner": "nanndemoya_dev",
            "creator": "何でも屋 拡張開発チーム",
            "kind": "extension",
            "soft": "GameMaker",
            "pricing": "paid",
            "price": 500,
            "title": "弾幕パターン自動生成 Blockly追加ブロック拡張 v1.2",
            "desc": "ゲームメーカーのスライドオブジェクトに渦巻弾・自機狙い弾・レーザー演出を1ブロックで割当できる公式署名済み拡張。",
            "tags": ["追加機能", "Blockly", "弾幕", "ゲームメーカー拡張"],
            "file_name": "danmaku_blockly_ext_v1_2.json",
            "spec": {"min_app_version": "2.9.3", "blocks_added": 14},
            "scope": "ts_only",
            "citation": "optional",
            "parents": [],
            "content": b'{"extension_id":"danmaku_blockly","version":"1.2.0"}',
        },
        {
            "owner": "official_tohostudio",
            "creator": "東方スタジオ公式",
            "kind": "base_app",
            "soft": "SlidesScenarioMaker",
            "pricing": "free_open",
            "price": 0,
            "title": "スライド＆シナリオメーカー 高精度99%話者認識モジュール v3.0",
            "desc": "Keynote・PowerPointスライドから背景・立ち絵・テロップ・発表者ノートを自動分離する内蔵ソフト更新パッケージ。",
            "tags": ["内蔵ソフト", "スライド認識", "Keynote連携", "公式モジュール"],
            "file_name": "slides_scenario_engine_v3.json",
            "spec": {"min_app_version": "3.0.0", "accuracy_spec": "99%"},
            "scope": "ts_only",
            "citation": "none",
            "parents": [],
            "content": b'{"module":"SlidesScenarioMaker","version":"3.0.0"}',
        },
        {
            "owner": "official_tohostudio",
            "creator": "東方スタジオ公式",
            "kind": "mini_app",
            "soft": "MiniApps",
            "pricing": "free_open",
            "price": 0,
            "title": "PolicyChecker ミニソフト 最新プラットフォーム規約辞書パック (2026.11)",
            "desc": "YouTube・ニコニコ動画・Steam・Roblox・Epic Games の表現規約辞書を最新化するミニソフトパッケージ。",
            "tags": ["ミニソフト", "PolicyChecker", "コンプライアンス", "単語フィルター"],
            "file_name": "policy_checker_dict_202611.json",
            "spec": {"dictionary_entries": 1420, "mini_app": "PolicyChecker"},
            "scope": "ts_only",
            "citation": "none",
            "parents": [],
            "content": b'{"mini_app":"PolicyChecker","dict_rev":"2026.11"}',
        },
    ]

    for entry in seed_items:
        with _DB_WRITE_LOCK, get_conn() as conn:
            seq_num = _next_counter(conn, "ts_id_seq")
            ts_id = f"ts{seq_num:07d}"
            raw = entry["content"]
            sha = hashlib.sha256(raw).hexdigest()
            tmp_file = os.path.join(QUARANTINE_DIR, f"seed_{ts_id}.tmp")
            with open(tmp_file, "wb") as f:
                f.write(raw)
            store_blob_in_vault(tmp_file, sha, "application/octet-stream", len(raw), conn)
            now = utc_iso()
            conn.execute(
                """
                INSERT INTO commons_items (
                    ts_id, owner_user_id, creator_name, asset_kind, target_software,
                    pricing_type, price_jpy, review_status, title, description,
                    tags_json, spec_meta_json, latest_version, latest_sha256,
                    file_name, file_size_bytes, ai_risk_score, ai_review_note, clamav_status,
                    created_at, updated_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?, 'QUARANTINED', ?, ?, ?, ?, '1.0.0', ?, ?, ?, 0, '公式初期シード検証済み', 'CLEAN (seed)', ?, ?)
                """,
                (
                    ts_id,
                    entry["owner"],
                    entry["creator"],
                    entry["kind"],
                    entry["soft"],
                    entry["pricing"],
                    entry["price"],
                    entry["title"],
                    entry["desc"],
                    json.dumps(entry["tags"], ensure_ascii=False),
                    json.dumps(entry["spec"], ensure_ascii=False),
                    sha,
                    entry["file_name"],
                    len(raw),
                    now,
                    now,
                ),
            )
            conn.execute(
                """
                INSERT INTO item_licenses (ts_id, usage_scope, citation_rule, credit_rule, monetization_personal, monetization_corp, custom_rule_text)
                VALUES (?, ?, ?, 'recommended', 'ok', 'permission', '')
                """,
                (ts_id, entry["scope"], entry["citation"]),
            )
            for pid in entry["parents"]:
                conn.execute(
                    "INSERT OR IGNORE INTO item_citations (parent_ts_id, child_ts_id, creator_notified, registered_at) VALUES (?, ?, 1, ?)",
                    (pid, ts_id, now),
                )
        approve_item(ts_id)


init_commons_db()
