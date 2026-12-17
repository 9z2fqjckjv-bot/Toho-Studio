# TohoStudio 独自ストレージクラウド サーバー

MacMini(2018) に Thunderbolt 3 ハブ経由で接続した増設外付け HDD / SSD を保存先として、
「1人の利用者（`personal`）」または「1組織全体の利用者（`organization`）」ごとに領域と容量上限を分けて提供するサーバーです。

## 構成
- `storage_server.py`: FastAPI サーバー（既定 `127.0.0.1:8099`）
- `storage_db.py`: テナント・ユーザー・セッション管理（SQLite WAL / PBKDF2-HMAC-SHA256 31万回）
- `storage_admin_cli.py`: 外付けHDD上のテナント作成・ユーザー登録 CLI

## MacMini(2018) でのセットアップ手順

1. 増設した外付け HDD/SSD を接続・フォーマット（例: `/Volumes/TohoStorageHDD` または `/mnt/toho-storage`）
2. 仮想環境を作成して依存パッケージを導入：
   ```bash
   python3 -m venv venv
   ./venv/bin/pip install -r requirements.txt
   ```
3. データベース初期化とテナント・ユーザー作成：
   ```bash
   export TOHO_STORAGE_ROOT=/Volumes/TohoStorageHDD
   ./venv/bin/python3 storage_admin_cli.py init
   ./venv/bin/python3 storage_admin_cli.py add-tenant --id org-example --name "〇〇制作会" --type organization --quota-gb 2000
   ./venv/bin/python3 storage_admin_cli.py add-user --tenant org-example --username tanaka --display-name "田中"
   ```
4. HTTPS で公開する（必須）：
   - `storage_server.py` 自体は `127.0.0.1:8099` で待ち受け、外部からは **Caddy** や **Cloudflare Tunnel** で TLS 終端して `https://storage.nanndemoya.net` 等から接続します（平文 `http://` の外部接続はアプリ側で拒否します）。
   - Google ID トークン連携を使う場合は環境変数 `TOHO_GOOGLE_CLIENT_IDS` に許可する OAuth クライアント ID をカンマ区切りで設定します。
