# Toho-Studio v3.2.3 リリースノート ＆ アーキテクチャメモ (`Notes.md`)

- **バージョン**: `v3.2.3` (`Powered By zuyasi & Nanndemoya`)
- **対象環境**: macOS 13+ (Apple Silicon / Intel Universal ビルド対応) + `Local_Security_Linux` / 仮想Linux 連携

---

## 主な変更点（v3.2.2 → v3.2.3）

1. **11番目の新規ミニソフト `Update`（更新）の本格実装 ＆ アプリ統合 (`Viewer/MiniApps/Update.key` v3.2.3・全29スライド完全準拠)**:
   - 新規 SwiftPM モジュール `UpdateModule`（`MiniApps/Update/Program/Swift/UpdateV3View.swift`）、サイレント自動復元ガード（`MiniApps/Update/Program/program_guard.py`）、および `Check` / `Resource` / `Update` の各 `entry.json` を追加。
   - **更新確認 (`Update/Check/`)**: GitHub Releases API との比較・手動確認（未更新時のみ「更新処理画面へ」「今すぐ更新」有効化）・自動確認設定（実行可/確認/起動/通知/無効/実行不可/権限エラー）。
   - **リソース (`Update/Resource/`)**: 最新リソース取得・バージョン情報/変更履歴・リソース確認（編集ファイル/素材/ブラウザデータ/東方恋愛シミュレーターのセーブデータ/ライセンス）・`~/Downloads` への未展開圧縮アーカイブダウンロード。
   - **更新処理 (`Update/Update/`)**: `Toho-Studio_v[Version]` への展開＆ビルド・自動実行設定・即時起動からの12段階更新引き継ぎセットアップフロー（終了 → 上書き → 新規起動 → 認証確認 → 整合性検証 → 動作テスト → 端末確認 → バックアップ復元 → 完了）。
   - アプリトップ画面（`V3AppTopScreenView`）・`V3AppDestination`・`RootViewV3`・`TohoStudioV3Paths` へ11番目のミニソフトとして統合。
2. **`Browzer` v3.2.3 大幅拡張 ＆ `東方Project-WordList`（iCloudノート）および同梱リソース整備 (`Viewer/MiniApps/Browzer.key` v3.2.3・全77スライド完全準拠)**:
   - 隠し機能 **タイピングトレーナー（`ltt.nanndemoya.net`）** を実装（実務データ入力 / 日本語文章タイピング / 英字・コード高速入力 / テンキー・数値・記号 / 弱点克服ドリル / 成績・弱点分析 / ローカル Ollama LLM 設定・接続テスト）。
   - 11種サイドパネル（タブ管理・隠し機能一覧・開発者・アクセシビリティ・クリップボード・プロファイル・ユーザー・キャッシュと履歴・見た目・検索エンジン・拡張機能）およびブラウジング／ショートカットモード切替を実装。
   - `New/Application/Software/AssetStudio/Other/Browser/Toho-Renai-Simulator/` 配下へ、iCloudノート「東方Project-WordList」（全37語）をそのまま収録した `WordList.md`、9手順の `Asset_Get.md`（素材一括取得プロンプト）、`Assets/{Character,Music/{BGM,SE},Picture}`・`Data` 空フォルダ、`Saves/sample_save.json`、`LLM_Memory/`、`First_Chat/`、`Programs/`、`credit/` および `Official/Movie/` 空フォルダを同梱。
   - `Documents/Helps/Guide/Browzer/ブラウザの便利機能ガイド.md`（`Cmd+U+G` 対応）を新規追加。
3. **仕様書同期・バージョン更新・v3.2.3 リリースパイプライン整備**:
   - `MaikingBook/main.md`（Viewer全25ファイル同期）・`取扱説明書.md`・`Notes.md`・`V3StudioCoordinator.appVersion`（`3.2.3`）を更新。
   - `Documents/v3.2.3_resource_page.html`、`Documents/README.md`、`scripts/build_and_install_v3.2.3.sh`、`install_v3.2.3.command`、`.github/workflows/build-macos-v3.2.3.yml` を追加。

---

## 主な変更点（v3.2.1 → v3.2.2）

1. **`MaikingBook` 仕様書およびドキュメントからの旧仮想Mac構成前提の完全撤廃**:
   - `New/Application/Documents/MaikingBook/main.md`・`guide.md`・`取扱説明書.md`・`Notes.md`・`open_network_settings.applescript` から旧仮想Mac構築前提の記述をすべて撤廃し、不要となった旧VMセットアップ用 `.command` スクリプトを削除。
   - `main.key`（ver3.2.2）準拠の「正規リリースダウンロード → 自動展開 → アプリ配置・起動 → `connect.command` 配置 → リソース認定 → アカウント認証」ダイレクトインストールフローへ刷新。
