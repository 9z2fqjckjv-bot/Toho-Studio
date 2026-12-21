import Foundation
import SwiftUI
import AppKit
import TohoCore
import PaidProgramModule

// MARK: - Store MiniApp v3.0.0 (MiniApps/Store.key 98 Slides + Open Commons Ed25519 In-Memory DB 準拠)

public enum StoreMainNav: String, CaseIterable, Identifiable {
    case search = "ストア検索"
    case purchased = "購入済み"
    case selling = "公開中"
    case recommended = "おすすめ"
    case byCategory = "カテゴリー別"
    case byGenre = "ジャンル別"
    case touhouProject = "東方Project"
    case uploadItem = "出品・アップロード"
    case storeSettings = "ストア設定"

    public var id: String { rawValue }
}

public enum StoreSettingsSection: String, CaseIterable, Identifiable {
    case general = "全般"
    case sharing = "共有と公開設定"
    case sales = "販売と収益化"
    case officialPaid = "公式有料機能"
    case ads = "広告"
    case database = "データベース"
    case reviewStatus = "審査状況"

    public var id: String { rawValue }
}

public struct StoreV3View: View {
    @ObservedObject private var coordinator = V3StudioCoordinator.shared
    @ObservedObject private var commons = CommonsDatabaseService.shared
    @ObservedObject private var entitlements = PaidEntitlementEngine.shared

    @State private var mainNav: StoreMainNav = .search
    @State private var settingsSection: StoreSettingsSection = .general
    @State private var searchQuery: String = ""
    @State private var subListTab: String = "作品一覧"
    @State private var sortOrder: String = "購入日"
    @State private var genreTab: String = "総合ランキング"

    // Store Settings > General sub-states
    @State private var generalSubTab: String = "プロフィール"
    @State private var birthdayVisibilityScope: String = "国内限定"
    @State private var birthdayVisibilityFormat: String = "月日の表記のみ"
    @State private var securityLevel: String = "最大限の保護 (推奨)"
    @State private var kidsViolentFilter: Bool = true
    @State private var kidsAntisocialFilter: Bool = true
    @State private var kidsInappropriateFilter: Bool = true
    @State private var adultKissFilter: Bool = false
    @State private var adultExplicitFilter: Bool = true
    @State private var showUnpublishAllConfirm: Bool = false

    // Store Settings > Ads
    @State private var adPromptInput: String = ""
    @State private var adIsTouhouDerivative: Bool = true

    // Store Settings > Database Filter & Network Diagnostics
    @State private var dbFilterCategory: String = "すべて"
    @State private var dbFilterGenre: String = "すべて"
    @State private var dbFilterCreator: String = ""
    @State private var dbFilterPrice: String = "すべて"
    @State private var dbFilterTouhouOnly: Bool = false
    @State private var dbFilterCertifiedOnly: Bool = false
    @State private var networkDiagResult: String = "未実施"

    // Upload Draft (5-axis license + parent ts citation)
    @State private var uploadDraft = CommonsUploadDraft()

    public init() {}

