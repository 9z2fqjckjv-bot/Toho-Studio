import SwiftUI
import AVFoundation
import AppKit

// MARK: - アニメーション変換値

/// スライド / レイヤーに適用するアニメーション変換値（オフセットはキャンバス幅・高さに対する比率）
public struct MovieAnimationTransform: Equatable {
    public var scale: CGFloat = 1.0
    public var rotation: Double = 0.0
    public var offsetX: CGFloat = 0.0
    public var offsetY: CGFloat = 0.0
    public var opacity: Double = 1.0
    public var irisProgress: CGFloat? = nil

    public init(scale: CGFloat = 1.0, rotation: Double = 0.0, offsetX: CGFloat = 0.0, offsetY: CGFloat = 0.0, opacity: Double = 1.0, irisProgress: CGFloat? = nil) {
        self.scale = scale
        self.rotation = rotation
        self.offsetX = offsetX
        self.offsetY = offsetY
        self.opacity = opacity
        self.irisProgress = irisProgress
    }

    public static let identity = MovieAnimationTransform()
}

/// シーントランジションの種類
public enum MovieTransitionKind: String {
    case none, crossDissolve, fadeBlack, fadeWhite, wipe, slide, push, zoom, flip
}

// MARK: - アニメーション・トランジション計算エンジン（プレビュー / 全画面再生 / 書き出しで共通利用）

public enum MovieAnimationEngine {

    /// シーンに適用すべきアニメーション一覧を解決（シーン保持 → スライド → animationName からの合成の順）
    public static func resolvedAnimations(scene: MovieScene, slide: SlideItem?) -> [SlideAnimationItem] {
        if let anims = scene.slideAnimations, !anims.isEmpty { return anims.sorted { $0.order < $1.order } }
        if let anims = slide?.animations, !anims.isEmpty { return anims.sorted { $0.order < $1.order } }
        if let name = scene.animationName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty, name != "なし", name != "アニメーション" {
            let dur = min(max(0.4, scene.animationDuration ?? 1.2), max(0.4, scene.duration))
            let kind = inferKind(effect: name)
            return [SlideAnimationItem(targetObjectName: "スライド全体", animationKind: kind, effect: name, duration: dur, order: 1)]
        }
        return []
    }

    public static func normalizedKind(_ rawKind: String, effect: String) -> String {
        let k = rawKind.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if k == "in" || k == "buildin" { return "in" }
        if k == "out" || k == "buildout" { return "out" }
        if k == "action" { return "action" }
        return inferKind(effect: effect)
    }

    public static func inferKind(effect: String) -> String {
        let e = effect.lowercased()
        if e.contains("アウト") || e.contains("out") || e.contains("消") || e.contains("退場") { return "out" }
        if e.contains("イン") || e.contains("in") || e.contains("出現") || e.contains("登場") || e.contains("ディゾルブ") || e.contains("ポップ") { return "in" }
        return "action"
    }

    private static func easeOutCubic(_ p: Double) -> Double { 1.0 - pow(1.0 - p, 3) }
    private static func easeInOut(_ p: Double) -> Double { p < 0.5 ? 4 * p * p * p : 1 - pow(-2 * p + 2, 3) / 2 }

    /// 各アニメーションの開始時刻（ビルド順の同時実行・ビルドアウトのシーン末尾配置に対応）
    public static func schedule(_ anims: [SlideAnimationItem], buildOrder: [BuildOrderItem] = [], sceneDuration: Double? = nil) -> [(item: SlideAnimationItem, start: Double, duration: Double)] {
        var cursor = 0.0
        var lastStart = 0.0
        var raw: [(item: SlideAnimationItem, start: Double, duration: Double, kind: String)] = []
        for (i, a) in anims.enumerated() {
            let bo = buildOrder.first(where: { $0.order == a.order })
                ?? (i < buildOrder.count ? buildOrder[i] : nil)
            let trigger = bo?.trigger ?? (i == 0 ? "クリック時" : "前のアニメーションの後")
            let delay = max(0.0, bo?.delay ?? 0.0)
            let d = max(0.05, a.duration)
            let st: Double
            if trigger.contains("同時") && i > 0 {
                st = lastStart + delay
            } else {
                st = cursor + delay
            }
            let k = normalizedKind(a.animationKind, effect: a.effect)
            raw.append((a, st, d, k))
            lastStart = st
            cursor = max(cursor, st + d)
        }

        // すべてがビルドアウト（消える演出）で、かつシーン長が指定されている場合は、
        // シーン冒頭から消えて真っ黒にならないようシーン末尾に向けて再生するようシフトする
        if let sd = sceneDuration, sd > 0.1, !raw.isEmpty, raw.allSatisfy({ $0.kind == "out" }) {
            let totalOut = raw.map { $0.start + $0.duration }.max() ?? 0.0
            if totalOut > 0.05 {
                let shift = max(0.0, sd - totalOut)
                // シーン尺がビルドアウト尺より短い場合は自然にスケールして末尾で消える
                let scale = totalOut > sd ? (sd / totalOut) : 1.0
                return raw.map { entry in
                    (entry.item, shift + entry.start * scale, max(0.2, entry.duration * scale))
                }
            }
        }
        return raw.map { ($0.item, $0.start, $0.duration) }
    }

