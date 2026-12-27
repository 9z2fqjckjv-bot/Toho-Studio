import Foundation
import SwiftUI
import AppKit

// MARK: - Official Toho-Studio v3.0.0 Application & MiniApp Roster (main.md / guide.md / main.key)

public enum V3AppCategory: String, Codable, CaseIterable {
    case baseSoftware = "内蔵ソフト"
    case miniApp = "ミニソフト"
    case paidProgram = "有料機能 (PaidProgram)"
}

public enum V3AppDestination: String, CaseIterable, Identifiable, Codable {
    // 6 Built-in Base Software (内蔵ソフト)
    case movieMaker = "ムービーメーカー"
    case characterMaker = "キャラクターメーカー"
    case soundMaker = "サウンドメーカー"
    case gameMaker = "ゲームメーカー"
    case slidesScenarioMaker = "スライド＆シナリオメーカー"
    case assetStudio = "素材スタジオ"

    // 11 MiniApps (ミニソフト)
    case tohoAIStudio = "TohoAIStudio"
    case store = "ストア"
    case cloudAlignment = "CloudAlignment"
    case storagePerformanceSaver = "Storage&PerformanceSaver"
    case languageArea = "Language&Area"
    case aquesTalk = "AquesTalk"
    case securityTools = "SecurityTools"
    case browzer = "Browzer"
    case policyChecker = "PolicyChecker"
    case rreseter = "Rreseter"
    case update = "Update"

    // Dedicated PaidProgram Launchers (その他タブ / ストアから起動)
    case paidApp = "PaidApp"
    case paidInfo = "Paid-Info"

    public var id: String { rawValue }

    public var category: V3AppCategory {
        switch self {
        case .movieMaker, .characterMaker, .soundMaker, .gameMaker, .slidesScenarioMaker, .assetStudio:
            return .baseSoftware
        case .paidApp, .paidInfo:
            return .paidProgram
        default:
            return .miniApp
        }
    }

    public static var baseSoftwares: [V3AppDestination] {
        [.movieMaker, .characterMaker, .soundMaker, .gameMaker, .slidesScenarioMaker, .assetStudio]
    }

    public static var miniApps: [V3AppDestination] {
        [.tohoAIStudio, .store, .cloudAlignment, .storagePerformanceSaver, .languageArea, .securityTools, .browzer, .policyChecker, .rreseter, .aquesTalk, .update]
    }

    public var iconName: String {
        switch self {
        case .movieMaker: return "film.stack"
        case .characterMaker: return "person.crop.artframe"
        case .soundMaker: return "waveform.circle.fill"
        case .gameMaker: return "gamecontroller.fill"
        case .slidesScenarioMaker: return "doc.richtext.fill"
        case .assetStudio: return "folder.badge.gearshape"
        case .tohoAIStudio: return "sparkles"
        case .store: return "bag.fill"
        case .cloudAlignment: return "icloud.and.arrow.up.fill"
        case .storagePerformanceSaver: return "gauge.with.dots.needle.67percent"
        case .languageArea: return "globe.asia.australia.fill"
        case .aquesTalk: return "mic.badge.plus"
        case .securityTools: return "lock.shield.fill"
        case .browzer: return "safari.fill"
        case .policyChecker: return "checkmark.seal.fill"
        case .rreseter: return "arrow.counterclockwise.circle.fill"
        case .update: return "arrow.down.circle.fill"
        case .paidApp: return "creditcard.fill"
        case .paidInfo: return "chart.bar.doc.horizontal.fill"
        }
    }

    public var accentColor: Color {
        switch self {
        case .movieMaker: return .blue
        case .characterMaker: return .pink
        case .soundMaker: return .purple
        case .gameMaker: return .orange
        case .slidesScenarioMaker: return .teal
        case .assetStudio: return .indigo
        case .tohoAIStudio: return .cyan
        case .store: return .green
        case .cloudAlignment: return .blue
        case .storagePerformanceSaver: return .mint
        case .languageArea: return .orange
        case .aquesTalk: return .red
        case .securityTools: return .yellow
        case .browzer: return .blue
        case .policyChecker: return .green
        case .rreseter: return .red
        case .update: return .teal
        case .paidApp: return .purple
        case .paidInfo: return .indigo
        }
    }

    public var folderName: String {
        switch self {
        case .movieMaker: return "MovieMaker"
        case .characterMaker: return "CharacterMaker"
        case .soundMaker: return "SoundMaker"
        case .gameMaker: return "GameMaker"
        case .slidesScenarioMaker: return "Slides&ScenarioMaker"
        case .assetStudio: return "AssetStudio"
        case .tohoAIStudio: return "MiniApps/TohoAIStudio"
        case .store: return "MiniApps/Store"
        case .cloudAlignment: return "MiniApps/CloudAlignment"
        case .storagePerformanceSaver: return "MiniApps/Storage&PerformanceSaver"
        case .languageArea: return "MiniApps/Language&Area"
        case .aquesTalk: return "MiniApps/AquesTalk"
        case .securityTools: return "MiniApps/SecurityTools"
        case .browzer: return "MiniApps/Browzer"
        case .policyChecker: return "MiniApps/PolicyChecker"
        case .rreseter: return "MiniApps/Rreseter"
        case .update: return "MiniApps/Update"
        case .paidApp, .paidInfo: return "PaidProgram"
        }
    }

    public var projectExtension: String? {
        switch self {
        case .movieMaker: return "tsmm"
        case .soundMaker: return "tssm"
        case .characterMaker: return "tscm"
        case .gameMaker: return "tsgm"
        case .slidesScenarioMaker: return "tsssm"
        default: return nil
        }
    }

