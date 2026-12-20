# Toho-Studio v3.0.2 リリースノート ＆ アーキテクチャメモ (`Notes.md`)

- **バージョン**: `v3.0.2` (`Powerd By zuyasi & Nanndemoya`)
- **対象環境**: macOS 13+ (Apple Silicon / Intel Universal ビルド対応) + VirtualBuddy 仮想Mac / 仮想Linux 連携

---

## 主な変更点（v3.0.1 → v3.0.2）

1. **Keynote UI指示書（全24ファイル・861スライド）忠実準拠デザインシステム刷新 (`V3SharedUI.swift`)**:
   - 指示書統一カラーパレット（`V3KeynoteTheme`：スカイブルー `#A6D2F5`、プライマリブルー `#6C9BF2`、ペールブルー `#AEC8EC`、シアン `#2AA8FF`、オレンジ `#F58B3B`、ピンク `#F5A3C7`、ダークレッドアイコン `#8D1500`、ダークグレー帯 `#606060`、エディタ黒背景）を実装。
   - 共通コンポーネント `V3KeynoteButton`、`V3KeynoteSidebarButton`、`V3MiniAppTopBar`（仮想 `.html` パス・ロゴ・ブルーホーム）、`V3SoftwareHomeShell`（左右真っ黒縦長広告枠＋ダークグレー中央＋シアンボタン群）、`V3QuickToolbarBar`（8連ダークレッドアイコン）、`V3DirectoryFilePickerView`（3カラムファイル選択）を全面刷新。
2. **アプリトップ ＆ オンボーディング (`main.key` 準拠)**:
   - アプリトップ画面（Slide 118）をスカイブルー背景・白見出し・右上ダークレッド本アイコン・中段6内蔵ソフト横1列・下段10ミニソフト横1列・左下オレンジ終了＆右下ブルー仮想Linux接続フッターへ刷新。
   - 初回オンボーディング（Slide 10〜117）をスカイブルー背景・ブルー四角ボタン・ピンク同意チェックボックスへ刷新。
3. **6内蔵ソフト・10ミニソフト・PaidProgram 全21画面の指示書忠実化**:
   - 内蔵5ソフトのホーム画面を3カラム構成へ統一、素材スタジオを白左サイドバー＋ライトグレー検索バー＋真っ黒背景へ刷新（v3.0.1 外部フォルダ一括取り込み＆D&D機能を完全維持）。
   - Store / Browzer / PolicyChecker / Rreseter / Storage&PerformanceSaver / AquesTalk / Language&Area / SecurityTools / CloudAlignment / TohoAIStudio / Paid-Info / PaidApp の全画面を各 `.key` 指示書レイアウトへ統一。
4. **内蔵5ソフトのテンプレートUI統合 ＆ 画面右側固定表示の修正（`Viewer/*.key` 完全準拠）**:
   - **ムービーメーカー (`MovieMaker.key`)**: 既存 `MovieMakerView` 内部の左／右スロットおよび下部全幅タイムラインへテンプレートを統合。3カラム型（テンプレート 1・2 および縦長/正方形の 3・5・6・7）と 2カラム型（横長専用単一テンプレート 3・a〜g：左テンプレート＋右プレビュー）を指示書通りに構成し、外付け右側固定パネルを廃止。テンプレート 2 右スロットには既存シーンインスペクタを統合。
   - **キャラクターメーカー (`CharacterMaker.key`)**: `CharacterMakerView` 内部レイアウトへ統合。テンプレート 1（素材スタジオ＆詳細情報）を 3カラム、テンプレート 2〜7 を 2カラム（左テンプレート＋右画像プレビュー）へ刷新し、右側固定表示を解消。
   - **サウンドメーカー (`SoundMaker.key`)**: 右側固定パネルを撤去し、「左: テンプレート（既存 DAW インスペクタとセグメント切替統合）｜右: タイムライン｜下: 全幅『全機能一覧』バー」へ再構成。
   - **スライド＆シナリオメーカー (`Slides&ScenarioMaker.key`)**: 既存ノート欄を右側カラムから下部へ移設して二重右ペインを解消。テンプレート 1（スライド単独）、テンプレート 2（スライド一覧＋スライド＋下部ノート）、テンプレート 3〜11（下部ノート＋単一右テンプレート表示、縦長/正方形時は全幅下部ノート）を統合実装。
   - **ゲームメーカー (`GameMaker.key`)**: 横長・縦長ともに右側固定だったテンプレートペインを左側へ移動し、Keynote 準拠の下部 4 タブバー（ブロックとプログラム／素材スタジオ／任意広告／取扱説明書）および縦長右側下部 4 タブインスペクタへ統一。

---

## 主な変更点（v3.0.0 → v3.0.1）

1. **素材スタジオ 外部フォルダ一括取り込み機能 (`AssetStudioFolderImportService`)**:
   - 素材スタジオに「フォルダごと取り込む」ボタンおよび Finder からのドラッグ＆ドロップ取り込み機能を追加。
   - サブフォルダの階層構造を維持したまま `AssetStudio/Asset/` へコピーするモードと、フラット取り込みモードを切り替え可能。
   - 同名ファイル／フォルダ衝突時のポリシー（自動リネーム `name (2)`・上書き・スキップ）、`.DS_Store` / `__MACOSX` 等の隠しファイル除外、および保存先自身／親フォルダ取り込みによる無限再帰防止ガードを実装。
   - 素材一覧タブにトップレベルフォルダ絞り込みチップバー（右クリックで Finder 表示・フォルダごと削除）および各カードの相対フォルダパス表示を追加。
2. **共通インポート処理のフォルダ対応**:
   - `AppState.performImportMaterials()` も外部フォルダ選択・一括コピーに対応。

---

## 主な変更点（v2.9.5 → v3.0.0）

1. **完全モジュラー SwiftPM アーキテクチャ（21 ターゲット）**:
   - `Software/Package.swift` を中核に、`TohoCore`（共通エンジン 59 ファイル）、6 内蔵ソフトモジュール、2 PaidProgram モジュール、10 ミニソフトモジュール、`TohoStudio` 実行ターゲット、`TohoStudioTests` に再構築。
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