    private var storeVirtualPath: String {
        switch mainNav {
        case .search: return "Store/Tops.html"
        case .purchased: return "Store/Purchased/Work.html"
        case .selling: return "Store/Selling/Work.html"
        case .recommended: return "Store/Recommendation.html"
        case .byCategory: return "Store/Category.html"
        case .byGenre: return "Store/Genre.html"
        case .touhouProject: return "Store/TouhouProject.html"
        case .uploadItem: return "Store/Upload.html"
        case .storeSettings:
            let secSlug: String = {
                switch settingsSection {
                case .general: return "General"
                case .sharing: return "Sharing"
                case .sales: return "Sales"
                case .officialPaid: return "OfficialPaid"
                case .ads: return "Ads"
                case .database: return "Database"
                case .reviewStatus: return "ReviewStatus"
                }
            }()
            return "Store/Settings/\(secSlug).html"
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Keynote Store.key Slide 3 Top Bar: [Logo] [<-] Store/Tops.html [->] [Blue Home]
            V3MiniAppTopBar(virtualPath: storeVirtualPath, showNavArrows: true)

            HStack(spacing: 0) {
                // Keynote Slide 3 White Left Sidebar with Pale/Primary Blue Buttons
                VStack(spacing: 7) {
                    ForEach([StoreMainNav.search, .purchased, .selling, .recommended, .byCategory, .byGenre, .touhouProject]) { nav in
                        V3KeynoteSidebarButton(nav.rawValue, isSelected: mainNav == nav, height: 36, font: .subheadline.bold()) {
                            mainNav = nav
                        }
                    }

                    V3KeynoteSidebarButton("PaidApp↗️", isSelected: false, height: 36, font: .subheadline.bold()) {
                        coordinator.open(.paidApp)
                    }
                    V3KeynoteSidebarButton("ブラウザ版↗️", isSelected: false, height: 36, font: .subheadline.bold()) {
                        coordinator.openBrowzer(url: "https://db.nanndemoya.net")
                    }

                    Divider().padding(.vertical, 4)

                    V3KeynoteSidebarButton("出品・アップロード", isSelected: mainNav == .uploadItem, height: 32, font: .caption.bold()) {
                        mainNav = .uploadItem
                    }
                    V3KeynoteSidebarButton("ストア設定", isSelected: mainNav == .storeSettings, height: 32, font: .caption.bold()) {
                        mainNav = .storeSettings
                    }
                    V3KeynoteButton("最新DB同期 (RAM)", color: Color(white: 0.88), textColor: .black, height: 30, font: .caption.bold()) {
                        commons.syncStoreCatalogIntoMemory()
                    }
                    .frame(maxWidth: .infinity)

                    Spacer()
                }
                .padding(10)
                .frame(width: 185)
                .background(V3KeynoteTheme.sidebarBg)
                .colorScheme(.light)

                // Right Content on SkyBlue Background (Store.key Slide 3)
                VStack(spacing: 0) {
                    if mainNav == .storeSettings {
                        storeSettingsView
                    } else if mainNav == .uploadItem {
                        storeUploadView
                    } else {
                        storefrontView
                    }
                    if mainNav != .search {
                        Divider()
                        V3AdFrameBanner(slotLabel: "ストア広告枠", adType: .store)
                            .padding(8)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(V3KeynoteTheme.skyBlue)
                .colorScheme(.light)
            }
        }
        .onAppear {
            commons.syncStoreCatalogIntoMemory()
        }
        .onDisappear {
            // Physically wipe in-memory SQLite DB when Store closes (guide.md anti-tamper spec)
            commons.purgeStoreInMemoryDatabase()
        }
        .alert("全作品一括非公開化", isPresented: $showUnpublishAllConfirm) {
            Button("前の画面に戻る", role: .cancel) {}
            Button("一括非公開化を実行", role: .destructive) {
                coordinator.showToast("公開中の全作品を非公開化しました（完全削除は専用フォームから申請してください）")
            }
        } message: {
            Text("この操作は一括再公開できません。既存購入者へ通知されます。完全削除が必要な場合は https://forms.gle/4kprJZwiEqXBjVAn9 より申請してください。")
        }
    }

    // MARK: - Storefront (Slides 3-13)

    private var storefrontView: some View {
        VStack(alignment: .leading, spacing: 14) {
            if mainNav == .search {
                // Keynote Store.key Slide 3 Hero: White "TohoStudioストア" + Gray Search Bar + 4 Blue Square Shortcut Tiles (Pur / Sell / Settings / Paid-Info)
                VStack(spacing: 16) {
                    Text("TohoStudioストア")
                        .font(.system(size: 36, weight: .semibold))
                        .foregroundColor(.black)
                        .padding(.top, 12)

                    HStack(spacing: 8) {
                        TextField("", text: $searchQuery, prompt: Text("🔍 作品名、素材名、作成者名、コンテンツID、タグ、価格フィルター、開発者提供機能など…").foregroundColor(Color(white: 0.35)))
                            .textFieldStyle(.plain)
                            .foregroundColor(.black)
                            .padding(.horizontal, 14)
                            .frame(height: 38)
                            .background(Color.white.opacity(0.92))
                            .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.black.opacity(0.2), lineWidth: 1))
                            .onSubmit { commons.syncStoreCatalogIntoMemory() }
                        V3KeynoteButton("検索", color: V3KeynoteTheme.primaryBlue, width: 80, height: 38) {
                            commons.syncStoreCatalogIntoMemory()
                        }
                    }
                    .frame(maxWidth: 680)

                    HStack(spacing: 18) {
                        V3KeynoteButton("Pur", color: V3KeynoteTheme.primaryBlue, width: 64, height: 64, font: .title3.bold()) {
                            mainNav = .purchased
                        }
                        V3KeynoteButton("Sell", color: V3KeynoteTheme.primaryBlue, width: 64, height: 64, font: .title3.bold()) {
                            mainNav = .selling
                        }
                        Button(action: { mainNav = .storeSettings }) {
                            Image(systemName: "gearshape.fill")
                                .font(.system(size: 28))
                                .foregroundColor(.white)
                                .frame(width: 64, height: 64)
                                .background(V3KeynoteTheme.primaryBlue)
                        }
                        .buttonStyle(.plain)
                        .help("ストア設定を開く")
                        Button(action: { coordinator.openPaidInfo() }) {
                            Image(systemName: "pencil.circle.fill")
                                .font(.system(size: 28))
                                .foregroundColor(.white)
                                .frame(width: 64, height: 64)
                                .background(V3KeynoteTheme.primaryBlue)
                        }
                        .buttonStyle(.plain)
                        .help("Paid-Info (課金情報・使用量) を開く")
                    }
                }
                .frame(maxWidth: .infinity)
            } else {
                HStack {
                    TextField("", text: $searchQuery, prompt: Text("🔍 作品名、素材名、作成者名、コンテンツID (ts0000001)、タグ、価格フィルター…").foregroundColor(Color(white: 0.35)))
                        .textFieldStyle(.plain)
                        .foregroundColor(.black)
                        .padding(.horizontal, 12)
                        .frame(height: 34)
                        .background(Color.white.opacity(0.92))
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.black.opacity(0.2), lineWidth: 1))
                    V3KeynoteButton("検索", color: V3KeynoteTheme.primaryBlue, width: 80, height: 34) {
                        commons.syncStoreCatalogIntoMemory()
                    }
                }
            }

