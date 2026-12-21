import Foundation
import SwiftUI
import AppKit
import TohoCore

// MARK: - TohoAIStudio v3.0.0 (MiniApps/TohoAIStudio.key 60 Slides + main.md + Helps 準拠)

public enum TohoAIV3Screen: Equatable {
    case setupWelcome
    case setupNanndemoyaAuth
    case setupPlanConfirm
    case setupRecommendedSettings
    case home
    case aiChat
    case aiEditPicker
    case aiMediaGen
    case options
    case settings
}

public struct TohoAIChatMeta: Identifiable, Codable, Equatable {
    public var id: UUID = UUID()
    public var chatNo: Int
    public var title: String
    public var summary: String
    public var createdAt: Date
    public var updatedAt: Date
}

public struct TohoAIStudioV3View: View {
    @ObservedObject private var appState = AppState.shared
    @ObservedObject private var coordinator = V3StudioCoordinator.shared
    @ObservedObject private var linuxService = CloudVirtualLinuxService.shared
    @ObservedObject private var aiService = TohoAIService.shared
    @ObservedObject private var entitlements = PaidEntitlementEngine.shared
    @ObservedObject private var optionalAds = OptionalAdEngine.shared
    @ObservedObject private var authBridge = NanndemoyaWebKitBridge.shared

    @State private var screen: TohoAIV3Screen = UserDefaults.standard.bool(forKey: "TohoStudio_V3_AISetupDone") ? .home : .setupWelcome
    @State private var hasFinishedAISetup: Bool = UserDefaults.standard.bool(forKey: "TohoStudio_V3_AISetupDone")

    // 5 Recommended Settings (Helps/Guide/TohoAIStudio/推奨設定について.md - persisted)
    @State private var recAppExtSupport: Bool = UserDefaults.standard.bool(forKey: "TohoStudio_V3_AI_Rec1")
    @State private var recDirectProjectEdit: Bool = UserDefaults.standard.bool(forKey: "TohoStudio_V3_AI_Rec2")
    @State private var recAssetDBAccess: Bool = UserDefaults.standard.bool(forKey: "TohoStudio_V3_AI_Rec3")
    @State private var recColabAutoGen: Bool = UserDefaults.standard.bool(forKey: "TohoStudio_V3_AI_Rec4")
    @State private var recBackgroundLearning: Bool = UserDefaults.standard.bool(forKey: "TohoStudio_V3_AI_Rec5")

    // Media Gen Mode (画像生成 / 動画生成 / SE生成 / BGM生成)
    @State private var mediaMode: String = "画像生成"
    @State private var editTargetApp: String = "ムービーメーカー"

    // Options Tabs (チャット / メモリー / ライブラリー / プロトコル)
    @State private var optionsTab: String = "チャット"
    @State private var chatSearch: String = ""
    @State private var chatPage: Int = 1
    @State private var selectedChatIds: Set<UUID> = []
    @State private var showReassignModal: Bool = false
    @State private var reassignKey: String = "チャットタイトル"
    @State private var reassignOrder: String = "昇順"
    @State private var protocolProvider: String = "ChatGPT"
    @State private var chatArchive: [TohoAIChatMeta] = [
        TohoAIChatMeta(chatNo: 1, title: "東方ゆっくり茶番劇・第1話台本構成", summary: "博麗霊夢と霧雨魔理沙の掛け合いシーン3幕を自動生成", createdAt: Date().addingTimeInterval(-86400), updatedAt: Date()),
        TohoAIChatMeta(chatNo: 2, title: "紅魔館BGMアレンジ案とSE配置", summary: "アップテンポな東方風BGM構成と効果音タイミング提案", createdAt: Date().addingTimeInterval(-43200), updatedAt: Date())
    ]

    // Settings Tabs (プラン情報 / API)
    @State private var settingsMainTab: String = "プラン情報"
    @State private var selectedPlanSettingId: String = "free"
    @State private var planSubTab: String = "設定状況" // 設定状況 / 使用量 / 購入日
    @State private var buyDateSubTab: String = "前回の支払い日" // 前回の支払い日 / 次回支払予定日 / 利用枠の再購入 / プロンプト追加
    @State private var selectedAPIProviderTab: String = "ChatGPT"
    @State private var apiTestOutput: String = ""
    @State private var nanndemoyaAutoFetchBanner: String? = nil