    public var subtitle: String {
        switch self {
        case .movieMaker: return "Google Vids / FinalCutPro / PremierePro 準拠動画編集"
        case .characterMaker: return "PSDTool / PixelmatorPro / PhotoShop 準拠立ち絵・背景・テロップ制作"
        case .soundMaker: return "AquesTalk / LogicPro / Audition 準拠音声・楽譜・収録"
        case .gameMaker: return "Google Blockly + スライド + Unity/Unreal/Godot 書き出し"
        case .slidesScenarioMaker: return "Keynote / PowerPoint / Googleスライド＆シナリオ認識"
        case .assetStudio: return "全作品・編集ファイル・素材・クラウドの一元管理中枢"
        case .tohoAIStudio: return "仮想Linux LLM (Qwen 2.5) + 5大外部API + NanndemoyaAPI"
        case .store: return "オープンコモンズDB・作品公開・販売・有料機能・TSAds/TSCode"
        case .cloudAlignment: return "クラウド接続・データ移行・独自ストレージ・TimeMachine"
        case .storagePerformanceSaver: return "ストレージ削減・メモリ監視・フレームレート制御"
        case .languageArea: return "言語・校正機能同期・作品設定テンプレート・表現規制・幻想郷マップ"
        case .aquesTalk: return "AquesTalk1/2/10/AqKanji2Koe/Pi/ESP32/商用ライセンス管理"
        case .securityTools: return "全7認証サービス・ローカルセキュリティ・公開作品DB閲覧専用検索"
        case .browzer: return "Chromiumベース・パスキー対応アプリケーション内ブラウザ"
        case .policyChecker: return "利用規約・プライバシー・特商法・法規制・コンプライアンス定期監査"
        case .rreseter: return "作品・素材・有料機能・ミニソフト・認証システム・丸ごと初期化"
        case .update: return "GitHub最新リソース比較・自動ダウンロード・展開ビルド・データ移行"
        case .paidApp: return "TohoStudio-PaidApp 公式有料機能購入・管理・スーパーバンドル有効化"
        case .paidInfo: return "課金情報（ストア/公式）＆使用量（メモリ/ストレージ/AIプロンプト）"
        }
    }

    public var legacySoftwareModule: SoftwareModule? {
        switch self {
        case .movieMaker: return .movieMaker
        case .characterMaker: return .characterMaker
        case .soundMaker: return .soundMaker
        case .gameMaker: return .gameMaker
        case .slidesScenarioMaker: return .slideScenarioMaker
        case .assetStudio: return .materialStudio
        case .tohoAIStudio: return .tohoAIStudio
        default: return nil
        }
    }
}

// MARK: - Aspect Ratio & Editor Template Models

public enum V3AspectRatio: String, CaseIterable, Identifiable, Codable {
    case landscape = "横長 (16:9)"
    case portrait = "縦長 (9:16)"
    case square = "正方形 (1:1)"

    public var id: String { rawValue }

    public var ratioValue: CGFloat {
        switch self {
        case .landscape: return 16.0 / 9.0
        case .portrait: return 9.0 / 16.0
        case .square: return 1.0
        }
    }

    public var resolutionLabel: String {
        switch self {
        case .landscape: return "1920 × 1080"
        case .portrait: return "1080 × 1920"
        case .square: return "1080 × 1080"
        }
    }
}

public enum V3SaveDestination: String, CaseIterable, Identifiable, Codable {
    case local = "ローカル"
    case google = "Googleアカウント"
    case nanndemoyaCloud = "NanndemoyaCloud"
    case iCloud = "iCloud"
    case oneDrive = "OneDrive"
    case originalStorage = "独自ストレージ"
    case timeMachine = "TimeMachine"

    public var id: String { rawValue }
}

public enum V3OptionalAdMode: String, CaseIterable, Identifiable, Codable {
    case all = "全表示"
    case nanndemoya = "何でも屋"
    case store = "ストア"
    case hidden = "非表示"

    public var id: String { rawValue }

    public var description: String {
        switch self {
        case .all: return "全ての提供者の広告が表示されます（Google広告含む）"
        case .nanndemoya: return "何でも屋の宣伝やPRなどの広告のみが表示されます"
        case .store: return "公開中の作品や素材、追加機能のPRが表示されます"
        case .hidden: return "広告を非表示にし、アプリケーションロゴが表示されます"
        }
    }
}

public enum V3PaidCategory: String, CaseIterable, Identifiable, Codable {
    case adsFree = "広告フリー"
    case cloud = "クラウド"
    case addSupportedExtensions = "対応拡張子の追加"
    case aiFeature = "AI機能"
    case appExtension = "アプリ拡張"
    case superBundle = "スーパーバンドル"

    public var id: String { rawValue }
}

// MARK: - Work Settings Template (Language&Area 22-Step Wizard)

public struct V3WorkSettingsTemplate: Identifiable, Codable, Equatable {
    public var id: UUID = UUID()
    public var templateName: String
    public var stageSetting: String // 現代社会 / 幻想郷 / 手動入力
    public var worldviewType: String // 原作設定 / 独自キャラクター / 独自設定
    public var customWorldviewPath: String = ""
    public var creatorName: String
    // Video Posting Template
    public var enableVideoTemplate: Bool = true
    public var videoDefaultTitle: String = ""
    public var videoDefaultDescription: String = ""
    public var videoDefaultTags: String = "東方Project、二次創作、幻想入り"
    public var videoDefaultHashtags: String = "#Toho-Studio"
    public var videoCategory: String = "エンターテイメント（ゆっくり茶番劇）"
    public var seriesName: String = ""
    public var gameTitle: String = ""
    public var defaultVisibility: String = "非公開"
    // SNS Template
    public var enableSNSTemplate: Bool = true
    public var snsBody: String = ""
    public var snsURL: String = ""
    // Attribution Template
    public var enableCreditTemplate: Bool = true
    public var creditCreatorName: String = ""
    public var creditPortraitAuthor: String = "はるか"
    public var creditBackgroundSources: String = "ニコニココモンズ、Gemini"
    public var createdAt: Date = Date()

    public init(
        templateName: String,
        stageSetting: String = "幻想郷",
        worldviewType: String = "原作設定",
        creatorName: String = "zuyasi"
    ) {
        self.templateName = templateName
        self.stageSetting = stageSetting
        self.worldviewType = worldviewType
        self.creatorName = creatorName
        self.creditCreatorName = creatorName
    }
}

// MARK: - Expression Regulation Settings (Language&Area)

