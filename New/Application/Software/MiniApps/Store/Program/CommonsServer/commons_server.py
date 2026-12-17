#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
TohoStudio Open Commons - Dedicated Public API Server (Port 8097 -> https://db.nanndemoya.net)
1. /api/v1/commons/* : Cloud-Only Read-Only Search & Citation Tree for Settings Screen (NO DL / NO UL)
2. /api/v1/store/*   : Signed Catalog Snapshot/Delta Sync, Server-Authoritative Checkout & Quarantine Upload for Store App
"""

import os
import hmac
import json
import time
import uuid
import hashlib
import secrets
import threading
from typing import Optional, List, Dict, Any, Tuple

from fastapi import FastAPI, HTTPException, Header, Request, Response
from fastapi.responses import StreamingResponse
from pydantic import BaseModel, Field
import uvicorn

from commons_db import (
    PUBLIC_KEY_HEX,
    CLIENT_HMAC_SECRET,
    QUARANTINE_DIR,
    VAULT_DIR,
    SNAPSHOT_DIR,
    _DB_WRITE_LOCK,
    get_conn,
    utc_iso,
    sign_bytes_ed25519,
    store_blob_in_vault,
    serialize_item_dict,
    rebuild_signed_snapshot,
    append_delivery_audit_log,
    _next_counter,
)
from network_guard import get_wan_policy
from quarantine_pipeline import run_full_quarantine_pipeline

PORT = int(os.environ.get("COMMONS_PUBLIC_PORT", "8097"))
MAX_SINGLE_UPLOAD_BYTES = int(os.environ.get("COMMONS_MAX_UPLOAD_BYTES", str(2 * 1024 * 1024 * 1024)))  # 2GB
MAX_CHUNK_BYTES = 16 * 1024 * 1024  # 16MB max per chunk
GOOGLE_CLIENT_IDS = [c.strip() for c in os.environ.get("TOHO_GOOGLE_CLIENT_IDS", "").split(",") if c.strip()]
NANNDEMOYA_DOMAINS = {"nanndemoya.online", "nanndemoya.net", "nanndemoya.site", "nanndemoya.jp", "nanndemoya.org"}
REQUIRE_USER_AUTH = os.environ.get("COMMONS_REQUIRE_USER_AUTH", "1") == "1"

app = FastAPI(
    title="TohoStudio Open Commons Dedicated Server",
    version="3.0.0",
    docs_url=None,   # Public Swagger disabled to prevent external scraping/probing
    redoc_url=None,
)

# Replay-protection cache & one-time download token store
_NONCE_LOCK = threading.Lock()
_SEEN_NONCES: Dict[str, float] = {}
_DOWNLOAD_TOKENS: Dict[str, Dict[str, Any]] = {}


def _verify_toho_client(
    request: Request,
    x_toho_client: Optional[str],
    x_toho_device_uuid: Optional[str],
    x_toho_timestamp: Optional[str],
    x_toho_nonce: Optional[str],
    x_toho_signature: Optional[str],
    body_bytes: bytes = b"",
) -> Tuple[str, str]:
    """Blocks external browsers, curl, and replay attacks; checks BAN list."""
    remote_ip = request.client.host if request.client else "0.0.0.0"
    if not x_toho_client or not x_toho_client.startswith("TohoStudio-macOS"):
        raise HTTPException(status_code=403, detail="外部ブラウザまたは未認可クライアントからのアクセスは遮断されました。")
    if not x_toho_device_uuid or not x_toho_timestamp or not x_toho_nonce or not x_toho_signature:
        raise HTTPException(status_code=403, detail="端末認証ヘッダが不足しています。")

    try:
        ts_val = int(x_toho_timestamp)
    except ValueError:
        raise HTTPException(status_code=403, detail="不正なタイムスタンプです。")

    now = time.time()
    if abs(now - ts_val) > 300:
        raise HTTPException(status_code=403, detail="リクエスト署名の有効期限(300秒)が切れています。")

    body_sha = hashlib.sha256(body_bytes).hexdigest()
    signing_input = f"{request.method}|{request.url.path}|{x_toho_device_uuid}|{x_toho_timestamp}|{x_toho_nonce}|{body_sha}".encode("utf-8")
    expected_sig = hmac.new(CLIENT_HMAC_SECRET.encode("utf-8"), signing_input, hashlib.sha256).hexdigest()

    if not hmac.compare_digest(expected_sig, x_toho_signature):
        raise HTTPException(status_code=403, detail="クライアントHMAC署名の検証に失敗しました。")

    with _NONCE_LOCK:
        # Evict expired nonces
        expired = [k for k, exp in _SEEN_NONCES.items() if exp < now]
        for k in expired:
            _SEEN_NONCES.pop(k, None)
        if x_toho_nonce in _SEEN_NONCES:
            raise HTTPException(status_code=403, detail="リプレイ攻撃検知: 使用済みNonceです。")
        _SEEN_NONCES[x_toho_nonce] = now + 320.0

    with get_conn() as conn:
        ban = conn.execute(
            "SELECT reason FROM banned_entities WHERE entity_key IN (?, ?)",
            (f"uuid:{x_toho_device_uuid}", f"ip:{remote_ip}"),
        ).fetchone()
        if ban:
            raise HTTPException(status_code=403, detail=f"アクセス制限中: {ban['reason']}")

    return x_toho_device_uuid, remote_ip


# Fix Tuple import typing for runtime annotation safety
from typing import Tuple


def _resolve_bearer_user(authorization: Optional[str], required: bool) -> Optional[Dict[str, Any]]:
    if not authorization or not authorization.startswith("Bearer "):
        if required:
            raise HTTPException(status_code=401, detail="Authorization: Bearer トークンが必要です。")
        return None
    raw_token = authorization.split(" ", 1)[1].strip()
    if not raw_token:
        if required:
            raise HTTPException(status_code=401, detail="認証トークンが空です。")
        return None
    token_hash = hashlib.sha256(raw_token.encode("utf-8")).hexdigest()
    now_iso = utc_iso()
    with get_conn() as conn:
        row = conn.execute(
            """
            SELECT u.* FROM auth_sessions s
            JOIN users u ON s.user_id = u.user_id
            WHERE s.token_hash = ? AND s.revoked = 0 AND s.expires_at > ?
            """,
            (token_hash, now_iso),
        ).fetchone()
        if not row:
            if required:
                raise HTTPException(status_code=401, detail="セッションが無効または期限切れです。")
            return None
        return dict(row)


class CommonsGoogleVerifyRequest(BaseModel):
    id_token: str


@app.post("/api/v1/auth/google/verify")
def verify_commons_google_auth(req: CommonsGoogleVerifyRequest):
    try:
        from google.oauth2 import id_token as google_id_token
        from google.auth.transport import requests as google_requests

        claims = google_id_token.verify_oauth2_token(req.id_token, google_requests.Request())
    except Exception:
        raise HTTPException(status_code=401, detail="Google ID トークンの署名検証に失敗しました。")

    if GOOGLE_CLIENT_IDS and claims.get("aud") not in GOOGLE_CLIENT_IDS:
        raise HTTPException(status_code=401, detail="許可されていない OAuth クライアントIDです。")
    if not claims.get("email_verified"):
        raise HTTPException(status_code=401, detail="メール未確認の Google アカウントです。")

    sub = str(claims.get("sub", "")).strip()
    email = str(claims.get("email", "")).strip().lower()
    hd = str(claims.get("hd", "")).strip().lower()
    if not sub or not email:
        raise HTTPException(status_code=401, detail="ID トークンに sub/email が含まれていません。")

    is_nanndemoya = bool(hd and hd in NANNDEMOYA_DOMAINS and email.endswith("@" + hd))
    account_type = "NanndemoyaCloud" if is_nanndemoya else "Google"
    user_id = f"google:{sub}"
    now_iso = utc_iso()
    from datetime import datetime, timedelta, timezone
    expires_at = (datetime.now(timezone.utc) + timedelta(days=30)).strftime("%Y-%m-%dT%H:%M:%SZ")
    token = secrets.token_urlsafe(32)
    token_hash = hashlib.sha256(token.encode("utf-8")).hexdigest()

    with _DB_WRITE_LOCK, get_conn() as conn:
        conn.execute(
            """
            INSERT INTO users (user_id, google_sub, email, account_type, hd, role, created_at, updated_at)
            VALUES (?, ?, ?, ?, ?, 'user', ?, ?)
            ON CONFLICT(user_id) DO UPDATE SET
                email = excluded.email,
                account_type = excluded.account_type,
                hd = excluded.hd,
                updated_at = excluded.updated_at
            """,
            (user_id, sub, email, account_type, hd or None, now_iso, now_iso),
        )
        conn.execute(
            "INSERT INTO auth_sessions (token_hash, user_id, expires_at, created_at) VALUES (?, ?, ?, ?)",
            (token_hash, user_id, expires_at, now_iso),
        )
    return {"access_token": token, "token_type": "Bearer", "expires_at": expires_at, "user_id": user_id, "account_type": account_type}


# ==============================================================================
# Health (lightweight status for app connectivity check)
# ==============================================================================
@app.get("/health")
def health_check():
    policy = get_wan_policy()
    return {
        "ok": True,
        "service": "tohostudio-commons-server",
        "version": "3.0.0",
        "server_mode": policy["server_mode"],
        "wan_mode": policy["wan_mode"],
        "ed25519_pubkey_hex": PUBLIC_KEY_HEX,
    }


# ==============================================================================
# 1. Settings Screen Router: Cloud-Only Read-Only Search (NO DL / NO UL)
# ==============================================================================
class CommonsSearchRequest(BaseModel):
    query: str = ""
    asset_kind: str = "all"         # all | video | se | bgm | image | character_psd | extension | base_app | mini_app
    target_software: str = "all"    # all | MovieMaker | SoundMaker | CharacterMaker | GameMaker | SlidesScenarioMaker | MiniApps
    usage_scope: str = "all"
    free_only: bool = False
    limit: int = Field(default=40, ge=1, le=100)
    offset: int = Field(default=0, ge=0)


@app.post("/api/v1/commons/search")
async def search_open_commons(
    request: Request,
    x_toho_client: Optional[str] = Header(default=None),
    x_toho_device_uuid: Optional[str] = Header(default=None),
    x_toho_timestamp: Optional[str] = Header(default=None),
    x_toho_nonce: Optional[str] = Header(default=None),
    x_toho_signature: Optional[str] = Header(default=None),
):
    raw_body = await request.body()
    _verify_toho_client(request, x_toho_client, x_toho_device_uuid, x_toho_timestamp, x_toho_nonce, x_toho_signature, raw_body)
    payload = CommonsSearchRequest.model_validate_json(raw_body or b"{}")

    q = payload.query.strip()
    params: List[Any] = []
    where_clauses = ["i.review_status = 'APPROVED'"]

    if payload.asset_kind and payload.asset_kind != "all":
        where_clauses.append("i.asset_kind = ?")
        params.append(payload.asset_kind)

    if payload.target_software and payload.target_software != "all":
        where_clauses.append("(i.target_software = ? OR i.target_software = 'All')")
        params.append(payload.target_software)

    if payload.free_only:
        where_clauses.append("i.price_jpy = 0")

    if payload.usage_scope and payload.usage_scope != "all":
        where_clauses.append("l.usage_scope = ?")
        params.append(payload.usage_scope)

    with get_conn() as conn:
        if len(q) >= 3:
            # FTS5 trigram fast path
            fts_q = '"' + q.replace('"', '""') + '"'
            sql = f"""
                SELECT i.* FROM commons_fts f
                JOIN commons_items i ON i.ts_id = f.ts_id
                LEFT JOIN item_licenses l ON l.ts_id = i.ts_id
                WHERE commons_fts MATCH ? AND {' AND '.join(where_clauses)}
                ORDER BY i.downloads_count DESC, i.catalog_seq DESC
                LIMIT ? OFFSET ?
            """
            rows = conn.execute(sql, [fts_q] + params + [payload.limit, payload.offset]).fetchall()
        elif q:
            # 1-2 char Japanese keyword fallback (still RAM-cached)
            like_q = f"%{q}%"
            where_clauses.append("(i.ts_id LIKE ? OR i.title LIKE ? OR i.description LIKE ? OR i.tags_json LIKE ? OR i.creator_name LIKE ?)")
            params.extend([like_q, like_q, like_q, like_q, like_q])
            sql = f"""
                SELECT i.* FROM commons_items i
                LEFT JOIN item_licenses l ON l.ts_id = i.ts_id
                WHERE {' AND '.join(where_clauses)}
                ORDER BY i.downloads_count DESC, i.catalog_seq DESC
                LIMIT ? OFFSET ?
            """
            rows = conn.execute(sql, params + [payload.limit, payload.offset]).fetchall()
        else:
            sql = f"""
                SELECT i.* FROM commons_items i
                LEFT JOIN item_licenses l ON l.ts_id = i.ts_id
                WHERE {' AND '.join(where_clauses)}
                ORDER BY i.catalog_seq DESC
                LIMIT ? OFFSET ?
            """
            rows = conn.execute(sql, params + [payload.limit, payload.offset]).fetchall()

        total_approved = conn.execute("SELECT COUNT(*) AS c FROM commons_items WHERE review_status = 'APPROVED'").fetchone()["c"]
        items = [serialize_item_dict(conn, r) for r in rows]

    policy = get_wan_policy()
    return {
        "mode": "CLOUD_READ_ONLY",
        "wan_server_mode": policy["server_mode"],
        "total_approved_in_db": total_approved,
        "returned_count": len(items),
        "items": items,
    }


@app.get("/api/v1/commons/tree/{ts_id}")
async def get_citation_tree(
    ts_id: str,
    request: Request,
    x_toho_client: Optional[str] = Header(default=None),
    x_toho_device_uuid: Optional[str] = Header(default=None),
    x_toho_timestamp: Optional[str] = Header(default=None),
    x_toho_nonce: Optional[str] = Header(default=None),
    x_toho_signature: Optional[str] = Header(default=None),
):
    _verify_toho_client(request, x_toho_client, x_toho_device_uuid, x_toho_timestamp, x_toho_nonce, x_toho_signature, b"")
    with get_conn() as conn:
        root = conn.execute("SELECT * FROM commons_items WHERE ts_id = ? AND review_status = 'APPROVED'", (ts_id,)).fetchone()
        if not root:
            raise HTTPException(status_code=404, detail="指定されたコモンズIDは公開されていません。")

        parent_rows = conn.execute(
            """
            SELECT i.* FROM item_citations c
            JOIN commons_items i ON i.ts_id = c.parent_ts_id
            WHERE c.child_ts_id = ? AND i.review_status = 'APPROVED'
            """,
            (ts_id,),
        ).fetchall()

        child_rows = conn.execute(
            """
            SELECT i.* FROM item_citations c
            JOIN commons_items i ON i.ts_id = c.child_ts_id
            WHERE c.parent_ts_id = ? AND i.review_status = 'APPROVED'
            """,
            (ts_id,),
        ).fetchall()

        return {
            "item": serialize_item_dict(conn, root),
            "parents": [serialize_item_dict(conn, r) for r in parent_rows],
            "children": [serialize_item_dict(conn, r) for r in child_rows],
        }


# ==============================================================================
# 2. Store App Router: Signed In-Memory DB Sync, Checkout & Upload
# ==============================================================================
@app.get("/api/v1/store/catalog/manifest")
async def get_store_manifest(
    request: Request,
    x_toho_client: Optional[str] = Header(default=None),
    x_toho_device_uuid: Optional[str] = Header(default=None),
    x_toho_timestamp: Optional[str] = Header(default=None),
    x_toho_nonce: Optional[str] = Header(default=None),
    x_toho_signature: Optional[str] = Header(default=None),
):
    _verify_toho_client(request, x_toho_client, x_toho_device_uuid, x_toho_timestamp, x_toho_nonce, x_toho_signature, b"")
    manifest_path = os.path.join(SNAPSHOT_DIR, "manifest.json")
    if not os.path.exists(manifest_path):
        manifest = rebuild_signed_snapshot()
    else:
        with open(manifest_path, "r", encoding="utf-8") as f:
            manifest = json.load(f)
    manifest["wan_policy"] = get_wan_policy()
    return manifest


@app.get("/api/v1/store/catalog/snapshot")
async def download_signed_store_snapshot(
    request: Request,
    encoding: str = "zlib",
    x_toho_client: Optional[str] = Header(default=None),
    x_toho_device_uuid: Optional[str] = Header(default=None),
    x_toho_timestamp: Optional[str] = Header(default=None),
    x_toho_nonce: Optional[str] = Header(default=None),
    x_toho_signature: Optional[str] = Header(default=None),
):
    _verify_toho_client(request, x_toho_client, x_toho_device_uuid, x_toho_timestamp, x_toho_nonce, x_toho_signature, b"")
    manifest_path = os.path.join(SNAPSHOT_DIR, "manifest.json")
    if not os.path.exists(manifest_path):
        rebuild_signed_snapshot()

    with open(manifest_path, "r", encoding="utf-8") as f:
        manifest = json.load(f)

    target_file = os.path.join(SNAPSHOT_DIR, "catalog_latest.zlib" if encoding == "zlib" else "catalog_latest.json")
    with open(target_file, "rb") as f:
        data = f.read()

    headers = {
        "X-Commons-Seq": str(manifest["catalog_seq"]),
        "X-Commons-Signature": manifest["ed25519_signature_hex"],
        "X-Commons-PubKey": manifest["ed25519_pubkey_hex"],
        "X-Commons-SHA256": manifest["canonical_sha256"],
        "X-Commons-Encoding": encoding,
        "Cache-Control": "no-store",
    }
    media_type = "application/octet-stream" if encoding == "zlib" else "application/json"
    return Response(content=data, media_type=media_type, headers=headers)


@app.get("/api/v1/store/catalog/delta/{from_seq}")
async def download_signed_store_delta(
    from_seq: int,
    request: Request,
    x_toho_client: Optional[str] = Header(default=None),
    x_toho_device_uuid: Optional[str] = Header(default=None),
    x_toho_timestamp: Optional[str] = Header(default=None),
    x_toho_nonce: Optional[str] = Header(default=None),
    x_toho_signature: Optional[str] = Header(default=None),
):
    _verify_toho_client(request, x_toho_client, x_toho_device_uuid, x_toho_timestamp, x_toho_nonce, x_toho_signature, b"")
    with get_conn() as conn:
        current_seq = int(conn.execute("SELECT val FROM meta_counters WHERE name = 'catalog_seq'").fetchone()["val"])
        rows = conn.execute(
            "SELECT * FROM catalog_changelog WHERE seq_id > ? ORDER BY seq_id ASC LIMIT 2000",
            (from_seq,),
        ).fetchall()
        changes = [
            {
                "seq_id": r["seq_id"],
                "ts_id": r["ts_id"],
                "op_type": r["op_type"],
                "item": json.loads(r["item_json"]) if r["item_json"] else None,
            }
            for r in rows
        ]
    delta_obj = {
        "from_seq": from_seq,
        "to_seq": current_seq,
        "changes": changes,
    }
    canonical = json.dumps(delta_obj, ensure_ascii=False, separators=(",", ":"), sort_keys=True).encode("utf-8")
    sig_hex = sign_bytes_ed25519(canonical)
    return Response(
        content=canonical,
        media_type="application/json",
        headers={
            "X-Commons-Seq": str(current_seq),
            "X-Commons-Signature": sig_hex,
            "X-Commons-PubKey": PUBLIC_KEY_HEX,
        },
    )


class StoreCheckoutRequest(BaseModel):
    user_id: str
    trial_ad_ticket_id: Optional[str] = None


@app.post("/api/v1/store/items/{ts_id}/checkout")
async def checkout_store_item(
    ts_id: str,
    request: Request,
    authorization: Optional[str] = Header(default=None),
    x_toho_client: Optional[str] = Header(default=None),
    x_toho_device_uuid: Optional[str] = Header(default=None),
    x_toho_timestamp: Optional[str] = Header(default=None),
    x_toho_nonce: Optional[str] = Header(default=None),
    x_toho_signature: Optional[str] = Header(default=None),
):
    raw_body = await request.body()
    device_uuid, remote_ip = _verify_toho_client(
        request, x_toho_client, x_toho_device_uuid, x_toho_timestamp, x_toho_nonce, x_toho_signature, raw_body
    )
    auth_user = _resolve_bearer_user(authorization, required=REQUIRE_USER_AUTH)
    req = StoreCheckoutRequest.model_validate_json(raw_body or b"{}")
    effective_user_id = auth_user["user_id"] if auth_user else req.user_id
    is_admin = bool(auth_user and auth_user.get("role") == "admin")
    policy = get_wan_policy()

    with get_conn() as conn:
        row = conn.execute("SELECT * FROM commons_items WHERE ts_id = ? AND review_status = 'APPROVED'", (ts_id,)).fetchone()
        if not row:
            raise HTTPException(status_code=404, detail="対象の作品は公開されていません。")

        if not policy["allow_large_downloads"] and row["file_size_bytes"] > policy["max_large_download_bytes"]:
            raise HTTPException(status_code=503, detail=policy["notice"])

        # Server-authoritative entitlement check
        access_type = "free"
        if row["price_jpy"] > 0:
            ent = conn.execute(
                "SELECT grant_type FROM user_entitlements WHERE user_id = ? AND ts_id = ?",
                (effective_user_id, ts_id),
            ).fetchone()
            if ent:
                access_type = ent["grant_type"]
            elif row["owner_user_id"] == effective_user_id or is_admin:
                access_type = "owner_or_admin"
            else:
                raise HTTPException(status_code=402, detail=f"このアイテム（¥{row['price_jpy']}）の入手にはストア決済または認可済みチケットが必要です。")

    audit = append_delivery_audit_log(ts_id, effective_user_id, device_uuid, remote_ip, access_type)
    dl_token = secrets.token_urlsafe(32)
    with _NONCE_LOCK:
        _DOWNLOAD_TOKENS[dl_token] = {
            "ts_id": ts_id,
            "device_uuid": device_uuid,
            "sha256": row["latest_sha256"],
            "file_name": row["file_name"],
            "ed25519_code_sig": row["ed25519_code_sig"],
            "expires_at": time.time() + 180.0,
        }

    return {
        "authorized": True,
        "ts_id": ts_id,
        "download_path": f"/api/v1/store/download/{dl_token}",
        "expires_in_sec": 180,
        "expected_sha256": row["latest_sha256"],
        "ed25519_code_sig": row["ed25519_code_sig"],
        "audit_entry_hash": audit["entry_hash"],
    }


@app.get("/api/v1/store/download/{dl_token}")
async def stream_authorized_download(
    dl_token: str,
    request: Request,
    x_toho_client: Optional[str] = Header(default=None),
    x_toho_device_uuid: Optional[str] = Header(default=None),
    x_toho_timestamp: Optional[str] = Header(default=None),
    x_toho_nonce: Optional[str] = Header(default=None),
    x_toho_signature: Optional[str] = Header(default=None),
):
    device_uuid, _ = _verify_toho_client(
        request, x_toho_client, x_toho_device_uuid, x_toho_timestamp, x_toho_nonce, x_toho_signature, b""
    )
    with _NONCE_LOCK:
        tok = _DOWNLOAD_TOKENS.pop(dl_token, None)
    if not tok or tok["expires_at"] < time.time() or tok["device_uuid"] != device_uuid:
        raise HTTPException(status_code=403, detail="ワンタイムダウンロードトークンが無効または期限切れです。")

    with get_conn() as conn:
        blob = conn.execute("SELECT * FROM cas_blobs WHERE sha256_hash = ?", (tok["sha256"],)).fetchone()
        if not blob:
            raise HTTPException(status_code=404, detail="実体ファイルが見つかりません。")
        abs_path = os.path.join(VAULT_DIR, blob["vault_rel_path"])

    policy = get_wan_policy()
    bytes_per_sec = max(128 * 1024, int((policy["max_dl_mbps_per_conn"] * 1024 * 1024) / 8.0))
    chunk_size = 256 * 1024

    def throttled_reader():
        with open(abs_path, "rb") as f:
            while True:
                t0 = time.monotonic()
                buf = f.read(chunk_size)
                if not buf:
                    break
                yield buf
                elapsed = time.monotonic() - t0
                target_dt = len(buf) / bytes_per_sec
                if target_dt > elapsed:
                    time.sleep(target_dt - elapsed)

    return StreamingResponse(
        throttled_reader(),
        media_type=blob["mime_type"],
        headers={
            "X-Expected-SHA256": tok["sha256"],
            "X-Code-Signature": tok["ed25519_code_sig"] or "",
        },
    )


# ==============================================================================
# 3. Store App Upload -> Quarantine Pipeline
# ==============================================================================
class UploadInitRequest(BaseModel):
    owner_user_id: str
    creator_name: str
    title: str = Field(min_length=2, max_length=120)
    description: str = Field(default="", max_length=4000)
    asset_kind: str
    target_software: str = "All"
    pricing_type: str = "free_open"
    price_jpy: int = Field(default=0, ge=0, le=100000)
    file_name: str
    file_size_bytes: int = Field(gt=0, le=MAX_SINGLE_UPLOAD_BYTES)
    sha256_hex: str = Field(min_length=64, max_length=64)
    tags: List[str] = Field(default_factory=list)
    parent_ts_ids: List[str] = Field(default_factory=list)
    usage_scope: str = "anywhere"
    citation_rule: str = "recommended"
    credit_rule: str = "recommended"
    monetization_personal: str = "ok"
    monetization_corp: str = "permission"
    custom_rule_text: str = ""
    spec_meta: Dict[str, Any] = Field(default_factory=dict)


@app.post("/api/v1/store/upload/init")
async def init_quarantine_upload(
    request: Request,
    authorization: Optional[str] = Header(default=None),
    x_toho_client: Optional[str] = Header(default=None),
    x_toho_device_uuid: Optional[str] = Header(default=None),
    x_toho_timestamp: Optional[str] = Header(default=None),
    x_toho_nonce: Optional[str] = Header(default=None),
    x_toho_signature: Optional[str] = Header(default=None),
):
    raw_body = await request.body()
    device_uuid, _ = _verify_toho_client(
        request, x_toho_client, x_toho_device_uuid, x_toho_timestamp, x_toho_nonce, x_toho_signature, raw_body
    )
    auth_user = _resolve_bearer_user(authorization, required=REQUIRE_USER_AUTH)
    policy = get_wan_policy()
    if not policy["allow_uploads"]:
        raise HTTPException(status_code=503, detail=policy["notice"])

    req = UploadInitRequest.model_validate_json(raw_body)
    if auth_user:
        req.owner_user_id = auth_user["user_id"]
    valid_kinds = {"video", "se", "bgm", "image", "character_psd", "extension", "base_app", "mini_app"}
    if req.asset_kind not in valid_kinds:
        raise HTTPException(status_code=400, detail=f"未対応のアセット種別です: {req.asset_kind}")

    session_id = f"upl_{uuid.uuid4().hex}"
    temp_path = os.path.join(QUARANTINE_DIR, f"{session_id}.part")
    with open(temp_path, "wb"):
        pass

    lic_dict = {
        "usage_scope": req.usage_scope,
        "citation_rule": req.citation_rule,
        "credit_rule": req.credit_rule,
        "monetization_personal": req.monetization_personal,
        "monetization_corp": req.monetization_corp,
        "custom_rule_text": req.custom_rule_text,
    }

    with _DB_WRITE_LOCK, get_conn() as conn:
        conn.execute(
            """
            INSERT INTO upload_sessions (
                session_id, owner_user_id, creator_name, device_uuid, title, description,
                asset_kind, target_software, pricing_type, price_jpy, file_name,
                expected_size, expected_sha256, received_bytes, tags_json, license_json,
                parent_ids_json, spec_meta_json, temp_path, status, created_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0, ?, ?, ?, ?, ?, 'UPLOADING', ?)
            """,
            (
                session_id,
                req.owner_user_id,
                req.creator_name,
                device_uuid,
                req.title,
                req.description,
                req.asset_kind,
                req.target_software,
                req.pricing_type,
                req.price_jpy,
                os.path.basename(req.file_name),
                req.file_size_bytes,
                req.sha256_hex.lower(),
                json.dumps(req.tags, ensure_ascii=False),
                json.dumps(lic_dict, ensure_ascii=False),
                json.dumps(req.parent_ts_ids, ensure_ascii=False),
                json.dumps(req.spec_meta, ensure_ascii=False),
                temp_path,
                utc_iso(),
            ),
        )

    return {
        "session_id": session_id,
        "recommended_chunk_bytes": 4 * 1024 * 1024,
        "status": "READY_FOR_CHUNKS",
    }


@app.put("/api/v1/store/upload/{session_id}/{chunk_index}")
async def upload_quarantine_chunk(
    session_id: str,
    chunk_index: int,
    request: Request,
    x_toho_client: Optional[str] = Header(default=None),
    x_toho_device_uuid: Optional[str] = Header(default=None),
    x_toho_timestamp: Optional[str] = Header(default=None),
    x_toho_nonce: Optional[str] = Header(default=None),
    x_toho_signature: Optional[str] = Header(default=None),
):
    chunk = await request.body()
    device_uuid, _ = _verify_toho_client(
        request, x_toho_client, x_toho_device_uuid, x_toho_timestamp, x_toho_nonce, x_toho_signature, chunk
    )
    if len(chunk) > MAX_CHUNK_BYTES:
        raise HTTPException(status_code=413, detail="チャンクサイズ上限(16MB)を超過しています。")

    with _DB_WRITE_LOCK, get_conn() as conn:
        sess = conn.execute("SELECT * FROM upload_sessions WHERE session_id = ?", (session_id,)).fetchone()
        if not sess or sess["status"] != "UPLOADING" or sess["device_uuid"] != device_uuid:
            raise HTTPException(status_code=404, detail="有効なアップロードセッションが見つかりません。")

        new_total = sess["received_bytes"] + len(chunk)
        if new_total > sess["expected_size"]:
            if os.path.exists(sess["temp_path"]):
                os.remove(sess["temp_path"])
            conn.execute("UPDATE upload_sessions SET status = 'ABORTED_SIZE_OVERFLOW' WHERE session_id = ?", (session_id,))
            raise HTTPException(status_code=400, detail="申告サイズを超過したためアップロードを強制遮断しました。")

        with open(sess["temp_path"], "ab") as f:
            f.write(chunk)
        conn.execute("UPDATE upload_sessions SET received_bytes = ? WHERE session_id = ?", (new_total, session_id))

    return {"session_id": session_id, "chunk_index": chunk_index, "received_bytes": new_total}


@app.post("/api/v1/store/upload/{session_id}/finalize")
async def finalize_quarantine_upload(
    session_id: str,
    request: Request,
    x_toho_client: Optional[str] = Header(default=None),
    x_toho_device_uuid: Optional[str] = Header(default=None),
    x_toho_timestamp: Optional[str] = Header(default=None),
    x_toho_nonce: Optional[str] = Header(default=None),
    x_toho_signature: Optional[str] = Header(default=None),
):
    raw_body = await request.body()
    device_uuid, _ = _verify_toho_client(
        request, x_toho_client, x_toho_device_uuid, x_toho_timestamp, x_toho_nonce, x_toho_signature, raw_body
    )

    with get_conn() as conn:
        sess = conn.execute("SELECT * FROM upload_sessions WHERE session_id = ?", (session_id,)).fetchone()
        if not sess or sess["status"] != "UPLOADING" or sess["device_uuid"] != device_uuid:
            raise HTTPException(status_code=404, detail="有効なアップロードセッションが見つかりません。")
        if sess["received_bytes"] != sess["expected_size"]:
            raise HTTPException(
                status_code=400,
                detail=f"受信バイト数({sess['received_bytes']})が申告サイズ({sess['expected_size']})と一致しません。",
            )

    lic_dict = json.loads(sess["license_json"] or "{}")
    q_res = run_full_quarantine_pipeline(
        file_path=sess["temp_path"],
        file_name=sess["file_name"],
        asset_kind=sess["asset_kind"],
        title=sess["title"],
        description=sess["description"],
        custom_rule=lic_dict.get("custom_rule_text", ""),
    )

    if q_res["sha256"] != sess["expected_sha256"]:
        if os.path.exists(sess["temp_path"]):
            os.remove(sess["temp_path"])
        raise HTTPException(status_code=400, detail="SHA-256ハッシュ不一致（通信破損または改ざん）のため破棄しました。")

    if not q_res["passed_quarantine"]:
        if os.path.exists(sess["temp_path"]):
            os.remove(sess["temp_path"])
        with _DB_WRITE_LOCK, get_conn() as conn:
            conn.execute("UPDATE upload_sessions SET status = 'REJECTED_QUARANTINE' WHERE session_id = ?", (session_id,))
        raise HTTPException(status_code=422, detail=f"自動検疫でブロックされました: {q_res['reject_reason']}")

    with _DB_WRITE_LOCK, get_conn() as conn:
        seq_num = _next_counter(conn, "ts_id_seq")
        ts_id = f"ts{seq_num:07d}"
        store_blob_in_vault(sess["temp_path"], q_res["sha256"], q_res["mime_type"], q_res["size_bytes"], conn)
        now = utc_iso()
        conn.execute(
            """
            INSERT INTO commons_items (
                ts_id, owner_user_id, creator_name, asset_kind, target_software,
                pricing_type, price_jpy, review_status, title, description,
                tags_json, spec_meta_json, latest_version, latest_sha256,
                file_name, file_size_bytes, ai_risk_score, ai_review_note, clamav_status,
                created_at, updated_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, 'AI_CHECKED', ?, ?, ?, ?, '1.0.0', ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                ts_id,
                sess["owner_user_id"],
                sess["creator_name"],
                sess["asset_kind"],
                sess["target_software"],
                sess["pricing_type"],
                sess["price_jpy"],
                sess["title"],
                sess["description"],
                sess["tags_json"],
                sess["spec_meta_json"],
                q_res["sha256"],
                sess["file_name"],
                q_res["size_bytes"],
                q_res["ai_risk_score"],
                q_res["ai_summary"],
                q_res["clamav_status"],
                now,
                now,
            ),
        )
        conn.execute(
            """
            INSERT INTO item_licenses (
                ts_id, usage_scope, citation_rule, credit_rule,
                monetization_personal, monetization_corp, custom_rule_text
            ) VALUES (?, ?, ?, ?, ?, ?, ?)
            """,
            (
                ts_id,
                lic_dict.get("usage_scope", "anywhere"),
                lic_dict.get("citation_rule", "recommended"),
                lic_dict.get("credit_rule", "recommended"),
                lic_dict.get("monetization_personal", "ok"),
                lic_dict.get("monetization_corp", "permission"),
                lic_dict.get("custom_rule_text", ""),
            ),
        )
        for pid in json.loads(sess["parent_ids_json"] or "[]"):
            pid_clean = str(pid).strip()
            if pid_clean:
                conn.execute(
                    "INSERT OR IGNORE INTO item_citations (parent_ts_id, child_ts_id, creator_notified, registered_at) VALUES (?, ?, 0, ?)",
                    (pid_clean, ts_id, now),
                )
        conn.execute("UPDATE upload_sessions SET status = 'QUEUED_FOR_REVIEW' WHERE session_id = ?", (session_id,))

    return {
        "accepted": True,
        "ts_id": ts_id,
        "review_status": "AI_CHECKED",
        "ai_risk_score": q_res["ai_risk_score"],
        "ai_summary": q_res["ai_summary"],
        "message": f"自動検疫を通過し、審査キュー（ID: {ts_id}）に登録されました。「何でも屋」運営管理コンソールでの承認後にストアへ公開されます。",
    }


if __name__ == "__main__":
    uvicorn.run(app, host="0.0.0.0", port=PORT)
