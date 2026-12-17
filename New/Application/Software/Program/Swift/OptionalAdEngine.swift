import Foundation
import SwiftUI

// MARK: - Toho-Studio v3.0.0 Optional Ad & Trial Video Ad Engine (main.md / guide.md / main.key Slides 107-115)

public enum OptionalAdCycleStage: String, CaseIterable {
    case text = "テキスト広告"
    case image = "画像広告"
    case video = "動画広告"
}

public struct OptionalAdRewardMilestone: Identifiable, Codable, Equatable {
    public var id: Int { requiredCount }
    public var requiredCount: Int
    public var rewardTitle: String
    public var rewardDetail: String
    public var basePackCreditJPY: Int

    public init(requiredCount: Int, rewardTitle: String, rewardDetail: String, basePackCreditJPY: Int) {
        self.requiredCount = requiredCount
        self.rewardTitle = rewardTitle
        self.rewardDetail = rewardDetail
        self.basePackCreditJPY = basePackCreditJPY
    }
}

public final class OptionalAdEngine: ObservableObject {
    public static let shared = OptionalAdEngine()

    // Editable fallback PR video paths from main.md lines 999-1003
    @Published public var fallbackPRVideoPathA: String = "/Volumes/ZSSD/GitHub/repository/TohoStudio/Application/Resource/MaterialStudio/交換夫婦（21話22話）.mp4"
    @Published public var fallbackPRVideoPathB: String = "/Volumes/ZSSD/ピクチャとムービー/(4)ショート_完成版.mp4"

    // Optional Ad Cycle & Counting (main.key Slides 110-112)
    // Basic: Text (1m) -> Image (1m) -> Video (1m) = 1 cycle count
    // +1 on Click, +1 on 5-star Rating, +1 on Fullscreen display
    @Published public var totalOptionalAdCount: Int = 0
    @Published public var currentCycleStage: OptionalAdCycleStage = .text
    @Published public var stageElapsedSeconds: Int = 0
    @Published public var lastRatedStars: Int = 0
    @Published public var lastSyncedToLinuxAt: Date? = nil

    // Trial Video Ad active playback state (for acquiring 有料機能お試し券)
    @Published public var isPlayingTrialVideo: Bool = false
    @Published public var trialVideoRemainingSeconds: Int = 0
    @Published public var trialVideoTotalSeconds: Int = 0
    @Published public var trialVideoSourceLabel: String = ""
    @Published public var trialVideoItemDescription: String = ""
    private var trialTimer: Timer? = nil
    private var trialCompletion: (() -> Void)? = nil

    public let rewardMilestones: [OptionalAdRewardMilestone] = [
        OptionalAdRewardMilestone(requiredCount: 10, rewardTitle: "お試し広告1回分クレジット", rewardDetail: "ベースパック 10円相当付与", basePackCreditJPY: 10),
        OptionalAdRewardMilestone(requiredCount: 50, rewardTitle: "対応拡張子 100円プラン 1日体験", rewardDetail: "ベースパック 100円相当付与", basePackCreditJPY: 100),
        OptionalAdRewardMilestone(requiredCount: 150, rewardTitle: "広告フリー 3時間券相当", rewardDetail: "ベースパック 250円相当付与", basePackCreditJPY: 250),
        OptionalAdRewardMilestone(requiredCount: 500, rewardTitle: "AIスタンダードプラン相当特典", rewardDetail: "ベースパック 500円相当付与", basePackCreditJPY: 500),
        OptionalAdRewardMilestone(requiredCount: 1500, rewardTitle: "アプリ拡張 独自機能＆サポート特典", rewardDetail: "ベースパック 1,500円相当付与", basePackCreditJPY: 1500)
    ]

    private var cycleTimer: Timer? = nil

    private init() {
        totalOptionalAdCount = UserDefaults.standard.integer(forKey: "TohoStudio_V3_OptionalAdCount")
        if let savedA = UserDefaults.standard.string(forKey: "TohoStudio_V3_FallbackPR_A"), !savedA.isEmpty {
            fallbackPRVideoPathA = savedA
        }
        if let savedB = UserDefaults.standard.string(forKey: "TohoStudio_V3_FallbackPR_B"), !savedB.isEmpty {
            fallbackPRVideoPathB = savedB
        }
        startCycleTimer()
    }

