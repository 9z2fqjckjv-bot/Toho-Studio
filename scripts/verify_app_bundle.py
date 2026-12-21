#!/usr/bin/env python3
"""
Toho-Studio macOS App Bundle Verification Gate (macOS & Linux cross-platform).

Uses ONLY the Python 3 standard library so it runs identically on Linux CI/dev
machines and macOS build runners. Exits with code 1 if any required check fails.

Usage:
  python3 scripts/verify_app_bundle.py /path/to/Toho-Studio.app
  python3 scripts/verify_app_bundle.py --zip /path/to/v3.0.6.zip
  python3 scripts/verify_app_bundle.py --arch x86_64 /path/to/Toho-Studio-Intel.app
  python3 scripts/verify_app_bundle.py --source-root New/Application/Software
"""

from __future__ import annotations

import argparse
import hashlib
import os
import platform
import plistlib
import re
import shutil
import stat
import struct
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple


# Mach-O / FAT / CodeSignature constants
FAT_MAGIC = 0xCAFEBABE
FAT_CIGAM = 0xBEBAFECA
FAT_MAGIC_64 = 0xCAFEBABF
FAT_CIGAM_64 = 0xBFBAFECA

MH_MAGIC = 0xFEEDFACE
MH_CIGAM = 0xCEFAEDFE
MH_MAGIC_64 = 0xFEEDFACF
MH_CIGAM_64 = 0xCFFAEDFE

CPU_TYPE_X86_64 = 0x01000007
CPU_TYPE_ARM64 = 0x0100000C
CPU_TYPE_NAMES = {
    CPU_TYPE_X86_64: "x86_64",
    CPU_TYPE_ARM64: "arm64",
    0x00000007: "i386",
    0x0000000C: "arm",
}

LC_LOAD_DYLIB = 0x0000000C
LC_CODE_SIGNATURE = 0x0000001D
LC_LOAD_WEAK_DYLIB = 0x80000018
LC_RPATH = 0x8000001C
LC_REEXPORT_DYLIB = 0x8000001F
LC_LOAD_UPWARD_DYLIB = 0x80000023

CSMAGIC_EMBEDDED_SIGNATURE = 0xFADE0CC0
CSMAGIC_CODEDIRECTORY = 0xFADE0C02

HASH_TYPE_SHA1 = 1
HASH_TYPE_SHA256 = 2
HASH_TYPE_SHA256_TRUNCATED = 3
HASH_TYPE_SHA384 = 4

FORBIDDEN_DYLIB_PREFIXES = (
    "/Users/",
    "/opt/homebrew/",
    "/usr/local/Cellar/",
    "/usr/local/opt/",
    "/home/",
)

FORBIDDEN_FILENAMES = {"__pycache__", ".DS_Store"}
FORBIDDEN_SUFFIXES = (".pyc", ".pyo")


class VerificationReport:
    def __init__(self) -> None:
        self.passed: List[str] = []
        self.failed: List[str] = []
        self.warnings: List[str] = []
        self.skipped: List[str] = []

    def ok(self, label: str, detail: str = "") -> None:
        msg = f"[PASS] {label}" + (f" — {detail}" if detail else "")
        print(msg)
        self.passed.append(msg)

    def fail(self, label: str, detail: str) -> None:
        msg = f"[FAIL] {label} — {detail}"
        print(msg, file=sys.stderr)
        self.failed.append(msg)

    def warn(self, label: str, detail: str) -> None:
        msg = f"[WARN] {label} — {detail}"
        print(msg)
        self.warnings.append(msg)

    def skip(self, label: str, detail: str) -> None:
        msg = f"[SKIP] {label} — {detail}"
        print(msg)
        self.skipped.append(msg)


def _sha_digest(data: bytes, hash_type: int) -> Optional[bytes]:
    if hash_type == HASH_TYPE_SHA1:
        return hashlib.sha1(data).digest()
    if hash_type == HASH_TYPE_SHA256:
        return hashlib.sha256(data).digest()
    if hash_type == HASH_TYPE_SHA256_TRUNCATED:
        return hashlib.sha256(data).digest()[:20]
    if hash_type == HASH_TYPE_SHA384:
        return hashlib.sha384(data).digest()
    return None


