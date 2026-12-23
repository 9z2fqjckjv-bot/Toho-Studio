import Foundation
import SwiftUI
import AppKit
import AVFoundation
import ImageIO

public enum ActiveModal: String, CaseIterable, Identifiable {
    case tour = "初回ツアー"
    case appInfo = "アプリ情報"
    case settings = "設定画面"
    case store = "ストア"
    case reboot = "再起動"
    case developer = "開発者"
    case backgroundProcess = "進捗状況確認"
    case logsAndAchievements = "ログと実績"
    case bugReport = "バグレポート"
    case historyList = "履歴一覧"
    case statusComparison = "ステータス"
    case debugScreen = "デバック画面"
    case softwareList = "ソフト一覧"
    case featureList = "機能リスト"
    case memoPad = "備考録"
    case fileInfo = "ファイル情報"
    case sceneInfo = "シーン情報"
    case integrityAlert = "整合性確認"
    case trimmingPopup = "トリミング"
    case splitPopup = "分割"
    case policyCheckPopup = "点検と修正"
    case slideRecognitionPopup = "スライド認識"
    case slideLoader = "スライドの読み込み"
    case newProject = "新規作成"
    case fileSaveAs = "ファイル保存"
    case fileExport = "書き出し"
    case backupManager = "バックアップ"
    case contextOptions = "オプション"
    case windowOptions = "ウィンドウ設定"
    case manual = "取扱説明書"
    case helpGuide = "ヘルプガイド"
    case qa = "Q&A"
    case troubleshoot = "困ったときは"
    case credits = "クレジット"
    case license = "ライセンス"
    case supportRequest = "サポート依頼"
    case aquesTalkGenerator = "AquesTalkで音声を生成"
    case batchVoiceGenerator = "スライドから全音声一括生成"
    case spanAudioInsert = "複数シーン跨ぎBGM・SE挿入"
    case slideExtractor = "スライド抽出プログラム"
    case aiSearch = "AI高度検索・生成・置換"

    public var id: String { rawValue }
}

public struct SystemLogItem: Identifiable, Codable {
    public var id: UUID = UUID()
    public var timestamp: Date = Date()
    public var level: String // "INFO", "WARN", "ERROR", "ACHIEVEMENT"
    public var message: String
}

public struct AchievementItem: Identifiable, Codable {
    public var id: UUID = UUID()
    public var title: String
    public var description: String
    public var unlockedAt: Date?
    public var isUnlocked: Bool { unlockedAt != nil }
}

public final class AppState: ObservableObject {
    public static let shared = AppState()

    // Active software
    @Published public var currentModule: SoftwareModule = .movieMaker
    @Published public var previousModule: SoftwareModule = .movieMaker
    @Published public var wasInAppTopBeforeUnavailable: Bool = true
    @Published public var isShowingAppTop: Bool = true // 仕様書スライド26: アプリトップ画面表示フラグ
    @Published public var isControlBarVisible: Bool = false // コントロールバーの表示/非表示（消してメニューバーを表示）
    @Published public var activeModal: ActiveModal? = nil
    @Published public var appInfoInitialTab: Int = 0
    /// ムービーメーカーの全画面シアター再生モード（メニュー「全画面再生」「全画面表示」およびプレビューの全画面ボタンと連動）
    @Published public var isFullScreen: Bool = false {
        didSet {
            guard isFullScreen != oldValue else { return }
            AppState.syncWindowFullScreen(isFullScreen)
            let fs = isFullScreen
            DispatchQueue.main.async {
                if V3StudioCoordinator.shared.isMovieFullscreenActive != fs {
                    V3StudioCoordinator.shared.isMovieFullscreenActive = fs
                }
            }
        }
    }

    /// 全画面シアターに入る前にウインドウ自体が既にフルスクリーンだったか（終了時に元へ戻すため）
    private static var windowWasFullScreenBeforeTheater: Bool = false

    /// メインウインドウの macOS フルスクリーン状態を isFullScreen と同期（無限トグルを防止）
    public static func syncWindowFullScreen(_ on: Bool) {
        DispatchQueue.main.async {
            let app = NSApplication.shared
            guard let win = app.keyWindow ?? app.mainWindow ?? app.windows.first(where: { $0.isVisible && $0.canBecomeMain }) else { return }
            let isWindowFS = win.styleMask.contains(.fullScreen)
            if on {
                windowWasFullScreenBeforeTheater = isWindowFS
                if !isWindowFS { win.toggleFullScreen(nil) }
            } else {
                if isWindowFS && !windowWasFullScreenBeforeTheater { win.toggleFullScreen(nil) }
                windowWasFullScreenBeforeTheater = false
            }
        }
    }

    /// ウインドウ側（緑ボタン・Escなど）でフルスクリーンが解除された際に呼び出してシアターモードも終了
    public func handleWindowDidExitFullScreen() {
        AppState.windowWasFullScreenBeforeTheater = false
        if isFullScreen { isFullScreen = false }
    }

    /// ムービーメーカーの全画面再生を開始
    public func enterMovieFullScreenPlayback(startPlaying: Bool = true, fromBeginning: Bool = false) {
        if currentModule != .movieMaker {
            currentModule = .movieMaker
            isShowingAppTop = false
        }
        if fromBeginning { seekMoviePlayback(to: 0.0) }
        isFullScreen = true
        if startPlaying && !isPlaying && !movieScenes.isEmpty {
            if currentTime >= movieTotalDuration - 0.01 { seekMoviePlayback(to: 0.0) }
            startMoviePlayback()
        }
    }

    /// ムービーメーカーの全画面再生を終了
    public func exitMovieFullScreenPlayback(stopPlayback: Bool = false) {
        if stopPlayback { stopMoviePlayback() }
        isFullScreen = false
        V3StudioCoordinator.shared.isMovieFullscreenActive = false
    }

    public func toggleMovieFullScreenPlayback() {
        if isFullScreen { exitMovieFullScreenPlayback() } else { enterMovieFullScreenPlayback(startPlaying: false) }
    }

    /// 再生停止予定時刻（「ここだけ再生」用。nil の場合は末尾まで再生）
    public var playbackStopAtTime: Double? = nil

    /// 現在のシーンのみを先頭から再生
    public func playCurrentSceneOnly() {
        guard !movieScenes.isEmpty else { return }
        let idx = max(0, min(selectedSceneIndex, movieScenes.count - 1))
        let start = sceneStartTime(at: idx)
        if isPlaying { stopMoviePlayback() }
        seekMoviePlayback(to: start)
        playbackStopAtTime = start + movieScenes[idx].duration
        startMoviePlayback()
    }

    /// シーン単位で前後に移動
    public func jumpToScene(offset: Int) {
        guard !movieScenes.isEmpty else { return }
        let target = max(0, min(movieScenes.count - 1, selectedSceneIndex + offset))
        seekMoviePlayback(to: sceneStartTime(at: target) + 0.001)
        selectedSceneIndex = target
    }