    /// 指定時刻のアニメーション変換値
    public static func transform(for anims: [SlideAnimationItem], time t: Double, buildOrder: [BuildOrderItem] = [], sceneDuration: Double? = nil) -> MovieAnimationTransform {
        guard !anims.isEmpty else { return .identity }
        var tr = MovieAnimationTransform()
        for entry in schedule(anims, buildOrder: buildOrder, sceneDuration: sceneDuration) {
            let a = entry.item
            let rawP = (t - entry.start) / entry.duration
            let p = min(1.0, max(0.0, rawP))
            let kind = normalizedKind(a.animationKind, effect: a.effect)
            let e = a.effect

            // 開始前: 「イン」系は非表示のまま待機
            if rawP < 0 {
                if kind == "in" { tr.opacity *= 0.0 }
                continue
            }
            // 終了後: 「アウト」系は非表示を維持
            if rawP > 1 && kind == "out" {
                tr.opacity *= 0.0
                continue
            }
            if rawP > 1 { continue }

            if e.contains("アイリス") || e.lowercased().contains("iris") {
                if kind == "in" {
                    tr.irisProgress = CGFloat(easeOutCubic(p))
                } else {
                    tr.irisProgress = CGFloat(max(0.0, 1.0 - easeInOut(p)))
                }
            } else if e.contains("バウンス") || e.lowercased().contains("bounce") || e.contains("跳") {
                let count = Double(max(1, a.bounceCount ?? 3))
                let decay = (a.decay ?? true) ? (1.0 - p) : 1.0
                tr.offsetY += -CGFloat(abs(sin(p * .pi * count)) * 0.08 * decay)
                if kind == "in" { tr.opacity *= min(1.0, p * 4.0) }
            } else if e.contains("回転") || e.lowercased().contains("rotat") || e.contains("スピン") {
                let angle = a.rotationAngle ?? 360.0
                let count = Double(max(1, a.rotationCount ?? 1))
                let dir: Double = (a.rotationDirection?.contains("反") == true || a.rotationDirection?.lowercased().contains("counter") == true) ? -1 : 1
                tr.rotation += dir * angle * count * easeInOut(p)
                if kind == "in" { tr.opacity *= p; tr.scale *= CGFloat(0.5 + 0.5 * p) }
                if kind == "out" { tr.opacity *= (1 - p); tr.scale *= CGFloat(1.0 - 0.5 * p) }
            } else if e.contains("ズームイン") || e.contains("拡大") || e.lowercased().contains("zoom in") {
                if kind == "out" {
                    tr.scale *= CGFloat(1.0 + 0.6 * p); tr.opacity *= (1 - p)
                } else if kind == "in" {
                    tr.scale *= CGFloat(0.6 + 0.4 * easeOutCubic(p)); tr.opacity *= p
                } else {
                    tr.scale *= CGFloat(1.0 + 0.15 * sin(p * .pi))
                }
            } else if e.contains("ズームアウト") || e.contains("縮小") || e.lowercased().contains("zoom out") {
                if kind == "in" {
                    tr.scale *= CGFloat(1.4 - 0.4 * easeOutCubic(p)); tr.opacity *= p
                } else {
                    tr.scale *= CGFloat(1.0 - 0.4 * p); if kind == "out" { tr.opacity *= (1 - p) }
                }
            } else if e.contains("スライド") || e.contains("ムーブ") || e.contains("移動") || e.contains("プッシュ") || e.contains("フライ") || e.lowercased().contains("slide") || e.lowercased().contains("fly") {
                let fromRight = e.contains("右")
                let fromTop = e.contains("上")
                let fromBottom = e.contains("下")
                let q = easeOutCubic(p)
                if kind == "out" {
                    if fromTop { tr.offsetY += -CGFloat(q) } else if fromBottom { tr.offsetY += CGFloat(q) } else { tr.offsetX += CGFloat(fromRight ? q : -q) }
                } else {
                    let rem = 1 - q
                    if fromTop { tr.offsetY += -CGFloat(rem) } else if fromBottom { tr.offsetY += CGFloat(rem) } else { tr.offsetX += CGFloat(fromRight ? rem : -rem) }
                }
            } else if e.contains("ポップ") || e.lowercased().contains("pop") {
                let s = p < 0.7 ? (p / 0.7) * 1.15 : 1.15 - 0.15 * ((p - 0.7) / 0.3)
                tr.scale *= CGFloat(max(0.01, s)); tr.opacity *= min(1.0, p * 3)
            } else if e.contains("振動") || e.contains("シェイク") || e.contains("揺") || e.lowercased().contains("shake") || e.contains("ジグル") {
                tr.offsetX += CGFloat(sin(p * .pi * 14) * 0.02 * (1 - p))
                tr.rotation += sin(p * .pi * 10) * 3.0 * (1 - p)
            } else if e.contains("点滅") || e.lowercased().contains("blink") || e.contains("フラッシュ") {
                tr.opacity *= (sin(p * .pi * 8) > 0 ? 1.0 : 0.25)
            } else if e.contains("パルス") || e.lowercased().contains("pulse") || e.contains("鼓動") {
                tr.scale *= CGFloat(1.0 + 0.08 * sin(p * .pi * 4))
            } else if kind == "out" || e.contains("フェードアウト") || e.contains("消去") {
                tr.opacity *= (1 - p)
            } else {
                // フェードイン / ディゾルブ / 出現 / その他「イン」系の既定動作
                if kind == "in" { tr.opacity *= easeInOut(p) }
            }
        }
        tr.opacity = max(0.0, min(1.0, tr.opacity))
        return tr
    }

    /// トランジション名から種類を判定
    public static func transitionKind(name: String?) -> MovieTransitionKind {
        guard let n = name?.trimmingCharacters(in: .whitespacesAndNewlines), !n.isEmpty, n != "なし" else { return .none }
        let l = n.lowercased()
        if n.contains("黒") || l.contains("black") { return .fadeBlack }
        if n.contains("白") || l.contains("white") { return .fadeWhite }
        if n.contains("ワイプ") || l.contains("wipe") || n.contains("ドア") || n.contains("ブラインド") { return .wipe }
        if n.contains("プッシュ") || l.contains("push") || n.contains("押し出し") { return .push }
        if n.contains("スライド") || n.contains("移動") || n.contains("ムーブ") || l.contains("slide") || l.contains("move") || n.contains("カバー") { return .slide }
        if n.contains("ズーム") || n.contains("拡大") || l.contains("zoom") || n.contains("縮小") { return .zoom }
        if n.contains("フリップ") || n.contains("回転") || n.contains("キューブ") || l.contains("flip") || l.contains("cube") || n.contains("反転") || n.contains("スワップ") { return .flip }
        return .crossDissolve
    }

    public static func transitionDuration(scene: MovieScene) -> Double {
        let raw = scene.transitionDuration ?? 0.8
        return min(max(0.2, raw), max(0.2, scene.duration * 0.5), 3.0)
    }
}

// MARK: - メディア解決＆キャッシュ（毎フレームの画像再読み込みや全ディレクトリ探索を防止）

public final class MovieMediaCache {
    public static let shared = MovieMediaCache()
    private let lock = NSLock()
    private var images: [String: (Date, NSImage)] = [:]
    private var namedLookups: [String: String] = [:]
    private var namedMisses: Set<String> = []
    private var videoDurations: [String: Double] = [:]
    private var posters: [String: NSImage] = [:]

    public func invalidate() {
        lock.lock(); defer { lock.unlock() }
        images.removeAll(); namedLookups.removeAll(); namedMisses.removeAll(); posters.removeAll(); videoDurations.removeAll()
    }

    public func image(at path: String?) -> NSImage? {
        guard let p = path, !p.isEmpty else { return nil }
        let fm = FileManager.default
        guard fm.fileExists(atPath: p) else { return nil }
        let mod = (try? fm.attributesOfItem(atPath: p)[.modificationDate] as? Date) ?? Date.distantPast
        lock.lock()
        if let cached = images[p], cached.0 == mod { lock.unlock(); return cached.1 }
        lock.unlock()
        guard let img = AppState.loadFreshImage(from: p) else { return nil }
        lock.lock(); images[p] = (mod, img); lock.unlock()
        return img
    }

    public func videoDuration(at path: String) -> Double {
        lock.lock()
        if let d = videoDurations[path] { lock.unlock(); return d }
        lock.unlock()
        let sec = CMTimeGetSeconds(AVURLAsset(url: URL(fileURLWithPath: path)).duration)
        let d = (sec.isFinite && sec > 0) ? sec : 0.0
        lock.lock(); videoDurations[path] = d; lock.unlock()
        return d
    }

