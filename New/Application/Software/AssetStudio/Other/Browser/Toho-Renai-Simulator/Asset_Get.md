# 東方恋愛シミュレーター — 素材一括取得プロンプト (`Asset_Get.md`)

> Google Drive コネクタ対応の AI コーディングツール（Antigravity 等）での利用を想定した公式プロンプトです（`MiniApps/Browzer.key` v3.2.3 準拠）。

---

## 手順 1：Toho-Studio 存在確認 ＆ ディレクトリチェック

この PC 上のフォルダを参照し、以下の手順を実行してください。

1. **アプリケーション「Toho-Studio」の存在確認**:
   - 次の URL にある GitHub リポジトリ上の最新リソースがこの PC 上に存在し、「Toho-Studio」がインストールされているかを確認してください。
   - もし未インストールの場合、私にリソースのダウンロードと展開手順を説明して終わってください。
   - URL: `https://github.com/9z2fqjckjv-bot/Toho-Studio`
2. **ディレクトリチェック**:
   - 最新リソースが存在する場合、リソース内の以下のファイルパスが存在することを確認してください。
     - A (`New` フォルダがある場合): `New/Application/Software/AssetStudio/Other/Browser/Toho-Renai-Simulator`（および互換パス `New/Application/Resource/AssetStudio/Asset/Other/Browser/Toho-Renai-Simulator`）
     - B (`New` フォルダがない場合): `Application/AssetStudio/Other/Browser/Toho-Renai-Simulator`（および互換パス `Application/Resource/AssetStudio/Asset/Other/Browser/Toho-Renai-Simulator`）

---

## 手順 2：空フォルダチェック ＆ 立ち絵素材ダウンロード

1. 上記パスの `Toho-Renai-Simulator/Assets` に以下の 4 つのフォルダが存在するか確認し、存在しない場合は新規に空フォルダを作成してください。
   - `Character`
   - `Music/BGM`
   - `Music/SE`
   - `Picture`
2. 次の URL にアクセスし、このディレクトリ内のすべてのフォルダとファイルをダウンロードし、各フォルダ内の ZIP ファイルをすべて解凍し、解凍後の ZIP ファイルを消去してください。
   - URL: `https://drive.google.com/drive/folders/0B34TvJayojX_SU44YUtISFVRTnM?resourcekey=0-mhlyeSSR6Pctax9CSF6FRg&usp=drive_link`

---

## 手順 3：キャラクター素材の配置

前の手順でダウンロードしたフォルダと展開済みフォルダを次のパスに追加してください。
- `(New)/Application/Software/AssetStudio/Other/Browser/Toho-Renai-Simulator/Assets/Character`

---

## 手順 4：キャラクターフォルダの正規化 ＆ 利用規約整理

追加されたフォルダと展開済みフォルダを確認し、以下の規則に従ってディレクトリを整理してください。

1. 同一キャラクター名のフォルダは `[Character_Name]` フォルダを作成し、その中にまとめます。
2. 複数のフォルダにまたがって同一キャラクター名のフォルダがある場合は、1 つ目の規則でまとめたフォルダに追加します。
3. キャラクター名フォルダ内の各サブフォルダの名称を「通常」といったキャラクター名が含まれないフォルダ名称に変更します。
4. 各フォルダ内に存在する素材利用規約は内容の差異を確認した上で、`Character` フォルダ直下に一つだけ残します。
5. もし圧縮ファイルの残骸が残っている場合は削除します。

---

## 手順 5：ニコニ・コモンズからの BGM / SE / 背景画像取得（`WordList.md` 連動）

次の URL から、以下の条件に沿ったファイルをダウンロードします（同時にライセンス表記に関するファイルも作成します）。
- URL: `https://commons.nicovideo.jp/`

1. 前の手順で確認した全てのキャラクター名を一つずつ検索し、ヒットした以下をダウンロードします。
   - 音楽ファイル：BGM および SE
   - 背景用画像（立ち絵などを除いた画像）
2. 以下のパスにある `WordList.md`（東方Project-WordList 全37語）を開き、記載されている単語を一つずつ検索してヒットした背景用画像および音楽ファイル（BGM および SE）をダウンロードします。
   - `(New)/Application/Software/AssetStudio/Other/Browser/Toho-Renai-Simulator/WordList.md`

---

## 手順 6：ニコニ・コモンズ素材の配置

ダウンロードが済んだら、以下の条件でファイルを追加します。
- BGM の場合：`Assets/Music/BGM`
- SE の場合：`Assets/Music/SE`
- 背景画像の場合：`Assets/Picture`

---

## 手順 7：フリー効果音・BGM サイトからの取得

次の 5 つの URL にアクセスし、BGM と SE をダウンロードします（必要なライセンス表記を記したファイルも作成します）。
- `https://soundeffect-lab.info/`
- `https://otologic.jp/`
- `https://www.springin.org/sound-stock/`
- `https://maou.audio/`
- `http://www.kurage-kosho.info/`

---

## 手順 8：フリー効果音・BGM 素材の配置

ダウンロードが済んだら、以下の条件でファイルを追加します。
- BGM の場合：`Assets/Music/BGM`
- SE の場合：`Assets/Music/SE`

---

## 手順 9：整合性検証 ＆ クレジット・ライセンスガイド出力

ここまでの手順を全て終えたら、今まで追加してきた素材を全て一から確認し、重複・破損したファイル・ダウンロードに失敗したファイル・エラーなどがないかを検証してください。

検証作業を終えたら、追加した素材の一覧リストとライセンス表記を記載したマークダウン式ガイドファイルを出力し、各素材のクレジットと利用規約などのドキュメントを確認して以下のフォルダに追加して完了です。
- `Toho-Renai-Simulator/credit/`