2. **`Viewer` フォルダ構成 ＆ 全24スライド（特に `main.key` ver3.2.2 / `MiniApps/Browzer.key` v3.2.2）への完全整合**:
   - `main.md` の `Viewer` 構成一覧を実際のフォルダ・全24ファイル（`Paid/Super_Bundle.key`, `Paid-Info.key`, `Ads.key`, `AseetsStudio.key`, `MiniApps/PolicyChecker.key`, `Rreseter.key` 等）および `TohoStudio認証システム/TohoStudio認証システム.md` と完全同期。
   - `MiniApps/Browzer.key`（v3.2.2・全74スライド）の大幅刷新内容（Chromium相当ブラウザ、`Browser://New`・`Browser://home`、隠し機能 `Browser://toho-dino` ＆ `trs.nanndemoya.net` 東方恋愛シミュレーター連携、設定5画面、11種サイドパネル、6カテゴリショートカット）を仕様書・取扱説明書へ反映。
3. **バージョン更新 ＆ v3.2.2 リリースパイプライン整備**:
   - `V3StudioCoordinator.appVersion` を `3.2.2` へ更新。
   - `Documents/v3.2.2_resource_page.html`、`Documents/README.md`、`scripts/build_and_install_v3.2.2.sh`、`install_v3.2.2.command`、`.github/workflows/build-macos-v3.2.2.yml` を追加。

---

## 主な変更点（v3.2.0 → v3.2.1）

1. **Linux認証システム（`Local_Security_Linux`）本格構築 ＆ UI指示書完全準拠**:
   - `New/Application/Software/Program/Python/linux_auth_daemon.py` を拡張し、8〜64文字半角英数字記号パスワードポリシー、20桁パスコード、セッション管理（ログイン／ログアウト）、SQLite自動マイグレーションを実装。
   - `main.key` Slides 115–125 準拠の5方式順序付きアカウント復旧（メールパスコード / SMSパスコード / 生年月日 / 秘密の質問 / ローカルパスキー）と開発者通知キュー（`makishi.shizuya.01@nanndemoya.net`）を搭載。
   - `Paid/*.key` 全6カテゴリーの購入・解約・ベースパック残高引き落とし台帳・スーパーバンドル一括有効化、`SoundMaker.key` 保護オプション変更、`main.key` AquesTalk 6ライブラリキー保管、`Rreseter.key` 認証システム削除要請を実装。
2. **Keynote準拠 Web UI ＆ 対話型CLI ＆ 公式ランチャー追加**:
   - `local_security_linux_web.html`（`http://127.0.0.1:8791/`）、`local_security_linux_cli.py`、実行ランチャー `Command/Local_Security_Linux` を追加。
3. **Swift アプリ連携ブリッジ (`LinuxAuthService.swift`) ＆ バージョン更新 (`V3ArchitectureModels.swift`)**:
   - `LinuxAuthService.swift` に `Local_Security_Linux` デーモンとのライブHTTPブリッジ（ヘルスチェック・ログイン/ログアウト・保護オプション・削除要請）を追加し、`V3StudioCoordinator.appVersion` を `3.2.1` へ更新。
4. **v3.2.1 リリースリソース ＆ CI検証ゲート拡充**:
   - `Documents/v3.2.1_resource_page.html`、`scripts/build_and_install_v3.2.1.sh`、`install_v3.2.1.command`、`.github/workflows/build-macos-v3.2.1.yml`、`Tests/test_local_security_linux.py` を追加。

---

## 主な変更点（v3.1.0 → v3.2.0）

1. **グローバル パネルカスタマイズ統一（全5メーカー自由リサイズ・非表示不可）**:
   - ムービーメーカー・サウンドメーカー・キャラクターメーカー・ゲームメーカー・スライド＆シナリオメーカーの全5メーカーへ `HSplitView` / `VSplitView` による自由リサイズ構成を統一展開し、パネル非表示トグルや固定上限幅キャップを廃止。
2. **ムービーメーカー (MovieMaker) UI仕様準拠 ＆ 再生体験強化 (`MovieMakerV3View.swift` / `MovieMakerCanvasView.swift` / `MoviePlaybackComponents.swift`)**:
   - テンプレート3の全画面プレビュー構成（横長・縦長・正方形で左＝任意広告・右＝動画プレビュー）を統一し、右クリックコンテキストメニュー・残り時間切替・カーソル自動非表示を実装。
   - 逆再生・倍速再生（2.0x以上ミュート表示）、選択中の素材情報・シーン情報・使用素材一覧・編集履歴／バックアップ一覧の詳細表示を拡充。
