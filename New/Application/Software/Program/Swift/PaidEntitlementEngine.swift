import Foundation
import SwiftUI

// MARK: - Toho-Studio v3.0.0 Paid Features, Trial Vouchers & BasePack Ledger (main.md / guide.md / Paid/*.key)

public enum PaidTicketUnit: String, CaseIterable, Identifiable, Codable {
    case time = "時間"
    case day = "日"
    case week = "週"
    case month = "月"
    case year = "年"

    public var id: String { rawValue }

    public var folderName: String {
        switch self {
        case .time: return "Time"
        case .day: return "Day"
        case .week: return "Week"
        case .month: return "Mouth" // Exact directory spelling in MaikingBook
        case .year: return "Year"
        }
    }

    public var hoursMultiplier: Int {
        switch self {
        case .time: return 1
        case .day: return 24
        case .week: return 24 * 7
        case .month: return 24 * 30
        case .year: return 24 * 365
        }
    }
}

public enum AdsFreeProductType: String, CaseIterable, Identifiable, Codable {
    case processing = "処理広告"
    case store = "ストア広告"
    case trial = "お試し広告"
    case bundle3 = "おまとめ３種類広告フリー券"

    public var id: String { rawValue }
}

public enum CloudPaidProductType: String, CaseIterable, Identifiable, Codable {
    case backup = "バックアップ"
    case synchronization = "同期"
    case both = "バックアップ＆同期"

    public var id: String { rawValue }
}

public enum ExtensionTierPlan: String, CaseIterable, Identifiable, Codable {
    case free = "無料版"
    case yen100 = "100円プラン"
    case yen200 = "200円プラン"
    case yen300 = "300円プラン"

    public var id: String { rawValue }

    public var priceJPY: Int {
        switch self {
        case .free: return 0
        case .yen100: return 100
        case .yen200: return 200
        case .yen300: return 300
        }
    }

    public var movieExtensions: [String] {
        switch self {
        case .free: return ["mp4", "ymmp", "gvid"]
        case .yen100, .yen200: return ["mp4", "ymmp", "gvid", "mov"]
        case .yen300: return ["mp4", "ymmp", "gvid", "mov", "fcpbundle", "prproj"]
        }
    }

    public var characterExtensions: [String] {
        switch self {
        case .free: return ["jpg", "jpeg", "gdraw"]
        case .yen100: return ["jpg", "jpeg", "gdraw", "png"]
        case .yen200: return ["jpg", "jpeg", "gdraw", "png", "svg"]
        case .yen300: return ["jpg", "jpeg", "gdraw", "png", "svg", "pxd", "psd"]
        }
    }

    /// キャラクターメーカーへの素材読み込み（インポート）許可拡張子。
    /// 基本立ち絵制作（透過PNG・PSDTool連携PSD）を無料版でも成立させるため、基本画像・PSD読み込みを許可する。
    public var characterImportExtensions: [String] {
        switch self {
        case .free, .yen100: return ["png", "psd", "jpg", "jpeg", "gdraw"]
        case .yen200: return ["png", "psd", "jpg", "jpeg", "gdraw", "svg"]
        case .yen300: return ["png", "psd", "jpg", "jpeg", "gdraw", "svg", "pxd"]
        }
    }

    public var soundExtensions: [String] {
        switch self {
        case .free: return ["mp3"]
        case .yen100: return ["mp3", "wav"]
        case .yen200: return ["mp3", "wav", "m4a", "aac", "aif"]
        case .yen300: return ["mp3", "wav", "m4a", "aac", "aif", "logicx", "sesx"]
        }
    }

    public var summaryDescription: String {
        switch self {
        case .free: return "標準形式のみ (mp4, ymmp, gvid, jpg, gdraw, mp3)"
        case .yen100: return "無料版 + mov, png, wav"
        case .yen200: return "100円プラン + svg, m4a, aac, aif"
        case .yen300: return "200円プラン + fcpbundle, prproj, pxd, psd, logicx, sesx (全形式解放)"
        }
    }
}

public enum AppExtensionTargetSoftware: String, CaseIterable, Identifiable, Codable {
    case movieMaker = "ムービーメーカー"
    case characterMaker = "キャラクターメーカー"
    case soundMaker = "サウンドメーカー"
    case slidesScenarioMaker = "スライド＆シナリオメーカー"