    private func startCycleTimer() {
        cycleTimer?.invalidate()
        cycleTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            self.stageElapsedSeconds += 1
            if self.stageElapsedSeconds >= 60 {
                self.stageElapsedSeconds = 0
                switch self.currentCycleStage {
                case .text:
                    self.currentCycleStage = .image
                case .image:
                    self.currentCycleStage = .video
                case .video:
                    self.currentCycleStage = .text
                    self.incrementCount(reason: "テキスト→画像→動画 1巡完了")
                }
            }
        }
    }

    public func recordClick() {
        incrementCount(reason: "任意広告クリック (+1)")
    }

    public func recordRating(_ stars: Int) {
        lastRatedStars = max(1, min(5, stars))
        incrementCount(reason: "任意広告5段階評価 (\(lastRatedStars)★) (+1)")
    }

    public func recordFullscreenView() {
        incrementCount(reason: "任意広告全画面表示 (+1)")
    }

    public func incrementCount(reason: String) {
        totalOptionalAdCount += 1
        UserDefaults.standard.set(totalOptionalAdCount, forKey: "TohoStudio_V3_OptionalAdCount")
        AppState.shared.addSystemLog(level: "INFO", message: "[任意広告] \(reason) -> 累計 \(totalOptionalAdCount) 回")
    }

    public func saveFallbackPRPaths(pathA: String, pathB: String) {
        fallbackPRVideoPathA = pathA
        fallbackPRVideoPathB = pathB
        UserDefaults.standard.set(pathA, forKey: "TohoStudio_V3_FallbackPR_A")
        UserDefaults.standard.set(pathB, forKey: "TohoStudio_V3_FallbackPR_B")
    }

    /// Resolves whether Google Ads or local/Linux PR fallback video (Pattern A / B) plays
    public func resolveTrialVideoSource() -> String {
        if AdManager.shared.isGoogleAdsEnabled {
            return "Google広告 / YouTube広告 (仮想Linuxコンバージョン記録連携)"
        }
        let fm = FileManager.default
        if fm.fileExists(atPath: fallbackPRVideoPathA) {
            return "何でも屋PR動画 (パターンA ランダム切り出し): \((fallbackPRVideoPathA as NSString).lastPathComponent)"
        }
        if fm.fileExists(atPath: fallbackPRVideoPathB) {
            return "何でも屋PR動画 (パターンB ランダム切り出し): \((fallbackPRVideoPathB as NSString).lastPathComponent)"
        }
        return "何でも屋 公式PR動画ストリーム (Linuxサーバー配信)"
    }

    public func startTrialVideoAd(durationSeconds: Int, itemDescription: String, onCompleted: @escaping () -> Void) {
        trialTimer?.invalidate()
        let effectiveDuration = PaidEntitlementEngine.shared.isAdFree(for: .trial) ? 0 : max(5, durationSeconds)
        if effectiveDuration == 0 {
            onCompleted()
            return
        }
        trialVideoTotalSeconds = effectiveDuration
        trialVideoRemainingSeconds = effectiveDuration
        trialVideoSourceLabel = resolveTrialVideoSource()
        trialVideoItemDescription = itemDescription
        trialCompletion = onCompleted
        isPlayingTrialVideo = true

        trialTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] timer in
            guard let self = self else { timer.invalidate(); return }
            if self.trialVideoRemainingSeconds > 1 {
                self.trialVideoRemainingSeconds -= 1
            } else {
                timer.invalidate()
                self.trialVideoRemainingSeconds = 0
                self.isPlayingTrialVideo = false
                let cb = self.trialCompletion
                self.trialCompletion = nil
                cb?()
            }
        }
    }

    public func cancelTrialVideoAd() {
        trialTimer?.invalidate()
        trialTimer = nil
        isPlayingTrialVideo = false
        trialCompletion = nil
    }

    /// Syncs optional ad count to virtual Linux local account on app exit (main.key Slide 112)
    public func syncCountsToVirtualLinux() {
        lastSyncedToLinuxAt = Date()
        ResourceIntegrityProtectionService.shared.recordProgramExecution(
            module: "PaidProgram/ads/Optional",
            action: "SyncOptionalAdCount(\(totalOptionalAdCount))",
            outcome: "QueuedForVirtualLinux"
        )
    }
}