3. **サウンドメーカー (SoundMaker) 統合レイアウト ＆ 常時表示「全機能一覧」パネル (`SoundMakerV3View.swift` / `SoundMakerCanvasView.swift`)**:
   - 左ペインのテンプレート（全ライン見出し／素材スタジオ音声ワンクリック追加＆試聴／選択音声ファイル詳細）と右タイムラインのコンパクトトランスポートバーを整理。
   - 下部常時表示の「全機能一覧」パネルへ基本機能・DAW連携・AI生成・AquesTalk・楽譜採譜・書き出しを集約。
4. **キャラクターメーカー (CharacterMaker) 一本化プレビュー ＆ 比率切替 (`CharacterMakerV3View.swift` / `CharacterMakerCanvasView.swift`)**:
   - 分割キャンバス切替および下部横パネルを整理し、内蔵「東方キャラ立絵スタジオ」と静止画パーツ合成を一本化プレビュー領域へ統合。
   - 横長プレビュー比率（`6:4` そのまま / `16:9` 上下黒帯）切替、統合左テンプレートパネル（有料機能一覧・基本機能一覧・キャラ/PSD・レイヤー・変形・色彩）を実装。
5. **ゲームメーカー (GameMaker) 画面形式切替 ＆ 4分割サブパネル (`GameMakerV3View.swift`)**:
   - 画面形式（横長 `1-4` / 縦長・正方形 `a1-d4`）切替とリアルタイム比率連動プレビュー（`gamePreviewViewport`）を実装。
   - 右下に「選択中のシーン情報」「シーン一覧」「カテゴリ絞り込み付きオブジェクト一覧」「選択中のオブジェクト情報」の自由リサイズ可能な4サブパネルを統合。
6. **スライド＆シナリオメーカー (Slides&ScenarioMaker) 統合レイアウト ＆ スライド情報強化 (`SlidesScenarioMakerV3View.swift` / `SlideScenarioMakerCanvasView.swift`)**:
   - Keynote UI 仕様準拠の統合スプリットレイアウトへ刷新し、シナリオ分割・テンプレート5「スライド情報」インスペクター・使用素材一覧・カテゴリ別編集履歴パネルを追加。
7. **v3.2.0 リリースリソース ＆ ビルドパイプライン整備 (`.github/workflows/build-macos-v3.2.0.yml` / `scripts/build_and_install_v3.2.0.sh` / `install_v3.2.0.command` / `Documents/v3.2.0_resource_page.html`)**:
   - `V3StudioCoordinator.displayVersion` を `v3.2.0` へ更新し、Universal / Intel x86_64 厳格署名ビルド・検証ゲート・公式リソースページを整備（`swift test` 15/15 ＆ `test_v3_python_suite.py` 13/13 通過済み）。

---

## 主な変更点（v3.0.9 → v3.1.0）

1. **キャラクターメーカー「東方キャラ立絵スタジオ」ベース完全統合 (`PSDToolIntegration.swift` / `CharacterMakerCanvasView.swift` / `CharacterMakerV3View.swift`)**:
   - 外部 PSDTool 埋め込み前提の構成・文言を整理し、内蔵「東方キャラ立絵スタジオ（`web_psd` + `ag-psd` + `psd_studio_server.py`）」をキャラクターメーカーの標準・中核編集エンジンとして正式統合。
   - ローカル HTTP サーバー（`http://127.0.0.1:8088`）接続失敗時、v3 パス・バンドル内のオフライン版 `web_psd/index.html` へ自動フォールバックする経路を強化。
2. **PSD 選択時の自動モード切替 ＆ 読み込み待機キュー実装**:
   - `PSDToolService` に `@Published pendingPSDFilePath` / `currentPSDFilePath` / `isStudioModeRequested` を整備し、WebKit 未マウント時の PSD 読み込み要求が破棄される不具合を解消（`didFinish` 後に自動実行）。
   - `CharacterMakerView` / `CharacterMakerV3View` にモード自動切替と明示的な切替バー（`立絵スタジオ (PSD編集)` / `静止画キャンバス (パーツ合成)`）、および詳細情報パネルの PSD ステータス・キャンバス反映ボタンを追加。
3. **立絵スタジオサーバー v3 統一パス対応 ＆ `.tscm` プロジェクト保存・復元 (`CharacterStudioServerManager.swift` / `psd_studio_server.py` / `ProjectData.swift` / `AppState.swift`)**:
   - `resolveScriptPath()` が v3 の実パスおよび `.app/Contents/Resources/psd_studio_server.py` を優先解決し、環境変数 `TOHO_ASSET_DIR` / `TOHO_EXPORT_DIR` を受け渡すよう修正。
   - `psd_studio_server.py` から旧 `/Volumes/ZSSD/...` 固定パスを廃止し、v3 統一パスおよびバンドル内 `web_psd` フォールバック・安全な日本語パス配信に対応。
   - `CharacterModel` に後方互換の `psdFilePath: String?` を追加し、`pickProject` からの `.psd` 直接読込と `.tscm` 復元時の立絵スタジオ自動表示を実装。