def _hash_name(hash_type: int) -> str:
    return {
        HASH_TYPE_SHA1: "SHA-1",
        HASH_TYPE_SHA256: "SHA-256",
        HASH_TYPE_SHA256_TRUNCATED: "SHA-256-trunc20",
        HASH_TYPE_SHA384: "SHA-384",
    }.get(hash_type, f"type={hash_type}")


def check_executable_and_permissions(app_path: Path, report: VerificationReport) -> Optional[Path]:
    exe = app_path / "Contents" / "MacOS" / "TohoStudio"
    if not exe.is_file():
        report.fail("Executable presence", f"Missing {exe}")
        return None
    mode = exe.stat().st_mode
    if not (mode & 0o111) or not os.access(exe, os.X_OK):
        report.fail("Executable permissions", f"{exe} lacks UNIX execute permission (mode={oct(stat.S_IMODE(mode))})")
        return exe
    report.ok("Executable presence & permissions", f"{exe.name} mode={oct(stat.S_IMODE(mode))}")
    return exe


def check_symlinks_and_junk_files(app_path: Path, report: VerificationReport) -> None:
    symlinks: List[str] = []
    broken_symlinks: List[str] = []
    junk_files: List[str] = []

    for root, dirs, files in os.walk(app_path, followlinks=False):
        root_p = Path(root)
        for name in list(dirs) + list(files):
            full = root_p / name
            rel = str(full.relative_to(app_path))
            if full.is_symlink():
                symlinks.append(rel)
                if not full.exists():
                    broken_symlinks.append(rel)
            if name in FORBIDDEN_FILENAMES or name.startswith("._") or name.endswith(FORBIDDEN_SUFFIXES):
                junk_files.append(rel)

    if broken_symlinks:
        report.fail("Broken symlinks", f"Found {len(broken_symlinks)} broken symlink(s): {broken_symlinks[:10]}")
    elif symlinks:
        report.fail("Disallowed symlinks inside .app", f"Found {len(symlinks)} symlink(s) inside bundle: {symlinks[:10]}")
    else:
        report.ok("Symlink hygiene", "Zero symlinks inside .app bundle")

    if junk_files:
        report.fail("Bundle cleanliness", f"Found {len(junk_files)} forbidden file(s)/dir(s): {junk_files[:15]}")
    else:
        report.ok("Bundle cleanliness", "No __pycache__, *.pyc, *.pyo, .DS_Store, or ._* files")


def check_info_plist(app_path: Path, report: VerificationReport) -> Optional[bytes]:
    plist_path = app_path / "Contents" / "Info.plist"
    if not plist_path.is_file():
        report.fail("Info.plist", f"Missing {plist_path}")
        return None
    raw = plist_path.read_bytes()
    try:
        info = plistlib.loads(raw)
    except Exception as exc:
        report.fail("Info.plist syntax", f"plistlib parse failed: {exc}")
        return None

    required_keys = [
        "CFBundleIdentifier",
        "CFBundleExecutable",
        "CFBundleShortVersionString",
        "CFBundleVersion",
        "CFBundlePackageType",
    ]
    missing = [k for k in required_keys if not info.get(k)]
    if missing:
        report.fail("Info.plist required keys", f"Missing keys: {missing}")
        return raw

    if info.get("CFBundleExecutable") != "TohoStudio":
        report.fail("Info.plist CFBundleExecutable", f"Expected 'TohoStudio', got {info.get('CFBundleExecutable')!r}")
        return raw
    if info.get("CFBundlePackageType") != "APPL":
        report.fail("Info.plist CFBundlePackageType", f"Expected 'APPL', got {info.get('CFBundlePackageType')!r}")
        return raw

    report.ok(
        "Info.plist syntax & keys",
        f"id={info['CFBundleIdentifier']} version={info['CFBundleShortVersionString']} ({info['CFBundleVersion']})",
    )
    return raw