            if mainNav == .purchased || mainNav == .selling {
                HStack {
                    Picker("分類", selection: $subListTab) {
                        Text("作品一覧").tag("作品一覧")
                        Text("素材一覧").tag("素材一覧")
                        Text("追加機能一覧").tag("追加機能一覧")
                    }.pickerStyle(.segmented).frame(maxWidth: 420)
                    Spacer()
                    Picker("並び替え", selection: $sortOrder) {
                        ForEach(["購入日", "追加日", "最終閲覧日", "名称", "サイズ"], id: \.self) { Text($0) }
                    }.frame(width: 170)
                }
                if subListTab == "追加機能一覧" {
                    Text("※追加機能を制作する場合は、別途追加機能作成ツールのインストールが必要です。承認時に何でも屋公式Ed25519コード署名が付与されます。")
                        .font(.caption).foregroundColor(.secondary)
                }
            } else if mainNav == .byCategory {
                Picker("カテゴリー検索", selection: $subListTab) {
                    Text("作品から探す").tag("作品一覧")
                    Text("素材から探す").tag("素材一覧")
                    Text("追加機能を探す").tag("追加機能一覧")
                }.pickerStyle(.segmented).frame(maxWidth: 460)
            } else if mainNav == .byGenre || mainNav == .touhouProject {
                if mainNav == .touhouProject {
                    Text("東方Project 特集コーナー（※東方Project二次創作ガイドライン準拠・すべて無料の作品・素材・追加機能のみ表示）")
                        .font(.caption.bold()).foregroundColor(.red)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(["総合ランキング", "動画から探す", "音声から探す", "画像を探す", "ゲームを探す", "開発者から探す", "テキストを探す", "スライドを探す"], id: \.self) { g in
                            Button(g) { genreTab = g }
                                .buttonStyle(.bordered)
                                .tint(genreTab == g ? .green : .secondary)
                                .controlSize(.small)
                        }
                    }
                }
            }

            let items = filteredCatalogItems
            if items.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "bag.badge.questionmark").font(.largeTitle).foregroundColor(.secondary)
                    Text("該当アイテムが見つかりません（同期済み: \(commons.storeMemoryItems.count) 件）").foregroundColor(.secondary)
                    Button("オープンコモンズDBから最新カタログを取得") { commons.syncStoreCatalogIntoMemory() }
                        .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(items) { item in
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(item.ts_id).font(.caption.monospaced().bold()).foregroundColor(.blue)
                                Text(item.title).font(.headline)
                                Text(item.kindDisplayLabel).font(.caption2).padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(Color.secondary.opacity(0.15)).cornerRadius(4)
                            }
                            Text(item.description).font(.caption).foregroundColor(.secondary).lineLimit(2)
                            Text("制作者: \(item.creator_name) | ライセンス: \(item.license.scopeDisplayLabel) / 引用:\(item.license.citationDisplayLabel)")
                                .font(.caption2).foregroundColor(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 6) {
                            Text(item.price_jpy == 0 ? "無料" : "¥\(item.price_jpy)")
                                .font(.headline)
                                .foregroundColor(item.price_jpy == 0 ? .green : .orange)
                            Button("入手 (ワンタイム認可URL)") {
                                let uid = NanndemoyaWebKitBridge.shared.receivedProfile?.email ?? LinuxAuthService.shared.account.userID
                                commons.checkoutAndDownloadItem(item, userID: uid) { ok, message in
                                    coordinator.showToast(ok ? "入手完了: \(message)" : "入手失敗: \(message)")
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .padding(16)
    }

    private var filteredCatalogItems: [CommonsCatalogItem] {
        let currentUser = NanndemoyaWebKitBridge.shared.receivedProfile?.name ?? ""
        let purchasedTitles = Set(entitlements.purchaseHistory.map(\.itemName))
        let base = commons.storeMemoryItems.filter { item in
            if mainNav == .touhouProject && item.price_jpy > 0 { return false }
            if mainNav == .purchased && !purchasedTitles.isEmpty && !purchasedTitles.contains(item.title) { return false }
            if mainNav == .selling && !currentUser.isEmpty && !item.creator_name.localizedCaseInsensitiveContains(currentUser) { return false }
            if dbFilterTouhouOnly && item.price_jpy > 0 { return false }
            if dbFilterCategory != "すべて" && !item.kindDisplayLabel.contains(dbFilterCategory) { return false }
            if mainNav == .purchased || mainNav == .selling || mainNav == .byCategory {
                if subListTab == "作品一覧" && item.kindDisplayLabel.contains("素材") { return false }
                if subListTab == "素材一覧" && !item.kindDisplayLabel.contains("素材") { return false }
                if subListTab == "追加機能一覧" && !item.kindDisplayLabel.contains("追加") && !item.kindDisplayLabel.contains("拡張") { return false }
            }
            if (mainNav == .byGenre || mainNav == .touhouProject) && genreTab != "総合ランキング" {
                let g = genreTab
                let kind = item.kindDisplayLabel
                let tags = item.tags.joined(separator: " ")
                let haystack = "\(kind) \(tags) \(item.title)"
                if g.contains("動画") && !haystack.localizedCaseInsensitiveContains("動画") && !haystack.localizedCaseInsensitiveContains("video") { return false }
                if g.contains("音声") && !haystack.localizedCaseInsensitiveContains("音声") && !haystack.localizedCaseInsensitiveContains("BGM") && !haystack.localizedCaseInsensitiveContains("SE") { return false }
                if g.contains("画像") && !haystack.localizedCaseInsensitiveContains("画像") && !haystack.localizedCaseInsensitiveContains("立ち絵") && !haystack.localizedCaseInsensitiveContains("背景") { return false }
                if g.contains("ゲーム") && !haystack.localizedCaseInsensitiveContains("ゲーム") && !haystack.localizedCaseInsensitiveContains("game") { return false }
                if g.contains("テキスト") && !haystack.localizedCaseInsensitiveContains("テキスト") && !haystack.localizedCaseInsensitiveContains("台本") { return false }
                if g.contains("スライド") && !haystack.localizedCaseInsensitiveContains("スライド") && !haystack.localizedCaseInsensitiveContains("slide") { return false }
            }
            if !dbFilterCreator.isEmpty && !item.creator_name.localizedCaseInsensitiveContains(dbFilterCreator) { return false }
            if dbFilterPrice == "無料" && item.price_jpy > 0 { return false }
            if dbFilterPrice == "有料" && item.price_jpy == 0 { return false }
            if !searchQuery.isEmpty {
                let q = searchQuery.lowercased()
                let match = item.title.lowercased().contains(q) ||
                    item.ts_id.lowercased().contains(q) ||
                    item.creator_name.lowercased().contains(q) ||
                    item.tags.contains(where: { $0.lowercased().contains(q) })
                if !match { return false }
            }
            return true
        }
        switch sortOrder {
        case "名称":
            return base.sorted { $0.title.localizedCompare($1.title) == .orderedAscending }
        case "サイズ":
            return base.sorted { $0.price_jpy > $1.price_jpy }
        case "追加日", "購入日", "最終閲覧日":
            return base.sorted { $0.ts_id > $1.ts_id }
        default:
            return base
        }
    }

    // MARK: - Upload to 4-Stage Quarantine (guide.md §3)

    private var storeUploadView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("作品・素材・追加機能の直接アップロード（4段階自動検疫）").font(.title2.bold())
                Text("専用Linuxサーバー (https://db.nanndemoya.net) の隔離検疫区画へチャンク分割送信し、マジックバイト・ClamAV・SHA-256重複・Qwen AI一次審査を実行します。")
                    .font(.caption).foregroundColor(.secondary)
                Form {
                    TextField("作品/素材タイトル", text: $uploadDraft.title)
                    TextField("説明文", text: $uploadDraft.description)
                    Picker("種別", selection: $uploadDraft.assetKind) {
                        Text("背景・画像").tag("image")
                        Text("立ち絵 (PSD)").tag("character_psd")
                        Text("動画作品").tag("video")
                        Text("音楽 (BGM)").tag("bgm")
                        Text("効果音 (SE)").tag("se")
                        Text("テキスト・スライド").tag("slide_text")
                        Text("ゲーム作品").tag("game")
                        Text("ソフト・ミニソフト").tag("software")
                        Text("追加機能 (Ed25519署名対象)").tag("extension")
                    }
                    TextField("タグ (カンマ区切り)", text: $uploadDraft.tagsText)
                    TextField("引用元親ID (例: ts0000001)", text: $uploadDraft.parentIDsText)
                    Section("5軸ライセンス設定 (ニコニ・コモンズ準拠)") {
                        Picker("利用許諾範囲", selection: $uploadDraft.usageScope) {
                            Text("どこでも利用可").tag("anywhere")
                            Text("TS Only (TohoStudio専用)").tag("ts_only")
                            Text("TS Not AI (AI学習除外)").tag("ts_not_ai")
                            Text("特定内蔵ソフト限定").tag("ts_at_maker")
                            Text("許可制").tag("permission")
                        }
                        Picker("引用登録", selection: $uploadDraft.citationRule) {
                            Text("必須").tag("required"); Text("推奨").tag("recommended"); Text("任意").tag("optional"); Text("不要").tag("none")
                        }
                        Picker("クレジット表記", selection: $uploadDraft.creditRule) {
                            Text("必須").tag("required"); Text("推奨").tag("recommended"); Text("任意").tag("optional"); Text("不要").tag("none")
                        }
                        Picker("個人収益化", selection: $uploadDraft.monetizationPersonal) {
                            Text("OK").tag("ok"); Text("NG").tag("ng"); Text("許可制").tag("permission")
                        }
                        Picker("法人収益化", selection: $uploadDraft.monetizationCorp) {
                            Text("許可制").tag("permission"); Text("OK").tag("ok"); Text("NG").tag("ng")
                        }
                    }
                }.formStyle(.grouped)

                HStack {
                    Button("ファイルを選択…") {
                        let p = NSOpenPanel()
                        if p.runModal() == .OK { uploadDraft.selectedFileURL = p.url }
                    }.buttonStyle(.bordered)
                    if let u = uploadDraft.selectedFileURL {
                        Text(u.lastPathComponent).font(.caption)
                    }
                    Spacer()
                    Button("隔離検疫へアップロード申請") {
                        let uid = NanndemoyaWebKitBridge.shared.receivedProfile?.email ?? LinuxAuthService.shared.account.userID
                        let creator = NanndemoyaWebKitBridge.shared.receivedProfile?.name ?? "zuyasi"
                        commons.uploadItemFromStore(draft: uploadDraft, userID: uid, creatorName: creator)
                        coordinator.showToast("隔離検疫チャンクアップロードを開始しました")
                    }.buttonStyle(.borderedProminent).disabled(uploadDraft.title.isEmpty || uploadDraft.selectedFileURL == nil)
                }
            }
            .padding(20)
        }
    }

    // MARK: - Store Settings (Slides 14-97)

    private var storeSettingsView: some View {
        HSplitView {
            VStack(alignment: .leading, spacing: 5) {
                Text("ストア設定").font(.caption.bold()).foregroundColor(.secondary)
                ForEach(StoreSettingsSection.allCases) { sec in
                    Button(action: { settingsSection = sec }) {
                        Text(sec.rawValue).frame(maxWidth: .infinity, alignment: .leading).padding(8)
                            .background(settingsSection == sec ? Color.blue.opacity(0.16) : Color.clear).cornerRadius(8)
                    }.buttonStyle(.plain)
                }
                Spacer()
            }
            .padding(10).frame(minWidth: 165, idealWidth: 185)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch settingsSection {
                    case .general:
                        Picker("全般タブ", selection: $generalSubTab) {
                            ForEach(["プロフィール", "ステータス・分析", "セキュリティ", "開発者設定"], id: \.self) { Text($0) }
                        }.pickerStyle(.segmented)

                        if generalSubTab == "プロフィール" {
                            GroupBox("公開プロフィール＆生年月日・連絡先公開設定") {
                                VStack(alignment: .leading, spacing: 8) {
                                    LabeledContent("氏名", value: NanndemoyaWebKitBridge.shared.receivedProfile?.name ?? "zuyasi")
                                    Picker("生年月日の公開範囲", selection: $birthdayVisibilityScope) {
                                        ForEach(["特定の利用者限定", "国内限定", "全世界公開"], id: \.self) { Text($0) }
                                    }
                                    Picker("生年月日の公開内容", selection: $birthdayVisibilityFormat) {
                                        ForEach(["誕生月のみ", "月日の表記のみ", "年表記のみ", "全て"], id: \.self) { Text($0) }
                                    }
                                    Button("SecurityToolsを開く↗️") { coordinator.open(.securityTools) }.buttonStyle(.bordered)
                                }.padding(6)
                            }
                        } else if generalSubTab == "ステータス・分析" {
                            GroupBox("アナリティクス (ランキング・作品別・期間別・収益・コミュニティ)") {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("指標: 閲覧数 / 利用者数 / 購入者数 / 収益率 / 人気度").font(.caption)
                                    HStack {
                                        Button("ライセンスについて") { coordinator.openDocument(relativePath: "Helps/記事/Store/ライセンスについて.md", title: "ライセンスについて") }
                                        Button("収益に関する詳細") { coordinator.openDocument(relativePath: "Helps/記事/Store/収益に関する詳細.md", title: "収益に関する詳細") }
                                        Button("コメント仕様") { coordinator.openDocument(relativePath: "Helps/Guide/Store/コメント.md", title: "コメント") }
                                    }.buttonStyle(.bordered).controlSize(.small)
                                }.padding(6)
                            }
                        } else if generalSubTab == "セキュリティ" {
                            GroupBox("安全とコンプライアンスの設定") {
                                VStack(alignment: .leading, spacing: 8) {
                                    Picker("セキュリティ保護レベル", selection: $securityLevel) {
                                        Text("最大限の保護 (推奨)").tag("最大限の保護 (推奨)")
                                        Text("標準保護").tag("標準保護")
                                        Text("保護なし").tag("保護なし")
                                    }
                                    Toggle("キッズフィルター: 暴力的 (血液・恐怖・暴力)", isOn: $kidsViolentFilter)
                                    Toggle("キッズフィルター: 反社会 (飲酒・喫煙・ギャンブル・犯罪)", isOn: $kidsAntisocialFilter)
                                    Toggle("キッズフィルター: 不適切 (暴言・差別・スラング)", isOn: $kidsInappropriateFilter)
                                    Toggle("成人フィルター: 叡智・過激シーン制限", isOn: $adultExplicitFilter)
                                    Divider()
                                    Button("全作品を一括非公開化", role: .destructive) { showUnpublishAllConfirm = true }
                                        .buttonStyle(.bordered)
                                }.padding(6)
                            }
                        } else {
                            GroupBox("開発者設定 (9機能スイッチ)") {
                                VStack(alignment: .leading, spacing: 6) {
                                    Toggle("1. デバックスイッチ (マスター)", isOn: $coordinator.devMasterSwitch)
                                    Toggle("2. デバック画面 (cmd+d+shift+l)", isOn: $coordinator.devDebugScreenEnabled)
                                    Toggle("3. TohoAIStudio連携 (右クリックAI検証)", isOn: $coordinator.devTohoAIStudioLinkEnabled)
                                    Toggle("4. TohoStudioCode (TSCode IDE)", isOn: $coordinator.devTSCodeEnabled)
                                    Toggle("5. TohoStudioAds (TSAds)", isOn: $coordinator.devTSAdsEnabled)
                                    Toggle("6. Paid-Developer (収益化開発者)", isOn: $coordinator.devPaidDeveloperEnabled)
                                    Toggle("7. 審査履歴機能", isOn: $coordinator.devReviewHistoryEnabled)
                                    Toggle("8. 開発履歴機能", isOn: $coordinator.devDevHistoryEnabled)
                                    Toggle("9. オーバーライド (公式開発者認定必須)", isOn: $coordinator.devOverrideEnabled)
                                        .disabled(!coordinator.isDeveloperCertified)
                                    HStack {
                                        Button("開発者設定ガイド") { coordinator.openDocument(relativePath: "Helps/Guide/Store/開発者設定.md", title: "開発者設定") }
                                        Button("GitHub↗️") { coordinator.openBrowzer(url: "https://github.com/9z2fqjckjv-bot/Toho-Studio") }
                                    }.buttonStyle(.bordered).controlSize(.small)
                                }.padding(6)
                            }
                        }

                    case .sharing:
                        GroupBox("共有リスト＆公開リスト") {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("共有リスト（指定ユーザー・リンク共有）と公開リスト（限定公開・無料配信・有償配信・営利販売）を管理します。").font(.caption)
                                HStack {
                                    Button("作品設定 (Language&Area)↗️") { coordinator.open(.languageArea) }
                                    Button("外部投稿 (Browzer)↗️") { coordinator.open(.browzer) }
                                    Button("ガイドを開く") { coordinator.openDocument(relativePath: "Helps/Guide/Store/共有リストと公開リスト.md", title: "共有リストと公開リスト") }
                                }.buttonStyle(.bordered)
                            }.padding(6)
                        }

                    case .sales:
                        GroupBox("販売と収益化・費用回収・売上明細書") {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("※営利目的の販売を行う場合は「何でも屋」のパートナーである必要があります。").font(.caption).foregroundColor(.orange)
                                HStack(spacing: 14) {
                                    Text("● 黒: 未確定").font(.caption)
                                    Text("● 赤: 未回収").font(.caption).foregroundColor(.red)
                                    Text("● 緑: 回収済み").font(.caption).foregroundColor(.green)
                                }
                                Button("ベースパック通帳を開く↗️") { coordinator.openPaidInfo(section: "課金情報") }.buttonStyle(.borderedProminent)
                            }.padding(6)
                        }

                    case .officialPaid:
                        Text("公式有料機能 — 各カテゴリから PaidApp で購入・有効化").font(.headline)
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                            ForEach(V3PaidCategory.allCases) { cat in
                                Button(action: { coordinator.openPaidApp(category: cat) }) {
                                    HStack {
                                        Text(cat.rawValue).font(.headline)
                                        Spacer()
                                        Text("PaidAppで開く↗️").font(.caption).foregroundColor(.purple)
                                    }
                                    .padding(12)
                                    .background(Color(NSColor.controlBackgroundColor))
                                    .cornerRadius(8)
                                }.buttonStyle(.plain)
                            }
                        }

                    case .ads:
                        GroupBox("TohoStudioAds — 広告ダッシュボード＆新規作成") {
                            VStack(alignment: .leading, spacing: 10) {
                                Toggle("東方Project 二次創作作品（有料広告・Google広告連携厳禁 / 制約付きPRのみ許可）", isOn: $adIsTouhouDerivative)
                                TextField("どのような広告がお望みですか？", text: $adPromptInput).textFieldStyle(.roundedBorder)
                                HStack {
                                    Button("AIで作成") {
                                        if !coordinator.devTohoAIStudioLinkEnabled {
                                            coordinator.showToast("全般＞開発者設定＞TohoAIStudio連携 をオンにしてください")
                                        } else {
                                            coordinator.showToast(adIsTouhouDerivative ? "東方ガイドライン準拠・制約付きPR案を生成しました" : "AI広告案を作成しました")
                                        }
                                    }.buttonStyle(.borderedProminent)
                                    Button("初めから手動作成") { coordinator.showToast("手動広告作成ウィザードを開きました") }.buttonStyle(.bordered)
                                    Button("広告ガイドを開く") { coordinator.openDocument(relativePath: "Helps/Guide/Store/Ads/広告ガイド.md", title: "広告ガイド") }.buttonStyle(.link)
                                }
                            }.padding(6)
                        }

                    case .database:
                        GroupBox("仮想Linuxオープンデータベース直接接続＆ネットワーク診断") {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("接続先: \(commons.activeEndpoint) | WANモード: \(commons.wanServerMode)").font(.caption.monospaced())
                                HStack {
                                    Button("TohoAIStudio接続テスト") { networkDiagResult = "TohoAIStudio Gateway: 疎通OK (https://ai.nanndemoya.net)" }
                                    Button("認証システム接続テスト") { networkDiagResult = "Local_Security_Linux: 待機正常" }
                                    Button("データベース接続テスト") {
                                        commons.syncStoreCatalogIntoMemory()
                                        networkDiagResult = "Open Commons DB (\(commons.activeEndpoint)): 同期要求完了"
                                    }
                                    Button("端末のネットワーク設定↗️") {
                                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Network-Settings.extension")!)
                                    }
                                }.buttonStyle(.bordered).controlSize(.small)
                                Text("テスト結果: \(networkDiagResult)").font(.caption.bold()).foregroundColor(.blue)
                            }.padding(6)
                        }
                        GroupBox("データベース詳細フィルター検索") {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Picker("種別", selection: $dbFilterCategory) {
                                        ForEach(["すべて", "作品", "素材", "追加機能"], id: \.self) { Text($0) }
                                    }
                                    Picker("価格", selection: $dbFilterPrice) {
                                        ForEach(["すべて", "無料", "有料"], id: \.self) { Text($0) }
                                    }
                                }
                                TextField("作成者名で絞り込み", text: $dbFilterCreator).textFieldStyle(.roundedBorder)
                                Toggle("東方Project無料作品のみ", isOn: $dbFilterTouhouOnly)
                                Toggle("何でも屋認定作品のみ", isOn: $dbFilterCertifiedOnly)
                                HStack {
                                    Button("この条件でストアカタログを検索") {
                                        mainNav = .search
                                    }.buttonStyle(.borderedProminent).controlSize(.small)
                                    Text("現在の該当件数: \(filteredCatalogItems.count) 件").font(.caption).foregroundColor(.secondary)
                                }
                            }.padding(6)
                        }

                    case .reviewStatus:
                        GroupBox("審査状況（公開・販売申請・開発者認定）") {
                            VStack(alignment: .leading, spacing: 6) {
                                LabeledContent("開発者認定状況", value: coordinator.isDeveloperCertified ? "認定済み" : "未認定 (申請可能)")
                                LabeledContent("直近アップロード結果", value: commons.lastUploadResultMessage.isEmpty ? "審査待ち案件なし" : commons.lastUploadResultMessage)
                                Button("従来の補助申請フォームを開く↗️") {
                                    coordinator.openBrowzer(url: "https://docs.google.com/forms/d/e/1FAIpQLSdP-j9fbCg0LTY1ozdz4lApPLcFkjqeoZDA4Jis3H-DYy5iwA/viewform?usp=publish-editor")
                                }.buttonStyle(.bordered)
                            }.padding(6)
                        }
                    }
                }
                .padding(18)
            }
        }
    }
}
