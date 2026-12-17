import TohoCore
import SwiftUI
import AppKit

/// Keynote未インストール環境や動画未記録スライドでも、
/// 元のスライドから抽出したトランジション・アニメーション・ビルド順・テロップを
/// リアルタイムでプレビュー再生する SwiftUI ネイティブアニメーションビュー。
public struct SlideLiveAnimationPreviewView: View {
    public let slide: SlideItem
    public let canvasW: CGFloat
    public let canvasH: CGFloat
    public let resolveImage: (String?, String?, String?) -> NSImage?

    @State private var elapsedTime: Double = 0.0
    @State private var isPlaying: Bool = true

    private let timer = Timer.publish(every: 1.0 / 30.0, on: .main, in: .common).autoconnect()

    private struct ScheduledAnimation {
        let index: Int
        let item: SlideAnimationItem
        let trigger: String
        let delay: Double
        let startTime: Double
        let endTime: Double
    }

    private struct LayerTransform {
        var opacity: Double = 1.0
        var offsetX: CGFloat = 0.0
        var offsetY: CGFloat = 0.0
        var scale: CGFloat = 1.0
        var rotationDegrees: Double = 0.0
        var typewriterRatio: Double = 1.0
        var irisProgress: CGFloat? = nil
    }

    public init(
        slide: SlideItem,
        canvasW: CGFloat,
        canvasH: CGFloat,
        resolveImage: @escaping (String?, String?, String?) -> NSImage?
    ) {
        self.slide = slide
        self.canvasW = canvasW
        self.canvasH = canvasH
        self.resolveImage = resolveImage
    }

    private var transitionDuration: Double {
        let eff = slide.transitionEffect.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !eff.isEmpty, eff != "なし" else { return 0.0 }
        return max(0.3, min(slide.transitionDuration > 0 ? slide.transitionDuration : 0.8, 5.0))
    }

    private var scheduledAnimations: [ScheduledAnimation] {
        var result: [ScheduledAnimation] = []
        var cursor: Double = transitionDuration
        var lastStart: Double = cursor

        for (i, anim) in slide.animations.enumerated() {
            let matchedOrder = slide.buildOrder.first(where: { $0.order == anim.order })
                ?? (i < slide.buildOrder.count ? slide.buildOrder[i] : nil)
            let trigger = matchedOrder?.trigger ?? (i == 0 ? "クリック時" : "前のアニメーションの後")
            let delay = max(0.0, matchedOrder?.delay ?? 0.0)
            let dur = max(0.25, anim.duration > 0 ? anim.duration : 1.0)

            let start: Double
            if trigger.contains("同時") && i > 0 {
                start = lastStart + delay
            } else {
                start = cursor + delay
            }
            let end = start + dur
            result.append(ScheduledAnimation(
                index: i + 1,
                item: anim,
                trigger: trigger,
                delay: delay,
                startTime: start,
                endTime: end
            ))
            lastStart = start
            cursor = max(cursor, end)
        }
        return result
    }

    private var totalPlaybackDuration: Double {
        let maxAnimEnd = scheduledAnimations.map { $0.endTime }.max() ?? transitionDuration
        return max(max(maxAnimEnd + 0.6, slide.duration), 2.5)
    }