    public var id: String { rawValue }

    public var appleFeatureName: String {
        switch self {
        case .movieMaker: return "FinalCutPro"
        case .characterMaker: return "PixelmatorPro"
        case .soundMaker: return "LogicPro"
        case .slidesScenarioMaker: return "Keynote"
        }
    }

    public var adobeOrOfficeFeatureName: String {
        switch self {
        case .movieMaker: return "AdobePremierePro"
        case .characterMaker: return "AdobePhotoShop"
        case .soundMaker: return "AdobeAudition"
        case .slidesScenarioMaker: return "PowerPoint"
        }
    }

    public var adobeOrOfficePriceJPY: Int {
        self == .slidesScenarioMaker ? 1000 : 1500
    }

    public var bundlePriceJPY: Int {
        self == .slidesScenarioMaker ? 2000 : 2500
    }
}

public enum AppExtensionKind: String, CaseIterable, Identifiable, Codable {
    case apple = "Apple製品追加"
    case adobe = "Adobe製品追加"
    case powerPoint = "（PowerPoint機能追加）"
    case originalSupport = "独自機能＆サポート"
    case bundle = "バンドル"

    public var id: String { rawValue }

    public func priceJPY(for software: AppExtensionTargetSoftware) -> Int {
        switch self {
        case .apple: return 1000
        case .adobe: return software == .slidesScenarioMaker ? 0 : 1500
        case .powerPoint: return 1000
        case .originalSupport: return 500
        case .bundle: return software.bundlePriceJPY
        }
    }

    public func trialAdSeconds(for software: AppExtensionTargetSoftware) -> Int {
        switch self {
        case .apple: return 30
        case .adobe: return 45
        case .powerPoint: return 30
        case .originalSupport: return 15
        case .bundle: return 60
        }
    }
}

public enum SuperBundleTier: String, CaseIterable, Identifiable, Codable {
    case single = "スーパーバンドル単体"
    case withExtensions = "バンドルセット (拡張子300円付)"
    case withMonthlyCloudFree = "バンドルセット＆月間クラウドフリー券"
    case withBestAI = "バンドルセット＆AI最強利用券"
    case withMonthlyAdsFree = "バンドルセット＆月間3広告フリー券"
    case withAdsAndCloud = "バンドルセット＆3広告＆クラウド"
    case withAdsCloudExt = "バンドルセット＆3広告＆クラウド＆拡張子"
    case ultimateAll = "おまとめスーパーバンドルセット"

    public var id: String { rawValue }

    public var priceJPY: Int {
        switch self {
        case .single: return 8000
        case .withExtensions: return 8100
        case .withMonthlyCloudFree: return 10000
        case .withBestAI: return 12000
        case .withMonthlyAdsFree: return 105000
        case .withAdsAndCloud: return 110000
        case .withAdsCloudExt: return 115000
        case .ultimateAll: return 118000
        }
    }

    public var includesNonExtensionFeatures: Bool {
        self != .single
    }

    public var includesAdsFree: Bool {
        self == .withMonthlyAdsFree || self == .withAdsAndCloud || self == .withAdsCloudExt || self == .ultimateAll
    }

    public var includesCloudFree: Bool {
        self == .withMonthlyCloudFree || self == .withAdsAndCloud || self == .withAdsCloudExt || self == .ultimateAll
    }

    public var includesExtensions300: Bool {
        self == .withExtensions || self == .withAdsCloudExt || self == .ultimateAll
    }

    public var includesBestAI: Bool {
        self == .withBestAI || self == .ultimateAll
    }
}

// MARK: - Trial Ad Voucher (有料機能お試し券: guide.md)

public struct TrialAdVoucher: Identifiable, Codable, Equatable {
    public var id: UUID = UUID()
    public var category: V3PaidCategory
    public var itemName: String
    public var unitLabel: String
    public var remainingUses: Int
    public var requiredAdSeconds: Int
    public var acquiredAt: Date = Date()

    public init(category: V3PaidCategory, itemName: String, unitLabel: String, remainingUses: Int, requiredAdSeconds: Int) {
        self.category = category
        self.itemName = itemName
        self.unitLabel = unitLabel
        self.remainingUses = remainingUses
        self.requiredAdSeconds = requiredAdSeconds
    }
}

