#!/usr/bin/env python3
"""
Toho-Studio v3.0.0 — Local_Security_Linux Interactive Terminal UI.

Implements the Linux Authentication Program flows specified in MaikingBook UI slides:
- main.key Slides 21-37 (Login, Initial Password Policy, Local App Password, Recovery Process, Confirm)
- main.key Slides 115-125 (Ordered Account Recovery: PasscodeEmail -> PasscodeSMS -> BirthDate -> SecretQuestion -> LocalPasskey)
- SoundMaker.key Slides 43-51 (Protected Option Toggle & Logout)
- Paid/*.key Slides 5-20 (AI, Extensions, Ads, Cloud, App_Extension, Super_Bundle + BasePack billing)
- main.key Slides 74-79 (AquesTalk License Key Vault)
- MiniApps/Rreseter.key Slide 8 (Auth System Deletion Request)
- MiniApps/Store.key Slide 96 (Auth System Connection Test)
"""

from __future__ import annotations

import argparse
import getpass
import json
import sys
import time
from pathlib import Path
from typing import List, Optional

sys.path.insert(0, str(Path(__file__).resolve().parent))
import linux_auth_daemon as daemon


def _pause_step(message: str, fast: bool = False) -> None:
    print(f"  >> {message}")
    if not fast:
        time.sleep(0.25)


def _banner(title: str) -> None:
    print("\n" + "=" * 64)
    print(f" Linux認証プログラム (Local_Security_Linux) — {title}")
    print("=" * 64)


def flow_login(store: daemon.LocalSecurityLinuxStore, fast: bool = False) -> Optional[dict]:
    _banner("ログインを実行する")
    _pause_step("認証システムサーバーにログイン中…", fast)
    _pause_step("Linux認証プログラムを読み込み中…", fast)
    while True:
        print("\n[1] ログインを実行  [2] アカウント復旧  [3] お困りの場合  [0] プログラムを終了")
        choice = input("選択 > ").strip()
        if choice == "0":
            return None
        if choice == "2":
            flow_recovery(store, fast=fast)
            continue
        if choice == "3":
            print("ヘルプ: Application/Documents/Helps/Guide/Accounts/LocalAccounts/Linux認証プログラムの利用方法.md")
            print(f"開示請求フォーム: {daemon.DISCLOSURE_FORM_URL}")
            continue
        if choice != "1":
            continue

        user_id = input("UserIDを入力: ").strip()
        secret = getpass.getpass("Password（または20桁パスコード）を入力: ")
        _pause_step("認証中です…", fast)
        if len(secret) == 20 and secret.isalnum() and secret.isupper():
            res = store.authenticate(user_id, passcode=secret)
        else:
            res = store.authenticate(user_id, password=secret)
        if res["ok"]:
            _pause_step("認証できました…次のプロセスを読み込み中です…", fast)
            return res
        print(f"[エラー] {res.get('message', 'UserIDまたはPasswordが異なります。')}")


