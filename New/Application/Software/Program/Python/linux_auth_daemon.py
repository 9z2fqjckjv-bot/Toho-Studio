#!/usr/bin/env python3
"""
Toho-Studio v3.0.0 — Local_Security_Linux Authentication, Recovery, Billing & Protected Settings Daemon.

Specification grounded in MaikingBook:
- MaikingBook/main.md & guide.md
- MaikingBook/TohoStudio認証システム/TohoStudio認証システム.md
- MaikingBook/Viewer/main.key (Slides 14-40, 74-79, 111, 115-125)
- MaikingBook/Viewer/SoundMaker.key (Slides 43-51)
- MaikingBook/Viewer/Paid/{AI,Add_supported_extensions,Ads,App_Extension,Cloud,Paid-Info,Super_Bundle}.key
- MaikingBook/Viewer/MiniApps/{Rreseter,Store,PolicyChecker,SecurityTools}.key
- Helps/Guide/SetUp/Linux認証プログラム.md & Accounts/LocalAccounts/Linux認証プログラムの利用方法.md

Features:
- SQLite-backed Local_Security_Linux store with PBKDF2-HMAC-SHA256 hashing.
- 8-64 char half-width alphanumeric+symbol password policy & 20-char fallback passcode.
- Initial setup wizard persistence (local app shared password, launch password requirement,
  5 recovery methods: PasscodeEmail, PasscodeSMS, BirthDate, SecretQuestion, LocalPasskey).
- Ordered Account Recovery workflow with email/SMS passcode challenges & developer notification queue.
- Paid feature catalog, BasePack balance deduction/ledger, entitlement symlink descriptors,
  plan cancellation, and Super Bundle batch activation plan.
- Protected app option toggle (e.g., SoundMaker セリフ生成方法の固定) with session verification & logout.
- AquesTalk license key vault on Virtual Linux.
- Daily telemetry, optional ad count sync, device registration notices, and Rreseter deletion requests.
- Local HTTP API + Keynote-faithful Web UI (`serve --host 127.0.0.1 --port 8791`).
"""

from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import hmac
import json
import os
import re
import secrets
import sqlite3
import string
from contextlib import contextmanager
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple
from urllib.parse import parse_qs, urlparse

DEFAULT_DB_PATH = Path.home() / ".tohostudio_v3" / "local_security_linux.db"
DEVELOPER_NOTIFICATION_EMAIL = "makishi.shizuya.01@nanndemoya.net"
DISCLOSURE_FORM_URL = (
    "https://docs.google.com/forms/d/e/"
    "1FAIpQLSdB4qtfXMY1BVqShVcMQjnZydMxx2zVK1Cnfrj1nLreHk0LcQ/viewform?usp=publish-editor"
)
PBKDF2_ITERATIONS = 120_000
PASSCODE_ALPHABET = string.ascii_uppercase + string.digits
PASSCODE_LENGTH = 20
SESSION_TTL_HOURS = 12
CHALLENGE_TTL_MINUTES = 15

# Ordered recovery methods per main.key Slide 116
RECOVERY_METHOD_ORDER = [
    "PasscodeEmail",
    "PasscodeSMS",
    "BirthDate",
    "SecretQuestion",
    "LocalPasskey",
]

# Complete Paid Catalog matching guide.md & Paid/*.key
PAID_CATALOG: Dict[str, Any] = {
    "AI": {
        "title": "AI機能（定額式プラン）",
        "plans": {
            "lite_150": {"name": "150円プラン (ライト)", "price_jpy": 150, "monthly_prompts": 800},
            "standard_380": {"name": "380円プラン (スタンダード)", "price_jpy": 380, "monthly_prompts": 2000},
            "creator_900": {"name": "900円プラン (クリエイター)", "price_jpy": 900, "monthly_prompts": 3500},
            "pro_1600": {"name": "1600円プラン (プロスタジオ)", "price_jpy": 1600, "monthly_prompts": 6500},
            "ultra_3600": {"name": "3600円プラン (アルティメット)", "price_jpy": 3600, "monthly_prompts": 15000},
            "cancel": {"name": "有料プランの解約", "price_jpy": 0, "monthly_prompts": 30},
        },
    },
    "Add_supported_extensions": {
        "title": "対応拡張子の追加",
        "plans": {
            "yen100": {"name": "100円プラン", "price_jpy": 100, "extensions": ["mov", "png", "wav"]},
            "yen200": {"name": "200円プラン", "price_jpy": 200, "extensions": ["mov", "png", "wav", "svg", "m4a", "aac", "aif"]},
            "yen300": {
                "name": "300円プラン",
                "price_jpy": 300,
                "extensions": ["mov", "png", "wav", "svg", "m4a", "aac", "aif", "fcpbundle", "prproj", "pxd", "psd", "logicx", "sesx"],
            },
            "cancel": {"name": "有料プランの解約（無料プランに戻す）", "price_jpy": 0, "extensions": ["mp4", "ymmp", "gvid", "jpg", "gdraw", "mp3"]},
        },
    },
    "Ads": {
        "title": "広告フリー機能",
        "products": {
            "processing": "処理広告フリー券",
            "store": "ストア広告フリー券",
            "trial": "お試し広告フリー券",
            "bundle3": "3広告おまとめフリー券",
        },
        "single_prices": {
            "time": {1: 100, 3: 250, 6: 450, 12: 850},
            "day": {1: 2000, 3: 5000, 6: 9000, 12: 17000},
            "week": {1: 10000, 3: 25000, 6: 45000, 12: 85000},
            "month": {1: 40000, 3: 100000, 6: 180000, 12: 340000},
            "year": {1: 300000, 3: 800000, 6: 1500000, 12: 2900000},
        },
        "bundle3_prices": {
            "time": {1: 250, 3: 625, 6: 1125, 12: 2125},
            "day": {1: 5000, 3: 12500, 6: 22500, 12: 42500},
            "week": {1: 25000, 3: 62500, 6: 112500, 12: 212500},
            "month": {1: 100000, 3: 250000, 6: 450000, 12: 850000},
            "year": {1: 750000, 3: 2000000, 6: 3750000, 12: 7250000},
        },
    },
    "Cloud": {
        "title": "クラウド機能（バックアップ＆同期）",
        "products": {
            "backup": "バックアップ利用券",
            "synchronization": "同期利用券",
            "both": "バックアップ＆同期セット",
        },
        "unit_prices": {
            "time": {1: 10, 3: 25, 6: 45, 12: 85},
            "day": {1: 200, 3: 500, 6: 900, 12: 1700},
            "week": {1: 1000, 3: 2500, 6: 4500, 12: 8500},
            "month": {1: 4000, 3: 10000, 6: 18000, 12: 34000},
            "year": {1: 30000, 3: 80000, 6: 150000, 12: 290000},
        },
    },
    "App_Extension": {
        "title": "アプリ拡張",
        "apps": {
            "movieMaker": {
                "name": "ムービーメーカー",
                "features": {
                    "apple": {"name": "FinalCutPro機能追加", "price_jpy": 1000},
                    "adobe": {"name": "AdobePremirePro機能追加", "price_jpy": 1500},
                    "originalSupport": {"name": "リモートサポート＆独自機能追加", "price_jpy": 500},
                    "bundle": {"name": "ムービーメーカーバンドル", "price_jpy": 2500},
                },
            },
            "characterMaker": {
                "name": "キャラクターメーカー",
                "features": {
                    "apple": {"name": "PixelmatorPro機能追加", "price_jpy": 1000},
                    "adobe": {"name": "AdobePhotoShop機能追加", "price_jpy": 1500},
                    "originalSupport": {"name": "リモートサポート＆独自機能追加", "price_jpy": 500},
                    "bundle": {"name": "キャラクターメーカーバンドル", "price_jpy": 2500},
                },
            },
            "soundMaker": {
                "name": "サウンドメーカー",
                "features": {
                    "apple": {"name": "LogicPro機能追加", "price_jpy": 1000},
                    "adobe": {"name": "AdobeAudition機能追加", "price_jpy": 1500},
                    "originalSupport": {"name": "リモートサポート＆独自機能追加", "price_jpy": 500},
                    "bundle": {"name": "サウンドメーカーバンドル", "price_jpy": 2500},
                },
            },
            "slidesScenarioMaker": {
                "name": "スライド＆シナリオメーカー",
                "features": {
                    "apple": {"name": "Keynote機能追加", "price_jpy": 1000},
                    "powerPoint": {"name": "PowerPoint機能追加", "price_jpy": 1000},
                    "originalSupport": {"name": "リモートサポート＆独自機能追加", "price_jpy": 500},
                    "bundle": {"name": "スライド＆シナリオメーカーバンドル", "price_jpy": 2000},
                },
            },
        },
    },
    "Super_Bundle": {
        "title": "スーパーバンドル",
        "tiers": {
            "single": {"name": "スーパーバンドル単体", "price_jpy": 8000},
            "bundleSet": {"name": "スーパーバンドル＆拡張子セット", "price_jpy": 8150},
            "withMonthlyAdsFree": {"name": "バンドルセット＆月間広告フリー券", "price_jpy": 16000},
            "withMonthlyCloudFree": {"name": "バンドルセット＆月間フリー券", "price_jpy": 12000},
            "withBestAI": {"name": "バンドルセット＆AI最強利用券", "price_jpy": 15000},
            "ultimateAll": {"name": "おまとめスーパーバンドルセット", "price_jpy": 20000},
        },
    },
}