4. **Swift 6.4 ビルドパイプライン ＆ v3.1.0 リソース整備 (`scripts/build_and_install_v3.1.0.sh` / `install_v3.1.0.command` / `Documents/v3.1.0_resource_page.html`)**:
   - `swift build -c release --arch ... --show-bin-path` によるバイナリ出力パス自動解決と `psd_studio_server.py` の `.app/Contents/Resources/` 自動同梱に対応。

---

## 主な変更点（v3.0.8 → v3.0.9）

1. **キャラクターメーカー Asset 選択の拡張子ルール整合性修正 (`PaidEntitlementEngine.swift`)**:
   - `characterExtensions` 全プランに `.jpeg` を追加。
   - 基本的な立ち絵制作（透過 PNG・PSDTool 連携 PSD）を無料版でも成立させる読み込み用許可リスト `characterImportExtensions`（無料版でも `.png` / `.psd` / `.jpg` / `.jpeg` / `.gdraw` 許可）を新設し、キャラメーカー Asset 選択画面へ適用。
2. **`V3DirectoryFilePickerView` の非同期スキャン・フォルダ絞り込み・ページング・拡張子ガイド対応 (`V3SharedUI.swift`)**:
   - 大量素材（15,000件以上）でも UI フリーズしないバックグラウンド非同期スキャン（`scanDirectorySync`）と読み込み中インジケーターを実装し、`Thumbs.db` / `__MACOSX` / `__pycache__` 等を自動除外。
   - トップレベルフォルダ絞り込みチップ、相対パス検索、200件単位のページング表示、および拡張子フィルタで除外された件数・内訳と PaidApp 解放導線の明示表示を追加。
3. **素材スタジオ実ファイル同期 ＆ ハードコードダミー素材の廃止 (`AppState.swift` / `AssetStudioV3View.swift`)**:
   - 起動時に固定表示されていたダミー素材4件（`博麗霊夢_立ち絵通常` 等）を廃止し、`AssetStudio/Asset` および `AssetStudio/AppsExport` の実ファイルを非同期同期する `scanMaterialsFromDirectories` / `syncMaterialsFromAssetStudio` を実装。
   - `AssetStudioV3View.rescanAll()` 実行時に `appState.syncMaterialsFromAssetStudio()` を呼び出し、インポート・削除結果を他メーカータブへリアルタイム同期。
4. **全5メーカー共通の組み込み素材スタジオパネル (`V3EmbeddedAssetStudioPanel`) ＆ キャラメーカーキャンバス接続**:
   - 検索欄・フォルダ絞り込みチップ・更新ボタン・200件ページング・選択コールバックを備えた `V3EmbeddedAssetStudioPanel` を新設し、キャラクターメーカー・ムービーメーカー・サウンドメーカー・スライド＆シナリオメーカー・ゲームメーカーの全5メーカーへ統一展開。
   - `CharacterMakerV3View` に `loadAssetIntoCanvas(path:)` を実装し、Asset 選択画面およびテンプレート1右上パネルから `.png` 等をキャンバスパーツへ追加、`.psd` を `PSDToolService` へ読み込みできるよう接続。
5. **ユニットテスト拡充 (`TohoStudioV3Tests.swift`)**:
   - `testCharacterImportExtensionsAndDirectoryPickerScan` および `testAppStateScanMaterialsFromActualDirectories` を追加（計14テスト構成）。

---

## 主な変更点（v3.0.7 → v3.0.8）

1. **macOS 画面上部メニューバーの完全統合（二重表示の解消）**:
   - 従来の `CommandMenu` 二重追加を廃止し、`CommandGroup`（`replacing: .appInfo` / `replacing: .appSettings` / `replacing: .newItem` / `after: .newItem` / `replacing: .undoRedo` / `after: .pasteboard` / `replacing: .toolbar` / `before: .windowList` / `replacing: .help`）で macOS 標準メニューへ統合。
   - 独自トップレベルメニューは `再生` のみとし、通常表示・フルスクリーン表示ともにトップレベルを **7項目＋Appleメニュー（計8）** に統一。
   - 非 `DocumentGroup` 環境で `CommandGroup(replacing: .saveItem)` が表示されない事象を `CommandGroup(after: .newItem)` へ修正し、保存・ファイル修復・整合性確認・ファイル情報の全項目を表示。
   - `再生` メニューの有効／無効をフォーカス中ウィンドウの状態（ムービーメーカー表示中のみ有効）へ連動。
