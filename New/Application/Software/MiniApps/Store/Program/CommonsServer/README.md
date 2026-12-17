# TohoStudio Open Commons 専用DBサーバー ＆ 運営管理コンソール

外部クラウドストレージや自宅ルーターの直接ポート開放を行わず、**GCP VM（`tohostudio-linux` / `studio.nanndemoya.net`）を HTTPS リバースプロキシ兼 WireGuard エンドポイント**として介し、`MacMini`（Debian Linux / `10.200.0.2`）上の TohoStudio 公開作品オープンデータベースおよびローカル LLM Gateway を安全に公開・運営する専用ソフトウェア一式です。

## 構成ファイル
- `commons_server.py`: 利用者向け公開APIサーバー（ポート `8097`）
  - `/api/v1/commons/*`: 設定画面専用のクラウド完結・閲覧専用検索API（DL/UL非搭載）
  - `/api/v1/store/*`: ストア起動ごとの `Ed25519` 電子署名付きスナップショット／差分同期、ワンタイム認可DL、隔離検疫チャンクUL
- `console_server.py`: 「何でも屋」専用・運営管理コンソール（`127.0.0.1:8098` ループバック限定・外部非公開）
- `quarantine_pipeline.py`: 4段階自動検疫（マジックバイト偽装検査・ZIPボム防止・`ClamAV`・ローカル `Qwen` ガイドライン一次審査）
- `network_guard.py`: 自宅デュアル回線（`/run/wan-failover.json`：光＋Wi-Fi中継機 ⇄ Rakuten Pocket Wi-Fi）連動QoS制御 ＆ 光ルーター（`192.168.3.1`）ポート開放・UPnP・NordVPN診断
- `commons_db.py`: SQLite WAL+FTS5（2GB mmap RAM常駐）エンジン・`Ed25519` 署名・`SHA-256` CAS重複排除・ハッシュチェーン監査ログ
- `schema_pgroonga.sql`: 64GB Mac mini 本番移行用の `PostgreSQL 17 + PGroonga` スキーマ定義
- `setup_network_and_storage.sh`: GCP VM 向け WireGuard クライアント接続（`10.200.0.2/24` ⇄ `104.197.53.125:51820`）、24TB CMR HDDのLVM区画＆Time Machine 4TB上限構築スクリプト（従来の自宅直接公開用 Caddy / PBR オプションも保持）
- `deploy_commons_macmini.sh`: `MacMini` 自動デプロイ＆systemd常駐化スクリプト

## デプロイと運営管理コンソールへの接続手順

```bash
# 1. MacMini へデプロイ・常駐起動
./deploy_commons_macmini.sh macmini

# 2. GCP VM (tohostudio-linux) から発行済みの WireGuard 設定を取得し、自宅側へ適用（ポート開放不要）
gcloud compute scp tohostudio-linux:/etc/wireguard/client_macmini.conf /tmp/client_macmini.conf --zone=us-central1-a
scp /tmp/client_macmini.conf macmini:/tmp/client_macmini.conf && rm -f /tmp/client_macmini.conf
ssh macmini 'sudo bash /opt/tohostudio-commons/setup_network_and_storage.sh --setup-wireguard-client /tmp/client_macmini.conf && rm -f /tmp/client_macmini.conf'

# 3. MacBookNeo から非公開・運営管理コンソールへSSHトンネル接続
ssh -L 18098:127.0.0.1:8098 macmini
# 手元のブラウザで http://127.0.0.1:18098 を開く

# 4. CLIから光ルーター(192.168.3.1)のポート開放・UPnP診断を実行する場合
ssh macmini '/opt/tohostudio-commons/venv/bin/python3 /opt/tohostudio-commons/commons_admin_cli.py diag-router'
```