public struct V3ExpressionRegulations: Codable, Equatable {
    // 13 制約フィルター (Language&Area.key Slide 52 + main.md 7項目)
    public var sexualExpression: Bool = false
    public var violentExpressions: Bool = false
    public var bloodExpression: Bool = false
    public var reminder: Bool = true
    public var variantCharacter: Bool = false
    public var censoredMaskedText: Bool = true
    public var tropes: Bool = true
    public var hateSpeechFilter: Bool = true
    public var selfHarmFilter: Bool = true
    public var drugAlcoholFilter: Bool = false
    public var gamblingFilter: Bool = false
    public var politicalReligiousFilter: Bool = false
    public var copyrightStrictFilter: Bool = true
    // 4 表現方法 (単語変換 / 伏せ字 / 規制音 / テロップ)
    public var wordConversionEnabled: Bool = true
    public var maskedCharactersEnabled: Bool = true
    public var bleepSoundEnabled: Bool = true
    public var warningTelopEnabled: Bool = true

    public init() {}
}

// MARK: - Language & Proofreading Settings (Language&Area)

public struct V3LanguageSettings: Codable, Equatable {
    public var mediaPrimary: String = "日本語"
    public var mediaSub: String = "英語 (US)"
    public var appPrimary: String = "日本語"
    public var appSub: String = "英語 (US)"
    public var documentPrimary: String = "日本語"
    public var documentSub: String = "英語 (US)"
    public var checkerEnabled: Bool = false
    public var checkerPrimary: String = "日本語"
    public var checkerSub: String = "英語 (US)"
    public var checkerTohoAIStudioLink: Bool = false
    public var countryOrRegion: String = "日本"
    public var timeZoneIdentifier: String = "Asia/Tokyo (JST / UTC+9)"
    public var use24HourClock: Bool = true
    public var osAutoSynced: Bool = true
    public var customGensokyoMapPath: String = ""

    // Compatibility aliases for Language&Area / PolicyChecker UI bindings
    public var mediaMost: String { get { mediaPrimary } set { mediaPrimary = newValue } }
    public var appMost: String { get { appPrimary } set { appPrimary = newValue } }
    public var documentsMost: String { get { documentPrimary } set { documentPrimary = newValue } }
    public var documentsSub: String { get { documentSub } set { documentSub = newValue } }
    public var checkerMost: String { get { checkerPrimary } set { checkerPrimary = newValue } }
    public var countryOrArea: String { get { countryOrRegion } set { countryOrRegion = newValue } }
    public var timeZone: String { get { timeZoneIdentifier } set { timeZoneIdentifier = newValue } }
    public var use24HourFormat: Bool { get { use24HourClock } set { use24HourClock = newValue } }

    public init() {}
}

// MARK: - Menu Bar Shortcut & Right-Click Customization (guide.md cmd+m)

public struct V3ShortcutBinding: Identifiable, Codable, Equatable {
    public var id: String
    public var menuCategory: String
    public var title: String
    public var chordSequence: String // e.g. "cmd+f+n"
    public var enabledInRightClick: Bool
    public var movieMakerOnly: Bool

    public init(id: String, menuCategory: String, title: String, chordSequence: String, enabledInRightClick: Bool = false, movieMakerOnly: Bool = false) {
        self.id = id
        self.menuCategory = menuCategory
        self.title = title
        self.chordSequence = chordSequence
        self.enabledInRightClick = enabledInRightClick
        self.movieMakerOnly = movieMakerOnly
    }
}

// MARK: - Multi-Window & Multi-Tab Workspace Models

public enum V3WindowID {
    public static let moduleWorkspace = "TohoStudioV3ModuleWorkspace"
}

public struct V3WindowLaunchRequest: Codable, Hashable, Identifiable {
    public var id: UUID
    public var destination: V3AppDestination?

    public init(id: UUID = UUID(), destination: V3AppDestination? = nil) {
        self.id = id
        self.destination = destination
    }
}

public struct V3WorkspaceTab: Identifiable, Equatable {
    public let id: UUID
    public var destination: V3AppDestination?

    public init(id: UUID = UUID(), destination: V3AppDestination? = nil) {
        self.id = id
        self.destination = destination
    }

    public var title: String {
        destination?.rawValue ?? "アプリトップ"
    }

    public var iconName: String {
        destination?.iconName ?? "square.grid.2x2.fill"
    }

    public var accentColor: Color {
        destination?.accentColor ?? .blue
    }
}

/// Per-window independent workspace session supporting 1 software/mini-app per tab and multi-window simultaneous display.
public final class V3WorkspaceSession: ObservableObject, Identifiable {
    public let id: UUID = UUID()
    @Published public var tabs: [V3WorkspaceTab]
    @Published public var selectedTabID: UUID

    public init(initialDestination: V3AppDestination? = nil) {
        let initialTab = V3WorkspaceTab(destination: initialDestination)
        self.tabs = [initialTab]
        self.selectedTabID = initialTab.id
    }

    public var selectedTab: V3WorkspaceTab? {
        tabs.first(where: { $0.id == selectedTabID }) ?? tabs.first
    }

    public var activeDestination: V3AppDestination? {
        selectedTab?.destination
    }

    public var isShowingAppTop: Bool {
        activeDestination == nil
    }

    public var windowTitle: String {
        if let dest = activeDestination {
            return "\(dest.rawValue) — Toho-Studio \(V3StudioCoordinator.displayVersion)"
        }
        return "Toho-Studio \(V3StudioCoordinator.displayVersion)"
    }

    public func openInTab(_ destination: V3AppDestination, forceNewTab: Bool = false) {
        if !forceNewTab, let existing = tabs.first(where: { $0.destination == destination }) {
            selectedTabID = existing.id
            return
        }
        if !forceNewTab,
           let currentIndex = tabs.firstIndex(where: { $0.id == selectedTabID }),
           tabs[currentIndex].destination == nil {
            tabs[currentIndex].destination = destination
            selectedTabID = tabs[currentIndex].id
            return
        }
        let newTab = V3WorkspaceTab(destination: destination)
        tabs.append(newTab)
        selectedTabID = newTab.id
    }