public struct PurchaseHistoryRecord: Identifiable, Codable, Equatable {
    public var id: UUID = UUID()
    public var source: String // "公式" or "ストア"
    public var category: String
    public var itemName: String
    public var amountJPY: Int
    public var paymentMethod: String = "ベースパック"
    public var status: String = "認証・有効化済み"
    public var purchasedAt: Date = Date()

    public init(source: String, category: String, itemName: String, amountJPY: Int, status: String = "認証・有効化済み") {
        self.source = source
        self.category = category
        self.itemName = itemName
        self.amountJPY = amountJPY
        self.status = status
    }
}

// MARK: - Central v3.0.0 Paid Entitlement & Pricing Engine

public final class PaidEntitlementEngine: ObservableObject {
    public static let shared = PaidEntitlementEngine()

    public static let billingInfoFormURL = "https://docs.google.com/forms/d/e/1FAIpQLSeXzbBj3oj1hFcrNAcE55qpc2X4bUs6TjYZGcm5UJXTlc23mA/viewform?usp=header"

    // BasePack balance (managed server-side on NanndemoyaCloud / virtual Linux; mirrored here)
    @Published public var basePackBalanceJPY: Int = 0
    @Published public var isNanndemoyaLicenseApproved: Bool = false
    @Published public var activeExtensionTier: ExtensionTierPlan = .free
    @Published public var activeAIPlanId: String = "free"
    @Published public var aiPlanEnabled: Bool = true
    @Published public var aiPromptsUsedInPlanCycle: Int = 0

    // Ads-Free active remaining hours per ad type
    @Published public var adsFreeHours: [AdsFreeProductType: Int] = [
        .processing: 0, .store: 0, .trial: 0, .bundle3: 0
    ]

    // Cloud Backup & Sync active remaining hours
    @Published public var cloudBackupHours: Int = 0
    @Published public var cloudSyncHours: Int = 0

    // Unlocked App Extensions: key = "<software.rawValue>:<feature>"
    @Published public var unlockedAppExtensions: Set<String> = []
    @Published public var activeSuperBundle: SuperBundleTier? = nil

    // Pre-acquired Trial Ad Vouchers (有料機能お試し券)
    @Published public var trialVouchers: [TrialAdVoucher] = []

    // Purchase History (Paid-Info: Store & Official)
    @Published public var purchaseHistory: [PurchaseHistoryRecord] = []

    private let storageKey = "TohoStudio_V3_PaidEntitlements"

    private init() {
        loadPersistedState()
        syncToLegacyAppState()
    }

    // MARK: - Exact Pricing Tables from guide.md

    public static func adsFreePriceJPY(product: AdsFreeProductType, unit: PaidTicketUnit, quantity: Int) -> Int {
        let quantities = [1, 3, 6, 12]
        let idx = quantities.firstIndex(of: quantity) ?? 0
        let singleTable: [PaidTicketUnit: [Int]] = [
            .time: [100, 250, 450, 850],
            .day: [2000, 5000, 9000, 17000],
            .week: [10000, 25000, 45000, 85000],
            .month: [40000, 100000, 180000, 340000],
            .year: [300000, 800000, 1500000, 2900000]
        ]
        let bundleTable: [PaidTicketUnit: [Int]] = [
            .time: [250, 625, 1125, 2125],
            .day: [5000, 12500, 22500, 42500],
            .week: [25000, 62500, 112500, 212500],
            .month: [100000, 250000, 450000, 850000],
            .year: [750000, 2000000, 3750000, 7250000]
        ]
        if product == .bundle3 {
            return bundleTable[unit]?[idx] ?? 250
        }
        return singleTable[unit]?[idx] ?? 100
    }

    public static func cloudPriceJPY(product: CloudPaidProductType, unit: PaidTicketUnit, quantity: Int) -> Int {
        let quantities = [1, 3, 6, 12]
        let idx = quantities.firstIndex(of: quantity) ?? 0
        let baseTable: [PaidTicketUnit: [Int]] = [
            .time: [10, 25, 45, 85],
            .day: [200, 500, 900, 1700],
            .week: [1000, 2500, 4500, 8500],
            .month: [4000, 10000, 18000, 34000],
            .year: [30000, 80000, 150000, 290000]
        ]
        let single = baseTable[unit]?[idx] ?? 10
        return product == .both ? single * 2 : single
    }

