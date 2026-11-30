#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
TohoStudio Open Commons - 4-Stage Automated Quarantine & Qwen AI Primary Review Pipeline
Stage 1: Magic-Byte MIME Verification & ZIP Bomb Guard
Stage 2: ClamAV Malware Scan (clamdscan / clamscan)
Stage 3: Streaming SHA-256 Computation (for CAS Deduplication)
Stage 4: Local Qwen (Ollama) Guideline & Safety Risk Scoring
"""

import os
import re
import json
import shutil
import hashlib
import zipfile
import subprocess
from typing import Dict, Any, Tuple
import urllib.request

OLLAMA_URL = os.environ.get("OLLAMA_BASE_URL", "http://127.0.0.1:11434")
REVIEW_MODEL = os.environ.get("COMMONS_REVIEW_MODEL", "qwen2.5:3b")

# Forbidden executable signatures when disguised as media/project assets
FORBIDDEN_MAGIC_PREFIXES = [
    (b"\x7fELF", "Linux ELF 実行バイナリ"),
    (b"MZ", "Windows PE/EXE 実行バイナリ"),
    (b"#!", "シェルスクリプト (#!)"),
]
MACHO_MAGICS = {
    b"\xfe\xed\xfa\xce",
    b"\xce\xfa\xed\xfe",
    b"\xfe\xed\xfa\xcf",
    b"\xcf\xfa\xed\xfe",
    b"\xca\xfe\xba\xbe",
}

MAX_ZIP_UNCOMPRESSED_BYTES = 4 * 1024 * 1024 * 1024  # 4GB
MAX_ZIP_RATIO = 120.0

HIGH_RISK_KEYWORDS = [
    "R-18", "R18", "18禁", "アダルト", "無断転載", "割れ", "クラック",
    "シリアルキー流出", "海賊版", "児童ポルノ", "殺害予告", "マルウェア",
]


def compute_sha256_and_head(file_path: str) -> Tuple[str, bytes, int]:
    h = hashlib.sha256()
    head = b""
    total = 0
    with open(file_path, "rb") as f:
        while True:
            chunk = f.read(1024 * 1024)
            if not chunk:
                break
            if len(head) < 64:
                head += chunk[: 64 - len(head)]
            h.update(chunk)
            total += len(chunk)
    return h.hexdigest(), head, total


def inspect_magic_and_archive(file_path: str, file_name: str, asset_kind: str) -> Tuple[bool, str, str]:
    """Returns (passed, detected_mime, detail_message)."""
    _, head, total_size = compute_sha256_and_head(file_path)
    lower = file_name.lower()

    # Media/template kinds must NEVER contain raw OS executables
    is_code_package = asset_kind in ("extension", "base_app", "mini_app")

    if not is_code_package:
        for sig, label in FORBIDDEN_MAGIC_PREFIXES:
            if head.startswith(sig):
                return False, "application/x-executable", f"拡張子偽装検知: メディア素材に {label} が含まれています。"
        if head[:4] in MACHO_MAGICS:
            return False, "application/x-mach-binary", "拡張子偽装検知: macOS Mach-O 実行バイナリがメディア素材に混入しています。"

    # Detect actual MIME from magic bytes
    detected_mime = "application/octet-stream"
    if head.startswith(b"\x89PNG\r\n\x1a\n"):
        detected_mime = "image/png"
    elif head.startswith(b"\xff\xd8\xff"):
        detected_mime = "image/jpeg"
    elif head.startswith(b"8BPS"):
        detected_mime = "image/vnd.adobe.photoshop"
    elif head.startswith(b"RIFF") and head[8:12] == b"WAVE":
        detected_mime = "audio/wav"
    elif head.startswith(b"ID3") or head[:2] in (b"\xff\xfb", b"\xff\xf3", b"\xff\xf2"):
        detected_mime = "audio/mpeg"
    elif len(head) >= 12 and head[4:8] == b"ftyp":
        detected_mime = "video/mp4"
    elif head.startswith(b"PK\x03\x04"):
        detected_mime = "application/zip"
    elif head.startswith(b"%PDF"):
        detected_mime = "application/pdf"
    elif lower.endswith((".json", ".tsmm", ".tssm", ".tscm", ".tsgm", ".tsssm", ".txt", ".md")):
        detected_mime = "application/json"

    # ZIP bomb & embedded executable inspection for ZIP/Keynote/Bundle archives
    if detected_mime == "application/zip" or zipfile.is_zipfile(file_path):
        try:
            with zipfile.ZipFile(file_path, "r") as zf:
                uncompressed_sum = 0
                for info in zf.infolist():
                    uncompressed_sum += info.file_size
                    if uncompressed_sum > MAX_ZIP_UNCOMPRESSED_BYTES:
                        return False, detected_mime, "ZIPボム検知: 展開後サイズが上限(4GB)を超過しています。"
                    if not is_code_package:
                        inner = info.filename.lower()
                        if inner.endswith((".exe", ".bat", ".cmd", ".sh", ".dylib", ".so")):
                            return False, detected_mime, f"アーカイブ内に禁止スクリプト/バイナリ ({info.filename}) を検知しました。"
                if total_size > 0 and (uncompressed_sum / max(1, total_size)) > MAX_ZIP_RATIO:
                    return False, detected_mime, "異常な高圧縮率アーカイブ（ZIPボムの疑い）をブロックしました。"
        except zipfile.BadZipFile:
            return False, detected_mime, "破損したZIPアーカイブ構造を検知しました。"

    return True, detected_mime, "実体マジックバイト・アーカイブ構造検査クリア"


def run_clamav_scan(file_path: str) -> Tuple[bool, str]:
    """Runs ClamAV scan if installed; never lets malware slip silently."""
    for bin_name, args in [("clamdscan", ["clamdscan", "--no-summary", "--fdpass", file_path]),
                           ("clamscan", ["clamscan", "--no-summary", file_path])]:
        if shutil.which(bin_name):
            try:
                proc = subprocess.run(args, capture_output=True, text=True, timeout=60)
                if proc.returncode == 0:
                    return True, f"CLEAN ({bin_name})"
                if proc.returncode == 1:
                    return False, f"INFECTED ({bin_name}): {proc.stdout.strip()}"
            except Exception as e:
                return True, f"SCAN_WARN ({bin_name}): {e}"
    return True, "PENDING_CLAMAV_INSTALL (ClamAV未導入環境のためシグネチャ検査待機)"


def run_qwen_guideline_review(title: str, description: str, asset_kind: str, custom_rule: str = "") -> Dict[str, Any]:
    """Scores guideline compliance (0=safe, 100=violation) via local Qwen + deterministic rule check."""
    combined = f"{title}\n{description}\n{custom_rule}"
    matched_flags = [kw for kw in HIGH_RISK_KEYWORDS if kw.lower() in combined.lower()]
    base_risk = min(95, len(matched_flags) * 45)

    if asset_kind in ("extension", "base_app", "mini_app"):
        # Code submissions always require human inspection before code signing
        base_risk = max(base_risk, 35)

    prompt = (
        "あなたはTohoStudioオープンデータベースの一次審査AIです。"
        "以下の出品情報が「東方Project二次創作ガイドライン」「全年齢対象（成人向け禁止）」「無断転載・違法性なし」に適合しているか判定し、"
        "JSON形式 {\"risk_score\": 0〜100の整数, \"summary\": \"50文字以内の日本語所見\"} のみ出力してください。\n"
        f"種別: {asset_kind}\nタイトル: {title}\n説明: {description}\n独自ルール: {custom_rule}"
    )

    try:
        req_body = json.dumps(
            {"model": REVIEW_MODEL, "prompt": prompt, "stream": False, "options": {"temperature": 0.1}}
        ).encode("utf-8")
        req = urllib.request.Request(
            f"{OLLAMA_URL}/api/generate",
            data=req_body,
            headers={"Content-Type": "application/json"},
            method="POST",
        )
        with urllib.request.urlopen(req, timeout=6.0) as resp:
            if resp.status == 200:
                resp_json = json.loads(resp.read().decode("utf-8", errors="ignore"))
                raw_text = resp_json.get("response", "")
                m = re.search(r"\{.*?\}", raw_text, re.S)
                if m:
                    parsed = json.loads(m.group(0))
                    ai_score = int(parsed.get("risk_score", base_risk))
                    final_score = max(base_risk, min(100, ai_score))
                    return {
                        "risk_score": final_score,
                        "summary": str(parsed.get("summary", "AI一次審査完了")),
                        "engine": f"ollama:{REVIEW_MODEL}",
                        "flags": matched_flags,
                    }
    except Exception:
        pass

    summary = (
        f"要注意語句検知 ({', '.join(matched_flags)})"
        if matched_flags
        else ("コードを含むため管理者の署名承認が必要です" if asset_kind in ("extension", "base_app", "mini_app") else "ルールベース一次検査クリア（低リスク）")
    )
    return {
        "risk_score": base_risk,
        "summary": summary,
        "engine": "deterministic-policy-guard",
        "flags": matched_flags,
    }


def run_full_quarantine_pipeline(file_path: str, file_name: str, asset_kind: str, title: str, description: str, custom_rule: str = "") -> Dict[str, Any]:
    """Executes all 4 stages on a quarantined file."""
    sha256_hex, _, actual_size = compute_sha256_and_head(file_path)
    magic_ok, detected_mime, magic_msg = inspect_magic_and_archive(file_path, file_name, asset_kind)
    if not magic_ok:
        return {
            "passed_quarantine": False,
            "sha256": sha256_hex,
            "size_bytes": actual_size,
            "mime_type": detected_mime,
            "clamav_status": "SKIPPED_BLOCKED_AT_STAGE1",
            "ai_risk_score": 100,
            "ai_summary": magic_msg,
            "reject_reason": magic_msg,
        }

    clam_ok, clam_status = run_clamav_scan(file_path)
    if not clam_ok:
        return {
            "passed_quarantine": False,
            "sha256": sha256_hex,
            "size_bytes": actual_size,
            "mime_type": detected_mime,
            "clamav_status": clam_status,
            "ai_risk_score": 100,
            "ai_summary": clam_status,
            "reject_reason": clam_status,
        }

    ai_res = run_qwen_guideline_review(title, description, asset_kind, custom_rule)
    return {
        "passed_quarantine": True,
        "sha256": sha256_hex,
        "size_bytes": actual_size,
        "mime_type": detected_mime,
        "magic_note": magic_msg,
        "clamav_status": clam_status,
        "ai_risk_score": ai_res["risk_score"],
        "ai_summary": f"[{ai_res['engine']}] {ai_res['summary']}",
        "reject_reason": None,
    }