    public func openNewAppTopTab() {
        if let existingTop = tabs.first(where: { $0.destination == nil }) {
            selectedTabID = existingTop.id
            return
        }
        let topTab = V3WorkspaceTab(destination: nil)
        tabs.append(topTab)
        selectedTabID = topTab.id
    }

    public func selectTab(_ tabID: UUID) {
        guard tabs.contains(where: { $0.id == tabID }) else { return }
        selectedTabID = tabID
    }

    public func closeTab(_ tabID: UUID) {
        guard let idx = tabs.firstIndex(where: { $0.id == tabID }) else { return }
        if tabs.count == 1 {
            tabs[0].destination = nil
            selectedTabID = tabs[0].id
            return
        }
        let wasSelected = (selectedTabID == tabID)
        tabs.remove(at: idx)
        if wasSelected {
            let nextIndex = min(idx, tabs.count - 1)
            selectedTabID = tabs[nextIndex].id
        }
    }

    public func selectNextTab() {
        guard tabs.count > 1, let idx = tabs.firstIndex(where: { $0.id == selectedTabID }) else { return }
        selectedTabID = tabs[(idx + 1) % tabs.count].id
    }

    public func selectPreviousTab() {
        guard tabs.count > 1, let idx = tabs.firstIndex(where: { $0.id == selectedTabID }) else { return }
        selectedTabID = tabs[(idx - 1 + tabs.count) % tabs.count].id
    }
}

// MARK: - Central v3.0.0 Coordinator (Bridges Legacy AppState + All 18 v3.0.0 Modules)

public final class V3StudioCoordinator: ObservableObject {
    public static let shared = V3StudioCoordinator()