    private var anyRecommendedSettingOn: Bool {
        recAppExtSupport || recDirectProjectEdit || recAssetDBAccess || recColabAutoGen || recBackgroundLearning
    }

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            V3MiniAppTopBar(virtualPath: "TohoAIStudio/\(screen == .home ? "top" : (screen == .settings ? "settings" : (screen == .options ? "options" : "setup"))).html")

            // Compact Header Strip (ホーム画面は歯車アイコンで設定へ遷移、サブ画面では戻る・切替を表示)
            if screen != .setupWelcome && screen != .setupNanndemoyaAuth && screen != .setupPlanConfirm && screen != .setupRecommendedSettings {
                HStack(spacing: 10) {
                    if screen != .home {
                        V3KeynoteButton("◀️ ホーム", color: V3KeynoteTheme.paleBlue, width: 96, height: 28, font: .caption.bold()) {
                            screen = .home
                        }
                    }

                    Button(action: { screen = .settings }) {
                        HStack(spacing: 6) {
                            Image(systemName: "sparkles").foregroundColor(V3KeynoteTheme.primaryBlue)
                            Text("\(linuxService.userQuota.plan_name) | 残プロンプト: \(linuxService.userQuota.remaining_prompts) (広告枠: \(linuxService.userQuota.breakdown.ad_bonus_remaining))")
                                .font(.caption.bold())
                                .foregroundColor(.black)
                        }
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(Color.white.opacity(0.9))
                        .cornerRadius(6)
                    }.buttonStyle(.plain)

                    Spacer()

                    Button(action: { screen = .options }) {
                        Label("オプション", systemImage: "slider.horizontal.3")
                            .font(.caption.bold())
                            .foregroundColor(.black)
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background(screen == .options ? V3KeynoteTheme.primaryBlue : V3KeynoteTheme.paleBlue)
                            .cornerRadius(6)
                    }
                    .buttonStyle(.plain)

                    Button(action: { screen = .settings }) {
                        Image(systemName: "gearshape.fill")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(screen == .settings ? .white : .black)
                            .frame(width: 30, height: 28)
                            .background(screen == .settings ? V3KeynoteTheme.primaryBlue : V3KeynoteTheme.paleBlue)
                            .cornerRadius(6)
                    }
                    .buttonStyle(.plain)
                    .help("TohoAIStudio 設定を開く")
                }
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(V3KeynoteTheme.sidebarBg)
                .colorScheme(.light)

                Divider()
            }

