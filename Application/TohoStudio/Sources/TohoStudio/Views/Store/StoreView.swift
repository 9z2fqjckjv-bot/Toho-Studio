import SwiftUI
import AppKit

public struct StoreView: View {
    @ObservedObject var appState = AppState.shared
    @ObservedObject var commons = CommonsDatabaseService.shared

    @State private var selectedTab: Int = 0
    @State private var filterKind: String = "all"
    @State private var searchKeyword: String = ""
    @State private var actionFeedback: String = ""
    @State private var uploadDraft = CommonsUploadDraft()

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            // Top Header with Security & In-Memory Sync Status
            HStack(spacing: 12) {
                Button(action: {
                    commons.purgeStoreInMemoryDatabase()
                    appState.activeModal = nil
                }) {
                    Label("閉じる", systemImage: "xmark.circle.fill")
                        .font(.system(size: 12, weight: .bold))
                }
                .buttonStyle(.bordered)

                Label("Toho-Studio ストア", systemImage: "bag.fill")
                    .font(.system(size: 16, weight: .bold))

                HStack(spacing: 6) {
                    Image(systemName: commons.storeSignatureVerified ? "checkmark.shield.fill" : "clock.arrow.circlepath")
                        .foregroundColor(commons.storeSignatureVerified ? .green : .orange)
                    Text(commons.storeSyncStatusMessage)
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(1)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Color.secondary.opacity(0.12))
                .cornerRadius(6)

                Spacer()

                Button(action: {
                    commons.syncStoreCatalogIntoMemory()
                }) {
                    Label("最新クラウドDB再取得", systemImage: "arrow.clockwise")
                        .font(.system(size: 11, weight: .semibold))
                }
                .buttonStyle(.bordered)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color(NSColor.windowBackgroundColor))

            Divider()

            // Store Navigation Tabs
            Picker("", selection: $selectedTab) {
                Text("1. 公開作品・素材カタログ").tag(0)
                Text("2. 追加機能・ソフト更新").tag(1)
                Text("3. 作品を出品アップロード").tag(2)
                Text("4. 公式アプリ拡張＆バンドル").tag(3)
                Text("5. ストア規約・用語定義").tag(4)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)

