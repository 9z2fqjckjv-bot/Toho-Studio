#!/usr/bin/env python3
"""
Generate integrity_manifest.json compatible with
ResourceIntegrityProtectionService.swift (Toho-Studio).

Schema:
[
  {
    "relativePath": "relative/path/from/Application/Resource",
    "sha256": "<lowercase hex sha256>",
    "fileSize": <int bytes>,
    "lastModified": <float seconds since 2001-01-01T00:00:00Z>
  },
  ...
]
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import sys
from pathlib import Path

APPLE_REFERENCE_EPOCH = 978307200.0  # 2001-01-01T00:00:00Z in Unix time


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def should_skip(rel_posix: str) -> bool:
    if rel_posix.startswith("."):
        return True
    if ".DS_Store" in rel_posix:
        return True
    if "integrity_manifest.json" in rel_posix:
        return True
    if ".tamper_block.lock" in rel_posix:
        return True
    return False


def generate_manifest(resource_root: Path, output_path: Path) -> int:
    if not resource_root.is_dir():
        raise FileNotFoundError(f"Resource directory not found: {resource_root}")

    records = []
    for dirpath, dirnames, filenames in os.walk(resource_root):
        dirnames.sort()
        filenames.sort()
        current_dir = Path(dirpath)
        for fname in filenames:
            full_path = current_dir / fname
            if full_path.is_symlink() or not full_path.is_file():
                continue
            rel_posix = full_path.relative_to(resource_root).as_posix()
            if should_skip(rel_posix):
                continue
            stat = full_path.stat()
            records.append(
                {
                    "fileSize": int(stat.st_size),
                    "sha256": sha256_file(full_path),
                    "relativePath": rel_posix,
                    "lastModified": float(stat.st_mtime) - APPLE_REFERENCE_EPOCH,
                }
            )

    output_path.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = output_path.with_suffix(output_path.suffix + ".tmp")
    with tmp_path.open("w", encoding="utf-8") as f:
        json.dump(records, f, ensure_ascii=False, separators=(",", ":"))
    os.replace(tmp_path, output_path)
    return len(records)


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Generate Toho-Studio Resource integrity_manifest.json"
    )
    parser.add_argument(
        "--resource-root",
        type=Path,
        default=Path("Application/Resource"),
        help="Path to Application/Resource directory",
    )
    parser.add_argument(
        "--output",
        type=Path,
        default=None,
        help="Output manifest path (default: <resource-root>/Other/Info/Settings/integrity_manifest.json)",
    )
    args = parser.parse_args()

    resource_root = args.resource_root.resolve()
    output_path = (
        args.output.resolve()
        if args.output is not None
        else resource_root / "Other/Info/Settings/integrity_manifest.json"
    )

    count = generate_manifest(resource_root, output_path)
    print(f"[integrity_manifest] Generated {output_path} ({count} files)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