    public static var appVersion: String {
        if let shortVer = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
           !shortVer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return shortVer
        }
        return "3.2.3"
    }
    public static var versionString: String { appVersion }
    public static var displayVersion: String { "v\(appVersion)" }
    public static var brandingFooter: String { "\(displayVersion) Powered By zuyasi & Nanndemoya" }
    public static var brandFooter: String { brandingFooter }

    // Multi-Window & Tab Session Coordination
    public weak var activeSession: V3WorkspaceSession?
    public var openWindowHandler: ((V3WindowLaunchRequest) -> Void)?

    // Navigation
    @Published public var isShowingOnboarding: Bool = false
    @Published public var isShowingAppTop: Bool = true
    @Published public var activeDestination: V3AppDestination = .movieMaker
    @Published public var previousDestination: V3AppDestination = .assetStudio
    @Published public var openPanelTabs: [V3AppDestination] = []
    @Published public var isPanelTabMode: Bool = true
    @Published public var isMovieFullscreenActive: Bool = false

    // PaidApp deep-link category
    @Published public var paidAppInitialCategory: V3PaidCategory = .adsFree
    @Published public var paidInfoInitialSection: String = "課金情報"

    // Browzer deep-link
    @Published public var browzerPendingURL: String? = nil

    // Global Overlays (Menu Bar & System Modals)
    @Published public var isShowingCodeMode: Bool = false
    @Published public var isShowingMenuBarOptions: Bool = false
    @Published public var isShowingFeatureList: Bool = false
    @Published public var isShowingDocumentViewer: Bool = false
    @Published public var activeDocumentRelativePath: String? = nil
    @Published public var activeDocumentTitle: String = "ドキュメント"
    @Published public var isShowingSoftwareGridOverlay: Bool = false
    @Published public var isShowingLinuxAuthSheet: Bool = false
    @Published public var linuxAuthPurpose: String = "認証"
    public var linuxAuthCompletion: ((Bool) -> Void)? = nil

    // Global Toast / Status
    @Published public var toastMessage: String? = nil

    // Sequential Keyboard Chord Buffer (cmd + [t,f,e,d,p,w,h] + 3rd key within 5 seconds)
    @Published public var activeChordPrefix: String? = nil
    @Published public var lastTriggeredChord: String = ""
    private var chordClearTimer: Timer? = nil

    // Per-App Optional Ad Mode & Save Destination
    @Published public var optionalAdModes: [V3AppDestination: V3OptionalAdMode] = [:]
    @Published public var appSaveDestinations: [V3AppDestination: V3SaveDestination] = [:]

    // Language & Area State
    @Published public var languageSettings: V3LanguageSettings = V3LanguageSettings()
    @Published public var expressionRegulations: V3ExpressionRegulations = V3ExpressionRegulations()
    @Published public var workTemplates: [V3WorkSettingsTemplate] = [
        V3WorkSettingsTemplate(templateName: "zuyasiの標準東方テンプレート", stageSetting: "幻想郷", worldviewType: "原作設定", creatorName: "zuyasi")
    ]
    @Published public var selectedWorkTemplateId: UUID? = nil

    // Performance & Frame Rate Mode (Storage&PerformanceSaver)
    @Published public var frameRateMode: String = "画質優先" // 画質優先 / パフォーマンス優先 / バランス自動調整 / カスタム
    @Published public var customTargetFPS: Int = 60
    @Published public var gameMakerAdvancedDevMode: Bool = false

    // Developer Settings (Store > 全般 > 開発者設定 9 switches)
    @Published public var devMasterSwitch: Bool = false
    @Published public var devDebugScreenEnabled: Bool = false
    @Published public var devTohoAIStudioLinkEnabled: Bool = false
    @Published public var devTSCodeEnabled: Bool = false
    @Published public var devTSAdsEnabled: Bool = false
    @Published public var devPaidDeveloperEnabled: Bool = false
    @Published public var devReviewHistoryEnabled: Bool = false
    @Published public var devDevHistoryEnabled: Bool = false
    @Published public var devOverrideEnabled: Bool = false
    @Published public var isDeveloperCertified: Bool = false

    // Shortcut & Right-Click Customizer (cmd+m)
    @Published public var shortcutBindings: [V3ShortcutBinding] = V3StudioCoordinator.defaultShortcutBindings()
    @Published public var rightClickMenuByApp: [String: [String]] = [:]

    // First-install completion flag
    @Published public var hasCompletedV3Setup: Bool {
        didSet {
            UserDefaults.standard.set(hasCompletedV3Setup, forKey: "TohoStudio_V3_SetupCompleted")
        }
    }

    // Device Info & Policy Consent
    @Published public var agreedToTermsV3: Bool = false
    @Published public var agreedToPrivacyV3: Bool = false
    @Published public var resourceCertificationURL: String = "https://github.com/9z2fqjckjv-bot/Toho-Studio/releases"
    @Published public var isResourceCertified: Bool = true

    private init() {
        let completed = UserDefaults.standard.bool(forKey: "TohoStudio_V3_SetupCompleted")
        self.hasCompletedV3Setup = completed
        self.isShowingOnboarding = !completed
        self.selectedWorkTemplateId = workTemplates.first?.id
        for dest in V3AppDestination.allCases {
            optionalAdModes[dest] = .hidden // Default OFF per main.key Slide 113
            appSaveDestinations[dest] = .local
        }
        loadPersistedV3Settings()
    }

    public func registerActiveSession(_ session: V3WorkspaceSession) {
        activeSession = session
        syncCoordinatorState(from: session)
    }

    public func syncCoordinatorState(from session: V3WorkspaceSession) {
        let dest = session.activeDestination
        let showingTop = (dest == nil)
        if isShowingAppTop != showingTop {
            isShowingAppTop = showingTop
        }
        AppState.shared.isShowingAppTop = showingTop
        if let dest {
            if activeDestination != dest {
                previousDestination = activeDestination
                activeDestination = dest
            }
            if let legacy = dest.legacySoftwareModule, AppState.shared.currentModule != legacy {
                AppState.shared.previousModule = AppState.shared.currentModule
                AppState.shared.currentModule = legacy
            }
        }
        let tabDestinations = session.tabs.compactMap(\.destination)
        if openPanelTabs != tabDestinations {
            openPanelTabs = tabDestinations
        }
    }

    public func open(_ destination: V3AppDestination, recordHistory: Bool = true) {
        if let session = activeSession {
            session.openInTab(destination, forceNewTab: false)
            syncCoordinatorState(from: session)
        } else {
            if !isShowingAppTop && activeDestination != destination {
                previousDestination = activeDestination
            }
            activeDestination = destination
            isShowingAppTop = false
            if isPanelTabMode && !openPanelTabs.contains(destination) {
                openPanelTabs.append(destination)
            }
            if let legacy = destination.legacySoftwareModule {
                AppState.shared.previousModule = AppState.shared.currentModule
                AppState.shared.currentModule = legacy
                AppState.shared.isShowingAppTop = false
            }
        }
        isShowingSoftwareGridOverlay = false
        if recordHistory {
            ResourceIntegrityProtectionService.shared.recordProgramExecution(
                module: destination.folderName,
                action: "OpenModule(\(destination.rawValue))",
                outcome: "OK"
            )
            AppState.shared.addHistory("起動: \(destination.rawValue) (\(V3StudioCoordinator.displayVersion))")
        }
    }

    public func openInNewTab(_ destination: V3AppDestination, allowDuplicate: Bool = false, recordHistory: Bool = true) {
        if let session = activeSession {
            session.openInTab(destination, forceNewTab: allowDuplicate)
            syncCoordinatorState(from: session)
        } else {
            open(destination, recordHistory: false)
        }
        isShowingSoftwareGridOverlay = false
        if recordHistory {
            ResourceIntegrityProtectionService.shared.recordProgramExecution(
                module: destination.folderName,
                action: "OpenInNewTab(\(destination.rawValue))",
                outcome: "OK"
            )
            AppState.shared.addHistory("新規タブで起動: \(destination.rawValue) (\(V3StudioCoordinator.displayVersion))")
        }
    }

    public func openInNewWindow(_ destination: V3AppDestination?, recordHistory: Bool = true) {
        isShowingSoftwareGridOverlay = false
        if let handler = openWindowHandler {
            handler(V3WindowLaunchRequest(destination: destination))
            if recordHistory {
                let name = destination?.rawValue ?? "アプリトップ"
                ResourceIntegrityProtectionService.shared.recordProgramExecution(
                    module: destination?.folderName ?? "AppTop",
                    action: "OpenInNewWindow(\(name))",
                    outcome: "OK"
                )
                AppState.shared.addHistory("別ウィンドウで同時表示: \(name) (\(V3StudioCoordinator.displayVersion))")
            }
        } else if let destination {
            openInNewTab(destination, allowDuplicate: true, recordHistory: recordHistory)
        } else {
            returnToAppTop()
        }
    }

    public func popOutTab(_ tabID: UUID, from session: V3WorkspaceSession) {
        guard let tab = session.tabs.first(where: { $0.id == tabID }) else { return }
        openInNewWindow(tab.destination)
        if session.tabs.count > 1 {
            session.closeTab(tabID)
            syncCoordinatorState(from: session)
        }
    }

    public func returnToAppTop() {
        withAnimation(.easeInOut(duration: 0.2)) {
            if let session = activeSession {
                session.openNewAppTopTab()
                syncCoordinatorState(from: session)
            } else {
                isShowingAppTop = true
                AppState.shared.isShowingAppTop = true
            }
            isShowingSoftwareGridOverlay = false
        }
    }

    public func openPaidApp(category: V3PaidCategory) {
        paidAppInitialCategory = category
        open(.paidApp)
    }

    public func openPaidInfo(section: String = "課金情報") {
        paidInfoInitialSection = section
        open(.paidInfo)
    }

    public func openBrowzer(url: String) {
        browzerPendingURL = url
        open(.browzer)
    }

    public func openDocument(relativePath: String?, title: String) {
        activeDocumentRelativePath = relativePath
        activeDocumentTitle = title
        isShowingDocumentViewer = true
    }

    public func showToast(_ message: String) {
        DispatchQueue.main.async {
            withAnimation {
                self.toastMessage = message
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 4.5) {
                withAnimation {
                    if self.toastMessage == message {
                        self.toastMessage = nil
                    }
                }
            }
        }
    }

    public func optionalAdMode(for dest: V3AppDestination) -> V3OptionalAdMode {
        optionalAdModes[dest] ?? .hidden
    }

    public func setOptionalAdMode(_ mode: V3OptionalAdMode, for dest: V3AppDestination) {
        optionalAdModes[dest] = mode
        persistV3Settings()
    }

    public func saveDestination(for dest: V3AppDestination) -> V3SaveDestination {
        appSaveDestinations[dest] ?? .local
    }

    public func setSaveDestination(_ save: V3SaveDestination, for dest: V3AppDestination) {
        appSaveDestinations[dest] = save
        persistV3Settings()
    }

    /// Triggers sequential keyboard chord prefix (cmd+[t,f,e,d,p,w,h]) valid for 5 seconds per guide.md
    public func beginChordPrefix(_ prefix: String) {
        chordClearTimer?.invalidate()
        activeChordPrefix = prefix
        chordClearTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: false) { [weak self] _ in
            DispatchQueue.main.async {
                self?.activeChordPrefix = nil
            }
        }
    }

    public func completeChord(key: String) -> String? {
        guard let prefix = activeChordPrefix else { return nil }
        let full = "\(prefix)+\(key.lowercased())"
        chordClearTimer?.invalidate()
        activeChordPrefix = nil
        lastTriggeredChord = full
        return full
    }

    public func softReset() {
        softResetCurrentModule()
    }

    public func softResetCurrentModule() {
        let prev = activeDestination
        ResourceIntegrityProtectionService.shared.recordProgramExecution(module: prev.folderName, action: "SoftReset(cmd+w+r)", outcome: "Reloaded")
        returnToAppTop()
        showToast("プログラムをリセットし、最新状態を反映しました (cmd+w+r)")
    }

    public func restoreAfterReset() {
        open(activeDestination)
        showToast("\(activeDestination.rawValue) の表示を復元しました (cmd+w+shift+r)")
    }

    public func completeOnboarding() {
        hasCompletedV3Setup = true
        isShowingOnboarding = false
        isShowingAppTop = true
        AppState.shared.hasCompletedTour = true
        AppState.shared.isShowingAppTop = true
        persistV3Settings()
    }

    public func persistV3Settings() {
        if let data = try? JSONEncoder().encode(languageSettings) {
            UserDefaults.standard.set(data, forKey: "TohoStudio_V3_LanguageSettings")
        }
        if let data = try? JSONEncoder().encode(expressionRegulations) {
            UserDefaults.standard.set(data, forKey: "TohoStudio_V3_ExpressionRegulations")
        }
        if let data = try? JSONEncoder().encode(workTemplates) {
            UserDefaults.standard.set(data, forKey: "TohoStudio_V3_WorkTemplates")
        }
        if let data = try? JSONEncoder().encode(shortcutBindings) {
            UserDefaults.standard.set(data, forKey: "TohoStudio_V3_ShortcutBindings")
        }
        if let data = try? JSONEncoder().encode(rightClickMenuByApp) {
            UserDefaults.standard.set(data, forKey: "TohoStudio_V3_RightClickMenuByApp")
        }
        let adModeDict = Dictionary(uniqueKeysWithValues: optionalAdModes.map { ($0.key.rawValue, $0.value.rawValue) })
        if let data = try? JSONEncoder().encode(adModeDict) {
            UserDefaults.standard.set(data, forKey: "TohoStudio_V3_OptionalAdModes")
        }
        let saveDestDict = Dictionary(uniqueKeysWithValues: appSaveDestinations.map { ($0.key.rawValue, $0.value.rawValue) })
        if let data = try? JSONEncoder().encode(saveDestDict) {
            UserDefaults.standard.set(data, forKey: "TohoStudio_V3_AppSaveDestinations")
        }
        UserDefaults.standard.set(frameRateMode, forKey: "TohoStudio_V3_FrameRateMode")
        UserDefaults.standard.set(customTargetFPS, forKey: "TohoStudio_V3_CustomTargetFPS")
        UserDefaults.standard.set(gameMakerAdvancedDevMode, forKey: "TohoStudio_V3_GameMakerAdvancedDevMode")
    }

    private func loadPersistedV3Settings() {
        if let data = UserDefaults.standard.data(forKey: "TohoStudio_V3_LanguageSettings"),
           let decoded = try? JSONDecoder().decode(V3LanguageSettings.self, from: data) {
            languageSettings = decoded
        }
        if let data = UserDefaults.standard.data(forKey: "TohoStudio_V3_ExpressionRegulations"),
           let decoded = try? JSONDecoder().decode(V3ExpressionRegulations.self, from: data) {
            expressionRegulations = decoded
        }
        if let data = UserDefaults.standard.data(forKey: "TohoStudio_V3_WorkTemplates"),
           let decoded = try? JSONDecoder().decode([V3WorkSettingsTemplate].self, from: data),
           !decoded.isEmpty {
            workTemplates = decoded
            selectedWorkTemplateId = decoded.first?.id
        }
        if let data = UserDefaults.standard.data(forKey: "TohoStudio_V3_ShortcutBindings"),
           let decoded = try? JSONDecoder().decode([V3ShortcutBinding].self, from: data),
           !decoded.isEmpty {
            shortcutBindings = decoded
        }
        if let data = UserDefaults.standard.data(forKey: "TohoStudio_V3_RightClickMenuByApp"),
           let decoded = try? JSONDecoder().decode([String: [String]].self, from: data) {
            rightClickMenuByApp = decoded
        }
        if let data = UserDefaults.standard.data(forKey: "TohoStudio_V3_OptionalAdModes"),
           let decoded = try? JSONDecoder().decode([String: String].self, from: data) {
            for (k, v) in decoded {
                if let dest = V3AppDestination(rawValue: k), let mode = V3OptionalAdMode(rawValue: v) {
                    optionalAdModes[dest] = mode
                }
            }
        }
        if let data = UserDefaults.standard.data(forKey: "TohoStudio_V3_AppSaveDestinations"),
           let decoded = try? JSONDecoder().decode([String: String].self, from: data) {
            for (k, v) in decoded {
                if let dest = V3AppDestination(rawValue: k), let save = V3SaveDestination(rawValue: v) {
                    appSaveDestinations[dest] = save
                }
            }
        }
        if let fpsMode = UserDefaults.standard.string(forKey: "TohoStudio_V3_FrameRateMode"), !fpsMode.isEmpty {
            frameRateMode = fpsMode
        }
        let fps = UserDefaults.standard.integer(forKey: "TohoStudio_V3_CustomTargetFPS")
        if fps > 0 { customTargetFPS = fps }
        gameMakerAdvancedDevMode = UserDefaults.standard.bool(forKey: "TohoStudio_V3_GameMakerAdvancedDevMode")
    }

    public static func defaultShortcutBindings() -> [V3ShortcutBinding] {
        [
            // Toho-Studio (cmd+t)
            V3ShortcutBinding(id: "ts.list", menuCategory: "Toho-Studio", title: "ソフト一覧", chordSequence: "cmd+t+s"),
            V3ShortcutBinding(id: "ts.dev", menuCategory: "Toho-Studio", title: "開発者", chordSequence: "cmd+t+d"),
            // ファイル (cmd+f)
            V3ShortcutBinding(id: "file.new", menuCategory: "ファイル", title: "新規作成", chordSequence: "cmd+f+n"),
            V3ShortcutBinding(id: "file.open", menuCategory: "ファイル", title: "ファイル読み込み", chordSequence: "cmd+f+r"),
            V3ShortcutBinding(id: "file.export", menuCategory: "ファイル", title: "書き出し", chordSequence: "cmd+f+e"),
            V3ShortcutBinding(id: "file.dup", menuCategory: "ファイル", title: "複製", chordSequence: "cmd+f+c"),
            V3ShortcutBinding(id: "file.rewind", menuCategory: "ファイル", title: "巻き戻し", chordSequence: "cmd+f+b"),
            V3ShortcutBinding(id: "file.backup", menuCategory: "ファイル", title: "バックアップ", chordSequence: "cmd+f+shift+b"),
            V3ShortcutBinding(id: "file.save", menuCategory: "ファイル", title: "上書き保存", chordSequence: "cmd+f+s"),
            V3ShortcutBinding(id: "file.saveas", menuCategory: "ファイル", title: "ファイル保存", chordSequence: "cmd+f+shift+s"),
            V3ShortcutBinding(id: "file.repair", menuCategory: "ファイル", title: "ファイル修復", chordSequence: "cmd+f+shift+r"),
            V3ShortcutBinding(id: "file.integrity", menuCategory: "ファイル", title: "整合性確認", chordSequence: "cmd+f+shift+c"),
            V3ShortcutBinding(id: "file.info", menuCategory: "ファイル", title: "ファイル情報", chordSequence: "cmd+f+i"),
            // 編集 (cmd+e)
            V3ShortcutBinding(id: "edit.undo", menuCategory: "編集", title: "やり直す", chordSequence: "cmd+z"),
            V3ShortcutBinding(id: "edit.redo", menuCategory: "編集", title: "進める", chordSequence: "cmd+shift+z"),
            V3ShortcutBinding(id: "edit.trim", menuCategory: "編集", title: "トリミング", chordSequence: "cmd+t"),
            V3ShortcutBinding(id: "edit.split", menuCategory: "編集", title: "分割", chordSequence: "cmd+e+c"),
            V3ShortcutBinding(id: "edit.import", menuCategory: "編集", title: "インポート", chordSequence: "cmd+e+i"),
            V3ShortcutBinding(id: "edit.export", menuCategory: "編集", title: "エクスポート", chordSequence: "cmd+e+o"),
            V3ShortcutBinding(id: "edit.sceneinfo", menuCategory: "編集", title: "シーン情報", chordSequence: "cmd+e+shift+i"),
            V3ShortcutBinding(id: "edit.refresh", menuCategory: "編集", title: "画面更新", chordSequence: "cmd+e+r"),
            V3ShortcutBinding(id: "edit.policy", menuCategory: "編集", title: "点検と修正", chordSequence: "cmd+e+u"),
            V3ShortcutBinding(id: "edit.regen", menuCategory: "編集", title: "再生成", chordSequence: "cmd+e+p"),
            V3ShortcutBinding(id: "edit.assets", menuCategory: "編集", title: "素材一覧", chordSequence: "cmd+e+s"),
            V3ShortcutBinding(id: "edit.history", menuCategory: "編集", title: "編集履歴", chordSequence: "cmd+e+h"),
            V3ShortcutBinding(id: "edit.autosave", menuCategory: "編集", title: "自動保存", chordSequence: "cmd+e+a"),
            V3ShortcutBinding(id: "edit.createasset", menuCategory: "編集", title: "素材作成", chordSequence: "cmd+e+m"),
            V3ShortcutBinding(id: "edit.memo", menuCategory: "編集", title: "編集メモ", chordSequence: "cmd+e+n"),
            // 表示 (cmd+d)
            V3ShortcutBinding(id: "view.fullscreen", menuCategory: "表示", title: "全画面表示", chordSequence: "cmd+d+a"),
            V3ShortcutBinding(id: "view.progress", menuCategory: "表示", title: "進捗状況確認", chordSequence: "cmd+d+s"),
            V3ShortcutBinding(id: "view.logs", menuCategory: "表示", title: "ログと実績", chordSequence: "cmd+d+l"),
            V3ShortcutBinding(id: "view.bug", menuCategory: "表示", title: "バグレポート", chordSequence: "cmd+d+b"),
            V3ShortcutBinding(id: "view.finder", menuCategory: "表示", title: "Finderで表示", chordSequence: "cmd+d+f"),
            V3ShortcutBinding(id: "view.history", menuCategory: "表示", title: "履歴一覧", chordSequence: "cmd+d+m"),
            V3ShortcutBinding(id: "view.status", menuCategory: "表示", title: "ステータス", chordSequence: "cmd+d+shift+s"),
            V3ShortcutBinding(id: "view.screenshot", menuCategory: "表示", title: "スクショ / 画面収録", chordSequence: "cmd+d+p"),
            V3ShortcutBinding(id: "view.debug", menuCategory: "表示", title: "デバック画面", chordSequence: "cmd+d+shift+l"),
            V3ShortcutBinding(id: "view.apps", menuCategory: "表示", title: "ソフト一覧", chordSequence: "cmd+d+option+s"),
            V3ShortcutBinding(id: "view.features", menuCategory: "表示", title: "機能リスト", chordSequence: "cmd+d+option+l"),
            V3ShortcutBinding(id: "view.options", menuCategory: "表示", title: "オプション", chordSequence: "cmd+d+option"),
            V3ShortcutBinding(id: "view.notes", menuCategory: "表示", title: "備考録", chordSequence: "cmd+d+n"),
            V3ShortcutBinding(id: "view.zoom", menuCategory: "表示", title: "拡大・縮小", chordSequence: "cmd+d+z"),
            // 再生 (cmd+p - ムービーメーカー専用)
            V3ShortcutBinding(id: "play.fullscreen", menuCategory: "再生", title: "全画面再生", chordSequence: "cmd+p+a", movieMakerOnly: true),
            V3ShortcutBinding(id: "play.here", menuCategory: "再生", title: "ここから再生", chordSequence: "cmd+p+n", movieMakerOnly: true),
            V3ShortcutBinding(id: "play.loop", menuCategory: "再生", title: "ループ再生", chordSequence: "cmd+p+l", movieMakerOnly: true),
            V3ShortcutBinding(id: "play.volume", menuCategory: "再生", title: "音量調節", chordSequence: "cmd+p+u / cmd+p+d", movieMakerOnly: true),
            V3ShortcutBinding(id: "play.start", menuCategory: "再生", title: "最初から再生", chordSequence: "cmd+p+s", movieMakerOnly: true),
            V3ShortcutBinding(id: "play.sceneonly", menuCategory: "再生", title: "ここだけ再生", chordSequence: "cmd+p+option+s", movieMakerOnly: true),
            V3ShortcutBinding(id: "play.stop", menuCategory: "再生", title: "停止", chordSequence: "cmd+p+space+s", movieMakerOnly: true),
            V3ShortcutBinding(id: "play.rewind", menuCategory: "再生", title: "巻き戻し", chordSequence: "cmd+p+b", movieMakerOnly: true),
            V3ShortcutBinding(id: "play.forward", menuCategory: "再生", title: "早送り", chordSequence: "cmd+p+f", movieMakerOnly: true),
            V3ShortcutBinding(id: "play.speed", menuCategory: "再生", title: "倍速再生 (1〜9)", chordSequence: "cmd+p+1..9", movieMakerOnly: true),
            V3ShortcutBinding(id: "play.assetinfo", menuCategory: "再生", title: "素材情報表示 (c/o/b/p)", chordSequence: "cmd+p+c/o/b/p", movieMakerOnly: true),
            V3ShortcutBinding(id: "play.debug", menuCategory: "再生", title: "デバック再生", chordSequence: "cmd+p+shift+d", movieMakerOnly: true),
            V3ShortcutBinding(id: "play.position", menuCategory: "再生", title: "再生位置確認", chordSequence: "cmd+p+i", movieMakerOnly: true),
            V3ShortcutBinding(id: "play.rate", menuCategory: "再生", title: "レート確認", chordSequence: "cmd+p+r", movieMakerOnly: true),
            // ウィンドウ (cmd+w)
            V3ShortcutBinding(id: "win.layout", menuCategory: "ウィンドウ", title: "レイアウト切替", chordSequence: "cmd+w+l"),
            V3ShortcutBinding(id: "win.code", menuCategory: "ウィンドウ", title: "コードモード", chordSequence: "cmd+c"),
            V3ShortcutBinding(id: "win.reset", menuCategory: "ウィンドウ", title: "リセット", chordSequence: "cmd+w+r"),
            V3ShortcutBinding(id: "win.restore", menuCategory: "ウィンドウ", title: "更新 (画面復元)", chordSequence: "cmd+w+shift+r"),
            V3ShortcutBinding(id: "win.new", menuCategory: "ウィンドウ", title: "新規展開", chordSequence: "cmd+w+n"),
            V3ShortcutBinding(id: "win.close", menuCategory: "ウィンドウ", title: "アプリを閉じる", chordSequence: "cmd+w+q"),
            V3ShortcutBinding(id: "win.panel", menuCategory: "ウィンドウ", title: "パネル表示", chordSequence: "cmd+w+p"),
            V3ShortcutBinding(id: "win.options", menuCategory: "ウィンドウ", title: "オプション", chordSequence: "cmd+w+o"),
            // ヘルプ (cmd+h)
            V3ShortcutBinding(id: "help.manual", menuCategory: "ヘルプ", title: "取扱説明書", chordSequence: "cmd+h+d"),
            V3ShortcutBinding(id: "help.guide", menuCategory: "ヘルプ", title: "ヘルプガイド", chordSequence: "cmd+h+g"),
            V3ShortcutBinding(id: "help.qa", menuCategory: "ヘルプ", title: "Q&A", chordSequence: "cmd+h+q"),
            V3ShortcutBinding(id: "help.credits", menuCategory: "ヘルプ", title: "クレジット", chordSequence: "cmd+h+k"),
            V3ShortcutBinding(id: "help.troubleshoot", menuCategory: "ヘルプ", title: "困ったときは", chordSequence: "cmd+h+n"),
            V3ShortcutBinding(id: "help.license", menuCategory: "ヘルプ", title: "ライセンス", chordSequence: "cmd+h+l"),
            V3ShortcutBinding(id: "help.support", menuCategory: "ヘルプ", title: "サポート依頼", chordSequence: "cmd+h+s"),
            // メニューバーのオプション
            V3ShortcutBinding(id: "menu.options", menuCategory: "メニューバー", title: "メニューバーのオプション", chordSequence: "cmd+m")
        ]
    }
}

public extension AppState {
    func undo() { performUndo() }
    func redo() { performRedo() }
}