def flow_initial_setup(store: daemon.LocalSecurityLinuxStore, user_id: str, fast: bool = False) -> None:
    _banner("初回セットアップ（パスワード・復元プロセス設定）")
    while True:
        pw = getpass.getpass("半角英数字記号含む8文字以上64文字以内のパスワードを入力: ")
        ok, msg = daemon.validate_password_policy(pw)
        if ok:
            break
        print(f"[エラー] {msg}")

    same_local = input("このパスワードをローカルアカウントログイン時にも利用しますか？ [Y/n]: ").strip().lower() != "n"
    require_launch = False
    if not same_local:
        require_launch = input("アプリ起動時に毎回パスワード入力を必須にしますか？ [y/N]: ").strip().lower() == "y"

    print("\n復元プロセスを選択してください（カンマ区切り、例: 1,3,4）:")
    opts = [
        ("1", "PasscodeEmail", "メールへパスコード送付"),
        ("2", "PasscodeSMS", "SMSへパスコード送付"),
        ("3", "BirthDate", "生年月日"),
        ("4", "SecretQuestion", "秘密の質問"),
        ("5", "LocalPasskey", "ローカルパスキー（USB等外部機器）"),
    ]
    for code, _, label in opts:
        print(f"  [{code}] {label}")
    raw = input("選択 [デフォルト 1,3,4]: ").strip() or "1,3,4"
    selected_codes = {c.strip() for c in raw.split(",")}
    methods = [m for c, m, _ in opts if c in selected_codes]

    sq = sa = lp = None
    if "SecretQuestion" in methods:
        sq = input("秘密の質問を入力: ").strip()
        sa = input("回答を入力: ").strip()
    if "LocalPasskey" in methods:
        lp = getpass.getpass("外部USBパスキー識別子を入力: ").strip()

    _pause_step("情報を確認中です…", fast)
    print(f"\n--- 最終確認画面 (UserID: {user_id}) ---")
    print(f"  ローカルアカウント兼用: {'はい' if same_local else 'いいえ'}")
    print(f"  起動時パスワード必須  : {'はい' if require_launch else 'いいえ'}")
    print(f"  復元プロセス          : {', '.join(methods)}")
    if input("この内容で登録しますか？ [Y/n]: ").strip().lower() == "n":
        print("キャンセルしました。")
        return

    _pause_step("認証情報を送信中です…", fast)
    _pause_step("システムの応答を待機しています…", fast)
    res = store.configure_initial_setup(
        user_id=user_id,
        new_password=pw,
        use_same_password_for_local_app=same_local,
        require_password_on_app_launch=require_launch,
        recovery_methods=methods,
        secret_question=sq,
        secret_answer=sa,
        local_passkey=lp,
    )
    if res["ok"]:
        _pause_step("認証情報をアプリケーションに登録しています…", fast)
        _pause_step("登録が完了しました。プログラムを終了中です…", fast)
    else:
        print(f"[エラー] {res}")


def flow_recovery(store: daemon.LocalSecurityLinuxStore, fast: bool = False) -> None:
    _banner("アカウント復旧")
    user_id = input("復旧したいUserIDを入力してください: ").strip()
    _pause_step("復旧方法を確認中です…", fast)
    started = store.start_recovery(user_id)
    if not started["ok"]:
        print(f"[エラー] アカウントが見つかりません。UserIDを忘れた場合: {started['disclosure_form_url']}")
        return

    verified: List[str] = []
    for method in started["recovery_methods"]:
        while True:
            ch = started["challenges"].get(method)
            if method == "PasscodeEmail":
                print(f"メールアドレスにパスコードを送付しました。(ローカル検証用: {ch['dev_preview_code']})")
                val = input("パスコードを入力: ").strip()
            elif method == "PasscodeSMS":
                print(f"電話番号宛SMSにパスコードを送付しました。(ローカル検証用: {ch['dev_preview_code']})")
                val = input("パスコードを入力: ").strip()
            elif method == "BirthDate":
                val = input("生年月日を入力してください (yyyy/mm/dd): ").strip()
            elif method == "SecretQuestion":
                print(f"秘密の質問: {started['secret_question']}")
                val = input("答えを入力: ").strip()
            elif method == "LocalPasskey":
                val = getpass.getpass("外部USBパスキー識別子を入力: ").strip()
            else:
                break

            _pause_step(f"{method} を確認中です…", fast)
            vr = store.verify_recovery_step(user_id, method, val, ch["challenge_id"] if ch else None)
            if vr["ok"]:
                verified.append(method)
                break
            print(f"[不一致] 再度入力してください（解決しない場合: {daemon.DISCLOSURE_FORM_URL}）")

    done = store.complete_recovery_notify(user_id, verified)
    _pause_step(done["message"], fast)
    print(f"開発者({done['recipient']})へ新規パスワード送付通知をキュー登録しました (Notice #{done['notice_id']})。")


def flow_protected_option(store: daemon.LocalSecurityLinuxStore, user_id: str, app_name: str, option_key: str, fast: bool = False) -> None:
    _banner(f"設定変更 ({app_name} / {option_key})")
    _pause_step("認証できました…現在の設定内容を読み込んでます…", fast)
    cur = store.get_protected_option(user_id, app_name, option_key)["current_value"]
    nxt = "オフ" if cur == "オン" else "オン"
    print(f"\n  現在の設定内容：{cur}\n    ↓\n  変更後の設定内容：{nxt}\n")
    if input("[1] 変更を実行し、反映  [0] キャンセルして戻る > ").strip() == "1":
        res = store.set_protected_option(user_id, app_name, option_key, nxt)
        print(f"[完了] {res['previous_value']} → {res['new_value']} に反映しました。")
    else:
        print("キャンセルして戻りました。")