2. **マルチタブ ＆ 独立ウィンドウ同時表示ワークスペース（`V3WorkspaceSession`）**:
   - 各ウィンドウが独立した `V3WorkspaceSession` を保持し、1つの内蔵ソフト／ミニソフト＝1タブとして複数ソフトを並列表示・切替可能に実装。
   - ワークスペースタブバー（左端アプリトップボタン、タブごとのアイコン・タイトル・`↗` 別ウィンドウ切り出しボタン・`×` 閉じるボタン・右クリックメニュー、右端 `+` 追加メニュー）を追加し、`ZStack` マウント保持によりタブ切替時も編集状態・スクロール位置を維持。
   - `WindowGroup(id: V3WindowID.moduleWorkspace, for: V3WindowLaunchRequest.self)` を追加し、アプリトップアイコンの `⌘` / `⌥` クリック・右クリックメニュー・メニューバー・タブ切り出し（`↗`）から複数ウィンドウ同時表示を実現。
   - タイトルバーおよびウインドウメニュー一覧へアクティブソフト名（`<ソフト名> — Toho-Studio v3.0.8`）を動的連動。
3. **複数ウィンドウ時のフォーカス連動・多重発火防止・macOS ネイティブタブ結合**:
   - `V3WindowKeyObserver` により前面ウィンドウのセッションを自動追跡し、非アクティブウィンドウでのシート重複表示やショートカット多重発火を防止。
   - `TohoStudioV3AppDelegate` にて `NSWindow.allowsAutomaticWindowTabbing = true` および全メインウィンドウ共通の `tabbingIdentifier = "TohoStudioV3Workspace"` / `tabbingMode = .preferred` を適用し、異なる `WindowGroup` 間のウィンドウでも「ウインドウ > すべてのウインドウを結合」を有効化。
4. **ユニットテスト ＆ 内蔵セルフテスト拡充**:
   - `TohoStudioV3Tests.swift` に `testWorkspaceSessionMultiTabAndPopOutWindowFlow()` を追加し、さらに `--test-v3-all` セルフテストへ `V3WorkspaceSession` のタブ追加・別ウィンドウ切り出しアサーションを追加（macOS 実機チェックリスト A/B/C 全項目合格）。

---

## 主な変更点（v3.0.6 → v3.0.7）

1. **サウンドメーカー「スライド＆シナリオメーカーから読み込み」機能の本実装（ダミーポップアップ解消）**:
   - `RootViewV3` のシステムモーダル処理にて `.batchVoiceGenerator` が未処理のままダミーポップアップへ落ちていた問題を修正し、実体の `BatchVoiceGenerationSheet` を直接表示するように改修。
   - `SoundMakerV3View` にスライド＆シナリオ選択画面（`.pickSlideScenario`）および読み込み中画面（`.loadingSlideScenario`）を追加し、**ホーム画面**・**セリフ参照画面（スライド＆シナリオメーカーカード）**・**エディタ右ペイン（全機能一覧）** の全 3 導線から `Slides&ScenarioMaker/Project` の台本を読み込めるように実装。
   - スライド＆シナリオメーカーで既に開いているデータがある場合は、選択画面上部のバーから「現在のスライドを読み込む」でワンクリック取り込みが可能。
2. **`.tsssm` 直接読み込み・macOS `.key` パッケージ検出・初期ディレクトリ最適化**:
   - `SlideRecognitionService.extractSlidesFromPath` の直接 JSON 読み込み対象に v3 標準拡張子 `.tsssm` を追加（`.tsssm` / `.tspm` / `.json` 対応）。
   - `V3DirectoryFilePickerView.scanDirectory` を改修し、macOS のパッケージディレクトリ形式の `.key` ファイルを単一ファイルとして一覧表示し、内部ファイル（`Index/Document.iwa` 等）が混入しないよう `skipDescendants()` を適用。
   - `BatchVoiceGenerationSheet` および `SoundMakerCanvasView` の外部ファイル選択パネル（`NSOpenPanel`）の初期ディレクトリを `Slides&ScenarioMaker/Project` に統一し、`.tsssm / .tspm / .key` 表記へ更新。
3. **macOS 実機検証で見つかった `BatchVoiceGenerationSheet` 固有不具合 2 件の修正**:
   - 左サイドバー（幅 360px）内のテンプレート／ソース `Picker` が固有幅で横幅超過して見切れ・重なりを起こすレイアウト崩れを修正（`.clipped()`・`.labelsHidden()`・`.frame(maxWidth: .infinity)`・幅明示）。
   - `.sheet` 内の `.onChange` トランザクション中から同期 `NSOpenPanel.runModal()` を呼ぶとパネルが開かず即キャンセル扱いになる AppKit 競合を解消し、`DispatchQueue.main.async` + `beginSheetModal(for:)` / `begin(completionHandler:)` による非同期表示へ移行。