def check_code_resources(app_path: Path, report: VerificationReport) -> Optional[bytes]:
    cr_path = app_path / "Contents" / "_CodeSignature" / "CodeResources"
    if not cr_path.is_file():
        report.fail("CodeResources", f"Missing {cr_path}")
        return None
    raw = cr_path.read_bytes()
    try:
        cr = plistlib.loads(raw)
    except Exception as exc:
        report.fail("CodeResources syntax", f"plistlib parse failed: {exc}")
        return None

    contents_dir = app_path / "Contents"
    missing_entries: List[str] = []
    hash_mismatches: List[str] = []
    checked_sha1 = 0
    checked_sha256 = 0

    files_v1: Dict[str, Any] = cr.get("files", {}) or {}
    for rel_path, spec in files_v1.items():
        target = contents_dir / rel_path
        is_optional = isinstance(spec, dict) and bool(spec.get("optional", False))
        expected_sha1 = spec if isinstance(spec, (bytes, bytearray)) else (spec.get("hash") if isinstance(spec, dict) else None)
        if not target.exists():
            if not is_optional:
                missing_entries.append(f"files:{rel_path}")
            continue
        if target.is_file() and expected_sha1 is not None:
            actual_sha1 = hashlib.sha1(target.read_bytes()).digest()
            checked_sha1 += 1
            if actual_sha1 != bytes(expected_sha1):
                hash_mismatches.append(f"files(SHA-1):{rel_path}")

    files_v2: Dict[str, Any] = cr.get("files2", {}) or {}
    for rel_path, spec in files_v2.items():
        target = contents_dir / rel_path
        is_optional = isinstance(spec, dict) and bool(spec.get("optional", False))
        if not target.exists():
            if not is_optional:
                missing_entries.append(f"files2:{rel_path}")
            continue
        if target.is_file():
            data = target.read_bytes()
            if isinstance(spec, (bytes, bytearray)):
                checked_sha256 += 1
                if hashlib.sha256(data).digest() != bytes(spec):
                    hash_mismatches.append(f"files2(SHA-256):{rel_path}")
            elif isinstance(spec, dict):
                if "hash2" in spec and spec["hash2"] is not None:
                    checked_sha256 += 1
                    if hashlib.sha256(data).digest() != bytes(spec["hash2"]):
                        hash_mismatches.append(f"files2.hash2(SHA-256):{rel_path}")
                if "hash" in spec and spec["hash"] is not None:
                    checked_sha1 += 1
                    if hashlib.sha1(data).digest() != bytes(spec["hash"]):
                        hash_mismatches.append(f"files2.hash(SHA-1):{rel_path}")

    if missing_entries:
        report.fail("CodeResources file existence", f"Missing {len(missing_entries)} sealed file(s): {missing_entries[:10]}")
    if hash_mismatches:
        report.fail("CodeResources hash integrity", f"Mismatched {len(hash_mismatches)} file(s): {hash_mismatches[:10]}")
    if not missing_entries and not hash_mismatches:
        report.ok(
            "CodeResources integrity",
            f"All sealed files present and valid (SHA-1 checked={checked_sha1}, SHA-256 checked={checked_sha256})",
        )
    return raw


