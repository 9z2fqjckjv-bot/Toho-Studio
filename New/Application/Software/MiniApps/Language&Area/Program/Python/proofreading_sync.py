#!/usr/bin/env python3
"""
Toho-Studio v3.0.0 — Language&Area Proofreading Dictionary Diff-Sync Engine.

Specification (Language&Area.key):
- Manages user proofreading/terminology dictionaries (Touhou terms, regional expressions,
  honorifics, dialect normalizations).
- Computes deterministic delta patches (added / updated / removed entries) for
  Virtual Mac <-> Virtual Linux proofreading synchronization.
"""

from __future__ import annotations

import argparse
import datetime as dt
import json
from pathlib import Path
from typing import Any, Dict, List, Optional

DEFAULT_DICT_PATH = Path.home() / ".tohostudio_v3" / "proofreading_dictionary.json"

DEFAULT_SEED_ENTRIES: Dict[str, Dict[str, str]] = {
    "東方Project": {"replacement": "東方Project", "category": "固有名詞", "note": "正式表記"},
    "幻想郷": {"replacement": "幻想郷", "category": "地名", "note": "Gensokyo 正式表記"},
    "博麗霊夢": {"replacement": "博麗霊夢", "category": "キャラクター", "note": "旧字体混在防止"},
    "霧雨魔理沙": {"replacement": "霧雨魔理沙", "category": "キャラクター", "note": "正式表記"},
    "ゆっくり": {"replacement": "ゆっくり", "category": "音声", "note": "AquesTalk 連携標準"},
}


def load_dictionary(path: Path = DEFAULT_DICT_PATH) -> Dict[str, Dict[str, str]]:
    if not path.exists():
        return dict(DEFAULT_SEED_ENTRIES)
    data = json.loads(path.read_text(encoding="utf-8"))
    return data.get("entries", dict(DEFAULT_SEED_ENTRIES))


def save_dictionary(entries: Dict[str, Dict[str, str]], path: Path = DEFAULT_DICT_PATH) -> Path:
    path.parent.mkdir(parents=True, exist_ok=True)
    payload = {
        "version": "3.0.0",
        "updated_at": dt.datetime.now(dt.timezone.utc).isoformat(),
        "entries": dict(sorted(entries.items())),
    }
    path.write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")
    return path


def compute_diff(local_entries: Dict[str, Dict[str, str]], remote_entries: Dict[str, Dict[str, str]]) -> Dict[str, Any]:
    added = {k: v for k, v in local_entries.items() if k not in remote_entries}
    removed = [k for k in remote_entries if k not in local_entries]
    updated = {
        k: {"before": remote_entries[k], "after": local_entries[k]}
        for k in local_entries
        if k in remote_entries and local_entries[k] != remote_entries[k]
    }
    return {
        "added": added,
        "updated": updated,
        "removed": removed,
        "has_changes": bool(added or updated or removed),
    }


def apply_proofreading(text: str, entries: Dict[str, Dict[str, str]]) -> Dict[str, Any]:
    result = text
    hits: List[Dict[str, str]] = []
    for source, meta in sorted(entries.items(), key=lambda kv: -len(kv[0])):
        repl = meta.get("replacement", source)
        if source in result and source != repl:
            result = result.replace(source, repl)
            hits.append({"from": source, "to": repl, "category": meta.get("category", "一般")})
    return {"original": text, "corrected": result, "replacements": hits}


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Toho-Studio v3.0.0 Proofreading Diff-Sync Engine")
    parser.add_argument("--dict-path", type=Path, default=DEFAULT_DICT_PATH)
    sub = parser.add_subparsers(dest="cmd", required=True)

    sub.add_parser("init")
    p_add = sub.add_parser("upsert")
    p_add.add_argument("--term", required=True)
    p_add.add_argument("--replacement", required=True)
    p_add.add_argument("--category", default="カスタム")
    p_add.add_argument("--note", default="")

    p_chk = sub.add_parser("check")
    p_chk.add_argument("--text", required=True)

    p_diff = sub.add_parser("diff")
    p_diff.add_argument("--remote", type=Path, required=True)

    args = parser.parse_args(argv)
    if args.cmd == "init":
        entries = load_dictionary(args.dict_path)
        save_dictionary(entries, args.dict_path)
        print(json.dumps({"ok": True, "count": len(entries), "path": str(args.dict_path)}, ensure_ascii=False))
    elif args.cmd == "upsert":
        entries = load_dictionary(args.dict_path)
        entries[args.term] = {"replacement": args.replacement, "category": args.category, "note": args.note}
        save_dictionary(entries, args.dict_path)
        print(json.dumps({"ok": True, "term": args.term, "count": len(entries)}, ensure_ascii=False))
    elif args.cmd == "check":
        entries = load_dictionary(args.dict_path)
        print(json.dumps(apply_proofreading(args.text, entries), ensure_ascii=False, indent=2))
    elif args.cmd == "diff":
        local = load_dictionary(args.dict_path)
        remote = load_dictionary(args.remote)
        print(json.dumps(compute_diff(local, remote), ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
