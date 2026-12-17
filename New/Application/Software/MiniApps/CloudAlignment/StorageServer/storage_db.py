#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
独自ストレージクラウド用データベース（SQLite WAL）。
- テナント単位（個人1名 / 1組織全体）で外付けHDD/SSD上の保存ルートと容量上限を管理
- ユーザー認証: PBKDF2-HMAC-SHA256（310,000回）によるローカル認証、または Google ID トークン連携
- セッション: access_token / refresh_token のハッシュのみ DB に保存（平文トークンを保持しない）
"""

import hashlib
import hmac
import os
import secrets
import sqlite3
import threading
import time
from pathlib import Path
from typing import Any, Dict, Optional

DEFAULT_DB_PATH = os.environ.get("TOHO_STORAGE_DB", "/var/lib/tohostudio-storage/storage.db")
DEFAULT_STORAGE_ROOT = os.environ.get("TOHO_STORAGE_ROOT", "/Volumes/TohoStorageHDD")
PBKDF2_ITERATIONS = 310_000
ACCESS_TTL_SEC = 3600
REFRESH_TTL_SEC = 30 * 86400

_LOCK = threading.Lock()


def get_conn(db_path: str = DEFAULT_DB_PATH) -> sqlite3.Connection:
    Path(db_path).parent.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(db_path, check_same_thread=False)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA journal_mode=WAL;")
    conn.execute("PRAGMA foreign_keys=ON;")
    return conn


def init_db(db_path: str = DEFAULT_DB_PATH) -> None:
    with _LOCK:
        conn = get_conn(db_path)
        try:
            conn.executescript(
                """
                CREATE TABLE IF NOT EXISTS tenants (
                    tenant_id TEXT PRIMARY KEY,
                    name TEXT NOT NULL,
                    type TEXT NOT NULL CHECK(type IN ('personal', 'organization')),
                    storage_root TEXT NOT NULL,
                    quota_bytes INTEGER NOT NULL,
                    is_active INTEGER NOT NULL DEFAULT 1,
                    created_at INTEGER NOT NULL
                );

                CREATE TABLE IF NOT EXISTS users (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    tenant_id TEXT NOT NULL REFERENCES tenants(tenant_id) ON DELETE CASCADE,
                    username TEXT NOT NULL,
                    display_name TEXT NOT NULL,
                    email TEXT,
                    google_sub TEXT,
                    pw_salt BLOB,
                    pw_hash BLOB,
                    pw_iterations INTEGER NOT NULL DEFAULT 310000,
                    role TEXT NOT NULL DEFAULT 'member' CHECK(role IN ('owner', 'admin', 'member')),
                    is_active INTEGER NOT NULL DEFAULT 1,
                    created_at INTEGER NOT NULL,
                    UNIQUE(tenant_id, username)
                );

                CREATE TABLE IF NOT EXISTS sessions (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
                    access_hash TEXT NOT NULL UNIQUE,
                    refresh_hash TEXT NOT NULL UNIQUE,
                    access_expires_at INTEGER NOT NULL,
                    refresh_expires_at INTEGER NOT NULL,
                    revoked INTEGER NOT NULL DEFAULT 0,
                    created_at INTEGER NOT NULL
                );

                CREATE TABLE IF NOT EXISTS audit_logs (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    ts INTEGER NOT NULL,
                    tenant_id TEXT,
                    username TEXT,
                    action TEXT NOT NULL,
                    detail TEXT
                );
                """
            )
            conn.commit()
        finally:
            conn.close()


def _hash_token(token: str) -> str:
    return hashlib.sha256(token.encode("utf-8")).hexdigest()


def hash_password(password: str, salt: Optional[bytes] = None, iterations: int = PBKDF2_ITERATIONS):
    if salt is None:
        salt = secrets.token_bytes(16)
    digest = hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), salt, iterations, dklen=32)
    return salt, digest, iterations


def verify_password(password: str, salt: bytes, expected_hash: bytes, iterations: int) -> bool:
    actual = hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), salt, iterations, dklen=32)
    return hmac.compare_digest(actual, expected_hash)


def create_tenant(
    tenant_id: str,
    name: str,
    tenant_type: str,
    quota_gb: int,
    storage_root: Optional[str] = None,
    db_path: str = DEFAULT_DB_PATH,
) -> Path:
    root = Path(storage_root) if storage_root else (Path(DEFAULT_STORAGE_ROOT) / tenant_id)
    root.mkdir(parents=True, exist_ok=True)
    with _LOCK:
        conn = get_conn(db_path)
        try:
            conn.execute(
                "INSERT INTO tenants (tenant_id, name, type, storage_root, quota_bytes, created_at) VALUES (?, ?, ?, ?, ?, ?)",
                (tenant_id, name, tenant_type, str(root), int(quota_gb) * 1024 * 1024 * 1024, int(time.time())),
            )
            conn.commit()
        finally:
            conn.close()
    return root


def create_user(
    tenant_id: str,
    username: str,
    display_name: str,
    password: Optional[str] = None,
    email: Optional[str] = None,
    google_sub: Optional[str] = None,
    role: str = "member",
    db_path: str = DEFAULT_DB_PATH,
) -> int:
    salt, pw_hash, iters = (None, None, PBKDF2_ITERATIONS)
    if password is not None:
        salt, pw_hash, iters = hash_password(password)
    with _LOCK:
        conn = get_conn(db_path)
        try:
            cur = conn.execute(
                """
                INSERT INTO users (tenant_id, username, display_name, email, google_sub, pw_salt, pw_hash, pw_iterations, role, created_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (tenant_id, username, display_name, email, google_sub, salt, pw_hash, iters, role, int(time.time())),
            )
            conn.commit()
            return int(cur.lastrowid)
        finally:
            conn.close()