def _parse_macho_slices(binary_data: bytes) -> List[Tuple[str, int, int]]:
    """Returns list of (arch_name, slice_offset, slice_size)."""
    if len(binary_data) < 8:
        raise ValueError("Binary too small to be a Mach-O file")
    magic_be = struct.unpack_from(">I", binary_data, 0)[0]
    magic_le = struct.unpack_from("<I", binary_data, 0)[0]

    slices: List[Tuple[str, int, int]] = []
    if magic_be == FAT_MAGIC:
        nfat = struct.unpack_from(">I", binary_data, 4)[0]
        for i in range(nfat):
            cputype, _cpusubtype, offset, size, _align = struct.unpack_from(">IIIII", binary_data, 8 + i * 20)
            slices.append((CPU_TYPE_NAMES.get(cputype, hex(cputype)), offset, size))
        return slices
    if magic_be == FAT_MAGIC_64:
        nfat = struct.unpack_from(">I", binary_data, 4)[0]
        for i in range(nfat):
            cputype, _cpusubtype, offset, size, _align, _res = struct.unpack_from(">IIQQII", binary_data, 8 + i * 32)
            slices.append((CPU_TYPE_NAMES.get(cputype, hex(cputype)), offset, size))
        return slices
    if magic_le in (MH_MAGIC, MH_MAGIC_64):
        cputype = struct.unpack_from("<I", binary_data, 4)[0]
        return [(CPU_TYPE_NAMES.get(cputype, hex(cputype)), 0, len(binary_data))]
    if magic_be in (MH_MAGIC, MH_MAGIC_64):
        cputype = struct.unpack_from(">I", binary_data, 4)[0]
        return [(CPU_TYPE_NAMES.get(cputype, hex(cputype)), 0, len(binary_data))]
    raise ValueError(f"Unrecognized Mach-O magic: 0x{magic_be:08x}")


def _verify_code_directory(
    cd_blob: bytes,
    arch: str,
    info_plist_bytes: Optional[bytes],
    code_resources_bytes: Optional[bytes],
    report: VerificationReport,
) -> bool:
    if len(cd_blob) < 44:
        report.fail(f"Mach-O CodeDirectory ({arch})", "CodeDirectory blob too short")
        return False

    magic, length, version, flags, hash_offset, ident_offset, n_special_slots, n_code_slots, _code_limit, hash_size, hash_type = (
        struct.unpack_from(">IIIIIIIII B B", cd_blob, 0)
    )
    if magic != CSMAGIC_CODEDIRECTORY:
        report.fail(f"Mach-O CodeDirectory ({arch})", f"Unexpected magic 0x{magic:08x}")
        return False

    hname = _hash_name(hash_type)
    zero_hash = b"\x00" * hash_size
    all_ok = True

    # Special Slot -1: Info.plist
    if n_special_slots < 1:
        report.fail(f"CodeDirectory Info.plist slot ({arch}/{hname})", f"nSpecialSlots={n_special_slots} < 1 (Info.plist=not bound)")
        all_ok = False
    else:
        slot1_off = hash_offset - 1 * hash_size
        slot1_hash = cd_blob[slot1_off : slot1_off + hash_size]
        if slot1_hash == zero_hash:
            report.fail(f"CodeDirectory Info.plist slot ({arch}/{hname})", "Special Slot -1 is all zeros (Info.plist=not bound)")
            all_ok = False
        elif info_plist_bytes is not None:
            expected = _sha_digest(info_plist_bytes, hash_type)
            if expected is not None and slot1_hash != expected:
                report.fail(
                    f"CodeDirectory Info.plist slot ({arch}/{hname})",
                    f"Special Slot -1 digest mismatch (embedded={slot1_hash.hex()[:16]}..., actual={expected.hex()[:16]}...)",
                )
                all_ok = False
            else:
                report.ok(f"CodeDirectory Info.plist bound ({arch}/{hname})", f"slot -1 matches Contents/Info.plist ({slot1_hash.hex()[:16]}...)")

    # Special Slot -3: CodeResources
    if n_special_slots < 3:
        report.fail(f"CodeDirectory CodeResources slot ({arch}/{hname})", f"nSpecialSlots={n_special_slots} < 3")
        all_ok = False
    else:
        slot3_off = hash_offset - 3 * hash_size
        slot3_hash = cd_blob[slot3_off : slot3_off + hash_size]
        if slot3_hash == zero_hash:
            report.fail(f"CodeDirectory CodeResources slot ({arch}/{hname})", "Special Slot -3 is all zeros")
            all_ok = False
        elif code_resources_bytes is not None:
            expected = _sha_digest(code_resources_bytes, hash_type)
            if expected is not None and slot3_hash != expected:
                report.fail(
                    f"CodeDirectory CodeResources slot ({arch}/{hname})",
                    f"Special Slot -3 digest mismatch (embedded={slot3_hash.hex()[:16]}..., actual={expected.hex()[:16]}...)",
                )
                all_ok = False
            else:
                report.ok(f"CodeDirectory CodeResources bound ({arch}/{hname})", f"slot -3 matches CodeResources ({slot3_hash.hex()[:16]}...)")

    return all_ok