    /// 動画の最終フレーム（トランジション時の前シーン表示用）
    public func poster(forVideo path: String) -> NSImage? {
        lock.lock()
        if let p = posters[path] { lock.unlock(); return p }
        lock.unlock()
        let asset = AVURLAsset(url: URL(fileURLWithPath: path))
        let gen = AVAssetImageGenerator(asset: asset)
        gen.appliesPreferredTrackTransform = true
        gen.requestedTimeToleranceBefore = CMTime(seconds: 0.5, preferredTimescale: 600)
        gen.requestedTimeToleranceAfter = .zero
        let dur = videoDuration(at: path)
        let t = CMTime(seconds: max(0.0, dur - 0.1), preferredTimescale: 600)
        guard let cg = try? gen.copyCGImage(at: t, actualTime: nil) else { return nil }
        let img = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        lock.lock(); posters[path] = img; lock.unlock()
        return img
    }

    /// 名前ベースでの素材画像探索（結果をキャッシュ）
    public func namedImage(name: String?, subfolder: String?) -> NSImage? {
        guard let targetName = name, !targetName.isEmpty else { return nil }
        let key = "\(subfolder ?? "")|\(targetName)"
        lock.lock()
        if let hit = namedLookups[key] { lock.unlock(); return image(at: hit) }
        if namedMisses.contains(key) { lock.unlock(); return nil }
        lock.unlock()

        let fm = FileManager.default
        let cleanName = targetName.replacingOccurrences(of: ".png", with: "").replacingOccurrences(of: ".jpg", with: "").replacingOccurrences(of: ".jpeg", with: "")
        let bases = [
            "/Volumes/ZSSD/GitHub/repository/TohoStudio/Documents/動画用",
            "/Volumes/ZSSD/GitHub/repository/TohoStudio/動画用"
        ]
        for base in bases {
            let dir = subfolder != nil ? (base as NSString).appendingPathComponent(subfolder!) : base
            guard fm.fileExists(atPath: dir), let en = fm.enumerator(atPath: dir) else { continue }
            for case let file as String in en {
                let lower = file.lowercased()
                guard lower.hasSuffix(".png") || lower.hasSuffix(".jpg") || lower.hasSuffix(".jpeg") else { continue }
                if file.contains(targetName) || file.contains(cleanName) {
                    let full = (dir as NSString).appendingPathComponent(file)
                    lock.lock(); namedLookups[key] = full; lock.unlock()
                    return image(at: full)
                }
            }
        }
        lock.lock(); namedMisses.insert(key); lock.unlock()
        return nil
    }
}

public struct MovieResolvedSceneMedia {
    public var videoPath: String?
    public var slideImage: NSImage?
    public var bgImage: NSImage?
    public var charImage: NSImage?
}

public enum MovieSceneMediaResolver {
    public static func resolve(scene: MovieScene, index: Int, appState: AppState) -> MovieResolvedSceneMedia {
        let fm = FileManager.default
        let slideIndex = index + 1
        let matchedSlide = appState.slides.first(where: { $0.slideIndex == slideIndex })

        var videoPath = scene.videoPath
        if videoPath == nil || videoPath?.isEmpty == true || !fm.fileExists(atPath: videoPath!) {
            if let v = matchedSlide?.animationVideoPath, fm.fileExists(atPath: v) {
                videoPath = v
            } else {
                videoPath = nil
            }
        }

        var slideImg: NSImage? = nil
        if let msPath = matchedSlide?.slideImagePath, fm.fileExists(atPath: msPath) {
            slideImg = MovieMediaCache.shared.image(at: msPath)
        } else if let scPath = scene.slideImagePath, fm.fileExists(atPath: scPath) {
            slideImg = MovieMediaCache.shared.image(at: scPath)
        }

        let bgPath = scene.backgroundImagePath ?? matchedSlide?.backgroundImagePath
        let bgImg = MovieMediaCache.shared.image(at: bgPath)
            ?? MovieMediaCache.shared.namedImage(name: !scene.backgroundName.isEmpty ? scene.backgroundName : matchedSlide?.backgroundName, subfolder: "背景")
        let charPath = scene.characterImagePath ?? matchedSlide?.characterImagePath
        let charImg = MovieMediaCache.shared.image(at: charPath)
            ?? MovieMediaCache.shared.namedImage(name: !scene.characterName.isEmpty ? scene.characterName : matchedSlide?.characterName, subfolder: "キャラクター")

        return MovieResolvedSceneMedia(videoPath: videoPath, slideImage: slideImg, bgImage: bgImg, charImage: charImg)
    }
}

// MARK: - タイムライン同期動画プレイヤー（再生/一時停止/シーク/倍速をムービーメーカーの再生ヘッドと完全同期）

public final class MoviePlayerLayerView: NSView {
    public let playerLayer = AVPlayerLayer()

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer = CALayer()
        layer?.backgroundColor = NSColor.black.cgColor
        playerLayer.videoGravity = .resizeAspect
        layer?.addSublayer(playerLayer)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    public override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playerLayer.frame = bounds
        CATransaction.commit()
    }
}

public struct MovieSyncedVideoPlayerView: NSViewRepresentable {
    public let videoPath: String
    public let sceneRelativeTime: Double
    public let isPlaying: Bool
    public let playbackRate: Double

    public init(videoPath: String, sceneRelativeTime: Double, isPlaying: Bool, playbackRate: Double) {
        self.videoPath = videoPath
        self.sceneRelativeTime = sceneRelativeTime
        self.isPlaying = isPlaying
        self.playbackRate = playbackRate
    }

    public final class Coordinator {
        var path: String = ""
        var player: AVPlayer?
        var duration: Double = 0
        var lastSeekTarget: Double = -1

        func configure(path: String, view: MoviePlayerLayerView) {
            guard path != self.path || player == nil else { return }
            self.path = path
            player?.pause()
            let p = AVPlayer(url: URL(fileURLWithPath: path))
            p.isMuted = true // 音声はタイムライン（SoundMaker）側で再生し二重再生を防止
            p.actionAtItemEnd = .pause
            p.automaticallyWaitsToMinimizeStalling = false
            view.playerLayer.player = p
            player = p
            duration = MovieMediaCache.shared.videoDuration(at: path)
            lastSeekTarget = -1
        }