---

## 主な変更点（v3.0.5 → v3.0.6）

1. **`Bundle.module` クラッシュ対策 ＆ シンボリックリンク依存の完全排除（`TohoCoreResources` 導入）**:
   - SwiftPM 自動生成の `Bundle.module` 直接参照（`.app/Contents/Resources/` 配置時に `fatalError` で即クラッシュする構造）を全廃し、安全なバンドル解決ヘルパー `TohoCoreResources` を導入（`Contents/Resources/TohoStudio_TohoCore.bundle` → ルート隣接 → 実行バイナリ隣接 → `Bundle.main` フォールバック）。
   - `.app` バンドル内にシンボリックリンクを一切必要としない設計へ統一し、`app_logo.png` / `keynote_extractor.py` の `Contents/Resources/` 直下への二重配置を廃止して `TohoStudio_TohoCore.bundle/Resources/` へ一本化。
2. **実行時・テスト時 `__pycache__` 生成による自己署名破壊の完全防止**:
   - アプリ内から `python3` を呼び出す全 5 箇所（`SlideRecognitionService`, `CharacterStudioServerManager`, `ResourceIntegrityProtectionService`, `GameMakerV3View`, `LanguageAreaV3View`）に `-B` 引数および `PYTHONDONTWRITEBYTECODE=1` 環境変数を適用。
   - `test_v3_python_suite.py` のコンパイル検証も一時ディレクトリ出力へ変更し、ビルド前の `Program/Swift/Resources/` に `__pycache__/*.pyc` が混入する根本原因を解消。
3. **ビルド＆厳格コード署名パイプライン刷新（`scripts/build_and_install_v3.0.6.sh`）**:
   - APFS 上の一時ステージング領域で `.app` をクリーン組み立て、`chmod 755` 実行権限付与、`plutil -lint` による `Info.plist` 確定・検証、不要ファイル（`__pycache__` / `*.pyc` / `.DS_Store` / `._*`）および拡張属性（`xattr -cr`）の完全除去を実施。
   - 内側バンドル → 外側 `.app` の順で署名し、`codesign -dvvv` で `Info.plist entries=` バインドを検証（`Info.plist=not bound` を完全防止）。Developer ID 署名（`--developer-id`）および公証・ステープル（`--notary-profile`）オプションにも対応。
   - FAT32/ExFAT 共有ドライブ（`/Volumes/ZSSD_SHERE` 等）でも権限・署名が壊れない読み取り専用 `.dmg`（UDZO）および UNIX 権限保持 `.zip`（`ditto` / `zip -ry`）を自動生成。
4. **macOS / Linux 両対応の自動検証ゲート導入（`scripts/verify_app_bundle.py` / `.sh`）**:
   - Python 3 標準ライブラリのみで、実行権限・シンボリックリンク・不要ファイル・`Info.plist`・`CodeResources` 全ファイル存在＆SHA-1/SHA-256 ハッシュ・Mach-O（`arm64`/`x86_64`）ロードコマンド・埋め込み `CodeDirectory` の Special Slot `-1`（`Info.plist`）＆`-3`（`CodeResources`）・`.zip` 権限＆再展開後検証・Swift ソース静的チェックを自動検証。
   - GitHub Actions にて macOS ビルド＆ネイティブ署名検証（`codesign --verify --deep --strict --verbose=4`）に加え、Linux ランナー上でのクロスプラットフォーム検証ゲートを通過した成果物のみを GitHub Release `v3.0.6` へ自動公開。

---

## 主な変更点（v3.0.4 → v3.0.5）

1. **P0 致命的バグ・セキュリティ・課金整合性の完全修正**:
   - **Linux認証ロックアウト解消 ＆ 認証強化**: 初期設定とログイン・復旧照合のハッシュ方式をソルト付き SHA-256（`LinuxAuthService.hashSecret`）へ統一。半角英数字記号 8〜64 文字検証、復旧パスコード／生年月日／秘密の質問の厳密照合、起動時パスワードロック（`requirePasswordOnAppLaunch`）を実装。
   - **GameMaker 書き出しクラッシュ修正**: `GameBlockItem` 配列をプリミティブ辞書へ正規化してから `JSONSerialization` へ渡すよう修正。
   - **オンボーディング認証・同意バイパス閉鎖**: Google／独自ドメイン OAuth 遷移、NanndemoyaCloud 未認証通過ブロック、ローカルアカウント 20 文字英数字検証、AquesTalk ライブラリ別ドラフト保持、利用規約 10 頁・プライバシー 6 頁本文＋端末確認同意チェックを追加。
   - **課金・残高・解約バグ修正**: 初期ベースパック残高を `¥0` 化、スーパーバンドルを Keynote 準拠 **8 種・最大 ¥118,000** に統一、`CloudAlignment` 独自ストレージ購入時の残高不足チェック、`PaidApp` スライド＆シナリオ選択時の `.adobe` ¥0 購入防止、`Rreseter` の個別選択解約（一括解約バグ解消）、`AdobePremierePro` / `AdobeAudition` 表記統一を実施。
