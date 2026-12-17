#!/usr/bin/env python3
"""
Toho-Studio v3.0.0 — Local_Security_Linux Authentication, Recovery & Paid-Link Daemon.

Specification (MaikingBook/main.md, guide.md, SecurityTools.key, PaidProgram.key):
- Local account store backed by SQLite with PBKDF2-HMAC-SHA256 password hashing.
- Generates a 20-character alphanumeric fallback passcode for every registered account.
- Recovery verification using full name, birthday, phone number, and secret question.
- Manages Paid feature activation symlinks/descriptors for PaidProgram/App_Extension.
- Logs daily telemetry from Virtual Mac and account deletion requests for Rreseter.
- Optional local HTTP API (`--serve --port 8791`) bound strictly to 127.0.0.1.
"""

from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import hmac
import json
import os
import secrets
import sqlite3
import string
from contextlib import contextmanager
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from typing import Any, Dict, List, Optional

DEFAULT_DB_PATH = Path.home() / ".tohostudio_v3" / "local_security_linux.db"
PBKDF2_ITERATIONS = 120_000
PASSCODE_ALPHABET = string.ascii_uppercase + string.digits
PASSCODE_LENGTH = 20


def _utcnow() -> str:
    return dt.datetime.now(dt.timezone.utc).isoformat()


def hash_secret(secret: str, salt_hex: Optional[str] = None) -> tuple[str, str]:
    salt = bytes.fromhex(salt_hex) if salt_hex else secrets.token_bytes(16)
    digest = hashlib.pbkdf2_hmac("sha256", secret.encode("utf-8"), salt, PBKDF2_ITERATIONS)
    return salt.hex(), digest.hex()


def verify_secret(secret: str, salt_hex: str, expected_hash_hex: str) -> bool:
    _, computed = hash_secret(secret, salt_hex)
    return hmac.compare_digest(computed, expected_hash_hex)


def generate_passcode_20() -> str:
    return "".join(secrets.choice(PASSCODE_ALPHABET) for _ in range(PASSCODE_LENGTH))


