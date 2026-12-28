#!/usr/bin/env python3
"""
Toho-Studio v3.0.0 — Pure-Python Apple Keynote (.key) IWA Slide & Notes Extractor.

Decodes Snappy-framed `.iwa` Protobuf archives inside `.key` packages (both ZIP and
directory-bundle Keynote formats) without requiring Keynote.app or external pip libraries.
Used by Slides&ScenarioMaker and MovieMaker for cross-platform slide extraction.
"""

from __future__ import annotations

import argparse
import json
import re
import zipfile
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple


def decode_varint(buf: bytes, pos: int) -> Tuple[int, int]:
    result = 0
    shift = 0
    while pos < len(buf):
        b = buf[pos]
        pos += 1
        result |= (b & 0x7F) << shift
        if not (b & 0x80):
            return result, pos
        shift += 7
    return result, pos


def snappy_uncompress(data: bytes) -> bytes:
    """Pure-Python raw Snappy block decompressor."""
    if not data:
        return b""
    uncompressed_len, pos = decode_varint(data, 0)
    out = bytearray()
    n = len(data)
    while pos < n:
        tag = data[pos]
        pos += 1
        tag_type = tag & 0x03
        if tag_type == 0:
            length = (tag >> 2) + 1
            if length > 60:
                extra = length - 60
                length = int.from_bytes(data[pos:pos + extra], "little") + 1
                pos += extra
            out.extend(data[pos:pos + length])
            pos += length
        else:
            if tag_type == 1:
                length = ((tag >> 2) & 0x07) + 4
                offset = ((tag & 0xE0) << 3) | data[pos]
                pos += 1
            elif tag_type == 2:
                length = (tag >> 2) + 1
                offset = int.from_bytes(data[pos:pos + 2], "little")
                pos += 2
            else:
                length = (tag >> 2) + 1
                offset = int.from_bytes(data[pos:pos + 4], "little")
                pos += 4
            if offset <= 0 or offset > len(out):
                break
            for _ in range(length):
                out.append(out[-offset])
    return bytes(out[:uncompressed_len]) if uncompressed_len else bytes(out)


def unpack_iwa_stream(raw: bytes) -> bytes:
    """Decompress Apple IWA Snappy framed stream (chunk type 0x00)."""
    out = bytearray()
    pos = 0
    n = len(raw)
    while pos + 4 <= n:
        chunk_type = raw[pos]
        chunk_len = raw[pos + 1] | (raw[pos + 2] << 8) | (raw[pos + 3] << 16)
        pos += 4
        chunk = raw[pos:pos + chunk_len]
        pos += chunk_len
        if chunk_type == 0x00:
            try:
                out.extend(snappy_uncompress(chunk))
            except Exception:
                continue
    return bytes(out)


def iter_iwa_messages(buf: bytes) -> List[bytes]:
    """
    Parse Apple Keynote IWA archive framing:
      varint(archive_info_len) + ArchiveInfo(proto) + msg_1 + msg_2 + ...
    Each MessageInfo (field 2 of ArchiveInfo) carries field 3 = byte length of its payload.
    Returns all raw protobuf message payload slices.
    """
    messages: List[bytes] = []
    pos = 0
    n = len(buf)
    while pos < n:
        ai_len, next_pos = decode_varint(buf, pos)
        if ai_len <= 0 or next_pos + ai_len > n:
            break
        ai_bytes = buf[next_pos:next_pos + ai_len]
        pos = next_pos + ai_len

        # Parse ArchiveInfo field 2 (repeated MessageInfo) -> field 3 (uint32 length)
        msg_lengths: List[int] = []
        ap = 0
        while ap < len(ai_bytes):
            tag, ap = decode_varint(ai_bytes, ap)
            fn, wt = tag >> 3, tag & 0x07
            if wt == 0:
                _, ap = decode_varint(ai_bytes, ap)
            elif wt == 1:
                ap += 8
            elif wt == 2:
                ln, ap = decode_varint(ai_bytes, ap)
                sub = ai_bytes[ap:ap + ln]
                ap += ln
                if fn == 2:
                    # MessageInfo
                    mp = 0
                    m_len = 0
                    while mp < len(sub):
                        mtag, mp = decode_varint(sub, mp)
                        mfn, mwt = mtag >> 3, mtag & 0x07
                        if mwt == 0:
                            val, mp = decode_varint(sub, mp)
                            if mfn == 3:
                                m_len = val
                        elif mwt == 1:
                            mp += 8
                        elif mwt == 2:
                            sln, mp = decode_varint(sub, mp)
                            mp += sln
                        elif mwt == 5:
                            mp += 4
                        else:
                            break
                    msg_lengths.append(m_len)
            elif wt == 5:
                ap += 4
            else:
                break

        for mlen in msg_lengths:
            if mlen < 0 or pos + mlen > n:
                return messages
            if mlen > 0:
                messages.append(buf[pos:pos + mlen])
            pos += mlen
    return messages