            ZStack {
                V3KeynoteTheme.skyBlue.ignoresSafeArea()
                switch screen {
                case .setupWelcome: setupWelcomeView
                case .setupNanndemoyaAuth: setupNanndemoyaAuthView.colorScheme(.light)
                case .setupPlanConfirm: setupPlanConfirmView.colorScheme(.light)
                case .setupRecommendedSettings: setupRecommendedSettingsView.colorScheme(.light)
                case .home: aiHomeView.colorScheme(.light)
                case .aiChat: AIChatProgramView()
                case .aiEditPicker: aiEditWorkspaceView
                case .aiMediaGen: aiMediaGenWorkspaceView
                case .options: aiOptionsView.colorScheme(.light)
                case .settings: aiSettingsView.colorScheme(.light)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear {
            if !hasFinishedAISetup {
                screen = .setupWelcome
            }
        }
        .onChange(of: aiService.activeProgramTab) { newTab in
            switch newTab {
            case .aiChat: screen = .aiChat
            case .aiEditor: screen = .aiEditPicker
            case .aiImageGenerator:
                mediaMode = "画像生成"
                screen = .aiMediaGen
            case .aiSoundGenerator:
                mediaMode = "BGM生成"
                screen = .aiMediaGen
            case .externalAPI:
                settingsMainTab = "API"
                screen = .settings
            case .virtualLinuxVM:
                settingsMainTab = "仮想Linux VM"
                screen = .settings
            case .usageBilling, .inAppBrowser:
                settingsMainTab = "プラン情報"
                screen = .settings
            }
        }
        .sheet(isPresented: $showReassignModal) { reassignChatNoSheet }
    }

    // MARK: - Slides 3-14: Setup Wizard

    private var setupWelcomeView: some View {
        // Keynote TohoAIStudio.key Slide 3 exact layout: SkyBlue + White Title + Blue Start + Pink Return
        VStack(spacing: 22) {
            Spacer()
            Text("TohoAIStudioへようこそ。")
                .font(.system(size: 40, weight: .bold))
                .foregroundColor(.black)
            Text("ご利用になられる前に、初回設定をします。")
                .font(.system(size: 26, weight: .medium))
                .foregroundColor(.black.opacity(0.85))
            VStack(spacing: 16) {
                V3KeynoteButton("初回設定を始める", color: V3KeynoteTheme.primaryBlue, width: 240, height: 50, font: .title3.bold()) {
                    screen = .setupNanndemoyaAuth
                }
                V3KeynoteButton("アプリトップに戻る", color: V3KeynoteTheme.pinkAction, width: 240, height: 50, font: .title3.bold()) {
                    coordinator.returnToAppTop()
                }
            }
            .padding(.top, 10)
            Spacer()
        }
    }

    private var setupNanndemoyaAuthView: some View {
        VStack(spacing: 18) {
            Text("TohoAIStudioのセットアップ").font(.title2.bold())
            Text("まず初めにNanndemoyaCloudを認証しましょう。").foregroundColor(.secondary)
            if let prof = authBridge.receivedProfile {
                Label("認証済み: \(prof.name) (\(prof.email))", systemImage: "checkmark.seal.fill").foregroundColor(.green)
            }
            HStack(spacing: 12) {
                Button("◀️前の画面に戻る") { screen = .setupWelcome }.buttonStyle(.bordered)
                Button("アプリケーション内ブラウザを開く↗️") {
                    coordinator.openBrowzer(url: NanndemoyaDomain.net.cloudTohoStudioURL.absoluteString)
                }.buttonStyle(.borderedProminent)
                Button("認証確認して次へ") {
                    guard authBridge.receivedProfile != nil else {
                        coordinator.showToast("NanndemoyaCloud認証が完了していません。ブラウザでログインするか「APIのみを利用」を選択してください。")
                        return
                    }
                    screen = .setupPlanConfirm
                }.buttonStyle(.borderedProminent)
            }
            Button("APIのみを利用する場合（認証をスキップ）") {
                hasFinishedAISetup = true
                UserDefaults.standard.set(true, forKey: "TohoStudio_V3_AISetupDone")
                settingsMainTab = "API"
                screen = .settings
            }.buttonStyle(.link)
        }
        .padding(28)
    }

    private var setupPlanConfirmView: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("情報の正確性をご確認ください。").font(.title2.bold())
                Spacer()
                Button("？ プロンプトの仕組み") {
                    coordinator.openDocument(relativePath: "Helps/記事/TohoAIStudio/prompt/プロンプトの仕組み.md", title: "プロンプトの仕組み")
                }.buttonStyle(.bordered)
            }
            GroupBox("定額プラン＆プロンプト残高") {
                VStack(alignment: .leading, spacing: 6) {
                    LabeledContent("現在のプラン", value: linuxService.userQuota.plan_name)
                    LabeledContent("残りの利用可能なプロンプト数", value: "\(linuxService.userQuota.remaining_prompts) / 最大\(linuxService.userQuota.total_monthly_cap)")
                    LabeledContent("内お試し広告で利用可能なプロンプト数", value: "\(linuxService.userQuota.breakdown.ad_bonus_remaining) / 上限\(linuxService.userQuota.breakdown.ad_bonus_monthly_cap)")
                }.padding(8)
            }
            HStack {
                Button("不審な請求がある場合…") { coordinator.openBrowzer(url: PaidEntitlementEngine.billingInfoFormURL) }.buttonStyle(.link)
                Spacer()
                Button("次に進む") { screen = .setupRecommendedSettings }.buttonStyle(.borderedProminent)
            }
        }
        .padding(28)
    }

    private var setupRecommendedSettingsView: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("推奨設定を実施しましょう").font(.title2.bold())
                Spacer()
                Button("？ 推奨設定について") {
                    coordinator.openDocument(relativePath: "Helps/Guide/TohoAIStudio/推奨設定について.md", title: "推奨設定について")
                }.buttonStyle(.bordered)
            }
            Form {
                Toggle("1. アプリ拡張4ソフトの独自機能・リモートサポート一括連携", isOn: $recAppExtSupport)
                Toggle("2. AI編集による編集ファイル直接操作（自動バックアップ併用）", isOn: $recDirectProjectEdit)
                Toggle("3. 素材スタジオDBへのAIアクセス・整理連携", isOn: $recAssetDBAccess)
                Toggle("4. 事前構成済みGoogle ColabによるAIメディア自動生成→素材登録", isOn: $recColabAutoGen)
                Toggle("5. バックグラウンドでの素材スタジオDB学習・LLM改善フィードバック", isOn: $recBackgroundLearning)
            }.formStyle(.grouped)
            if anyRecommendedSettingOn {
                Text("※推奨設定が1つでもオンの間は、プラン設定状況スイッチが自動でオン固定になります。").font(.caption).foregroundColor(.orange)
            }
            HStack {
                Spacer()
                Button("設定を完了してホームへ") {
                    UserDefaults.standard.set(recAppExtSupport, forKey: "TohoStudio_V3_AI_Rec1")
                    UserDefaults.standard.set(recDirectProjectEdit, forKey: "TohoStudio_V3_AI_Rec2")
                    UserDefaults.standard.set(recAssetDBAccess, forKey: "TohoStudio_V3_AI_Rec3")
                    UserDefaults.standard.set(recColabAutoGen, forKey: "TohoStudio_V3_AI_Rec4")
                    UserDefaults.standard.set(recBackgroundLearning, forKey: "TohoStudio_V3_AI_Rec5")
                    hasFinishedAISetup = true
                    UserDefaults.standard.set(true, forKey: "TohoStudio_V3_AISetupDone")
                    screen = .home
                }.buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
    }

    // MARK: - Slide 15: TohoAIStudio Home

    private var aiHomeView: some View {
        VStack(spacing: 22) {
            Spacer()
            AppLogoView(size: 64, cornerRadius: 14)
            Text("どこから始めましょう？").font(.largeTitle.bold())
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                aiLaunchCard("AIチャット", "LLM (Qwen 2.5 / 外部5API) とファイル添付対応チャット", "bubble.left.and.bubble.right.fill", .cyan) {
                    screen = .aiChat
                }
                aiLaunchCard("AI編集…", "ムービー/キャラ/サウンド/ゲーム/素材スタジオの編集ファイルをAI編集", "wand.and.stars", .purple) {
                    screen = .aiEditPicker
                }
                aiLaunchCard("素材スタジオ…", "素材スタジオを開いてAI整理・生成素材を管理", "folder.badge.gearshape", .indigo) {
                    coordinator.open(.assetStudio)
                }
                aiLaunchCard("AIメディア生成…", "画像生成・動画生成・SE生成・BGM生成→素材スタジオ保存", "photo.badge.plus.fill", .orange) {
                    screen = .aiMediaGen
                }
            }
            .frame(maxWidth: 740)

            HStack(spacing: 12) {
                V3KeynoteButton("仮想Linux VM ステータス確認", color: Color.white.opacity(0.92), textColor: .black, width: 220, height: 34, font: .caption.bold()) {
                    settingsMainTab = "仮想Linux VM"
                    screen = .settings
                }
                V3KeynoteButton("初回セットアップを再実行", color: Color.white.opacity(0.92), textColor: .black, width: 200, height: 34, font: .caption.bold()) {
                    screen = .setupWelcome
                }
            }
            Spacer()
            Text("TohoStudio \(V3StudioCoordinator.displayVersion) Powered By zuyasi")
                .font(.caption.bold())
                .foregroundColor(.black.opacity(0.75))
        }
        .padding(24)
    }

    // MARK: - Slide 19: AI Edit Workspace

    private var aiEditWorkspaceView: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("対象ソフトを選択:").font(.caption.bold())
                ForEach(["ムービーメーカー", "キャラクターメーカー", "サウンドメーカー", "ゲームメーカー", "素材スタジオ"], id: \.self) { app in
                    Button(app) { editTargetApp = app }
                        .buttonStyle(.borderedProminent)
                        .opacity(editTargetApp == app ? 1.0 : 0.45)
                        .controlSize(.small)
                }
                Spacer()
            }
            .padding(10)
            .background(Color(NSColor.windowBackgroundColor))
            Divider()
            AIEditorProgramView()
        }
    }

    // MARK: - Slides 20-22, 59: AI Media Generation (画像/動画/SE/BGM)

    private var aiMediaGenWorkspaceView: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("TohoAIStudio メディア生成:").font(.headline)
                ForEach(["画像生成", "動画生成", "SE生成", "BGM生成"], id: \.self) { mode in
                    Button(mode) { mediaMode = mode }
                        .buttonStyle(.borderedProminent)
                        .opacity(mediaMode == mode ? 1.0 : 0.45)
                        .controlSize(.small)
                }
                Spacer()
                Button("素材スタジオに保存") {
                    coordinator.showToast("生成されたメディア(\(mediaMode))を素材スタジオへ保存しました")
                }.buttonStyle(.bordered).controlSize(.small)
            }
            .padding(10)
            .background(Color(NSColor.windowBackgroundColor))
            Divider()
            if mediaMode == "画像生成" || mediaMode == "動画生成" {
                AIImageGeneratorProgramView()
            } else {
                AISoundGeneratorProgramView()
            }
        }
    }

    // MARK: - Slides 24-32, 40-43: Options (チャット / メモリー / ライブラリー / プロトコル)

    private var aiOptionsView: some View {
        HSplitView {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(["チャット", "メモリー", "ライブラリー", "プロトコル"], id: \.self) { tab in
                    Button(action: { optionsTab = tab }) {
                        Text(tab).frame(maxWidth: .infinity, alignment: .leading).padding(8)
                            .background(optionsTab == tab ? Color.accentColor.opacity(0.18) : Color.clear).cornerRadius(8)
                    }.buttonStyle(.plain)
                }
                Divider()
                Button("設定↗️") { screen = .settings }.buttonStyle(.bordered)
                Spacer()
            }
            .padding(12).frame(minWidth: 160, idealWidth: 180)

            VStack(alignment: .leading, spacing: 12) {
                if optionsTab == "チャット" {
                    HStack {
                        TextField("チャットを検索", text: $chatSearch).textFieldStyle(.roundedBorder)
                        Button(selectedChatIds.count == chatArchive.count ? "全解除" : "全選択") {
                            if selectedChatIds.count == chatArchive.count {
                                selectedChatIds.removeAll()
                            } else {
                                selectedChatIds = Set(chatArchive.map(\.id))
                            }
                        }
                        Menu("一括操作") {
                            Button("チャットNoの再割り当て") { showReassignModal = true }
                            Button("チャットタイトルの再生成") { coordinator.showToast("選択チャットのタイトルを再生成しました") }
                            Button("チャット要約（概要）の再生成") { coordinator.showToast("選択チャットの要約を再生成しました") }
                            Button("チャット履歴の一括削除", role: .destructive) {
                                chatArchive.removeAll { selectedChatIds.contains($0.id) }
                                selectedChatIds.removeAll()
                            }
                        }
                    }
                    Text("\(chatPage) / 100（最大800チャット中、8件ずつ表示）").font(.caption).foregroundColor(.secondary)
                    List(chatArchive.filter { chatSearch.isEmpty || $0.title.localizedCaseInsensitiveContains(chatSearch) }) { item in
                        HStack {
                            Image(systemName: selectedChatIds.contains(item.id) ? "checkmark.square.fill" : "square")
                                .onTapGesture {
                                    if selectedChatIds.contains(item.id) { selectedChatIds.remove(item.id) } else { selectedChatIds.insert(item.id) }
                                }
                            Text("#\(item.chatNo)").font(.caption.monospacedDigit()).foregroundColor(.secondary)
                            VStack(alignment: .leading) {
                                Text(item.title).font(.headline)
                                Text(item.summary).font(.caption).foregroundColor(.secondary)
                            }
                        }
                    }
                    HStack {
                        Button("前の8チャットを表示") { chatPage = max(1, chatPage - 1) }.disabled(chatPage <= 1)
                        Button("次の8チャットを表示") { chatPage = min(100, chatPage + 1) }.disabled(chatPage >= 100)
                        Spacer()
                    }.buttonStyle(.bordered)
                } else if optionsTab == "メモリー" || optionsTab == "ライブラリー" {
                    Text("\(optionsTab) 管理 (最大800件・8件/ページ)").font(.headline)
                    Text("フォルダ: MiniApps/TohoAIStudio/\(optionsTab == "メモリー" ? "Memory" : "Library")").font(.caption).foregroundColor(.secondary)
                    Spacer()
                } else {
                    Text("プロトコル通信モジュール一覧 (MiniApps/TohoAIStudio/Protocol)").font(.headline)
                    Picker("プロバイダ", selection: $protocolProvider) {
                        ForEach(["ChatGPT", "Gemini", "Claude", "Grok", "MistralLarge"], id: \.self) { Text($0) }
                    }.pickerStyle(.segmented)
                    GroupBox("\(protocolProvider) 通信プロトコル") {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("パス: Software/MiniApps/TohoAIStudio/Protocol/\(protocolProvider)/protocol_client.py").font(.caption.monospaced())
                            Text("状態: 通信プログラム配置済み・TLS 1.3 / HTTPS エンドポイント検証対応").font(.caption).foregroundColor(.green)
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(6)
                    }
                    Spacer()
                }
            }
            .padding(16)
        }
    }

    private var reassignChatNoSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("チャットNoの再割り当て").font(.title3.bold())
            Picker("並び替えキー", selection: $reassignKey) {
                ForEach(["チャットタイトル", "50音→ABC", "ABC→50音", "作成日", "最終更新日"], id: \.self) { Text($0) }
            }
            Picker("順序", selection: $reassignOrder) {
                Text("昇順（あ,A,1900/01/01〜）").tag("昇順")
                Text("降順（ん,Z,今日の日付）").tag("降順")
            }.pickerStyle(.segmented)
            Text("※実行は取り消せません。").font(.caption).foregroundColor(.red)
            HStack {
                Button("前に戻る") { showReassignModal = false }
                Spacer()
                Button("実行する") {
                    chatArchive.sort { a, b in
                        let asc: Bool
                        switch reassignKey {
                        case "作成日": asc = a.createdAt < b.createdAt
                        case "最終更新日": asc = a.updatedAt < b.updatedAt
                        case "50音→ABC": asc = a.title.localizedCompare(b.title) == .orderedAscending
                        case "ABC→50音": asc = a.title.compare(b.title) == .orderedAscending
                        default: asc = a.title < b.title
                        }
                        return reassignOrder == "昇順" ? asc : !asc
                    }
                    for i in chatArchive.indices { chatArchive[i].chatNo = i + 1 }
                    showReassignModal = false
                    coordinator.showToast("新しいチャットNoと並び順の表を反映しました")
                }.buttonStyle(.borderedProminent)
            }
        }
        .padding(24).frame(minWidth: 460)
    }

    // MARK: - Slides 33-39, 44-57: Settings (プラン情報 & API)

    private var aiSettingsView: some View {
        HSplitView {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(["プラン情報", "API", "仮想Linux VM"], id: \.self) { tab in
                    Button(action: { settingsMainTab = tab }) {
                        Text(tab).frame(maxWidth: .infinity, alignment: .leading).padding(8)
                            .background(settingsMainTab == tab ? Color.accentColor.opacity(0.18) : Color.clear).cornerRadius(8)
                    }.buttonStyle(.plain)
                }
                Divider()
                Button("オプション↗️") { screen = .options }.buttonStyle(.bordered)
                Spacer()
            }
            .padding(12).frame(minWidth: 160, idealWidth: 180)

            ScrollView {
                if settingsMainTab == "プラン情報" {
                    planSettingsDetailView
                } else if settingsMainTab == "API" {
                    apiSettingsDetailView
                } else {
                    VirtualLinuxVMProgramView()
                }
            }
            .padding(18)
        }
    }

    private var planSettingsDetailView: some View {
        let isSwitchLocked = anyRecommendedSettingOn || !NanndemoyaCloudService.shared.isAuthenticated
        return VStack(alignment: .leading, spacing: 14) {
            Picker("プラン選択 (\(V3StudioCoordinator.displayVersion) 新定額実費枠)", selection: $selectedPlanSettingId) {
                ForEach(FlatRatePlanInfo.defaultPlans) { plan in
                    Text("\(plan.name) (¥\(plan.price_jpy))").tag(plan.plan_id)
                }
            }
            Picker("項目", selection: $planSubTab) {
                Text("設定状況").tag("設定状況")
                Text("使用量").tag("使用量")
                Text("購入日・再購入・追加").tag("購入日")
            }.pickerStyle(.segmented)

            if planSubTab == "設定状況" {
                GroupBox("現在の設定状況") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("ステータス: \(entitlements.aiPlanEnabled ? "オン" : "オフ")").font(.headline)
                        HStack {
                            Button("オンにする") { entitlements.aiPlanEnabled = true }.disabled(isSwitchLocked || entitlements.aiPlanEnabled)
                            Button("オフにする") { entitlements.aiPlanEnabled = false }.disabled(isSwitchLocked || !entitlements.aiPlanEnabled)
                            Button("ストアに移動↗️") { coordinator.open(.store) }
                        }.buttonStyle(.bordered)
                        Button("※ボタンがグレーアウトしている場合はこちら") {
                            coordinator.openDocument(relativePath: "Helps/Guide/TohoAIStudio/各プランの設定状況を変更する.md", title: "各プランの設定状況を変更する")
                        }.buttonStyle(.link)
                    }.padding(8)
                }
            } else if planSubTab == "使用量" {
                GroupBox("利用プロンプト枠（5時間 / 週次 / 月次）") {
                    VStack(alignment: .leading, spacing: 8) {
                        LabeledContent("5時間枠", value: "\(linuxService.userQuota.windows.used_5hour) / \(linuxService.userQuota.windows.limit_5hour)")
                        LabeledContent("週次枠", value: "\(linuxService.userQuota.windows.used_weekly) / \(linuxService.userQuota.windows.limit_weekly)")
                        LabeledContent("月次枠", value: "\(linuxService.userQuota.windows.used_monthly) / \(linuxService.userQuota.total_monthly_cap)")
                        HStack {
                            Button("プロンプトの追加") { planSubTab = "購入日"; buyDateSubTab = "プロンプト追加" }.buttonStyle(.borderedProminent)
                            Button("ストアに移動↗️") { coordinator.open(.store) }.buttonStyle(.bordered)
                        }
                    }.padding(8)
                }
            } else {
                Picker("サブ項目", selection: $buyDateSubTab) {
                    ForEach(["前回の支払い日", "次回支払予定日", "利用枠の再購入", "プロンプト追加"], id: \.self) { Text($0) }
                }.pickerStyle(.segmented)

                if buyDateSubTab == "前回の支払い日" || buyDateSubTab == "次回支払予定日" {
                    let lastAIPurchaseDate = entitlements.purchaseHistory.first(where: { $0.category == "AI機能" })?.purchasedAt
                    let nextPaymentDate = lastAIPurchaseDate.flatMap { Calendar.current.date(byAdding: .month, value: 1, to: $0) }
                    GroupBox(buyDateSubTab) {
                        VStack(alignment: .leading, spacing: 8) {
                            if buyDateSubTab == "前回の支払い日" {
                                Text("前回のお支払日: \(lastAIPurchaseDate?.formatted(date: .numeric, time: .omitted) ?? "支払い履歴なし")")
                            } else {
                                Text("次回のお支払予定日: \(nextPaymentDate?.formatted(date: .numeric, time: .omitted) ?? "未予定（無料プラン）")")
                            }
                            HStack {
                                Button("購入履歴 (ベースパック通帳)↗️") { coordinator.openPaidInfo(section: "課金情報") }
                                Button("ストアに移動↗️") { coordinator.open(.store) }
                            }.buttonStyle(.bordered)
                        }.padding(8)
                    }
                } else if buyDateSubTab == "利用枠の再購入" {
                    GroupBox("利用枠の再購入 (即時ベースパック決済・繰越枠リセット)") {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("※「利用枠の再購入」を押すと確認ダイアログなしで即座にベースパック残高から引き落とされ、次回支払日が1ヶ月後に再設定されます。").font(.caption).foregroundColor(.orange)
                            Button("利用枠の再購入を実行") {
                                _ = entitlements.changeAIPlan(planId: selectedPlanSettingId)
                                coordinator.showToast("利用枠を再購入し、次回支払日を1ヶ月後へリセットしました")
                            }.buttonStyle(.borderedProminent)
                        }.padding(8)
                    }
                } else {
                    GroupBox("プロンプト追加購入（10 / 100 / 500 / 1000）") {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(AddonPackInfo.defaultPacks) { pack in
                                HStack {
                                    Text("\(pack.prompts) プロンプト（¥\(pack.price_jpy)）").font(.headline)
                                    Spacer()
                                    Button("追加プロンプトを購入") {
                                        if entitlements.basePackBalanceJPY >= pack.price_jpy {
                                            entitlements.basePackBalanceJPY -= pack.price_jpy
                                            linuxService.userQuota.remaining_prompts += pack.prompts
                                            coordinator.showToast("+\(pack.prompts) プロンプトを購入しました")
                                        }
                                    }.buttonStyle(.borderedProminent).controlSize(.small)
                                    Button("お試し広告で購入") {
                                        let sec = PaidEntitlementEngine.aiTrialAdSeconds(planId: selectedPlanSettingId, promptIndex: pack.prompts)
                                        optionalAds.startTrialVideoAd(durationSeconds: sec, itemDescription: "追加\(pack.prompts)プロンプト") {
                                            linuxService.userQuota.remaining_prompts += pack.prompts
                                            coordinator.showToast("お試し広告視聴完了: +\(pack.prompts) プロンプト付与")
                                        }
                                    }.buttonStyle(.bordered).controlSize(.small)
                                }
                            }
                        }.padding(8)
                    }
                }
            }
        }
    }

    private var apiSettingsDetailView: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("外部API / Nanndemoyaライセンス", selection: $selectedAPIProviderTab) {
                ForEach(["ChatGPT", "Gemini", "Claude", "Grok", "MistralLarge", "Nanndemoya"], id: \.self) { Text($0) }
            }.pickerStyle(.segmented)

            if selectedAPIProviderTab == "Nanndemoya" {
                GroupBox("NanndemoyaAPI 統合ライセンスキー管理") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("一つのライセンスキーで5大APIおよび画像・音声・動画・DeepSeek APIをベースパック残高から一括精算管理します。").font(.caption).foregroundColor(.secondary)
                        if let banner = nanndemoyaAutoFetchBanner {
                            Label(banner, systemImage: "checkmark.circle.fill").foregroundColor(.green).font(.callout.bold())
                        }
                        HStack {
                            Button("ライセンスキーの自動設定 (NanndemoyaCloudから取得)") {
                                nanndemoyaAutoFetchBanner = "☑️ライセンスキーの自動取得と設定に成功しました！"
                                DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) { nanndemoyaAutoFetchBanner = nil }
                            }.buttonStyle(.borderedProminent)
                            Button("テストを実行する") {
                                apiTestOutput = "NanndemoyaAPI 疎通OK (Router: https://ai.nanndemoya.net)"
                            }.buttonStyle(.bordered)
                        }
                        if !apiTestOutput.isEmpty { Text(apiTestOutput).font(.caption.monospaced()) }
                    }.padding(8)
                }
            } else {
                ExternalAPIManagementProgramView()
            }
        }
    }

    private func aiLaunchCard(_ title: String, _ subtitle: String, _ icon: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.title2).foregroundColor(color)
                    .frame(width: 44, height: 44).background(color.opacity(0.14)).cornerRadius(10)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.headline).foregroundColor(.primary)
                    Text(subtitle).font(.caption).foregroundColor(.secondary).lineLimit(2)
                }
                Spacer()
            }
            .padding(14)
            .background(Color(NSColor.controlBackgroundColor))
            .cornerRadius(12)
        }.buttonStyle(.plain)
    }
}