    public var body: some View {
        let schedule = scheduledAnimations
        let totalDur = totalPlaybackDuration
        let t = min(elapsedTime, totalDur)
        let transTransform = computeTransitionTransform(at: t)
        let origW = max(slide.slideWidth, 1.0)
        let origH = max(slide.slideHeight, 1.0)
        let scaleX = canvasW / origW
        let scaleY = canvasH / origH

        ZStack(alignment: .bottom) {
            ZStack(alignment: .topLeading) {
                // 1. Background layer
                backgroundLayer

                // 2. Objects layer
                ForEach(slide.objects) { obj in
                    objectLayerView(obj: obj, scaleX: scaleX, scaleY: scaleY, schedule: schedule, time: t)
                }

                // 3. Character layer
                characterLayerView(origW: origW, origH: origH, scaleX: scaleX, scaleY: scaleY, schedule: schedule, time: t)

                // 4. Title / Section Header layer
                if slide.slideType == "title" || slide.slideType == "sectionHeader" {
                    titleOrSectionLayerView(schedule: schedule, time: t)
                } else {
                    // 5. Telop layer
                    telopLayerView(origW: origW, origH: origH, scaleX: scaleX, scaleY: scaleY, schedule: schedule, time: t)
                }
            }
            .frame(width: canvasW, height: canvasH)
            .mask(
                GeometryReader { mg in
                    let irisVal = schedule.compactMap { s -> CGFloat? in
                        let tf = computeLayerTransform(animations: [s], time: t)
                        return tf.irisProgress
                    }.last
                    if let p = irisVal {
                        let diag = hypot(mg.size.width, mg.size.height)
                        Circle()
                            .frame(width: max(2.0, diag * p), height: max(2.0, diag * p))
                            .position(x: mg.size.width / 2, y: mg.size.height / 2)
                    } else {
                        Rectangle()
                    }
                }
            )
            .opacity(transTransform.opacity)
            .offset(x: transTransform.offsetX, y: transTransform.offsetY)
            .scaleEffect(transTransform.scale)
            .rotationEffect(.degrees(transTransform.rotationDegrees))
            .clipped()

            // Compact live playback control HUD
            playbackControlHUD(schedule: schedule, currentTime: t, totalDuration: totalDur)
        }
        .frame(width: canvasW, height: canvasH)
        .background(Color.black)
        .cornerRadius(8)
        .onAppear {
            elapsedTime = 0.0
            isPlaying = true
        }
        .onChange(of: slide.id) { _ in
            elapsedTime = 0.0
            isPlaying = true
        }
        .onReceive(timer) { _ in
            guard isPlaying else { return }
            let next = elapsedTime + (1.0 / 30.0)
            if next >= totalPlaybackDuration {
                elapsedTime = 0.0
            } else {
                elapsedTime = next
            }
        }
    }

    // MARK: - Layers

    @ViewBuilder
    private var backgroundLayer: some View {
        if slide.backgroundName != "単色背景" && !slide.backgroundName.isEmpty,
           let bgImg = resolveImage(slide.backgroundImagePath, slide.backgroundName, "背景") {
            Image(nsImage: bgImg)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: canvasW, height: canvasH)
                .clipped()
        } else {
            LinearGradient(
                colors: slide.slideType == "sectionHeader"
                    ? [Color(red: 0.05, green: 0.10, blue: 0.25), Color(red: 0.02, green: 0.05, blue: 0.15)]
                    : [Color(red: 0.08, green: 0.09, blue: 0.13), Color(red: 0.03, green: 0.04, blue: 0.06)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .frame(width: canvasW, height: canvasH)
        }
    }

    @ViewBuilder
    private func objectLayerView(
        obj: SlideObjectItem,
        scaleX: CGFloat,
        scaleY: CGFloat,
        schedule: [ScheduledAnimation],
        time: Double
    ) -> some View {
        let ox = obj.x * scaleX
        let oy = obj.y * scaleY
        let ow = max(obj.width * scaleX, 12.0)
        let oh = max(obj.height * scaleY, 12.0)
        let matching = schedule.filter { matchesObjectTarget($0.item.targetObjectName, obj: obj) }
        let tf = computeLayerTransform(animations: matching, time: time)

        Group {
            if let oImg = resolveImage(obj.imagePath, obj.name, nil) {
                Image(nsImage: oImg)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            } else {
                RoundedRectangle(cornerRadius: 4)
                    .stroke(Color.yellow.opacity(0.6), lineWidth: 1)
                    .background(Color.yellow.opacity(0.15))
                    .overlay(
                        Text(obj.name)
                            .font(.system(size: 9))
                            .foregroundColor(.white)
                            .lineLimit(1)
                    )
            }
        }
        .frame(width: ow, height: oh)
        .scaleEffect(tf.scale)
        .rotationEffect(.degrees(tf.rotationDegrees))
        .opacity(tf.opacity)
        .position(x: ox + ow / 2 + tf.offsetX, y: oy + oh / 2 + tf.offsetY)
    }

    @ViewBuilder
    private func characterLayerView(
        origW: Double,
        origH: Double,
        scaleX: CGFloat,
        scaleY: CGFloat,
        schedule: [ScheduledAnimation],
        time: Double
    ) -> some View {
        let charImg = resolveImage(slide.characterImagePath, slide.characterName, "キャラクター")
        let cx = (slide.characterX ?? (origW * 0.58)) * scaleX
        let cy = (slide.characterY ?? (origH * 0.06)) * scaleY
        let cw = max((slide.characterWidth ?? (origW * 0.36)) * scaleX, 24.0)
        let ch = max((slide.characterHeight ?? (origH * 0.88)) * scaleY, 24.0)
        let matching = schedule.filter { matchesCharacterTarget($0.item.targetObjectName) }
        let tf = computeLayerTransform(animations: matching, time: time)

        if let img = charImg {
            Image(nsImage: img)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: cw, height: ch)
                .scaleEffect(tf.scale)
                .rotationEffect(.degrees(tf.rotationDegrees))
                .opacity(tf.opacity)
                .shadow(color: .black.opacity(0.35), radius: 6, x: 2, y: 3)
                .position(x: cx + cw / 2 + tf.offsetX, y: cy + ch / 2 + tf.offsetY)
        }
    }