def check_macho_and_signature(
    exe_path: Path,
    expected_arch: str,
    info_plist_bytes: Optional[bytes],
    code_resources_bytes: Optional[bytes],
    report: VerificationReport,
) -> None:
    data = exe_path.read_bytes()
    try:
        slices = _parse_macho_slices(data)
    except Exception as exc:
        report.fail("Mach-O header parsing", str(exc))
        return

    found_archs = [a for a, _, _ in slices]
    if expected_arch == "universal":
        missing_archs = [a for a in ("arm64", "x86_64") if a not in found_archs]
        if missing_archs:
            report.fail("Universal Binary architectures", f"Missing {missing_archs}; found {found_archs}")
        else:
            report.ok("Universal Binary architectures", f"Found slices: {', '.join(found_archs)}")
    elif expected_arch in ("arm64", "x86_64"):
        if expected_arch not in found_archs:
            report.fail("Binary architecture", f"Expected {expected_arch}; found {found_archs}")
        else:
            report.ok("Binary architecture", f"Found slice: {', '.join(found_archs)}")
    else:
        report.ok("Binary architecture", f"Found slices: {', '.join(found_archs)}")

    for arch, slice_off, slice_size in slices:
        slice_data = data[slice_off : slice_off + slice_size]
        if len(slice_data) < 32:
            report.fail(f"Mach-O slice ({arch})", "Slice truncated")
            continue

        magic_le = struct.unpack_from("<I", slice_data, 0)[0]
        if magic_le == MH_MAGIC_64:
            endian = "<"
            header_size = 32
        elif magic_le == MH_MAGIC:
            endian = "<"
            header_size = 28
        else:
            report.fail(f"Mach-O slice ({arch})", f"Unsupported slice magic 0x{magic_le:08x}")
            continue

        ncmds = struct.unpack_from(f"{endian}I", slice_data, 16)[0]
        cursor = header_size
        bad_paths: List[str] = []
        sig_dataoff: Optional[int] = None
        sig_datasize: Optional[int] = None

        for _ in range(ncmds):
            if cursor + 8 > len(slice_data):
                break
            cmd, cmdsize = struct.unpack_from(f"{endian}II", slice_data, cursor)
            if cmdsize == 0:
                break
            if cmd in (LC_LOAD_DYLIB, LC_LOAD_WEAK_DYLIB, LC_REEXPORT_DYLIB, LC_LOAD_UPWARD_DYLIB):
                str_off = struct.unpack_from(f"{endian}I", slice_data, cursor + 8)[0]
                raw_str = slice_data[cursor + str_off : cursor + cmdsize].split(b"\x00", 1)[0].decode("utf-8", errors="replace")
                if raw_str.startswith(FORBIDDEN_DYLIB_PREFIXES):
                    bad_paths.append(f"dylib:{raw_str}")
            elif cmd == LC_RPATH:
                str_off = struct.unpack_from(f"{endian}I", slice_data, cursor + 8)[0]
                raw_str = slice_data[cursor + str_off : cursor + cmdsize].split(b"\x00", 1)[0].decode("utf-8", errors="replace")
                if raw_str.startswith(FORBIDDEN_DYLIB_PREFIXES):
                    bad_paths.append(f"rpath:{raw_str}")
            elif cmd == LC_CODE_SIGNATURE:
                sig_dataoff, sig_datasize = struct.unpack_from(f"{endian}II", slice_data, cursor + 8)
            cursor += cmdsize

        if bad_paths:
            report.fail(f"Mach-O dylib/rpath hygiene ({arch})", f"Found host-specific paths: {bad_paths}")
        else:
            report.ok(f"Mach-O dylib/rpath hygiene ({arch})", "No host-specific absolute dylib/rpath references")

        if sig_dataoff is None or sig_datasize is None or sig_datasize < 12:
            report.fail(f"Mach-O LC_CODE_SIGNATURE ({arch})", "Missing or empty LC_CODE_SIGNATURE")
            continue

        sig_blob = slice_data[sig_dataoff : sig_dataoff + sig_datasize]
        sb_magic, _sb_len, sb_count = struct.unpack_from(">III", sig_blob, 0)
        if sb_magic != CSMAGIC_EMBEDDED_SIGNATURE:
            report.fail(f"Mach-O SuperBlob ({arch})", f"Expected 0xfade0cc0, got 0x{sb_magic:08x}")
            continue

        cd_count = 0
        for i in range(sb_count):
            _slot_type, blob_off = struct.unpack_from(">II", sig_blob, 12 + i * 8)
            if blob_off + 8 > len(sig_blob):
                continue
            b_magic, b_len = struct.unpack_from(">II", sig_blob, blob_off)
            if b_magic == CSMAGIC_CODEDIRECTORY:
                cd_count += 1
                _verify_code_directory(
                    sig_blob[blob_off : blob_off + b_len],
                    arch=arch,
                    info_plist_bytes=info_plist_bytes,
                    code_resources_bytes=code_resources_bytes,
                    report=report,
                )

        if cd_count == 0:
            report.fail(f"Mach-O CodeDirectory ({arch})", "No CodeDirectory blob (0xfade0c02) found in SuperBlob")