    // MARK: - Exact Trial Ad Duration Tables from guide.md

    public static func cloudTrialAdSeconds(unit: PaidTicketUnit, quantity: Int) -> Int {
        let quantities = [1, 3, 6, 12]
        let idx = quantities.firstIndex(of: quantity) ?? 0
        let table: [PaidTicketUnit: [Int]] = [
            .time: [10, 25, 45, 85],
            .day: [60, 165, 300, 540],
            .week: [420, 1200, 2100, 3900],
            .month: [1500, 4200, 6000, 9000]
        ]
        return table[unit]?[idx] ?? 10
    }

    public static func extensionTrialAdSeconds(tier: ExtensionTierPlan, unit: PaidTicketUnit) -> Int {
        switch (tier, unit) {
        case (.yen100, .time): return 15
        case (.yen200, .time): return 25
        case (.yen300, .time): return 45
        case (.yen100, .day): return 60
        case (.yen200, .day): return 150
        case (.yen300, .day): return 270
        case (.yen100, .week): return 600
        case (.yen200, .week): return 900
        case (.yen300, .week): return 1500
        case (.yen100, .month): return 2700
        case (.yen200, .month): return 4800
        case (.yen300, .month): return 9000
        default: return 15
        }
    }

    /// Tiered cumulative AI Trial Ad duration formula from guide.md lines 532-552
    public static func aiTrialAdSeconds(planId: String, promptIndex: Int) -> Int {
        let row: (p1: Int, p10: Int, p100: Int, p1000: Int)
        switch planId {
        case "lite_150": row = (10, 25, 40, 75)
        case "standard_380": row = (10, 20, 35, 65)
        case "creator_900": row = (10, 15, 25, 45)
        case "pro_1600": row = (10, 10, 15, 25)
        case "ultra_3600": row = (10, 10, 10, 15)
        default: row = (10, 30, 50, 100) // free
        }
        var total = row.p1
        if promptIndex >= 10 && promptIndex % 10 == 0 { total += row.p10 }
        if promptIndex >= 100 && promptIndex % 100 == 0 { total += row.p100 }
        if promptIndex >= 1000 && promptIndex % 1000 == 0 { total += row.p1000 }
        return total
    }

    // MARK: - Entitlement Checks

    public func isAdFree(for type: AdsFreeProductType) -> Bool {
        (adsFreeHours[.bundle3] ?? 0) > 0 || (adsFreeHours[type] ?? 0) > 0
    }

    public func hasAppExtension(software: AppExtensionTargetSoftware, feature: String) -> Bool {
        if activeSuperBundle != nil { return true }
        return unlockedAppExtensions.contains("\(software.rawValue):\(feature)") ||
               unlockedAppExtensions.contains("\(software.rawValue):バンドル")
    }

    public func hasOriginalSwitch(for software: AppExtensionTargetSoftware) -> Bool {
        hasAppExtension(software: software, feature: "独自機能＆サポート")
    }

    public func canUsePerformanceAutoOrCustomFrameRate() -> Bool {
        activeSuperBundle != nil || activeAIPlanId != "free" || !TohoAIService.shared.apiKey(for: .gemini).isEmpty
    }

    // MARK: - Purchases & Settlement (BasePack Only)

    public func purchaseAdsFree(product: AdsFreeProductType, unit: PaidTicketUnit, quantity: Int) -> Result<String, Error> {
        let price = Self.adsFreePriceJPY(product: product, unit: unit, quantity: quantity)
        guard basePackBalanceJPY >= price else {
            return .failure(NSError(domain: "PaidEntitlementEngine", code: 402, userInfo: [NSLocalizedDescriptionKey: "ベースパック残高が不足しています (必要: ¥\(price) / 残高: ¥\(basePackBalanceJPY))"]))
        }
        basePackBalanceJPY -= price
        let addedHours = unit.hoursMultiplier * quantity
        adsFreeHours[product] = (adsFreeHours[product] ?? 0) + addedHours
        purchaseHistory.insert(PurchaseHistoryRecord(source: "公式", category: "広告フリー", itemName: "\(product.rawValue) (\(quantity)\(unit.rawValue))", amountJPY: price), at: 0)
        persistAndSync()
        return .success("\(product.rawValue) \(quantity)\(unit.rawValue) を購入しました (ベースパック残高: ¥\(basePackBalanceJPY))")
    }