            if !actionFeedback.isEmpty {
                HStack {
                    Image(systemName: "info.circle.fill").foregroundColor(.accentColor)
                    Text(actionFeedback).font(.system(size: 11, weight: .medium))
                    Spacer()
                    Button("×") { actionFeedback = "" }.buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .background(Color.accentColor.opacity(0.1))
            }

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    switch selectedTab {
                    case 0:
                        storeLiveCatalogTab(codePackagesOnly: false)
                    case 1:
                        storeLiveCatalogTab(codePackagesOnly: true)
                    case 2:
                        storeDirectUploadTab
                    case 3:
                        storeFeaturedTab
                        Divider()
                        storeExtensionsTab
                    default:
                        storeTermsDefinitionTab
                    }
                }
                .padding(18)
            }
        }
        .frame(minWidth: 880, idealWidth: 960, minHeight: 620, idealHeight: 680)
        .onAppear {
            // 仕様: ストアアプリを開くたびにクラウドの署名付きDBをダウンロードしインメモリ(:memory:)へ展開
            commons.syncStoreCatalogIntoMemory()
        }
        .onDisappear {
            // 仕様: 閉じたらインメモリDBを破棄しFinder改ざん対象を残さない
            commons.purgeStoreInMemoryDatabase()
        }
    }

    // MARK: - Live In-Memory Synced Catalog Tab
    private func storeLiveCatalogTab(codePackagesOnly: Bool) -> some View {
        let filtered = commons.storeMemoryItems.filter { item in
            let matchesGroup = codePackagesOnly ? item.isCodePackage : !item.isCodePackage
            let matchesKind = (filterKind == "all" || item.asset_kind == filterKind)
            let matchesText = searchKeyword.isEmpty
                || item.title.localizedCaseInsensitiveContains(searchKeyword)
                || item.ts_id.localizedCaseInsensitiveContains(searchKeyword)
                || item.creator_name.localizedCaseInsensitiveContains(searchKeyword)
            return matchesGroup && matchesKind && matchesText
        }

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                TextField("インメモリ展開済みカタログ内を検索 (ts番号・タイトル・作者)...", text: $searchKeyword)
                    .textFieldStyle(.roundedBorder)

                if !codePackagesOnly {
                    Picker("種別", selection: $filterKind) {
                        Text("全素材・作品").tag("all")
                        Text("動画作品").tag("video")
                        Text("効果音 (SE)").tag("se")
                        Text("音楽 (BGM)").tag("bgm")
                        Text("背景・画像").tag("image")
                        Text("立ち絵 (PSD)").tag("character_psd")
                    }
                    .frame(width: 170)
                }
            }

            if commons.isSyncingStoreDB {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("クラウド上の最新署名付きデータベースをRAMへ展開しています...")
                        .font(.caption)
                }
                .padding(16)
            } else if filtered.isEmpty {
                Text("該当する公開アイテムがありません。")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .padding(16)
            } else {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    ForEach(filtered) { item in
                        liveCatalogCard(item)
                    }
                }
            }
        }
    }

    private func liveCatalogCard(_ item: CommonsCatalogItem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(item.ts_id)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.accentColor.opacity(0.18))
                    .cornerRadius(4)
                Text("\(item.kindDisplayLabel) ｜ \(item.target_software)")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                Spacer()
                Text(item.price_jpy == 0 ? "無料" : "¥ \(item.price_jpy)")
                    .font(.caption)
                    .bold()
                    .foregroundColor(item.price_jpy == 0 ? .green : .primary)
            }

            Text(item.title)
                .font(.subheadline)
                .bold()
                .lineLimit(2)

            Text(item.description)
                .font(.caption2)
                .foregroundColor(.secondary)
                .lineLimit(2)

            HStack {
                Text("作者: \(item.creator_name) ｜ 範囲: \(item.license.scopeDisplayLabel)")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                Spacer()
                Button("入手") {
                    TohoStudioPaths.shared.requestResourceDownloadPath { _ in
                        commons.checkoutAndDownloadItem(item, userID: appState.userName) { _, msg in
                            actionFeedback = msg
                        }
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
        }
        .padding(12)
        .background(Color.secondary.opacity(0.08))
        .cornerRadius(8)
    }

    // MARK: - Direct Quarantine Upload Tab
    private var storeDirectUploadTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("作品・素材・追加機能の出品アップロード（自動検疫＆審査提出）")
                .font(.headline)
            Text("ストアから直接専用Linuxサーバーの隔離検疫区画へ暗号化分割アップロードします。実体検査・ClamAVスキャン・Qwen一次審査を通過後、「何でも屋」運営管理コンソールの承認で公開されます。")
                .font(.caption)
                .foregroundColor(.secondary)

            GroupBox(label: Label("1. 基本情報とファイル選択", systemImage: "arrow.up.doc.fill")) {
                VStack(alignment: .leading, spacing: 10) {
                    TextField("作品・素材タイトル（必須）", text: $uploadDraft.title)
                        .textFieldStyle(.roundedBorder)

                    TextField("説明文・利用方法・特徴", text: $uploadDraft.description)
                        .textFieldStyle(.roundedBorder)

                    HStack(spacing: 12) {
                        Picker("種別", selection: $uploadDraft.assetKind) {
                            Text("背景・画像").tag("image")
                            Text("立ち絵 (PSD)").tag("character_psd")
                            Text("音楽 (BGM)").tag("bgm")
                            Text("効果音 (SE)").tag("se")
                            Text("動画作品").tag("video")
                            Text("追加機能").tag("extension")
                            Text("内蔵ソフト更新").tag("base_app")
                            Text("ミニソフト").tag("mini_app")
                        }
                        .frame(width: 200)

                        Picker("対象ソフト", selection: $uploadDraft.targetSoftware) {
                            Text("全ソフト共通").tag("All")
                            Text("ムービーメーカー").tag("MovieMaker")
                            Text("サウンドメーカー").tag("SoundMaker")
                            Text("キャラクターメーカー").tag("CharacterMaker")
                            Text("ゲームメーカー").tag("GameMaker")
                            Text("スライド＆シナリオ").tag("SlidesScenarioMaker")
                            Text("ミニソフト").tag("MiniApps")
                        }
                        .frame(width: 220)

                        Stepper("販売価格: ¥\(uploadDraft.priceJPY)", value: $uploadDraft.priceJPY, in: 0...50000, step: 100)
                            .font(.caption)
                    }

                    HStack(spacing: 10) {
                        Button(action: selectUploadFile) {
                            Label("公開するファイルを選択...", systemImage: "folder")
                        }
                        .buttonStyle(.bordered)

                        if let url = uploadDraft.selectedFileURL {
                            Text("選択中: \(url.lastPathComponent)")
                                .font(.caption)
                                .bold()
                        } else {
                            Text("未選択")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                .padding(8)
            }

            GroupBox(label: Label("2. 5軸ライセンス設定＆引用元親ID（親子ツリー登録）", systemImage: "checkmark.seal")) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 12) {
                        Picker("利用許諾範囲", selection: $uploadDraft.usageScope) {
                            Text("どこでも").tag("anywhere")
                            Text("TS Only (TohoStudio専用)").tag("ts_only")
                            Text("TS Not AI (AI利用除外)").tag("ts_not_ai")
                            Text("Mix (TS/SNS/動画サイト)").tag("mix")
                            Text("許可制").tag("permission")
                        }
                        Picker("引用登録", selection: $uploadDraft.citationRule) {
                            Text("必須").tag("required")
                            Text("推奨").tag("recommended")
                            Text("任意").tag("optional")
                            Text("不要").tag("none")
                        }
                    }
                    TextField("タグ（カンマ区切り 例: 東方Project, BGM, 和風）", text: $uploadDraft.tagsText)
                        .textFieldStyle(.roundedBorder)
                    TextField("引用した親作品のコモンズID（カンマ区切り 例: ts0000001, ts0000002）", text: $uploadDraft.parentIDsText)
                        .textFieldStyle(.roundedBorder)
                }
                .padding(8)
            }

            if commons.isUploading {
                ProgressView(value: commons.uploadProgress)
                Text("分割アップロード＆自動検疫実行中: \(Int(commons.uploadProgress * 100))%")
                    .font(.caption)
            }

            if !commons.lastUploadResultMessage.isEmpty {
                Text(commons.lastUploadResultMessage)
                    .font(.caption)
                    .bold()
                    .padding(8)
                    .background(Color.secondary.opacity(0.1))
                    .cornerRadius(6)
            }

            Button(action: {
                commons.uploadItemFromStore(
                    draft: uploadDraft,
                    userID: appState.userName,
                    creatorName: appState.userName
                )
            }) {
                Label("隔離検疫サーバーへアップロードして審査提出", systemImage: "icloud.and.arrow.up.fill")
                    .bold()
            }
            .buttonStyle(.borderedProminent)
            .disabled(commons.isUploading || uploadDraft.title.trimmingCharacters(in: .whitespaces).count < 2 || uploadDraft.selectedFileURL == nil)
        }
    }

    private func selectUploadFile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK {
            uploadDraft.selectedFileURL = panel.url
            if uploadDraft.title.isEmpty, let name = panel.url?.deletingPathExtension().lastPathComponent {
                uploadDraft.title = name
            }
        }
    }

    // MARK: - Official Bundles & Extensions
    private var storeFeaturedTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("注目のおすすめパック＆拡張機能").font(.headline)

            bannerCard(
                title: "おまとめスーパーバンドルセット",
                subtitle: "全内蔵ソフト拡張 + 拡張子フル解放 + 広告フリー券 + クラウド同期 + AI最強利用券",
                price: "¥ 12,800 / 月",
                badge: "最強パック"
            )

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                bundleCard(title: "ムービーメーカー拡張バンドル", desc: "FCP & Premiere機能追加 + リモートサポート", price: "¥ 1,500")
                bundleCard(title: "サウンドメーカー拡張バンドル", desc: "Audition & Logic機能追加 + 高音質リバーブ", price: "¥ 1,200")
                bundleCard(title: "キャラクターメーカー拡張バンドル", desc: "Photoshop & Pixelmator機能追加 + 自動パーツ切り出し", price: "¥ 1,200")
                bundleCard(title: "スライド＆シナリオ拡張バンドル", desc: "Keynote & PPT機能追加 + 高精度認識アドオン", price: "¥ 1,500")
            }
        }
    }

    private var storeExtensionsTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("アプリ拡張とスーパーバンドル一覧").font(.headline)

            VStack(spacing: 10) {
                extensionItemRow(title: "スーパーバンドル単品", desc: "4つの内蔵ソフトの全アプリ拡張を利用可能", price: "¥ 3,800")
                extensionItemRow(title: "スーパーバンドル＆拡張子セット", desc: "全アプリ拡張 + 拡張子300円プラン（全形式解放）", price: "¥ 4,100")
                extensionItemRow(title: "バンドルセット＆月間広告利用権", desc: "全アプリ拡張 + 拡張子プラン + 3広告フリー券（1ヶ月）", price: "¥ 4,800")
                extensionItemRow(title: "バンドルセット＆月間フリー券セット", desc: "全アプリ拡張 + クラウド自動バックアップ＆同期券（1ヶ月）", price: "¥ 4,800")
                extensionItemRow(title: "バンドルセット＆AI最強利用券", desc: "全アプリ拡張 + 1万円分のAIプロンプト利用券（50,000回）", price: "¥ 12,000")
            }
        }
    }

    private func bannerCard(title: String, subtitle: String, price: String, badge: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 6) {
                Text(badge)
                    .font(.caption2)
                    .bold()
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.yellow)
                    .foregroundColor(.black)
                    .cornerRadius(4)
                Text(title).font(.title3).bold()
                Text(subtitle).font(.caption).foregroundColor(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                Text(price).font(.title3).bold().foregroundColor(.accentColor)
                Button("購入する") {
                    appState.log("ストアにて「\(title)」を購入しました")
                    actionFeedback = "「\(title)」のライセンス要求を記録しました。"
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(14)
        .background(Color.accentColor.opacity(0.1))
        .cornerRadius(10)
    }

    private func bundleCard(title: String, desc: String, price: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline).bold()
            Text(desc).font(.caption2).foregroundColor(.secondary)
            Spacer()
            HStack {
                Text(price).bold().font(.callout)
                Spacer()
                Button("購入") {
                    appState.log("ストアにて「\(title)」を購入しました")
                    actionFeedback = "「\(title)」の購入要求を記録しました。"
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(12)
        .frame(height: 110)
        .background(Color.secondary.opacity(0.08))
        .cornerRadius(8)
    }

    private func extensionItemRow(title: String, desc: String, price: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline).bold()
                Text(desc).font(.caption).foregroundColor(.secondary)
            }
            Spacer()
            Text(price).bold().font(.callout)
            Button("購入") {
                appState.log("ストアにて「\(title)」を購入しました")
                actionFeedback = "「\(title)」の購入要求を記録しました。"
            }
            .buttonStyle(.bordered)
        }
        .padding(10)
        .background(Color.secondary.opacity(0.06))
        .cornerRadius(6)
    }

    private var storeTermsDefinitionTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label("Toho-Studio ストア関連用語の定義と掲載規約", systemImage: "text.book.closed.fill")
                    .font(.headline)
                    .foregroundColor(.accentColor)
                Spacer()
            }

            Text("ストアにおける取引、出品、二次創作作品および素材の流通に関する公式定義です。出品・購入・配信前に必ずご確認ください。")
                .font(.caption)
                .foregroundColor(.secondary)

            VStack(spacing: 12) {
                termDefinitionCard(
                    term: "作品",
                    reading: "さくひん",
                    definition: "このアプリケーション（Toho-Studio）を用いて、利用者（開発者を含む）が作成した完成動画、ゲームプログラム、スライド作品などを指します。"
                )
                termDefinitionCard(
                    term: "素材",
                    reading: "そざい",
                    definition: "作品を作成する際に利用した、動画、画像、立ち絵、スライド、音声ファイル、テキストファイルなど、作品の制作に使用したすべてのファイルを指します。"
                )
                termDefinitionCard(
                    term: "配信（配布）",
                    reading: "はいしん / はいふ",
                    definition: "完成した作品あるいは素材を、非営利目的かつ利用料無料（¥0）で他の利用者が利用できるように公開することを指します。"
                )
                termDefinitionCard(
                    term: "販売",
                    reading: "はんばい",
                    definition: "完成した作品あるいは素材を、非営利目的かつ有料（ストアポイント/ベースパック決済）で利用できるように公開することを指します。"
                )
                termDefinitionCard(
                    term: "商用",
                    reading: "しょうよう",
                    definition: "完成した作品あるいは素材を、営利目的（企業プロモーション、商用ライセンス、収益化プロジェクト等）かつ有料利用できるように公開することを指します。"
                )
                termDefinitionCard(
                    term: "審査",
                    reading: "しんさ",
                    definition: "完成した作品あるいは素材をストアに掲載する前には、必ず「何でも屋」側に作品あるいは素材を送付して審査を受ける必要があります。審査で拒絶された場合はストア上への掲載はできません。"
                )
            }
        }
    }

    private func termDefinitionCard(term: String, reading: String, definition: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(term)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.primary)
                Text(reading)
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
            }
            .frame(width: 100, alignment: .leading)

            Divider()

            Text(definition)
                .font(.system(size: 12))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(10)
        .background(Color.secondary.opacity(0.06))
        .cornerRadius(6)
    }
}