    @ViewBuilder
    private func titleOrSectionLayerView(schedule: [ScheduledAnimation], time: Double) -> some View {
        let heading = slide.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let subText = (slide.displayTelop.isEmpty ? slide.telop : slide.displayTelop)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let matching = schedule.filter { matchesTelopTarget($0.item.targetObjectName) }
        let tf = computeLayerTransform(animations: matching, time: time)

        VStack(spacing: 10) {
            if !heading.isEmpty {
                Text(heading)
                    .font(.system(size: max(canvasH * 0.062, 16), weight: .bold))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .shadow(color: .black.opacity(0.85), radius: 6, x: 0, y: 2)
            }
            if !subText.isEmpty && subText != heading {
                Text(visibleSubstring(subText, ratio: tf.typewriterRatio))
                    .font(.system(size: max(canvasH * 0.036, 12), weight: .medium))
                    .foregroundColor(Color.white.opacity(0.92))
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 16)
        .background(Color.black.opacity(0.58))
        .cornerRadius(12)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.2), lineWidth: 1))
        .scaleEffect(tf.scale)
        .rotationEffect(.degrees(tf.rotationDegrees))
        .opacity(tf.opacity)
        .offset(x: tf.offsetX, y: tf.offsetY)
        .frame(width: canvasW, height: canvasH, alignment: .center)
    }

    @ViewBuilder
    private func telopLayerView(
        origW: Double,
        origH: Double,
        scaleX: CGFloat,
        scaleY: CGFloat,
        schedule: [ScheduledAnimation],
        time: Double
    ) -> some View {
        let fullText = (slide.displayTelop.isEmpty ? slide.telop : slide.displayTelop)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !fullText.isEmpty {
            let tx = (slide.telopX ?? 0.0) * scaleX
            let ty = (slide.telopY ?? (origH * 0.79)) * scaleY
            let tw = max((slide.telopWidth ?? origW) * scaleX, 60.0)
            let th = max((slide.telopHeight ?? (origH * 0.21)) * scaleY, 28.0)
            let matching = schedule.filter { matchesTelopTarget($0.item.targetObjectName) }
            let tf = computeLayerTransform(animations: matching, time: time)
            let renderedText = visibleSubstring(fullText, ratio: tf.typewriterRatio)

            VStack(alignment: .leading, spacing: 3) {
                if !slide.characterName.isEmpty && slide.characterName != "ナレーション" {
                    Text("【\(slide.characterName)】")
                        .font(.system(size: max(canvasH * 0.033, 10), weight: .heavy))
                        .foregroundColor(.yellow)
                }
                Text(renderedText)
                    .font(.system(size: max(canvasH * 0.040, 11), weight: .medium))
                    .foregroundColor(.white)
                    .lineSpacing(2)
                    .multilineTextAlignment(.leading)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(width: tw, height: th, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.black.opacity(0.78))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(0.22), lineWidth: 0.8))
            )
            .scaleEffect(tf.scale)
            .rotationEffect(.degrees(tf.rotationDegrees))
            .opacity(tf.opacity)
            .position(x: tx + tw / 2 + tf.offsetX, y: ty + th / 2 + tf.offsetY)
        }
    }

    private func playbackControlHUD(
        schedule: [ScheduledAnimation],
        currentTime: Double,
        totalDuration: Double
    ) -> some View {
        let activeAnims = schedule.filter { currentTime >= $0.startTime && currentTime <= $0.endTime }
        let inTransition = transitionDuration > 0 && currentTime <= transitionDuration

        return VStack(spacing: 4) {
            HStack(spacing: 8) {
                Button(action: { isPlaying.toggle() }) {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                }
                .buttonStyle(.plain)

                Button(action: {
                    elapsedTime = 0.0
                    isPlaying = true
                }) {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                }
                .buttonStyle(.plain)

                Slider(value: $elapsedTime, in: 0...max(totalDuration, 0.1))
                    .controlSize(.mini)
                    .tint(.orange)

                Text(String(format: "%.1f / %.1fs", currentTime, totalDuration))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(.white.opacity(0.9))

                if inTransition {
                    Text("トランジション: \(slide.transitionEffect)")
                        .font(.system(size: 9.5, weight: .bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.purple.opacity(0.85))
                        .foregroundColor(.white)
                        .cornerRadius(4)
                } else if let firstActive = activeAnims.first {
                    Text("▶ #\(firstActive.index) \(firstActive.item.targetObjectName): \(firstActive.item.effect)")
                        .font(.system(size: 9.5, weight: .bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.orange.opacity(0.9))
                        .foregroundColor(.white)
                        .cornerRadius(4)
                        .lineLimit(1)
                } else {
                    Text(schedule.isEmpty ? "静止・テロップ表示" : "待機 / 完了")
                        .font(.system(size: 9.5))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.white.opacity(0.15))
                        .foregroundColor(.white.opacity(0.85))
                        .cornerRadius(4)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.black.opacity(0.75))
        }
    }

    // MARK: - Animation Math & Target Matching

    private func computeTransitionTransform(at time: Double) -> LayerTransform {
        var tf = LayerTransform()
        guard transitionDuration > 0 else { return tf }
        let p = max(0.0, min(1.0, time / transitionDuration))
        let eased = 1.0 - pow(1.0 - p, 3.0)
        let eff = slide.transitionEffect

        if eff.contains("プッシュ") || eff.contains("ムーブ") || eff.contains("ワイプ") || eff.contains("リビール") {
            tf.offsetX = CGFloat(1.0 - eased) * canvasW * 0.65
            tf.opacity = min(1.0, p * 1.4)
        } else if eff.contains("キューブ") || eff.contains("反転") || eff.contains("ツイスト") {
            tf.scale = CGFloat(0.82 + 0.18 * eased)
            tf.opacity = eased
        } else {
            // ディゾルブ / フェード / カラーでフェード 等
            tf.opacity = eased
        }
        return tf
    }

    private func computeLayerTransform(animations: [ScheduledAnimation], time: Double) -> LayerTransform {
        var tf = LayerTransform()
        for sched in animations {
            let anim = sched.item
            let kind = anim.animationKind.lowercased()
            let eff = anim.effect
            let dur = max(0.01, sched.endTime - sched.startTime)

            if time < sched.startTime {
                // BuildIn は開始前は非表示（タイプライターは0文字）
                if kind == "in" || kind == "buildin" {
                    if eff.contains("タイプライター") || eff.contains("ワイプ") {
                        tf.typewriterRatio = 0.0
                    } else {
                        tf.opacity = 0.0
                    }
                }
                continue
            }

            let rawP = min(1.0, max(0.0, (time - sched.startTime) / dur))
            let easeOut = 1.0 - pow(1.0 - rawP, 3.0)

            if kind == "in" || kind == "buildin" {
                if eff.contains("アイリス") || eff.lowercased().contains("iris") {
                    tf.irisProgress = CGFloat(easeOut)
                    tf.opacity = 1.0
                } else if eff.contains("タイプライター") || eff.contains("ワイプ") {
                    tf.typewriterRatio = rawP
                    tf.opacity = 1.0
                } else if eff.contains("スライド") || eff.contains("ムーブ") || eff.contains("スウォッシュ") || eff.contains("コメット") {
                    tf.offsetX += CGFloat(1.0 - easeOut) * (-canvasW * 0.35)
                    tf.opacity *= min(1.0, rawP * 1.5)
                } else if eff.contains("ドロップ") || eff.contains("アンビル") {
                    let bounce = rawP > 0.7 ? abs(sin((rawP - 0.7) / 0.3 * .pi)) * 18.0 : 0.0
                    tf.offsetY += CGFloat(1.0 - easeOut) * (-canvasH * 0.55) - CGFloat(bounce)
                    tf.opacity *= min(1.0, rawP * 2.0)
                } else if eff.contains("ズーム") || eff.contains("ポップ") || eff.contains("スケール") {
                    tf.scale *= CGFloat(0.25 + 0.75 * easeOut)
                    tf.opacity *= easeOut
                } else if eff.contains("回転") {
                    tf.rotationDegrees += (1.0 - easeOut) * -180.0
                    tf.scale *= CGFloat(0.4 + 0.6 * easeOut)
                    tf.opacity *= easeOut
                } else {
                    tf.opacity *= easeOut
                }
            } else if kind == "out" || kind == "buildout" {
                if eff.contains("アイリス") || eff.lowercased().contains("iris") {
                    tf.irisProgress = CGFloat(max(0.0, 1.0 - rawP))
                    tf.opacity = 1.0
                } else if eff.contains("スライド") || eff.contains("ムーブ") {
                    tf.offsetX += CGFloat(rawP * rawP) * (canvasW * 0.4)
                    tf.opacity *= max(0.0, 1.0 - rawP)
                } else if eff.contains("ズーム") || eff.contains("ポップ") || eff.contains("スケール") {
                    tf.scale *= CGFloat(max(0.05, 1.0 - rawP * 0.85))
                    tf.opacity *= max(0.0, 1.0 - rawP)
                } else {
                    tf.opacity *= max(0.0, 1.0 - rawP)
                }
            } else {
                // Action animations
                if eff.contains("バウンス") {
                    let bounces = Double(max(1, anim.bounceCount ?? 3))
                    let decayFactor = (anim.decay ?? true) ? (1.0 - rawP * 0.55) : 1.0
                    let hop = abs(sin(rawP * .pi * bounces)) * Double(canvasH * 0.11) * decayFactor
                    tf.offsetY -= CGFloat(hop)
                } else if eff.contains("回転") {
                    let angle = anim.rotationAngle ?? 360.0
                    let count = Double(max(1, anim.rotationCount ?? 1))
                    tf.rotationDegrees += angle * count * rawP
                } else if eff.contains("揺れ") || eff.contains("シェイク") {
                    let shake = sin(rawP * .pi * 12.0) * Double(canvasW * 0.025) * (1.0 - rawP * 0.4)
                    tf.offsetX += CGFloat(shake)
                } else if eff.contains("ポップ") || eff.contains("パルス") || eff.contains("拡大") {
                    let pulse = sin(rawP * .pi) * 0.16
                    tf.scale *= CGFloat(1.0 + pulse)
                } else if eff.contains("ブリンク") || eff.contains("不透明度") {
                    let blink = 0.35 + 0.65 * abs(cos(rawP * .pi * 4.0))
                    tf.opacity *= blink
                } else if eff.contains("移動") {
                    let slideShift = sin(rawP * .pi) * Double(canvasW * 0.12)
                    tf.offsetX += CGFloat(slideShift)
                }
            }
        }
        return tf
    }

    private func matchesTelopTarget(_ target: String) -> Bool {
        let t = target.lowercased()
        return t.contains("テロップ") || t.contains("テキスト") || t.contains("セリフ") || t.contains("telop")
    }

    private func matchesObjectTarget(_ target: String, obj: SlideObjectItem) -> Bool {
        guard !matchesTelopTarget(target) else { return false }
        let normT = target.replacingOccurrences(of: ".png", with: "").replacingOccurrences(of: ".jpg", with: "")
        let normO = obj.name.replacingOccurrences(of: ".png", with: "").replacingOccurrences(of: ".jpg", with: "")
        return !normT.isEmpty && (normO.contains(normT) || normT.contains(normO))
    }

    private func matchesCharacterTarget(_ target: String) -> Bool {
        if matchesTelopTarget(target) { return false }
        if target.contains("キャラクター") || target.contains("立ち絵") { return true }
        if !slide.characterName.isEmpty && slide.characterName != "ナレーション" && target.contains(slide.characterName) {
            return true
        }
        if let charImgPath = slide.characterImagePath {
            let fileBase = URL(fileURLWithPath: charImgPath).deletingPathExtension().lastPathComponent
            if !fileBase.isEmpty && (target.contains(fileBase) || fileBase.contains(target)) {
                return true
            }
        }
        // 他のオブジェクトに一致しない場合はメイン立ち絵へ適用
        let matchedAnyObject = slide.objects.contains(where: { matchesObjectTarget(target, obj: $0) })
        return !matchedAnyObject
    }

    private func visibleSubstring(_ text: String, ratio: Double) -> String {
        if ratio >= 0.999 { return text }
        if ratio <= 0.001 { return "" }
        let count = max(1, Int(Double(text.count) * ratio))
        return String(text.prefix(count))
    }
}