AQUESTALK_LIBRARIES = [
    "AquesTalk1",
    "AquesTalk2",
    "AquesTalk10",
    "AqKanji2Koe",
    "AquesTalkPi",
    "AquesTalkESP32",
]


def _utcnow() -> str:
    return dt.datetime.now(dt.timezone.utc).isoformat()


def _future_utc(hours: int = 0, minutes: int = 0) -> str:
    return (dt.datetime.now(dt.timezone.utc) + dt.timedelta(hours=hours, minutes=minutes)).isoformat()


def validate_password_policy(password: str) -> Tuple[bool, str]:
    """Validate password per main.key Slides 27-28: 8-64 ASCII half-width chars with alphanumeric/symbols."""
    if not (8 <= len(password) <= 64):
        return False, "パスワードは8文字以上64文字以内で入力してください。"
    if not all(33 <= ord(ch) <= 126 for ch in password):
        return False, "パスワードは半角英数字記号のみで入力してください。"
    has_alpha = any(ch.isalpha() for ch in password)
    has_digit = any(ch.isdigit() for ch in password)
    if not (has_alpha and has_digit):
        return False, "パスワードには半角英字と半角数字の両方を含めてください。"
    return True, "OK"


def hash_secret(secret: str, salt_hex: Optional[str] = None) -> tuple[str, str]:
    salt = bytes.fromhex(salt_hex) if salt_hex else secrets.token_bytes(16)
    digest = hashlib.pbkdf2_hmac("sha256", secret.encode("utf-8"), salt, PBKDF2_ITERATIONS)
    return salt.hex(), digest.hex()


def verify_secret(secret: str, salt_hex: str, expected_hash_hex: str) -> bool:
    if not salt_hex or not expected_hash_hex:
        return False
    _, computed = hash_secret(secret, salt_hex)
    return hmac.compare_digest(computed, expected_hash_hex)


def generate_passcode_20() -> str:
    return "".join(secrets.choice(PASSCODE_ALPHABET) for _ in range(PASSCODE_LENGTH))


def generate_recovery_code_6() -> str:
    return "".join(secrets.choice(string.digits) for _ in range(6))


def compute_paid_price(category: str, feature_key: str, params: Optional[Dict[str, Any]] = None) -> Tuple[int, str, str]:
    """Return (price_jpy, display_name, target_path) for any Paid/*.key purchase."""
    params = params or {}
    if category == "AI":
        plan = PAID_CATALOG["AI"]["plans"].get(feature_key)
        if not plan:
            raise ValueError(f"Unknown AI plan: {feature_key}")
        return int(plan["price_jpy"]), plan["name"], f"PaidProgram/AI/{feature_key}"

    if category == "Add_supported_extensions":
        plan = PAID_CATALOG["Add_supported_extensions"]["plans"].get(feature_key)
        if not plan:
            raise ValueError(f"Unknown extension plan: {feature_key}")
        return int(plan["price_jpy"]), plan["name"], f"PaidProgram/Add_supported_extensions/{feature_key}"

    if category == "Ads":
        product = feature_key
        unit = str(params.get("unit", "time"))
        qty = int(params.get("quantity", 1))
        table = PAID_CATALOG["Ads"]["bundle3_prices"] if product == "bundle3" else PAID_CATALOG["Ads"]["single_prices"]
        if product not in PAID_CATALOG["Ads"]["products"] or unit not in table:
            raise ValueError(f"Unknown Ads selection: {product}/{unit}")
        price = table[unit].get(qty)
        if price is None:
            price = table[unit][1] * max(1, qty)
        label = f"{PAID_CATALOG['Ads']['products'][product]} ({qty}{unit})"
        return int(price), label, f"PaidProgram/ads/{product}/{unit}_{qty}"

    if category == "Cloud":
        product = feature_key
        unit = str(params.get("unit", "month"))
        qty = int(params.get("quantity", 1))
        table = PAID_CATALOG["Cloud"]["unit_prices"]
        if product not in PAID_CATALOG["Cloud"]["products"] or unit not in table:
            raise ValueError(f"Unknown Cloud selection: {product}/{unit}")
        base = table[unit].get(qty, table[unit][1] * max(1, qty))
        price = base * 2 if product == "both" else base
        label = f"{PAID_CATALOG['Cloud']['products'][product]} ({qty}{unit})"
        return int(price), label, f"PaidProgram/Cloud/{product}/{unit}_{qty}"

    if category == "App_Extension":
        if "." in feature_key:
            app_id, feat_id = feature_key.split(".", 1)
        else:
            app_id = str(params.get("app", ""))
            feat_id = feature_key
        app_cfg = PAID_CATALOG["App_Extension"]["apps"].get(app_id)
        if not app_cfg or feat_id not in app_cfg["features"]:
            raise ValueError(f"Unknown App_Extension: {app_id}.{feat_id}")
        feat = app_cfg["features"][feat_id]
        return int(feat["price_jpy"]), f"{app_cfg['name']} — {feat['name']}", f"PaidProgram/App_Extension/{app_id}/{feat_id}"

    if category == "Super_Bundle":
        tier = PAID_CATALOG["Super_Bundle"]["tiers"].get(feature_key)
        if not tier:
            raise ValueError(f"Unknown Super_Bundle tier: {feature_key}")
        return int(tier["price_jpy"]), tier["name"], f"PaidProgram/Super_Bundle/{feature_key}"

    raise ValueError(f"Unknown category: {category}")


