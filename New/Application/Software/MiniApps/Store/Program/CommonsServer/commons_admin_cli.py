#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
TohoStudio Open Commons - Admin CLI (SSH management utility on MacMini)
Usage:
  python3 commons_admin_cli.py status
  python3 commons_admin_cli.py diag-router
  python3 commons_admin_cli.py list-pending
  python3 commons_admin_cli.py approve ts0000009
  python3 commons_admin_cli.py reject ts0000009 --reason "ガイドライン不適合"
  python3 commons_admin_cli.py verify-logs
"""

import sys
import json
import argparse

from commons_db import get_conn, approve_item, reject_or_suspend_item, verify_audit_hash_chain, PUBLIC_KEY_HEX
from network_guard import get_wan_policy, run_router_diagnostics


def main() -> None:
    parser = argparse.ArgumentParser(description="TohoStudio Open Commons Admin CLI")
    sub = parser.add_subparsers(dest="cmd", required=True)

    sub.add_parser("status", help="Show DB counts, WAN mode, and Ed25519 public key")
    sub.add_parser("diag-router", help="Diagnose 192.168.3.1 port forwarding, UPnP, NordVPN PBR, and DNS")
    sub.add_parser("list-pending", help="List items waiting for admin review")

    p_app = sub.add_parser("approve", help="Approve item, sign code if needed, and publish delta/snapshot")
    p_app.add_argument("ts_id")

    p_rej = sub.add_parser("reject", help="Reject item")
    p_rej.add_argument("ts_id")
    p_rej.add_argument("--reason", default="審査基準不適合")

    sub.add_parser("verify-logs", help="Verify cryptographic hash chain of delivery_audit_logs")

    args = parser.parse_args()

    if args.cmd == "status":
        with get_conn() as conn:
            rows = conn.execute("SELECT review_status, COUNT(*) AS cnt FROM commons_items GROUP BY review_status").fetchall()
            seq = conn.execute("SELECT val FROM meta_counters WHERE name = 'catalog_seq'").fetchone()["val"]
        print(json.dumps({
            "catalog_seq": seq,
            "ed25519_pubkey_hex": PUBLIC_KEY_HEX,
            "wan_policy": get_wan_policy(),
            "counts": {r["review_status"]: r["cnt"] for r in rows},
        }, ensure_ascii=False, indent=2))
    elif args.cmd == "diag-router":
        print(json.dumps(run_router_diagnostics(), ensure_ascii=False, indent=2))
    elif args.cmd == "list-pending":
        with get_conn() as conn:
            rows = conn.execute(
                "SELECT ts_id, asset_kind, title, creator_name, ai_risk_score, ai_review_note FROM commons_items WHERE review_status = 'AI_CHECKED'"
            ).fetchall()
            print(json.dumps([dict(r) for r in rows], ensure_ascii=False, indent=2))
    elif args.cmd == "approve":
        res = approve_item(args.ts_id)
        print(f"Approved {args.ts_id} -> Catalog Seq #{res['manifest']['catalog_seq']}")
    elif args.cmd == "reject":
        res = reject_or_suspend_item(args.ts_id, "REJECTED", args.reason)
        print(f"Rejected {args.ts_id} -> Catalog Seq #{res['manifest']['catalog_seq']}")
    elif args.cmd == "verify-logs":
        print(json.dumps(verify_audit_hash_chain(), ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