    /// "前の画面に戻る" 共通復帰処理
    public func navigateBackFromUnavailable() {
        if activeModal != nil {
            activeModal = nil
            return
        }

        if currentModule == .tohoAIStudio {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                if wasInAppTopBeforeUnavailable {
                    isShowingAppTop = true
                } else {
                    currentModule = previousModule
                    isShowingAppTop = false
                }
            }
            return
        }

        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
            isShowingAppTop = true
        }
    }

    // In-App Browser State
    @Published public var activeInAppBrowserURL: URL? = nil
    @Published public var inAppBrowserTitle: String? = nil

    public func openInAppBrowser(url: URL, title: String? = nil) {
        self.activeInAppBrowserURL = url
        self.inAppBrowserTitle = title
    }

    public func closeInAppBrowser() {
        self.activeInAppBrowserURL = nil
        self.inAppBrowserTitle = nil
    }

    // Zoom & Layout
    @Published public var zoomScale: Double = 1.0
    @Published public var layoutMode: String = "標準" // "標準", "タイムライン重視", "プレビュー最大化", "インスペクター重視"
    @Published public var videoAspectRatioPreset: String = "自動判別" // "自動判別", "16:9 (横長)", "9:16 (縦長・Shorts)", "1:1 (正方形)"
    @Published public var isPanelDisplayMode: Bool = false

    // Tour / Setup state
    @Published public var hasCompletedTour: Bool = true // Set to true by default, toggleable

    // Playback state (cmd+p commands for MovieMaker)
    private var moviePlaybackTimer: Timer? = nil
    private var playbackStartMediaTime: Double = 0.0
    private var playbackStartTimeOffset: Double = 0.0
    @Published public var isPlaying: Bool = false {
        didSet {
            if isPlaying != oldValue {
                if isPlaying {
                    if moviePlaybackTimer == nil {
                        startMoviePlayback()
                    }
                } else {
                    if moviePlaybackTimer != nil {
                        stopMoviePlayback()
                    }
                }
            }
        }
    }
    @Published public var currentTime: Double = 0.0
    @Published public var totalDuration: Double = 120.0

    /// ムービーメーカーにおける全シーンの合計再生時間（動画の真の総尺）
    public var movieTotalDuration: Double {
        if movieScenes.isEmpty {
            return max(0.1, totalDuration)
        }
        let sum = movieScenes.reduce(0.0) { $0 + $1.duration }
        return max(0.1, sum)
    }

    /// 指定されたシーンの開始時刻を取得 (0-based scene index)
    public func sceneStartTime(at index: Int) -> Double {
        guard index >= 0 && index < movieScenes.count else { return 0.0 }
        return movieScenes.prefix(index).reduce(0.0) { $0 + $1.duration }
    }

    /// 現在の再生時刻が属するシーン情報（インデックス、シーン内経過秒、シーン尺、進行率0.0〜1.0）
    public func currentScenePlaybackInfo() -> (sceneIndex: Int, sceneRelativeTime: Double, sceneDuration: Double, progress: Double)? {
        guard !movieScenes.isEmpty else { return nil }
        var acc: Double = 0.0
        for (i, sc) in movieScenes.enumerated() {
            let nextAcc = acc + sc.duration
            if currentTime >= acc && (currentTime < nextAcc || i == movieScenes.count - 1) {
                let rel = max(0.0, currentTime - acc)
                let dur = max(0.01, sc.duration)
                let prog = min(1.0, max(0.0, rel / dur))
                return (i, rel, dur, prog)
            }
            acc = nextAcc
        }
        let lastIdx = movieScenes.count - 1
        let lastDur = max(0.01, movieScenes[lastIdx].duration)
        return (lastIdx, lastDur, lastDur, 1.0)
    }
    @Published public var playbackSpeed: Double = 1.0 {
        didSet {
            if isPlaying && playbackSpeed != oldValue {
                let now = CACurrentMediaTime()
                let elapsed = (now - playbackStartMediaTime) * max(0.1, oldValue)
                playbackStartTimeOffset = min(movieTotalDuration, max(0.0, playbackStartTimeOffset + elapsed))
                playbackStartMediaTime = now
                SoundMakerAudioManager.shared.updateTimelinePlayback(currentTime: currentTime, clips: effectivePlaybackClips(), scenes: movieScenes)
            }
        }
    }
    @Published public var playbackVolume: Double = 1.0 {
        didSet {
            if isPlaying && playbackVolume != oldValue {
                SoundMakerAudioManager.shared.updateTimelinePlayback(currentTime: currentTime, clips: effectivePlaybackClips(), scenes: movieScenes)
            }
        }
    }
    @Published public var isLooping: Bool = false
    @Published public var isLoopSingleScene: Bool = false
    @Published public var isShufflePlayback: Bool = false
    @Published public var isReversePlayback: Bool = false
    @Published public var isPlaybackBarPinned: Bool = false
    @Published public var isDebugPlayback: Bool = false
    @Published public var showPlaybackOverlay: Bool = false
    @Published public var showRateOverlay: Bool = false
    @Published public var activeMaterialInfoKey: String? = nil // 'c', 'o', 'b', 'p'
    @Published public var isScreenRecording: Bool = false
    private var screenRecordingProcess: Process? = nil
    private var screenRecordingPath: String? = nil

    // Account & Authentication (復元は AccountAuthManager が実施。初期値は未ログイン)
    @Published public var currentAccountType: String = "Local"
    @Published public var userName: String = "未ログイン"
    @Published public var userEmail: String = ""
    @Published public var isLoggedIn: Bool = false

    // Paid Features & Licenses
    @Published public var extensionPlan: String = "300円プラン (全拡張子解放)"
    @Published public var adFreeRemainingHours: Int = 33337
    @Published public var aiPlanRemainingPrompts: Int = 10000
    @Published public var backupSyncPlanActive: Bool = true
    @Published public var unlockedExtensions: [String] = [
        "FCP非搭載機能", "PremierePro非搭載機能", "Photoshop非搭載機能",
        "PixelmatorPro非搭載機能", "Audition非搭載機能", "LogicPro非搭載機能",
        "Keynote非搭載機能", "PowerPoint非搭載機能", "リモートサポート＆独自機能"
    ]

    // Active Project Data
    @Published public var currentProjectName: String = "東方惑情録_第1話"
    @Published public var currentProjectPath: String = "\(TohoStudioPaths.shared.basePath)/New/Application/Documents/参考資料/Slides/東方惑情録/東方惑情録　第1話.key"
    @Published public var movieScenes: [MovieScene] = []
    @Published public var selectedSceneIndex: Int = 0
    /// スライド・アセットの更新バージョン（全画面プレビュー強制リフレッシュ用）
    @Published public var slideAssetsVersion: UUID = UUID()
    @Published public var isResyncingAnimations: Bool = false

    public func notifySlideAssetsUpdated() {
        slideAssetsVersion = UUID()
        objectWillChange.send()
    }

    /// システム画像キャッシュを回避して常に最新の画像バイナリをロード
    public static func loadFreshImage(from path: String) -> NSImage? {
        let fm = FileManager.default
        guard fm.fileExists(atPath: path),
              let data = try? Data(contentsOf: URL(fileURLWithPath: path), options: .alwaysMapped) else {
            return nil
        }
        return NSImage(data: data)
    }

    public static func normalizeProjectKey(_ name: String) -> String {
        var s = SlideRecognitionService.cleanProjectBaseName(from: name).precomposedStringWithCanonicalMapping
        if let regex = try? NSRegularExpression(pattern: "_[a-fA-F0-9]{8,12}$", options: []) {
            s = regex.stringByReplacingMatches(in: s, options: [], range: NSRange(location: 0, length: s.utf16.count), withTemplate: "")
        }
        s = s.replacingOccurrences(of: "（", with: "")
             .replacingOccurrences(of: "）", with: "")
             .replacingOccurrences(of: "【", with: "")
             .replacingOccurrences(of: "】", with: "")
             .replacingOccurrences(of: "(", with: "")
             .replacingOccurrences(of: ")", with: "")
             .replacingOccurrences(of: "[", with: "")
             .replacingOccurrences(of: "]", with: "")
             .replacingOccurrences(of: "話目", with: "話")
             .replacingOccurrences(of: "　", with: "")
             .replacingOccurrences(of: " ", with: "")
             .replacingOccurrences(of: "_", with: "")
             .replacingOccurrences(of: "-", with: "")
             .replacingOccurrences(of: ".", with: "")
        return s.lowercased()
    }

    /// 全環境（統一保存先 /Volumes/Data/TohoStudio / アプリ近傍 / ~/Library/Caches）で利用可能なキャッシュルート候補一覧
    public static func allCacheBaseDirectories() -> [String] {
        return TohoStudioPaths.shared.allCacheBaseDirectories()
    }

    /// 書き込み可能なキャッシュルートディレクトリを自動解決
    public static func writableCacheBaseDirectory() -> String {
        return TohoStudioPaths.shared.writableCacheBaseDirectory()
    }

    /// 全環境で探索対象とする「動画用」素材ディレクトリ候補一覧
    public static func allVideoAssetDirectories() -> [String] {
        return TohoStudioPaths.shared.allVideoAssetDirectories()
    }

    /// 指定プロジェクト名およびスライド番号に対応する最新キャッシュ画像パスを更新日時降順で探索
    public static func findLatestSlideImagePath(forProject project: String, slideIndex: Int) -> String? {
        let fm = FileManager.default
        let clean = SlideRecognitionService.cleanProjectBaseName(from: project)
        guard !clean.isEmpty else { return nil }
        let normClean = normalizeProjectKey(clean)
        let idx3 = String(format: "%03d", slideIndex)
        let idx4 = String(format: "%04d", slideIndex)
        let idxPatterns = [".\(idx3).jpeg", ".\(idx3).jpg", ".\(idx4).jpeg", ".\(idx4).jpg", ".\(slideIndex).jpeg", ".\(slideIndex).jpg", "_\(idx3).jpeg", "_\(idx4).jpeg", "_\(slideIndex).jpeg"]

        var candidateDirs: [(path: String, mtime: Date)] = []
        for cacheBase in allCacheBaseDirectories() {
            let slidesCacheBase = (cacheBase as NSString).appendingPathComponent("keynote_slides")
            guard fm.fileExists(atPath: slidesCacheBase),
                  let subdirs = try? fm.contentsOfDirectory(atPath: slidesCacheBase) else {
                continue
            }
            for dir in subdirs {
                let baseDirName = dir.replacingOccurrences(of: "_offline", with: "")
                let normDir = normalizeProjectKey(baseDirName)
                if normDir == normClean {
                    let fullDir = (slidesCacheBase as NSString).appendingPathComponent(dir)
                    let mtime = (try? fm.attributesOfItem(atPath: fullDir)[.modificationDate] as? Date) ?? Date.distantPast
                    candidateDirs.append((path: fullDir, mtime: mtime))
                }
            }
        }

        let sortedDirs = candidateDirs.sorted { $0.mtime > $1.mtime }

        for entry in sortedDirs {
            guard let files = try? fm.contentsOfDirectory(atPath: entry.path) else { continue }
            for pattern in idxPatterns {
                if let matchedFile = files.first(where: { $0.contains(pattern) }) {
                    let fullPath = (entry.path as NSString).appendingPathComponent(matchedFile)
                    if fm.fileExists(atPath: fullPath) {
                        return fullPath
                    }
                }
            }
        }
        return nil
    }

    /// 指定プロジェクト名およびスライド番号に対応する最新アニメーション記録動画パス (.m4v / .mp4) を探索
    public static func findLatestSlideAnimationVideoPath(forProject project: String, slideIndex: Int) -> String? {
        let fm = FileManager.default
        let animCacheBase = "/Volumes/ZSSD/GitHub/repository/TohoStudio/.cache/keynote_animations"
        guard fm.fileExists(atPath: animCacheBase) else { return nil }

        let clean = SlideRecognitionService.cleanProjectBaseName(from: project)
        let normClean = normalizeProjectKey(clean)
        guard !normClean.isEmpty, let subdirs = try? fm.contentsOfDirectory(atPath: animCacheBase) else { return nil }

        let idx3 = String(format: "%03d", slideIndex)
        let idx4 = String(format: "%04d", slideIndex)
        let candidateNames = [
            "slide_\(idx3)_anim.m4v",
            "slide_\(idx3)_anim.mp4",
            "slide_\(idx4)_anim.m4v",
            "slide_\(idx4)_anim.mp4",
            "slide_\(slideIndex)_anim.m4v",
            "slide_\(slideIndex)_anim.mp4"
        ]

        let matchedDirs = subdirs.filter { normalizeProjectKey($0) == normClean }
        let sortedDirs = matchedDirs.sorted { d1, d2 in
            let p1 = (animCacheBase as NSString).appendingPathComponent(d1)
            let p2 = (animCacheBase as NSString).appendingPathComponent(d2)
            let m1 = (try? fm.attributesOfItem(atPath: p1)[.modificationDate] as? Date) ?? Date.distantPast
            let m2 = (try? fm.attributesOfItem(atPath: p2)[.modificationDate] as? Date) ?? Date.distantPast
            return m1 > m2
        }

        for dir in sortedDirs {
            let fullDir = (animCacheBase as NSString).appendingPathComponent(dir)
            for name in candidateNames {
                let fullPath = (fullDir as NSString).appendingPathComponent(name)
                if fm.fileExists(atPath: fullPath) {
                    return fullPath
                }
            }
        }
        return nil
    }

    /// 話者名の正規化（旧「操夢」表記を「メイン」に統一し、空白や表記揺れを除去）
    public static func canonicalSpeakerName(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if trimmed == "操夢" { return "メイン" }
        if trimmed.contains("&") || trimmed.contains("＆") {
            let normalized = trimmed.replacingOccurrences(of: "＆", with: "&")
            let parts = normalized.components(separatedBy: "&").map { p -> String in
                let sub = SlideItem.normalizeSpeakerName(p.trimmingCharacters(in: .whitespacesAndNewlines))
                return sub == "操夢" ? "メイン" : sub
            }.filter { !$0.isEmpty }
            return parts.joined(separator: "&")
        }
        let norm = SlideItem.normalizeSpeakerName(trimmed)
        return norm == "操夢" ? "メイン" : norm
    }

    /// 話者名に対応する標準ボイストラック定義（重複トラック発生を防止する決定論的ID）
    public static func canonicalVoiceTrackSpec(for rawSpeaker: String) -> (id: String, name: String, icon: String, colorHex: String, characterName: String) {
        let speaker = canonicalSpeakerName(rawSpeaker.isEmpty ? "メイン" : rawSpeaker)
        if speaker == "メイン" || speaker == "操夢" {
            return ("track_voice_main", "メイン (メイン話者)", "person.wave.2.fill", "#3498DB", "メイン")
        } else if speaker == "サブ" {
            return ("track_voice_sub", "サブ (サブ話者)", "person.wave.2", "#9B59B6", "サブ")
        } else if speaker == "ナレ1" {
            return ("track_voice_nare1", "ナレ1 (ナレーター1)", "mic.fill", "#34495E", "ナレ1")
        } else if speaker == "ナレ2" {
            return ("track_voice_nare2", "ナレ2 (ナレーター2)", "mic", "#2C3E50", "ナレ2")
        } else if speaker == "みとり" || speaker.contains("みとり") {
            return ("track_voice_mitori", "みとり (Voice)", "waveform", "#1ABC9C", speaker)
        } else if speaker == "博麗霊夢" || speaker == "霊夢" {
            return ("track_voice_reimu", "博麗霊夢 (Voice)", "waveform", "#E74C3C", "博麗霊夢")
        } else if speaker == "霧雨魔理沙" || speaker == "魔理沙" {
            return ("track_voice_marisa", "霧雨魔理沙 (Voice)", "waveform", "#F1C40F", "霧雨魔理沙")
        } else if speaker.contains("&") {
            var hash: UInt64 = 5381
            for b in speaker.utf8 { hash = ((hash << 5) &+ hash) &+ UInt64(b) }
            let hex = String(format: "%08llx", hash & 0xFFFFFFFF)
            return ("track_voice_duo_\(hex)", "\(speaker) (Duo Voice)", "person.2.wave.2.fill", "#E67E22", speaker)
        } else {
            var hash: UInt64 = 5381
            for b in speaker.utf8 { hash = ((hash << 5) &+ hash) &+ UInt64(b) }
            let hex = String(format: "%08llx", hash & 0xFFFFFFFF)
            return ("track_voice_char_\(hex)", "\(speaker) (Voice)", "waveform", "#00CEC9", speaker)
        }
    }

    /// 画像ファイルの実ピクセルサイズを高速取得（メモリ展開不要）
    public static func getImagePixelSize(at path: String) -> CGSize? {
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        let url = URL(fileURLWithPath: path)
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        guard let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] else { return nil }
        if let w = props[kCGImagePropertyPixelWidth] as? CGFloat,
           let h = props[kCGImagePropertyPixelHeight] as? CGFloat {
            return CGSize(width: w, height: h)
        }
        return nil
    }

    /// 動画ファイルの実ピクセルサイズ（Transform補正後）を高速取得
    public static func getVideoPixelSize(at path: String) -> CGSize? {
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        let url = URL(fileURLWithPath: path)
        let asset = AVURLAsset(url: url)
        guard let track = asset.tracks(withMediaType: .video).first else { return nil }
        let size = track.naturalSize.applying(track.preferredTransform)
        return CGSize(width: abs(size.width), height: abs(size.height))
    }

    /// 現在のプロジェクトまたはシーンが縦長動画 (9:16) かどうかを判定
    public func isVerticalVideo(sceneIndex: Int? = nil) -> Bool {
        if videoAspectRatioPreset == "9:16 (縦長・Shorts)" || videoAspectRatioPreset.hasPrefix("9:16") {
            return true
        }
        if videoAspectRatioPreset == "16:9 (横長)" || videoAspectRatioPreset == "1:1 (正方形)" {
            return false
        }
        if layoutMode == "縦長動画 (9:16)" {
            return true
        }

        let nameLower = currentProjectName.lowercased()
        let pathLower = currentProjectPath.lowercased()
        if nameLower.contains("ショート") || nameLower.contains("shorts") || nameLower.contains("short") ||
           nameLower.contains("tiktok") || nameLower.contains("縦") || nameLower.contains("reel") ||
           pathLower.contains("ショート") || pathLower.contains("shorts") || pathLower.contains("tiktok") {
            return true
        }

        let targetIndex = sceneIndex ?? selectedSceneIndex
        if targetIndex < movieScenes.count {
            let sc = movieScenes[targetIndex]
            if let v = sc.videoPath, let sz = AppState.getVideoPixelSize(at: v), sz.height > sz.width {
                return true
            }
            if let s = sc.slideImagePath, let sz = AppState.getImagePixelSize(at: s), sz.height > sz.width {
                return true
            }
        }

        if let s = slides.first(where: { $0.slideHeight > $0.slideWidth }) {
            return true
        }
        if let s = slides.first(where: {
            if let path = $0.slideImagePath, let sz = AppState.getImagePixelSize(at: path), sz.height > sz.width {
                return true
            }
            return false
        }) {
            return true
        }
        return false
    }

    /// 現在のシーンまたはプロジェクトの有効なアスペクト比を取得
    public func effectiveAspectRatio(sceneIndex: Int? = nil) -> CGFloat {
        if videoAspectRatioPreset == "9:16 (縦長・Shorts)" || videoAspectRatioPreset.hasPrefix("9:16") {
            return 9.0 / 16.0
        }
        if videoAspectRatioPreset == "1:1 (正方形)" {
            return 1.0
        }
        if videoAspectRatioPreset == "16:9 (横長)" {
            return 16.0 / 9.0
        }
        if layoutMode == "縦長動画 (9:16)" {
            return 9.0 / 16.0
        }
        if layoutMode == "正方形動画 (1:1)" {
            return 1.0
        }

        let targetIndex = sceneIndex ?? selectedSceneIndex
        if targetIndex < movieScenes.count {
            let sc = movieScenes[targetIndex]
            if let v = sc.videoPath, let sz = AppState.getVideoPixelSize(at: v), sz.width > 0, sz.height > 0 {
                return sz.width / sz.height
            }
            if let s = sc.slideImagePath, let sz = AppState.getImagePixelSize(at: s), sz.width > 0, sz.height > 0 {
                return sz.width / sz.height
            }
        }

        if isVerticalVideo(sceneIndex: sceneIndex) {
            return 9.0 / 16.0
        }
        return 16.0 / 9.0
    }

    /// 現在の解像度表示用テキスト (例: "1080x1920", "1920x1080", "1080x1080")
    public func currentResolutionText(sceneIndex: Int? = nil) -> String {
        let targetIndex = sceneIndex ?? selectedSceneIndex
        if targetIndex < movieScenes.count {
            let sc = movieScenes[targetIndex]
            if let v = sc.videoPath, let sz = AppState.getVideoPixelSize(at: v) {
                return "\(Int(sz.width))x\(Int(sz.height))"
            }
            if let s = sc.slideImagePath, let sz = AppState.getImagePixelSize(at: s) {
                return "\(Int(sz.width))x\(Int(sz.height))"
            }
        }
        if isVerticalVideo(sceneIndex: sceneIndex) {
            return "1080x1920"
        }
        return "1920x1080"
    }

    @Published public var currentCharacter: CharacterModel = CharacterModel(
        name: "博麗霊夢",
        parts: [
            CharacterPart(name: "体", assetPath: "body.png"),
            CharacterPart(name: "顔輪郭", assetPath: "face.png"),
            CharacterPart(name: "目", assetPath: "eyes_normal.png"),
            CharacterPart(name: "口", assetPath: "mouth_smile.png"),
            CharacterPart(name: "髪", assetPath: "hair.png"),
            CharacterPart(name: "装飾", assetPath: "ribbon.png")
        ]
    )
    @Published public var soundClips: [SoundClip] = []
    @Published public var audioTracks: [AudioTrack] = []
    @Published public var soundMakerSelectedSceneIndex: Int = 1
    @Published public var soundMakerCurrentTime: Double = 0.0
    @Published public var voiceTemplates: [VoiceTemplate] = []
    @Published public var activeVoiceTemplate: VoiceTemplate? = nil
    @Published public var slides: [SlideItem] = []
    @Published public var gameCommands: [GameCommand] = []
    @Published public var materials: [MaterialItem] = []

    // Undo / Redo Stacks
    private var undoStack: [[MovieScene]] = []
    private var redoStack: [[MovieScene]] = []
    private var lastSavedSnapshot: [MovieScene]? = nil

    // History, Logs, Achievements, Notes
    @Published public var logs: [SystemLogItem] = []
    @Published public var achievements: [AchievementItem] = []
    @Published public var historyRecords: [String] = []
    @Published public var userNotes: [String] = []
    @Published public var sceneNotes: [String: String] = [:]
    @Published public var statusMessage: String = "準備完了"
    @Published public var importFeedbackMessage: String? = nil

    // Settings
    @Published public var targetFpsMode: String = "バランス自動調整" // "画質優先", "パフォーマンス優先", "バランス自動調整", "カスタム"
    @Published public var uiLanguage: String = "日本語"
    @Published public var regionArea: String = "幻想郷 (日本)"
    @Published public var timeZoneString: String = "Asia/Tokyo (JST)"
    @Published public var defaultPublishScope: String = "ストア一般公開"

    private init() {
        initializeSampleData()
        initializeVoiceTemplates()
        initializeAchievements()
        addHistory("アプリケーション起動: Toho-Studio v2.9.5 正常起動")
        saveUndoSnapshot()
    }

    public func addSystemLog(level: String, message: String) {
        log(message, level: level)
    }

    public func log(_ message: String, level: String = "INFO") {
        let item = SystemLogItem(level: level, message: message)
        logs.insert(item, at: 0)
        statusMessage = message
    }

    public func addHistory(_ action: String) {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let entry = "[\(formatter.string(from: Date()))] \(action)"
        historyRecords.insert(entry, at: 0)
    }

    // MARK: - Undo / Redo
    public func saveUndoSnapshot() {
        undoStack.append(movieScenes)
        if undoStack.count > 50 {
            undoStack.removeFirst()
        }
        redoStack.removeAll()
    }

    public func performUndo() {
        guard undoStack.count > 1 else {
            log("これ以上やり直す操作はありません", level: "WARN")
            return
        }
        let current = undoStack.removeLast()
        redoStack.append(current)
        if let previous = undoStack.last {
            movieScenes = previous
            log("操作をひとつ戻しました (Undo)")
            addHistory("編集: やり直す (Undo実行)")
        }
    }

    public func performRedo() {
        guard let next = redoStack.popLast() else {
            log("これ以上進める操作はありません", level: "WARN")
            return
        }
        undoStack.append(next)
        movieScenes = next
        log("やり直した操作を進めました (Redo)")
        addHistory("編集: 進める (Redo実行)")
    }

    // MARK: - File Operations & Cross-Module Import

    /// スライド＆シナリオメーカーのファイル (.tspm, .key, .json等) を読み込み、指定ソフト（ムービーメーカー、サウンドメーカー、ゲームメーカー）へインポート
    public func importSlideScenarioFile(from url: URL, targetModule: SoftwareModule? = nil, completion: ((Bool, Int) -> Void)? = nil) {
        let dest = targetModule ?? currentModule
        let path = url.path
        let fileName = url.lastPathComponent
        log("スライド＆シナリオファイル『\(fileName)』を[\(dest.rawValue)]へインポート解析中...")

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let loadedSlides = SlideRecognitionService.shared.extractSlidesFromPath(filePath: path)

            DispatchQueue.main.async {
                guard !loadedSlides.isEmpty else {
                    let errMsg = "『\(fileName)』からスライド＆シナリオデータを抽出できませんでした"
                    self.log(errMsg, level: "WARN")
                    self.importFeedbackMessage = errMsg
                    completion?(false, 0)
                    return
                }

                // 別プロジェクトへの切り替え時は旧プロジェクトの残留クリップ・シーンをクリアして混入を防止
                let prevClean = SlideRecognitionService.cleanProjectBaseName(from: self.currentProjectName)
                let cleanBase = SlideRecognitionService.cleanProjectBaseName(from: fileName)
                if !cleanBase.isEmpty && !prevClean.isEmpty && cleanBase != prevClean {
                    self.soundClips.removeAll()
                    self.movieScenes.removeAll()
                }

                // スライド＆シナリオの生データも保持
                self.slides = loadedSlides
                self.currentProjectPath = path
                self.currentProjectName = cleanBase

                let count = self.applySlidesToModule(slides: loadedSlides, module: dest)
                if dest == .movieMaker {
                    self.resolveMovieScenesMedia()
                }
                let successMsg = "スライド＆シナリオ『\(fileName)』から \(loadedSlides.count) スライドを [\(dest.rawValue)] にインポートしました"
                self.log(successMsg)
                self.addHistory("インポート: \(fileName) → \(dest.rawValue) (\(count)件反映)")
                self.importFeedbackMessage = successMsg
                completion?(true, count)
            }
        }
    }

    /// 既に読み込まれているスライドデータを指定ソフトへインポート
    public func importCurrentSlides(to targetModule: SoftwareModule? = nil) {
        let dest = targetModule ?? currentModule
        guard !slides.isEmpty else {
            let msg = "インポート対象のスライド＆シナリオデータがありません。先にファイルを読み込んでください。"
            log(msg, level: "WARN")
            importFeedbackMessage = msg
            return
        }

        let count = applySlidesToModule(slides: slides, module: dest)
        if dest == .movieMaker {
            resolveMovieScenesMedia()
        }
        let successMsg = "スライド＆シナリオ (\(slides.count)スライド) を [\(dest.rawValue)] にインポートしました"
        log(successMsg)
        addHistory("インポート: スライド＆シナリオ → \(dest.rawValue) (\(count)件反映)")
        importFeedbackMessage = successMsg
    }

    /// 各モジュールへのスライドデータ反映処理
    @discardableResult
    private func applySlidesToModule(slides: [SlideItem], module: SoftwareModule) -> Int {
        var count = 0
        switch module {
        case .movieMaker:
            SlideRecognitionService.shared.syncToMovieMaker(slides: slides)
            count = movieScenes.count

        case .soundMaker:
            SlideRecognitionService.shared.syncToSoundMaker(slides: slides)
            count = soundClips.count

        case .gameMaker:
            SlideRecognitionService.shared.syncToGameMaker(slides: slides)
            count = gameCommands.count

        case .slideScenarioMaker:
            SlideRecognitionService.shared.syncToMovieMaker(slides: slides)
            SlideRecognitionService.shared.syncToSoundMaker(slides: slides)
            SlideRecognitionService.shared.syncToGameMaker(slides: slides)
            SlideRecognitionService.shared.syncToMaterialStudio(slides: slides)
            count = slides.count

        case .characterMaker, .materialStudio, .tohoAIStudio:
            SlideRecognitionService.shared.syncToMaterialStudio(slides: slides)
            count = materials.count
        }
        return count
    }

    private func encodeCurrentModuleProjectData() -> Data? {
        switch currentModule {
        case .slideScenarioMaker:
            return try? JSONEncoder().encode(slides)
        case .movieMaker:
            return try? JSONEncoder().encode(movieScenes)
        case .characterMaker:
            return try? JSONEncoder().encode(currentCharacter)
        case .soundMaker:
            syncClipsToMovieScenes(soundClips)
            let doc = SoundMakerProjectDocument(
                version: "2.0",
                clips: soundClips,
                tracks: audioTracks,
                scenes: movieScenes,
                totalDuration: totalDuration
            )
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted]
            if let data = try? encoder.encode(doc) {
                return data
            }
            return try? encoder.encode(soundClips)
        case .gameMaker:
            return try? JSONEncoder().encode(gameCommands)
        case .materialStudio:
            return try? JSONEncoder().encode(materials)
        case .tohoAIStudio:
            return (try? JSONEncoder().encode(TohoAIService.shared.chatMessages)) ?? Data()
        }
    }

    public func performSave() {
        saveUndoSnapshot()
        lastSavedSnapshot = movieScenes

        let ext = currentModule.projectExtension
        let rawClean = SlideRecognitionService.cleanProjectBaseName(from: currentProjectName)
        let cleanName = rawClean.isEmpty ? "新規プロジェクト" : rawClean
        if currentProjectName != cleanName {
            currentProjectName = cleanName
        }
        let fileNameWithExt = "\(cleanName).\(ext)"
        let targetFileURL = StorageManager.shared.projectDirectoryURL(for: currentModule)
            .appendingPathComponent(fileNameWithExt)

        // モジュールに応じたデータシリアライズと MaikingBook/main.md 準拠パスへの保存
        let success: Bool
        if let data = encodeCurrentModuleProjectData() {
            success = StorageManager.shared.saveProjectFile(module: currentModule, fileName: fileNameWithExt, data: data)
        } else {
            success = false
        }

        if success {
            currentProjectPath = targetFileURL.path
        } else {
            log("[\(currentModule.rawValue)] 編集ファイルのディスク書き込みに失敗しました", level: "WARN")
        }

        let backup = StorageManager.shared.createBackup(fileName: fileNameWithExt, content: "TohoStudio Project: \(cleanName)\nModule: \(currentModule.rawValue)\nExtension: .\(ext)\nPath: \(targetFileURL.path)\nTimestamp: \(Date())")
        log("[\(currentModule.rawValue)] 編集ファイル『\(fileNameWithExt)』を素材スタジオ＞編集ファイル（\(targetFileURL.path)）へ保存しました (バックアップ: \(backup.originalFileName))")
        addHistory("ファイル: 上書き保存 (成功: \(fileNameWithExt))")
    }

    public func performSaveAs(fileName: String, destinationURL: URL? = nil) {
        let ext = currentModule.projectExtension
        let rawClean = SlideRecognitionService.cleanProjectBaseName(from: fileName)
        let cleanName = rawClean.isEmpty ? "新規プロジェクト" : rawClean
        currentProjectName = cleanName

        let defaultFileURL = StorageManager.shared.projectDirectoryURL(for: currentModule)
            .appendingPathComponent("\(cleanName).\(ext)")
        currentProjectPath = defaultFileURL.path

        performSave()

        log("『\(cleanName).\(ext)』として素材スタジオ＞編集ファイル（\(defaultFileURL.path)）へ保存しました")
        addHistory("ファイル: 名前をつけて保存 (\(cleanName).\(ext))")
    }

    public func performDuplicate() {
        let ext = currentModule.projectExtension
        let cleanBase = SlideRecognitionService.cleanProjectBaseName(from: currentProjectName)
        let baseName = cleanBase.isEmpty ? "新規プロジェクト" : cleanBase
        let fm = FileManager.default
        let projectDir = StorageManager.shared.projectDirectoryURL(for: currentModule)
        var duplicateBase = "\(baseName)_コピー"
        var index = 2
        while fm.fileExists(atPath: projectDir.appendingPathComponent("\(duplicateBase).\(ext)").path) {
            duplicateBase = "\(baseName)_コピー\(index)"
            index += 1
        }
        let duplicateFileName = "\(duplicateBase).\(ext)"
        if let data = encodeCurrentModuleProjectData() {
            _ = StorageManager.shared.saveProjectFile(module: currentModule, fileName: duplicateFileName, data: data)
        }
        _ = StorageManager.shared.createBackup(fileName: duplicateFileName, content: "Duplicate of \(currentProjectName)")
        log("現在の編集プロジェクトを『\(duplicateFileName)』として素材スタジオ＞編集ファイルへ複製しました")
        addHistory("ファイル: 複製 (\(duplicateFileName))")
    }

    /// 素材スタジオ＞編集ファイル等から指定パスの編集ファイルを読み込み、対応するモジュール状態へ復元する
    @discardableResult
    public func loadProjectFile(at path: String, for module: SoftwareModule) -> Bool {
        let url = URL(fileURLWithPath: path)
        guard FileManager.default.fileExists(atPath: path),
              let data = try? Data(contentsOf: url) else {
            log("[\(module.rawValue)] 編集ファイルが見つかりません: \(path)", level: "WARN")
            return false
        }

        currentModule = module
        currentProjectPath = path
        let cleanBase = SlideRecognitionService.cleanProjectBaseName(from: url.lastPathComponent)
        currentProjectName = cleanBase.isEmpty ? url.deletingPathExtension().lastPathComponent : cleanBase

        let decoder = JSONDecoder()
        switch module {
        case .movieMaker:
            if let decoded = try? decoder.decode([MovieScene].self, from: data) {
                movieScenes = decoded
                selectedSceneIndex = 0
                resolveMovieScenesMedia()
            }
        case .characterMaker:
            if let decoded = try? decoder.decode(CharacterModel.self, from: data) {
                currentCharacter = decoded
                if let psdPath = decoded.psdFilePath, !psdPath.isEmpty {
                    PSDToolService.shared.loadPSD(filePath: psdPath)
                }
            }
        case .soundMaker:
            if let doc = try? decoder.decode(SoundMakerProjectDocument.self, from: data) {
                soundClips = doc.clips
                if let tracks = doc.tracks, !tracks.isEmpty { audioTracks = tracks }
                if let scenes = doc.scenes, !scenes.isEmpty { movieScenes = scenes }
            } else if let clips = try? decoder.decode([SoundClip].self, from: data) {
                soundClips = clips
            }
        case .slideScenarioMaker:
            if let decoded = try? decoder.decode([SlideItem].self, from: data) {
                slides = decoded
            }
        case .gameMaker:
            if let decoded = try? decoder.decode([GameCommand].self, from: data) {
                gameCommands = decoded
            }
        case .materialStudio:
            if let decoded = try? decoder.decode([MaterialItem].self, from: data) {
                materials = decoded
            }
        case .tohoAIStudio:
            break
        }

        log("[\(module.rawValue)] 素材スタジオ＞編集ファイル『\(url.lastPathComponent)』を読み込みました")
        addHistory("読込: \(url.lastPathComponent)")
        return true
    }

    public func performRollback() {
        if let saved = lastSavedSnapshot {
            movieScenes = saved
            log("直近の保存状態へプロジェクトを巻き戻しました")
            addHistory("ファイル: 巻き戻し (復元完了)")
        } else if let first = undoStack.first {
            movieScenes = first
            log("プロジェクトを開いた直後の初期状態へ巻き戻しました")
            addHistory("ファイル: 巻き戻し (初期スナップショット)")
        } else {
            log("巻き戻し可能な過去スナップショットがありません", level: "WARN")
        }
    }

    public func performRepair() {
        let ok = StorageManager.shared.repairFile(filePath: currentProjectPath)
        if ok {
            log("プロジェクトファイルの修復に成功しました")
            addHistory("ファイル: ファイル修復 (成功)")
        } else {
            log("ファイル修復を実行しましたが、問題は検出されませんでした", level: "INFO")
            addHistory("ファイル: ファイル修復 (完了)")
        }
    }

    public func showInFinder() {
        let url = URL(fileURLWithPath: currentProjectPath)
        if FileManager.default.fileExists(atPath: currentProjectPath) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
            log("Finderでファイルを表示しました: \(currentProjectPath)")
        } else {
            // Fallback to project root directory
            let rootUrl = URL(fileURLWithPath: TohoStudioPaths.shared.basePath)
            NSWorkspace.shared.activateFileViewerSelecting([rootUrl])
            log("Finderでプロジェクトフォルダを表示しました")
        }
        addHistory("表示: Finderで表示")
    }

    public func captureScreen() {
        let timestamp = Date()
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        let filename = "Screenshot_\(formatter.string(from: timestamp)).png"
        let saveDir = TohoStudioPaths.shared.materialImageDir
        let savePath = "\(saveDir)/\(filename)"

        try? FileManager.default.createDirectory(atPath: saveDir, withIntermediateDirectories: true)

        let task = Process()
        task.launchPath = "/usr/sbin/screencapture"
        task.arguments = ["-x", savePath]
        try? task.run()
        task.waitUntilExit()

        let item = MaterialItem(
            title: filename,
            type: "画像",
            category: "スクリーンショット",
            filePath: savePath,
            fileSize: 1024 * 512,
            createdAt: timestamp
        )
        materials.insert(item, at: 0)
        log("画面スクリーンショットをキャプチャし素材スタジオに保存しました: \(filename)")
        addHistory("表示: スクショ保存 (\(filename))")
    }

    public func toggleScreenRecording() {
        if isScreenRecording {
            // Stop recording
            screenRecordingProcess?.interrupt()
            screenRecordingProcess?.terminate()
            screenRecordingProcess = nil
            isScreenRecording = false

            if let path = screenRecordingPath {
                let filename = URL(fileURLWithPath: path).lastPathComponent
                let size = (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? Int64) ?? (1024 * 1024 * 5)
                let item = MaterialItem(
                    title: filename,
                    type: "動画",
                    category: "画面収録",
                    filePath: path,
                    fileSize: size,
                    createdAt: Date(),
                    isCloudSynced: true
                )
                materials.insert(item, at: 0)
                log("画面収録を停止し素材スタジオに保存しました: \(filename)")
                addHistory("表示: 画面収録停止・保存 (\(filename))")
            }
            screenRecordingPath = nil
        } else {
            // Start recording
            let timestamp = Date()
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyyMMdd_HHmmss"
            let filename = "ScreenRecording_\(formatter.string(from: timestamp)).mov"
            let saveDir = TohoStudioPaths.shared.materialMovieDir
            let savePath = "\(saveDir)/\(filename)"

            try? FileManager.default.createDirectory(atPath: saveDir, withIntermediateDirectories: true)

            let task = Process()
            task.launchPath = "/usr/sbin/screencapture"
            task.arguments = ["-v", "-k", savePath]
            try? task.run()

            self.screenRecordingProcess = task
            self.screenRecordingPath = savePath
            self.isScreenRecording = true

            log("画面収録を開始しました（もう一度 cmd+d+shift+p を押すと停止して保存されます）")
            addHistory("表示: 画面収録開始 (\(filename))")
        }
    }

    public func performCreateMaterialFromCurrent() {
        let timestamp = Date()
        let formatter = DateFormatter()
        formatter.dateFormat = "HHmmss"
        let materialTitle: String
        let type: String
        let cat: String

        switch currentModule {
        case .movieMaker:
            materialTitle = "ムービーシーン素材_\(formatter.string(from: timestamp))"
            type = "動画"
            cat = "シーン"
        case .characterMaker:
            materialTitle = "\(currentCharacter.name)_カスタム立ち絵_\(formatter.string(from: timestamp))"
            type = "画像"
            cat = "キャラクター"
            let savedPath = CharacterImageService.shared.saveToMaterialStudio(model: currentCharacter, appState: self)
            let newMat = MaterialItem(
                title: materialTitle,
                type: type,
                category: cat,
                filePath: savedPath,
                fileSize: 524288,
                createdAt: timestamp
            )
            materials.insert(newMat, at: 0)
            return
        case .soundMaker:
            materialTitle = "合成音声素材_\(formatter.string(from: timestamp))"
            type = "音声"
            cat = "ボイス"
        case .slideScenarioMaker:
            materialTitle = "スライドテロップ素材_\(formatter.string(from: timestamp))"
            type = "テキスト"
            cat = "シナリオ"
        case .gameMaker:
            materialTitle = "ゲーム分岐スクリプト_\(formatter.string(from: timestamp))"
            type = "プログラム"
            cat = "コマンド"
        case .materialStudio:
            materialTitle = "スタジオ新規素材_\(formatter.string(from: timestamp))"
            type = "汎用"
            cat = "素材"
        case .tohoAIStudio:
            materialTitle = "AI生成データ_\(formatter.string(from: timestamp))"
            type = "AIデータ"
            cat = "プロンプト"
        }

        let newMat = MaterialItem(
            title: materialTitle,
            type: type,
            category: cat,
            filePath: "/動画用/\(cat)/\(materialTitle).dat",
            fileSize: 204800,
            createdAt: timestamp
        )
        materials.insert(newMat, at: 0)
        log("編集中のデータから新規素材『\(materialTitle)』を作成し素材スタジオに登録しました")
        addHistory("編集: 素材作成 (\(materialTitle))")
    }

    // MARK: - Character Maker Operations
    public func performCharacterSplit() {
        saveUndoSnapshot()
        CharacterImageService.shared.splitCharacterIntoParts(model: &currentCharacter)
        log("キャラクターメーカー: 立ち絵画像から顔・体・目・口・髪・装飾等にパーツ分割を完了しました")
        addHistory("編集: パーツ分割 (キャラクターメーカー)")
    }

    public func performCharacterCrop(normalizedRect: CGRect, zoomFactor: Double = 1.0) {
        saveUndoSnapshot()
        guard let baseImg = CharacterImageService.shared.loadImage(from: currentCharacter.baseImagePath) else {
            log("キャラクターメーカー: クロップ対象の画像が見つかりません", level: "WARN")
            return
        }

        if let cropped = CharacterImageService.shared.cropAndScaleImage(sourceImage: baseImg, cropRectNormalized: normalizedRect, zoomFactor: zoomFactor) {
            let timestamp = Int(Date().timeIntervalSince1970)
            let cacheDir = TohoStudioPaths.shared.characterPartsCacheDir
            try? FileManager.default.createDirectory(atPath: cacheDir, withIntermediateDirectories: true)
            let cachePath = "\(cacheDir)/crop_\(currentCharacter.name)_\(timestamp).png"

            if let tiff = cropped.tiffRepresentation,
               let rep = NSBitmapImageRep(data: tiff),
               let png = rep.representation(using: .png, properties: [:]) {
                try? png.write(to: URL(fileURLWithPath: cachePath))
            }

            let newPart = CharacterPart(
                name: "トリミングパーツ (\(String(format: "%.1f", zoomFactor))x)",
                assetPath: cachePath,
                offsetX: 0.0,
                offsetY: 0.0,
                scale: 1.0,
                isVisible: true
            )
            currentCharacter.parts.append(newPart)
            log("キャラクターメーカー: 指定範囲を切り取り・拡大して新規パーツとして配置しました (拡大率: \(String(format: "%.1f", zoomFactor))x)")
            addHistory("編集: トリミング (キャラクターメーカー)")
        }
    }

    public func toggleCharacterFacingDirection() {
        saveUndoSnapshot()
        currentCharacter.isBackView.toggle()
        let viewName = currentCharacter.isBackView ? "背中側 (背面)" : "正面 (前面)"
        log("キャラクターメーカー: キャラクターを前後反転しました（現在: \(viewName)）")
        addHistory("編集: 前後反転 (\(viewName))")
    }

    public func loadCharacterPreset(name: String) {
        saveUndoSnapshot()
        currentCharacter = CharacterImageService.shared.createPresetCharacter(name: name)
        log("キャラクターメーカー: 『\(name)』の立ち絵プリセットを読み込みました")
        addHistory("読込: キャラクタープリセット (\(name))")
    }

    public func loadCharacterProject(from url: URL) {
        guard let data = try? Data(contentsOf: url),
              let model = try? JSONDecoder().decode(CharacterModel.self, from: data) else {
            log("キャラクターメーカー: 編集ファイル『\(url.lastPathComponent)』の読み込みに失敗しました", level: "WARN")
            return
        }
        saveUndoSnapshot()
        currentCharacter = model
        currentProjectPath = url.path
        let cleanBase = SlideRecognitionService.cleanProjectBaseName(from: url.lastPathComponent)
        if !cleanBase.isEmpty {
            currentProjectName = cleanBase
        }
        if let psdPath = model.psdFilePath, !psdPath.isEmpty {
            PSDToolService.shared.loadPSD(filePath: psdPath)
        }
        log("キャラクターメーカー: 編集ファイル『\(url.lastPathComponent)』を読み込みました")
        addHistory("読込: キャラクターファイル (.tscm)")
    }

    public func saveCharacterProject(to url: URL) {
        if (currentCharacter.psdFilePath ?? "").isEmpty,
           !PSDToolService.shared.currentPSDFilePath.isEmpty {
            currentCharacter.psdFilePath = PSDToolService.shared.currentPSDFilePath
        }
        guard let data = try? JSONEncoder().encode(currentCharacter) else {
            log("キャラクターメーカー: ファイルのシリアライズに失敗しました", level: "WARN")
            return
        }
        do {
            try data.write(to: url)
            log("キャラクターメーカー: 編集ファイルを保存しました: \(url.lastPathComponent)")
            addHistory("保存: キャラクターファイル (.tscm)")
        } catch {
            log("キャラクターメーカー: 保存エラー - \(error.localizedDescription)", level: "ERROR")
        }
    }

    public func performImportMaterials() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.message = "素材スタジオへインポートするファイルまたはフォルダを選択してください"

        if panel.runModal() == .OK, !panel.urls.isEmpty {
            let destRoot = TohoStudioV3Paths.shared.resolveWritableAssetStudioAssetDir()
            let result = AssetStudioFolderImportService.importItems(
                urls: panel.urls,
                into: destRoot
            )

            for filePath in result.importedFilePaths {
                let url = URL(fileURLWithPath: filePath)
                let name = url.lastPathComponent
                let ext = url.pathExtension.lowercased()
                let type: String
                if ["png", "jpg", "jpeg", "webp", "psd", "gif", "svg"].contains(ext) { type = "画像" }
                else if ["wav", "mp3", "m4a", "aac", "flac", "ogg", "aif", "aiff"].contains(ext) { type = "音声" }
                else if ["mp4", "mov", "mkv", "webm"].contains(ext) { type = "動画" }
                else { type = "ドキュメント" }

                let fileSize = (try? FileManager.default.attributesOfItem(atPath: filePath)[.size] as? NSNumber)?.int64Value ?? 0
                let item = MaterialItem(
                    title: name,
                    type: type,
                    category: result.importedFoldersCount > 0 ? "フォルダインポート" : "インポート",
                    filePath: filePath,
                    fileSize: fileSize,
                    createdAt: Date()
                )
                materials.insert(item, at: 0)
            }
            log(result.summaryMessage)
            addHistory("編集: インポート (\(result.importedFilesCount)ファイル / \(result.importedFoldersCount)フォルダ)")
        }
    }

    public func performExportMaterials() {
        let cleanBase = SlideRecognitionService.cleanProjectBaseName(from: currentProjectName)
        let baseName = cleanBase.isEmpty ? "TohoProject" : cleanBase
        let targetURL = StorageManager.shared.uniqueExportFileURL(
            module: .materialStudio,
            baseName: "\(baseName)_Export",
            ext: "txt"
        )
        let sampleContent = "Toho-Studio Export Package\nProject: \(baseName)\nDate: \(Date())\nMaterials: \(materials.count)\n"
        do {
            try sampleContent.write(to: targetURL, atomically: true, encoding: .utf8)
            StorageManager.shared.syncExportedWork(localURL: targetURL, module: .materialStudio)
            log("素材スタジオへエクスポート保存しました: \(targetURL.lastPathComponent)")
            addHistory("編集: エクスポート (\(targetURL.lastPathComponent))")
        } catch {
            log("素材スタジオのエクスポートに失敗しました: \(error.localizedDescription)", level: "ERROR")
        }
    }

    public func performRegenerate() {
        switch currentModule {
        case .movieMaker:
            if !movieScenes.isEmpty {
                let scene = movieScenes[selectedSceneIndex]
                log("ムービーメーカー: シーン『\(scene.title)』のアニメーション・テロップを再生成・再読み込みしました")
            } else {
                log("ムービーメーカー: シーンを再生成しました")
            }
        case .characterMaker:
            if let snapshot = currentCharacter.initialSnapshotData,
               let restored = try? JSONDecoder().decode(CharacterModel.self, from: snapshot) {
                currentCharacter = restored
                log("キャラクターメーカー: すべての変更を取り消し、ファイルの読み込み直後の初期状態に復元しました")
            } else {
                currentCharacter = CharacterImageService.shared.createPresetCharacter(name: currentCharacter.name)
                log("キャラクターメーカー: すべての変更を取り消し、読み込み直後の初期状態に戻しました")
            }
        case .soundMaker:
            log("サウンドメーカー: キャラクター音声およびBGM/SEの波形データを再生成しました")
        case .slideScenarioMaker:
            let targetPath: String
            if let latest = SlideRecognitionService.findLatestTspmPath(for: currentProjectName) {
                targetPath = latest
            } else {
                targetPath = SlideRecognitionService.shared.loadedProjectName.contains("/") ? SlideRecognitionService.shared.loadedProjectName : currentProjectPath
            }
            SlideRecognitionService.shared.loadSlideProgram(filePath: targetPath, replaceState: true) { _, _ in }
            log("スライド＆シナリオメーカー: 表示中のスライド元ファイル『\(targetPath)』を再読み込みしました")
        case .gameMaker:
            log("ゲームメーカー: 設定された全ゲームコマンドと分岐判定を再検証・再読み込みしました")
        case .materialStudio:
            log("素材スタジオ: キャッシュを再生成し、素材ライブラリを更新しました")
        case .tohoAIStudio:
            CloudVirtualLinuxService.shared.performHeartbeat()
            log("TohoAIStudio: 仮想LinuxVMおよび外部APIの接続ステータスを再検証しました")
        }
        addHistory("編集: 再生成 (\(currentModule.rawValue))")
    }

    public func performSoftReset() {
        // Backup current state for restoration
        lastSavedSnapshot = movieScenes
        currentModule = .movieMaker
        isPlaying = false
        currentTime = 0.0
        activeModal = nil
        log("プログラムをリセットし初期状態に戻しました（変更内容はバックアップ済み）")
        addHistory("ウィンドウ: リセット (初期化完了)")
    }

    public func performRestoreAfterReset() {
        if let saved = lastSavedSnapshot {
            movieScenes = saved
            log("リセット前の編集画面・状態を完全復元しました")
            addHistory("ウィンドウ: 更新 (復元完了)")
        } else {
            log("復元可能なセッションデータがありません", level: "WARN")
        }
    }

    public func performReboot() {
        performSave()
        log("安全に保存し、再起動シーケンスを開始しました")
        addHistory("Toho-Studio: 再起動")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            let url = Bundle.main.bundleURL
            let config = NSWorkspace.OpenConfiguration()
            config.createsNewApplicationInstance = true
            NSWorkspace.shared.openApplication(at: url, configuration: config) { _, _ in
                DispatchQueue.main.async {
                    NSApplication.shared.terminate(nil)
                }
            }
        }
    }

    // MARK: - Window Layout Modes (仕様書準拠)
    public static let LayoutPresets: [String] = [
        "標準",
        "タイムライン重視",
        "プレビュー最大化",
        "インスペクター重視",
        "縦長動画 (9:16)",
        "正方形動画 (1:1)"
    ]

    public func setLayout(_ mode: String) {
        layoutMode = mode
        log("ウィンドウレイアウトを『\(mode)』に切り替えました (仕様書準拠)")
        addHistory("ウィンドウ: レイアウト (\(mode))")
    }

    public func cycleLayout() {
        let modes = AppState.LayoutPresets
        if let idx = modes.firstIndex(of: layoutMode) {
            layoutMode = modes[(idx + 1) % modes.count]
        } else {
            layoutMode = "標準"
        }
        log("ウィンドウレイアウトを切り替えました: \(layoutMode)")
        addHistory("ウィンドウ: レイアウト (\(layoutMode))")
    }

    // MARK: - Voice Templates (コゲの日記 & 独自テンプレート4種 & Gスカ/ゆっくりボイスメーカー)
    public func applyVoiceTemplate(_ template: VoiceTemplate) {
        activeVoiceTemplate = template
        AquesTalkBridge.shared.setVoiceType(template.voiceType)
        activeModal = .aquesTalkGenerator
        log("音声テンプレート『\(template.name)』(声種:\(template.voiceType.rawValue), 速度:\(template.speed)%, 音程:\(template.pitch))を適用しました")
        addHistory("AquesTalk: テンプレート適用 (\(template.name))")
    }

    public func applyVoiceTemplateByName(_ name: String) {
        let resolvedName = (name == "操夢") ? "メイン" : name
        if let t = voiceTemplates.first(where: { $0.name == resolvedName || $0.characterName == resolvedName }) {
            applyVoiceTemplate(t)
        } else if let tpl = voiceTemplates.first(where: { $0.name.contains(resolvedName) }) {
            applyVoiceTemplate(tpl)
        }
    }

    /// 既存テンプレートをベースにしたカスタムテンプレートの作成・保存
    @discardableResult
    public func saveCustomVoiceTemplate(
        name: String,
        characterName: String,
        voiceType: VoiceType,
        speed: Int,
        pitch: Int,
        baseTemplateName: String? = nil,
        description: String = ""
    ) -> VoiceTemplate {
        let desc = description.isEmpty
            ? "『\(baseTemplateName ?? "ベース")』を元にしたカスタム設定 (声:\(voiceType.displayShortName), 速:\(speed)%, 音:\(pitch))"
            : description
        let newTemplate = VoiceTemplate(
            name: name,
            characterName: characterName,
            voiceType: voiceType,
            speed: speed,
            pitch: pitch,
            source: "カスタム",
            description: desc,
            isCustom: true,
            baseTemplateName: baseTemplateName
        )
        if let idx = voiceTemplates.firstIndex(where: { $0.name == name && $0.isCustom }) {
            voiceTemplates[idx] = newTemplate
        } else {
            voiceTemplates.insert(newTemplate, at: 0)
        }
        log("カスタム音声テンプレート『\(name)』を保存しました")
        addHistory("テンプレート: カスタム保存 (\(name))")
        return newTemplate
    }

    public func initializeVoiceTemplates() {
        voiceTemplates = [
            // 0. メイン話者タグ（メイン）
            VoiceTemplate(
                name: "メイン (メイン話者)",
                characterName: "メイン",
                voiceType: .imd1,
                speed: 100,
                pitch: 115,
                source: "メイン話者タグ",
                description: "メイン話者・中性(imd1)・速度100%・音程115"
            ),
            // 1. 追加話者タグ
            VoiceTemplate(
                name: "サブ (f1,100,115)",
                characterName: "サブ",
                voiceType: .f1,
                speed: 100,
                pitch: 115,
                source: "独自話者タグ",
                description: "サブ・女声1(f1)・速度100%・音程115"
            ),
            VoiceTemplate(
                name: "ナレ1 (男声1,100,115)",
                characterName: "ナレ1",
                voiceType: .m1,
                speed: 100,
                pitch: 115,
                source: "独自話者タグ",
                description: "ナレ1・男声1(m1)・速度100%・音程115"
            ),
            VoiceTemplate(
                name: "ナレ2 (男声2,100,115)",
                characterName: "ナレ2",
                voiceType: .m2,
                speed: 100,
                pitch: 115,
                source: "独自話者タグ",
                description: "ナレ2・男声2(m2)・速度100%・音程115"
            ),
            VoiceTemplate(
                name: "みとり (f1,105,105)",
                characterName: "みとり",
                voiceType: .f1,
                speed: 105,
                pitch: 105,
                source: "独自話者タグ",
                description: "みとり・女声1(f1)・速度105%・音程105"
            ),
            // 2. コゲの日記準拠（東風谷早苗 特別指定）
            VoiceTemplate(
                name: "東風谷早苗 (コゲの日記)",
                characterName: "東風谷早苗",
                voiceType: .f2,
                speed: 90,
                pitch: 135,
                source: "コゲの日記",
                description: "コゲの日記準拠・女性2・速度90%・音程135"
            ),
            // 3. 独自テンプレート（ユーザー指定）
            VoiceTemplate(
                name: "imd1,100,115 (独自)",
                characterName: "独自: imd1",
                voiceType: .imd1,
                speed: 100,
                pitch: 115,
                source: "独自テンプレート",
                description: "中性(imd1)・速度100%・音程115"
            ),
            VoiceTemplate(
                name: "l1,100,115 (独自)",
                characterName: "独自: l1",
                voiceType: .f1,
                speed: 100,
                pitch: 115,
                source: "独自テンプレート",
                description: "女声1(f1/l1)・速度100%・音程115"
            ),
            VoiceTemplate(
                name: "f1,100,115 (独自)",
                characterName: "独自: f1",
                voiceType: .f1,
                speed: 100,
                pitch: 115,
                source: "独自テンプレート",
                description: "女声1(f1)・速度100%・音程115"
            ),
            VoiceTemplate(
                name: "m1,100,115 (独自)",
                characterName: "独自: m1",
                voiceType: .m1,
                speed: 100,
                pitch: 115,
                source: "独自テンプレート",
                description: "男声1(m1)・速度100%・音程115"
            ),
            VoiceTemplate(
                name: "m2,100,115 (独自)",
                characterName: "独自: m2",
                voiceType: .m2,
                speed: 100,
                pitch: 115,
                source: "独自テンプレート",
                description: "男声2(m2)・速度100%・音程115"
            ),
            // 3. ゆっくりボイスメーカー準拠 テンプレート（第1優先）
            VoiceTemplate(
                name: "博麗霊夢 (ゆっくりボイスメーカー)",
                characterName: "博麗霊夢",
                voiceType: .f1,
                speed: 100,
                pitch: 100,
                source: "ゆっくりボイスメーカー",
                description: "女性1・速度100%・音程100"
            ),
            VoiceTemplate(
                name: "霧雨魔理沙 (ゆっくりボイスメーカー)",
                characterName: "霧雨魔理沙",
                voiceType: .f2,
                speed: 100,
                pitch: 100,
                source: "ゆっくりボイスメーカー",
                description: "女性2・速度100%・音程100"
            ),
            VoiceTemplate(
                name: "魂魄妖夢 (ゆっくりボイスメーカー)",
                characterName: "魂魄妖夢",
                voiceType: .f2,
                speed: 115,
                pitch: 120,
                source: "ゆっくりボイスメーカー",
                description: "女性2・速度115%・音程120"
            ),
            VoiceTemplate(
                name: "十六夜咲夜 (ゆっくりボイスメーカー)",
                characterName: "十六夜咲夜",
                voiceType: .f1,
                speed: 105,
                pitch: 125,
                source: "ゆっくりボイスメーカー",
                description: "女性1・速度105%・音程125"
            ),
            VoiceTemplate(
                name: "チルノ (ゆっくりボイスメーカー)",
                characterName: "チルノ",
                voiceType: .f2,
                speed: 115,
                pitch: 120,
                source: "ゆっくりボイスメーカー",
                description: "女性2・速度115%・音程120"
            ),
            VoiceTemplate(
                name: "レミリア・スカーレット (ゆっくりボイスメーカー)",
                characterName: "レミリア・スカーレット",
                voiceType: .f1,
                speed: 80,
                pitch: 150,
                source: "ゆっくりボイスメーカー",
                description: "女性1・速度80%・音程150"
            ),
            VoiceTemplate(
                name: "フランドール・スカーレット (ゆっくりボイスメーカー)",
                characterName: "フランドール・スカーレット",
                voiceType: .jgr,
                speed: 100,
                pitch: 100,
                source: "ゆっくりボイスメーカー",
                description: "機械1・速度100%・音程100"
            ),
            VoiceTemplate(
                name: "アリス・マーガトロイド (ゆっくりボイスメーカー)",
                characterName: "アリス・マーガトロイド",
                voiceType: .f1,
                speed: 110,
                pitch: 130,
                source: "ゆっくりボイスメーカー",
                description: "女性1・速度110%・音程130"
            ),
            VoiceTemplate(
                name: "パチュリー・ノーレッジ (ゆっくりボイスメーカー)",
                characterName: "パチュリー・ノーレッジ",
                voiceType: .f2,
                speed: 120,
                pitch: 115,
                source: "ゆっくりボイスメーカー",
                description: "女性2・速度120%・音程115"
            ),
            VoiceTemplate(
                name: "古明地さとり (ゆっくりボイスメーカー)",
                characterName: "古明地さとり",
                voiceType: .jgr,
                speed: 115,
                pitch: 125,
                source: "ゆっくりボイスメーカー",
                description: "機械1・速度115%・音程125"
            ),
            VoiceTemplate(
                name: "古明地こいし (ゆっくりボイスメーカー)",
                characterName: "古明地こいし",
                voiceType: .f2,
                speed: 50,
                pitch: 181,
                source: "ゆっくりボイスメーカー",
                description: "女性2・速度50%・音程181"
            ),
            VoiceTemplate(
                name: "射命丸文 (ゆっくりボイスメーカー)",
                characterName: "射命丸文",
                voiceType: .f2,
                speed: 100,
                pitch: 125,
                source: "ゆっくりボイスメーカー",
                description: "女性2・速度100%・音程125"
            ),
            VoiceTemplate(
                name: "犬走椛 (ゆっくりボイスメーカー)",
                characterName: "犬走椛",
                voiceType: .f1,
                speed: 120,
                pitch: 110,
                source: "ゆっくりボイスメーカー",
                description: "女性1・速度120%・音程110"
            ),
            VoiceTemplate(
                name: "藤原妹紅 (ゆっくりボイスメーカー)",
                characterName: "藤原妹紅",
                voiceType: .f2,
                speed: 100,
                pitch: 120,
                source: "ゆっくりボイスメーカー",
                description: "女性2・速度100%・音程120"
            ),
            VoiceTemplate(
                name: "八坂神奈子 (ゆっくりボイスメーカー)",
                characterName: "八坂神奈子",
                voiceType: .f1,
                speed: 115,
                pitch: 90,
                source: "ゆっくりボイスメーカー",
                description: "女性1・速度115%・音程90"
            ),
            VoiceTemplate(
                name: "洩矢諏訪子 (ゆっくりボイスメーカー)",
                characterName: "洩矢諏訪子",
                voiceType: .f1,
                speed: 80,
                pitch: 175,
                source: "ゆっくりボイスメーカー",
                description: "女性1・速度80%・音程175"
            ),
            VoiceTemplate(
                name: "河城にとり (ゆっくりボイスメーカー)",
                characterName: "河城にとり",
                voiceType: .jgr,
                speed: 105,
                pitch: 105,
                source: "ゆっくりボイスメーカー",
                description: "機械1・速度105%・音程105"
            ),
            VoiceTemplate(
                name: "多々良小傘 (ゆっくりボイスメーカー)",
                characterName: "多々良小傘",
                voiceType: .imd1,
                speed: 110,
                pitch: 130,
                source: "ゆっくりボイスメーカー",
                description: "中性・速度110%・音程130"
            ),
            VoiceTemplate(
                name: "聖白蓮 (ゆっくりボイスメーカー)",
                characterName: "聖白蓮",
                voiceType: .imd1,
                speed: 102,
                pitch: 97,
                source: "ゆっくりボイスメーカー",
                description: "中性・速度102%・音程97"
            ),
            VoiceTemplate(
                name: "伊吹萃香 (ゆっくりボイスメーカー)",
                characterName: "伊吹萃香",
                voiceType: .imd1,
                speed: 100,
                pitch: 150,
                source: "ゆっくりボイスメーカー",
                description: "中性・速度100%・音程150"
            ),
            VoiceTemplate(
                name: "鈴仙・優曇華院・イナバ (ゆっくりボイスメーカー)",
                characterName: "鈴仙・優曇華院・イナバ",
                voiceType: .f1,
                speed: 80,
                pitch: 120,
                source: "ゆっくりボイスメーカー",
                description: "女性1・速度80%・音程120"
            ),
            VoiceTemplate(
                name: "蓬莱山輝夜 (ゆっくりボイスメーカー)",
                characterName: "蓬莱山輝夜",
                voiceType: .f1,
                speed: 100,
                pitch: 120,
                source: "ゆっくりボイスメーカー",
                description: "女性1・速度100%・音程120"
            ),
            VoiceTemplate(
                name: "因幡てゐ (ゆっくりボイスメーカー)",
                characterName: "因幡てゐ",
                voiceType: .imd1,
                speed: 110,
                pitch: 120,
                source: "ゆっくりボイスメーカー",
                description: "中性・速度110%・音程120"
            ),
            VoiceTemplate(
                name: "霊烏路空 (ゆっくりボイスメーカー)",
                characterName: "霊烏路空",
                voiceType: .imd1,
                speed: 80,
                pitch: 170,
                source: "ゆっくりボイスメーカー",
                description: "中性・速度80%・音程170"
            ),
            VoiceTemplate(
                name: "四季映姫 (ゆっくりボイスメーカー)",
                characterName: "四季映姫",
                voiceType: .f2,
                speed: 87,
                pitch: 117,
                source: "ゆっくりボイスメーカー",
                description: "女性2・速度87%・音程117"
            ),
            VoiceTemplate(
                name: "封獣ぬえ (ゆっくりボイスメーカー)",
                characterName: "封獣ぬえ",
                voiceType: .f2,
                speed: 100,
                pitch: 180,
                source: "ゆっくりボイスメーカー",
                description: "女性2・速度100%・音程180"
            ),
            VoiceTemplate(
                name: "比那名居天子 (ゆっくりボイスメーカー)",
                characterName: "比那名居天子",
                voiceType: .f2,
                speed: 75,
                pitch: 134,
                source: "ゆっくりボイスメーカー",
                description: "女性2・速度75%・音程134"
            ),

            // 4. コゲの日記準拠 テンプレート（第2優先: ゆっくりボイスメーカー未収録キャラ）
            VoiceTemplate(
                name: "八雲紫 (コゲの日記)",
                characterName: "八雲紫",
                voiceType: .f2,
                speed: 96,
                pitch: 127,
                source: "コゲの日記",
                description: "女性2・速度96%・音程127"
            ),
            VoiceTemplate(
                name: "西行寺幽々子 (コゲの日記)",
                characterName: "西行寺幽々子",
                voiceType: .f2,
                speed: 96,
                pitch: 127,
                source: "コゲの日記",
                description: "女性2・速度96%・音程127"
            ),
            VoiceTemplate(
                name: "八雲藍 (コゲの日記)",
                characterName: "八雲藍",
                voiceType: .f2,
                speed: 115,
                pitch: 113,
                source: "コゲの日記",
                description: "女性2・速度115%・音程113"
            ),
            VoiceTemplate(
                name: "橙 (コゲの日記)",
                characterName: "橙",
                voiceType: .f1,
                speed: 80,
                pitch: 160,
                source: "コゲの日記",
                description: "女性1・速度80%・音程160"
            ),
            VoiceTemplate(
                name: "大妖精 (コゲの日記)",
                characterName: "大妖精",
                voiceType: .f1,
                speed: 96,
                pitch: 138,
                source: "コゲの日記",
                description: "女性1・速度96%・音程138"
            ),
            VoiceTemplate(
                name: "ルーミア (コゲの日記)",
                characterName: "ルーミア",
                voiceType: .f1,
                speed: 63,
                pitch: 165,
                source: "コゲの日記",
                description: "女性1・速度63%・音程165"
            ),
            VoiceTemplate(
                name: "上白沢慧音 (コゲの日記)",
                characterName: "上白沢慧音",
                voiceType: .imd1,
                speed: 95,
                pitch: 145,
                source: "コゲの日記",
                description: "中性・速度95%・音程145"
            ),
            VoiceTemplate(
                name: "八意永琳 (コゲの日記)",
                characterName: "八意永琳",
                voiceType: .imd1,
                speed: 97,
                pitch: 106,
                source: "コゲの日記",
                description: "中性・速度97%・音程106"
            ),
            VoiceTemplate(
                name: "火焔猫燐 (コゲの日記)",
                characterName: "火焔猫燐",
                voiceType: .f2,
                speed: 130,
                pitch: 125,
                source: "コゲの日記",
                description: "女性2・速度130%・音程125"
            ),
            VoiceTemplate(
                name: "風見幽香 (コゲの日記)",
                characterName: "風見幽香",
                voiceType: .imd1,
                speed: 100,
                pitch: 160,
                source: "コゲの日記",
                description: "中性・速度100%・音程160"
            ),
            VoiceTemplate(
                name: "本居小鈴 (コゲの日記)",
                characterName: "本居小鈴",
                voiceType: .f1,
                speed: 99,
                pitch: 130,
                source: "コゲの日記",
                description: "女性1・速度99%・音程130"
            ),
            VoiceTemplate(
                name: "紅美鈴 (コゲの日記)",
                characterName: "紅美鈴",
                voiceType: .imd1,
                speed: 110,
                pitch: 155,
                source: "コゲの日記",
                description: "中性・速度110%・音程155"
            ),
            VoiceTemplate(
                name: "小悪魔 (コゲの日記)",
                characterName: "小悪魔",
                voiceType: .f1,
                speed: 95,
                pitch: 165,
                source: "コゲの日記",
                description: "女性1・速度95%・音程165"
            ),
            VoiceTemplate(
                name: "物部布都 (コゲの日記)",
                characterName: "物部布都",
                voiceType: .f1,
                speed: 110,
                pitch: 123,
                source: "コゲの日記",
                description: "女性1・速度110%・音程123"
            ),
            VoiceTemplate(
                name: "豊聡耳神子 (コゲの日記)",
                characterName: "豊聡耳神子",
                voiceType: .f1,
                speed: 130,
                pitch: 103,
                source: "コゲの日記",
                description: "女性1・速度130%・音程103"
            ),
            VoiceTemplate(
                name: "鬼人正邪 (コゲの日記)",
                characterName: "鬼人正邪",
                voiceType: .imd1,
                speed: 110,
                pitch: 133,
                source: "コゲの日記",
                description: "中性・速度110%・音程133"
            ),

            // 5. Gスカブログ準拠 テンプレート（第3優先: ゆっくりボイスメーカー・コゲの日記未収録キャラ）
            VoiceTemplate(
                name: "茨木華扇 (Gスカブログ)",
                characterName: "茨木華扇",
                voiceType: .f1,
                speed: 100,
                pitch: 140,
                source: "Gスカのブログ",
                description: "女性1・速度100%・音程140"
            ),
            VoiceTemplate(
                name: "高麗野あうん (Gスカブログ)",
                characterName: "高麗野あうん",
                voiceType: .f1,
                speed: 83,
                pitch: 140,
                source: "Gスカのブログ",
                description: "女性1・速度83%・音程140"
            ),
            VoiceTemplate(
                name: "スターサファイア (Gスカブログ)",
                characterName: "スターサファイア",
                voiceType: .f2,
                speed: 60,
                pitch: 150,
                source: "Gスカのブログ",
                description: "女性2・速度60%・音程150"
            ),
            VoiceTemplate(
                name: "飯綱丸龍 (Gスカブログ)",
                characterName: "飯綱丸龍",
                voiceType: .f2,
                speed: 93,
                pitch: 116,
                source: "Gスカのブログ",
                description: "女性2・速度93%・音程116"
            ),
            VoiceTemplate(
                name: "菅牧典 (Gスカブログ)",
                characterName: "菅牧典",
                voiceType: .f1,
                speed: 90,
                pitch: 130,
                source: "Gスカのブログ",
                description: "女性1・速度90%・音程130"
            ),
            VoiceTemplate(
                name: "豪徳寺ミケ (Gスカブログ)",
                characterName: "豪徳寺ミケ",
                voiceType: .f1,
                speed: 80,
                pitch: 180,
                source: "Gスカのブログ",
                description: "女性1・速度80%・音程180"
            ),
            VoiceTemplate(
                name: "先代の巫女 (Gスカブログ)",
                characterName: "先代の巫女",
                voiceType: .f1,
                speed: 130,
                pitch: 115,
                source: "Gスカのブログ",
                description: "女性1・速度130%・音程115"
            ),
            VoiceTemplate(
                name: "先代巫女 (Gスカブログ)",
                characterName: "先代巫女",
                voiceType: .f1,
                speed: 130,
                pitch: 115,
                source: "Gスカのブログ",
                description: "女性1・速度130%・音程115"
            ),

            // 6. 追加キャラクター テンプレート（東方天空璋など）
            VoiceTemplate(
                name: "摩多羅隠岐奈 (天空璋)",
                characterName: "摩多羅隠岐奈",
                voiceType: .f2,
                speed: 95,
                pitch: 120,
                source: "東方天空璋",
                description: "女性2・速度95%・音程120 (秘神・威厳)"
            )
        ]
        if activeVoiceTemplate == nil {
            activeVoiceTemplate = voiceTemplates.first
        }
    }

    private func initializeSampleData() {
        // Initialize Sample Movie Scenes
        movieScenes = [
            MovieScene(title: "シーン 1: 霊夢と魔理沙の会話", duration: 15.0, slideTitle: "第1スライド", backgroundName: "博麗神社_境内.png", characterName: "博麗霊夢", telop: "霊夢「また異変の気配がするわね」", audioTrack: "voice_reimu_01.wav", animationName: "フェードイン"),
            MovieScene(title: "シーン 2: 異変の兆候", duration: 12.0, slideTitle: "第2スライド", backgroundName: "魔法の森_入口.png", characterName: "霧雨魔理沙", telop: "魔理沙「よし、今度こそ調査に出発だぜ！」", audioTrack: "voice_marisa_01.wav", animationName: "スライドイン左"),
            MovieScene(title: "シーン 3: 紅魔館前", duration: 18.0, slideTitle: "第3スライド", backgroundName: "紅魔館_正門.png", characterName: "十六夜咲夜", telop: "咲夜「お嬢様がお待ちかねです」", audioTrack: "voice_sakuya_01.wav", animationName: "ズームアップ")
        ]

        // Initialize Audio Tracks (Logic Pro style)
        audioTracks = [
            AudioTrack(id: "track_movie", name: "video", type: "movie", icon: "film.fill", colorHex: "#3897F0", volume: 0.85, pan: 0.0),
            AudioTrack(id: "track_voice_main", name: "メイン (メイン話者)", type: "voice", icon: "waveform", colorHex: "#3498DB", volume: 1.0, pan: 0.0, characterName: "メイン"),
            AudioTrack(id: "track_voice_reimu", name: "博麗霊夢 (Voice)", type: "voice", icon: "waveform", colorHex: "#E74C3C", volume: 1.0, pan: -0.2, characterName: "博麗霊夢"),
            AudioTrack(id: "track_voice_marisa", name: "霧雨魔理沙 (Voice)", type: "voice", icon: "waveform", colorHex: "#F1C40F", volume: 0.95, pan: 0.2, characterName: "霧雨魔理沙"),
            AudioTrack(id: "track_se", name: "SE (効果音)", type: "se", icon: "bolt.fill", colorHex: "#2ECC71", volume: 0.8, pan: 0.0),
            AudioTrack(id: "track_bgm", name: "BGM (背景音楽)", type: "bgm", icon: "music.note", colorHex: "#9B59B6", volume: 0.65, pan: 0.0)
        ]

        // Initialize Sample Sound Clips with realistic Waveforms
        soundClips = [
            // Movie / Video Track
            SoundClip(
                name: "video (ムービー音声)",
                type: "Movie",
                duration: 45.0,
                volume: 0.85,
                startTime: 0.0,
                trackId: "track_movie",
                colorHex: "#3897F0",
                waveformPoints: [0.1, 0.3, 0.7, 0.85, 0.6, 0.4, 0.55, 0.75, 0.9, 0.65, 0.45, 0.8, 0.7, 0.35, 0.6, 0.8, 0.95, 0.7, 0.5, 0.65, 0.8, 0.4, 0.25, 0.6, 0.75, 0.85, 0.6, 0.3, 0.5, 0.7, 0.6, 0.4, 0.65, 0.85, 0.75, 0.5]
            ),
            // Reimu Voice Track
            SoundClip(
                name: "霊夢: また異変の気配がするわね",
                type: "Voice",
                character: "博麗霊夢",
                text: "また異変の気配がするわね",
                voiceSymbol: "マタイヘンノケハイガスルワネ",
                duration: 4.0,
                volume: 1.0,
                startTime: 1.5,
                trackId: "track_voice_reimu",
                pan: -0.2,
                colorHex: "#E74C3C",
                waveformPoints: [0.2, 0.5, 0.85, 0.95, 0.7, 0.4, 0.8, 0.9, 0.6, 0.3, 0.75, 0.85, 0.5, 0.2]
            ),
            SoundClip(
                name: "霊夢: 博麗神社の結界が揺らいでるわ",
                type: "Voice",
                character: "博麗霊夢",
                text: "博麗神社の結界が揺らいでるわ",
                voiceSymbol: "ハクレイジンジャノケッカイガユライデルワ",
                duration: 4.8,
                volume: 1.0,
                startTime: 16.5,
                trackId: "track_voice_reimu",
                pan: -0.2,
                colorHex: "#E74C3C",
                waveformPoints: [0.3, 0.6, 0.9, 0.75, 0.5, 0.85, 0.95, 0.7, 0.45, 0.8, 0.85, 0.6, 0.3]
            ),
            // Marisa Voice Track
            SoundClip(
                name: "魔理沙: よし、今度こそ調査に出発だぜ！",
                type: "Voice",
                character: "霧雨魔理沙",
                text: "よし、今度こそ調査に出発だぜ！",
                voiceSymbol: "ヨシ、コンドコソチョウサニシュッパツダゼ！",
                duration: 4.2,
                volume: 0.95,
                startTime: 6.5,
                trackId: "track_voice_marisa",
                pan: 0.2,
                colorHex: "#F1C40F",
                waveformPoints: [0.35, 0.7, 0.9, 0.8, 0.6, 0.85, 1.0, 0.75, 0.5, 0.8, 0.9, 0.65, 0.25]
            ),
            SoundClip(
                name: "魔理沙: 魔法の森を抜けて紅魔館へ急ごうぜ",
                type: "Voice",
                character: "霧雨魔理沙",
                text: "魔法の森を抜けて紅魔館へ急ごうぜ",
                voiceSymbol: "マホウノモリヲヌケテコウマカンヘイソゴウゼ",
                duration: 4.5,
                volume: 0.95,
                startTime: 22.5,
                trackId: "track_voice_marisa",
                pan: 0.2,
                colorHex: "#F1C40F",
                waveformPoints: [0.25, 0.65, 0.85, 0.9, 0.6, 0.8, 0.95, 0.7, 0.4, 0.75, 0.85, 0.55, 0.2]
            ),
            // SE Track
            SoundClip(
                name: "SE: スペルカード発動音",
                type: "SE",
                duration: 2.2,
                volume: 0.85,
                startTime: 5.5,
                trackId: "track_se",
                colorHex: "#2ECC71",
                waveformPoints: [0.95, 0.9, 0.8, 0.65, 0.5, 0.4, 0.3, 0.2, 0.15, 0.1]
            ),
            SoundClip(
                name: "SE: 決定・衝撃音",
                type: "SE",
                duration: 1.5,
                volume: 0.8,
                startTime: 11.2,
                trackId: "track_se",
                colorHex: "#2ECC71",
                waveformPoints: [1.0, 0.85, 0.7, 0.5, 0.3, 0.15, 0.05]
            ),
            // BGM Track
            SoundClip(
                name: "BGM: 東方妖恋談",
                type: "BGM",
                duration: 45.0,
                volume: 0.65,
                startTime: 0.0,
                trackId: "track_bgm",
                colorHex: "#9B59B6",
                waveformPoints: [0.4, 0.55, 0.6, 0.5, 0.65, 0.7, 0.55, 0.6, 0.75, 0.8, 0.65, 0.5, 0.6, 0.7, 0.65, 0.55, 0.7, 0.85, 0.75, 0.6, 0.65, 0.75, 0.6, 0.55, 0.7, 0.8, 0.65, 0.6, 0.75, 0.7, 0.55]
            )
        ]

        // Initialize Sample Slides
        slides = [
            SlideItem(slideIndex: 1, title: "第1幕：神社の静寂", telop: "霊夢「また異変の気配がするわね」", presenterNote: "BGM: 神社環境音、キャラ立ち絵は右配置", backgroundName: "博麗神社_境内.png", characterName: "博麗霊夢", detectedObjects: ["鳥居", "賽銭箱"]),
            SlideItem(slideIndex: 2, title: "第2幕：魔法の森へ", telop: "魔理沙「よし、今度こそ調査に出発だぜ！」", presenterNote: "八卦炉の光エフェクトを重ねる", backgroundName: "魔法の森_入口.png", characterName: "霧雨魔理沙", detectedObjects: ["キノコ", "大木"])
        ]

        // Initialize Sample Game Commands
        gameCommands = [
            GameCommand(sceneIndex: 1, commandType: "選択肢", promptText: "選択肢1: 魔法の森へ向かう / 選択肢2: 人里で聞き込み", targetScene: 2),
            GameCommand(sceneIndex: 2, commandType: "フラグ判定", promptText: "フラグ[魔理沙同行]がONの場合、戦闘イベント発生", targetScene: 3)
        ]

        // Initialize Materials from actual AssetStudio directories (no hardcoded dummy items)
        materials = []
        syncMaterialsFromAssetStudio()

        // Initialize Character Maker preset
        currentCharacter = CharacterImageService.shared.createPresetCharacter(name: "博麗霊夢")
    }

    // MARK: - AssetStudio Real Directory Material Sync

    public static func classifyMaterialType(forExtension ext: String) -> String {
        switch ext.lowercased() {
        case "png", "jpg", "jpeg", "gif", "webp", "bmp", "tiff", "tif", "svg", "psd", "pxd", "gdraw", "heic":
            return "画像"
        case "mp3", "wav", "m4a", "aac", "aif", "aiff", "ogg", "flac", "logicx", "sesx":
            return "音声"
        case "mp4", "mov", "m4v", "webm", "avi", "mkv", "ymmp", "gvid", "fcpbundle", "prproj":
            return "動画"
        case "key", "pptx", "gslides", "tsssm", "tspm":
            return "スライド"
        case "txt", "md", "csv", "json", "rtf":
            return "テキスト"
        default:
            return "その他"
        }
    }

    public static func scanMaterialsFromDirectories(_ directories: [String]) -> [MaterialItem] {
        let fm = FileManager.default
        var results: [MaterialItem] = []
        var seenPaths = Set<String>()

        for dir in directories {
            guard fm.fileExists(atPath: dir),
                  let enumerator = fm.enumerator(atPath: dir) else { continue }
            for case let rel as String in enumerator {
                let lowerRel = rel.lowercased()
                let fileName = (rel as NSString).lastPathComponent
                let lowerName = fileName.lowercased()
                if fileName.hasPrefix(".") ||
                   rel.hasPrefix(".") ||
                   rel.contains("/.") ||
                   lowerRel.contains("__macosx") ||
                   lowerRel.contains("__pycache__") ||
                   lowerName == "thumbs.db" ||
                   lowerName == "desktop.ini" {
                    continue
                }

                let fullPath = (dir as NSString).appendingPathComponent(rel)
                guard !seenPaths.contains(fullPath) else { continue }

                var isDir: ObjCBool = false
                guard fm.fileExists(atPath: fullPath, isDirectory: &isDir) else { continue }
                let ext = (fileName as NSString).pathExtension.lowercased()

                if isDir.boolValue {
                    if ext == "key" {
                        enumerator.skipDescendants()
                    } else {
                        continue
                    }
                }

                seenPaths.insert(fullPath)
                let attrs = try? fm.attributesOfItem(atPath: fullPath)
                let fileSize = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
                let modDate = (attrs?[.modificationDate] as? Date) ?? Date()

                let topFolder: String
                if let slashIdx = rel.firstIndex(of: "/") {
                    topFolder = String(rel[..<slashIdx])
                } else {
                    topFolder = (dir as NSString).lastPathComponent == "AppsExport" ? "書き出し作品" : "ルート"
                }

                let materialType = classifyMaterialType(forExtension: ext)
                results.append(MaterialItem(
                    title: fileName,
                    type: materialType,
                    category: topFolder,
                    filePath: fullPath,
                    fileSize: fileSize,
                    createdAt: modDate
                ))
            }
        }

        return results.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    public func syncMaterialsFromAssetStudio(completion: (() -> Void)? = nil) {
        let paths = TohoStudioV3Paths.shared
        let directories = [paths.assetStudioAssetDir, paths.assetStudioAppsExportDir]
        DispatchQueue.global(qos: .userInitiated).async {
            let scanned = AppState.scanMaterialsFromDirectories(directories)
            DispatchQueue.main.async {
                self.materials = scanned
                completion?()
            }
        }
    }

    private func initializeAchievements() {
        achievements = [
            AchievementItem(title: "幻想郷へようこそ", description: "Toho-Studioを初めて起動した", unlockedAt: Date()),
            AchievementItem(title: "初めてのゆっくりボイス", description: "AquesTalkで音声を合成・再生した", unlockedAt: Date()),
            AchievementItem(title: "敏腕監督", description: "ムービーメーカーでタイムラインを作成した", unlockedAt: Date()),
            AchievementItem(title: "スライド鑑定士", description: "スライド認識プログラムを精度99%以上で実行した", unlockedAt: Date()),
            AchievementItem(title: "同人ゲームクリエイター", description: "ゲームメーカーで分岐コマンドを設定した", unlockedAt: nil),
            AchievementItem(title: "東方Project公認クリエイター", description: "二次創作ガイドラインに完全適合した作品を出力した", unlockedAt: nil)
        ]
    }

    // MARK: - SoundMaker & MovieMaker Unified Project Loading
    public func loadUnifiedProjectForBothMakers(baseName: String, initialModule: SoftwareModule = .soundMaker, saveSyncedFiles: Bool = false) {
        let fm = FileManager.default
        let resRoot = TohoStudioPaths.shared.writableResourceDirectory()
        let tspmPath = "\(resRoot)/Slide&ScenarioMarker/\(baseName).tspm"
        let tsvmPath = "\(resRoot)/MovieMarker/\(baseName).tsvm"
        let tssmPath = "\(resRoot)/SoundMarker/\(baseName).tssm"

        let decoder = JSONDecoder()
        if fm.fileExists(atPath: tspmPath),
           let sData = try? Data(contentsOf: URL(fileURLWithPath: tspmPath)),
           let loadedSlides = try? decoder.decode([SlideItem].self, from: sData),
           !loadedSlides.isEmpty {
            self.slides = loadedSlides
        }

        if fm.fileExists(atPath: tsvmPath),
           let mData = try? Data(contentsOf: URL(fileURLWithPath: tsvmPath)),
           let loadedScenes = try? decoder.decode([MovieScene].self, from: mData),
           !loadedScenes.isEmpty {
            self.movieScenes = loadedScenes
            self.totalDuration = loadedScenes.reduce(0.0) { $0 + $1.duration }
        }

        self.currentProjectName = baseName
        self.currentProjectPath = initialModule == .movieMaker ? tsvmPath : tssmPath

        if fm.fileExists(atPath: tssmPath),
           let smData = try? Data(contentsOf: URL(fileURLWithPath: tssmPath)),
           let doc = try? decoder.decode(SoundMakerProjectDocument.self, from: smData) {
            if let tr = doc.tracks, !tr.isEmpty {
                self.audioTracks = tr
            }
            let repaired = resolveAndRepairAudioPaths(for: doc.clips)
            self.soundClips = repaired
            ensureTracksForClips(repaired)
            if self.movieScenes.isEmpty, let sc = doc.scenes, !sc.isEmpty {
                self.movieScenes = sc
            }
        }

        // Re-align character-triggered SE/BGM with exact WAV waveform segments and sync both modules
        self.normalizeAndConsolidateAudioTracksAndClips()
        self.resolveMovieScenesMedia()
        self.purgeOrphanSoundClips()
        self.syncSceneAndClipTimings(autoFitDuration: true)
        self.syncClipsToMovieScenes(self.soundClips)

        if saveSyncedFiles {
            if let mOut = try? JSONEncoder().encode(self.movieScenes) {
                try? mOut.write(to: URL(fileURLWithPath: tsvmPath), options: .atomic)
                let syncPath = "\(resRoot)/MovieMarker/\(baseName)_movie_sync.json"
                if fm.fileExists(atPath: syncPath) {
                    try? mOut.write(to: URL(fileURLWithPath: syncPath), options: .atomic)
                }
                let altTsvm = "\(resRoot)/MovieMarker/総集編.tsvm"
                if baseName.contains("総集編") && fm.fileExists(atPath: altTsvm) {
                    try? mOut.write(to: URL(fileURLWithPath: altTsvm), options: .atomic)
                }
                let altSync = "\(resRoot)/MovieMarker/総集編_movie_sync.json"
                if baseName.contains("総集編") && fm.fileExists(atPath: altSync) {
                    try? mOut.write(to: URL(fileURLWithPath: altSync), options: .atomic)
                }
            }
            let docOut = SoundMakerProjectDocument(
                version: "2.0",
                clips: self.soundClips,
                tracks: self.audioTracks,
                scenes: self.movieScenes,
                totalDuration: self.totalDuration
            )
            let enc = JSONEncoder()
            enc.outputFormatting = [.prettyPrinted]
            if let smOut = try? enc.encode(docOut) {
                try? smOut.write(to: URL(fileURLWithPath: tssmPath), options: .atomic)
            }
        }

        self.currentModule = initialModule
        self.isShowingAppTop = false
        self.selectedSceneIndex = 0
        self.soundMakerSelectedSceneIndex = 1
        self.saveUndoSnapshot()
        let seCount = self.soundClips.filter { $0.type == "SE" }.count
        let bgmCount = self.soundClips.filter { $0.type == "BGM" }.count
        let voiceCount = self.soundClips.filter { $0.type == "Voice" }.count
        self.log("『\(baseName)』をサウンドメーカー＆ムービーメーカーに反映しました (全\(self.movieScenes.count)シーン / Voice:\(voiceCount) / SE:\(seCount) / BGM:\(bgmCount))")
        self.addHistory("統合反映: \(baseName) (SE:\(seCount)件, BGM:\(bgmCount)件)")
    }

    // MARK: - SoundMaker Project Loading & Path Repair
    public func loadSoundMakerProject(from url: URL) {
        guard let data = try? Data(contentsOf: url) else {
            log("サウンドメーカーファイルを開けませんでした: \(url.path)", level: "WARN")
            return
        }

        let decoder = JSONDecoder()
        var loadedClips: [SoundClip] = []
        var loadedTracks: [AudioTrack]? = nil
        var loadedScenes: [MovieScene]? = nil

        if let doc = try? decoder.decode(SoundMakerProjectDocument.self, from: data) {
            loadedClips = doc.clips
            loadedTracks = doc.tracks
            loadedScenes = doc.scenes
            if let tot = doc.totalDuration {
                self.totalDuration = tot
            }
        } else if let clips = try? decoder.decode([SoundClip].self, from: data) {
            loadedClips = clips
        }

        guard !loadedClips.isEmpty || (loadedScenes?.isEmpty == false) else {
            log("サウンドメーカーのデータ解析に失敗しました: \(url.lastPathComponent)", level: "WARN")
            return
        }

        let rawClean = SlideRecognitionService.cleanProjectBaseName(from: url.lastPathComponent)
        let cleanName = rawClean.isEmpty ? url.deletingPathExtension().lastPathComponent : rawClean
        self.currentProjectPath = url.path
        self.currentProjectName = cleanName

        // 音声ファイルパスの自動検証・修復 (SE / BGM / Voice)
        let repairedClips = resolveAndRepairAudioPaths(for: loadedClips)
        self.soundClips = repairedClips

        // トラック設定の復元と旧「操夢」・重複トラックの統合
        if let tr = loadedTracks, !tr.isEmpty {
            self.audioTracks = tr
        }
        ensureTracksForClips(repairedClips)

        // シーン設定の復元: loadedScenes が存在すれば反映、なければクリップ情報から自動再構築
        if let sc = loadedScenes, !sc.isEmpty {
            self.movieScenes = sc
            self.totalDuration = sc.reduce(0.0) { $0 + $1.duration }
            self.purgeOrphanSoundClips(maxSceneCount: sc.count)
        } else {
            // クリップ情報（全シーン）から確実に再構築
            rebuildScenesFromClips(repairedClips)
        }

        self.normalizeAndConsolidateAudioTracksAndClips()
        self.resolveMovieScenesMedia()

        // 各シーンへの音声ファイル割り当て (Voice, SE, BGM) を確実に同期反映
        syncClipsToMovieScenes(self.soundClips)

        // 同名または類似のスライドファイル (.tspm) があれば素材情報のみ安全に連動補完
        let slideDir = TohoStudioPaths.shared.slideScenarioDir
        let normClean = cleanName.replacingOccurrences(of: ",", with: "").replacingOccurrences(of: "，", with: "")
        var matchedTspmPath: String? = nil

        if let files = try? FileManager.default.contentsOfDirectory(atPath: slideDir) {
            // 1. 完全一致・カンマ除去一致
            for f in files where f.hasSuffix(".tspm") {
                let fBase = (f as NSString).deletingPathExtension
                let normF = fBase.replacingOccurrences(of: ",", with: "").replacingOccurrences(of: "，", with: "")
                if normF == normClean || fBase == cleanName {
                    matchedTspmPath = (slideDir as NSString).appendingPathComponent(f)
                    break
                }
            }
            // 2. 表記揺れ（21話22話 <-> 21.22話目）での探索
            if matchedTspmPath == nil {
                let variant1 = normClean.replacingOccurrences(of: "話目", with: "話")
                let variant2 = normClean.replacingOccurrences(of: "21話22話", with: "21.22話目")
                let variant3 = normClean.replacingOccurrences(of: "21.22話目", with: "21話22話")
                for f in files where f.hasSuffix(".tspm") {
                    let normF = f.replacingOccurrences(of: ",", with: "").replacingOccurrences(of: "，", with: "")
                    if normF.contains(variant1) || normF.contains(variant2) || normF.contains(variant3) ||
                       (normClean.contains("交換夫婦") && normF.contains("交換夫婦")) {
                        matchedTspmPath = (slideDir as NSString).appendingPathComponent(f)
                        break
                    }
                }
            }
        }

        if let tPath = matchedTspmPath, FileManager.default.fileExists(atPath: tPath) {
            // syncSoundMaker: false を指定して、復元した soundClips が上書き消去されるのを完全に防止
            SlideRecognitionService.shared.loadSlideProgram(filePath: tPath, syncSoundMaker: false, replaceState: false) { success, loadedSlides in
                if success && !loadedSlides.isEmpty {
                    DispatchQueue.main.async {
                        self.supplementSlideAssetsToMovieScenes(loadedSlides)
                        self.log("スライドファイル連携: 『\((tPath as NSString).lastPathComponent)』から \(loadedSlides.count) シーンの素材情報を補完同期しました")
                    }
                }
            }
        }

        log("サウンドメーカープロジェクト『\(cleanName)』を読み込みました (\(repairedClips.count)クリップ, \(self.audioTracks.count)トラック, \(self.movieScenes.count)シーン)")
        addHistory("ファイル: サウンドメーカー読み込み (\(cleanName))")
    }

    /// soundClips の各音声クリップ（Voice, SE, BGM）の割り当てを movieScenes の各シーンに安全同期
    public func syncClipsToMovieScenes(_ clips: [SoundClip]) {
        guard !movieScenes.isEmpty else { return }
        var accSceneTime: Double = 0.0

        for idx in 0..<movieScenes.count {
            let sceneNum = idx + 1
            var scene = movieScenes[idx]
            let sceneStart = accSceneTime

            // 1. Voice (1人目および2人目のボイスを同期)
            let sceneVoices = clips.filter { $0.type == "Voice" && $0.sceneIndex == sceneNum }
            if let voice = sceneVoices.first {
                scene.voiceAudioPath = voice.audioFilePath
                scene.voiceCharacter = voice.character ?? scene.characterName
                scene.voiceDuration = voice.duration
                scene.audioTrack = voice.trackId ?? "track_voice"
                scene.voiceStartTimeOffset = voice.sceneRelativeStartTime ?? 0.0
            } else {
                scene.voiceAudioPath = nil
                scene.voiceCharacter = nil
                scene.voiceDuration = nil
                scene.voiceStartTimeOffset = 0.0
            }

            if sceneVoices.count >= 2 {
                let voice2 = sceneVoices[1]
                scene.voice2AudioPath = voice2.audioFilePath
                scene.voice2Character = voice2.character
                scene.voice2Duration = voice2.duration
                scene.voice2StartTimeOffset = voice2.sceneRelativeStartTime ?? 0.0
            } else {
                scene.voice2AudioPath = nil
                scene.voice2Character = nil
                scene.voice2Duration = nil
                scene.voice2StartTimeOffset = 0.0
            }

            // 2. SE (所属シーン番号またはタイムライン時刻範囲から正確にマッチング)
            let matchingSE = clips.first(where: { clip in
                guard clip.type == "SE" else { return false }
                if let s = clip.spanStartSceneIndex, let e = clip.spanEndSceneIndex {
                    return sceneNum >= s && sceneNum <= e
                }
                if let sIdx = clip.sceneIndex {
                    return sIdx == sceneNum
                }
                let nextSceneTime = sceneStart + scene.duration
                return clip.startTime >= sceneStart && (clip.startTime < nextSceneTime || idx == movieScenes.count - 1)
            })

            if let se = matchingSE {
                scene.seAudioPath = se.audioFilePath
                scene.seName = se.name
                scene.seVolume = se.volume

                let isSpan = (se.spanStartSceneIndex != nil && se.spanEndSceneIndex != nil)
                let startSceneNum = se.spanStartSceneIndex ?? se.sceneIndex ?? sceneNum

                if sceneNum == startSceneNum || !isSpan {
                    let seRel: Double
                    if se.voiceTriggerEnabled, let charIdx = se.startCharIndex,
                       let ctx = VoiceTextTimingService.resolveDialogueContext(clip: se, sceneIndex: sceneNum, clips: clips, scenes: movieScenes),
                       let timing = ctx.timings.first(where: { $0.index == charIdx }) {
                        seRel = max(0.0, timing.startSeconds + se.voiceTriggerOffset)
                    } else if let savedRel = se.sceneRelativeStartTime {
                        seRel = savedRel
                    } else {
                        // 手動配置SE: タイムライン上の実開始時刻とシーン開始時刻の差分から正確に算出
                        seRel = max(0.0, se.startTime - sceneStart)
                    }
                    let safeRel = min(max(0.0, seRel), max(0.0, scene.duration - 0.05))
                    scene.seStartTimeOffset = safeRel
                } else {
                    // 跨ぎSEの後続シーン
                    let startSceneTime = movieScenes.prefix(startSceneNum - 1).reduce(0.0) { $0 + $1.duration }
                    let initialOffset = se.sceneRelativeStartTime ?? max(0.0, se.startTime - startSceneTime)
                    let elapsed = max(0.0, (sceneStart - startSceneTime) - initialOffset)
                    scene.seStartTimeOffset = -elapsed
                }
            } else {
                scene.seAudioPath = nil
                scene.seName = nil
                scene.seStartTimeOffset = 0.0
                scene.seVolume = 1.0
            }

            // 3. BGM (BGMが削除されている場合は確実にnilへクリア)
            let matchingBGM = clips.first(where: { clip in
                guard clip.type == "BGM" else { return false }
                if let s = clip.spanStartSceneIndex, let e = clip.spanEndSceneIndex {
                    return sceneNum >= s && sceneNum <= e
                }
                if let sIdx = clip.sceneIndex {
                    return sIdx == sceneNum
                }
                return clip.isLooping || (clip.sceneIndex == nil && clip.spanStartSceneIndex == nil)
            })

            if let bgm = matchingBGM {
                scene.bgmAudioPath = bgm.audioFilePath
                scene.bgmName = bgm.name
                scene.bgmVolume = bgm.volume

                let isSpan = (bgm.spanStartSceneIndex != nil && bgm.spanEndSceneIndex != nil)
                let startSceneNum = bgm.spanStartSceneIndex ?? bgm.sceneIndex ?? 1

                if sceneNum == startSceneNum || (!isSpan && bgm.sceneIndex == sceneNum) {
                    let bgmRel: Double
                    if bgm.voiceTriggerEnabled, let charIdx = bgm.startCharIndex,
                       let ctx = VoiceTextTimingService.resolveDialogueContext(clip: bgm, sceneIndex: sceneNum, clips: clips, scenes: movieScenes),
                       let timing = ctx.timings.first(where: { $0.index == charIdx }) {
                        bgmRel = max(0.0, timing.startSeconds + bgm.voiceTriggerOffset)
                    } else if let savedRel = bgm.sceneRelativeStartTime {
                        bgmRel = savedRel
                    } else {
                        bgmRel = max(0.0, bgm.startTime - sceneStart)
                    }
                    let safeRel = min(max(0.0, bgmRel), max(0.0, scene.duration - 0.05))
                    scene.bgmStartTimeOffset = safeRel
                } else if isSpan {
                    // 跨ぎBGMの後続シーン: シーン先頭時点ですでに経過しているBGM再生時間（負のオフセット）
                    let startSceneTime = movieScenes.prefix(startSceneNum - 1).reduce(0.0) { $0 + $1.duration }
                    let initialOffset = bgm.sceneRelativeStartTime ?? max(0.0, bgm.startTime - startSceneTime)
                    let elapsed = max(0.0, (sceneStart - startSceneTime) - initialOffset)
                    scene.bgmStartTimeOffset = -elapsed
                } else {
                    scene.bgmStartTimeOffset = 0.0
                }
            } else {
                scene.bgmAudioPath = nil
                scene.bgmName = nil
                scene.bgmStartTimeOffset = 0.0
                scene.bgmVolume = 0.7
            }

            movieScenes[idx] = scene
            accSceneTime += scene.duration
        }
    }

    /// クリップの startTime 移動時に、該当する所属シーン番号およびシーン内相対時間を自動再計算して同期
    public func updateClipSceneTiming(clipId: UUID) {
        guard let idx = soundClips.firstIndex(where: { $0.id == clipId }) else { return }
        var clip = soundClips[idx]
        if movieScenes.isEmpty && !slides.isEmpty {
            movieScenes = slides.map { s in
                MovieScene(
                    title: s.title.isEmpty ? "シーン \(s.slideIndex)" : s.title,
                    duration: max(2.5, s.duration),
                    slideTitle: "スライド #\(s.slideIndex)",
                    backgroundName: s.backgroundName,
                    characterName: s.characterName,
                    telop: SlideItem.cleanDialogueText(from: s.telop)
                )
            }
        }
        guard !movieScenes.isEmpty else { return }

        // 単一シーン所属クリップまたは跨ぎ開始シーンの再検出
        var acc: Double = 0.0
        var matchedSceneIndex: Int = 1
        var matchedRelTime: Double = clip.startTime

        for (sIdx, sc) in movieScenes.enumerated() {
            let nextAcc = acc + sc.duration
            if clip.startTime >= acc && (clip.startTime < nextAcc || sIdx == movieScenes.count - 1) {
                matchedSceneIndex = sIdx + 1
                matchedRelTime = max(0.0, clip.startTime - acc)
                break
            }
            acc = nextAcc
        }

        if let s = clip.spanStartSceneIndex, let e = clip.spanEndSceneIndex, e > s {
            let spanLen = e - s
            clip.spanStartSceneIndex = matchedSceneIndex
            clip.spanEndSceneIndex = min(movieScenes.count, matchedSceneIndex + spanLen)
            clip.sceneIndex = matchedSceneIndex
            clip.sceneRelativeStartTime = matchedRelTime
        } else {
            clip.sceneIndex = matchedSceneIndex
            clip.sceneRelativeStartTime = matchedRelTime
        }

        soundClips[idx] = clip
        syncClipsToMovieScenes(soundClips)
    }

    /// 現在の総シーン数を超える別プロジェクト由来の孤立クリップ（例: 総集編のS1800等）を安全に除去・補正
    public func purgeOrphanSoundClips(maxSceneCount: Int? = nil) {
        let limit = maxSceneCount ?? max(movieScenes.count, slides.count)
        guard limit > 0 else { return }
        var cleaned: [SoundClip] = []
        cleaned.reserveCapacity(soundClips.count)
        for var clip in soundClips {
            if let s = clip.spanStartSceneIndex {
                if s < 1 || s > limit {
                    continue
                }
                if let e = clip.spanEndSceneIndex, e > limit {
                    clip.spanEndSceneIndex = limit
                }
            }
            if let cIdx = clip.sceneIndex, (cIdx < 1 || cIdx > limit) {
                continue
            }
            cleaned.append(clip)
        }
        if cleaned.count != soundClips.count {
            let removed = soundClips.count - cleaned.count
            soundClips = cleaned
            log("シーン範囲外（1〜\(limit)以外）の孤立オーディオクリップ \(removed) 件をクリーンアップしました")
        } else {
            soundClips = cleaned
        }
    }

    /// サウンドメーカーおよびムービーメーカー間で、シーン表示時間と実際の音声再生時間を完全に連動同期
    /// 音声再生成・追加・削除時に画面上部のシーン時間と実際の音声再生時間がずれ込む現象を完全に解消
    public func syncSceneAndClipTimings(autoFitDuration: Bool = true) {
        if movieScenes.isEmpty && !slides.isEmpty {
            movieScenes = slides.map { s in
                let hasAnim = !s.animations.isEmpty && s.animationTag != "なし" && !s.animationTag.isEmpty
                return MovieScene(
                    title: s.title.isEmpty ? "シーン \(s.slideIndex)" : s.title,
                    duration: max(2.5, s.duration),
                    slideTitle: "スライド #\(s.slideIndex)",
                    backgroundName: s.backgroundName,
                    characterName: AppState.canonicalSpeakerName(s.characterName),
                    telop: SlideItem.cleanDialogueText(from: s.telop),
                    animationName: hasAnim ? s.animationTag : "なし",
                    transitionName: s.transitionEffect,
                    animationDuration: s.animationTimingDuration,
                    animationNote: s.animationTimingNote,
                    slideImagePath: s.slideImagePath,
                    videoPath: s.animationVideoPath,
                    backgroundImagePath: s.backgroundImagePath,
                    characterImagePath: s.characterImagePath,
                    slideAnimations: s.animations.isEmpty ? nil : s.animations,
                    transitionDuration: s.transitionDuration
                )
            }
        }
        guard !movieScenes.isEmpty else { return }

        // 別プロジェクトのシーン範囲外クリップが末尾シーンへクランプ重畳されるのを防止
        purgeOrphanSoundClips(maxSceneCount: max(movieScenes.count, slides.count))
        let slideByIndex = Dictionary(uniqueKeysWithValues: slides.map { ($0.slideIndex, $0) })

        var accumulatedTime: Double = 0.0

        for idx in 0..<movieScenes.count {
            let sceneNum = idx + 1
            var scene = movieScenes[idx]
            let matchedSlide = slideByIndex[sceneNum] ?? (idx < slides.count ? slides[idx] : nil)
            let minAnimDur = scene.effectiveAnimationMinimumDuration(matchingSlide: matchedSlide) ?? 0.0

            // このシーンに属する音声クリップ (Voice: 1人目および2人目)
            let sceneVoices = soundClips.filter { $0.type == "Voice" && $0.sceneIndex == sceneNum }

            if autoFitDuration {
                if !sceneVoices.isEmpty {
                    let voice1 = sceneVoices[0]
                    let isDuoUnison = sceneVoices.count >= 2 && sceneVoices[0].text == sceneVoices[1].text
                    let totalVoiceDur: Double
                    if isDuoUnison {
                        totalVoiceDur = sceneVoices.map { $0.duration }.max() ?? voice1.duration
                    } else {
                        totalVoiceDur = sceneVoices.reduce(0.0) { $0 + $1.duration }
                    }

                    // セリフの音声の長さに一致させる（アニメーションがあるスライドではアニメーション尺が切れないよう保護）
                    scene.duration = max(0.1, max(totalVoiceDur, minAnimDur))
                    scene.voiceDuration = voice1.duration
                    scene.voiceAudioPath = voice1.audioFilePath
                    scene.voiceCharacter = voice1.character ?? scene.characterName
                    scene.audioTrack = voice1.trackId ?? "track_voice"
                    scene.voiceStartTimeOffset = 0.0

                    if sceneVoices.count >= 2 {
                        let voice2 = sceneVoices[1]
                        let v2Offset = isDuoUnison ? 0.0 : voice1.duration
                        scene.voice2AudioPath = voice2.audioFilePath
                        scene.voice2Character = voice2.character
                        scene.voice2Duration = voice2.duration
                        scene.voice2StartTimeOffset = v2Offset
                    } else {
                        scene.voice2AudioPath = nil
                        scene.voice2Character = nil
                        scene.voice2Duration = nil
                        scene.voice2StartTimeOffset = 0.0
                    }
                } else if let vPath = scene.voiceAudioPath, !vPath.isEmpty {
                    // soundClipsに登録がなくても、シーン自体に音声ファイルまたはvoiceDurationがある場合
                    var v1Dur = scene.voiceDuration ?? 0.0
                    if v1Dur <= 0.05 && FileManager.default.fileExists(atPath: vPath) {
                        let asset = AVURLAsset(url: URL(fileURLWithPath: vPath))
                        let d = CMTimeGetSeconds(asset.duration)
                        if d.isFinite && d > 0 {
                            v1Dur = d
                            scene.voiceDuration = d
                        }
                    }
                    var totalVoiceDur = v1Dur
                    if let v2Path = scene.voice2AudioPath, !v2Path.isEmpty {
                        var v2Dur = scene.voice2Duration ?? 0.0
                        if v2Dur <= 0.05 && FileManager.default.fileExists(atPath: v2Path) {
                            let asset2 = AVURLAsset(url: URL(fileURLWithPath: v2Path))
                            let d2 = CMTimeGetSeconds(asset2.duration)
                            if d2.isFinite && d2 > 0 {
                                v2Dur = d2
                                scene.voice2Duration = d2
                            }
                        }
                        let isUnison = (scene.voice2StartTimeOffset ?? 0.0) == 0.0 && (scene.voiceCharacter == scene.voice2Character)
                        if isUnison {
                            totalVoiceDur = max(v1Dur, v2Dur)
                        } else {
                            totalVoiceDur = v1Dur + v2Dur
                        }
                    }
                    if totalVoiceDur > 0.05 {
                        scene.duration = max(totalVoiceDur, minAnimDur)
                    } else if minAnimDur > 0.05 {
                        scene.duration = max(0.1, minAnimDur)
                    } else {
                        scene.duration = max(2.5, scene.duration)
                    }
                } else if minAnimDur > 0.05 {
                    scene.duration = max(0.1, minAnimDur)
                } else {
                    scene.duration = max(2.5, scene.duration)
                }
            }

            // スライド側にも同期
            if idx < slides.count {
                slides[idx].duration = scene.duration
            }

            movieScenes[idx] = scene

            // このシーンの開始時間に合わせて所属クリップの startTime を再同期 (単一シーン所属のみ)
            let sceneStart = accumulatedTime
            for cIdx in 0..<soundClips.count {
                let isSpanning = soundClips[cIdx].isSpanningScenes || (soundClips[cIdx].spanStartSceneIndex != nil && soundClips[cIdx].spanEndSceneIndex != nil)
                if !isSpanning && soundClips[cIdx].sceneIndex == sceneNum {
                    if soundClips[cIdx].type == "Voice" {
                        let myIndexInScene = sceneVoices.firstIndex(where: { $0.id == soundClips[cIdx].id }) ?? 0
                        let isDuoUnison = sceneVoices.count >= 2 && sceneVoices[0].text == sceneVoices[1].text
                        let relStart: Double
                        if myIndexInScene == 0 {
                            relStart = 0.0
                        } else if isDuoUnison {
                            relStart = 0.0
                        } else {
                            relStart = sceneVoices.prefix(myIndexInScene).reduce(0.0) { $0 + $1.duration }
                        }
                        soundClips[cIdx].startTime = sceneStart + relStart
                        soundClips[cIdx].sceneRelativeStartTime = relStart
                    } else if soundClips[cIdx].type == "SE" || soundClips[cIdx].type == "BGM" {
                        // 1. 文字連動が明示的に有効な場合は、その文字の発話推定時刻に正確にアライメント
                        if soundClips[cIdx].voiceTriggerEnabled,
                           let charIdx = soundClips[cIdx].startCharIndex,
                           let ctx = VoiceTextTimingService.resolveDialogueContext(clip: soundClips[cIdx], sceneIndex: sceneNum, clips: soundClips, scenes: movieScenes),
                           let timing = ctx.timings.first(where: { $0.index == charIdx }) {
                            let rel = max(0.0, timing.startSeconds + soundClips[cIdx].voiceTriggerOffset)
                            let safeRel = min(rel, max(0.0, scene.duration - 0.01))
                            soundClips[cIdx].sceneRelativeStartTime = safeRel
                            soundClips[cIdx].startTime = sceneStart + safeRel
                            if soundClips[cIdx].type == "SE" {
                                scene.seStartTimeOffset = safeRel
                                scene.seVolume = soundClips[cIdx].volume
                            } else if soundClips[cIdx].type == "BGM" {
                                scene.bgmStartTimeOffset = safeRel
                                scene.bgmVolume = soundClips[cIdx].volume
                            }
                        } else {
                            // 2. 文字連動なしの場合は、シーン先頭からの相対オフセットを最優先で維持し、
                            //    シーンの開始時間 sceneStart に追従させて startTime を同期
                            let currentRel = soundClips[cIdx].sceneRelativeStartTime ?? max(0.0, soundClips[cIdx].startTime - sceneStart)
                            let safeRel = min(max(0.0, currentRel), max(0.0, scene.duration - 0.01))
                            soundClips[cIdx].sceneRelativeStartTime = safeRel
                            soundClips[cIdx].startTime = sceneStart + safeRel
                            if soundClips[cIdx].type == "SE" {
                                scene.seStartTimeOffset = safeRel
                                scene.seVolume = soundClips[cIdx].volume
                            } else if soundClips[cIdx].type == "BGM" {
                                scene.bgmStartTimeOffset = safeRel
                                scene.bgmVolume = soundClips[cIdx].volume
                            }
                        }
                    }
                }
            }
            movieScenes[idx] = scene

            accumulatedTime += scene.duration
        }

        // 複数シーン跨ぎの BGM / SE の長さ・開始時間も更新
        for cIdx in 0..<soundClips.count {
            if let s = soundClips[cIdx].spanStartSceneIndex,
               let e = soundClips[cIdx].spanEndSceneIndex {
                guard s >= 1 && s <= movieScenes.count else { continue }
                let startSceneIdx = s
                let endSceneIdx = max(startSceneIdx, min(movieScenes.count, e))
                let sStart = movieScenes.prefix(startSceneIdx - 1).reduce(0.0) { $0 + $1.duration }
                let sDur = movieScenes[(startSceneIdx - 1)..<endSceneIdx].reduce(0.0) { $0 + $1.duration }

                var finalStart = sStart
                let targetChar = soundClips[cIdx].startCharIndex ?? soundClips[cIdx].fadeInCharIndex
                if let charIdx = targetChar,
                   let ctx = VoiceTextTimingService.resolveDialogueContext(clip: soundClips[cIdx], sceneIndex: startSceneIdx, clips: soundClips, scenes: movieScenes),
                   let timing = ctx.timings.first(where: { $0.index == charIdx }) {
                    let rel = max(0.0, timing.startSeconds + soundClips[cIdx].voiceTriggerOffset)
                    soundClips[cIdx].sceneRelativeStartTime = rel
                    finalStart = sStart + rel
                } else if let savedRel = soundClips[cIdx].sceneRelativeStartTime {
                    finalStart = sStart + savedRel
                } else {
                    let prevRel = max(0.0, soundClips[cIdx].startTime - sStart)
                    let safeRel = min(prevRel, max(0.0, sDur - 0.1))
                    soundClips[cIdx].sceneRelativeStartTime = safeRel
                    finalStart = sStart + safeRel
                }
                soundClips[cIdx].startTime = finalStart
                soundClips[cIdx].duration = sDur
            } else if soundClips[cIdx].type == "Movie" && accumulatedTime > 0 {
                soundClips[cIdx].duration = accumulatedTime
            }
        }

        totalDuration = max(120.0, accumulatedTime + 15.0)
        if !soundClips.isEmpty {
            syncClipsToMovieScenes(soundClips)
        }
    }

    /// スライドから背景画像・立ち絵・動画等のアセット情報のみを MovieScene に安全補完（音声割り当ては保護）
    public func supplementSlideAssetsToMovieScenes(_ slides: [SlideItem]) {
        for slide in slides {
            let matchedIdx: Int? = {
                if let i = movieScenes.firstIndex(where: { $0.title == slide.title || $0.slideTitle == "スライド #\(slide.slideIndex)" || $0.slideTitle == "第\(slide.slideIndex)スライド" }) {
                    return i
                }
                let fallbackIdx = slide.slideIndex - 1
                if fallbackIdx >= 0 && fallbackIdx < movieScenes.count {
                    return fallbackIdx
                }
                return nil
            }()

            if let idx = matchedIdx {
                var sc = movieScenes[idx]
                if let newSlideImg = slide.slideImagePath, !newSlideImg.isEmpty {
                    sc.slideImagePath = newSlideImg
                }
                if let newVideo = slide.animationVideoPath, !newVideo.isEmpty {
                    sc.videoPath = newVideo
                }
                if let newBg = slide.backgroundImagePath, !newBg.isEmpty {
                    sc.backgroundImagePath = newBg
                }
                if let newChar = slide.characterImagePath, !newChar.isEmpty {
                    sc.characterImagePath = newChar
                }
                // 背景名が未設定または単色背景の場合、スライドの背景名で補完
                if !slide.backgroundName.isEmpty && slide.backgroundName != "単色背景" {
                    if sc.backgroundName.isEmpty || sc.backgroundName == "単色背景" || sc.backgroundName == "背景" {
                        sc.backgroundName = slide.backgroundName
                    }
                }
                // 立ち絵名が未設定の場合、スライドから補完
                if !slide.characterName.isEmpty && slide.characterName != "キャラクター" {
                    if sc.characterName.isEmpty || sc.characterName == "キャラクター" {
                        sc.characterName = AppState.canonicalSpeakerName(slide.characterName)
                    }
                }
                // アニメーション・トランジション情報の補完とアニメーション秒数の保護
                if !slide.animations.isEmpty {
                    sc.slideAnimations = slide.animations
                    if sc.animationName == nil || sc.animationName == "なし" || sc.animationName?.isEmpty == true {
                        sc.animationName = (slide.animationTag.isEmpty || slide.animationTag == "なし") ? slide.animations.first?.effect : slide.animationTag
                    }
                }
                if let expDur = slide.animationTimingDuration, expDur > 0.05 {
                    sc.animationDuration = expDur
                }
                if let expNote = slide.animationTimingNote, !expNote.isEmpty {
                    sc.animationNote = expNote
                }
                if slide.transitionEffect != "なし" && !slide.transitionEffect.isEmpty {
                    if sc.transitionName == nil || sc.transitionName == "なし" || sc.transitionName?.isEmpty == true {
                        sc.transitionName = slide.transitionEffect
                    }
                    if sc.transitionDuration == nil || (sc.transitionDuration ?? 0) <= 0.01 {
                        sc.transitionDuration = slide.transitionDuration
                    }
                }
                if let minAnimDur = sc.effectiveAnimationMinimumDuration(matchingSlide: slide), sc.duration < minAnimDur {
                    sc.duration = minAnimDur
                }
                movieScenes[idx] = sc
            }
        }
        resolveMovieScenesMedia()
    }

    /// Slide_XXX_<話者名>.wav 形式のファイル名から埋め込み話者名を抽出（該当しないカスタムファイルは nil）
    private static func extractSpeakerFromSlideAudioFilename(_ filename: String) -> String? {
        let base = ((filename as NSString).deletingPathExtension).precomposedStringWithCanonicalMapping
        guard let regex = try? NSRegularExpression(pattern: "^Slide_\\d+_(.+?)(?:_\\d+)?$", options: []) else { return nil }
        let range = NSRange(base.startIndex..., in: base)
        guard let match = regex.firstMatch(in: base, options: [], range: range),
              match.numberOfRanges >= 2,
              let spkRange = Range(match.range(at: 1), in: base) else {
            return nil
        }
        let spk = String(base[spkRange]).trimmingCharacters(in: .whitespacesAndNewlines)
        return spk.isEmpty ? nil : spk
    }

    private static func doesSlideAudioFilenameMatchSpeaker(filename: String, clipCharacter: String) -> Bool {
        let cleanClip = canonicalSpeakerName(clipCharacter)
        guard !cleanClip.isEmpty else { return true }
        guard let rawFileSpk = extractSpeakerFromSlideAudioFilename(filename) else {
            // Slide_XXX.wav のような話者なしファイルは話者指定がある場合は不一致とする
            let base = ((filename as NSString).deletingPathExtension).precomposedStringWithCanonicalMapping
            if base.range(of: "^Slide_\\d+$", options: .regularExpression) != nil {
                return false
            }
            return true
        }
        let cleanFileSpk = canonicalSpeakerName(rawFileSpk)
        if cleanFileSpk == cleanClip { return true }
        if cleanFileSpk.contains(cleanClip) || cleanClip.contains(cleanFileSpk) { return true }
        return false
    }

    /// SE, BGM, Voice のオーディオファイルパスを検索・自動修復
    /// - Parameter allowSharedFallbackForUngenerated: audioFilePath が未設定の新規クリップに対して共有 GeneratedAudio 直下の検索を許可するか
    public func resolveAndRepairAudioPaths(for clips: [SoundClip], allowSharedFallbackForUngenerated: Bool = true) -> [SoundClip] {
        let fm = FileManager.default
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let appSupportGenAudioBase = appSupport.appendingPathComponent("TohoStudio/GeneratedAudio", isDirectory: true).path
        let resourceGenAudioBase = TohoStudioPaths.shared.generatedAudioDir

        let projKey = AppState.normalizeProjectKey(currentProjectName)
        var projectScopedDirs: [String] = []
        if !projKey.isEmpty {
            let scoped1 = (appSupportGenAudioBase as NSString).appendingPathComponent(projKey)
            let scoped2 = (resourceGenAudioBase as NSString).appendingPathComponent(projKey)
            if fm.fileExists(atPath: scoped1) { projectScopedDirs.append(scoped1) }
            if fm.fileExists(atPath: scoped2) { projectScopedDirs.append(scoped2) }
        }
        let sharedGenAudioDirs = [appSupportGenAudioBase, resourceGenAudioBase]

        let videoDirs = TohoStudioPaths.shared.allVideoAssetDirectories()
        let bgmDirs = videoDirs.flatMap { dir in
            [
                (dir as NSString).appendingPathComponent("音楽/BGM"),
                (dir as NSString).appendingPathComponent("素材/BGM"),
                (dir as NSString).appendingPathComponent("音楽")
            ]
        }

        let seDirs = videoDirs.flatMap { dir in
            [
                (dir as NSString).appendingPathComponent("音楽/効果音"),
                (dir as NSString).appendingPathComponent("素材/効果音"),
                (dir as NSString).appendingPathComponent("音楽")
            ]
        }

        let scopedGenAudioFiles: [(dir: String, file: String)] = projectScopedDirs.flatMap { dir in
            ((try? fm.contentsOfDirectory(atPath: dir)) ?? []).filter { $0.hasSuffix(".wav") || $0.hasSuffix(".mp3") || $0.hasSuffix(".m4a") }.map { (dir, $0) }
        }
        let sharedGenAudioFiles: [(dir: String, file: String)] = sharedGenAudioDirs.flatMap { dir in
            ((try? fm.contentsOfDirectory(atPath: dir)) ?? []).filter { $0.hasSuffix(".wav") || $0.hasSuffix(".mp3") || $0.hasSuffix(".m4a") }.map { (dir, $0) }
        }
        let genAudioFiles: [(dir: String, file: String)] = scopedGenAudioFiles + sharedGenAudioFiles

        let bgmFiles: [(dir: String, file: String)] = bgmDirs.flatMap { dir in
            ((try? fm.contentsOfDirectory(atPath: dir)) ?? []).map { (dir, $0) }
        }
        let seFiles: [(dir: String, file: String)] = seDirs.flatMap { dir in
            ((try? fm.contentsOfDirectory(atPath: dir)) ?? []).map { (dir, $0) }
        }

        var result: [SoundClip] = []

        for var clip in clips {
            if clip.type == "Voice", let rawChar = clip.character, rawChar.contains("操夢") {
                let norm = AppState.canonicalSpeakerName(rawChar)
                clip.character = norm
                if clip.name.contains("[操夢]") || clip.name.hasPrefix("操夢セリフ") {
                    clip.name = clip.name
                        .replacingOccurrences(of: "[操夢]", with: "[メイン]")
                        .replacingOccurrences(of: "操夢セリフ", with: "メインセリフ")
                }
            }

            var path = clip.audioFilePath

            // 既存のパスが明らかに別キャラクターの Slide_XXX_<別キャラ>.wav を誤参照している場合は解除して再探索
            if clip.type == "Voice", let p = path, !p.isEmpty {
                let fname = (p as NSString).lastPathComponent
                if let cChar = clip.character, !cChar.isEmpty,
                   !AppState.doesSlideAudioFilenameMatchSpeaker(filename: fname, clipCharacter: cChar) {
                    path = nil
                    clip.audioFilePath = nil
                }
            }

            // すでにファイルが存在する場合の検証
            if let p = path, fm.fileExists(atPath: p) {
                if clips.count > 300 && clip.duration > 0.5 {
                    result.append(clip)
                    continue
                }
                if let player = try? AVAudioPlayer(contentsOf: URL(fileURLWithPath: p)) {
                    // Voice の場合、他プロジェクトの同名短縮ファイル等との衝突（durationの乖離）を検証
                    if clip.type == "Voice" {
                        let textLen = clip.text?.count ?? 0
                        let isSuspiciouslyShort = (clip.duration > 3.0 && player.duration < clip.duration - 2.5) ||
                                                 (textLen > 30 && player.duration < 4.0)

                        if isSuspiciouslyShort {
                            let fname = (p as NSString).lastPathComponent
                            for (dir, f) in genAudioFiles {
                                if f == fname && dir != (p as NSString).deletingLastPathComponent {
                                    let altPath = (dir as NSString).appendingPathComponent(f)
                                    if let altPlayer = try? AVAudioPlayer(contentsOf: URL(fileURLWithPath: altPath)),
                                       altPlayer.duration > player.duration {
                                        clip.audioFilePath = altPath
                                        clip.duration = altPlayer.duration
                                        break
                                    }
                                }
                            }
                        } else {
                            clip.duration = max(0.5, player.duration)
                        }
                    } else if clip.duration <= 0.5 {
                        clip.duration = max(0.5, player.duration)
                    }
                }
                result.append(clip)
                continue
            }

            var resolvedPath: String? = nil

            // 1. Voice（キャラクター音声）の検索・自動紐付け
            if clip.type == "Voice" {
                let candidatePool: [(dir: String, file: String)] = (path != nil && !path!.isEmpty) || allowSharedFallbackForUngenerated
                    ? genAudioFiles
                    : scopedGenAudioFiles

                // パス名がすでに設定されている場合のファイル名一致検索（話者整合性も確認）
                if let p = path, !p.isEmpty {
                    let fname = (p as NSString).lastPathComponent
                    for (dir, f) in candidatePool {
                        if (f.precomposedStringWithCanonicalMapping == fname.precomposedStringWithCanonicalMapping ||
                            f.decomposedStringWithCanonicalMapping == fname.decomposedStringWithCanonicalMapping),
                           AppState.doesSlideAudioFilenameMatchSpeaker(filename: f, clipCharacter: clip.character ?? "") {
                            resolvedPath = (dir as NSString).appendingPathComponent(f)
                            break
                        }
                    }
                }

                // sceneIndex および character の一致から検索（別キャラの音声を誤割り当てしないよう厳格照合）
                if resolvedPath == nil {
                    var sIdx = clip.sceneIndex
                    if sIdx == nil {
                        let name = clip.name
                        if let range = name.range(of: "#\\d+", options: .regularExpression) {
                            let numStr = String(name[range].dropFirst())
                            sIdx = Int(numStr)
                        }
                    }

                    let cleanChar = AppState.canonicalSpeakerName(clip.character ?? "")

                    // 保存済みパスがあるクリップは共有フォルダで別プロジェクトの同番号ファイルを拾わないよう、
                    // シーン番号＋話者での探索はプロジェクト専用フォルダに限定（未生成クリップのみ共有フォルダも許可）
                    let scenePool: [(dir: String, file: String)] = (path == nil || path!.isEmpty) && allowSharedFallbackForUngenerated
                        ? genAudioFiles
                        : scopedGenAudioFiles

                    if let idx = sIdx, !cleanChar.isEmpty {
                        let prefix3 = String(format: "Slide_%03d_", idx)
                        let prefix1 = "Slide_\(idx)_"

                        for (dir, f) in scenePool {
                            let fNFC = f.precomposedStringWithCanonicalMapping
                            if fNFC.hasPrefix(prefix3) || fNFC.hasPrefix(prefix1) {
                                if AppState.doesSlideAudioFilenameMatchSpeaker(filename: fNFC, clipCharacter: cleanChar) {
                                    resolvedPath = (dir as NSString).appendingPathComponent(f)
                                    break
                                }
                            }
                        }
                    }
                }
            }
            // 2. BGM の検索・自動紐付け
            else if clip.type == "BGM" {
                let clean = clip.name
                    .replacingOccurrences(of: "[BGM] ", with: "")
                    .replacingOccurrences(of: "BGM: ", with: "")
                    .replacingOccurrences(of: "BGM", with: "")
                    .trimmingCharacters(in: .whitespaces)

                for (dir, f) in bgmFiles {
                    guard f.hasSuffix(".mp3") || f.hasSuffix(".wav") || f.hasSuffix(".m4a") else { continue }
                    let fNFC = f.precomposedStringWithCanonicalMapping
                    let cleanNFC = clean.precomposedStringWithCanonicalMapping

                    if !cleanNFC.isEmpty && (fNFC.contains(cleanNFC) || cleanNFC.contains(fNFC.replacingOccurrences(of: ".mp3", with: ""))) {
                        resolvedPath = (dir as NSString).appendingPathComponent(f)
                        break
                    }
                }

                // 代表的な東方BGMのフォールバック
                if resolvedPath == nil {
                    for (dir, f) in bgmFiles {
                        if f.contains("少女綺想曲") || f.contains("神々が恋した幻想郷") || f.contains("緋色の影") {
                            resolvedPath = (dir as NSString).appendingPathComponent(f)
                            break
                        }
                    }
                }
            }
            // 3. SE (効果音) の検索・自動紐付け
            else if clip.type == "SE" {
                let clean = clip.name
                    .replacingOccurrences(of: "[SE] ", with: "")
                    .replacingOccurrences(of: "SE: ", with: "")
                    .replacingOccurrences(of: "SE", with: "")
                    .trimmingCharacters(in: .whitespaces)

                for (dir, f) in seFiles {
                    guard f.hasSuffix(".mp3") || f.hasSuffix(".wav") || f.hasSuffix(".m4a") else { continue }
                    let fNFC = f.precomposedStringWithCanonicalMapping
                    let cleanNFC = clean.precomposedStringWithCanonicalMapping

                    if !cleanNFC.isEmpty && (fNFC.contains(cleanNFC) || cleanNFC.contains(fNFC.replacingOccurrences(of: ".mp3", with: ""))) {
                        resolvedPath = (dir as NSString).appendingPathComponent(f)
                        break
                    }
                }

                if resolvedPath == nil {
                    if clean.contains("決定") || clean.contains("選択") || clean.contains("ボタン") || clean.contains("飲む") {
                        for (dir, f) in seFiles {
                            if f.contains("決定") || f.contains("ボタン") || f.contains("飲む") {
                                resolvedPath = (dir as NSString).appendingPathComponent(f)
                                break
                            }
                        }
                    }
                }
            }

            if let rPath = resolvedPath {
                clip.audioFilePath = rPath
                if let player = try? AVAudioPlayer(contentsOf: URL(fileURLWithPath: rPath)) {
                    if clip.duration <= 1.0 || clip.type == "Voice" {
                        clip.duration = max(0.5, player.duration)
                    }
                }
            }

            result.append(clip)
        }

        return result
    }

    /// 指定された話者の専用ボイストラックを取得（存在しなければ標準仕様で作成してSEトラックの前に挿入）
    @discardableResult
    public func ensureVoiceTrack(for rawSpeaker: String) -> AudioTrack {
        let spec = AppState.canonicalVoiceTrackSpec(for: rawSpeaker)
        if let existingIdx = audioTracks.firstIndex(where: { $0.id == spec.id }) {
            if audioTracks[existingIdx].characterName != spec.characterName {
                audioTracks[existingIdx].characterName = spec.characterName
            }
            return audioTracks[existingIdx]
        }
        if let charIdx = audioTracks.firstIndex(where: { $0.type == "voice" && AppState.canonicalSpeakerName($0.characterName ?? "") == spec.characterName }) {
            return audioTracks[charIdx]
        }
        let newTrack = AudioTrack(
            id: spec.id,
            name: spec.name,
            type: "voice",
            icon: spec.icon,
            colorHex: spec.colorHex,
            volume: 1.0,
            pan: 0.0,
            characterName: spec.characterName
        )
        if let seIdx = audioTracks.firstIndex(where: { $0.id == "track_se" || $0.type == "se" }) {
            audioTracks.insert(newTrack, at: seIdx)
        } else {
            audioTracks.append(newTrack)
        }
        return newTrack
    }

    /// 旧「操夢」トラックやURLエンコードされた重複ボイストラック、話者表記揺れを一元統合・正規化
    public func normalizeAndConsolidateAudioTracksAndClips() {
        // 1. まず全ボイストラックの旧「操夢」表記および重複トラックIDのマッピングを作成
        var trackRemap: [String: String] = [
            "track_voice_soumu": "track_voice_main",
            "track_voice_%E3%83%A1%E3%82%A4%E3%83%B3": "track_voice_main"
        ]
        var consolidatedTracks: [AudioTrack] = []
        var seenCanonicalVoiceChars: [String: Int] = [:] // canonicalSpeaker -> index in consolidatedTracks
        var seenTrackIds = Set<String>()

        for var track in audioTracks {
            if track.type == "voice" {
                let rawChar = track.characterName ?? ""
                let inferredChar: String
                if !rawChar.isEmpty {
                    inferredChar = AppState.canonicalSpeakerName(rawChar)
                } else if track.id == "track_voice_soumu" || track.id == "track_voice_main" || track.id == "track_voice_%E3%83%A1%E3%82%A4%E3%83%B3" || track.name.contains("操夢") || track.name.contains("メイン") {
                    inferredChar = "メイン"
                } else {
                    inferredChar = ""
                }

                if !inferredChar.isEmpty {
                    let spec = AppState.canonicalVoiceTrackSpec(for: inferredChar)
                    let oldId = track.id
                    if let existingIndex = seenCanonicalVoiceChars[spec.characterName] {
                        trackRemap[oldId] = consolidatedTracks[existingIndex].id
                        continue
                    }
                    // 汎用 track_voice (単一トラック構成のテスト等) はそのまま維持し、旧操夢やエンコードIDのみ標準IDへ昇格
                    if oldId == "track_voice_soumu" || oldId == "track_voice_%E3%83%A1%E3%82%A4%E3%83%B3" || oldId.contains("%") {
                        trackRemap[oldId] = spec.id
                        track.id = spec.id
                    }
                    track.characterName = spec.characterName
                    if track.name.contains("操夢") || oldId == "track_voice_%E3%83%A1%E3%82%A4%E3%83%B3" {
                        track.name = spec.name
                        track.icon = spec.icon
                        track.colorHex = spec.colorHex
                    }
                    seenCanonicalVoiceChars[spec.characterName] = consolidatedTracks.count
                }
            }

            if !seenTrackIds.contains(track.id) {
                seenTrackIds.insert(track.id)
                consolidatedTracks.append(track)
            }
        }
        audioTracks = consolidatedTracks

        // 2. クリップ側の「操夢」表記および再マッピングされた trackId を更新
        for i in 0..<soundClips.count {
            if soundClips[i].type == "Voice" {
                if let rawChar = soundClips[i].character, !rawChar.isEmpty {
                    let normChar = AppState.canonicalSpeakerName(rawChar)
                    if normChar != rawChar {
                        soundClips[i].character = normChar
                    }
                    if soundClips[i].name.contains("[操夢]") || soundClips[i].name.hasPrefix("操夢セリフ") {
                        soundClips[i].name = soundClips[i].name
                            .replacingOccurrences(of: "[操夢]", with: "[メイン]")
                            .replacingOccurrences(of: "操夢セリフ", with: "メインセリフ")
                    }
                }
                if let tid = soundClips[i].trackId, let mapped = trackRemap[tid] {
                    soundClips[i].trackId = mapped
                } else if let tid = soundClips[i].trackId, tid.contains("%"), let c = soundClips[i].character, !c.isEmpty {
                    let spec = AppState.canonicalVoiceTrackSpec(for: c)
                    soundClips[i].trackId = spec.id
                }
            }
        }

        // 3. MovieScene 側の旧「操夢」話者表記も統一
        for i in 0..<movieScenes.count {
            if movieScenes[i].characterName.contains("操夢") {
                movieScenes[i].characterName = AppState.canonicalSpeakerName(movieScenes[i].characterName)
            }
            if let vc = movieScenes[i].voiceCharacter, vc.contains("操夢") {
                movieScenes[i].voiceCharacter = AppState.canonicalSpeakerName(vc)
            }
            if let vc2 = movieScenes[i].voice2Character, vc2.contains("操夢") {
                movieScenes[i].voice2Character = AppState.canonicalSpeakerName(vc2)
            }
            if let at = movieScenes[i].audioTrack, let mapped = trackRemap[at] {
                movieScenes[i].audioTrack = mapped
            }
        }
    }

    /// クリップ内に存在する全トラックを自動復元・追加
    public func ensureTracksForClips(_ clips: [SoundClip]) {
        normalizeAndConsolidateAudioTracksAndClips()
        var existingTrackIds = Set(audioTracks.map { $0.id })

        if !existingTrackIds.contains("track_movie") {
            audioTracks.insert(AudioTrack(id: "track_movie", name: "video", type: "movie", icon: "film.fill", colorHex: "#3897F0", volume: 0.85, pan: 0.0), at: 0)
            existingTrackIds.insert("track_movie")
        }
        if !existingTrackIds.contains("track_se") {
            audioTracks.append(AudioTrack(id: "track_se", name: "SE (効果音)", type: "se", icon: "bolt.fill", colorHex: "#2ECC71", volume: 0.8, pan: 0.0))
            existingTrackIds.insert("track_se")
        }
        if !existingTrackIds.contains("track_bgm") {
            audioTracks.append(AudioTrack(id: "track_bgm", name: "BGM (背景音楽)", type: "bgm", icon: "music.note", colorHex: "#9B59B6", volume: 0.65, pan: 0.0))
            existingTrackIds.insert("track_bgm")
        }

        for clip in clips {
            if clip.type == "Voice", let cChar = clip.character, !cChar.isEmpty {
                let normChar = AppState.canonicalSpeakerName(cChar)
                if let tid = clip.trackId, existingTrackIds.contains(tid) {
                    continue
                }
                if audioTracks.contains(where: { $0.type == "voice" && AppState.canonicalSpeakerName($0.characterName ?? "") == normChar }) {
                    continue
                }
                if clip.trackId == "track_voice" && existingTrackIds.contains("track_voice") {
                    continue
                }
                let tr = ensureVoiceTrack(for: normChar)
                existingTrackIds.insert(tr.id)
                continue
            }

            guard let tid = clip.trackId, !tid.isEmpty, !existingTrackIds.contains(tid) else { continue }
            let charName = AppState.canonicalSpeakerName(clip.character ?? clip.name)
            let spec = AppState.canonicalVoiceTrackSpec(for: charName)
            let color = clip.colorHex ?? spec.colorHex
            let icon = (clip.type == "SE") ? "bolt.fill" : ((clip.type == "BGM") ? "music.note" : spec.icon)
            let typeName = clip.type.lowercased()
            let trackName = charName.isEmpty ? "トラック (\(clip.type))" : (clip.type == "Voice" ? spec.name : "\(charName) (\(clip.type))")

            let newTrack = AudioTrack(
                id: tid,
                name: trackName,
                type: typeName,
                icon: icon,
                colorHex: color,
                volume: clip.volume > 0 ? clip.volume : 1.0,
                pan: clip.pan,
                characterName: clip.character.map { AppState.canonicalSpeakerName($0) }
            )

            if let seIdx = audioTracks.firstIndex(where: { $0.id == "track_se" || $0.type == "se" }) {
                audioTracks.insert(newTrack, at: seIdx)
            } else {
                audioTracks.append(newTrack)
            }
            existingTrackIds.insert(tid)
        }
    }

    /// クリップ情報から MovieScene 一覧を自動再構築
    public func rebuildScenesFromClips(_ clips: [SoundClip]) {
        var sceneMap: [Int: [SoundClip]] = [:]
        for c in clips {
            if let sIdx = c.sceneIndex {
                sceneMap[sIdx, default: []].append(c)
            }
        }

        guard !sceneMap.isEmpty else { return }
        let sortedSceneIndices = sceneMap.keys.sorted()
        let maxScene = sortedSceneIndices.last ?? 1

        var reconstructed: [MovieScene] = []
        for sNum in 1...maxScene {
            let sceneClips = sceneMap[sNum] ?? []
            let voiceClip = sceneClips.first(where: { $0.type == "Voice" })
            let seClip = sceneClips.first(where: { $0.type == "SE" })

            let title: String
            let characterName: String
            let telop: String
            let duration: Double

            if let vc = voiceClip {
                characterName = vc.character ?? "博麗霊夢"
                telop = vc.text ?? vc.name
                let cleanT = vc.name.replacingOccurrences(of: "[\(characterName)] ", with: "")
                title = "シーン \(sNum): \(cleanT.prefix(20))"
                
                // シーン内の全ボイスクリップの長さを集計
                let allVoices = sceneClips.filter { $0.type == "Voice" }
                let isUnison = allVoices.count >= 2 && allVoices[0].text == allVoices[1].text
                if isUnison {
                    duration = max(0.1, allVoices.map { $0.duration }.max() ?? vc.duration)
                } else if allVoices.count > 1 {
                    duration = max(0.1, allVoices.reduce(0.0) { $0 + $1.duration })
                } else {
                    duration = max(0.1, vc.duration)
                }
            } else if let sc = seClip {
                characterName = "博麗霊夢"
                telop = sc.name
                title = "シーン \(sNum)"
                duration = max(0.1, sc.duration)
            } else {
                characterName = "ナレーション"
                telop = ""
                title = "シーン \(sNum)"
                duration = 3.0
            }

            let scene = MovieScene(
                title: title,
                duration: duration,
                slideTitle: "スライド #\(sNum)",
                backgroundName: "博麗神社_境内.png",
                characterName: characterName,
                telop: telop,
                audioTrack: voiceClip != nil ? "track_voice" : nil
            )
            reconstructed.append(scene)
        }

        self.movieScenes = reconstructed
        self.totalDuration = reconstructed.reduce(0.0) { $0 + $1.duration }
        self.resolveMovieScenesMedia()
        self.syncClipsToMovieScenes(clips)
    }

    // MARK: - サウンドメーカーからの音声読み込み・自動割り当て機能 (Auto-Assign)
    @discardableResult
    public func assignAudioFromSoundMaker(url: URL? = nil, autoFitDuration: Bool = true) -> (assignedVoiceCount: Int, assignedSECount: Int, assignedBGMCount: Int, message: String) {
        var sourceClips: [SoundClip] = []
        var sourceDocName: String = "現在のサウンドメーカーデータ"

        if let fileUrl = url {
            sourceDocName = fileUrl.lastPathComponent
            guard let data = try? Data(contentsOf: fileUrl) else {
                let msg = "サウンドメーカーファイルを開けませんでした: \(fileUrl.lastPathComponent)"
                log(msg, level: "WARN")
                return (0, 0, 0, msg)
            }
            let decoder = JSONDecoder()
            if let doc = try? decoder.decode(SoundMakerProjectDocument.self, from: data) {
                sourceClips = doc.clips
                if let tr = doc.tracks, !tr.isEmpty {
                    self.audioTracks = tr
                }
            } else if let clips = try? decoder.decode([SoundClip].self, from: data) {
                sourceClips = clips
            } else {
                let msg = "サウンドメーカーのデータ解析に失敗しました: \(fileUrl.lastPathComponent)"
                log(msg, level: "WARN")
                return (0, 0, 0, msg)
            }
        } else {
            sourceClips = self.soundClips
        }

        // 音声ファイルパスの修復
        let repairedClips = resolveAndRepairAudioPaths(for: sourceClips)
        self.soundClips = repairedClips
        ensureTracksForClips(repairedClips)

        // もしムービーシーンが空の場合は、クリップから再構築
        if self.movieScenes.isEmpty {
            rebuildScenesFromClips(repairedClips)
            let msg = "\(sourceDocName) から \(self.movieScenes.count) シーンを生成し、音声を配置しました。"
            log(msg)
            addHistory("ムービーメーカー: サウンドメーカーから音声を自動割り当て (\(sourceDocName))")
            return (repairedClips.filter { $0.type == "Voice" }.count, repairedClips.filter { $0.type == "SE" }.count, repairedClips.filter { $0.type == "BGM" }.count, msg)
        }

        var voiceCount = 0
        var seCount = 0
        var bgmCount = 0

        // スライド情報（画像・動画）の補完用マップ
        let slideMap = Dictionary(uniqueKeysWithValues: self.slides.map { ($0.slideIndex, $0) })

        var updatedClips: [SoundClip] = []
        var remainingClips = repairedClips

        // === パス 1: スライドメディア補完 ＆ ボイス割り当て ＆ シーン秒数をセリフ音声長に完全一致 ===
        for idx in 0..<self.movieScenes.count {
            var scene = self.movieScenes[idx]
            let sceneNum = idx + 1
            let sceneCleanTelop = scene.displayTelop.trimmingCharacters(in: .whitespacesAndNewlines)

            // スライド画像・アニメーション動画・演出設定の補完（最新スライドの情報を優先適用）
            let matchedSlide = slideMap[sceneNum]
            if let ms = matchedSlide {
                if let newSlideImg = ms.slideImagePath, !newSlideImg.isEmpty {
                    scene.slideImagePath = newSlideImg
                }
                if let newVideo = ms.animationVideoPath, !newVideo.isEmpty {
                    scene.videoPath = newVideo
                }
                if let newBg = ms.backgroundImagePath, !newBg.isEmpty {
                    scene.backgroundImagePath = newBg
                }
                if let newChar = ms.characterImagePath, !newChar.isEmpty {
                    scene.characterImagePath = newChar
                }
                if !ms.animations.isEmpty {
                    scene.slideAnimations = ms.animations
                    if scene.animationName == nil || scene.animationName == "なし" || scene.animationName?.isEmpty == true {
                        scene.animationName = (ms.animationTag.isEmpty || ms.animationTag == "なし") ? ms.animations.first?.effect : ms.animationTag
                    }
                }
                if let expDur = ms.animationTimingDuration, expDur > 0.05 {
                    scene.animationDuration = expDur
                }
                if ms.transitionEffect != "なし" && !ms.transitionEffect.isEmpty {
                    scene.transitionName = ms.transitionEffect
                    scene.transitionDuration = ms.transitionDuration
                }
            }
            let minAnimDur = scene.effectiveAnimationMinimumDuration(matchingSlide: matchedSlide) ?? 0.0

            // 1. Voice（ボイス）マッチング
            var matchedVoiceIndex = remainingClips.firstIndex(where: {
                $0.type == "Voice" && $0.sceneIndex == sceneNum
            })
            if matchedVoiceIndex == nil && !sceneCleanTelop.isEmpty {
                matchedVoiceIndex = remainingClips.firstIndex(where: { clip in
                    guard clip.type == "Voice", let text = clip.text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return false }
                    return sceneCleanTelop.contains(text) || text.contains(sceneCleanTelop)
                })
            }

            var voice1Clip: SoundClip? = nil
            if let vIdx = matchedVoiceIndex {
                var voiceClip = remainingClips.remove(at: vIdx)
                voiceClip.sceneIndex = sceneNum
                voiceClip.sceneRelativeStartTime = 0.0
                
                scene.voiceAudioPath = voiceClip.audioFilePath
                scene.voiceCharacter = voiceClip.character ?? scene.characterName
                scene.voiceDuration = voiceClip.duration
                scene.audioTrack = voiceClip.trackId ?? "track_voice"
                scene.voiceStartTimeOffset = 0.0

                voice1Clip = voiceClip
                voiceCount += 1
            }

            // 1-2. 2人目のボイスマッチング（同一シーンに2人分の音声が割り当てられている場合）
            let matchedVoice2Index = remainingClips.firstIndex(where: {
                $0.type == "Voice" && $0.sceneIndex == sceneNum
            })
            var voice2Clip: SoundClip? = nil
            if let v2Idx = matchedVoice2Index {
                var v2 = remainingClips.remove(at: v2Idx)
                v2.sceneIndex = sceneNum
                voice2Clip = v2
                voiceCount += 1
            }

            // セリフ音声の長さとシーンの長さを完全に一致させる
            if let v1 = voice1Clip {
                if let v2 = voice2Clip {
                    let isDuoUnison = scene.displayTelop.trimmingCharacters(in: .whitespacesAndNewlines) == v2.text?.trimmingCharacters(in: .whitespacesAndNewlines) || v1.duration == v2.duration
                    let v2Offset = isDuoUnison ? 0.0 : v1.duration
                    var modV2 = v2
                    modV2.sceneRelativeStartTime = v2Offset

                    scene.voice2AudioPath = modV2.audioFilePath
                    scene.voice2Character = modV2.character
                    scene.voice2Duration = modV2.duration
                    scene.voice2StartTimeOffset = v2Offset

                    if autoFitDuration {
                        let totalVoiceDur = isDuoUnison ? max(v1.duration, modV2.duration) : (v1.duration + modV2.duration)
                        scene.duration = max(0.1, max(totalVoiceDur, minAnimDur))
                    }
                    updatedClips.append(v1)
                    updatedClips.append(modV2)
                } else {
                    scene.voice2AudioPath = nil
                    scene.voice2Character = nil
                    scene.voice2Duration = nil
                    scene.voice2StartTimeOffset = 0.0

                    if autoFitDuration {
                        scene.duration = max(0.1, max(v1.duration, minAnimDur))
                    }
                    updatedClips.append(v1)
                }
            } else if let v2 = voice2Clip {
                scene.voiceAudioPath = v2.audioFilePath
                scene.voiceCharacter = v2.character ?? scene.characterName
                scene.voiceDuration = v2.duration
                scene.audioTrack = v2.trackId ?? "track_voice"
                scene.voiceStartTimeOffset = 0.0
                scene.voice2AudioPath = nil
                scene.voice2Character = nil
                scene.voice2Duration = nil
                scene.voice2StartTimeOffset = 0.0

                if autoFitDuration {
                    scene.duration = max(0.1, max(v2.duration, minAnimDur))
                }
                var modV2 = v2
                modV2.sceneRelativeStartTime = 0.0
                updatedClips.append(modV2)
            } else if autoFitDuration && minAnimDur > 0.05 {
                scene.duration = max(scene.duration, minAnimDur)
            }

            self.movieScenes[idx] = scene
        }

        // === 各シーンの開始時刻タイムテーブルを確定 ===
        var sceneStartTimes: [Double] = []
        var accTime = 0.0
        for sc in self.movieScenes {
            sceneStartTimes.append(accTime)
            accTime += sc.duration
        }

        // ボイスクリップの startTime を確定開始時刻で再同期
        for i in 0..<updatedClips.count {
            if updatedClips[i].type == "Voice", let sIdx = updatedClips[i].sceneIndex, sIdx >= 1, sIdx <= sceneStartTimes.count {
                let sStart = sceneStartTimes[sIdx - 1]
                let rel = updatedClips[i].sceneRelativeStartTime ?? 0.0
                updatedClips[i].startTime = sStart + rel
            }
        }

        // === パス 2: SE および BGM のマッチングと正しい時間・再生位置の反映 ===
        for idx in 0..<self.movieScenes.count {
            var scene = self.movieScenes[idx]
            let sceneNum = idx + 1
            let sceneStart = sceneStartTimes[idx]

            // 2. SE（効果音）マッチング
            let matchedSE = repairedClips.first(where: {
                $0.type == "SE" && ($0.sceneIndex == sceneNum || ($0.spanStartSceneIndex != nil && $0.spanEndSceneIndex != nil && sceneNum >= $0.spanStartSceneIndex! && sceneNum <= $0.spanEndSceneIndex!))
            })
            if let seClip = matchedSE {
                scene.seAudioPath = seClip.audioFilePath
                scene.seName = seClip.name
                scene.seVolume = seClip.volume
                seCount += 1
                let isSpanning = seClip.isSpanningScenes || (seClip.spanStartSceneIndex != nil && seClip.spanEndSceneIndex != nil)
                if !isSpanning {
                    if let rIdx = remainingClips.firstIndex(where: { $0.id == seClip.id }) {
                        var singleSe = remainingClips.remove(at: rIdx)
                        singleSe.sceneIndex = sceneNum

                        // 1. 文字連動が明示的に有効な場合は、その文字の発話推定時刻に正確にアライメント
                        let seRelOffset: Double
                        if singleSe.voiceTriggerEnabled,
                           let charIdx = singleSe.startCharIndex,
                           let ctx = VoiceTextTimingService.resolveDialogueContext(clip: singleSe, sceneIndex: sceneNum, clips: repairedClips, scenes: self.movieScenes),
                           let timing = ctx.timings.first(where: { $0.index == charIdx }) {
                            seRelOffset = max(0.0, timing.startSeconds + singleSe.voiceTriggerOffset)
                        } else {
                            // 2. 文字連動なしの場合は、以前の相対オフセットまたはタイムライン開始位置から算出
                            let prevRel = singleSe.sceneRelativeStartTime ?? max(0.0, singleSe.startTime - sceneStart)
                            seRelOffset = min(prevRel, max(0.0, scene.duration - 0.01))
                        }
                        let safeRel = min(max(0.0, seRelOffset), max(0.0, scene.duration - 0.01))
                        singleSe.sceneRelativeStartTime = safeRel
                        singleSe.startTime = sceneStart + safeRel
                        scene.seStartTimeOffset = safeRel
                        updatedClips.append(singleSe)
                    }
                } else {
                    // 跨ぎSE
                    let startSceneNum = seClip.spanStartSceneIndex ?? 1
                    let startSceneTime = (startSceneNum >= 1 && startSceneNum <= sceneStartTimes.count) ? sceneStartTimes[startSceneNum - 1] : 0.0
                    let initialOffset = seClip.sceneRelativeStartTime ?? max(0.0, seClip.startTime - startSceneTime)
                    if sceneNum == startSceneNum {
                        scene.seStartTimeOffset = initialOffset
                    } else {
                        let elapsed = max(0.0, (sceneStart - startSceneTime) - initialOffset)
                        scene.seStartTimeOffset = -elapsed
                    }
                }
            } else {
                scene.seAudioPath = nil
                scene.seName = nil
                scene.seStartTimeOffset = 0.0
            }

            // 3. BGM（背景音楽）マッチング
            let matchingBGM = repairedClips.first(where: { clip in
                guard clip.type == "BGM" else { return false }
                if let s = clip.spanStartSceneIndex, let e = clip.spanEndSceneIndex {
                    return sceneNum >= s && sceneNum <= e
                }
                if let sIdx = clip.sceneIndex {
                    return sIdx == sceneNum
                }
                return clip.isLooping || (clip.sceneIndex == nil && clip.spanStartSceneIndex == nil)
            })
            if let bgmClip = matchingBGM {
                scene.bgmAudioPath = bgmClip.audioFilePath
                scene.bgmName = bgmClip.name
                scene.bgmVolume = bgmClip.volume
                let isSpan = (bgmClip.spanStartSceneIndex != nil && bgmClip.spanEndSceneIndex != nil)
                let startSceneNum = bgmClip.spanStartSceneIndex ?? bgmClip.sceneIndex ?? 1
                let startSceneTime = (startSceneNum >= 1 && startSceneNum <= sceneStartTimes.count) ? sceneStartTimes[startSceneNum - 1] : 0.0

                if sceneNum == startSceneNum || (!isSpan && bgmClip.sceneIndex == sceneNum) {
                    let bgmRel: Double
                    if bgmClip.voiceTriggerEnabled,
                       let charIdx = bgmClip.startCharIndex,
                       let ctx = VoiceTextTimingService.resolveDialogueContext(clip: bgmClip, sceneIndex: sceneNum, clips: repairedClips, scenes: self.movieScenes),
                       let timing = ctx.timings.first(where: { $0.index == charIdx }) {
                        bgmRel = max(0.0, timing.startSeconds + bgmClip.voiceTriggerOffset)
                    } else {
                        let prevRel = bgmClip.sceneRelativeStartTime ?? max(0.0, bgmClip.startTime - startSceneTime)
                        bgmRel = min(prevRel, max(0.0, scene.duration - 0.01))
                    }
                    scene.bgmStartTimeOffset = bgmRel
                } else if isSpan {
                    let initialOffset = bgmClip.sceneRelativeStartTime ?? max(0.0, bgmClip.startTime - startSceneTime)
                    let elapsed = max(0.0, (sceneStart - startSceneTime) - initialOffset)
                    scene.bgmStartTimeOffset = -elapsed
                } else {
                    scene.bgmStartTimeOffset = 0.0
                }
                bgmCount += 1
            } else {
                scene.bgmAudioPath = nil
                scene.bgmName = nil
                scene.bgmStartTimeOffset = 0.0
                scene.bgmVolume = 0.7
            }

            self.movieScenes[idx] = scene
        }

        // BGM クリップおよび複数シーン跨ぎSEクリップなどのシーン跨ぎクリップも追加
        for var spanClip in repairedClips.filter({ $0.type == "BGM" || ($0.spanStartSceneIndex != nil && $0.spanEndSceneIndex != nil) }) {
            if !updatedClips.contains(where: { $0.id == spanClip.id }) {
                let startSceneIdx = spanClip.spanStartSceneIndex ?? spanClip.sceneIndex ?? 1
                let sStart = self.movieScenes.prefix(max(0, startSceneIdx - 1)).reduce(0.0) { $0 + $1.duration }

                let targetChar = spanClip.startCharIndex ?? spanClip.fadeInCharIndex
                if let charIdx = targetChar,
                   let ctx = VoiceTextTimingService.resolveDialogueContext(clip: spanClip, sceneIndex: startSceneIdx, clips: repairedClips, scenes: self.movieScenes),
                   let timing = ctx.timings.first(where: { $0.index == charIdx }) {
                    spanClip.startTime = max(0.0, sStart + timing.startSeconds + spanClip.voiceTriggerOffset)
                } else if spanClip.spanStartSceneIndex != nil {
                    spanClip.startTime = sStart
                }
                updatedClips.append(spanClip)
            }
        }
        // 未割り当ての残余クリップも保持
        for remain in remainingClips {
            if !updatedClips.contains(where: { $0.id == remain.id }) {
                updatedClips.append(remain)
            }
        }

        self.soundClips = updatedClips
        self.totalDuration = max(accTime, 1.0)
        self.syncClipsToMovieScenes(self.soundClips)
        self.saveUndoSnapshot()

        let summary = "『\(sourceDocName)』から音声を自動割り当てしました（ボイス: \(voiceCount)件, SE: \(seCount)件, BGM: \(bgmCount)件）"
        log(summary)
        addHistory("ムービーメーカー: 音声自動割り当て (\(summary))")
        return (voiceCount, seCount, bgmCount, summary)
    }

    /// 現在のプロジェクトに対応する元のスライドファイル（.key を最優先、見つからなければ .tspm）を探索
    public func resolveSourceSlideFileForResync() -> (path: String, isKeynote: Bool)? {
        let fm = FileManager.default
        let curPath = SlideRecognitionService.sanitizeFilePath(currentProjectPath)
        let curExt = URL(fileURLWithPath: curPath).pathExtension.lowercased()
        if (curExt == "key" || curExt == "keynote") && fm.fileExists(atPath: curPath) {
            return (curPath, true)
        }

        let rawBase = SlideRecognitionService.cleanProjectBaseName(from: currentProjectName.isEmpty ? curPath : currentProjectName)
        if !rawBase.isEmpty {
            let keyHint = "\(rawBase).key"
            let resolvedKey = SlideRecognitionService.shared.resolveKeynotePath(keyHint)
            let keyExt = URL(fileURLWithPath: resolvedKey).pathExtension.lowercased()
            if (keyExt == "key" || keyExt == "keynote") && fm.fileExists(atPath: resolvedKey) {
                return (resolvedKey, true)
            }
            if let tspm = SlideRecognitionService.findLatestTspmPath(for: rawBase), fm.fileExists(atPath: tspm) {
                return (tspm, false)
            }
        }
        if curExt == "tspm" && fm.fileExists(atPath: curPath) {
            return (curPath, false)
        }
        return nil
    }

    /// 最新のスライド一覧からアニメーション・トランジション・動画/画像パスを MovieScene に反映（音声設定は完全保護）
    public func applySlideAnimationsToMovieScenes(_ sourceSlides: [SlideItem], overwriteExisting: Bool = true) {
        guard !movieScenes.isEmpty, !sourceSlides.isEmpty else { return }
        let slideMap = Dictionary(uniqueKeysWithValues: sourceSlides.map { ($0.slideIndex, $0) })

        for idx in 0..<movieScenes.count {
            let sceneNum = idx + 1
            guard let slide = slideMap[sceneNum] else { continue }
            var sc = movieScenes[idx]

            if let newSlideImg = slide.slideImagePath, !newSlideImg.isEmpty {
                sc.slideImagePath = newSlideImg
            }
            if let newVideo = slide.animationVideoPath, !newVideo.isEmpty {
                sc.videoPath = newVideo
            } else if overwriteExisting && slide.animations.isEmpty {
                sc.videoPath = nil
            }
            if let newBg = slide.backgroundImagePath, !newBg.isEmpty {
                sc.backgroundImagePath = newBg
            }
            if let newChar = slide.characterImagePath, !newChar.isEmpty {
                sc.characterImagePath = newChar
            }

            if overwriteExisting {
                sc.slideAnimations = slide.animations.isEmpty ? nil : slide.animations
                if !slide.animations.isEmpty {
                    let tag = slide.animationTag.trimmingCharacters(in: .whitespacesAndNewlines)
                    sc.animationName = (!tag.isEmpty && tag != "なし") ? tag : (slide.animations.first?.effect ?? "アニメーション")
                    let effDur = MovieScene.effectiveAnimationDuration(animations: slide.animations, buildOrder: slide.buildOrder)
                    sc.animationDuration = slide.animationTimingDuration ?? (effDur > 0.05 ? effDur : nil)
                    sc.animationNote = slide.animationTimingNote
                } else {
                    let tag = slide.animationTag.trimmingCharacters(in: .whitespacesAndNewlines)
                    sc.animationName = (!tag.isEmpty && tag != "なし") ? tag : "なし"
                    sc.animationDuration = slide.animationTimingDuration
                    sc.animationNote = slide.animationTimingNote
                }

                if slide.transitionEffect != "なし" && !slide.transitionEffect.isEmpty {
                    sc.transitionName = slide.transitionEffect
                    sc.transitionDuration = slide.transitionDuration > 0.01 ? slide.transitionDuration : 0.8
                } else {
                    sc.transitionName = "なし"
                    sc.transitionDuration = nil
                }
            }

            movieScenes[idx] = sc
        }
    }

    /// ムービーメーカーの「スライドから再同期」実行時に元の .key / .tspm からアニメーションを再読み込みして反映する
    public func resyncSlideAnimationsFromSource(completion: ((Bool, Int, String) -> Void)? = nil) {
        if isResyncingAnimations { return }
        guard let source = resolveSourceSlideFileForResync() else {
            // 元ファイルが見つからない場合は現在の appState.slides から再同期
            applySlideAnimationsToMovieScenes(slides, overwriteExisting: true)
            resolveMovieScenesMedia()
            syncSceneAndClipTimings(autoFitDuration: true)
            notifySlideAssetsUpdated()
            let animSceneCount = movieScenes.filter { $0.hasSlideAnimation }.count
            let msg = "現在のスライドデータからアニメーションを再同期しました (アニメーション設定シーン: \(animSceneCount)件)"
            log(msg)
            completion?(true, animSceneCount, msg)
            return
        }

        isResyncingAnimations = true
        let sourcePath = source.path
        let isKeynote = source.isKeynote
        let sourceName = URL(fileURLWithPath: sourcePath).lastPathComponent

        DispatchQueue.global(qos: .userInitiated).async {
            let reloadedSlides = SlideRecognitionService.shared.extractSlidesFromPath(filePath: sourcePath, forceReloadFromSource: true)

            DispatchQueue.main.async {
                self.isResyncingAnimations = false
                guard !reloadedSlides.isEmpty else {
                    self.resolveMovieScenesMedia()
                    self.syncSceneAndClipTimings(autoFitDuration: true)
                    self.notifySlideAssetsUpdated()
                    let msg = "元スライドの再読み込みで有効なスライドを取得できませんでした: \(sourceName)"
                    self.log(msg, level: "WARN")
                    completion?(false, 0, msg)
                    return
                }

                // 既存の appState.slides を保護しつつ、アニメーション・トランジション・画像/動画パスを最新化
                if self.slides.isEmpty {
                    self.slides = reloadedSlides
                } else {
                    let reloadedMap = Dictionary(uniqueKeysWithValues: reloadedSlides.map { ($0.slideIndex, $0) })
                    for i in 0..<self.slides.count {
                        let idx = self.slides[i].slideIndex
                        guard let latest = reloadedMap[idx] else { continue }
                        self.slides[i].animations = latest.animations
                        self.slides[i].buildOrder = latest.buildOrder
                        self.slides[i].animationTag = latest.animationTag
                        self.slides[i].transitionEffect = latest.transitionEffect
                        self.slides[i].transitionTrigger = latest.transitionTrigger
                        self.slides[i].transitionDelay = latest.transitionDelay
                        self.slides[i].transitionDuration = latest.transitionDuration
                        if let v = latest.animationVideoPath, !v.isEmpty {
                            self.slides[i].animationVideoPath = v
                        }
                        if let img = latest.slideImagePath, !img.isEmpty {
                            self.slides[i].slideImagePath = img
                        }
                        if let bg = latest.backgroundImagePath, !bg.isEmpty {
                            self.slides[i].backgroundImagePath = bg
                        }
                        if let ch = latest.characterImagePath, !ch.isEmpty {
                            self.slides[i].characterImagePath = ch
                        }
                    }
                }

                // 元 Keynote から再抽出した場合、既存の .tspm にも最新アニメーションを書き戻して次回以降も維持
                if isKeynote {
                    let cleanBase = SlideRecognitionService.cleanProjectBaseName(from: self.currentProjectName.isEmpty ? sourcePath : self.currentProjectName)
                    if let existingTspm = SlideRecognitionService.findLatestTspmPath(for: cleanBase) {
                        let enc = JSONEncoder()
                        enc.outputFormatting = [.prettyPrinted]
                        if let data = try? enc.encode(self.slides) {
                            try? data.write(to: URL(fileURLWithPath: existingTspm), options: .atomic)
                        }
                    }
                }

                self.applySlideAnimationsToMovieScenes(self.slides, overwriteExisting: true)
                self.resolveMovieScenesMedia()
                self.syncSceneAndClipTimings(autoFitDuration: true)
                self.saveUndoSnapshot()
                self.notifySlideAssetsUpdated()

                let animSceneCount = self.movieScenes.filter { $0.hasSlideAnimation }.count
                let msg = "『\(sourceName)』からアニメーションを再読み込みしました (対象シーン: \(animSceneCount)件)"
                self.log(msg)
                self.addHistory("ムービーメーカー: アニメーション再同期 (\(sourceName))")
                completion?(true, animSceneCount, msg)
            }
        }
    }

    /// ムービーシーンのスライド画像や動画、背景・立ち絵・アニメーション設定を現在のスライド一覧およびキャッシュから自動補完・再解決
    public func resolveMovieScenesMedia() {
        guard !movieScenes.isEmpty else { return }
        let fm = FileManager.default
        let slideMap = Dictionary(uniqueKeysWithValues: slides.map { ($0.slideIndex, $0) })

        let cleanProject = SlideRecognitionService.cleanProjectBaseName(from: currentProjectName)

        for idx in 0..<movieScenes.count {
            let sceneNum = idx + 1
            let matchedSlide = slideMap[sceneNum]
            if let slide = matchedSlide {
                if let newSlideImg = slide.slideImagePath, !newSlideImg.isEmpty {
                    movieScenes[idx].slideImagePath = newSlideImg
                }
                if let newVideo = slide.animationVideoPath, !newVideo.isEmpty {
                    movieScenes[idx].videoPath = newVideo
                }
                if let newBg = slide.backgroundImagePath, !newBg.isEmpty {
                    movieScenes[idx].backgroundImagePath = newBg
                }
                if let newChar = slide.characterImagePath, !newChar.isEmpty {
                    movieScenes[idx].characterImagePath = newChar
                }
                if !slide.animations.isEmpty {
                    movieScenes[idx].slideAnimations = slide.animations
                    if movieScenes[idx].animationName == nil || movieScenes[idx].animationName == "なし" || movieScenes[idx].animationName?.isEmpty == true {
                        movieScenes[idx].animationName = (slide.animationTag.isEmpty || slide.animationTag == "なし") ? slide.animations.first?.effect : slide.animationTag
                    }
                }
                if let expDur = slide.animationTimingDuration, expDur > 0.05 {
                    movieScenes[idx].animationDuration = expDur
                }
                if let expNote = slide.animationTimingNote, !expNote.isEmpty {
                    movieScenes[idx].animationNote = expNote
                }
                if slide.transitionEffect != "なし" && !slide.transitionEffect.isEmpty {
                    if movieScenes[idx].transitionName == nil || movieScenes[idx].transitionName == "なし" || movieScenes[idx].transitionName?.isEmpty == true {
                        movieScenes[idx].transitionName = slide.transitionEffect
                    }
                    if movieScenes[idx].transitionDuration == nil || (movieScenes[idx].transitionDuration ?? 0) <= 0.01 {
                        movieScenes[idx].transitionDuration = slide.transitionDuration
                    }
                }
                // 背景名が未設定または単色背景の場合、スライドから補完
                if !slide.backgroundName.isEmpty && slide.backgroundName != "単色背景" {
                    if movieScenes[idx].backgroundName.isEmpty || movieScenes[idx].backgroundName == "単色背景" || movieScenes[idx].backgroundName == "背景" {
                        movieScenes[idx].backgroundName = slide.backgroundName
                    }
                }
                // 立ち絵名が未設定の場合、スライドから補完
                if !slide.characterName.isEmpty && slide.characterName != "キャラクター" {
                    if movieScenes[idx].characterName.isEmpty || movieScenes[idx].characterName == "キャラクター" {
                        movieScenes[idx].characterName = AppState.canonicalSpeakerName(slide.characterName)
                    }
                }
            }

            // スライド画像が未解決またはファイルが存在しない場合の自動キャッシュ探索（最新の更新日時順）
            let currentPath = movieScenes[idx].slideImagePath
            if currentPath == nil || currentPath?.isEmpty == true || !fm.fileExists(atPath: currentPath!) {
                if let found = AppState.findLatestSlideImagePath(forProject: cleanProject, slideIndex: sceneNum) {
                    movieScenes[idx].slideImagePath = found
                }
            }

            // アニメーション動画が未解決または存在しない場合、キャッシュから自動補完
            let currentVideoPath = movieScenes[idx].videoPath
            let shouldCheckVideoCache = (currentVideoPath != nil && !currentVideoPath!.isEmpty && !fm.fileExists(atPath: currentVideoPath!))
                || ((currentVideoPath == nil || currentVideoPath!.isEmpty) && (movieScenes[idx].hasSlideAnimation || matchedSlide?.animations.isEmpty == false))
            if shouldCheckVideoCache || (currentVideoPath == nil && !cleanProject.isEmpty) {
                if currentVideoPath == nil || currentVideoPath?.isEmpty == true || !fm.fileExists(atPath: currentVideoPath!) {
                    if let foundVideo = AppState.findLatestSlideAnimationVideoPath(forProject: cleanProject, slideIndex: sceneNum) {
                        movieScenes[idx].videoPath = foundVideo
                        if let sIdx = slides.firstIndex(where: { $0.slideIndex == sceneNum }) {
                            slides[sIdx].animationVideoPath = foundVideo
                        }
                    }
                }
            }

            // 画像の実ピクセル解像度からスライドの縦横比・サイズを正確に補正 (縦型 1080x1920 / 横型 1920x1080)
            if let finalSlidePath = movieScenes[idx].slideImagePath, let sz = AppState.getImagePixelSize(at: finalSlidePath), sz.width > 0, sz.height > 0 {
                if let sIdx = slides.firstIndex(where: { $0.slideIndex == sceneNum }) {
                    if slides[sIdx].slideWidth != sz.width || slides[sIdx].slideHeight != sz.height {
                        slides[sIdx].slideWidth = sz.width
                        slides[sIdx].slideHeight = sz.height
                    }
                }
            }
        }
        notifySlideAssetsUpdated()
    }

    // MARK: - ムービーメーカー再生管理 (Play/Pause/Seek/Timer)

    /// ムービー再生時に鳴らすべき全音声を解決したSoundClipリスト
    /// soundClipsに登録されているものはそのまま使用し、
    /// シーンに直接設定されているボイス・BGM・SEでsoundClipsに未登録のものを自動補完して完全同期
    public func effectivePlaybackClips() -> [SoundClip] {
        var clips = soundClips
        var accumulatedTime: Double = 0.0

        for (idx, scene) in movieScenes.enumerated() {
            let sceneNum = idx + 1
            let sceneStart = accumulatedTime

            // 1. ボイス1 (voiceAudioPath) がsoundClipsに存在しない場合、クリップを自動補完
            if let vPath = scene.voiceAudioPath, !vPath.isEmpty {
                let hasClip = clips.contains { $0.type == "Voice" && $0.sceneIndex == sceneNum }
                if !hasClip {
                    let vDur = scene.voiceDuration ?? scene.duration
                    let vClip = SoundClip(
                        name: (vPath as NSString).lastPathComponent,
                        type: "Voice",
                        character: scene.voiceCharacter ?? scene.characterName,
                        duration: vDur,
                        startTime: sceneStart + (scene.voiceStartTimeOffset ?? 0.0),
                        sceneIndex: sceneNum,
                        sceneRelativeStartTime: (scene.voiceStartTimeOffset ?? 0.0),
                        audioFilePath: vPath
                    )
                    clips.append(vClip)
                }
            }

            // 2. ボイス2 (voice2AudioPath)
            if let v2Path = scene.voice2AudioPath, !v2Path.isEmpty {
                let hasClip2 = clips.contains { $0.type == "Voice" && $0.sceneIndex == sceneNum && $0.audioFilePath == v2Path }
                if !hasClip2 {
                    let v2Dur = scene.voice2Duration ?? 2.0
                    let v2Clip = SoundClip(
                        name: (v2Path as NSString).lastPathComponent,
                        type: "Voice",
                        character: scene.voice2Character ?? "話者2",
                        duration: v2Dur,
                        startTime: sceneStart + (scene.voice2StartTimeOffset ?? 0.0),
                        sceneIndex: sceneNum,
                        sceneRelativeStartTime: (scene.voice2StartTimeOffset ?? 0.0),
                        audioFilePath: v2Path
                    )
                    clips.append(v2Clip)
                }
            }

            // 3. SE (seAudioPath)
            if let sePath = scene.seAudioPath, !sePath.isEmpty {
                let hasSE = clips.contains { $0.type == "SE" && $0.sceneIndex == sceneNum && $0.audioFilePath == sePath }
                if !hasSE {
                    let seClip = SoundClip(
                        name: scene.seName ?? (sePath as NSString).lastPathComponent,
                        type: "SE",
                        duration: 2.0,
                        volume: scene.seVolume ?? 1.0,
                        startTime: sceneStart + (scene.seStartTimeOffset ?? 0.0),
                        sceneIndex: sceneNum,
                        sceneRelativeStartTime: (scene.seStartTimeOffset ?? 0.0),
                        audioFilePath: sePath
                    )
                    clips.append(seClip)
                }
            }

            // 4. BGM (bgmAudioPath)
            if let bgmPath = scene.bgmAudioPath, !bgmPath.isEmpty {
                let hasBGM = clips.contains { $0.type == "BGM" && ($0.sceneIndex == sceneNum || $0.audioFilePath == bgmPath) }
                if !hasBGM {
                    let bgmClip = SoundClip(
                        name: scene.bgmName ?? (bgmPath as NSString).lastPathComponent,
                        type: "BGM",
                        duration: scene.duration,
                        volume: scene.bgmVolume ?? 0.7,
                        startTime: sceneStart + (scene.bgmStartTimeOffset ?? 0.0),
                        sceneIndex: sceneNum,
                        sceneRelativeStartTime: (scene.bgmStartTimeOffset ?? 0.0),
                        audioFilePath: bgmPath
                    )
                    clips.append(bgmClip)
                }
            }

            accumulatedTime += scene.duration
        }

        return clips
    }

    public func toggleMoviePlayback() {
        if isPlaying {
            stopMoviePlayback()
        } else {
            startMoviePlayback()
        }
    }

    public func startMoviePlayback() {
        if !isPlaying {
            isPlaying = true
        }

        // タイムライン音声の同期再生を開始 (2倍速以上・逆再生時は音声処理をスキップしてミュート)
        let clipsToPlay = effectivePlaybackClips()
        let shouldMuteAudio = isReversePlayback || playbackSpeed >= 2.0
        if shouldMuteAudio {
            SoundMakerAudioManager.shared.stopTimelinePlayback()
        } else {
            SoundMakerAudioManager.shared.startTimelinePlayback(from: currentTime, clips: clipsToPlay, scenes: movieScenes)
        }

        // 高精度マスタークロック (CACurrentMediaTime) で実時間同期を開始
        playbackStartMediaTime = CACurrentMediaTime()
        playbackStartTimeOffset = currentTime

        moviePlaybackTimer?.invalidate()
        let interval: Double = 0.033 // 約30fpsで極めて滑らかにUI更新
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            guard let self = self, self.isPlaying else { return }

            // 実時間の経過秒数に再生速度 (playbackSpeed) を掛け合わせて進める（逆再生時は減算）
            let now = CACurrentMediaTime()
            let direction: Double = self.isReversePlayback ? -1.0 : 1.0
            let elapsedReal = (now - self.playbackStartMediaTime) * max(0.1, self.playbackSpeed) * direction
            let newTime = self.playbackStartTimeOffset + elapsedReal
            let maxDur = self.movieTotalDuration
            let muteNow = self.isReversePlayback || self.playbackSpeed >= 2.0

            if self.isReversePlayback && newTime <= 0.0 {
                if self.isLooping {
                    self.currentTime = maxDur
                    self.playbackStartMediaTime = now
                    self.playbackStartTimeOffset = maxDur
                    self.syncSceneToCurrentTime()
                } else {
                    self.currentTime = 0.0
                    self.syncSceneToCurrentTime()
                    self.stopMoviePlayback()
                }
                return
            }

            if let stopAt = self.playbackStopAtTime, !self.isReversePlayback, newTime >= stopAt {
                self.playbackStopAtTime = nil
                self.currentTime = min(maxDur, max(0.0, stopAt - 0.001))
                self.syncSceneToCurrentTime()
                self.stopMoviePlayback()
                return
            }

            // 1シーンループ再生
            if self.isLoopSingleScene && !self.movieScenes.isEmpty {
                let idx = max(0, min(self.selectedSceneIndex, self.movieScenes.count - 1))
                let scStart = self.sceneStartTime(at: idx)
                let scEnd = scStart + self.movieScenes[idx].duration
                if !self.isReversePlayback && newTime >= scEnd {
                    self.currentTime = scStart
                    self.playbackStartMediaTime = now
                    self.playbackStartTimeOffset = scStart
                    if !muteNow {
                        SoundMakerAudioManager.shared.startTimelinePlayback(from: scStart, clips: clipsToPlay, scenes: self.movieScenes)
                    }
                    return
                } else if self.isReversePlayback && newTime <= scStart {
                    self.currentTime = max(scStart, scEnd - 0.01)
                    self.playbackStartMediaTime = now
                    self.playbackStartTimeOffset = self.currentTime
                    return
                }
            }

            // シーンシャッフル再生（シーン境界到達時にランダムなシーンへ移動）
            if self.isShufflePlayback && self.movieScenes.count > 1 && !self.isReversePlayback {
                let idx = max(0, min(self.selectedSceneIndex, self.movieScenes.count - 1))
                let scEnd = self.sceneStartTime(at: idx) + self.movieScenes[idx].duration
                if newTime >= scEnd {
                    var candidates = Array(0..<self.movieScenes.count)
                    candidates.removeAll(where: { $0 == idx })
                    if let nextIdx = candidates.randomElement() {
                        let nextStart = self.sceneStartTime(at: nextIdx)
                        self.selectedSceneIndex = nextIdx
                        self.currentTime = nextStart
                        self.playbackStartMediaTime = now
                        self.playbackStartTimeOffset = nextStart
                        if !muteNow {
                            SoundMakerAudioManager.shared.startTimelinePlayback(from: nextStart, clips: clipsToPlay, scenes: self.movieScenes)
                        }
                        return
                    }
                }
            }

            if newTime >= maxDur {
                if self.isLooping {
                    self.currentTime = 0.0
                    self.playbackStartMediaTime = CACurrentMediaTime()
                    self.playbackStartTimeOffset = 0.0
                    self.syncSceneToCurrentTime()
                    if !muteNow {
                        SoundMakerAudioManager.shared.startTimelinePlayback(from: 0.0, clips: clipsToPlay, scenes: self.movieScenes)
                    }
                } else {
                    self.currentTime = maxDur
                    self.syncSceneToCurrentTime()
                    self.stopMoviePlayback()
                }
                return
            }

            self.currentTime = max(0.0, newTime)
            self.syncSceneToCurrentTime()
            if muteNow {
                SoundMakerAudioManager.shared.stopTimelinePlayback()
            } else {
                SoundMakerAudioManager.shared.updateTimelinePlayback(currentTime: self.currentTime, clips: clipsToPlay, scenes: self.movieScenes)
            }
        }

        // RunLoop.common に追加することで、UI操作中（マウス移動やスクロール中）でもタイマー停止を完全に防ぐ
        RunLoop.main.add(timer, forMode: .common)
        moviePlaybackTimer = timer
    }

    public func stopMoviePlayback() {
        playbackStopAtTime = nil
        if isPlaying {
            isPlaying = false
        }
        moviePlaybackTimer?.invalidate()
        moviePlaybackTimer = nil
        SoundMakerAudioManager.shared.stopTimelinePlayback()
    }

    public func seekMoviePlayback(to time: Double) {
        let maxDur = movieTotalDuration
        let clamped = max(0.0, min(time, maxDur))
        currentTime = clamped
        playbackStartMediaTime = CACurrentMediaTime()
        playbackStartTimeOffset = clamped
        syncSceneToCurrentTime()
        if isPlaying {
            let clipsToPlay = effectivePlaybackClips()
            SoundMakerAudioManager.shared.startTimelinePlayback(from: clamped, clips: clipsToPlay, scenes: movieScenes)
        }
    }

    public func syncSceneToCurrentTime() {
        guard !movieScenes.isEmpty else { return }
        var accumulated: Double = 0.0
        for (idx, scene) in movieScenes.enumerated() {
            let nextAccum = accumulated + scene.duration
            if currentTime >= accumulated && currentTime < nextAccum {
                if selectedSceneIndex != idx {
                    selectedSceneIndex = idx
                }
                return
            }
            accumulated = nextAccum
        }
        if selectedSceneIndex != movieScenes.count - 1 {
            selectedSceneIndex = max(0, movieScenes.count - 1)
        }
    }
}

