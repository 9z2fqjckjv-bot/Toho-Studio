#!/usr/bin/env python3
"""
Toho-Studio v3.0.0 — AssetStudio SQLite FTS5 Indexer & Extension Tier Classifier.

Scans all 5 Project folders (MovieMaker, CharacterMaker, SoundMaker, GameMaker,
Slides&ScenarioMaker), AssetStudio/Asset, and AssetStudio/AppsExport, classifying
each file by v3.0.0 Extension Tier (free / 100円 / 200円 / 300円 per guide.md).
"""

from __future__ import annotations

import argparse
import datetime as dt
import json
import os
import sqlite3
from contextlib import contextmanager
from pathlib import Path
from typing import Any, Dict, List, Optional

TIER_EXTENSIONS: Dict[str, set[str]] = {
    "free": {".mp4", ".png", ".jpg", ".jpeg", ".wav", ".mp3", ".txt", ".md", ".json", ".key", ".tsproj", ".tsgm"},
    "yen100": {".mov", ".webp", ".gif", ".m4a", ".aac", ".pdf", ".csv"},
    "yen200": {".mkv", ".webm", ".psd", ".svg", ".flac", ".ogg", ".pptx", ".docx"},
    "yen300": {".prores", ".avi", ".heic", ".tiff", ".raw", ".ai", ".aiff", ".midi", ".mid", ".fbx", ".obj", ".unitypackage"},
}

SCAN_TARGETS = [
    ("MovieMaker", "MovieMaker/Project"),
    ("CharacterMaker", "CharacterMaker/Project"),
    ("SoundMaker", "SoundMaker/Project"),
    ("GameMaker", "GameMaker/Project"),
    ("Slides&ScenarioMaker", "Slides&ScenarioMaker/Project"),
    ("Asset", "AssetStudio/Asset"),
    ("AppsExport", "AssetStudio/AppsExport"),
]


def classify_extension_tier(ext: str) -> str:
    low = ext.lower()
    for tier, exts in TIER_EXTENSIONS.items():
        if low in exts:
            return tier
    return "yen300"


class AssetStudioIndexer:
    def __init__(self, software_root: Path, db_path: Optional[Path] = None):
        self.software_root = software_root.resolve()
        self.db_path = (db_path or (Path.home() / ".tohostudio_v3" / "asset_studio_index.db")).resolve()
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
                CREATE TABLE IF NOT EXISTS assets (
                    path TEXT PRIMARY KEY,
                    name TEXT NOT NULL,
                    ext TEXT NOT NULL,
                    bucket TEXT NOT NULL,
                    tier TEXT NOT NULL,
                    size_bytes INTEGER NOT NULL,
                    mtime REAL NOT NULL,
                    indexed_at TEXT NOT NULL
                );
                CREATE VIRTUAL TABLE IF NOT EXISTS assets_fts USING fts5(
                    path, name, bucket, tier, ext
                );
                """
            )

    def rebuild_index(self) -> Dict[str, Any]:
        now = dt.datetime.now(dt.timezone.utc).isoformat()
        count = 0
        by_bucket: Dict[str, int] = {}
        with self._connect() as conn:
            conn.execute("DELETE FROM assets")
            conn.execute("DELETE FROM assets_fts")
            for bucket, rel_dir in SCAN_TARGETS:
                full_dir = self.software_root / rel_dir
                if not full_dir.exists():
                    continue
                for dirpath, dirnames, filenames in os.walk(full_dir):
                    dirnames[:] = [d for d in dirnames if not d.startswith(".")]
                    for fname in filenames:
                        if fname.startswith("."):
                            continue
                        fpath = Path(dirpath) / fname
                        stat = fpath.stat()
                        ext = fpath.suffix.lower()
                        tier = classify_extension_tier(ext)
                        rel = fpath.relative_to(self.software_root).as_posix()
                        conn.execute(
                            "INSERT INTO assets VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
                            (rel, fname, ext, bucket, tier, stat.st_size, stat.st_mtime, now),
                        )
                        conn.execute(
                            "INSERT INTO assets_fts VALUES (?, ?, ?, ?, ?)",
                            (rel, fname, bucket, tier, ext),
                        )
                        count += 1
                        by_bucket[bucket] = by_bucket.get(bucket, 0) + 1
        return {"ok": True, "indexed_count": count, "by_bucket": by_bucket, "db": str(self.db_path)}

    def search(self, query: str, tier: Optional[str] = None, limit: int = 50) -> List[Dict[str, Any]]:
        with self._connect() as conn:
            if query.strip():
                sql = """
                    SELECT a.* FROM assets a
                    JOIN assets_fts f ON a.path = f.path
                    WHERE assets_fts MATCH ?
                """
                params: List[Any] = [query.strip()]
                if tier:
                    sql += " AND a.tier = ?"
                    params.append(tier)
                sql += " ORDER BY a.mtime DESC LIMIT ?"
                params.append(limit)
                rows = conn.execute(sql, params).fetchall()
            else:
                sql = "SELECT * FROM assets"
                params = []
                if tier:
                    sql += " WHERE tier = ?"
                    params.append(tier)
                sql += " ORDER BY mtime DESC LIMIT ?"
                params.append(limit)
                rows = conn.execute(sql, params).fetchall()
        return [dict(r) for r in rows]


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Toho-Studio v3.0.0 AssetStudio FTS5 Indexer")
    parser.add_argument("--software-root", type=Path, required=True)
    parser.add_argument("--db", type=Path, default=None)
    sub = parser.add_subparsers(dest="cmd", required=True)
    sub.add_parser("rebuild")
    s = sub.add_parser("search")
    s.add_argument("--query", default="")
    s.add_argument("--tier", default=None)
    s.add_argument("--limit", type=int, default=50)

    args = parser.parse_args(argv)
    idx = AssetStudioIndexer(args.software_root, args.db)
    if args.cmd == "rebuild":
        print(json.dumps(idx.rebuild_index(), ensure_ascii=False, indent=2))
    elif args.cmd == "search":
        print(json.dumps(idx.search(args.query, args.tier, args.limit), ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
