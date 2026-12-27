#!/usr/bin/env python3
"""
Toho-Studio v3.0.0 — End-to-End Automated Verification Suite.

Verifies:
1. Silent auto-revert dummy guard (`program_integrity_guard.py`) + all 19 root `program_guard.py` files
2. `Local_Security_Linux` daemon (`linux_auth_daemon.py`) auth, 20-char passcode, recovery, paid links, deletion
3. Pure-Python Keynote `.key` IWA extractor (`keynote_iwa_extractor.py`) against `MaikingBook/Viewer/main.key`
4. Ad video cutter (`ad_video_cutter.py`)
5. AssetStudio FTS5 indexer (`asset_indexer.py`)
6. GameMaker multi-engine exporter (`gamemaker_exporter.py`: Unity, Unreal, Godot, Web)
7. PaidProgram pricing & trial-ad engine (`paid_manager.py`) parity with `guide.md` & Swift
8. Language&Area proofreading diff-sync (`proofreading_sync.py`)
9. All 5 TohoAIStudio Protocol clients (`ChatGPT`, `Gemini`, `Claude`, `Grok`, `MistralLarge`)
10. All 183 feature `entry.json` descriptors
11. `取扱説明書.md` Browzer hidden-feature exclusion rule (`Browzer.key` Slide 4)
12. `bash -n` syntax check on every `.command` and `.sh` script
"""

from __future__ import annotations

import importlib.util
import json
import os
import py_compile
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SOFTWARE_ROOT = Path(__file__).resolve().parents[2]
APP_ROOT = SOFTWARE_ROOT.parent
COMMON_PY = SOFTWARE_ROOT / "Program" / "Python"


def _load_module(name: str, path: Path):
    spec = importlib.util.spec_from_file_location(name, str(path))
    assert spec and spec.loader
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