    public func purchaseCloud(product: CloudPaidProductType, unit: PaidTicketUnit, quantity: Int) -> Result<String, Error> {
        let price = Self.cloudPriceJPY(product: product, unit: unit, quantity: quantity)
        guard basePackBalanceJPY >= price else {
            return .failure(NSError(domain: "PaidEntitlementEngine", code: 402, userInfo: [NSLocalizedDescriptionKey: "ベースパック残高が不足しています"]))
        }
        basePackBalanceJPY -= price
        let addedHours = unit.hoursMultiplier * quantity
        switch product {
        case .backup: cloudBackupHours += addedHours
        case .synchronization: cloudSyncHours += addedHours
        case .both:
            cloudBackupHours += addedHours
            cloudSyncHours += addedHours
        }
        purchaseHistory.insert(PurchaseHistoryRecord(source: "公式", category: "クラウド", itemName: "\(product.rawValue) (\(quantity)\(unit.rawValue))", amountJPY: price), at: 0)
        persistAndSync()
        return .success("\(product.rawValue) \(quantity)\(unit.rawValue) を購入しました")
    }

    public func changeExtensionTier(to tier: ExtensionTierPlan) -> Result<String, Error> {
        let price = tier.priceJPY
        if price > 0 {
            guard basePackBalanceJPY >= price else {
                return .failure(NSError(domain: "PaidEntitlementEngine", code: 402, userInfo: [NSLocalizedDescriptionKey: "ベースパック残高が不足しています"]))
            }
            basePackBalanceJPY -= price
            purchaseHistory.insert(PurchaseHistoryRecord(source: "公式", category: "対応拡張子の追加", itemName: tier.rawValue, amountJPY: price), at: 0)
        }
        activeExtensionTier = tier
        persistAndSync()
        return .success("対応拡張子プランを \(tier.rawValue) に変更しました")
    }

    public func changeAIPlan(planId: String) -> Result<String, Error> {
        let plan = FlatRatePlanInfo.defaultPlans.first(where: { $0.plan_id == planId }) ?? FlatRatePlanInfo.defaultPlans[0]
        if plan.price_jpy > 0 {
            guard basePackBalanceJPY >= plan.price_jpy else {
                return .failure(NSError(domain: "PaidEntitlementEngine", code: 402, userInfo: [NSLocalizedDescriptionKey: "ベースパック残高が不足しています"]))
            }
            basePackBalanceJPY -= plan.price_jpy
            purchaseHistory.insert(PurchaseHistoryRecord(source: "公式", category: "AI機能", itemName: plan.name, amountJPY: plan.price_jpy), at: 0)
        }
        activeAIPlanId = plan.plan_id
        aiPlanEnabled = true
        CloudVirtualLinuxService.shared.userQuota.plan_id = plan.plan_id
        CloudVirtualLinuxService.shared.userQuota.plan_name = plan.name
        CloudVirtualLinuxService.shared.userQuota.price_jpy = plan.price_jpy
        CloudVirtualLinuxService.shared.userQuota.remaining_prompts = plan.base_monthly_prompts
        CloudVirtualLinuxService.shared.userQuota.total_monthly_cap = plan.max_monthly_total
        persistAndSync()
        return .success("AIプランを \(plan.name) に設定しました")
    }