def flow_paid_purchase(store: daemon.LocalSecurityLinuxStore, user_id: str, fast: bool = False) -> None:
    _banner("有料機能の購入・登録確認")
    status = store.get_basepack_status(user_id)
    print(f"現在のベースパック残高: ¥{status['basepack_balance_jpy']:,}")
    cats = list(daemon.PAID_CATALOG.keys())
    for i, c in enumerate(cats, 1):
        print(f"  [{i}] {c} ({daemon.PAID_CATALOG[c]['title']})")
    idx = input("カテゴリー番号を選択 (0で戻る) > ").strip()
    if not idx.isdigit() or not (1 <= int(idx) <= len(cats)):
        return
    cat = cats[int(idx) - 1]
    feature_key = input(f"プラン/機能キーを入力 ({cat}) > ").strip()
    params = {}
    if cat in ("Ads", "Cloud"):
        params["unit"] = input("単位 (time/day/week/month/year) [month]: ").strip() or "month"
        params["quantity"] = int(input("数量 (1/3/6/12) [1]: ").strip() or "1")
    _pause_step("確認中です…", fast)
    _pause_step("利用金額を引き落とし中です…", fast)
    _pause_step("ベースパック残高を更新中です…", fast)
    res = store.purchase_paid_feature(user_id, cat, feature_key, params)
    if res["ok"]:
        print(f"[購入処理が終了しました] {res['plan_name']} (¥{res['price_jpy']:,}) / 残高: ¥{res['basepack_balance_jpy']:,}")
        if "batch_activation_steps" in res:
            if input("購入した機能の一括有効化をしますか？ [Y/n]: ").strip().lower() != "n":
                for st in res["batch_activation_steps"]:
                    _pause_step(st["label"], fast)
    else:
        print(f"[エラー] {res.get('message', res.get('error'))}")


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Toho-Studio v3.0.0 Local_Security_Linux Interactive UI")
    parser.add_argument("--db", type=Path, default=daemon.DEFAULT_DB_PATH)
    parser.add_argument("--mode", choices=["menu", "setup", "recovery", "paid", "option", "status"], default="menu")
    parser.add_argument("--app", default="SoundMaker")
    parser.add_argument("--option-key", default="fixed_dialogue_generation")
    parser.add_argument("--fast", action="store_true", help="Skip animation delays")
    args = parser.parse_args(argv)

    store = daemon.LocalSecurityLinuxStore(db_path=args.db)

    if args.mode == "status":
        print(json.dumps({"ok": True, "service": "Local_Security_Linux", "db": str(store.db_path)}, ensure_ascii=False))
        return 0

    if args.mode == "recovery":
        flow_recovery(store, fast=args.fast)
        return 0

    session = flow_login(store, fast=args.fast)
    if not session:
        print("プログラムを終了しました。")
        return 0

    uid = session["user_id"]
    token = session["session_token"]
    try:
        if args.mode == "setup":
            flow_initial_setup(store, uid, fast=args.fast)
        elif args.mode == "option":
            flow_protected_option(store, uid, args.app, args.option_key, fast=args.fast)
        elif args.mode == "paid":
            flow_paid_purchase(store, uid, fast=args.fast)
        else:
            while True:
                _banner(f"メインメニュー (UserID: {uid})")
                print("  [1] 初回セットアップ（パスワード・復元プロセス設定）")
                print("  [2] 有料機能の購入・登録確認")
                print("  [3] 保護オプション変更 (SoundMaker セリフ生成方法の固定)")
                print("  [4] 認証システムの削除要請 (Rreseter)")
                print("  [0] 仮想Linuxからログアウトして終了")
                sel = input("選択 > ").strip()
                if sel == "1":
                    flow_initial_setup(store, uid, fast=args.fast)
                elif sel == "2":
                    flow_paid_purchase(store, uid, fast=args.fast)
                elif sel == "3":
                    flow_protected_option(store, uid, args.app, args.option_key, fast=args.fast)
                elif sel == "4":
                    reason = input("削除要請理由 [user_requested_via_rreseter]: ").strip() or "user_requested_via_rreseter"
                    res = store.request_deletion(uid, reason)
                    print(f"[送信完了] 削除要請 #{res['request_id']} -> {res['recipient']}")
                elif sel == "0":
                    break
    finally:
        _pause_step("仮想Linuxからログアウトしています…", args.fast)
        store.logout(token)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