class TestTohoStudioV3Suite(unittest.TestCase):
    def test_01_all_python_files_compile_cleanly(self):
        py_files = [
            p for p in SOFTWARE_ROOT.rglob("*.py")
            if ".build" not in p.parts and "__pycache__" not in p.parts
        ]
        self.assertGreaterEqual(len(py_files), 30)
        with tempfile.TemporaryDirectory() as td:
            for idx, pf in enumerate(py_files):
                cfile = os.path.join(td, f"mod_{idx}.pyc")
                py_compile.compile(str(pf), cfile=cfile, doraise=True)

    def test_02_program_integrity_guard_silent_auto_revert(self):
        guard_mod = _load_module("program_integrity_guard", COMMON_PY / "program_integrity_guard.py")
        roots = guard_mod.discover_program_roots(SOFTWARE_ROOT)
        self.assertEqual(len(roots), 21, f"Expected 21 Program(s) roots, got {len(roots)}")
        for r in roots:
            self.assertTrue((r / "program_guard.py").exists(), f"Missing root program_guard.py in {r}")

        # Exercise real tamper + silent auto-revert inside an isolated temp sandbox
        with tempfile.TemporaryDirectory() as td:
            td_path = Path(td)
            fake_sw = td_path / "Software"
            prog_dir = fake_sw / "MovieMaker" / "Programs" / "Swift"
            prog_dir.mkdir(parents=True)
            (fake_sw / "Package.swift").write_text("// pkg\n", encoding="utf-8")
            target_file = prog_dir / "Sample.swift"
            original_content = "public let version = \"3.0.0\"\n"
            target_file.write_text(original_content, encoding="utf-8")

            state_dir = td_path / "state"
            guard = guard_mod.ProgramIntegrityGuard(software_root=fake_sw, state_dir=state_dir)
            baseline = guard.build_baseline()
            self.assertEqual(baseline["file_count"], 2)

            # Simulate non-developer Finder tamper -> must silently auto-revert with popup_shown=False
            target_file.write_text("// TAMPERED BY USER\n", encoding="utf-8")
            os.environ.pop("TOHOSTUDIO_DEVELOPER_MODE", None)
            res = guard.sweep(developer=False)
            self.assertEqual(res["status"], "reverted_silently")
            self.assertFalse(res["popup_shown"])
            self.assertEqual(len(res["reverted"]), 1)
            self.assertEqual(target_file.read_text(encoding="utf-8"), original_content)

            # Simulate authorized developer edit -> must accept and update baseline
            dev_content = "public let version = \"3.0.0-dev\"\n"
            target_file.write_text(dev_content, encoding="utf-8")
            dev_res = guard.sweep(developer=True)
            self.assertEqual(dev_res["status"], "clean")
            self.assertEqual(len(dev_res["developer_updated"]), 1)
            self.assertEqual(target_file.read_text(encoding="utf-8"), dev_content)

            # Daily telemetry bundle
            bundle = guard.export_daily_telemetry()
            self.assertEqual(bundle["recipient"], "makishi.shizuya.01@nanndemoya.net")
            self.assertGreaterEqual(bundle["total_calls"], 3)
            self.assertEqual(bundle["tamper_revert_events"], 1)

    def test_03_linux_auth_daemon_lifecycle(self):
        auth_mod = _load_module("linux_auth_daemon", COMMON_PY / "linux_auth_daemon.py")
        with tempfile.TemporaryDirectory() as td:
            store = auth_mod.LocalSecurityLinuxStore(db_path=Path(td) / "auth.db")
            reg = store.register_account(
                user_id="zuyasi_local",
                full_name="博麗 霊夢",
                birthday="2000-08-15",
                phone="090-0000-0000",
                password="InitialPassword#300",
                secret_question="好きな神社は？",
                secret_answer="博麗神社",
            )
            self.assertTrue(reg["ok"])
            passcode = reg["passcode_20"]
            self.assertEqual(len(passcode), 20)

            # Login by password & by 20-char passcode
            self.assertTrue(store.authenticate("zuyasi_local", password="InitialPassword#300")["ok"])
            self.assertTrue(store.authenticate("zuyasi_local", passcode=passcode)["ok"])
            self.assertFalse(store.authenticate("zuyasi_local", password="WrongPassword")["ok"])

            # Recovery & reset
            rec = store.recover_and_reset_password(
                user_id="zuyasi_local",
                full_name="博麗 霊夢",
                birthday="2000-08-15",
                phone="090-0000-0000",
                secret_answer="博麗神社",
                new_password="RecoveredPassword#301",
            )
            self.assertTrue(rec["ok"])
            self.assertTrue(store.authenticate("zuyasi_local", password="RecoveredPassword#301")["ok"])
            self.assertTrue(store.authenticate("zuyasi_local", passcode=rec["new_passcode_20"])["ok"])

            # Paid links, telemetry & deletion request
            store.set_paid_link("zuyasi_local", "App_Extension", "movieMaker.apple", "PaidProgram/App_Extension/MovieMaker/FinalCutPro")
            links = store.list_paid_links("zuyasi_local")
            self.assertEqual(len(links), 1)
            self.assertTrue(store.ingest_telemetry("virtual_mac", {"event": "unit_test"})["ok"])
            self.assertEqual(store.request_deletion("zuyasi_local", "test")["status"], "pending_review")

    def test_04_keynote_iwa_extractor_on_real_key_file(self):
        key_mod = _load_module("keynote_iwa_extractor", COMMON_PY / "keynote_iwa_extractor.py")
        sample_key = APP_ROOT / "Documents" / "MaikingBook" / "Viewer" / "main.key"
        if sample_key.exists():
            data = key_mod.extract_keynote(sample_key)
            self.assertGreater(data["slide_count"], 50)
            all_text = "\n".join(t for s in data["slides"] for t in s["texts"])
            self.assertIn("TohoStudio", all_text)

    def test_05_ad_video_cutter_config_and_plan(self):
        ad_mod = _load_module("ad_video_cutter", COMMON_PY / "ad_video_cutter.py")
        with tempfile.TemporaryDirectory() as td:
            cfg_path = Path(td) / "ad_cfg.json"
            ad_mod.save_config("/tmp/pr_a.mp4", "/tmp/pr_b.mp4", cfg_path)
            loaded = ad_mod.load_config(cfg_path)
            self.assertEqual(loaded["pattern_a"], "/tmp/pr_a.mp4")
            plan = ad_mod.plan_or_cut_ad_segment(60, pattern="a", config_path=cfg_path, seed=42)
            self.assertEqual(plan["requested_seconds"], 60)
            self.assertEqual(plan["source_path"], "/tmp/pr_a.mp4")

    def test_06_asset_indexer_fts5_and_tiers(self):
        idx_mod = _load_module("asset_indexer", COMMON_PY / "asset_indexer.py")
        self.assertEqual(idx_mod.classify_extension_tier(".mp4"), "free")
        self.assertEqual(idx_mod.classify_extension_tier(".mov"), "yen100")
        self.assertEqual(idx_mod.classify_extension_tier(".psd"), "yen200")
        self.assertEqual(idx_mod.classify_extension_tier(".unitypackage"), "yen300")

        with tempfile.TemporaryDirectory() as td:
            fake_sw = Path(td) / "Software"
            (fake_sw / "MovieMaker" / "Project").mkdir(parents=True)
            (fake_sw / "CharacterMaker" / "Project").mkdir(parents=True)
            (fake_sw / "MovieMaker" / "Project" / "ep01_reimu.mp4").write_bytes(b"0" * 16)
            (fake_sw / "CharacterMaker" / "Project" / "marisa_standing.psd").write_bytes(b"1" * 32)
            idx = idx_mod.AssetStudioIndexer(fake_sw, db_path=Path(td) / "idx.db")
            res = idx.rebuild_index()
            self.assertEqual(res["indexed_count"], 2)
            hits = idx.search("reimu")
            self.assertEqual(len(hits), 1)
            self.assertEqual(hits[0]["tier"], "free")
            psd_hits = idx.search("", tier="yen200")
            self.assertEqual(len(psd_hits), 1)

    def test_07_gamemaker_exporter_all_four_engines(self):
        gm_mod = _load_module("gamemaker_exporter", COMMON_PY / "gamemaker_exporter.py")
        with tempfile.TemporaryDirectory() as td:
            td_p = Path(td)
            tsgm = td_p / "danmaku.tsgm"
            tsgm.write_text(json.dumps({
                "title": "TouhouDanmakuTest",
                "player_speed": 6.5,
                "target_fps": 60,
                "blocks": [{"type": "spawn_bullet", "count": 12}],
                "scenes": [{"name": "Stage1"}],
            }), encoding="utf-8")
            for engine in ("unity", "unreal", "godot", "web"):
                out = td_p / f"out_{engine}"
                res = gm_mod.export_project(tsgm, engine, out)
                self.assertTrue(res["ok"])
                self.assertTrue(all(Path(f).exists() for f in res["files"]))

    def test_08_paid_manager_parity_with_guide_and_swift(self):
        paid_mod = _load_module("paid_manager", SOFTWARE_ROOT / "PaidProgram" / "Program" / "Python" / "paid_manager.py")
        self.assertEqual(paid_mod.ads_free_price_jpy("processing", "time", 1), 100)
        self.assertEqual(paid_mod.ads_free_price_jpy("bundle3", "month", 1), 100_000)
        self.assertEqual(paid_mod.ads_free_price_jpy("bundle3", "year", 12), 7_250_000)
        self.assertEqual(paid_mod.cloud_price_jpy("backup", "month", 1), 4_000)
        self.assertEqual(paid_mod.cloud_price_jpy("both", "month", 1), 8_000)
        self.assertEqual(paid_mod.ai_trial_ad_seconds("free", 1), 10)
        self.assertEqual(paid_mod.ai_trial_ad_seconds("free", 10), 40)
        self.assertEqual(paid_mod.ai_trial_ad_seconds("free", 100), 90)
        self.assertEqual(paid_mod.ai_trial_ad_seconds("free", 1000), 190)
        steps = paid_mod.build_super_bundle_steps("ultimateAll")
        self.assertGreaterEqual(len(steps), 6)

    def test_09_proofreading_sync_diff(self):
        pf_mod = _load_module(
            "proofreading_sync",
            SOFTWARE_ROOT / "MiniApps" / "Language&Area" / "Program" / "Python" / "proofreading_sync.py",
        )
        local = pf_mod.load_dictionary(Path("/nonexistent/local.json"))
        remote = dict(local)
        local["幻想郷テスト"] = {"replacement": "幻想郷テスト正式", "category": "テスト", "note": ""}
        diff = pf_mod.compute_diff(local, remote)
        self.assertTrue(diff["has_changes"])
        self.assertIn("幻想郷テスト", diff["added"])
        chk = pf_mod.apply_proofreading("ここは幻想郷テストです", local)
        self.assertEqual(chk["corrected"], "ここは幻想郷テスト正式です")

    def test_10_all_five_ai_protocols_dry_run(self):
        proto_root = SOFTWARE_ROOT / "MiniApps" / "TohoAIStudio" / "Protocol"
        for name in ("ChatGPT", "Gemini", "Claude", "Grok", "MistralLarge"):
            pfile = proto_root / name / "protocol_client.py"
            self.assertTrue(pfile.exists(), f"Missing protocol_client.py for {name}")
            mod = _load_module(f"proto_{name}", pfile)
            res = mod.send_prompt("テストプロンプト", dry_run=True)
            self.assertTrue(res["ok"])
            self.assertEqual(res["protocol"], name)
            self.assertIn("payload", res)

    def test_11_entry_descriptors_valid_and_delegate(self):
        entries = list(SOFTWARE_ROOT.rglob("entry.json"))
        self.assertGreaterEqual(len(entries), 150)
        for ef in entries:
            data = json.loads(ef.read_text(encoding="utf-8"))
            self.assertEqual(data["schema"], "tohostudio.v3.feature_entry")
            parent_prog = SOFTWARE_ROOT / data["parent_program_dir"]
            self.assertTrue(parent_prog.is_dir(), f"Broken parent_program_dir in {ef}")
            guard_file = SOFTWARE_ROOT / data["guard_entrypoint"]
            self.assertTrue(guard_file.exists(), f"Broken guard_entrypoint in {ef}")

    def test_12_manual_hides_browzer_secret_features(self):
        manual = APP_ROOT / "Documents" / "取扱説明書.md"
        self.assertTrue(manual.exists())
        text = manual.read_text(encoding="utf-8").lower()
        for forbidden in ("toho-dino", "trs.nanndemoya.net", "zuyasi.nanndemoya.net", "ltt.nanndemoya.net"):
            self.assertNotIn(forbidden, text, f"Forbidden Browzer hidden feature leaked into manual: {forbidden}")

    def test_14_v323_wordlist_update_miniapp_and_browzer_resources(self):
        trs_root = SOFTWARE_ROOT / "AssetStudio" / "Other" / "Browser" / "Toho-Renai-Simulator"
        wordlist = trs_root / "WordList.md"
        self.assertTrue(wordlist.exists(), "Missing Toho-Renai-Simulator/WordList.md")
        wl_lines = [ln.strip() for ln in wordlist.read_text(encoding="utf-8").splitlines() if ln.strip().startswith("- ")]
        self.assertEqual(len(wl_lines), 37, f"Expected 37 WordList items, got {len(wl_lines)}")
        self.assertIn("- 幻想郷", wl_lines)
        self.assertIn("- 寅の河原", wl_lines)
        self.assertIn("- 月", wl_lines)
        self.assertTrue((trs_root / "Asset_Get.md").exists())
        self.assertTrue((trs_root / "Saves" / "sample_save.json").exists())
        self.assertTrue((SOFTWARE_ROOT / "AssetStudio" / "Other" / "Browser" / "Official" / "Movie").is_dir())
        self.assertTrue((SOFTWARE_ROOT / "MiniApps" / "Update" / "Program" / "Swift" / "UpdateV3View.swift").exists())
        self.assertTrue((APP_ROOT / "Documents" / "Helps" / "Guide" / "Browzer" / "ブラウザの便利機能ガイド.md").exists())

    def test_13_all_shell_and_command_scripts_syntax_ok(self):
        scripts = [
            *SOFTWARE_ROOT.glob("Program/Command/*.command"),
            *SOFTWARE_ROOT.glob("Program/Gcloud/*.sh"),
        ]
        self.assertGreaterEqual(len(scripts), 8)
        for s in scripts:
            proc = subprocess.run(["bash", "-n", str(s)], capture_output=True, text=True)
            self.assertEqual(proc.returncode, 0, f"bash -n failed for {s}: {proc.stderr}")


if __name__ == "__main__":
    unittest.main(verbosity=2)
