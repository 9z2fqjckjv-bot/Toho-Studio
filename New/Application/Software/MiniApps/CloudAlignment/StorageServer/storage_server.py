#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
TohoStudio 独自ストレージクラウド API サーバー（MacMini 2018 外付けHDD/SSD 連携用）
- デフォルト待ち受け: 127.0.0.1:8099（Caddy / Cloudflare Tunnel 経由で HTTPS 公開する前提）
- 個人向け（personal）または 1組織向け（organization）の専用ディレクトリへ隔離保存
"""

import os
import secrets
import shutil
import threading
import time
from collections import defaultdict, deque
from pathlib import Path
from typing import Deque, Dict, Optional

from fastapi import Depends, FastAPI, Header, HTTPException, Request
from fastapi.responses import FileResponse
from pydantic import BaseModel
import uvicorn

from storage_db import (
    DEFAULT_DB_PATH,
    authenticate_google,
    authenticate_local,
    init_db,
    issue_session,
    lookup_access_token,
    revoke_access_token,
    rotate_refresh_token,
    write_audit,
)

HOST = os.environ.get("TOHO_STORAGE_HOST", "127.0.0.1")
PORT = int(os.environ.get("TOHO_STORAGE_PORT", "8099"))
GOOGLE_CLIENT_IDS = [
    c.strip() for c in os.environ.get("TOHO_GOOGLE_CLIENT_IDS", "").split(",") if c.strip()
]

app = FastAPI(title="TohoStudio Self-Hosted Storage Server", version="1.0.0", docs_url=None, redoc_url=None)
init_db(DEFAULT_DB_PATH)

# ログイン総当たり対策（IP単位で 5 分間に 20 回まで）
_LOGIN_ATTEMPTS: Dict[str, Deque[float]] = defaultdict(deque)
_RATE_LOCK = threading.Lock()


def _check_rate_limit(ip: str) -> None:
    now = time.time()
    with _RATE_LOCK:
        q = _LOGIN_ATTEMPTS[ip]
        while q and now - q[0] > 300:
            q.popleft()
        if len(q) >= 20:
            raise HTTPException(status_code=429, detail="ログイン試行回数が上限を超えました。5分後に再試行してください。")
        q.append(now)


class LoginRequest(BaseModel):
    tenant_id: str
    username: str
    password: str


class GoogleAuthRequest(BaseModel):
    tenant_id: str
    id_token: str


class RefreshRequest(BaseModel):
    refresh_token: str


def _bearer(authorization: Optional[str] = Header(default=None)) -> str:
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="認証トークンがありません")
    return authorization.split(" ", 1)[1].strip()


def _current_session(token: str = Depends(_bearer)) -> Dict:
    sess = lookup_access_token(token, db_path=DEFAULT_DB_PATH)
    if not sess:
        raise HTTPException(status_code=401, detail="セッションが無効または期限切れです")
    return sess


def _resolve_tenant_path(sess: Dict, rel_path: str) -> Path:
    root = Path(sess["storage_root"]).resolve()
    # 組織テナント内でユーザーごとに分けたい場合と共有したい場合の両方に対応できるよう、
    # テナントルート直下に展開する（ユーザー別の分離が必要な場合は別テナントを切る設計）
    parts = [p for p in rel_path.split("/") if p and p not in (".", "..")]
    target = (root.joinpath(*parts)).resolve() if parts else root
    if target != root and root not in target.parents:
        raise HTTPException(status_code=400, detail="不正なパスです")
    return target


def _dir_usage_bytes(root: Path) -> int:
    total = 0
    if not root.exists():
        return 0
    for p in root.rglob("*"):
        if p.is_file() and not p.name.startswith(".tmp_"):
            try:
                total += p.stat().st_size
            except OSError:
                pass
    return total


@app.get("/health")
def health():
    return {"status": "ok"}


@app.post("/api/v1/auth/login")
def login(body: LoginRequest, request: Request):
    ip = request.client.host if request.client else "unknown"
    _check_rate_limit(ip)
    user = authenticate_local(body.tenant_id, body.username, body.password, db_path=DEFAULT_DB_PATH)
    if not user:
        write_audit(body.tenant_id, body.username, "login_failed", f"ip={ip}")
        raise HTTPException(status_code=401, detail="テナントID、ユーザー名、またはパスワードが正しくありません")
    tokens = issue_session(int(user["id"]), db_path=DEFAULT_DB_PATH)
    write_audit(user["tenant_id"], user["username"], "login_success", f"ip={ip}")
    return {
        **tokens,
        "user": {
            "username": user["username"],
            "display_name": user["display_name"],
            "email": user["email"] or "",
            "role": user["role"],
        },
        "tenant": {
            "tenant_id": user["tenant_id"],
            "name": user["tenant_name"],
            "type": user["tenant_type"],
        },
    }


@app.post("/api/v1/auth/google")
def login_google(body: GoogleAuthRequest, request: Request):
    ip = request.client.host if request.client else "unknown"
    _check_rate_limit(ip)
    if not GOOGLE_CLIENT_IDS:
        raise HTTPException(status_code=503, detail="サーバー側で TOHO_GOOGLE_CLIENT_IDS が未設定です")
    try:
        from google.oauth2 import id_token as google_id_token
        from google.auth.transport import requests as google_requests

        claims = google_id_token.verify_oauth2_token(body.id_token, google_requests.Request())
    except Exception as exc:
        write_audit(body.tenant_id, None, "google_login_failed", str(exc))
        raise HTTPException(status_code=401, detail="Google ID トークンの検証に失敗しました")

    if claims.get("aud") not in GOOGLE_CLIENT_IDS:
        raise HTTPException(status_code=401, detail="許可されていない OAuth クライアントです")
    if not claims.get("email_verified"):
        raise HTTPException(status_code=401, detail="メール未確認の Google アカウントです")

    user = authenticate_google(body.tenant_id, claims["sub"], claims.get("email", ""), db_path=DEFAULT_DB_PATH)
    if not user:
        raise HTTPException(status_code=403, detail="このテナントに登録されていない Google アカウントです")

    tokens = issue_session(int(user["id"]), db_path=DEFAULT_DB_PATH)
    write_audit(user["tenant_id"], user["username"], "google_login_success", f"ip={ip}")
    return {
        **tokens,
        "user": {
            "username": user["username"],
            "display_name": user["display_name"],
            "email": user["email"] or claims.get("email", ""),
            "role": user["role"],
        },
        "tenant": {
            "tenant_id": user["tenant_id"],
            "name": user["tenant_name"],
            "type": user["tenant_type"],
        },
    }


@app.post("/api/v1/auth/refresh")
def refresh(body: RefreshRequest):
    tokens = rotate_refresh_token(body.refresh_token, db_path=DEFAULT_DB_PATH)
    if not tokens:
        raise HTTPException(status_code=401, detail="リフレッシュトークンが無効または期限切れです")
    return tokens


@app.post("/api/v1/auth/logout")
def logout(token: str = Depends(_bearer)):
    revoke_access_token(token, db_path=DEFAULT_DB_PATH)
    return {"ok": True}


@app.get("/api/v1/quota")
def quota(sess: Dict = Depends(_current_session)):
    root = Path(sess["storage_root"]).resolve()
    used = _dir_usage_bytes(root)
    disk = shutil.disk_usage(root) if root.exists() else None
    return {
        "tenant_id": sess["tenant_id"],
        "used_bytes": used,
        "quota_bytes": int(sess["quota_bytes"]),
        "disk_free_bytes": disk.free if disk else None,
    }


@app.get("/api/v1/list")
def list_dir(path: str = "", sess: Dict = Depends(_current_session)):
    target = _resolve_tenant_path(sess, path)
    if not target.exists():
        return {"entries": []}
    if not target.is_dir():
        raise HTTPException(status_code=400, detail="指定パスはフォルダではありません")
    root = Path(sess["storage_root"]).resolve()
    entries = []
    for child in sorted(target.iterdir(), key=lambda p: (not p.is_dir(), p.name)):
        if child.name.startswith("."):
            continue
        st = child.stat()
        entries.append(
            {
                "name": child.name,
                "path": str(child.relative_to(root)),
                "is_folder": child.is_dir(),
                "size": 0 if child.is_dir() else st.st_size,
                "modified_at": st.st_mtime,
            }
        )
    return {"entries": entries}


@app.put("/api/v1/files/{rel_path:path}")
async def upload_file(rel_path: str, request: Request, sess: Dict = Depends(_current_session)):
    target = _resolve_tenant_path(sess, rel_path)
    root = Path(sess["storage_root"]).resolve()
    if target == root:
        raise HTTPException(status_code=400, detail="ファイル名を指定してください")
    target.parent.mkdir(parents=True, exist_ok=True)

    existing_size = target.stat().st_size if target.exists() and target.is_file() else 0
    used_other = _dir_usage_bytes(root) - existing_size
    quota_bytes = int(sess["quota_bytes"])

    tmp = target.parent / f".tmp_{secrets.token_hex(8)}"
    written = 0
    try:
        with open(tmp, "wb") as f:
            async for chunk in request.stream():
                written += len(chunk)
                if used_other + written > quota_bytes:
                    raise HTTPException(status_code=507, detail="割り当て容量の上限に達しました")
                f.write(chunk)
        os.replace(tmp, target)
    except Exception:
        if tmp.exists():
            tmp.unlink(missing_ok=True)
        raise

    write_audit(sess["tenant_id"], sess["username"], "upload", f"{rel_path} ({written}B)")
    return {"ok": True, "path": rel_path, "size": written}


@app.get("/api/v1/files/{rel_path:path}")
def download_file(rel_path: str, sess: Dict = Depends(_current_session)):
    target = _resolve_tenant_path(sess, rel_path)
    if not target.exists() or not target.is_file():
        raise HTTPException(status_code=404, detail="ファイルが見つかりません")
    return FileResponse(path=str(target), filename=target.name)


@app.delete("/api/v1/files/{rel_path:path}")
def delete_file(rel_path: str, sess: Dict = Depends(_current_session)):
    target = _resolve_tenant_path(sess, rel_path)
    root = Path(sess["storage_root"]).resolve()
    if target == root or not target.exists():
        return {"ok": True}
    if target.is_dir():
        shutil.rmtree(target)
    else:
        target.unlink()
    write_audit(sess["tenant_id"], sess["username"], "delete", rel_path)
    return {"ok": True}


if __name__ == "__main__":
    uvicorn.run(app, host=HOST, port=PORT)
