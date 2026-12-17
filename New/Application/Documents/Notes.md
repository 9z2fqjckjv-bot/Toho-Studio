# Toho-Studio v3.0.0 リリースノート ＆ アーキテクチャメモ (`Notes.md`)

- **バージョン**: `v3.0.0` (`Powerd By zuyasi & Nanndemoya`)
- **対象環境**: macOS 13+ (Apple Silicon / Intel Universal ビルド対応) + VirtualBuddy 仮想Mac / 仮想Linux 連携

---

## 主な変更点（v2.9.5 → v3.0.0）

1. **完全モジュラー SwiftPM アーキテクチャ（21 ターゲット）**:
   - `Software/Package.swift` を中核に、`TohoCore`（共通エンジン 58 ファイル）、6 内蔵ソフトモジュール、2 PaidProgram モジュール、10 ミニソフトモジュール、`TohoStudio` 実行ターゲット、`TohoStudioTests` に再構築。
2. **リソース分離（`Software/` と `Documents/`）**:
   - 実行プログラム・プロジェクト・素材は `New/Application/Software/`、取扱説明書・ヘルプ・ガイド文書は `New/Application/Documents/` へ厳密に分離。
   - 各内蔵ソフトおよびミニソフトのコードは各自の `Program` または `Programs` ディレクトリに集約し、外部の機能項目フォルダには親 `Program(s)` を参照する `entry.json` を配置。
3. **サイレント自動復元ダミーガードへの刷新**:
   - v2.9.5 のブロッキング改ざん警告ポップアップを廃止し、全 19 箇所の `Program(s)` ルートに `program_guard.py` を配置。
   - 非開発者の誤改変をバックグラウンドで自動復元しつつ、日次実行・呼出履歴を JSONL テレメトリとして記録（通知先: `makishi.shizuya.01@nanndemoya.net`）。
4. **多言語ツールチェーン統合**:
   - **Swift**: GUI・コアエンジン・メディア/音声/スライド処理。
   - **Python**: `program_integrity_guard.py`、`linux_auth_daemon.py`、`keynote_iwa_extractor.py`、`ad_video_cutter.py`、`asset_indexer.py`、`gamemaker_exporter.py`、`paid_manager.py`、`proofreading_sync.py`、TohoAIStudio サーバ＆5 プロバイダ Protocol クライアント。
   - **Command (`.command`)**: VirtualBuddy 自動構成、仮想Linux接続（`connect.command`）、ワンクリック起動、GitHub Releases 自動アップデート、デバッグ端末、リセット CLI。
   - **gcloud**: IAP SSH 接続、日次テレメトリ転送、4 サービス統合トンネル。
   - **AppleScript**: Keynote GUI スライド PNG/ノート抽出、macOS ネットワーク設定起動。
5. **新機能・UI 仕様準拠**:
   - `TohoStudio認証システム`（`WKScriptMessageHandler` `accountHandler`、5 ドメイン `nanndemoya.{online,net,site,jp,org}`）。
   - 7 メニューバー ＆ 5秒待機連続ショートカット（`cmd+[t,f,e,d,p,w,h]+...`）、`cmd+m` カスタマイズ、`cmd+c` リアルタイムコードモード。
   - 4 種広告枠・お試し広告・任意広告リワード・PaidProgram（ベースパック 4 ステップ決済・スーパーバンドル段階有効化・Paid-Info）。

---

## ユーザーデータ保護ルール（GitHub 除外対象）

以下のディレクトリは各ユーザーのローカル制作物・認証情報のため、`RepositoryData/.gitignore` および `auto_update.command` で完全に除外・保護されます。
- `Software/*/Project/**`
- `Software/AssetStudio/Asset/**`, `Software/AssetStudio/AppsExport/**`
- `Software/MiniApps/TohoAIStudio/{Chats,Memory,Library}/**`
- `Software/MiniApps/Store/Asset/**`
- `Documents/参考資料/**`, `*.key`, 認証シークレット（`client_secret*.json`, `*.pem`）