    public func purchaseAppExtension(software: AppExtensionTargetSoftware, kind: AppExtensionKind) -> Result<String, Error> {
        if kind == .powerPoint && software != .slidesScenarioMaker {
            return .failure(NSError(domain: "PaidEntitlementEngine", code: 400, userInfo: [NSLocalizedDescriptionKey: "PowerPoint機能追加はスライド＆シナリオメーカー専用です"]))
        }
        if kind == .adobe && software == .slidesScenarioMaker {
            return .failure(NSError(domain: "PaidEntitlementEngine", code: 400, userInfo: [NSLocalizedDescriptionKey: "スライド＆シナリオメーカーはAdobe製品追加に非対応です"]))
        }
        let price = kind.priceJPY(for: software)
        guard basePackBalanceJPY >= price else {
            return .failure(NSError(domain: "PaidEntitlementEngine", code: 402, userInfo: [NSLocalizedDescriptionKey: "ベースパック残高が不足しています"]))
        }
        basePackBalanceJPY -= price
        if kind == .bundle {
            unlockedAppExtensions.insert("\(software.rawValue):\(software.appleFeatureName)")
            unlockedAppExtensions.insert("\(software.rawValue):\(software.adobeOrOfficeFeatureName)")
            unlockedAppExtensions.insert("\(software.rawValue):独自機能＆サポート")
            unlockedAppExtensions.insert("\(software.rawValue):バンドル")
        } else if kind == .apple {
            unlockedAppExtensions.insert("\(software.rawValue):\(software.appleFeatureName)")
        } else if kind == .adobe || kind == .powerPoint {
            unlockedAppExtensions.insert("\(software.rawValue):\(software.adobeOrOfficeFeatureName)")
        } else {
            unlockedAppExtensions.insert("\(software.rawValue):独自機能＆サポート")
        }
        purchaseHistory.insert(PurchaseHistoryRecord(source: "公式", category: "アプリ拡張", itemName: "\(software.rawValue) - \(kind.rawValue)", amountJPY: price), at: 0)
        persistAndSync()
        return .success("\(software.rawValue) の \(kind.rawValue) を購入しました")
    }

    public func purchaseSuperBundle(_ tier: SuperBundleTier) -> Result<String, Error> {
        let price = tier.priceJPY
        guard basePackBalanceJPY >= price else {
            return .failure(NSError(domain: "PaidEntitlementEngine", code: 402, userInfo: [NSLocalizedDescriptionKey: "ベースパック残高が不足しています"]))
        }
        basePackBalanceJPY -= price
        activeSuperBundle = tier
        purchaseHistory.insert(PurchaseHistoryRecord(source: "公式", category: "スーパーバンドル", itemName: tier.rawValue, amountJPY: price), at: 0)
        persistAndSync()
        return .success("\(tier.rawValue) の購入処理が完了しました")
    }

    /// Executes the exact Super Bundle bulk activation entitlement unlock step
    public func activateSuperBundleComponent(_ componentName: String) {
        switch componentName {
        case "FinalCutPro":
            unlockedAppExtensions.insert("\(AppExtensionTargetSoftware.movieMaker.rawValue):FinalCutPro")
        case "AdobePremierePro", "AdobePremirePro":
            unlockedAppExtensions.insert("\(AppExtensionTargetSoftware.movieMaker.rawValue):AdobePremierePro")
        case "PixelmatorPro":
            unlockedAppExtensions.insert("\(AppExtensionTargetSoftware.characterMaker.rawValue):PixelmatorPro")
        case "AdobePhotoShop":
            unlockedAppExtensions.insert("\(AppExtensionTargetSoftware.characterMaker.rawValue):AdobePhotoShop")
        case "LogicPro":
            unlockedAppExtensions.insert("\(AppExtensionTargetSoftware.soundMaker.rawValue):LogicPro")
        case "AdobeAudition", "AdobeAudtion":
            unlockedAppExtensions.insert("\(AppExtensionTargetSoftware.soundMaker.rawValue):AdobeAudition")
        case "Keynote":
            unlockedAppExtensions.insert("\(AppExtensionTargetSoftware.slidesScenarioMaker.rawValue):Keynote")
        case "PowerPoint":
            unlockedAppExtensions.insert("\(AppExtensionTargetSoftware.slidesScenarioMaker.rawValue):PowerPoint")
        case "4ソフトの独自機能とリモートサポート":
            for sw in AppExtensionTargetSoftware.allCases {
                unlockedAppExtensions.insert("\(sw.rawValue):独自機能＆サポート")
                unlockedAppExtensions.insert("\(sw.rawValue):バンドル")
            }
        case "広告フリー":
            adsFreeHours[.bundle3] = (adsFreeHours[.bundle3] ?? 0) + 24 * 30
        case "クラウド":
            cloudBackupHours += 24 * 30
            cloudSyncHours += 24 * 30
        case "対応拡張子の追加":
            activeExtensionTier = .yen300
        case "AI機能":
            activeAIPlanId = "ultra_3600"
            aiPlanEnabled = true
        default:
            break
        }
        persistAndSync()
    }

    // MARK: - Trial Ad Voucher Acquisition & Consumption