class LocalSecurityLinuxStore:
    def __init__(self, db_path: Path = DEFAULT_DB_PATH):
        self.db_path = db_path.resolve()
        self.db_path.parent.mkdir(parents=True, exist_ok=True)
        self._init_db()

    @contextmanager
    def _connect(self):
        conn = sqlite3.connect(str(self.db_path))
        conn.row_factory = sqlite3.Row
        try:
            yield conn
            conn.commit()
        finally:
            conn.close()

    def _init_db(self) -> None:
        with self._connect() as conn:
            conn.executescript(
                """
                CREATE TABLE IF NOT EXISTS accounts (
                    user_id TEXT PRIMARY KEY,
                    full_name TEXT NOT NULL,
                    birthday TEXT NOT NULL,
                    phone TEXT NOT NULL,
                    password_salt TEXT NOT NULL,
                    password_hash TEXT NOT NULL,
                    passcode_salt TEXT NOT NULL,
                    passcode_hash TEXT NOT NULL,
                    secret_question TEXT NOT NULL,
                    secret_answer_salt TEXT NOT NULL,
                    secret_answer_hash TEXT NOT NULL,
                    created_at TEXT NOT NULL,
                    updated_at TEXT NOT NULL
                );
                CREATE TABLE IF NOT EXISTS paid_links (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    user_id TEXT NOT NULL,
                    category TEXT NOT NULL,
                    feature_key TEXT NOT NULL,
                    target_path TEXT NOT NULL,
                    status TEXT NOT NULL DEFAULT 'active',
                    updated_at TEXT NOT NULL,
                    UNIQUE(user_id, category, feature_key)
                );
                CREATE TABLE IF NOT EXISTS telemetry_events (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    received_at TEXT NOT NULL,
                    source TEXT NOT NULL,
                    payload_json TEXT NOT NULL
                );
                CREATE TABLE IF NOT EXISTS deletion_requests (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    user_id TEXT NOT NULL,
                    reason TEXT NOT NULL,
                    requested_at TEXT NOT NULL,
                    status TEXT NOT NULL DEFAULT 'pending_review'
                );
                """
            )

    def register_account(
        self,
        user_id: str,
        full_name: str,
        birthday: str,
        phone: str,
        password: str,
        secret_question: str,
        secret_answer: str,
    ) -> Dict[str, Any]:
        passcode = generate_passcode_20()
        pw_salt, pw_hash = hash_secret(password)
        pc_salt, pc_hash = hash_secret(passcode)
        sa_salt, sa_hash = hash_secret(secret_answer.strip().lower())
        now = _utcnow()
        with self._connect() as conn:
            conn.execute(
                """
                INSERT OR REPLACE INTO accounts (
                    user_id, full_name, birthday, phone,
                    password_salt, password_hash,
                    passcode_salt, passcode_hash,
                    secret_question, secret_answer_salt, secret_answer_hash,
                    created_at, updated_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    user_id, full_name, birthday, phone,
                    pw_salt, pw_hash,
                    pc_salt, pc_hash,
                    secret_question, sa_salt, sa_hash,
                    now, now,
                ),
            )
        return {
            "ok": True,
            "user_id": user_id,
            "passcode_20": passcode,
            "created_at": now,
        }

    def authenticate(self, user_id: str, password: Optional[str] = None, passcode: Optional[str] = None) -> Dict[str, Any]:
        with self._connect() as conn:
            row = conn.execute("SELECT * FROM accounts WHERE user_id = ?", (user_id,)).fetchone()
        if not row:
            return {"ok": False, "error": "account_not_found"}

        matched_by: Optional[str] = None
        if password and verify_secret(password, row["password_salt"], row["password_hash"]):
            matched_by = "password"
        elif passcode and verify_secret(passcode.strip().upper(), row["passcode_salt"], row["passcode_hash"]):
            matched_by = "passcode_20"

        if not matched_by:
            return {"ok": False, "error": "invalid_credentials"}

        token = secrets.token_urlsafe(32)
        return {
            "ok": True,
            "user_id": user_id,
            "full_name": row["full_name"],
            "method": matched_by,
            "session_token": token,
            "authenticated_at": _utcnow(),
        }

    def recover_and_reset_password(
        self,
        user_id: str,
        full_name: str,
        birthday: str,
        phone: str,
        secret_answer: str,
        new_password: str,
    ) -> Dict[str, Any]:
        with self._connect() as conn:
            row = conn.execute("SELECT * FROM accounts WHERE user_id = ?", (user_id,)).fetchone()
            if not row:
                return {"ok": False, "error": "account_not_found"}
            if (
                row["full_name"].strip() != full_name.strip()
                or row["birthday"].strip() != birthday.strip()
                or row["phone"].strip() != phone.strip()
                or not verify_secret(secret_answer.strip().lower(), row["secret_answer_salt"], row["secret_answer_hash"])
            ):
                return {"ok": False, "error": "recovery_verification_failed"}

            pw_salt, pw_hash = hash_secret(new_password)
            new_passcode = generate_passcode_20()
            pc_salt, pc_hash = hash_secret(new_passcode)
            now = _utcnow()
            conn.execute(
                """
                UPDATE accounts
                SET password_salt = ?, password_hash = ?,
                    passcode_salt = ?, passcode_hash = ?,
                    updated_at = ?
                WHERE user_id = ?
                """,
                (pw_salt, pw_hash, pc_salt, pc_hash, now, user_id),
            )
        return {"ok": True, "user_id": user_id, "new_passcode_20": new_passcode, "updated_at": now}

    def set_paid_link(self, user_id: str, category: str, feature_key: str, target_path: str, status: str = "active") -> Dict[str, Any]:
        now = _utcnow()
        with self._connect() as conn:
            conn.execute(
                """
                INSERT INTO paid_links (user_id, category, feature_key, target_path, status, updated_at)
                VALUES (?, ?, ?, ?, ?, ?)
                ON CONFLICT(user_id, category, feature_key)
                DO UPDATE SET target_path = excluded.target_path, status = excluded.status, updated_at = excluded.updated_at
                """,
                (user_id, category, feature_key, target_path, status, now),
            )
        return {"ok": True, "user_id": user_id, "category": category, "feature_key": feature_key, "status": status}

    def list_paid_links(self, user_id: str) -> List[Dict[str, Any]]:
        with self._connect() as conn:
            rows = conn.execute(
                "SELECT category, feature_key, target_path, status, updated_at FROM paid_links WHERE user_id = ? ORDER BY category, feature_key",
                (user_id,),
            ).fetchall()
        return [dict(r) for r in rows]

    def ingest_telemetry(self, source: str, payload: Dict[str, Any]) -> Dict[str, Any]:
        now = _utcnow()
        with self._connect() as conn:
            cur = conn.execute(
                "INSERT INTO telemetry_events (received_at, source, payload_json) VALUES (?, ?, ?)",
                (now, source, json.dumps(payload, ensure_ascii=False)),
            )
        return {"ok": True, "event_id": cur.lastrowid, "received_at": now}

    def request_deletion(self, user_id: str, reason: str) -> Dict[str, Any]:
        now = _utcnow()
        with self._connect() as conn:
            cur = conn.execute(
                "INSERT INTO deletion_requests (user_id, reason, requested_at) VALUES (?, ?, ?)",
                (user_id, reason, now),
            )
        return {"ok": True, "request_id": cur.lastrowid, "user_id": user_id, "status": "pending_review"}


def serve_http(store: LocalSecurityLinuxStore, host: str = "127.0.0.1", port: int = 8791) -> None:
    class Handler(BaseHTTPRequestHandler):
        def _send(self, code: int, body: Dict[str, Any]) -> None:
            raw = json.dumps(body, ensure_ascii=False).encode("utf-8")
            self.send_response(code)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(raw)))
            self.end_headers()
            self.wfile.write(raw)

        def do_GET(self) -> None:
            if self.path == "/health":
                self._send(200, {"ok": True, "service": "Local_Security_Linux", "version": "3.0.0"})
            else:
                self._send(404, {"ok": False, "error": "not_found"})

        def do_POST(self) -> None:
            length = int(self.headers.get("Content-Length", "0"))
            body = json.loads(self.rfile.read(length).decode("utf-8") or "{}")
            if self.path == "/v3/auth/login":
                res = store.authenticate(body.get("user_id", ""), body.get("password"), body.get("passcode"))
                self._send(200 if res["ok"] else 401, res)
            elif self.path == "/v3/telemetry":
                res = store.ingest_telemetry(body.get("source", "virtual_mac"), body)
                self._send(200, res)
            elif self.path == "/v3/paid/link":
                res = store.set_paid_link(
                    body["user_id"], body["category"], body["feature_key"], body["target_path"], body.get("status", "active")
                )
                self._send(200, res)
            else:
                self._send(404, {"ok": False, "error": "not_found"})

        def log_message(self, format: str, *args: Any) -> None:
            return

    server = HTTPServer((host, port), Handler)
    print(f"[Local_Security_Linux] Listening on http://{host}:{port}")
    server.serve_forever()


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Toho-Studio v3.0.0 Local_Security_Linux Daemon")
    parser.add_argument("--db", type=Path, default=DEFAULT_DB_PATH)
    sub = parser.add_subparsers(dest="cmd", required=True)

    reg = sub.add_parser("register")
    reg.add_argument("--user-id", required=True)
    reg.add_argument("--full-name", required=True)
    reg.add_argument("--birthday", required=True)
    reg.add_argument("--phone", required=True)
    reg.add_argument("--password", required=True)
    reg.add_argument("--question", required=True)
    reg.add_argument("--answer", required=True)

    auth = sub.add_parser("login")
    auth.add_argument("--user-id", required=True)
    auth.add_argument("--password", default=None)
    auth.add_argument("--passcode", default=None)

    rec = sub.add_parser("recover")
    rec.add_argument("--user-id", required=True)
    rec.add_argument("--full-name", required=True)
    rec.add_argument("--birthday", required=True)
    rec.add_argument("--phone", required=True)
    rec.add_argument("--answer", required=True)
    rec.add_argument("--new-password", required=True)

    pl = sub.add_parser("grant-paid")
    pl.add_argument("--user-id", required=True)
    pl.add_argument("--category", required=True)
    pl.add_argument("--feature-key", required=True)
    pl.add_argument("--target-path", required=True)

    lp = sub.add_parser("list-paid")
    lp.add_argument("--user-id", required=True)

    dl = sub.add_parser("request-deletion")
    dl.add_argument("--user-id", required=True)
    dl.add_argument("--reason", default="user_requested_via_rreseter")

    srv = sub.add_parser("serve")
    srv.add_argument("--host", default="127.0.0.1")
    srv.add_argument("--port", type=int, default=8791)

    args = parser.parse_args(argv)
    store = LocalSecurityLinuxStore(db_path=args.db)

    if args.cmd == "register":
        print(json.dumps(store.register_account(
            args.user_id, args.full_name, args.birthday, args.phone,
            args.password, args.question, args.answer,
        ), ensure_ascii=False))
    elif args.cmd == "login":
        res = store.authenticate(args.user_id, args.password, args.passcode)
        print(json.dumps(res, ensure_ascii=False))
        return 0 if res["ok"] else 1
    elif args.cmd == "recover":
        res = store.recover_and_reset_password(
            args.user_id, args.full_name, args.birthday, args.phone, args.answer, args.new_password
        )
        print(json.dumps(res, ensure_ascii=False))
        return 0 if res["ok"] else 1
    elif args.cmd == "grant-paid":
        print(json.dumps(store.set_paid_link(args.user_id, args.category, args.feature_key, args.target_path), ensure_ascii=False))
    elif args.cmd == "list-paid":
        print(json.dumps(store.list_paid_links(args.user_id), ensure_ascii=False))
    elif args.cmd == "request-deletion":
        print(json.dumps(store.request_deletion(args.user_id, args.reason), ensure_ascii=False))
    elif args.cmd == "serve":
        serve_http(store, host=args.host, port=args.port)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
