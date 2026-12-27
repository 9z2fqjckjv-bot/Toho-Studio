# Toho-Studio (東方スタジオ)

![Toho-Studio](https://img.shields.io/badge/Platform-macOS%2013%2B-blue.svg)
![Swift](https://img.shields.io/badge/Swift-6.0-orange.svg)
![Version](https://img.shields.io/badge/Version-v3.2.3-green.svg)
![License](https://img.shields.io/badge/License-Touhou%20Project%20Guideline-red.svg)

> **Powered By zuyasi & Nanndemoya**

Toho-Studio は、東方Projectの二次創作活動を総合的に支援するために開発された、macOS ネイティブの統合クリエイティブスイートです。  
動画編集、キャラクター立ち絵編集、AquesTalkによるゆっくり音声合成、スライド＆シナリオ制作、横長ワイド東方RPG制作、共通素材データベースを一元化しています。

---

## 🌟 6つの内蔵ソフト (Built-in Suites)

1. **ムービーメーカー (MovieMaker)** - *ベース: GoogleVids*
   - タイムライン上でのシーン編集、テロップ、スライド読み込み、YMMP4互換
   - プレビュー再生、全画面再生 (cmd+p+a)、倍速再生、デバッグ再生 (cmd+p+shift+d)
   - MP4, MOV, YMMP, GVID, FCPBUNDLE, PRPROJ 書き出し対応
   - FinalCutPro / Premiere Pro 非搭載機能アプリ拡張対応

2. **キャラクターメーカー (CharacterMaker)** - *ベース: Google図形描画*
   - 立ち絵のパーツ分割（顔、目、口、体、髪、装飾）と自由な組み立て
   - 表情差分切り替え（通常、笑顔、怒り、驚き、困惑）
   - PNG透過立ち絵、JPG、SVG、PSD、PXD、GDRAW 出力対応
   - Photoshop / Pixelmator Pro 非搭載機能アプリ拡張対応

3. **サウンドメーカー (SoundMaker)** - *AquesTalk ゆっくりボイス & BGM/SE ミキサー*
   - AquesTalk1 (ゆっくりボイス) & AqKanji2Koe 漢字記号変換エンジン直結
   - スライド＆シナリオのセリフ文から()書き表記（アニメーション・時間指定・演出）を完全除去したクリーンな音声一括生成・個別生成
   - 声種切替 (女声1/2/3, 男声1/2, ロボット, 中性, 児童)、発話速度・音量調整、高音質化・エコー処理
   - BGM / SE クリップのミキシング・音量バランス調整
   - WAV, MP3, M4A, AAC, AIFF, LOGICX, SESX 書き出し対応

4. **スライド＆シナリオメーカー (SlideScenarioMaker)** - *Googleスライド / Keynote 互換*
   - スライド編集と台本シナリオ（発表者ノート連動、セリフ文の後の()書きアニメーション表記UI自動除去・保持）
   - **高精度スライド認識プログラム (精度99%規格・Keynote不要オフライン対応)**: Keynoteスライドから背景・立ち絵・オブジェクト・元スライドのアニメーション＆ビルド順・実座標付きテロップを高精度に自動解析・紐付け
   - **リアルタイム アニメーション＆テロップ表示／再生**: Keynote未導入環境でもトランジション・バウンス・回転・フェード・スライド・ドロップ・タイプライター等をリアルタイム合成再生でき、右インスペクターでアニメーション＆ビルド順の詳細確認・追加・編集が可能
   - スライド3種分離（背景/立ち絵/テロップ）およびシナリオ文節分解

5. **ゲームメーカー (GameMaker)** - *横長ワイド東方RPG / ノベルゲーム制作*
   - スライド＋台本シナリオ＋AquesTalk音声を読み込み、横長ワイド画面の本格ゲームを構築
   - シナリオ上へのコマンド記述（選択肢、分岐、プレイヤーHP/所持金設定、マルチエンディング）
   - 全画面テストプレイ環境 (cmd+d+a) 搭載

6. **素材スタジオ (MaterialStudio)** - *基幹・中枢ストレージ*
   - 全内蔵ソフトの画像・音声・スライド・シナリオ・ゲームプロジェクトを一元管理
   - ローカル、Googleドライブ (`マイドライブ/Toho-Studio`)、NanndemoyaCloud 保存先切替
   - スライド抽出フィルター（立ち絵/アニメーション/トランジション/背景）
   - 単語フィルター（YouTube, ニコニコ動画, Steam, Roblox, Epic Games ポリシー照合＆安全な単語への置換）
   - AI高度検索・置換（プロンプトによる画像生成・音声合成・テキスト置換）
   - ローカル無償セキュリティ点検（ウイルス・マルウェア検知スキャナ）

---

## ⌨️ 独自メニューバー＆ショートカット一覧

| メニュー | ショートカット | 主な機能 |
|---|---|---|
| **Toho-Studio** | `cmd+t` | アプリ情報(`+i`), 設定画面(`+s`), ストア(`+shift+s`), 再起動(`+r`), 開発者(`+e`) |
| **ファイル** | `cmd+f` | 新規作成(`+n`), 読込(`+r`), 書出(`+e`), 複製(`+c`), 巻き戻し(`+b`), バックアップ(`+shift+b`), 上書保存(`+s`), 保存(`+shift+s`), 修復(`+shift+r`), 整合性確認(`+shift+c`), ファイル情報(`+i`) |
| **編集** | `cmd+e` | やり直す(`cmd+z`), 進める(`cmd+shift+z`), トリミング(`+t`), 分割(`+c`), インポート(`+i`), エクスポート(`+o`), 点検と修正(`+u`), 再生成(`+p`), 素材一覧(`+s`), 編集履歴(`+h`), 自動保存(`+a`) |
| **表示** | `cmd+d` | 全画面表示(`+a`), 進捗状況(`+s`), ログと実績(`+l`), バグレポート(`+b`), Finder表示(`+f`), 履歴一覧(`+m`), ステータス(`+shift+s`), スクショ(`+p`), デバック画面(`+shift+l`), 機能リスト(`+option+l`) |
| **再生** | `cmd+p` | 全画面再生(`+a`), ここから再生(`+n`), ループ(`+l`), 音量(`+u/d`), 最初から(`+s`), ここだけ(`+option+s`), 停止(`+space+s`), 巻き戻し(`+b`), 早送り(`+f`), デバック再生(`+shift+d`), レート(`+r`) |
| **ウィンドウ** | `cmd+w` | レイアウト(`+l`), コードモード(`cmd+c`), リセット(`+r`), 更新(`+shift+r`), 新規展開(`+n`) |
| **ヘルプ** | `cmd+h` | 取扱説明書(`+d`), ヘルプガイド(`+g`), Q&A(`+q`), クレジット(`+k`), 困ったときは(`+n`), ライセンス(`+l`), サポート依頼(`+s`) |

---

## 📦 公開リソース・インストール方法

### 統一配置先パス（ZSSD固定パス完全廃止）
- **標準の統一保存先**: `/Volumes/Data/TohoStudio`（プログラム・リソース・キャッシュ・生成音声・AI生成物・バックアップを一元管理）
- **保存先指定ポップアップ**: リソースのダウンロード／インストール時（`install_v3.2.3.command` / `scripts/build_and_install_v3.2.3.sh` / `install_v3.2.2.command` / `scripts/build_and_install_v3.2.2.sh` / `install_v3.2.1.command` / `scripts/build_and_install_v3.2.1.sh` / `install_v3.2.0.command` / `scripts/build_and_install_v3.2.0.sh` / `install_v3.1.0.command` / `scripts/build_and_install_v3.1.0.sh` / `install_v3.0.9.command` / `scripts/build_and_install_v3.0.9.sh` / `install_v3.0.5.command` / `install_v3.0.4.command` / `install_v3.0.3.command` / `install_v3.0.2.command` / `install_v3.0.1.command` / `install_v3.0.0.command` / `install_v2.9.5.command`）およびアプリ内ストアのダウンロード・初回起動時に保存先パスを指定できるポップアップが表示されます（設定画面「ストレージとパフォーマンス」からいつでも変更・散らばった既存データの自動集約が可能）。
- **v3.2.3 公式リソースページ（最新）**: [Documents/v3.2.3_resource_page.html](v3.2.3_resource_page.html) / [GitHub Release v3.2.3](https://github.com/9z2fqjckjv-bot/Toho-Studio/releases/tag/v3.2.3)
- **v3.2.2 公式リソースページ**: [Documents/v3.2.2_resource_page.html](v3.2.2_resource_page.html) / [GitHub Release v3.2.2](https://github.com/9z2fqjckjv-bot/Toho-Studio/releases/tag/v3.2.2)
- **v3.2.0 公式リソースページ**: [Documents/v3.2.0_resource_page.html](v3.2.0_resource_page.html) / [GitHub Release v3.2.0](https://github.com/9z2fqjckjv-bot/Toho-Studio/releases/tag/v3.2.0)
- **v3.1.0 公式リソースページ**: [Documents/v3.1.0_resource_page.html](v3.1.0_resource_page.html) / [GitHub Release v3.1.0](https://github.com/9z2fqjckjv-bot/Toho-Studio/releases/tag/v3.1.0)
- **v3.0.9 公式リソースページ**: [Documents/v3.0.9_resource_page.html](v3.0.9_resource_page.html) / [GitHub Release v3.0.9](https://github.com/9z2fqjckjv-bot/Toho-Studio/releases/tag/v3.0.9)
- **v3.0.5 公式リソースページ**: [Documents/v3.0.5_resource_page.html](v3.0.5_resource_page.html) / [GitHub Release v3.0.5](https://github.com/9z2fqjckjv-bot/Toho-Studio/releases/tag/v3.0.5)
- **v3.0.4 公式リソースページ**: [Documents/v3.0.4_resource_page.html](v3.0.4_resource_page.html) / [GitHub Release v3.0.4](https://github.com/9z2fqjckjv-bot/Toho-Studio/releases/tag/v3.0.4)
- **v3.0.3 公式リソースページ**: [Documents/v3.0.3_resource_page.html](v3.0.3_resource_page.html) / [GitHub Release v3.0.3](https://github.com/9z2fqjckjv-bot/Toho-Studio/releases/tag/v3.0.3)
- **v3.0.2 公式リソースページ**: [Documents/v3.0.2_resource_page.html](v3.0.2_resource_page.html) / [GitHub Release v3.0.2](https://github.com/9z2fqjckjv-bot/Toho-Studio/releases/tag/v3.0.2)
- **v3.0.1 公式リソースページ**: [Documents/v3.0.1_resource_page.html](v3.0.1_resource_page.html) / [GitHub Release v3.0.1](https://github.com/9z2fqjckjv-bot/Toho-Studio/releases/tag/v3.0.1)
- **v3.0.0 公式リソースページ**: [Documents/v3.0.0_resource_page.html](v3.0.0_resource_page.html) / [GitHub Release v3.0.0](https://github.com/9z2fqjckjv-bot/Toho-Studio/releases/tag/v3.0.0)
- **v2.9.5 公式リソースページ**: [Documents/v2.9.5_resource_page.html](v2.9.5_resource_page.html) / [GitHub Release v2.9.5](https://github.com/9z2fqjckjv-bot/Toho-Studio/releases/tag/v2.9.5)

### 構成
- `New/Application/Toho-Studio.app`: Toho-Studio v3.2.3 macOS ネイティブアプリケーション（**Universal Binary: Apple Silicon `arm64` + Intel Mac `x86_64` 両対応**）
- `New/Application/Toho-Studio-Intel.app`: Toho-Studio v3.2.3 **Intel Mac (`x86_64`) 専用** macOS ネイティブアプリケーション
- `New/Application/Software/`: Toho-Studio v3.2.3 モジュラー Swift Package ソースコード一式（22 ターゲット・新規 `Update` ミニソフト・Browzer v3.2.3・東方Project-WordList同梱・`Local_Security_Linux` 認証システム完全統合・Viewer全25スライド準拠・v3 統一パス対応版）
- `New/Application/Documents/`: Toho-Studio v3.2.3 取扱説明書・ヘルプ・Q&A・`MaikingBook`（Viewer全25スライド準拠）・リリースノート（`Notes.md`）
- `scripts/build_and_install_v3.2.3.sh` / `install_v3.2.3.command`: v3.2.3 Swift 6.4 対応 ビルド・パッケージング・統一インストーラー（ユーザーデータ保護対応）
- `Documents/v3.2.3_resource_page.html`: Toho-Studio v3.2.3 リソースページ（ダウンロードリンク・導入コマンド・v3.2.3 変更サマリー）
- `DMG&ZIP/v3.2.3.dmg` / `v3.2.3.zip`: GitHub リリース公開用 macOS インストーラー＆アーカイブ（v3.2.3 **Universal Binary** 版）
- `DMG&ZIP/v3.2.3-intel.dmg` / `v3.2.3-intel.zip`: **Intel Mac (`x86_64`) 専用** macOS インストーラー＆アーカイブ（v3.2.3）
- `DMG&ZIP/v3.2.0.dmg` / `v3.2.0.zip` / `v3.2.0-intel.dmg` / `v3.2.0-intel.zip`: v3.2.0 配布アーカイブ（Universal / Intel）
- `DMG&ZIP/v3.1.0.dmg` / `v3.1.0.zip` / `v3.1.0-intel.dmg` / `v3.1.0-intel.zip`: v3.1.0 配布アーカイブ（Universal / Intel）
- `DMG&ZIP/v3.0.9.dmg` / `v3.0.9.zip` / `v3.0.9-intel.dmg` / `v3.0.9-intel.zip`: v3.0.9 配布アーカイブ（Universal / Intel）
- `DMG&ZIP/v3.0.5.dmg` / `v3.0.5.zip` / `v3.0.5-intel.dmg` / `v3.0.5-intel.zip`: v3.0.5 配布アーカイブ（Universal / Intel）
- `DMG&ZIP/v3.0.4.dmg` / `v3.0.4.zip` / `v3.0.4-intel.dmg` / `v3.0.4-intel.zip`: v3.0.4 配布アーカイブ（Universal / Intel）
- `DMG&ZIP/v3.0.3.dmg` / `v3.0.3.zip` / `v3.0.3-intel.dmg` / `v3.0.3-intel.zip`: v3.0.3 配布アーカイブ（Universal / Intel）
- `DMG&ZIP/v3.0.2.dmg` / `v3.0.2.zip` / `v3.0.2-intel.dmg` / `v3.0.2-intel.zip`: v3.0.2 配布アーカイブ（Universal / Intel）
- `DMG&ZIP/v3.0.1.dmg` / `v3.0.1.zip` / `v3.0.1-intel.dmg` / `v3.0.1-intel.zip`: v3.0.1 配布アーカイブ（Universal / Intel）
- `DMG&ZIP/v3.0.0.dmg` / `v3.0.0.zip` / `v3.0.0-intel.dmg` / `v3.0.0-intel.zip`: v3.0.0 配布アーカイブ（Universal / Intel）
- `Application/Toho-Studio.app`: macOS ネイティブアプリケーション（v2.9.5 **Universal Binary: Apple Silicon `arm64` + Intel Mac `x86_64` 両対応**）
- `Application/Toho-Studio-Intel.app`: **Intel Mac (`x86_64`) 専用** macOS ネイティブアプリケーション（v2.9.5）
- `Application/TohoStudio/`: Swift Package ソースコード一式（v2.9.5）
- `Application/AquesTalk/`: AquesTalk 音声ライブラリおよび辞書
- `scripts/build_and_install_v2.9.5.sh` / `install_v2.9.5.command`: macOS向け v2.9.5 保存先指定ポップアップ付きインストーラー＆自動ビルドツール（`x86_64` / `arm64` / `universal` 対応・散在データ自動集約・標準配置先 `/Volumes/Data/TohoStudio`）
- `Documents/v2.9.5_resource_page.html`: Toho-Studio v2.9.5 リソースページ（ダウンロードリンク・導入コマンド・統一ディレクトリ仕様）
- `DMG&ZIP/v2.9.5-intel.dmg`: **Intel Mac (`x86_64`) 専用** macOS インストーラーイメージ（v2.9.5）
- `DMG&ZIP/v2.9.5-intel.zip`: **Intel Mac (`x86_64`) 専用** アーカイブ（v2.9.5 サニタイズ済み）
- `DMG&ZIP/v2.9.5.dmg`: GitHub リリース公開用 macOS インストーラーイメージ（v2.9.5 **Universal Binary** 版：元スライドのアニメーション＆テロップ完全読み込み・リアルタイム再生、Keynote非搭載オフラインスライド描画、`/Volumes/Data/TohoStudio` 統一配置＆保存先指定ポップアップ、Intel Mac / Apple Silicon 両対応完全版）
- `DMG&ZIP/v2.9.5.zip`: GitHub リリース公開用アーカイブ（v2.9.5 **Universal Binary**・AquesTalkライセンスキーを除去したサニタイズ済み完全版）
- `DMG&ZIP/v2.9.4-intel.dmg` / `v2.9.4-intel.zip` / `v2.9.4.dmg` / `v2.9.4.zip`: v2.9.4 配布アーカイブ（`/Volumes/Data/TohoStudio` 統一配置・保存先ポップアップ・Keynote非搭載オフライン対応・Intel/Universal 初回版）
- `DMG&ZIP/v2.9.3.dmg`: GitHub リリース公開用 macOS インストーラーイメージ（v2.9.3 アップデート版：アプリ起動バイナリ修復・ATSローカル通信対応、TohoAIStudio V3.0 パブリックゲートウェイ＆新料金プラン移行対応、外部API設定・選択モデルの永続化＆定額枠消費分離、仮想LinuxリアルタイムCPU/メモリ監視強化完全版）
- `DMG&ZIP/v2.9.3.zip`: GitHub リリース公開用アーカイブ（AquesTalkライセンスキーを除去したサニタイズ済み完全版）
- `DMG&ZIP/v2.9.2.dmg`: GitHub リリース公開用 macOS インストーラーイメージ（v2.9.2 アップデート版：新公式ロゴ・AppIcon.icns全面適用、CharacterStudio高度色調補正＆ネイティブ合成同期、Keynote元画像ファイル名抽出・話者解析最適化、サウンドメーカー音声タイミング解決・プロジェクト同期強化完全版）
- `DMG&ZIP/v2.9.2.zip`: GitHub リリース公開用アーカイブ（AquesTalkライセンスキーを除去したサニタイズ済み完全版）
- `DMG&ZIP/v2.9.1.dmg`: GitHub リリース公開用 macOS インストーラーイメージ（v2.9.1 アップデート版：東方キャラ立絵スタジオのキャンバス枠およびビューポート表示フィット・画面枠はみ出し防止機能強化、先代の巫女の音声テンプレート＆ボイス自動割当対応版）
- `DMG&ZIP/v2.9.1.zip`: GitHub リリース公開用アーカイブ（AquesTalkライセンスキーを除去したサニタイズ済み完全版）
- `DMG&ZIP/v2.8.0.dmg`: GitHub リリース公開用 macOS インストーラーイメージ（v2.8.0 アップデート版：CharacterStudio連携・Webフロントエンド統合、ローカルPSD直接読み込み＆UI自動非表示、キャラクターメーカーレスポンシブ改善、最大音量200%拡張完全版）
- `DMG&ZIP/v2.8.0.zip`: GitHub リリース公開用アーカイブ（AquesTalkライセンスキーを除去したサニタイズ済み完全版）
- `DMG&ZIP/v2.7.0.dmg`: GitHub リリース公開用 macOS インストーラーイメージ（v2.7.0 アップデート版：デュオ音声合成・ユニゾン音声対応、オーディオトリミングとダイナミックシーン同期、スライド認識精度向上、Xserver VPS LLM連携完全版）
- `DMG&ZIP/v2.7.0.zip`: GitHub リリース公開用アーカイブ（AquesTalkライセンスキーを除去したサニタイズ済み完全版）
- `DMG&ZIP/v2.6.0.dmg`: GitHub リリース公開用 macOS インストーラーイメージ（v2.6.0 アップデート版：音声エフェクト処理強化、スライド認識・サウンドメーカー連携、最新機能反映完全版）
- `DMG&ZIP/v2.6.0.zip`: GitHub リリース公開用アーカイブ（AquesTalkライセンスキーを除去したサニタイズ済み完全版）
- `DMG&ZIP/v2.5.0.dmg`: GitHub リリース公開用 macOS インストーラーイメージ（v2.5.0 アップデート版：全変更・修正の反映、有料機能・クラウド・アカウント機能の適切な制限画面表示）
- `DMG&ZIP/v2.5.0.zip`: GitHub リリース公開用アーカイブ（AquesTalkライセンスキーを除去したサニタイズ済み完全版）
- `DMG&ZIP/v2.0.0.dmg`: GitHub リリース公開用 macOS インストーラーイメージ（v2.0.0 メジャーアップデート版：NanndemoyaCloud連携、Google認証、有料機能整合性保護、スライド動画高度抽出、UI視認性向上）
- `DMG&ZIP/v2.0.0.zip`: GitHub リリース公開用アーカイブ（AquesTalkライセンスキーを除去したサニタイズ済み完全版）
- `DMG&ZIP/v1.0.92.dmg`: GitHub リリース公開用 macOS インストーラーイメージ（スライド内の複数キャラクター同時抽出および複数アニメーション・ビルド順完全抽出対応版）
- `DMG&ZIP/v1.0.92.zip`: GitHub リリース公開用アーカイブ（AquesTalkライセンスキーを除去したサニタイズ済み完全版）
- `v1.0.91.dmg`: GitHub リリース公開用 macOS インストーラーイメージ（サウンドメーカーデータ保存・読み込み完全対応、アニメーション時間表記とシーン表示時間連動、上部シーンクリック時スクロール不具合修正完全版）
- `v1.0.91.zip`: GitHub リリース公開用アーカイブ（AquesTalkライセンスキーを除去したサニタイズ済み完全版）
- `v1.0.9.dmg`: GitHub リリース公開用 macOS インストーラーイメージ（スライド＆シナリオメーカーファイルのムービー・サウンド・ゲームメーカーへのシームレス直接インポート対応完全版）
- `v1.0.9.zip`: GitHub リリース公開用アーカイブ（AquesTalkライセンスキーを除去したサニタイズ済み完全版）
- `v1.0.8.dmg`: アニメーション動画の黒画面表示不具合解消・最初から再生対応、ノートのセリフとテロップの完全分離抽出完全版 (v1.0.8)
- `v1.0.8.zip`: 前バージョン アーカイブ (v1.0.8)
- `v1.0.7.dmg`: アニメーション付きスライドの自動動画記録＆確認プレーヤー、ノートの話者識別カッコ書きUI非表示対応版 (v1.0.7)
- `v1.0.7.zip`: 前バージョン アーカイブ (v1.0.7)
- `v1.0.6.dmg`: スライド画面原画レンダリング＆読み込み・認識統合版 (v1.0.6)
- `v1.0.6.zip`: 前バージョン アーカイブ (v1.0.6)
- `v1.0.5.dmg`: Keynoteネイティブ直接解析・GUI自動操作フリーズ解消版 (v1.0.5)
- `v1.0.5.zip`: 前バージョン アーカイブ (v1.0.5)
- `v1.0.4.dmg`: 前バージョン インストーラー (v1.0.4)
- `v1.0.3.dmg`: スライド認識デッドロック解消版 (v1.0.3)
- `v1.0.2.dmg`: 大容量スライド対応・スリープ防止対応版 (v1.0.2)
- `v1.0.1.dmg`: 前回リリース インストーラー (v1.0.1)
- `v1.0.0.zip`: 初回リリースアーカイブ (v1.0.0)

### 起動方法
1. `Application/Toho-Studio.app` をダブルクリックして起動します。
2. 初回起動時はアプリケーションツアーと規約同意・アカウント設定ウィザードが表示されます。
3. AquesTalkの商用ライセンスキーをお持ちの場合は、設定画面の「ライセンスと認証設定」よりご自身のキーを入力してご利用ください（未設定時はデモ・フォールバックモードで安全に動作します）。

---

## 📜 クレジット & ガイドライン
- **制作・開発**: zuyasi (Toho-Studio Project)
- **クラウド基盤・有料機能提供**: 何でも屋 (Nanndemoya)
- **音声合成技術**: 株式会社アクエスト (AquesTalk)
- **東方Project 原作**: 上海アリス幻樂団 (ZUN様)
- 本ソフトウェアは「東方Project 二次創作ガイドライン」を遵守して制作されています。