    public func grantTrialVoucher(category: V3PaidCategory, itemName: String, unitLabel: String, uses: Int = 1, adSeconds: Int) {
        if let idx = trialVouchers.firstIndex(where: { $0.category == category && $0.itemName == itemName && $0.unitLabel == unitLabel }) {
            trialVouchers[idx].remainingUses += uses
        } else {
            trialVouchers.append(TrialAdVoucher(category: category, itemName: itemName, unitLabel: unitLabel, remainingUses: uses, requiredAdSeconds: adSeconds))
        }
        persistAndSync()
    }

    public func consumeTrialVoucher(category: V3PaidCategory, itemName: String) -> Bool {
        guard let idx = trialVouchers.firstIndex(where: { $0.category == category && $0.itemName == itemName && $0.remainingUses > 0 }) else {
            return false
        }
        trialVouchers[idx].remainingUses -= 1
        if trialVouchers[idx].remainingUses <= 0 {
            trialVouchers.remove(at: idx)
        }
        persistAndSync()
        return true
    }

    public func pauseOrCancelPaidFeatures(categories: Set<V3PaidCategory>? = nil, cancel: Bool) {
        let targets = categories ?? Set(V3PaidCategory.allCases)
        if cancel {
            if targets.contains(.addSupportedExtensions) {
                activeExtensionTier = .free
            }
            if targets.contains(.aiFeature) {
                activeAIPlanId = "free"
                aiPlanEnabled = false
            }
            if targets.contains(.adsFree) {
                adsFreeHours = [.processing: 0, .store: 0, .trial: 0, .bundle3: 0]
            }
            if targets.contains(.cloud) {
                cloudBackupHours = 0
                cloudSyncHours = 0
            }
            if targets.contains(.appExtension) {
                unlockedAppExtensions.removeAll()
            }
            if targets.contains(.superBundle) {
                activeSuperBundle = nil
            }
        } else {
            if targets.contains(.aiFeature) || targets.contains(.superBundle) {
                aiPlanEnabled = false
            }
            if targets.contains(.addSupportedExtensions) {
                activeExtensionTier = .free
            }
        }
        persistAndSync()
    }

    private func persistAndSync() {
        syncToLegacyAppState()
        let snapshot = PersistedPaidState(
            basePackBalanceJPY: basePackBalanceJPY,
            activeExtensionTier: activeExtensionTier,
            activeAIPlanId: activeAIPlanId,
            aiPlanEnabled: aiPlanEnabled,
            cloudBackupHours: cloudBackupHours,
            cloudSyncHours: cloudSyncHours,
            unlockedAppExtensions: Array(unlockedAppExtensions),
            activeSuperBundle: activeSuperBundle,
            trialVouchers: trialVouchers,
            purchaseHistory: purchaseHistory
        )
        if let data = try? JSONEncoder().encode(snapshot) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    private func loadPersistedState() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let s = try? JSONDecoder().decode(PersistedPaidState.self, from: data) else { return }
        basePackBalanceJPY = s.basePackBalanceJPY
        activeExtensionTier = s.activeExtensionTier
        activeAIPlanId = s.activeAIPlanId
        aiPlanEnabled = s.aiPlanEnabled
        cloudBackupHours = s.cloudBackupHours
        cloudSyncHours = s.cloudSyncHours
        unlockedAppExtensions = Set(s.unlockedAppExtensions)
        activeSuperBundle = s.activeSuperBundle
        trialVouchers = s.trialVouchers
        purchaseHistory = s.purchaseHistory
    }

    private func syncToLegacyAppState() {
        let app = AppState.shared
        app.extensionPlan = activeExtensionTier.rawValue
        app.adFreeRemainingHours = (adsFreeHours[.bundle3] ?? 0) + (adsFreeHours[.processing] ?? 0)
        app.backupSyncPlanActive = cloudBackupHours > 0 || cloudSyncHours > 0
        app.unlockedExtensions = Array(unlockedAppExtensions).sorted()
    }

    private struct PersistedPaidState: Codable {
        var basePackBalanceJPY: Int
        var activeExtensionTier: ExtensionTierPlan
        var activeAIPlanId: String
        var aiPlanEnabled: Bool
        var cloudBackupHours: Int
        var cloudSyncHours: Int
        var unlockedAppExtensions: [String]
        var activeSuperBundle: SuperBundleTier?
        var trialVouchers: [TrialAdVoucher]
        var purchaseHistory: [PurchaseHistoryRecord]
    }
}