def issue_session(user_id: int, db_path: str = DEFAULT_DB_PATH) -> Dict[str, Any]:
    now = int(time.time())
    access_token = secrets.token_urlsafe(32)
    refresh_token = secrets.token_urlsafe(48)
    with _LOCK:
        conn = get_conn(db_path)
        try:
            conn.execute(
                """
                INSERT INTO sessions (user_id, access_hash, refresh_hash, access_expires_at, refresh_expires_at, created_at)
                VALUES (?, ?, ?, ?, ?, ?)
                """,
                (user_id, _hash_token(access_token), _hash_token(refresh_token), now + ACCESS_TTL_SEC, now + REFRESH_TTL_SEC, now),
            )
            conn.commit()
        finally:
            conn.close()
    return {"access_token": access_token, "refresh_token": refresh_token, "expires_in": ACCESS_TTL_SEC}


def authenticate_local(tenant_id: str, username: str, password: str, db_path: str = DEFAULT_DB_PATH) -> Optional[Dict[str, Any]]:
    conn = get_conn(db_path)
    try:
        row = conn.execute(
            """
            SELECT u.*, t.name AS tenant_name, t.type AS tenant_type, t.storage_root, t.quota_bytes, t.is_active AS tenant_active
            FROM users u JOIN tenants t ON u.tenant_id = t.tenant_id
            WHERE u.tenant_id = ? AND u.username = ? AND u.is_active = 1 AND t.is_active = 1
            """,
            (tenant_id, username),
        ).fetchone()
        if not row or row["pw_salt"] is None or row["pw_hash"] is None:
            return None
        if not verify_password(password, bytes(row["pw_salt"]), bytes(row["pw_hash"]), int(row["pw_iterations"])):
            return None
        return dict(row)
    finally:
        conn.close()


def authenticate_google(tenant_id: str, sub: str, email: str, db_path: str = DEFAULT_DB_PATH) -> Optional[Dict[str, Any]]:
    conn = get_conn(db_path)
    try:
        row = conn.execute(
            """
            SELECT u.*, t.name AS tenant_name, t.type AS tenant_type, t.storage_root, t.quota_bytes, t.is_active AS tenant_active
            FROM users u JOIN tenants t ON u.tenant_id = t.tenant_id
            WHERE u.tenant_id = ? AND u.is_active = 1 AND t.is_active = 1
              AND (u.google_sub = ? OR LOWER(u.email) = LOWER(?))
            """,
            (tenant_id, sub, email),
        ).fetchone()
        if not row:
            return None
        if not row["google_sub"] and sub:
            with _LOCK:
                conn.execute("UPDATE users SET google_sub = ? WHERE id = ?", (sub, row["id"]))
                conn.commit()
        return dict(row)
    finally:
        conn.close()


def lookup_access_token(access_token: str, db_path: str = DEFAULT_DB_PATH) -> Optional[Dict[str, Any]]:
    now = int(time.time())
    conn = get_conn(db_path)
    try:
        row = conn.execute(
            """
            SELECT s.id AS session_id, s.access_expires_at,
                   u.id AS user_id, u.tenant_id, u.username, u.display_name, u.email, u.role,
                   t.name AS tenant_name, t.type AS tenant_type, t.storage_root, t.quota_bytes
            FROM sessions s
            JOIN users u ON s.user_id = u.id
            JOIN tenants t ON u.tenant_id = t.tenant_id
            WHERE s.access_hash = ? AND s.revoked = 0 AND s.access_expires_at > ?
              AND u.is_active = 1 AND t.is_active = 1
            """,
            (_hash_token(access_token), now),
        ).fetchone()
        return dict(row) if row else None
    finally:
        conn.close()


def rotate_refresh_token(refresh_token: str, db_path: str = DEFAULT_DB_PATH) -> Optional[Dict[str, Any]]:
    now = int(time.time())
    with _LOCK:
        conn = get_conn(db_path)
        try:
            row = conn.execute(
                """
                SELECT s.id AS session_id, s.user_id, u.is_active AS user_active, t.is_active AS tenant_active
                FROM sessions s
                JOIN users u ON s.user_id = u.id
                JOIN tenants t ON u.tenant_id = t.tenant_id
                WHERE s.refresh_hash = ? AND s.revoked = 0 AND s.refresh_expires_at > ?
                """,
                (_hash_token(refresh_token), now),
            ).fetchone()
            if not row or not row["user_active"] or not row["tenant_active"]:
                return None
            conn.execute("UPDATE sessions SET revoked = 1 WHERE id = ?", (row["session_id"],))
            conn.commit()
        finally:
            conn.close()
    return issue_session(int(row["user_id"]), db_path=db_path)


def revoke_access_token(access_token: str, db_path: str = DEFAULT_DB_PATH) -> None:
    with _LOCK:
        conn = get_conn(db_path)
        try:
            conn.execute("UPDATE sessions SET revoked = 1 WHERE access_hash = ?", (_hash_token(access_token),))
            conn.commit()
        finally:
            conn.close()


def write_audit(tenant_id: Optional[str], username: Optional[str], action: str, detail: str = "", db_path: str = DEFAULT_DB_PATH) -> None:
    with _LOCK:
        conn = get_conn(db_path)
        try:
            conn.execute(
                "INSERT INTO audit_logs (ts, tenant_id, username, action, detail) VALUES (?, ?, ?, ?, ?)",
                (int(time.time()), tenant_id, username, action, detail[:500]),
            )
            conn.commit()
        finally:
            conn.close()