        func sync(rel: Double, playing: Bool, rate: Double) {
            guard let p = player else { return }
            let endHold = max(0.0, duration - 0.04)
            let target = duration > 0 ? min(max(0.0, rel), endHold) : max(0.0, rel)
            let current = CMTimeGetSeconds(p.currentTime())
            let finished = duration > 0 && rel >= endHold

            if playing && !finished {
                let r = Float(max(0.25, min(4.0, rate)))
                if abs((current.isFinite ? current : 0) - target) > 0.3 {
                    p.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
                }
                if p.rate != r { p.rate = r }
            } else {
                if p.rate != 0 { p.pause() }
                // 一時停止中・アニメーション終了後は該当フレーム（終了後は最終フレーム）で静止
                if abs(target - lastSeekTarget) > 0.03 || abs((current.isFinite ? current : 0) - target) > 0.05 {
                    lastSeekTarget = target
                    p.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
                }
            }
        }

        func teardown() {
            player?.pause()
            player = nil
        }
    }

    public func makeCoordinator() -> Coordinator { Coordinator() }

    public func makeNSView(context: Context) -> MoviePlayerLayerView {
        let v = MoviePlayerLayerView(frame: .zero)
        context.coordinator.configure(path: videoPath, view: v)
        context.coordinator.sync(rel: sceneRelativeTime, playing: isPlaying, rate: playbackRate)
        return v
    }

    public func updateNSView(_ nsView: MoviePlayerLayerView, context: Context) {
        context.coordinator.configure(path: videoPath, view: nsView)
        context.coordinator.sync(rel: sceneRelativeTime, playing: isPlaying, rate: playbackRate)
    }

    public static func dismantleNSView(_ nsView: MoviePlayerLayerView, coordinator: Coordinator) {
        coordinator.teardown()
        nsView.playerLayer.player = nil
    }
}

// MARK: - アニメーション・トランジション反映シーンキャンバス（通常プレビュー / 全画面再生で共通）

public struct MovieAnimatedSceneCanvas: View {
    @ObservedObject var appState: AppState
    public let sceneIndex: Int
    public let aspectRatio: CGFloat

    public init(appState: AppState = AppState.shared, sceneIndex: Int, aspectRatio: CGFloat) {
        self.appState = appState
        self.sceneIndex = sceneIndex
        self.aspectRatio = aspectRatio
    }

    /// 再生ヘッドが当該シーン内にある場合のシーン相対時刻（それ以外は nil = 静止表示）
    private var relativeTime: Double? {
        guard let info = appState.currentScenePlaybackInfo(), info.sceneIndex == sceneIndex else { return nil }
        if !appState.isPlaying && info.sceneRelativeTime < 0.02 { return nil }
        return info.sceneRelativeTime
    }

