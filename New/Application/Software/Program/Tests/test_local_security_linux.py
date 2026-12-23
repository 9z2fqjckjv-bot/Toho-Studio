#!/usr/bin/env python3
"""
Toho-Studio v3.0.0 — Comprehensive Unit & HTTP Integration Tests for Local_Security_Linux.
"""

from __future__ import annotations

import json
import sys
import tempfile
import threading
import unittest
import urllib.error
import urllib.request
from pathlib import Path

PROGRAM_PY = Path(__file__).resolve().parent.parent / "Python"
sys.path.insert(0, str(PROGRAM_PY))
import linux_auth_daemon as daemon


class TestLocalSecurityLinux(unittest.TestCase):
    def test_01_password_policy_validation(self):
        self.assertFalse(daemon.validate_password_policy("short1")[0])
        self.assertFalse(daemon.validate_password_policy("abcdefgh")[0])  # missing digit
        self.assertFalse(daemon.validate_password_policy("12345678")[0])  # missing alpha
        self.assertFalse(daemon.validate_password_policy("パスワード1234")[0])  # non-ASCII
        self.assertTrue(daemon.validate_password_policy("TohoStudio#2026")[0])

    def test_02_initial_setup_and_ordered_recovery(self):
        with tempfile.TemporaryDirectory() as td:
            store = daemon.LocalSecurityLinuxStore(db_path=Path(td) / "auth.db")
            reg = store.register_account(
                user_id="marisa_01",
                full_name="霧雨 魔理沙",
                birthday="2001/05/05",
                phone="080-1111-2222",
                password="TempPassword1",
                secret_question="魔法の森の家は？",
                secret_answer="霧雨魔法店",
                email="marisa@nanndemoya.net",
            )
            self.assertTrue(reg["ok"])
            self.assertEqual(len(reg["passcode_20"]), 20)

            # Configure initial setup (main.key Slides 27-37)
            setup = store.configure_initial_setup(
                user_id="marisa_01",
                new_password="MasterSpark#2026",
                use_same_password_for_local_app=False,
                require_password_on_app_launch=True,
                recovery_methods=["LocalPasskey", "SecretQuestion", "BirthDate", "PasscodeSMS", "PasscodeEmail"],
                secret_question="得意なスペルカードは？",
                secret_answer="マスタースパーク",
                local_passkey="USB-KEY-998877",
            )
            self.assertTrue(setup["ok"])
            # Ordered per Slide 116
            self.assertEqual(
                setup["recovery_methods"],
                ["PasscodeEmail", "PasscodeSMS", "BirthDate", "SecretQuestion", "LocalPasskey"],
            )

            # Login with new password & logout
            login = store.authenticate("marisa_01", password="MasterSpark#2026")
            self.assertTrue(login["ok"])
            self.assertEqual(store.verify_session(login["session_token"]), "marisa_01")
            store.logout(login["session_token"])
            self.assertIsNone(store.verify_session(login["session_token"]))

            # Ordered recovery (main.key Slides 115-125)
            started = store.start_recovery("marisa_01")
            self.assertTrue(started["ok"])
            self.assertIn("PasscodeEmail", started["challenges"])
            self.assertIn("PasscodeSMS", started["challenges"])

            em_ch = started["challenges"]["PasscodeEmail"]
            sms_ch = started["challenges"]["PasscodeSMS"]
            self.assertFalse(store.verify_recovery_step("marisa_01", "PasscodeEmail", "000000", em_ch["challenge_id"])["ok"])
            self.assertTrue(store.verify_recovery_step("marisa_01", "PasscodeEmail", em_ch["dev_preview_code"], em_ch["challenge_id"])["ok"])
            self.assertTrue(store.verify_recovery_step("marisa_01", "PasscodeSMS", sms_ch["dev_preview_code"], sms_ch["challenge_id"])["ok"])
            self.assertTrue(store.verify_recovery_step("marisa_01", "BirthDate", "2001/05/05")["ok"])
            self.assertTrue(store.verify_recovery_step("marisa_01", "SecretQuestion", "マスタースパーク")["ok"])
            self.assertTrue(store.verify_recovery_step("marisa_01", "LocalPasskey", "USB-KEY-998877")["ok"])

            done = store.complete_recovery_notify("marisa_01", started["recovery_methods"])
            self.assertTrue(done["ok"])
            self.assertEqual(done["recipient"], "makishi.shizuya.01@nanndemoya.net")

    def test_03_paid_billing_super_bundle_options_aquestalk_deletion(self):
        with tempfile.TemporaryDirectory() as td:
            store = daemon.LocalSecurityLinuxStore(db_path=Path(td) / "auth.db")
            store.register_account(
                user_id="reimu_01",
                full_name="博麗 霊夢",
                birthday="2000/08/15",
                phone="090-0000-0000",
                password="Hakurei#2026",
                secret_question="好きな神社は？",
                secret_answer="博麗神社",
                initial_balance_jpy=500,
            )

            # Insufficient balance check
            fail_pur = store.purchase_paid_feature("reimu_01", "Super_Bundle", "ultimateAll")
            self.assertFalse(fail_pur["ok"])
            self.assertEqual(fail_pur["error"], "insufficient_basepack_balance")

            # Charge BasePack & purchase AI + Super Bundle
            chg = store.charge_basepack("reimu_01", 25000)
            self.assertTrue(chg["ok"])
            self.assertEqual(chg["basepack_balance_jpy"], 25500)

            ai_pur = store.purchase_paid_feature("reimu_01", "AI", "standard_380")
            self.assertTrue(ai_pur["ok"])
            self.assertEqual(ai_pur["price_jpy"], 380)
            self.assertEqual(ai_pur["basepack_balance_jpy"], 25120)

            sb_pur = store.purchase_paid_feature("reimu_01", "Super_Bundle", "ultimateAll")
            self.assertTrue(sb_pur["ok"])
            self.assertEqual(sb_pur["basepack_balance_jpy"], 5120)
            self.assertGreaterEqual(len(sb_pur["batch_activation_steps"]), 5)

            # Cancel AI plan
            cancel = store.purchase_paid_feature("reimu_01", "AI", "cancel")
            self.assertTrue(cancel["ok"])
            self.assertEqual(cancel["status"], "cancelled")

            # SoundMaker protected option toggle (SoundMaker.key Slides 43-51)
            opt0 = store.get_protected_option("reimu_01", "SoundMaker", "fixed_dialogue_generation")
            self.assertEqual(opt0["current_value"], "オフ")
            opt1 = store.set_protected_option("reimu_01", "SoundMaker", "fixed_dialogue_generation", "オン")
            self.assertEqual(opt1["previous_value"], "オフ")
            self.assertEqual(opt1["new_value"], "オン")

            # AquesTalk license vault (main.key Slides 74-79)
            aq = store.save_aquestalk_license("reimu_01", "AquesTalk1", "usage", "ID-001", "AQ1-SECRET-KEY-99")
            self.assertTrue(aq["ok"])
            self.assertEqual(len(store.list_aquestalk_licenses("reimu_01")), 1)

            # Deletion request (Rreseter.key Slide 8)
            del_req = store.request_deletion("reimu_01", "test_rreseter")
            self.assertTrue(del_req["ok"])
            self.assertEqual(del_req["status"], "pending_review")

    def test_04_http_api_and_web_ui(self):
        with tempfile.TemporaryDirectory() as td:
            store = daemon.LocalSecurityLinuxStore(db_path=Path(td) / "http_auth.db")
            server = daemon.create_http_server(store, host="127.0.0.1", port=0)
            port = server.server_address[1]
            t = threading.Thread(target=server.serve_forever, daemon=True)
            t.start()
            base = f"http://127.0.0.1:{port}"
            try:
                # 1. Web UI HTML
                with urllib.request.urlopen(base + "/") as resp:
                    html = resp.read().decode("utf-8")
                    self.assertEqual(resp.status, 200)
                    self.assertIn("Local_Security_Linux", html)

                # 2. Health check
                with urllib.request.urlopen(base + "/health") as resp:
                    health = json.loads(resp.read().decode("utf-8"))
                    self.assertTrue(health["ok"])

                # 3. Register + Login + Protected Option via HTTP
                def post(path, payload, token=None):
                    headers = {"Content-Type": "application/json"}
                    if token:
                        headers["Authorization"] = f"Bearer {token}"
                    req = urllib.request.Request(
                        base + path,
                        data=json.dumps(payload).encode("utf-8"),
                        headers=headers,
                        method="POST",
                    )
                    with urllib.request.urlopen(req) as r:
                        return json.loads(r.read().decode("utf-8"))

                reg = post("/v3/auth/register", {
                    "user_id": "sanae_01",
                    "full_name": "東風谷 早苗",
                    "birthday": "2002/03/03",
                    "phone": "070-2222-3333",
                    "password": "MiracleWind#2026",
                    "secret_question": "神社名は？",
                    "secret_answer": "守矢神社",
                    "initial_balance_jpy": 3000,
                })
                self.assertTrue(reg["ok"])

                login = post("/v3/auth/login", {"user_id": "sanae_01", "password": "MiracleWind#2026"})
                self.assertTrue(login["ok"])
                tok = login["session_token"]

                pur = post("/v3/paid/purchase", {
                    "category": "App_Extension",
                    "feature_key": "slidesScenarioMaker.powerPoint",
                }, token=tok)
                self.assertTrue(pur["ok"])
                self.assertEqual(pur["price_jpy"], 1000)
                self.assertEqual(pur["basepack_balance_jpy"], 2000)

                opt = post("/v3/options/set", {
                    "app_name": "SoundMaker",
                    "option_key": "fixed_dialogue_generation",
                    "new_value": "オン",
                }, token=tok)
                self.assertTrue(opt["ok"])
                self.assertEqual(opt["new_value"], "オン")

                lo = post("/v3/auth/logout", {}, token=tok)
                self.assertTrue(lo["ok"])
            finally:
                server.shutdown()
                server.server_close()


if __name__ == "__main__":
    unittest.main(verbosity=2)