def extract_utf8_strings_from_proto(buf: bytes, min_len: int = 1) -> List[str]:
    """Recursively walk all IWA archive protobuf messages and collect clean human-readable UTF-8 strings."""
    found: List[str] = []
    skip_exact = {"Transition", "none", "All at Once", "Action", "Body", "Title", "Slide Number"}

    def _walk(data: bytes, depth: int = 0) -> None:
        if depth > 8 or not data:
            return
        pos = 0
        n = len(data)
        while pos < n:
            try:
                tag, pos = decode_varint(data, pos)
            except Exception:
                break
            wire = tag & 0x07
            if wire == 0:
                _, pos = decode_varint(data, pos)
            elif wire == 1:
                pos += 8
            elif wire == 2:
                length, pos = decode_varint(data, pos)
                if length < 0 or pos + length > n:
                    break
                sub = data[pos:pos + length]
                pos += length
                decoded: Optional[str] = None
                try:
                    s = sub.decode("utf-8")
                    printable = sum(1 for ch in s if ch.isprintable() or ch in "\n\r\t")
                    cleaned = s.strip()
                    if len(cleaned) >= min_len and printable / max(1, len(s)) >= 0.92:
                        if (
                            cleaned not in skip_exact
                            and not re.match(r"^[0-9A-Fa-f-]{32,}$", cleaned)
                            and not cleaned.startswith(("com.apple.", "apple:", "TSWP", "KN", "TSD", "Helvetica", "Hiragino", "SFPro", "PingFang"))
                        ):
                            decoded = cleaned
                except UnicodeDecodeError:
                    pass
                if decoded:
                    found.append(decoded)
                elif length >= 2:
                    _walk(sub, depth + 1)
            elif wire == 5:
                pos += 4
            else:
                break

    msgs = iter_iwa_messages(buf)
    if msgs:
        for m in msgs:
            _walk(m)
    else:
        _walk(buf)

    seen = set()
    unique: List[str] = []
    for item in found:
        if item not in seen:
            seen.add(item)
            unique.append(item)
    return unique


def _read_keynote_entries(key_path: Path) -> Dict[str, bytes]:
    entries: Dict[str, bytes] = {}
    if key_path.is_dir():
        for f in key_path.rglob("*"):
            if f.is_file():
                entries[f.relative_to(key_path).as_posix()] = f.read_bytes()
    else:
        with zipfile.ZipFile(key_path, "r") as zf:
            for name in zf.namelist():
                if not name.endswith("/"):
                    entries[name] = zf.read(name)
    return entries


def extract_keynote(key_path: Path) -> Dict[str, Any]:
    """Extract ordered slides and text blocks from a `.key` file."""
    entries = _read_keynote_entries(key_path)
    slide_iwa_names = sorted(
        (name for name in entries if re.search(r"Index/Slide-\d+\.iwa$", name)),
        key=lambda s: int(re.search(r"Slide-(\d+)\.iwa$", s).group(1)),
    )
    slides: List[Dict[str, Any]] = []
    for idx, name in enumerate(slide_iwa_names, 1):
        decompressed = unpack_iwa_stream(entries[name])
        texts = extract_utf8_strings_from_proto(decompressed)
        title = texts[0] if texts else f"Slide {idx}"
        slides.append({
            "slide_index": idx,
            "iwa_name": name,
            "title": title,
            "texts": texts,
            "presenter_note": "",
        })
    return {
        "file": str(key_path),
        "slide_count": len(slides),
        "slides": slides,
        "has_preview_jpg": "preview.jpg" in entries or "QuickLook/Thumbnail.jpg" in entries,
    }


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Toho-Studio v3.0.0 Keynote (.key) IWA Extractor")
    parser.add_argument("key_file", type=Path, help="Path to .key file or package")
    parser.add_argument("--out", type=Path, default=None, help="Output JSON path (stdout if omitted)")
    args = parser.parse_args(argv)

    result = extract_keynote(args.key_file)
    encoded = json.dumps(result, ensure_ascii=False, indent=2)
    if args.out:
        args.out.parent.mkdir(parents=True, exist_ok=True)
        args.out.write_text(encoded, encoding="utf-8")
    else:
        print(encoded)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
