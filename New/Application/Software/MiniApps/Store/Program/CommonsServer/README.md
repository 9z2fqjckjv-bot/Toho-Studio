# TohoStudio Open Commons 専用DBサーバー ＆ 運営管理コンソール

外部クラウドサービスを一切介さず、`MacMini`（Debian Linux）単体で TohoStudio の公開作品オープンデータベース（`https://db.nanndemoya.net`）を公開・検疫・運営する専用ソフトウェア一式です。

## 構成ファイル
- `commons_server.py`: 利用者向け公開APIサーバー（ポート `8097`）
  - `/api/v1/commons/*`: 設定画面専用のクラウド完結・閲覧専用検索API（DL/UL非搭載）
  - `/api/v1/store/*`: ストア起動ごとの `Ed25519` 電子署名付きスナップショット／差分同期、ワンタイム認可DL、隔離検疫チャンクUL
- `console_server.py`: 「何でも屋」専用・運営管理コンソール（`127.0.0.1:8098` ループバック限定・外部非公開）
- `quarantine_pipeline.py`: 4段階自動検疫（マジックバイト偽装検査・ZIPボム防止・`ClamAV`・ローカル `Qwen` ガイドライン一次審査）
- `network_guard.py`: 自宅デュアル回線（`/run/wan-failover.json`：光＋Wi-Fi中継機 ⇄ Rakuten Pocket Wi-Fi）連動QoS制御 ＆ 光ルーター（`192.168.3.1`）ポート開放・UPnP・NordVPN診断
- `commons_db.py`: SQLite WAL+FTS5（2GB mmap RAM常駐）エンジン・`Ed25519` 署名・`SHA-256` CAS重複排除・ハッシュチェーン監査ログ
- `schema_pgroonga.sql`: 64GB Mac mini 本番移行用の `PostgreSQL 17 + PGroonga` スキーマ定義
- `setup_network_and_storage.sh`: NordVPN着信返送ルーティング（`fwmark 0x443`）、Caddy自動SSL、24TB CMR HDDのLVM区画＆Time Machine 4TB上限構築スクリプト
- `deploy_commons_macmini.sh`: `MacMini` 自動デプロイ＆systemd常駐化スクリプト

## デプロイと運営管理コンソールへの接続手順

```bash
# 1. MacMini へデプロイ・常駐起動
./deploy_commons_macmini.sh macmini

# 2. MacBookNeo から非公開・運営管理コンソールへSSHトンネル接続
ssh -L 18098:127.0.0.1:8098 macmini
# 手元のブラウザで http://127.0.0.1:18098 を開く

# 3. CLIから光ルーター(192.168.3.1)のポート開放・UPnP診断を実行する場合
ssh macmini '/opt/tohostudio-commons/venv/bin/python3 /opt/tohostudio-commons/commons_admin_cli.py diag-router'
```