def check_linux_optional_rcodesign(app_path: Path, report: VerificationReport) -> None:
    if platform.system() == "Darwin":
        return
    rcodesign = shutil.which("rcodesign")
    if not rcodesign:
        report.warn("Linux optional rcodesign", "rcodesign not installed; continuing with pure-Python verification")
        return
    proc = subprocess.run([rcodesign, "print-signature-info", str(app_path)], capture_output=True, text=True)
    if proc.returncode != 0:
        report.fail("rcodesign print-signature-info", proc.stderr.strip() or proc.stdout.strip())
    else:
        report.ok("rcodesign print-signature-info", "Parsed embedded signature cleanly")


def check_macos_native_gates(app_path: Path, require_notarized: bool, report: VerificationReport) -> None:
    if platform.system() != "Darwin":
        report.skip("macOS native gates (plutil / codesign / spctl)", "SKIP (macOS-only)")
        return

    # 1. plutil -lint
    p1 = subprocess.run(["plutil", "-lint", str(app_path / "Contents" / "Info.plist")], capture_output=True, text=True)
    if p1.returncode != 0:
        report.fail("macOS plutil -lint", p1.stderr.strip() or p1.stdout.strip())
    else:
        report.ok("macOS plutil -lint", p1.stdout.strip())

    # 2. codesign --verify --deep --strict --verbose=4
    p2 = subprocess.run(
        ["codesign", "--verify", "--deep", "--strict", "--verbose=4", str(app_path)],
        capture_output=True,
        text=True,
    )
    if p2.returncode != 0:
        report.fail("macOS codesign --verify --deep --strict", (p2.stderr or p2.stdout).strip())
    else:
        report.ok("macOS codesign --verify --deep --strict", "Passed with exit 0")

    # 3. codesign -dvvv must NOT report Info.plist=not bound
    p3 = subprocess.run(["codesign", "-dvvv", str(app_path)], capture_output=True, text=True)
    combined = (p3.stdout + "\n" + p3.stderr).strip()
    if p3.returncode != 0 or "Info.plist=not bound" in combined:
        report.fail("macOS codesign Info.plist binding", combined)
    elif "Info.plist entries=" not in combined:
        report.fail("macOS codesign Info.plist binding", f"Missing 'Info.plist entries=' in output:\n{combined}")
    else:
        match = re.search(r"Info\.plist entries=\d+", combined)
        report.ok("macOS codesign Info.plist binding", match.group(0) if match else "Info.plist bound")

    # 4. Optional Gatekeeper / notarization verification
    if require_notarized:
        p4 = subprocess.run(["spctl", "--assess", "--type", "execute", "-vv", str(app_path)], capture_output=True, text=True)
        if p4.returncode != 0:
            report.fail("macOS spctl --assess", (p4.stderr or p4.stdout).strip())
        else:
            report.ok("macOS spctl --assess", (p4.stderr or p4.stdout).strip())
        p5 = subprocess.run(["xcrun", "stapler", "validate", str(app_path)], capture_output=True, text=True)
        if p5.returncode != 0:
            report.fail("macOS stapler validate", (p5.stderr or p5.stdout).strip())
        else:
            report.ok("macOS stapler validate", (p5.stdout or p5.stderr).strip())