2. **全画面コントラスト・UI 整合・内蔵 6 ソフト ＆ ミニソフト 10 種の全面改修**:
   - ライトモード文字消失（`PolicyChecker` 監査オーバーレイ、`SoundMaker` DAW バー、`CharacterMaker` ツールバー）および `skyBlue` / 濃グレー背景上の視認性を全画面で改善。
   - アプリトップのミニソフト並び順を Keynote 準拠（`AquesTalk` 10 番目末尾）へ統一、5 秒順次ショートカット監視・各種設定永続化・`AVKit` お試し広告再生・任意広告タイマーの表示中限定稼働を実装。
   - 内蔵 6 ソフト（`オブション` 誤字修正、再生バー・レガシーバー重複解消、`CharacterMaker` の `⌘+T` 競合解消、`GameMaker` 横長 4 ペイン同時表示、`AssetStudio` の `png/svg/aac`・有料拡張子ゲート・全 5 タブ検索）を修正。
   - ミニソフト 10 種（`Browzer` の `trs.nanndemoya.net/play` 無限ループ修正、`PolicyChecker` の特商表記／権利管理取り違え修正、`Storage&PerformanceSaver` / `Paid-Info` の実計測値化、`Language&Area` の 17 項目表現規制 UI、`TohoAIStudio` 子 View 遷移同期、`Store` フィルタ／ソート実装、`AquesTalk` / `Rreseter` のレスポンシブ化）を修正。
3. **ドキュメント ＆ iCloud Keynote UI 指示書の同期**:
   - `MaikingBook`（`main.md` / `guide.md` / `TohoStudio認証システム.md`）を `v3.0.5`・スーパーバンドル 8 種・ローカル認証仕様へ同期し、個人ローカルパスやタイポを除去。
   - iCloud 上の Keynote 指示書 18 ファイル（`AseetsStudio` → `AssetsStudio` 名称変更・MiniApps/Paid 全 17 ファイルの `v3.0.5` 化とタイポ修正）を反映。

---

## 主な変更点（v3.0.3 → v3.0.4）

1. **編集ファイルの保存・読込・複製・書き出しを `MaikingBook/main.md` 準拠（素材スタジオ一元管理）へ統一**:
   - 各内蔵ソフトの編集ファイル拡張子を `MaikingBook/main.md` 準拠（ムービーメーカー `.tsmm` / サウンドメーカー `.tssm` / キャラクターメーカー `.tscm` / ゲームメーカー `.tsgm` / スライド＆シナリオメーカー `.tsssm`）に統一。
   - Finder の保存ダイアログを介さず、アプリ内「ファイル保存」シート（`V3SaveProjectAsSheetView`）・クイックツールバーの保存ボタン・メニューバー（上書き保存 `cmd+f+s` / ファイル保存 `cmd+f+shift+s` / 複製 `cmd+f+c` / 自動保存トグル `cmd+e+a`）から直接「素材スタジオ＞編集ファイル（`<App>/Project/`）」へ保存・複製できるよう実装。
   - 上書き保存時に旧版を `Project/Old/` へ自動アーカイブする世代管理を実装。
   - ムービーメーカー（動画）、キャラクターメーカー（立ち絵画像）、サウンドメーカー（音声・五線譜PDF）の書き出し先をすべて「素材スタジオ（`AssetStudio/AppsExport/<App>`）」へ統一し、書き出し完了時に素材スタジオと自動同期。
2. **素材スタジオ「編集ファイル」タブの完全連動 ＆ 過去バージョン復元対応**:
   - フィルターチップを `tsmm / tssm / tscm / tsgm / tsssm`（旧 `.tsvm` / `.tspm` 互換）に更新し、保存時刻の変化に連動した自動再スキャンと更新日時降順ソートを実装。
   - 「過去バージョン (`Old`) を表示」トグルを追加し、`Project/Old` 内のアーカイブ履歴を一覧・読み込み可能に拡張。
   - 編集ファイル選択時に `AppState.loadProjectFile(at:for:)` で実データを復元し、対応する内蔵ソフト画面へそのまま遷移するよう改善。
