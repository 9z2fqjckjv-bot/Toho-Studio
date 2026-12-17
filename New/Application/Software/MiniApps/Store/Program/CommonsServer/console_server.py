#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
TohoStudio Open Commons - 「何でも屋」専用・運営管理コンソール (127.0.0.1:8098 限定バインド)
- 外部インターネットからは物理的に到達不能（MacBookNeo からの SSH トンネル経由専用）
- 出品審査ワークベンチ（AI一次審査スコア・ClamAV結果確認・ワンクリック承認＆Ed25519コード署名）
- 光ルーター (192.168.3.1) ポート開放＆デュアル回線 (PRIMARY / Rakuten Pocket Wi-Fi) リアルタイム診断
- ハッシュチェーン配布監査ログ検証＆BAN管理
"""

import os
import io
import csv
import json
import shutil
from typing import Optional

from fastapi import FastAPI, HTTPException, Header, Query
from fastapi.responses import HTMLResponse, StreamingResponse
from pydantic import BaseModel
import uvicorn

from commons_db import (
    PUBLIC_KEY_HEX,
    STORAGE_ROOT,
    _DB_WRITE_LOCK,
    get_conn,
    utc_iso,
    serialize_item_dict,
    approve_item,
    reject_or_suspend_item,
    rebuild_signed_snapshot,
    verify_audit_hash_chain,
)
from network_guard import get_wan_policy, run_router_diagnostics

import hmac

CONSOLE_HOST = os.environ.get("COMMONS_CONSOLE_HOST", "127.0.0.1")
CONSOLE_PORT = int(os.environ.get("COMMONS_CONSOLE_PORT", "8098"))
ADMIN_TOKEN = os.environ.get("COMMONS_ADMIN_TOKEN", "")

console_app = FastAPI(title="TohoStudio Open Commons Admin Console", version="3.0.0")


def _check_admin(token: Optional[str]) -> None:
    if not ADMIN_TOKEN or not token or not hmac.compare_digest(token, ADMIN_TOKEN):
        raise HTTPException(status_code=401, detail="管理者トークンが一致しません。")


@console_app.get("/admin/api/overview")
def admin_overview(x_admin_token: Optional[str] = Header(default=None)):
    _check_admin(x_admin_token)
    disk = shutil.disk_usage(STORAGE_ROOT)
    with get_conn() as conn:
        counts = {
            r["review_status"]: r["cnt"]
            for r in conn.execute("SELECT review_status, COUNT(*) AS cnt FROM commons_items GROUP BY review_status").fetchall()
        }
        blobs = conn.execute("SELECT COUNT(*) AS cnt, COALESCE(SUM(size_bytes),0) AS bytes FROM cas_blobs").fetchone()
        deliveries = conn.execute("SELECT COUNT(*) AS cnt FROM delivery_audit_logs").fetchone()["cnt"]
        seq = conn.execute("SELECT val FROM meta_counters WHERE name = 'catalog_seq'").fetchone()["val"]

    return {
        "wan_policy": get_wan_policy(),
        "catalog_seq": seq,
        "ed25519_pubkey_hex": PUBLIC_KEY_HEX,
        "status_counts": counts,
        "cas_unique_blobs": blobs["cnt"],
        "cas_vault_bytes": blobs["bytes"],
        "total_deliveries": deliveries,
        "storage_disk": {
            "total_gb": round(disk.total / (1024**3), 2),
            "used_gb": round(disk.used / (1024**3), 2),
            "free_gb": round(disk.free / (1024**3), 2),
        },
        "audit_chain": verify_audit_hash_chain(),
    }


@console_app.post("/admin/api/router-diagnostics")
def admin_router_diag(x_admin_token: Optional[str] = Header(default=None)):
    _check_admin(x_admin_token)
    return run_router_diagnostics()


@console_app.get("/admin/api/items")
def admin_list_items(
    status: str = Query(default="ALL"),
    q: str = Query(default=""),
    x_admin_token: Optional[str] = Header(default=None),
):
    _check_admin(x_admin_token)
    with get_conn() as conn:
        clauses = ["1=1"]
        params = []
        if status != "ALL":
            clauses.append("review_status = ?")
            params.append(status)
        if q.strip():
            lk = f"%{q.strip()}%"
            clauses.append("(ts_id LIKE ? OR title LIKE ? OR creator_name LIKE ?)")
            params.extend([lk, lk, lk])
        rows = conn.execute(
            f"SELECT * FROM commons_items WHERE {' AND '.join(clauses)} ORDER BY updated_at DESC LIMIT 200",
            params,
        ).fetchall()
        out = []
        for r in rows:
            d = serialize_item_dict(conn, r)
            d["ai_risk_score"] = r["ai_risk_score"]
            d["ai_review_note"] = r["ai_review_note"]
            d["clamav_status"] = r["clamav_status"]
            out.append(d)
    return {"items": out}


class ReviewActionBody(BaseModel):
    action: str  # APPROVE | REJECT | SUSPEND
    reason: str = ""


@console_app.post("/admin/api/items/{ts_id}/review")
def admin_review_item(ts_id: str, body: ReviewActionBody, x_admin_token: Optional[str] = Header(default=None)):
    _check_admin(x_admin_token)
    act = body.action.upper()
    if act == "APPROVE":
        return approve_item(ts_id)
    if act in ("REJECT", "SUSPEND"):
        target = "REJECTED" if act == "REJECT" else "SUSPENDED"
        return reject_or_suspend_item(ts_id, target, body.reason or f"管理者による{target}")
    raise HTTPException(status_code=400, detail="不正な操作種別です。")


@console_app.post("/admin/api/rebuild-snapshot")
def admin_rebuild_snapshot(x_admin_token: Optional[str] = Header(default=None)):
    _check_admin(x_admin_token)
    return rebuild_signed_snapshot()


class BanBody(BaseModel):
    entity_key: str  # e.g. uuid:XXXX or ip:1.2.3.4
    reason: str


@console_app.get("/admin/api/bans")
def admin_list_bans(x_admin_token: Optional[str] = Header(default=None)):
    _check_admin(x_admin_token)
    with get_conn() as conn:
        rows = conn.execute("SELECT * FROM banned_entities ORDER BY banned_at DESC").fetchall()
        return {"bans": [dict(r) for r in rows]}


@console_app.post("/admin/api/bans")
def admin_add_ban(body: BanBody, x_admin_token: Optional[str] = Header(default=None)):
    _check_admin(x_admin_token)
    with _DB_WRITE_LOCK, get_conn() as conn:
        conn.execute(
            "INSERT OR REPLACE INTO banned_entities (entity_key, reason, banned_at) VALUES (?, ?, ?)",
            (body.entity_key.strip(), body.reason.strip(), utc_iso()),
        )
    return {"ok": True}


@console_app.delete("/admin/api/bans/{entity_key:path}")
def admin_remove_ban(entity_key: str, x_admin_token: Optional[str] = Header(default=None)):
    _check_admin(x_admin_token)
    with _DB_WRITE_LOCK, get_conn() as conn:
        conn.execute("DELETE FROM banned_entities WHERE entity_key = ?", (entity_key,))
    return {"ok": True}


@console_app.get("/admin/api/audit-logs")
def admin_audit_logs(format: str = "json", x_admin_token: Optional[str] = Header(default=None)):
    _check_admin(x_admin_token)
    with get_conn() as conn:
        rows = conn.execute("SELECT * FROM delivery_audit_logs ORDER BY log_id DESC LIMIT 500").fetchall()
        items = [dict(r) for r in rows]

    if format == "csv":
        buf = io.StringIO()
        writer = csv.DictWriter(
            buf,
            fieldnames=["log_id", "ts_id", "downloader_user_id", "device_hardware_uuid", "remote_ip", "access_type", "entry_hash", "delivered_at"],
        )
        writer.writeheader()
        for it in items:
            writer.writerow({k: it.get(k, "") for k in writer.fieldnames})
        return StreamingResponse(
            iter([buf.getvalue().encode("utf-8-sig")]),
            media_type="text/csv",
            headers={"Content-Disposition": "attachment; filename=delivery_audit_logs.csv"},
        )

    return {"chain_verification": verify_audit_hash_chain(), "logs": items}


CONSOLE_HTML = """<!DOCTYPE html>
<html lang="ja">
<head>
<meta charset="utf-8" />
<title>TohoStudio オープンDB 運営管理コンソール (何でも屋専用・非公開)</title>
<style>
  body { font-family: -apple-system, BlinkMacSystemFont, "Hiragino Sans", sans-serif; margin: 0; background: #0f172a; color: #e2e8f0; }
  header { background: #1e293b; padding: 14px 24px; display: flex; justify-content: space-between; align-items: center; border-bottom: 1px solid #334155; }
  .badge { padding: 4px 10px; border-radius: 999px; font-size: 12px; font-weight: 700; background: #0284c7; color: #fff; }
  .badge.warn { background: #d97706; }
  .badge.ok { background: #16a34a; }
  nav { display: flex; gap: 8px; padding: 12px 24px; background: #1e293b; border-bottom: 1px solid #334155; }
  nav button { background: #334155; color: #e2e8f0; border: none; padding: 8px 16px; border-radius: 6px; cursor: pointer; font-weight: 600; }
  nav button.active { background: #2563eb; color: #fff; }
  main { padding: 20px 24px; max-width: 1320px; margin: 0 auto; }
  .cards { display: grid; grid-template-columns: repeat(auto-fit, minmax(220px, 1fr)); gap: 14px; margin-bottom: 20px; }
  .card { background: #1e293b; border: 1px solid #334155; border-radius: 10px; padding: 16px; }
  .card h4 { margin: 0 0 6px 0; font-size: 12px; color: #94a3b8; }
  .card .val { font-size: 22px; font-weight: 700; }
  table { width: 100%; border-collapse: collapse; background: #1e293b; border-radius: 8px; overflow: hidden; font-size: 13px; }
  th, td { padding: 10px 12px; border-bottom: 1px solid #334155; text-align: left; vertical-align: top; }
  th { background: #0f172a; color: #94a3b8; }
  button.btn { padding: 6px 12px; border-radius: 6px; border: none; cursor: pointer; font-weight: 600; font-size: 12px; margin-right: 4px; }
  .btn-ok { background: #16a34a; color: #fff; }
  .btn-ng { background: #dc2626; color: #fff; }
  .btn-sub { background: #475569; color: #fff; }
  input, select { background: #0f172a; color: #e2e8f0; border: 1px solid #475569; border-radius: 6px; padding: 6px 10px; }
  pre { background: #020617; padding: 12px; border-radius: 8px; overflow-x: auto; font-size: 12px; border: 1px solid #334155; }
</style>
</head>
<body>
<header>
  <div>
    <strong>TohoStudio オープンDB 運営管理コンソール</strong>
    <span class="badge" style="margin-left:8px;">127.0.0.1 非公開ループバック限定</span>
  </div>
  <div style="display:flex; gap:8px; align-items:center;">
    <span id="wanBadge" class="badge">回線確認中...</span>
    <input id="admToken" type="password" value="nanndemoya-commons-admin-2026" style="width:230px;" />
    <button class="btn btn-sub" onclick="refreshAll()">再読込</button>
  </div>
</header>
<nav>
  <button id="tab-overview" class="active" onclick="switchTab('overview')">1. 総合＆回線・ルーター診断</button>
  <button id="tab-review" onclick="switchTab('review')">2. 出品審査ワークベンチ</button>
  <button id="tab-catalog" onclick="switchTab('catalog')">3. 公開カタログ＆引用ツリー</button>
  <button id="tab-audit" onclick="switchTab('audit')">4. 配布トラッキング＆BAN管理</button>
</nav>
<main>
  <section id="sec-overview">
    <div class="cards" id="overviewCards"></div>
    <div class="card" style="margin-bottom:16px;">
      <h3>光ルーター (192.168.3.1) ポート開放 ＆ デュアル回線 自動診断</h3>
      <p style="font-size:13px;color:#94a3b8;">db.nanndemoya.net のDNS・UPnP自動開放可否・NordVPN応答ルーティング・予備回線状態をワンクリックで点検します。</p>
      <button class="btn btn-ok" onclick="runDiag()">ルーター＆回線診断を実行</button>
      <button class="btn btn-sub" onclick="rebuildSnap()">ストア配布用 署名DBを再生成</button>
      <pre id="diagOut">「ルーター＆回線診断を実行」を押すと結果が表示されます。</pre>
    </div>
  </section>

  <section id="sec-review" style="display:none;">
    <h3>審査待ち・自動検疫通過キュー (AI_CHECKED)</h3>
    <table>
      <thead><tr><th>ID</th><th>種別 / 対象ソフト</th><th>タイトル・作者</th><th>検疫 / Qwen一次審査</th><th>価格・許諾</th><th>審査操作</th></tr></thead>
      <tbody id="reviewBody"></tbody>
    </table>
  </section>

  <section id="sec-catalog" style="display:none;">
    <div style="margin-bottom:12px; display:flex; gap:8px;">
      <input id="catSearch" placeholder="ts番号・タイトル・作者で検索..." style="width:280px;" />
      <button class="btn btn-ok" onclick="loadCatalog()">検索</button>
    </div>
    <table>
      <thead><tr><th>ID / Seq</th><th>種別</th><th>タイトル・作者</th><th>DL数 / 親子引用</th><th>コード署名</th><th>状態操作</th></tr></thead>
      <tbody id="catalogBody"></tbody>
    </table>
  </section>

  <section id="sec-audit" style="display:none;">
    <div class="card" style="margin-bottom:16px;">
      <h3>端末UUID / IP アクセス遮断 (BAN追加)</h3>
      <input id="banKey" placeholder="例: uuid:XXXX または ip:203.0.113.5" style="width:260px;" />
      <input id="banReason" placeholder="遮断理由" style="width:260px;" />
      <button class="btn btn-ng" onclick="addBan()">即時BAN登録</button>
      <div id="banList" style="margin-top:10px;font-size:12px;"></div>
    </div>
    <h3>配布・入手トラッキング監査ログ（ハッシュチェーン改ざん検知付き）</h3>
    <div id="chainStatus" style="margin-bottom:8px;font-size:13px;"></div>
    <table>
      <thead><tr><th>Log#</th><th>日時</th><th>作品ID</th><th>利用者ID</th><th>端末IOPlatformUUID</th><th>権限</th><th>EntryHash先頭</th></tr></thead>
      <tbody id="auditBody"></tbody>
    </table>
  </section>
</main>
<script>
function hdr() { return { "X-Admin-Token": document.getElementById("admToken").value, "Content-Type": "application/json" }; }
function switchTab(name) {
  ["overview","review","catalog","audit"].forEach(t => {
    document.getElementById("sec-" + t).style.display = (t === name) ? "block" : "none";
    document.getElementById("tab-" + t).className = (t === name) ? "active" : "";
  });
  refreshAll();
}
async function loadOverview() {
  const r = await fetch("/admin/api/overview", { headers: hdr() });
  const d = await r.json();
  const wb = document.getElementById("wanBadge");
  wb.textContent = d.wan_policy.server_mode_label;
  wb.className = d.wan_policy.server_mode === "FULL_ACTIVE" ? "badge ok" : "badge warn";
  document.getElementById("overviewCards").innerHTML = `
    <div class="card"><h4>公開承認済み作品数</h4><div class="val">${d.status_counts.APPROVED || 0} 件</div></div>
    <div class="card"><h4>審査待ちキュー</h4><div class="val">${d.status_counts.AI_CHECKED || 0} 件</div></div>
    <div class="card"><h4>最新カタログSeq番号</h4><div class="val">#${d.catalog_seq}</div></div>
    <div class="card"><h4>CAS重複排除保管容量</h4><div class="val">${(d.cas_vault_bytes/1048576).toFixed(2)} MB (${d.cas_unique_blobs}塊)</div></div>
    <div class="card"><h4>ストレージ空き容量</h4><div class="val">${d.storage_disk.free_gb} GB</div></div>
    <div class="card"><h4>累計配布監査ログ</h4><div class="val">${d.total_deliveries} 回 (${d.audit_chain.valid ? "整合OK" : "改ざん警告"})</div></div>
  `;
}
async function runDiag() {
  document.getElementById("diagOut").textContent = "診断中...";
  const r = await fetch("/admin/api/router-diagnostics", { method: "POST", headers: hdr() });
  document.getElementById("diagOut").textContent = JSON.stringify(await r.json(), null, 2);
}
async function rebuildSnap() {
  const r = await fetch("/admin/api/rebuild-snapshot", { method: "POST", headers: hdr() });
  alert("署名付きスナップショットを再生成しました: Seq #" + (await r.json()).catalog_seq);
  loadOverview();
}
async function loadReview() {
  const r = await fetch("/admin/api/items?status=AI_CHECKED", { headers: hdr() });
  const d = await r.json();
  document.getElementById("reviewBody").innerHTML = d.items.map(it => `
    <tr>
      <td><strong>${it.ts_id}</strong></td>
      <td>${it.asset_kind}<br/><small>${it.target_software}</small></td>
      <td><strong>${it.title}</strong><br/><small>by ${it.creator_name} (${it.file_name})</small></td>
      <td>AIリスク: <strong>${it.ai_risk_score}</strong>/100<br/><small>${it.ai_review_note}<br/>${it.clamav_status}</small></td>
      <td>¥${it.price_jpy}<br/><small>範囲:${it.license.usage_scope} / 引用:${it.license.citation_rule}</small></td>
      <td>
        <button class="btn btn-ok" onclick="reviewAct('${it.ts_id}','APPROVE')">承認・署名公開</button>
        <button class="btn btn-ng" onclick="reviewAct('${it.ts_id}','REJECT')">却下</button>
      </td>
    </tr>
  `).join("") || "<tr><td colspan='6'>現在審査待ちの作品はありません。</td></tr>";
}
async function reviewAct(tsId, act) {
  const reason = act === "APPROVE" ? "" : (prompt("却下・停止理由を入力してください:") || "ガイドライン不適合");
  await fetch(`/admin/api/items/${tsId}/review`, { method: "POST", headers: hdr(), body: JSON.stringify({ action: act, reason }) });
  refreshAll();
}
async function loadCatalog() {
  const q = encodeURIComponent(document.getElementById("catSearch").value || "");
  const r = await fetch(`/admin/api/items?status=APPROVED&q=${q}`, { headers: hdr() });
  const d = await r.json();
  document.getElementById("catalogBody").innerHTML = d.items.map(it => `
    <tr>
      <td><strong>${it.ts_id}</strong><br/><small>Seq #${it.catalog_seq}</small></td>
      <td>${it.asset_kind}</td>
      <td><strong>${it.title}</strong><br/><small>${it.creator_name}</small></td>
      <td>DL: ${it.downloads_count}<br/><small>親:${it.parent_ts_ids.join(",")||"なし"} / 子:${it.children_count}件</small></td>
      <td><small>${it.ed25519_code_sig ? "Ed25519署名済" : "メディア素材"}</small></td>
      <td><button class="btn btn-ng" onclick="reviewAct('${it.ts_id}','SUSPEND')">公開停止</button></td>
    </tr>
  `).join("");
}
async function loadAudit() {
  const r = await fetch("/admin/api/audit-logs", { headers: hdr() });
  const d = await r.json();
  document.getElementById("chainStatus").textContent =
    `ハッシュチェーン検証: ${d.chain_verification.valid ? "✅ 正常 (改ざんなし)" : "❌ 不整合検知"} / 検証件数: ${d.chain_verification.checked_count}件`;
  document.getElementById("auditBody").innerHTML = d.logs.map(l => `
    <tr>
      <td>#${l.log_id}</td><td>${l.delivered_at}</td><td>${l.ts_id}</td>
      <td>${l.downloader_user_id}</td><td><small>${l.device_hardware_uuid}</small></td>
      <td>${l.access_type}</td><td><code>${l.entry_hash.slice(0,16)}...</code></td>
    </tr>
  `).join("");
  const br = await fetch("/admin/api/bans", { headers: hdr() });
  const bd = await br.json();
  document.getElementById("banList").innerHTML = bd.bans.map(b =>
    `<div>🚫 <code>${b.entity_key}</code> (${b.reason}) <button class="btn btn-sub" onclick="delBan('${b.entity_key}')">解除</button></div>`
  ).join("");
}
async function addBan() {
  const entity_key = document.getElementById("banKey").value;
  const reason = document.getElementById("banReason").value || "不正操作検知";
  if (!entity_key) return;
  await fetch("/admin/api/bans", { method: "POST", headers: hdr(), body: JSON.stringify({ entity_key, reason }) });
  loadAudit();
}
async function delBan(key) {
  await fetch(`/admin/api/bans/${encodeURIComponent(key)}`, { method: "DELETE", headers: hdr() });
  loadAudit();
}
function refreshAll() { loadOverview(); loadReview(); loadCatalog(); loadAudit(); }
refreshAll();
</script>
</body>
</html>
"""


@console_app.get("/", response_class=HTMLResponse)
def render_console_ui():
    return CONSOLE_HTML


if __name__ == "__main__":
    uvicorn.run(console_app, host=CONSOLE_HOST, port=CONSOLE_PORT)
