#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
独自ストレージクラウド 管理者CLI（MacMini 2018 増設HDD/SSD 運用用）
"""

import argparse
import getpass
from storage_db import DEFAULT_DB_PATH, create_tenant, create_user, get_conn, init_db


def main():
    p = argparse.ArgumentParser(description="TohoStudio 独自ストレージクラウド管理CLI")
    p.add_argument("--db", default=DEFAULT_DB_PATH)
    sub = p.add_subparsers(dest="cmd", required=True)

    sub.add_parser("init", help="データベースを初期化する")

    t = sub.add_parser("add-tenant", help="個人または組織のテナントを追加する")
    t.add_argument("--id", required=True, help="テナントID（英数字・ハイフン）")
    t.add_argument("--name", required=True, help="表示名")
    t.add_argument("--type", choices=["personal", "organization"], required=True)
    t.add_argument("--quota-gb", type=int, required=True, help="容量上限 (GB)")
    t.add_argument("--root", help="外付けHDD/SSD上の保存パス（省略時は既定ルート/<id>）")

    u = sub.add_parser("add-user", help="テナントにユーザーを追加する")
    u.add_argument("--tenant", required=True)
    u.add_argument("--username", required=True)
    u.add_argument("--display-name", default="")
    u.add_argument("--email", default="")
    u.add_argument("--role", choices=["owner", "admin", "member"], default="member")
    u.add_argument("--no-password", action="store_true", help="Google ID連携専用にする場合")

    sub.add_parser("list-tenants", help="テナント一覧を表示する")

    args = p.parse_args()
    init_db(args.db)

    if args.cmd == "init":
        print(f"初期化完了: {args.db}")
    elif args.cmd == "add-tenant":
        root = create_tenant(args.id, args.name, args.type, args.quota_gb, args.root, db_path=args.db)
        print(f"テナント作成完了: {args.id} ({args.type}, {args.quota_gb}GB) -> {root}")
    elif args.cmd == "add-user":
        pw = None if args.no_password else getpass.getpass("パスワード: ")
        uid = create_user(
            args.tenant,
            args.username,
            args.display_name or args.username,
            password=pw,
            email=args.email or None,
            role=args.role,
            db_path=args.db,
        )
        print(f"ユーザー作成完了: id={uid} ({args.tenant}/{args.username})")
    elif args.cmd == "list-tenants":
        conn = get_conn(args.db)
        for r in conn.execute("SELECT tenant_id, name, type, quota_bytes, storage_root, is_active FROM tenants"):
            gb = r["quota_bytes"] // (1024 ** 3)
            print(f"{r['tenant_id']}\t{r['type']}\t{gb}GB\t{r['storage_root']}\tactive={r['is_active']}\t{r['name']}")
        conn.close()


if __name__ == "__main__":
    main()