def verify_app_bundle(
    app_path: Path,
    expected_arch: str,
    require_notarized: bool,
    report: VerificationReport,
) -> None:
    print(f"\n=== Verifying App Bundle: {app_path} (expected arch: {expected_arch}) ===")
    if not app_path.is_dir():
        report.fail("App bundle path", f"Directory does not exist: {app_path}")
        return

    exe = check_executable_and_permissions(app_path, report)
    check_symlinks_and_junk_files(app_path, report)
    info_bytes = check_info_plist(app_path, report)
    cr_bytes = check_code_resources(app_path, report)
    if exe is not None:
        check_macho_and_signature(exe, expected_arch, info_bytes, cr_bytes, report)
    check_linux_optional_rcodesign(app_path, report)
    check_macos_native_gates(app_path, require_notarized, report)


def verify_zip_archive(
    zip_path: Path,
    expected_arch: str,
    require_notarized: bool,
    report: VerificationReport,
) -> None:
    print(f"\n=== Verifying ZIP Archive: {zip_path} ===")
    if not zip_path.is_file():
        report.fail("ZIP presence", f"Missing {zip_path}")
        return

    with zipfile.ZipFile(zip_path, "r") as zf:
        infos = zf.infolist()
        exe_entries = [zi for zi in infos if zi.filename.endswith("Contents/MacOS/TohoStudio")]
        if not exe_entries:
            report.fail("ZIP executable entry", "No Contents/MacOS/TohoStudio entry found in archive")
            return

        for zi in exe_entries:
            unix_mode = (zi.external_attr >> 16) & 0xFFFF
            if zi.create_system != 3 or not (unix_mode & 0o111):
                report.fail(
                    "ZIP UNIX executable bit",
                    f"{zi.filename}: create_system={zi.create_system}, unix_mode={oct(unix_mode)} (missing +x)",
                )
            else:
                report.ok(
                    "ZIP UNIX executable bit",
                    f"{zi.filename}: create_system=UNIX(3), mode={oct(stat.S_IMODE(unix_mode))}",
                )

        # Extract into a clean temporary directory preserving UNIX permissions
        with tempfile.TemporaryDirectory(prefix="toho_verify_zip_") as tmpdir:
            tmp_root = Path(tmpdir)
            for zi in infos:
                if zi.filename.startswith("__MACOSX/"):
                    continue
                dest = tmp_root / zi.filename
                if zi.is_dir():
                    dest.mkdir(parents=True, exist_ok=True)
                else:
                    dest.parent.mkdir(parents=True, exist_ok=True)
                    with zf.open(zi, "r") as src, open(dest, "wb") as dst:
                        shutil.copyfileobj(src, dst)
                    unix_mode = (zi.external_attr >> 16) & 0xFFFF
                    if unix_mode:
                        os.chmod(dest, stat.S_IMODE(unix_mode))

            apps = sorted(p for p in tmp_root.rglob("*.app") if p.is_dir() and "__MACOSX" not in p.parts)
            if not apps:
                report.fail("ZIP extracted .app", "No .app bundle found after extraction")
                return
            for app in apps:
                verify_app_bundle(app, expected_arch, require_notarized, report)