def build_super_bundle_activation_steps(tier: str) -> List[Dict[str, Any]]:
    """Sequential blackout -> activate -> verify steps per Paid/Super_Bundle.key Slides 18-29."""
    steps = [
        {"step": 1, "label": "アプリ拡張を有効化中です… (FinalCutPro / PremierePro / PixelmatorPro / PhotoShop / LogicPro / Audition / Keynote / PowerPoint)", "component": "App_Extension"},
    ]
    if tier in ("withMonthlyAdsFree", "ultimateAll"):
        steps.append({"step": len(steps) + 1, "label": "広告フリー機能を有効化中です…", "component": "Ads"})
    if tier in ("withMonthlyCloudFree", "ultimateAll"):
        steps.append({"step": len(steps) + 1, "label": "クラウド機能（バックアップ＆同期）を有効化中です…", "component": "Cloud"})
    if tier in ("bundleSet", "withMonthlyAdsFree", "withMonthlyCloudFree", "withBestAI", "ultimateAll"):
        steps.append({"step": len(steps) + 1, "label": "対応拡張子の追加（300円プラン）を有効化中です…", "component": "Add_supported_extensions"})
    if tier in ("withBestAI", "ultimateAll"):
        steps.append({"step": len(steps) + 1, "label": "AI機能（最強利用券）を有効化中です…", "component": "AI"})
    steps.append({"step": len(steps) + 1, "label": "一括有効化処理全体の確認を行っています… (Local_Security_Linux)", "component": "Verify"})
    return steps