    public var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack {
                Color.black
                if sceneIndex >= 0 && sceneIndex < appState.movieScenes.count {
                    let scene = appState.movieScenes[sceneIndex]
                    let rel = relativeTime
                    let tKind = MovieAnimationEngine.transitionKind(name: scene.transitionName)
                    let tDur = MovieAnimationEngine.transitionDuration(scene: scene)
                    let inTransition = tKind != .none && sceneIndex > 0 && rel != nil && rel! < tDur
                    let tp = inTransition ? min(1.0, max(0.0, rel! / tDur)) : 1.0

                    if inTransition {
                        sceneLayer(index: sceneIndex - 1, rel: nil, size: size, isLive: false)
                            .modifier(TransitionOutgoingModifier(kind: tKind, progress: tp, size: size))
                    }
                    sceneLayer(index: sceneIndex, rel: rel, size: size, isLive: true)
                        .modifier(TransitionIncomingModifier(kind: tKind, progress: tp, size: size, active: inTransition))

                    if inTransition && (tKind == .fadeBlack || tKind == .fadeWhite) {
                        (tKind == .fadeBlack ? Color.black : Color.white)
                            .opacity(1.0 - abs(2 * tp - 1))
                            .allowsHitTesting(false)
                    }
                }
            }
            .frame(width: size.width, height: size.height)
            .clipped()
        }
        .aspectRatio(aspectRatio, contentMode: .fit)
    }

    @ViewBuilder
    private func sceneLayer(index: Int, rel: Double?, size: CGSize, isLive: Bool) -> some View {
        if index >= 0 && index < appState.movieScenes.count {
            let scene = appState.movieScenes[index]
            let media = MovieSceneMediaResolver.resolve(scene: scene, index: index, appState: appState)
            let matchedSlide = appState.slides.first(where: { $0.slideIndex == index + 1 })
            let anims = MovieAnimationEngine.resolvedAnimations(scene: scene, slide: matchedSlide)

            let canRenderNatively = media.slideImage != nil && !anims.isEmpty && anims.allSatisfy { a in
                let e = a.effect.lowercased()
                return e.contains("アイリス") || e.contains("iris") || e.contains("フェード") || e.contains("fade")
                    || e.contains("ディゾルブ") || e.contains("バウンス") || e.contains("回転")
                    || e.contains("ズーム") || e.contains("スライド") || e.contains("ポップ")
                    || e.contains("振動") || e.contains("点滅") || e.contains("パルス")
            }
            let useNativeSlideAnim: Bool = {
                guard canRenderNatively else { return false }
                guard let vPath = media.videoPath else { return true }
                // Keynoteの録画動画(.m4v)が待機黒画面等で実効アニメ尺より1.4倍以上長い場合や、ビルドアウト主体の場合は高解像度スライド＋ネイティブアニメを優先
                let vDur = MovieMediaCache.shared.videoDuration(at: vPath)
                let effAnimDur = MovieScene.effectiveAnimationDuration(animations: anims, buildOrder: matchedSlide?.buildOrder ?? [])
                if anims.allSatisfy({ MovieAnimationEngine.normalizedKind($0.animationKind, effect: $0.effect) == "out" }) {
                    return true
                }
                return vDur > effAnimDur * 1.4
            }()

            if !useNativeSlideAnim, let vPath = media.videoPath {
                // Keynoteアニメーション記録動画: 動画そのものがアニメーションのため追加変換は行わず再生ヘッドと同期
                if isLive {
                    MovieSyncedVideoPlayerView(
                        videoPath: vPath,
                        sceneRelativeTime: rel ?? 0.0,
                        isPlaying: appState.isPlaying && rel != nil,
                        playbackRate: appState.playbackSpeed
                    )
                    .id(vPath)
                } else if let poster = media.slideImage ?? MovieMediaCache.shared.poster(forVideo: vPath) {
                    Image(nsImage: poster).resizable().aspectRatio(contentMode: .fit)
                } else {
                    Color.black
                }
            } else if let slideImg = media.slideImage {
                let bo = matchedSlide?.buildOrder ?? []
                let tr = (rel != nil) ? MovieAnimationEngine.transform(for: anims, time: rel!, buildOrder: bo, sceneDuration: scene.duration) : .identity
                Image(nsImage: slideImg)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .modifier(AnimationTransformModifier(transform: tr, size: size))
            } else {
                let bo = matchedSlide?.buildOrder ?? []
                let tr = (rel != nil) ? MovieAnimationEngine.transform(for: anims, time: rel!, buildOrder: bo, sceneDuration: scene.duration) : .identity
                ZStack {
                    if let bg = media.bgImage {
                        Image(nsImage: bg).resizable().aspectRatio(contentMode: .fill)
                            .frame(width: size.width, height: size.height).clipped()
                    } else {
                        LinearGradient(colors: [Color(red: 0.12, green: 0.15, blue: 0.18), Color(red: 0.18, green: 0.21, blue: 0.25)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    }
                    if let ch = media.charImage {
                        VStack {
                            Spacer()
                            Image(nsImage: ch)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(maxHeight: size.height * 0.85)
                                .shadow(color: .black.opacity(0.4), radius: 8, x: 0, y: 4)
                                .modifier(AnimationTransformModifier(transform: tr, size: size))
                        }
                    } else {
                        Text(scene.displayCleanTitle)
                            .font(.system(size: max(14, size.height * 0.05), weight: .bold))
                            .foregroundColor(.white.opacity(0.85))
                            .modifier(AnimationTransformModifier(transform: tr, size: size))
                    }
                }
            }
        }
    }
}

struct IrisMaskOverlay: View {
    let progress: CGFloat?
    let size: CGSize
    var body: some View {
        if let p = progress {
            let diag = hypot(size.width, size.height)
            let d = max(2.0, diag * max(0.0, min(1.0, p)))
            Circle()
                .frame(width: d, height: d)
                .position(x: size.width / 2, y: size.height / 2)
        } else {
            Rectangle()
        }
    }
}

struct AnimationTransformModifier: ViewModifier {
    let transform: MovieAnimationTransform
    let size: CGSize
    func body(content: Content) -> some View {
        content
            .scaleEffect(transform.scale)
            .rotationEffect(.degrees(transform.rotation))
            .offset(x: transform.offsetX * size.width, y: transform.offsetY * size.height)
            .mask(IrisMaskOverlay(progress: transform.irisProgress, size: size))
            .opacity(transform.opacity)
    }
}

struct TransitionIncomingModifier: ViewModifier {
    let kind: MovieTransitionKind
    let progress: Double
    let size: CGSize
    let active: Bool
    func body(content: Content) -> some View {
        if !active {
            content
        } else {
            switch kind {
            case .crossDissolve:
                content.opacity(progress)
            case .fadeBlack, .fadeWhite:
                content.opacity(progress < 0.5 ? 0.0 : 1.0)
            case .wipe:
                content.mask(
                    HStack(spacing: 0) {
                        Rectangle().frame(width: max(0.0, size.width * progress))
                        Spacer(minLength: 0)
                    }
                )
            case .slide, .push:
                content.offset(x: (1.0 - progress) * size.width)
            case .zoom:
                content.scaleEffect(0.6 + 0.4 * progress).opacity(progress)
            case .flip:
                content
                    .rotation3DEffect(.degrees(progress < 0.5 ? -90 : -90 + (progress - 0.5) * 2 * 90), axis: (x: 0, y: 1, z: 0))
                    .opacity(progress < 0.5 ? 0.0 : 1.0)
            case .none:
                content
            }
        }
    }
}

struct TransitionOutgoingModifier: ViewModifier {
    let kind: MovieTransitionKind
    let progress: Double
    let size: CGSize
    func body(content: Content) -> some View {
        switch kind {
        case .crossDissolve:
            content
        case .fadeBlack, .fadeWhite:
            content.opacity(progress < 0.5 ? 1.0 : 0.0)
        case .wipe, .slide:
            content
        case .push:
            content.offset(x: -progress * size.width)
        case .zoom:
            content.scaleEffect(1.0 + 0.3 * progress).opacity(1.0 - progress)
        case .flip:
            content
                .rotation3DEffect(.degrees(progress < 0.5 ? progress * 2 * 90 : 90), axis: (x: 0, y: 1, z: 0))
                .opacity(progress < 0.5 ? 1.0 : 0.0)
        case .none:
            content.opacity(0)
        }
    }
}

// MARK: - 全画面シアター再生ビュー

public struct MovieFullScreenPlayerView: View {
    @ObservedObject var appState = AppState.shared
    @State private var showHUD: Bool = true
    @State private var lastInteraction: Date = Date()
    @State private var keyMonitor: Any? = nil
    @State private var hideTimer: Timer? = nil
    @State private var showSubtitles: Bool = true
    @State private var showRemainingTime: Bool = false
    @State private var isCursorHidden: Bool = false

    public init() {}

    public var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black.ignoresSafeArea()

                if appState.movieScenes.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "film").font(.system(size: 48)).foregroundColor(.gray)
                        Text("再生できるシーンがありません").foregroundColor(.gray)
                    }
                } else {
                    let idx = currentIndex
                    let scene = appState.movieScenes[idx]
                    let ratio = appState.effectiveAspectRatio(sceneIndex: idx)
                    ZStack {
                        MovieAnimatedSceneCanvas(appState: appState, sceneIndex: idx, aspectRatio: ratio)
                        if showSubtitles {
                            subtitleOverlay(scene: scene, height: min(geo.size.height, geo.size.width / max(0.1, ratio)))
                        }
                    }
                    .aspectRatio(ratio, contentMode: .fit)
                    .frame(maxWidth: geo.size.width, maxHeight: geo.size.height)
                }

                if showHUD || appState.isPlaybackBarPinned {
                    hudOverlay
                        .transition(.opacity)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { appState.exitMovieFullScreenPlayback() }
            .onTapGesture { appState.toggleMoviePlayback(); registerInteraction() }
            .onContinuousHover { phase in
                switch phase {
                case .active:
                    registerInteraction()
                case .ended:
                    break
                }
            }
        }
        .onAppear {
            showSubtitles = true
            registerInteraction()
            installKeyMonitor()
        }
        .onDisappear {
            removeKeyMonitor()
            hideTimer?.invalidate()
            hideTimer = nil
            unhideCursorIfNeeded()
        }
    }

    private var currentIndex: Int {
        if let info = appState.currentScenePlaybackInfo() { return info.sceneIndex }
        return max(0, min(appState.selectedSceneIndex, appState.movieScenes.count - 1))
    }

    @ViewBuilder
    private func subtitleOverlay(scene: MovieScene, height: CGFloat) -> some View {
        let telop = scene.displayTelop.isEmpty ? scene.telop : scene.displayTelop
        if !telop.isEmpty && scene.shouldRenderTelopOverlay {
            VStack {
                Spacer()
                VStack(spacing: 6) {
                    if !scene.characterName.isEmpty {
                        HStack {
                            Text(scene.characterName)
                                .font(.system(size: max(12, height * 0.028), weight: .bold))
                                .foregroundColor(.yellow)
                                .padding(.horizontal, 10).padding(.vertical, 3)
                                .background(Color.black.opacity(0.8)).cornerRadius(5)
                            Spacer()
                        }
                    }
                    Text(telop)
                        .font(.system(size: max(14, height * 0.04), weight: .bold))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 18).padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.82)))
                }
                .padding(.horizontal, 32)
                .padding(.bottom, height * 0.05)
            }
        }
    }

    /// 全画面表示（横長仕様準拠）: 上部HUDヘッダーを廃止し、動画プレビュー＋下部再生バー1本のみを表示
    private var hudOverlay: some View {
        VStack {
            Spacer()

            // 下部: 1本の統合再生バー（エディタ再生バーと完全同等の右クリックメニュー搭載）
            VStack(spacing: 8) {
                HStack(spacing: 10) {
                    Slider(
                        value: Binding(
                            get: { min(appState.currentTime, appState.movieTotalDuration) },
                            set: { appState.seekMoviePlayback(to: $0); registerInteraction() }
                        ),
                        in: 0...max(appState.movieTotalDuration, 0.1)
                    )
                }

                HStack(spacing: 16) {
                    Button(action: { appState.jumpToScene(offset: -1); registerInteraction() }) {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.white)
                    }
                    .buttonStyle(.plain)
                    .help("前のシーンへ（右クリックで巻き戻し・スキップメニュー）")
                    .contextMenu {
                        ForEach([1.5, 2.0, 3.0, 5.0, 10.0], id: \.self) { spd in
                            Button("\(spd, specifier: "%.1f")倍速戻し (ミュート)") {
                                appState.isReversePlayback = true
                                appState.playbackSpeed = spd
                                if !appState.isPlaying { appState.startMoviePlayback() }
                                V3StudioCoordinator.shared.showToast("\(spd)倍速戻し (逆再生は音声ミュート)")
                            }
                        }
                        Divider()
                        Button("10秒戻し") { appState.seekMoviePlayback(to: max(0, appState.currentTime - 10)) }
                        Button("1シーン戻し") { appState.jumpToScene(offset: -1) }
                        Button("5シーン戻し") { appState.jumpToScene(offset: -5) }
                        Button("10シーン戻し") { appState.jumpToScene(offset: -10) }
                        Button("最初から再生") {
                            appState.isReversePlayback = false
                            appState.playbackSpeed = 1.0
                            appState.seekMoviePlayback(to: 0)
                            appState.startMoviePlayback()
                        }
                    }

                    Button(action: { appState.toggleMoviePlayback(); registerInteraction() }) {
                        Image(systemName: appState.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 36)).foregroundColor(.white)
                    }
                    .buttonStyle(.plain)
                    .help("再生 / 一時停止 (Space・右クリックで詳細メニュー)")
                    .contextMenu { fullscreenPlaybackContextMenu }

                    Button(action: { appState.jumpToScene(offset: 1); registerInteraction() }) {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.white)
                    }
                    .buttonStyle(.plain)
                    .help("次のシーンへ（右クリックで早送り・スキップメニュー）")
                    .contextMenu {
                        ForEach([1.5, 2.0, 3.0, 5.0, 10.0], id: \.self) { spd in
                            Button("\(spd, specifier: "%.1f")倍速送り\(spd >= 2.0 ? " (音声ミュート)" : "")") {
                                appState.isReversePlayback = false
                                appState.playbackSpeed = spd
                                if !appState.isPlaying { appState.startMoviePlayback() }
                                V3StudioCoordinator.shared.showToast("\(spd)倍速再生を設定しました\(spd >= 2.0 ? "（2倍速以上は音声処理スキップ）" : "")")
                            }
                        }
                        Divider()
                        Button("10秒送り") { appState.seekMoviePlayback(to: min(appState.movieTotalDuration, appState.currentTime + 10)) }
                        Button("1シーン送り") { appState.jumpToScene(offset: 1) }
                        Button("5シーン送り") { appState.jumpToScene(offset: 5) }
                        Button("10シーン送り") { appState.jumpToScene(offset: 10) }
                    }

                    // 下線付き時間表示（クリックで残り時間 / 全体時間を切替）
                    Button(action: { showRemainingTime.toggle(); registerInteraction() }) {
                        let rem = max(0, appState.movieTotalDuration - appState.currentTime)
                        Text(showRemainingTime
                             ? "残り \(Self.format(rem))"
                             : "\(Self.format(appState.currentTime)) / \(Self.format(appState.movieTotalDuration))")
                            .underline()
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(.white)
                    }
                    .buttonStyle(.plain)
                    .help("クリックで残り時間と全体時間を切り替え")

                    if appState.playbackSpeed != 1.0 || appState.isReversePlayback {
                        Text("\(appState.isReversePlayback ? "◀" : "▶") \(appState.playbackSpeed, specifier: "%.1f")x\(appState.playbackSpeed >= 2.0 || appState.isReversePlayback ? " (Mute)" : "")")
                            .font(.caption2.bold())
                            .foregroundColor(.orange)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Color.black.opacity(0.6)).cornerRadius(4)
                    }

                    Spacer()

                    hudButton(appState.isPlaybackBarPinned ? "pin.fill" : "pin", help: "再生バー固定表示", active: appState.isPlaybackBarPinned) {
                        appState.isPlaybackBarPinned.toggle()
                    }
                    hudButton(showSubtitles ? "captions.bubble.fill" : "captions.bubble", help: "字幕表示", active: showSubtitles) {
                        showSubtitles.toggle()
                    }

                    HStack(spacing: 6) {
                        Image(systemName: appState.playbackVolume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill").foregroundColor(.white)
                        Slider(value: $appState.playbackVolume, in: 0...1.0).frame(width: 96)
                    }

                    Button(action: { appState.exitMovieFullScreenPlayback() }) {
                        Image(systemName: "arrow.down.right.and.arrow.up.left")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white)
                    }
                    .buttonStyle(.plain)
                    .help("全画面を終了 (Esc)")
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
            .background(LinearGradient(colors: [.clear, Color.black.opacity(0.84)], startPoint: .top, endPoint: .bottom))
            .contextMenu { fullscreenPlaybackContextMenu }
        }
    }

    @ViewBuilder
    private var fullscreenPlaybackContextMenu: some View {
        Button("再生") { appState.startMoviePlayback() }
        Button("一時停止") { appState.stopMoviePlayback() }
        Button("停止 (先頭へ戻す)") { appState.stopMoviePlayback(); appState.seekMoviePlayback(to: 0) }
        Button("最初から再生") {
            appState.isReversePlayback = false
            appState.playbackSpeed = 1.0
            appState.seekMoviePlayback(to: 0)
            appState.startMoviePlayback()
        }
        Divider()
        Menu("早送り (倍速再生)") {
            ForEach([1.0, 1.5, 2.0, 3.0, 5.0, 10.0], id: \.self) { spd in
                Button("\(spd, specifier: "%.1f")倍速\(spd >= 2.0 ? " (音声ミュート)" : "")") {
                    appState.isReversePlayback = false
                    appState.playbackSpeed = spd
                }
            }
        }
        Menu("巻き戻し (逆再生)") {
            ForEach([1.5, 2.0, 3.0, 5.0, 10.0], id: \.self) { spd in
                Button("\(spd, specifier: "%.1f")倍速戻し (ミュート)") {
                    appState.isReversePlayback = true
                    appState.playbackSpeed = spd
                    if !appState.isPlaying { appState.startMoviePlayback() }
                }
            }
        }
        Menu("スキップ / 戻し") {
            Button("10秒戻し") { appState.seekMoviePlayback(to: max(0, appState.currentTime - 10)) }
            Button("10秒送り") { appState.seekMoviePlayback(to: min(appState.movieTotalDuration, appState.currentTime + 10)) }
            Divider()
            Button("1シーン戻し") { appState.jumpToScene(offset: -1) }
            Button("5シーン戻し") { appState.jumpToScene(offset: -5) }
            Button("10シーン戻し") { appState.jumpToScene(offset: -10) }
            Divider()
            Button("1シーン送り") { appState.jumpToScene(offset: 1) }
            Button("5シーン送り") { appState.jumpToScene(offset: 5) }
            Button("10シーン送り") { appState.jumpToScene(offset: 10) }
        }
        Divider()
        Button(appState.isLoopSingleScene ? "✓ 1シーンループ再生" : "1シーンループ再生") {
            appState.isLoopSingleScene.toggle()
        }
        Button(appState.isLooping ? "✓ 全シーンループ再生" : "全シーンループ再生") {
            appState.isLooping.toggle()
        }
        Button(appState.isDebugPlayback ? "✓ デバック再生" : "デバック再生") {
            appState.isDebugPlayback.toggle()
        }
        Button(appState.isShufflePlayback ? "✓ シーンシャッフル再生" : "シーンシャッフル再生") {
            appState.isShufflePlayback.toggle()
        }
        Divider()
        Button(showRemainingTime ? "✓ 残り時間表示" : "残り時間 / 全体時間を切替") {
            showRemainingTime.toggle()
        }
        Button(appState.isPlaybackBarPinned ? "✓ 再生バー固定表示" : "再生バー固定表示") {
            appState.isPlaybackBarPinned.toggle()
            if appState.isPlaybackBarPinned {
                showHUD = true
                unhideCursorIfNeeded()
            }
        }
        Divider()
        Button("全画面再生の開始") { appState.enterMovieFullScreenPlayback(startPlaying: true) }
        Button("全画面を終了 (Esc)") { appState.exitMovieFullScreenPlayback() }
    }

    private func hudButton(_ icon: String, help: String, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: { action(); registerInteraction() }) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(active ? .cyan : .white)
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func hideCursorIfNeeded() {
        guard !isCursorHidden else { return }
        NSCursor.hide()
        isCursorHidden = true
    }

    private func unhideCursorIfNeeded() {
        guard isCursorHidden else { return }
        NSCursor.unhide()
        isCursorHidden = false
    }

    private func registerInteraction() {
        lastInteraction = Date()
        if !showHUD { withAnimation(.easeInOut(duration: 0.2)) { showHUD = true } }
        unhideCursorIfNeeded()
        hideTimer?.invalidate()
        hideTimer = Timer.scheduledTimer(withTimeInterval: 2.8, repeats: false) { _ in
            guard appState.isFullScreen || V3StudioCoordinator.shared.isMovieFullscreenActive else { return }
            if !appState.isPlaybackBarPinned && Date().timeIntervalSince(lastInteraction) >= 2.7 {
                withAnimation(.easeInOut(duration: 0.3)) { showHUD = false }
                hideCursorIfNeeded()
            }
        }
    }

    private func installKeyMonitor() {
        removeKeyMonitor()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard appState.isFullScreen || V3StudioCoordinator.shared.isMovieFullscreenActive else { return event }
            // テキスト入力中（モーダル等）は奪わない
            if let responder = NSApp.keyWindow?.firstResponder, responder is NSTextView { return event }
            switch event.keyCode {
            case 53: // Esc
                appState.exitMovieFullScreenPlayback()
                return nil
            case 49: // Space
                appState.toggleMoviePlayback(); registerInteraction()
                return nil
            case 123: // ←
                appState.seekMoviePlayback(to: max(0, appState.currentTime - 5)); registerInteraction()
                return nil
            case 124: // →
                appState.seekMoviePlayback(to: min(appState.movieTotalDuration, appState.currentTime + 5)); registerInteraction()
                return nil
            case 126: // ↑
                appState.playbackVolume = min(1.0, appState.playbackVolume + 0.1); registerInteraction()
                return nil
            case 125: // ↓
                appState.playbackVolume = max(0.0, appState.playbackVolume - 0.1); registerInteraction()
                return nil
            case 121, 47: // PageDown / .
                appState.jumpToScene(offset: 1); registerInteraction()
                return nil
            case 116, 43: // PageUp / ,
                appState.jumpToScene(offset: -1); registerInteraction()
                return nil
            default:
                if event.charactersIgnoringModifiers?.lowercased() == "f" && event.modifierFlags.intersection(.deviceIndependentFlagsMask).isEmpty {
                    appState.exitMovieFullScreenPlayback()
                    return nil
                }
                return event
            }
        }
    }

    private func removeKeyMonitor() {
        if let m = keyMonitor {
            NSEvent.removeMonitor(m)
            keyMonitor = nil
        }
    }

    static func format(_ seconds: Double) -> String {
        let s = max(0, seconds)
        return String(format: "%02d:%02d", Int(s) / 60, Int(s) % 60)
    }
}