def check_source_static_rules(source_root: Path, report: VerificationReport) -> None:
    print(f"\n=== Verifying Swift Source Static Rules: {source_root} ===")
    if not source_root.is_dir():
        report.fail("Source root", f"Directory not found: {source_root}")
        return

    bundle_module_hits: List[str] = []
    unsafe_python_hits: List[str] = []

    for swift_file in sorted(source_root.rglob("*.swift")):
        if ".build" in swift_file.parts:
            continue
        rel = str(swift_file.relative_to(source_root))
        lines = swift_file.read_text(encoding="utf-8", errors="replace").splitlines()
        for idx, line in enumerate(lines, start=1):
            stripped = line.strip()
            if stripped.startswith("//") or stripped.startswith("/*") or stripped.startswith("*"):
                continue
            code_part = re.sub(r'"(?:\\.|[^"\\])*"', '""', stripped.split("//", 1)[0])
            if re.search(r"\bBundle\.module\b", code_part):
                bundle_module_hits.append(f"{rel}:{idx}")

        # Check Process() blocks that invoke python3 have both -B and PYTHONDONTWRITEBYTECODE
        text = "\n".join(lines)
        if "Process()" in text and "python3" in text:
            if '"-B"' not in text:
                unsafe_python_hits.append(f"{rel} (missing \"-B\")")
            if "PYTHONDONTWRITEBYTECODE" not in text:
                unsafe_python_hits.append(f"{rel} (missing PYTHONDONTWRITEBYTECODE)")

    if bundle_module_hits:
        report.fail("Static check: no direct Bundle.module", f"Found in: {bundle_module_hits}")
    else:
        report.ok("Static check: no direct Bundle.module", "Zero direct Bundle.module references in Swift sources")

    if unsafe_python_hits:
        report.fail("Static check: Python -B & PYTHONDONTWRITEBYTECODE", f"Violations: {unsafe_python_hits}")
    else:
        report.ok("Static check: Python -B & PYTHONDONTWRITEBYTECODE", "All Swift python3 Process invocations enforce -B and PYTHONDONTWRITEBYTECODE=1")


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Toho-Studio macOS/Linux App Bundle Verification Gate")
    parser.add_argument("app_bundle", nargs="?", help="Path to .app bundle to verify")
    parser.add_argument("--zip", dest="zip_path", help="Path to .zip archive to verify and re-extract")
    parser.add_argument(
        "--arch",
        default="universal",
        choices=["universal", "arm64", "x86_64", "any"],
        help="Expected Mach-O architecture(s) (default: universal)",
    )
    parser.add_argument("--source-root", help="Optional Swift source root for static checks")
    parser.add_argument("--require-notarized", action="store_true", help="Also require spctl + stapler validation on macOS")
    args = parser.parse_args(argv)

    if not args.app_bundle and not args.zip_path and not args.source_root:
        parser.error("Provide at least one of: app_bundle, --zip, or --source-root")

    report = VerificationReport()

    if args.app_bundle:
        verify_app_bundle(Path(args.app_bundle), args.arch, args.require_notarized, report)
    if args.zip_path:
        verify_zip_archive(Path(args.zip_path), args.arch, args.require_notarized, report)
    if args.source_root:
        check_source_static_rules(Path(args.source_root), report)

    print("\n================ VERIFICATION SUMMARY ================")
    print(f"OS      : {platform.system()} ({platform.machine()})")
    print(f"PASS    : {len(report.passed)}")
    print(f"WARN    : {len(report.warnings)}")
    print(f"SKIP    : {len(report.skipped)}")
    print(f"FAIL    : {len(report.failed)}")
    print("======================================================")

    return 1 if report.failed else 0


if __name__ == "__main__":
    sys.exit(main())