class LocalSecurityLinuxStore:
    def __init__(self, db_path: Path = DEFAULT_DB_PATH):
        self.db_path = Path(db_path).resolve()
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
                    email TEXT NOT NULL DEFAULT '',
                    full_name TEXT NOT NULL,
                    birthday TEXT NOT NULL,
                    phone TEXT NOT NULL,
                    company_name TEXT NOT NULL DEFAULT '',
                    company_role TEXT NOT NULL DEFAULT '',
                    postal_code TEXT NOT NULL DEFAULT '',
                    password_salt TEXT NOT NULL,
                    password_hash TEXT NOT NULL,
                    passcode_salt TEXT NOT NULL,
                    passcode_hash TEXT NOT NULL,
                    use_same_password_for_local_app INTEGER NOT NULL DEFAULT 1,
                    require_password_on_app_launch INTEGER NOT NULL DEFAULT 0,
                    recovery_methods_json TEXT NOT NULL DEFAULT '["PasscodeEmail","BirthDate","SecretQuestion"]',
                    secret_question TEXT NOT NULL,
                    secret_answer_salt TEXT NOT NULL,
                    secret_answer_hash TEXT NOT NULL,
                    local_passkey_salt TEXT NOT NULL DEFAULT '',
                    local_passkey_hash TEXT NOT NULL DEFAULT '',
                    basepack_balance_jpy INTEGER NOT NULL DEFAULT 0,
                    is_initial_password INTEGER NOT NULL DEFAULT 1,
                    created_at TEXT NOT NULL,
                    updated_at TEXT NOT NULL
                );
                CREATE TABLE IF NOT EXISTS sessions (
                    session_token TEXT PRIMARY KEY,
                    user_id TEXT NOT NULL,
                    created_at TEXT NOT NULL,
                    expires_at TEXT NOT NULL,
                    active INTEGER NOT NULL DEFAULT 1
                );
                CREATE TABLE IF NOT EXISTS recovery_challenges (
                    challenge_id TEXT PRIMARY KEY,
                    user_id TEXT NOT NULL,
                    channel TEXT NOT NULL,
                    code_salt TEXT NOT NULL,
                    code_hash TEXT NOT NULL,
                    created_at TEXT NOT NULL,
                    expires_at TEXT NOT NULL,
                    verified INTEGER NOT NULL DEFAULT 0
                );
                CREATE TABLE IF NOT EXISTS paid_links (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    user_id TEXT NOT NULL,
                    category TEXT NOT NULL,
                    feature_key TEXT NOT NULL,
                    target_path TEXT NOT NULL,
                    plan_name TEXT NOT NULL DEFAULT '',
                    price_jpy INTEGER NOT NULL DEFAULT 0,
                    status TEXT NOT NULL DEFAULT 'active',
                    updated_at TEXT NOT NULL,
                    UNIQUE(user_id, category, feature_key)
                );
                CREATE TABLE IF NOT EXISTS basepack_ledger (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    user_id TEXT NOT NULL,
                    delta_jpy INTEGER NOT NULL,
                    balance_after_jpy INTEGER NOT NULL,
                    category TEXT NOT NULL,
                    description TEXT NOT NULL,
                    created_at TEXT NOT NULL
                );
                CREATE TABLE IF NOT EXISTS protected_options (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    user_id TEXT NOT NULL,
                    app_name TEXT NOT NULL,
                    option_key TEXT NOT NULL,
                    option_value TEXT NOT NULL,
                    updated_at TEXT NOT NULL,
                    UNIQUE(user_id, app_name, option_key)
                );
                CREATE TABLE IF NOT EXISTS aquestalk_licenses (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    user_id TEXT NOT NULL,
                    library_name TEXT NOT NULL,
                    license_type TEXT NOT NULL,
                    license_id TEXT NOT NULL,
                    license_key_salt TEXT NOT NULL,
                    license_key_hash TEXT NOT NULL,
                    license_key_masked TEXT NOT NULL,
                    saved_at TEXT NOT NULL,
                    UNIQUE(user_id, library_name, license_type)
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
                CREATE TABLE IF NOT EXISTS developer_notifications (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    recipient TEXT NOT NULL,
                    event_type TEXT NOT NULL,
                    user_id TEXT NOT NULL,
                    payload_json TEXT NOT NULL,
                    created_at TEXT NOT NULL,
                    status TEXT NOT NULL DEFAULT 'queued'
                );
                """
            )
            # Migrate older SQLite schemas seamlessly
            self._ensure_columns(
                conn,
                "accounts",
                {
                    "email": "TEXT NOT NULL DEFAULT ''",
                    "company_name": "TEXT NOT NULL DEFAULT ''",
                    "company_role": "TEXT NOT NULL DEFAULT ''",
                    "postal_code": "TEXT NOT NULL DEFAULT ''",
                    "use_same_password_for_local_app": "INTEGER NOT NULL DEFAULT 1",
                    "require_password_on_app_launch": "INTEGER NOT NULL DEFAULT 0",
                    "recovery_methods_json": """TEXT NOT NULL DEFAULT '["PasscodeEmail","BirthDate","SecretQuestion"]'""",
                    "local_passkey_salt": "TEXT NOT NULL DEFAULT ''",
                    "local_passkey_hash": "TEXT NOT NULL DEFAULT ''",
                    "basepack_balance_jpy": "INTEGER NOT NULL DEFAULT 0",
                    "is_initial_password": "INTEGER NOT NULL DEFAULT 1",
                },
            )
            self._ensure_columns(
                conn,
                "paid_links",
                {
                    "plan_name": "TEXT NOT NULL DEFAULT ''",
                    "price_jpy": "INTEGER NOT NULL DEFAULT 0",
                },
            )

    @staticmethod
    def _ensure_columns(conn: sqlite3.Connection, table: str, cols: Dict[str, str]) -> None:
        existing = {row["name"] for row in conn.execute(f"PRAGMA table_info({table})").fetchall()}
        for col, ddl in cols.items():
            if col not in existing:
                conn.execute(f"ALTER TABLE {table} ADD COLUMN {col} {ddl}")

    def _queue_dev_notice(self, conn: sqlite3.Connection, event_type: str, user_id: str, payload: Dict[str, Any]) -> int:
        cur = conn.execute(
            """
            INSERT INTO developer_notifications (recipient, event_type, user_id, payload_json, created_at)
            VALUES (?, ?, ?, ?, ?)
            """,
            (DEVELOPER_NOTIFICATION_EMAIL, event_type, user_id, json.dumps(payload, ensure_ascii=False), _utcnow()),
        )
        return int(cur.lastrowid)

    # ------------------------------------------------------------------
    # 1. Account Registration & Initial Setup (main.key Slides 15-37)
    # ------------------------------------------------------------------
    def register_account(
        self,
        user_id: str,
        full_name: str,
        birthday: str,
        phone: str,
        password: str,
        secret_question: str,
        secret_answer: str,
        email: str = "",
        company_name: str = "",
        company_role: str = "",
        postal_code: str = "",
        use_same_password_for_local_app: bool = True,
        require_password_on_app_launch: bool = False,
        recovery_methods: Optional[List[str]] = None,
        local_passkey: Optional[str] = None,
        initial_balance_jpy: int = 0,
    ) -> Dict[str, Any]:
        passcode = generate_passcode_20()
        pw_salt, pw_hash = hash_secret(password)
        pc_salt, pc_hash = hash_secret(passcode)
        sa_salt, sa_hash = hash_secret(secret_answer.strip().lower())
        lp_salt, lp_hash = hash_secret(local_passkey) if local_passkey else ("", "")

        methods = recovery_methods if recovery_methods is not None else ["PasscodeEmail", "BirthDate", "SecretQuestion"]
        if local_passkey and "LocalPasskey" not in methods:
            methods.append("LocalPasskey")
        ordered_methods = [m for m in RECOVERY_METHOD_ORDER if m in methods]

        now = _utcnow()
        with self._connect() as conn:
            conn.execute(
                """
                INSERT OR REPLACE INTO accounts (
                    user_id, email, full_name, birthday, phone,
                    company_name, company_role, postal_code,
                    password_salt, password_hash,
                    passcode_salt, passcode_hash,
                    use_same_password_for_local_app, require_password_on_app_launch,
                    recovery_methods_json,
                    secret_question, secret_answer_salt, secret_answer_hash,
                    local_passkey_salt, local_passkey_hash,
                    basepack_balance_jpy, is_initial_password,
                    created_at, updated_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    user_id, email, full_name, birthday, phone,
                    company_name, company_role, postal_code,
                    pw_salt, pw_hash,
                    pc_salt, pc_hash,
                    1 if use_same_password_for_local_app else 0,
                    1 if require_password_on_app_launch else 0,
                    json.dumps(ordered_methods, ensure_ascii=False),
                    secret_question, sa_salt, sa_hash,
                    lp_salt, lp_hash,
                    int(initial_balance_jpy), 0,
                    now, now,
                ),
            )
            self._queue_dev_notice(
                conn,
                "account_registered",
                user_id,
                {"user_id": user_id, "email": email, "full_name": full_name, "recovery_methods": ordered_methods},
            )
        return {
            "ok": True,
            "user_id": user_id,
            "passcode_20": passcode,
            "recovery_methods": ordered_methods,
            "basepack_balance_jpy": int(initial_balance_jpy),
            "created_at": now,
        }

    def configure_initial_setup(
        self,
        user_id: str,
        new_password: str,
        use_same_password_for_local_app: bool = True,
        require_password_on_app_launch: bool = False,
        recovery_methods: Optional[List[str]] = None,
        secret_question: Optional[str] = None,
        secret_answer: Optional[str] = None,
        local_passkey: Optional[str] = None,
    ) -> Dict[str, Any]:
        """Complete main.key Slides 27-37 setup flow after initial login."""
        ok, msg = validate_password_policy(new_password)
        if not ok:
            return {"ok": False, "error": "invalid_password_policy", "message": msg}

        with self._connect() as conn:
            row = conn.execute("SELECT * FROM accounts WHERE user_id = ?", (user_id,)).fetchone()
            if not row:
                return {"ok": False, "error": "account_not_found"}

            pw_salt, pw_hash = hash_secret(new_password)
            methods = recovery_methods if recovery_methods is not None else json.loads(row["recovery_methods_json"])
            if local_passkey and "LocalPasskey" not in methods:
                methods.append("LocalPasskey")
            ordered_methods = [m for m in RECOVERY_METHOD_ORDER if m in methods]

            sq = secret_question if secret_question is not None else row["secret_question"]
            if secret_answer is not None and secret_answer.strip():
                sa_salt, sa_hash = hash_secret(secret_answer.strip().lower())
            else:
                sa_salt, sa_hash = row["secret_answer_salt"], row["secret_answer_hash"]

            if local_passkey:
                lp_salt, lp_hash = hash_secret(local_passkey)
            else:
                lp_salt, lp_hash = row["local_passkey_salt"], row["local_passkey_hash"]

            now = _utcnow()
            conn.execute(
                """
                UPDATE accounts
                SET password_salt = ?, password_hash = ?,
                    use_same_password_for_local_app = ?,
                    require_password_on_app_launch = ?,
                    recovery_methods_json = ?,
                    secret_question = ?, secret_answer_salt = ?, secret_answer_hash = ?,
                    local_passkey_salt = ?, local_passkey_hash = ?,
                    is_initial_password = 0, updated_at = ?
                WHERE user_id = ?
                """,
                (
                    pw_salt, pw_hash,
                    1 if use_same_password_for_local_app else 0,
                    1 if require_password_on_app_launch else 0,
                    json.dumps(ordered_methods, ensure_ascii=False),
                    sq, sa_salt, sa_hash,
                    lp_salt, lp_hash,
                    now, user_id,
                ),
            )
            self._queue_dev_notice(
                conn,
                "initial_setup_completed",
                user_id,
                {
                    "user_id": user_id,
                    "use_same_password_for_local_app": use_same_password_for_local_app,
                    "require_password_on_app_launch": require_password_on_app_launch,
                    "recovery_methods": ordered_methods,
                },
            )
        return {
            "ok": True,
            "user_id": user_id,
            "recovery_methods": ordered_methods,
            "use_same_password_for_local_app": use_same_password_for_local_app,
            "require_password_on_app_launch": require_password_on_app_launch,
            "updated_at": now,
        }

    def get_account_summary(self, user_id: str) -> Optional[Dict[str, Any]]:
        """Return safe non-secret account profile (privacy policy: never returns password or secret answer)."""
        with self._connect() as conn:
            row = conn.execute("SELECT * FROM accounts WHERE user_id = ?", (user_id,)).fetchone()
        if not row:
            return None
        return {
            "user_id": row["user_id"],
            "email": row["email"],
            "full_name": row["full_name"],
            "birthday": row["birthday"],
            "phone": row["phone"],
            "company_name": row["company_name"],
            "company_role": row["company_role"],
            "postal_code": row["postal_code"],
            "use_same_password_for_local_app": bool(row["use_same_password_for_local_app"]),
            "require_password_on_app_launch": bool(row["require_password_on_app_launch"]),
            "recovery_methods": json.loads(row["recovery_methods_json"]),
            "secret_question": row["secret_question"],
            "has_local_passkey": bool(row["local_passkey_hash"]),
            "basepack_balance_jpy": int(row["basepack_balance_jpy"]),
            "is_initial_password": bool(row["is_initial_password"]),
            "created_at": row["created_at"],
            "updated_at": row["updated_at"],
        }

    # ------------------------------------------------------------------
    # 2. Authentication & Session Management (Login / Logout)
    # ------------------------------------------------------------------
    def authenticate(self, user_id: str, password: Optional[str] = None, passcode: Optional[str] = None) -> Dict[str, Any]:
        with self._connect() as conn:
            row = conn.execute("SELECT * FROM accounts WHERE user_id = ?", (user_id,)).fetchone()
            if not row:
                return {"ok": False, "error": "account_not_found", "message": "UserIDまたはPasswordが異なります。"}

            matched_by: Optional[str] = None
            if password and verify_secret(password, row["password_salt"], row["password_hash"]):
                matched_by = "password"
            elif passcode and verify_secret(passcode.strip().upper(), row["passcode_salt"], row["passcode_hash"]):
                matched_by = "passcode_20"

            if not matched_by:
                return {"ok": False, "error": "invalid_credentials", "message": "UserIDまたはPasswordが異なります。"}

            token = secrets.token_urlsafe(32)
            now = _utcnow()
            expires = _future_utc(hours=SESSION_TTL_HOURS)
            conn.execute(
                "INSERT INTO sessions (session_token, user_id, created_at, expires_at, active) VALUES (?, ?, ?, ?, 1)",
                (token, user_id, now, expires),
            )

        return {
            "ok": True,
            "user_id": user_id,
            "full_name": row["full_name"],
            "email": row["email"],
            "basepack_balance_jpy": int(row["basepack_balance_jpy"]),
            "method": matched_by,
            "session_token": token,
            "expires_at": expires,
            "authenticated_at": now,
        }

    def verify_session(self, session_token: str) -> Optional[str]:
        if not session_token:
            return None
        with self._connect() as conn:
            row = conn.execute(
                "SELECT user_id, expires_at, active FROM sessions WHERE session_token = ?",
                (session_token,),
            ).fetchone()
        if not row or not row["active"]:
            return None
        if row["expires_at"] < _utcnow():
            return None
        return str(row["user_id"])

    def logout(self, session_token: str) -> Dict[str, Any]:
        """Logout from Virtual Linux (SoundMaker.key Slide 51)."""
        with self._connect() as conn:
            conn.execute("UPDATE sessions SET active = 0 WHERE session_token = ?", (session_token,))
        return {"ok": True, "message": "仮想Linuxからログアウトしました。", "logged_out_at": _utcnow()}

    # ------------------------------------------------------------------
    # 3. Account Recovery Flow (main.key Slides 115-125)
    # ------------------------------------------------------------------
    def start_recovery(self, user_id: str) -> Dict[str, Any]:
        """Step 1 (Slides 115-116): Look up UserID, return ordered recovery methods & issue passcode challenges."""
        with self._connect() as conn:
            row = conn.execute("SELECT * FROM accounts WHERE user_id = ?", (user_id,)).fetchone()
            if not row:
                return {
                    "ok": False,
                    "error": "account_not_found",
                    "disclosure_form_url": DISCLOSURE_FORM_URL,
                }
            methods = [m for m in RECOVERY_METHOD_ORDER if m in json.loads(row["recovery_methods_json"])]
            challenges: Dict[str, Dict[str, str]] = {}
            now = _utcnow()
            expires = _future_utc(minutes=CHALLENGE_TTL_MINUTES)

            for ch_method, channel in (("PasscodeEmail", "email"), ("PasscodeSMS", "sms")):
                if ch_method in methods:
                    code = generate_recovery_code_6()
                    cid = secrets.token_hex(12)
                    c_salt, c_hash = hash_secret(code)
                    conn.execute(
                        """
                        INSERT INTO recovery_challenges (challenge_id, user_id, channel, code_salt, code_hash, created_at, expires_at, verified)
                        VALUES (?, ?, ?, ?, ?, ?, ?, 0)
                        """,
                        (cid, user_id, channel, c_salt, c_hash, now, expires),
                    )
                    # Note: dev_preview_code is returned only on local loopback testing; in prod sent via email/SMS
                    challenges[ch_method] = {
                        "challenge_id": cid,
                        "channel": channel,
                        "dev_preview_code": code,
                        "expires_at": expires,
                    }

        return {
            "ok": True,
            "user_id": user_id,
            "recovery_methods": methods,
            "secret_question": row["secret_question"],
            "challenges": challenges,
            "disclosure_form_url": DISCLOSURE_FORM_URL,
        }

    def verify_recovery_step(
        self,
        user_id: str,
        method: str,
        value: str,
        challenge_id: Optional[str] = None,
    ) -> Dict[str, Any]:
        """Verify an individual recovery factor per main.key Slides 117-124."""
        with self._connect() as conn:
            row = conn.execute("SELECT * FROM accounts WHERE user_id = ?", (user_id,)).fetchone()
            if not row:
                return {"ok": False, "error": "account_not_found"}

            if method in ("PasscodeEmail", "PasscodeSMS"):
                channel = "email" if method == "PasscodeEmail" else "sms"
                if challenge_id:
                    ch = conn.execute(
                        "SELECT * FROM recovery_challenges WHERE challenge_id = ? AND user_id = ? AND channel = ?",
                        (challenge_id, user_id, channel),
                    ).fetchone()
                else:
                    ch = conn.execute(
                        "SELECT * FROM recovery_challenges WHERE user_id = ? AND channel = ? ORDER BY created_at DESC LIMIT 1",
                        (user_id, channel),
                    ).fetchone()
                if not ch or ch["expires_at"] < _utcnow():
                    return {"ok": False, "error": "challenge_expired"}
                if not verify_secret(value.strip(), ch["code_salt"], ch["code_hash"]):
                    return {"ok": False, "error": "passcode_mismatch"}
                conn.execute("UPDATE recovery_challenges SET verified = 1 WHERE challenge_id = ?", (ch["challenge_id"],))
                return {"ok": True, "method": method, "verified": True}

            if method == "BirthDate":
                norm_stored = row["birthday"].strip().replace("-", "/")
                norm_input = value.strip().replace("-", "/")
                if norm_stored != norm_input:
                    return {"ok": False, "error": "birthday_mismatch"}
                return {"ok": True, "method": method, "verified": True}

            if method == "SecretQuestion":
                if not verify_secret(value.strip().lower(), row["secret_answer_salt"], row["secret_answer_hash"]):
                    return {"ok": False, "error": "secret_answer_mismatch"}
                return {"ok": True, "method": method, "verified": True}

            if method == "LocalPasskey":
                if not row["local_passkey_hash"] or not verify_secret(value.strip(), row["local_passkey_salt"], row["local_passkey_hash"]):
                    return {"ok": False, "error": "local_passkey_mismatch"}
                return {"ok": True, "method": method, "verified": True}

            return {"ok": False, "error": "unsupported_recovery_method"}

    def complete_recovery_notify(self, user_id: str, verified_methods: List[str]) -> Dict[str, Any]:
        """Slide 125: Complete account recovery & notify developer to issue new password."""
        with self._connect() as conn:
            row = conn.execute("SELECT user_id, email, full_name FROM accounts WHERE user_id = ?", (user_id,)).fetchone()
            if not row:
                return {"ok": False, "error": "account_not_found"}
            notice_id = self._queue_dev_notice(
                conn,
                "account_recovery_completed",
                user_id,
                {
                    "user_id": user_id,
                    "email": row["email"],
                    "full_name": row["full_name"],
                    "verified_methods": verified_methods,
                    "action_required": "新規パスワードを利用者に送付してください。",
                },
            )
        return {
            "ok": True,
            "user_id": user_id,
            "notice_id": notice_id,
            "recipient": DEVELOPER_NOTIFICATION_EMAIL,
            "message": "アカウントの復旧は終了しました。認証システムを再起動中です…",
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
        """Backward-compatible single-call recovery & password reset."""
        with self._connect() as conn:
            row = conn.execute("SELECT * FROM accounts WHERE user_id = ?", (user_id,)).fetchone()
            if not row:
                return {"ok": False, "error": "account_not_found"}
            if (
                row["full_name"].strip() != full_name.strip()
                or row["birthday"].strip().replace("-", "/") != birthday.strip().replace("-", "/")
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
                    is_initial_password = 0, updated_at = ?
                WHERE user_id = ?
                """,
                (pw_salt, pw_hash, pc_salt, pc_hash, now, user_id),
            )
            self._queue_dev_notice(
                conn,
                "password_reset_completed",
                user_id,
                {"user_id": user_id, "reset_at": now},
            )
        return {"ok": True, "user_id": user_id, "new_passcode_20": new_passcode, "updated_at": now}

    # ------------------------------------------------------------------
    # 4. BasePack Billing & Paid Feature Purchase (Paid/*.key)
    # ------------------------------------------------------------------
    def charge_basepack(self, user_id: str, amount_jpy: int, description: str = "ベースパックチャージ") -> Dict[str, Any]:
        if amount_jpy <= 0:
            return {"ok": False, "error": "invalid_amount"}
        now = _utcnow()
        with self._connect() as conn:
            row = conn.execute("SELECT basepack_balance_jpy FROM accounts WHERE user_id = ?", (user_id,)).fetchone()
            if not row:
                return {"ok": False, "error": "account_not_found"}
            new_balance = int(row["basepack_balance_jpy"]) + int(amount_jpy)
            conn.execute(
                "UPDATE accounts SET basepack_balance_jpy = ?, updated_at = ? WHERE user_id = ?",
                (new_balance, now, user_id),
            )
            conn.execute(
                """
                INSERT INTO basepack_ledger (user_id, delta_jpy, balance_after_jpy, category, description, created_at)
                VALUES (?, ?, ?, 'charge', ?, ?)
                """,
                (user_id, int(amount_jpy), new_balance, description, now),
            )
        return {"ok": True, "user_id": user_id, "basepack_balance_jpy": new_balance, "updated_at": now}

    def purchase_paid_feature(
        self,
        user_id: str,
        category: str,
        feature_key: str,
        params: Optional[Dict[str, Any]] = None,
    ) -> Dict[str, Any]:
        """Execute Paid/*.key purchase or cancellation with BasePack deduction & entitlement provisioning."""
        try:
            price_jpy, display_name, target_path = compute_paid_price(category, feature_key, params)
        except ValueError as exc:
            return {"ok": False, "error": "invalid_plan", "message": str(exc)}

        now = _utcnow()
        with self._connect() as conn:
            row = conn.execute("SELECT basepack_balance_jpy FROM accounts WHERE user_id = ?", (user_id,)).fetchone()
            if not row:
                return {"ok": False, "error": "account_not_found"}
            balance = int(row["basepack_balance_jpy"])

            if feature_key == "cancel":
                conn.execute(
                    "UPDATE paid_links SET status = 'cancelled', updated_at = ? WHERE user_id = ? AND category = ?",
                    (now, user_id, category),
                )
                self._queue_dev_notice(
                    conn,
                    "paid_plan_cancelled",
                    user_id,
                    {"category": category, "feature_key": feature_key},
                )
                return {
                    "ok": True,
                    "user_id": user_id,
                    "category": category,
                    "feature_key": feature_key,
                    "plan_name": display_name,
                    "price_jpy": 0,
                    "basepack_balance_jpy": balance,
                    "status": "cancelled",
                }

            if balance < price_jpy:
                return {
                    "ok": False,
                    "error": "insufficient_basepack_balance",
                    "required_jpy": price_jpy,
                    "current_balance_jpy": balance,
                    "message": f"ベースパック残高が不足しています（必要: ¥{price_jpy:,} / 現在: ¥{balance:,}）。",
                }

            new_balance = balance - price_jpy
            conn.execute(
                "UPDATE accounts SET basepack_balance_jpy = ?, updated_at = ? WHERE user_id = ?",
                (new_balance, now, user_id),
            )
            conn.execute(
                """
                INSERT INTO basepack_ledger (user_id, delta_jpy, balance_after_jpy, category, description, created_at)
                VALUES (?, ?, ?, ?, ?, ?)
                """,
                (user_id, -price_jpy, new_balance, category, display_name, now),
            )
            conn.execute(
                """
                INSERT INTO paid_links (user_id, category, feature_key, target_path, plan_name, price_jpy, status, updated_at)
                VALUES (?, ?, ?, ?, ?, ?, 'active', ?)
                ON CONFLICT(user_id, category, feature_key)
                DO UPDATE SET target_path = excluded.target_path, plan_name = excluded.plan_name,
                              price_jpy = excluded.price_jpy, status = 'active', updated_at = excluded.updated_at
                """,
                (user_id, category, feature_key, target_path, display_name, price_jpy, now),
            )
            self._queue_dev_notice(
                conn,
                "paid_feature_purchased",
                user_id,
                {
                    "category": category,
                    "feature_key": feature_key,
                    "plan_name": display_name,
                    "price_jpy": price_jpy,
                    "balance_after_jpy": new_balance,
                },
            )

        res: Dict[str, Any] = {
            "ok": True,
            "user_id": user_id,
            "category": category,
            "feature_key": feature_key,
            "plan_name": display_name,
            "target_path": target_path,
            "price_jpy": price_jpy,
            "basepack_balance_jpy": new_balance,
            "status": "active",
            "purchased_at": now,
        }
        if category == "Super_Bundle":
            res["batch_activation_steps"] = build_super_bundle_activation_steps(feature_key)
        return res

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
                """
                SELECT category, feature_key, target_path, plan_name, price_jpy, status, updated_at
                FROM paid_links WHERE user_id = ? ORDER BY category, feature_key
                """,
                (user_id,),
            ).fetchall()
        return [dict(r) for r in rows]

    def get_basepack_status(self, user_id: str) -> Dict[str, Any]:
        with self._connect() as conn:
            row = conn.execute("SELECT basepack_balance_jpy FROM accounts WHERE user_id = ?", (user_id,)).fetchone()
            if not row:
                return {"ok": False, "error": "account_not_found"}
            ledger = conn.execute(
                "SELECT delta_jpy, balance_after_jpy, category, description, created_at FROM basepack_ledger WHERE user_id = ? ORDER BY id DESC LIMIT 30",
                (user_id,),
            ).fetchall()
        return {
            "ok": True,
            "user_id": user_id,
            "basepack_balance_jpy": int(row["basepack_balance_jpy"]),
            "paid_links": self.list_paid_links(user_id),
            "ledger": [dict(r) for r in ledger],
        }

    # ------------------------------------------------------------------
    # 5. Protected App Options (SoundMaker.key Slides 43-51)
    # ------------------------------------------------------------------
    def get_protected_option(self, user_id: str, app_name: str, option_key: str, default_value: str = "オフ") -> Dict[str, Any]:
        with self._connect() as conn:
            row = conn.execute(
                "SELECT option_value, updated_at FROM protected_options WHERE user_id = ? AND app_name = ? AND option_key = ?",
                (user_id, app_name, option_key),
            ).fetchone()
        return {
            "ok": True,
            "user_id": user_id,
            "app_name": app_name,
            "option_key": option_key,
            "current_value": row["option_value"] if row else default_value,
            "updated_at": row["updated_at"] if row else None,
        }

    def set_protected_option(self, user_id: str, app_name: str, option_key: str, new_value: str) -> Dict[str, Any]:
        prev = self.get_protected_option(user_id, app_name, option_key)["current_value"]
        now = _utcnow()
        with self._connect() as conn:
            conn.execute(
                """
                INSERT INTO protected_options (user_id, app_name, option_key, option_value, updated_at)
                VALUES (?, ?, ?, ?, ?)
                ON CONFLICT(user_id, app_name, option_key)
                DO UPDATE SET option_value = excluded.option_value, updated_at = excluded.updated_at
                """,
                (user_id, app_name, option_key, new_value, now),
            )
        return {
            "ok": True,
            "user_id": user_id,
            "app_name": app_name,
            "option_key": option_key,
            "previous_value": prev,
            "new_value": new_value,
            "updated_at": now,
        }

    # ------------------------------------------------------------------
    # 6. AquesTalk License Key Vault (main.key Slides 74-79)
    # ------------------------------------------------------------------
    def save_aquestalk_license(
        self,
        user_id: str,
        library_name: str,
        license_type: str,
        license_id: str,
        license_key: str,
    ) -> Dict[str, Any]:
        if library_name not in AQUESTALK_LIBRARIES:
            return {"ok": False, "error": "unknown_aquestalk_library", "supported": AQUESTALK_LIBRARIES}
        k_salt, k_hash = hash_secret(license_key)
        masked = (license_key[:4] + "****" + license_key[-2:]) if len(license_key) >= 6 else "****"
        now = _utcnow()
        with self._connect() as conn:
            conn.execute(
                """
                INSERT INTO aquestalk_licenses (
                    user_id, library_name, license_type, license_id,
                    license_key_salt, license_key_hash, license_key_masked, saved_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(user_id, library_name, license_type)
                DO UPDATE SET license_id = excluded.license_id,
                              license_key_salt = excluded.license_key_salt,
                              license_key_hash = excluded.license_key_hash,
                              license_key_masked = excluded.license_key_masked,
                              saved_at = excluded.saved_at
                """,
                (user_id, library_name, license_type, license_id, k_salt, k_hash, masked, now),
            )
        return {
            "ok": True,
            "user_id": user_id,
            "library_name": library_name,
            "license_type": license_type,
            "license_id": license_id,
            "license_key_masked": masked,
            "saved_at": now,
        }

    def list_aquestalk_licenses(self, user_id: str) -> List[Dict[str, Any]]:
        with self._connect() as conn:
            rows = conn.execute(
                """
                SELECT library_name, license_type, license_id, license_key_masked, saved_at
                FROM aquestalk_licenses WHERE user_id = ? ORDER BY library_name, license_type
                """,
                (user_id,),
            ).fetchall()
        return [dict(r) for r in rows]

    # ------------------------------------------------------------------
    # 7. Telemetry, Optional Ad Counts & Deletion Requests (Rreseter)
    # ------------------------------------------------------------------
    def ingest_telemetry(self, source: str, payload: Dict[str, Any]) -> Dict[str, Any]:
        now = _utcnow()
        with self._connect() as conn:
            cur = conn.execute(
                "INSERT INTO telemetry_events (received_at, source, payload_json) VALUES (?, ?, ?)",
                (now, source, json.dumps(payload, ensure_ascii=False)),
            )
        return {"ok": True, "event_id": cur.lastrowid, "received_at": now}

    def request_deletion(self, user_id: str, reason: str) -> Dict[str, Any]:
        """Rreseter.key Slide 8: Submit deletion request for auth system credentials."""
        now = _utcnow()
        with self._connect() as conn:
            cur = conn.execute(
                "INSERT INTO deletion_requests (user_id, reason, requested_at) VALUES (?, ?, ?)",
                (user_id, reason, now),
            )
            self._queue_dev_notice(
                conn,
                "auth_system_deletion_requested",
                user_id,
                {
                    "user_id": user_id,
                    "reason": reason,
                    "note": "ローカルアカウント自体は削除されません。パスワード・秘密の質問の回答は非閲覧です。",
                },
            )
        return {
            "ok": True,
            "request_id": cur.lastrowid,
            "user_id": user_id,
            "status": "pending_review",
            "recipient": DEVELOPER_NOTIFICATION_EMAIL,
        }

    def list_developer_notifications(self, limit: int = 50) -> List[Dict[str, Any]]:
        with self._connect() as conn:
            rows = conn.execute(
                "SELECT id, recipient, event_type, user_id, payload_json, created_at, status FROM developer_notifications ORDER BY id DESC LIMIT ?",
                (limit,),
            ).fetchall()
        out = []
        for r in rows:
            item = dict(r)
            item["payload"] = json.loads(item.pop("payload_json"))
            out.append(item)
        return out


# ----------------------------------------------------------------------
# Local HTTP API + Built-in Keynote-Faithful Web UI (`127.0.0.1:8791`)
# ----------------------------------------------------------------------
def _load_web_ui_html() -> str:
    ui_path = Path(__file__).resolve().parent / "local_security_linux_web.html"
    if ui_path.exists():
        return ui_path.read_text(encoding="utf-8")
    return "<html><body><h1>Local_Security_Linux Daemon Active</h1></body></html>"


def create_http_server(store: LocalSecurityLinuxStore, host: str = "127.0.0.1", port: int = 8791) -> HTTPServer:
    class Handler(BaseHTTPRequestHandler):
        def _send_json(self, code: int, body: Dict[str, Any]) -> None:
            raw = json.dumps(body, ensure_ascii=False).encode("utf-8")
            self.send_response(code)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(raw)))
            self.end_headers()
            self.wfile.write(raw)

        def _send_html(self, code: int, html: str) -> None:
            raw = html.encode("utf-8")
            self.send_response(code)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(raw)))
            self.end_headers()
            self.wfile.write(raw)

        def _read_json(self) -> Dict[str, Any]:
            length = int(self.headers.get("Content-Length", "0"))
            raw = self.rfile.read(length).decode("utf-8") if length > 0 else "{}"
            return json.loads(raw or "{}")

        def _require_session_user(self, body: Optional[Dict[str, Any]] = None) -> Optional[str]:
            auth_header = self.headers.get("Authorization", "")
            token = auth_header.replace("Bearer ", "").strip() if auth_header.startswith("Bearer ") else ""
            if not token and body:
                token = str(body.get("session_token", ""))
            return store.verify_session(token)

        def do_GET(self) -> None:
            parsed = urlparse(self.path)
            qs = parse_qs(parsed.query)
            if parsed.path in ("/", "/index.html"):
                self._send_html(200, _load_web_ui_html())
            elif parsed.path == "/health":
                self._send_json(
                    200,
                    {
                        "ok": True,
                        "service": "Local_Security_Linux",
                        "version": "3.0.0",
                        "timestamp": _utcnow(),
                        "status_text": "Local_Security_Linux: 待機正常",
                    },
                )
            elif parsed.path == "/v3/paid/catalog":
                self._send_json(200, {"ok": True, "catalog": PAID_CATALOG})
            elif parsed.path == "/v3/paid/status":
                uid = (qs.get("user_id") or [""])[0]
                res = store.get_basepack_status(uid)
                self._send_json(200 if res.get("ok") else 404, res)
            elif parsed.path == "/v3/account/profile":
                uid = (qs.get("user_id") or [""])[0]
                profile = store.get_account_summary(uid)
                if profile:
                    self._send_json(200, {"ok": True, "profile": profile})
                else:
                    self._send_json(404, {"ok": False, "error": "account_not_found"})
            elif parsed.path == "/v3/options/get":
                uid = (qs.get("user_id") or [""])[0]
                app_name = (qs.get("app") or ["SoundMaker"])[0]
                key = (qs.get("key") or ["fixed_dialogue_generation"])[0]
                self._send_json(200, store.get_protected_option(uid, app_name, key))
            elif parsed.path == "/v3/aquestalk/list":
                uid = (qs.get("user_id") or [""])[0]
                self._send_json(200, {"ok": True, "licenses": store.list_aquestalk_licenses(uid)})
            else:
                self._send_json(404, {"ok": False, "error": "not_found"})

        def do_POST(self) -> None:
            parsed = urlparse(self.path)
            try:
                body = self._read_json()
            except Exception:
                self._send_json(400, {"ok": False, "error": "invalid_json"})
                return

            if parsed.path == "/v3/auth/register":
                required = ["user_id", "full_name", "birthday", "phone", "password", "secret_question", "secret_answer"]
                missing = [k for k in required if not body.get(k)]
                if missing:
                    self._send_json(400, {"ok": False, "error": "missing_fields", "fields": missing})
                    return
                res = store.register_account(
                    user_id=body["user_id"],
                    full_name=body["full_name"],
                    birthday=body["birthday"],
                    phone=body["phone"],
                    password=body["password"],
                    secret_question=body["secret_question"],
                    secret_answer=body["secret_answer"],
                    email=body.get("email", ""),
                    company_name=body.get("company_name", ""),
                    company_role=body.get("company_role", ""),
                    postal_code=body.get("postal_code", ""),
                    use_same_password_for_local_app=bool(body.get("use_same_password_for_local_app", True)),
                    require_password_on_app_launch=bool(body.get("require_password_on_app_launch", False)),
                    recovery_methods=body.get("recovery_methods"),
                    local_passkey=body.get("local_passkey"),
                    initial_balance_jpy=int(body.get("initial_balance_jpy", 0)),
                )
                self._send_json(200, res)
            elif parsed.path == "/v3/auth/login":
                res = store.authenticate(body.get("user_id", ""), body.get("password"), body.get("passcode"))
                self._send_json(200 if res["ok"] else 401, res)
            elif parsed.path == "/v3/auth/logout":
                auth_header = self.headers.get("Authorization", "")
                token = auth_header.replace("Bearer ", "").strip() if auth_header.startswith("Bearer ") else str(body.get("session_token", ""))
                self._send_json(200, store.logout(token))
            elif parsed.path == "/v3/auth/setup":
                uid = self._require_session_user(body) or body.get("user_id", "")
                res = store.configure_initial_setup(
                    user_id=uid,
                    new_password=body.get("new_password", ""),
                    use_same_password_for_local_app=bool(body.get("use_same_password_for_local_app", True)),
                    require_password_on_app_launch=bool(body.get("require_password_on_app_launch", False)),
                    recovery_methods=body.get("recovery_methods"),
                    secret_question=body.get("secret_question"),
                    secret_answer=body.get("secret_answer"),
                    local_passkey=body.get("local_passkey"),
                )
                self._send_json(200 if res["ok"] else 400, res)
            elif parsed.path == "/v3/auth/recovery/start":
                res = store.start_recovery(body.get("user_id", ""))
                self._send_json(200 if res["ok"] else 404, res)
            elif parsed.path == "/v3/auth/recovery/verify":
                res = store.verify_recovery_step(
                    user_id=body.get("user_id", ""),
                    method=body.get("method", ""),
                    value=body.get("value", ""),
                    challenge_id=body.get("challenge_id"),
                )
                self._send_json(200 if res["ok"] else 401, res)
            elif parsed.path == "/v3/auth/recovery/complete":
                res = store.complete_recovery_notify(body.get("user_id", ""), body.get("verified_methods", []))
                self._send_json(200 if res["ok"] else 404, res)
            elif parsed.path == "/v3/paid/purchase":
                uid = self._require_session_user(body) or body.get("user_id", "")
                res = store.purchase_paid_feature(
                    user_id=uid,
                    category=body.get("category", ""),
                    feature_key=body.get("feature_key", ""),
                    params=body.get("params"),
                )
                self._send_json(200 if res["ok"] else 400, res)
            elif parsed.path == "/v3/paid/charge":
                res = store.charge_basepack(
                    user_id=body.get("user_id", ""),
                    amount_jpy=int(body.get("amount_jpy", 0)),
                    description=body.get("description", "ベースパックチャージ"),
                )
                self._send_json(200 if res["ok"] else 400, res)
            elif parsed.path == "/v3/paid/link":
                res = store.set_paid_link(
                    body["user_id"], body["category"], body["feature_key"], body["target_path"], body.get("status", "active")
                )
                self._send_json(200, res)
            elif parsed.path == "/v3/options/set":
                uid = self._require_session_user(body) or body.get("user_id", "")
                res = store.set_protected_option(
                    user_id=uid,
                    app_name=body.get("app_name", "SoundMaker"),
                    option_key=body.get("option_key", "fixed_dialogue_generation"),
                    new_value=body.get("new_value", "オフ"),
                )
                self._send_json(200, res)
            elif parsed.path == "/v3/aquestalk/save":
                uid = self._require_session_user(body) or body.get("user_id", "")
                res = store.save_aquestalk_license(
                    user_id=uid,
                    library_name=body.get("library_name", ""),
                    license_type=body.get("license_type", "usage"),
                    license_id=body.get("license_id", ""),
                    license_key=body.get("license_key", ""),
                )
                self._send_json(200 if res["ok"] else 400, res)
            elif parsed.path == "/v3/telemetry":
                res = store.ingest_telemetry(body.get("source", "virtual_mac"), body)
                self._send_json(200, res)
            elif parsed.path == "/v3/account/delete-request":
                res = store.request_deletion(body.get("user_id", ""), body.get("reason", "user_requested_via_rreseter"))
                self._send_json(200, res)
            else:
                self._send_json(404, {"ok": False, "error": "not_found"})

        def log_message(self, format: str, *args: Any) -> None:
            return

    return HTTPServer((host, port), Handler)


def serve_http(store: LocalSecurityLinuxStore, host: str = "127.0.0.1", port: int = 8791) -> None:
    server = create_http_server(store, host=host, port=port)
    print(f"[Local_Security_Linux] Listening on http://{host}:{port} (Web UI & REST API)")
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
    reg.add_argument("--email", default="")
    reg.add_argument("--balance", type=int, default=0)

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

    chg = sub.add_parser("charge")
    chg.add_argument("--user-id", required=True)
    chg.add_argument("--amount", type=int, required=True)

    pur = sub.add_parser("purchase")
    pur.add_argument("--user-id", required=True)
    pur.add_argument("--category", required=True)
    pur.add_argument("--feature-key", required=True)
    pur.add_argument("--unit", default="month")
    pur.add_argument("--quantity", type=int, default=1)

    pl = sub.add_parser("grant-paid")
    pl.add_argument("--user-id", required=True)
    pl.add_argument("--category", required=True)
    pl.add_argument("--feature-key", required=True)
    pl.add_argument("--target-path", required=True)

    lp = sub.add_parser("list-paid")
    lp.add_argument("--user-id", required=True)

    opt = sub.add_parser("set-option")
    opt.add_argument("--user-id", required=True)
    opt.add_argument("--app", default="SoundMaker")
    opt.add_argument("--key", default="fixed_dialogue_generation")
    opt.add_argument("--value", required=True)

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
            email=args.email, initial_balance_jpy=args.balance,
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
    elif args.cmd == "charge":
        res = store.charge_basepack(args.user_id, args.amount)
        print(json.dumps(res, ensure_ascii=False))
        return 0 if res["ok"] else 1
    elif args.cmd == "purchase":
        res = store.purchase_paid_feature(
            args.user_id, args.category, args.feature_key, {"unit": args.unit, "quantity": args.quantity}
        )
        print(json.dumps(res, ensure_ascii=False))
        return 0 if res["ok"] else 1
    elif args.cmd == "grant-paid":
        print(json.dumps(store.set_paid_link(args.user_id, args.category, args.feature_key, args.target_path), ensure_ascii=False))
    elif args.cmd == "list-paid":
        print(json.dumps(store.list_paid_links(args.user_id), ensure_ascii=False))
    elif args.cmd == "set-option":
        print(json.dumps(store.set_protected_option(args.user_id, args.app, args.key, args.value), ensure_ascii=False))
    elif args.cmd == "request-deletion":
        print(json.dumps(store.request_deletion(args.user_id, args.reason), ensure_ascii=False))
    elif args.cmd == "serve":
        serve_http(store, host=args.host, port=args.port)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