// MARK: - シーンのアニメーション＆トランジション インスペクター

public struct MovieSceneAnimationInspector: View {
    @ObservedObject var appState: AppState
    public let sceneIndex: Int
    @State private var resyncStatusMessage: String? = nil

    public init(appState: AppState, sceneIndex: Int) {
        self.appState = appState
        self.sceneIndex = sceneIndex
    }

    static let animationPresets = ["なし", "フェードイン", "フェードアウト", "バウンス", "回転", "ズームイン", "ズームアウト", "スライドイン", "ポップ", "振動", "点滅", "パルス"]
    static let transitionPresets = ["なし", "クロスディゾルブ", "フェード（黒）", "フェード（白）", "ワイプ", "スライド", "プッシュ", "ズーム", "フリップ"]

    public var body: some View {
        if sceneIndex >= 0 && sceneIndex < appState.movieScenes.count {
            let scene = appState.movieScenes[sceneIndex]
            let matchedSlide = appState.slides.first(where: { $0.slideIndex == sceneIndex + 1 })
            let anims = MovieAnimationEngine.resolvedAnimations(scene: scene, slide: matchedSlide)
            let minDur = scene.effectiveAnimationMinimumDuration(matchingSlide: matchedSlide)

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("アニメーション & トランジション", systemImage: "sparkles")
                        .font(.caption).bold()
                    Spacer()
                    if let v = scene.videoPath, !v.isEmpty, FileManager.default.fileExists(atPath: v) {
                        Label("記録動画 \(String(format: "%.1f", MovieMediaCache.shared.videoDuration(at: v)))s", systemImage: "video.fill")
                            .font(.system(size: 9, weight: .semibold))
                            .padding(.horizontal, 5).padding(.vertical, 2)
                            .background(Color.blue.opacity(0.25)).cornerRadius(3)
                    }
                }

                // スライド（Keynote）から抽出されたアニメーション
                if !anims.isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(Array(MovieAnimationEngine.schedule(anims).enumerated()), id: \.offset) { _, entry in
                            HStack(spacing: 4) {
                                Text(String(format: "%.1fs", entry.start))
                                    .font(.system(size: 9, design: .monospaced)).foregroundColor(.secondary)
                                    .frame(width: 34, alignment: .leading)
                                Text(entry.item.effect).font(.system(size: 10, weight: .semibold))
                                Text("(\(entry.item.targetObjectName))").font(.system(size: 9)).foregroundColor(.secondary).lineLimit(1)
                                Spacer()
                                Text(String(format: "%.1fs", entry.duration)).font(.system(size: 9, design: .monospaced)).foregroundColor(.cyan)
                            }
                        }
                    }
                    .padding(6)
                    .background(Color.purple.opacity(0.1))
                    .cornerRadius(4)
                } else {
                    Text("このシーンにはスライドアニメーションがありません").font(.caption2).foregroundColor(.secondary)
                }

                // アニメーション効果の上書き指定
                HStack {
                    Text("効果:").font(.caption).foregroundColor(.secondary)
                    Picker("", selection: Binding<String>(
                        get: {
                            let n = scene.animationName ?? "なし"
                            return Self.animationPresets.contains(n) ? n : (n.isEmpty ? "なし" : n)
                        },
                        set: { newVal in
                            guard sceneIndex < appState.movieScenes.count else { return }
                            appState.movieScenes[sceneIndex].animationName = newVal
                            if newVal == "なし" {
                                appState.movieScenes[sceneIndex].slideAnimations = nil
                            } else if (appState.movieScenes[sceneIndex].slideAnimations ?? []).isEmpty {
                                let d = appState.movieScenes[sceneIndex].animationDuration ?? 1.2
                                appState.movieScenes[sceneIndex].slideAnimations = [
                                    SlideAnimationItem(targetObjectName: "スライド全体", animationKind: MovieAnimationEngine.inferKind(effect: newVal), effect: newVal, duration: d, order: 1)
                                ]
                            } else {
                                appState.movieScenes[sceneIndex].slideAnimations?[0].effect = newVal
                                appState.movieScenes[sceneIndex].slideAnimations?[0].animationKind = MovieAnimationEngine.inferKind(effect: newVal)
                            }
                        }
                    )) {
                        let current = scene.animationName ?? "なし"
                        if !Self.animationPresets.contains(current) && !current.isEmpty {
                            Text(current).tag(current)
                        }
                        ForEach(Self.animationPresets, id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden()
                }

                // トランジション
                HStack {
                    Text("切替:").font(.caption).foregroundColor(.secondary)
                    Picker("", selection: Binding<String>(
                        get: {
                            let n = scene.transitionName ?? "なし"
                            return n.isEmpty ? "なし" : n
                        },
                        set: { newVal in
                            guard sceneIndex < appState.movieScenes.count else { return }
                            appState.movieScenes[sceneIndex].transitionName = newVal
                            if appState.movieScenes[sceneIndex].transitionDuration == nil {
                                appState.movieScenes[sceneIndex].transitionDuration = 0.8
                            }
                        }
                    )) {
                        let current = scene.transitionName ?? "なし"
                        if !Self.transitionPresets.contains(current) && !current.isEmpty {
                            Text(current).tag(current)
                        }
                        ForEach(Self.transitionPresets, id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden()
                }
                if scene.hasTransitionEffect {
                    HStack {
                        Text("切替秒数:").font(.caption2).foregroundColor(.secondary)
                        Slider(value: Binding(
                            get: { scene.transitionDuration ?? 0.8 },
                            set: { v in
                                guard sceneIndex < appState.movieScenes.count else { return }
                                appState.movieScenes[sceneIndex].transitionDuration = v
                            }
                        ), in: 0.2...3.0, step: 0.1)
                        Text(String(format: "%.1fs", scene.transitionDuration ?? 0.8)).font(.system(size: 9, design: .monospaced))
                    }
                }

                // アニメーション尺とシーン尺の整合
                if let md = minDur {
                    HStack(spacing: 6) {
                        Image(systemName: scene.duration + 0.01 >= md ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                            .foregroundColor(scene.duration + 0.01 >= md ? .green : .orange)
                            .font(.caption)
                        Text("アニメーション尺 \(String(format: "%.1f", md))s / シーン \(String(format: "%.1f", scene.duration))s")
                            .font(.caption2)
                        Spacer()
                        if scene.duration + 0.01 < md {
                            Button("尺を合わせる") {
                                guard sceneIndex < appState.movieScenes.count else { return }
                                appState.movieScenes[sceneIndex].duration = md
                                appState.syncSceneAndClipTimings(autoFitDuration: false)
                            }
                            .font(.caption2)
                            .buttonStyle(.bordered)
                        }
                    }
                }

                HStack(spacing: 6) {
                    Button(action: {
                        resyncStatusMessage = nil
                        MovieMediaCache.shared.invalidate()
                        appState.resyncSlideAnimationsFromSource { _, _, msg in
                            MovieMediaCache.shared.invalidate()
                            resyncStatusMessage = msg
                            DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) {
                                if resyncStatusMessage == msg {
                                    resyncStatusMessage = nil
                                }
                            }
                        }
                    }) {
                        if appState.isResyncingAnimations {
                            HStack(spacing: 4) {
                                ProgressView().controlSize(.small)
                                Text("再読込中...").font(.caption2)
                            }
                        } else {
                            Label("スライドから再同期", systemImage: "arrow.triangle.2.circlepath")
                                .font(.caption2)
                        }
                    }
                    .buttonStyle(.bordered)
                    .disabled(appState.isResyncingAnimations)
                    .help("元のKeynote/スライドファイルからアニメーション・トランジション・記録動画を自動で再読み込みし、シーン尺を再計算します")

                    Button(action: { appState.playCurrentSceneOnly() }) {
                        Label("このシーンを再生", systemImage: "play.rectangle")
                            .font(.caption2)
                    }
                    .buttonStyle(.bordered)
                }
                if let msg = resyncStatusMessage {
                    Text(msg)
                        .font(.system(size: 10))
                        .foregroundColor(.green)
                        .lineLimit(2)
                }
            }
        }
    }
}