3. **AquesTalk ライブラリ保存先カスタムパス設定 ＆ リアルタイム読み込み診断**:
   - AquesTalk ミニソフト（`AquesTalkV3View`）に「AquesTalk ライブラリ保存先パス設定」セクションを追加（フォルダ選択パネル・直接パス入力・適用＆再読込・デフォルト自動検出リセット対応）。
   - `AquesTalkBridge` にカスタムパスの正規化・永続化および `AquesTalk1` / `AqKanji2Koe`（`AquesTalk2KanjiKoe`）のネイティブ dylib 読み込み状態リアルタイム表示を実装し、ライセンスマネージャーと自動同期。
4. **単体テストの拡充 (`TohoStudioV3Tests.swift`)**:
   - `testMainMdEditFileExtensionsAndSaveToAssetStudioProjectDir()` を追加し、拡張子仕様・`Project/Old` への上書きアーカイブ・`AssetStudio/AppsExport/` への書き出しパス解決を自動検証。

---

## 主な変更点（v3.0.2 → v3.0.3）

1. **動的バージョン統一 ＆ 開発メモ・未置換プレースホルダーの完全除去**:
   - `Info.plist` の `CFBundleShortVersionString` からバージョンを動的取得する `V3StudioCoordinator.displayVersion` へ全画面・ウィンドウタイトル・モーダル・ヘッダーを統一（ハードコード `v3.0.0` を全廃）。
   - フッターの `Powerd By` タイポを `Powered By` へ修正し、`[Official-Date]`・`[Store-Date]`・`(SecurityTools.key Slide 2)` 等の未置換プレースホルダー／開発メモをUIから完全削除。
2. **全画面の文字コントラスト・視認性の完全保証**:
   - 白背景・薄灰背景・水色背景の上に白文字が配置されていた箇所（素材スタジオ左サイドバー、ストア `最新DB同期 (RAM)`、Browzerアドレスバー／検索欄、PolicyChecker、CloudAlignment、TohoAIStudio、PaidApp Linux認証フォーム、Paid-Info残高表示等）をすべて `.colorScheme(.light)`＋濃色テキスト＋高コントラスト背景へ修正。
3. **アプリトップ画面 ＆ 6内蔵ソフトの Keynote UI 置換・レイアウト崩れ解消**:
   - **アプリトップ (`main.key` Slide 103)**: 上段6ソフト並び順を `ムービー → キャラ → サウンド → ゲーム → スライド → 素材スタジオ` に統一、キャラクターメーカーを赤色シンボルアイコンに統一、左上非仕様ボタン群を削除（`初回ツアー` をメニューバーへ移動）。
   - **ムービーメーカー**: 圧縮拡張バッジ（`FCP Pro機能`・`Premiere Pro機能`・`リモート独自機能`）の縦潰れと過剰な3段バーを解消し、テンプレート1を Slide 9 準拠の4分割（左上プレビュー／左下タイムライン／右上素材スタジオ／右下選択中素材情報）へ変更。
   - **キャラクターメーカー**: ホーム画面タイトルを `キャラクターメーカーホーム画面` に修正、デフォルトを内蔵キャンバスプレビューに変更して起動直後のサーバー接続エラー全面表示を解消、テンプレート1を Slide 7 構成（左プレビュー／右上素材スタジオ／右下詳細情報）へ変更。
   - **ゲームメーカー**: 上部ツールバーの `画面向き`・`コードモード` の1文字幅縦潰れ・重なりを解消、横長シーン下部ペインの4列押し込みを4タブ切替へ変更。
   - **サウンドメーカー**: テンプレート1〜9（Slide 33〜42）準拠で右ペインに「全機能一覧（基本機能＋アプリ拡張＋ストア追加機能）」を配置し、上部DAWバーの右端見切れを解消。
   - **スライド＆シナリオメーカー / 素材スタジオ**: 上部バー整理、素材スタジオの二重検索バー統合・背景コントラスト緩和・拡張子フィルター整理を実施。
4. **10ミニソフト ＆ PaidProgram（PaidApp / Paid-Info）の仕様準拠**:
   - `PolicyChecker` の中央上部重複 `第1項〜第6項` ボタン削除、`SecurityTools` のクラウドサービス5種とローカル認証／公開DBの分離、`CloudAlignment` の Step1〜6→Finish 遷移分離、`PaidApp` の `接続中 → 読み込み中 → ログイン → 購入` フロー実装、`Paid-Info` のサイドバー下端見切れ解消を実施。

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
   - **Command (`.command`)**: 仮想Linux接続（`connect.command`）、ワンクリック起動、GitHub Releases 自動アップデート、デバッグ端末、リセット CLI。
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
