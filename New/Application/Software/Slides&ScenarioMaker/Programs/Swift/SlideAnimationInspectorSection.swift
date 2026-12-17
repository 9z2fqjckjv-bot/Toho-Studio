import TohoCore
import SwiftUI

/// スライド＆シナリオメーカー右インスペクター用のアニメーション＆ビルド順詳細カード。
/// 元のKeynoteスライドから読み込んだビルドイン・アクション・ビルドアウト・開始トリガー・遅延時間を一覧表示し、
/// ライブ再生や個別編集・追加・削除を行えます。
public struct SlideAnimationInspectorSection: View {
    @Binding public var slide: SlideItem
    public var onPlayAnimation: () -> Void
    public var onModified: () -> Void

    @State private var newTargetName: String = "キャラクター立ち絵"
    @State private var newKind: String = "action"
    @State private var newEffect: String = "バウンス"
    @State private var newDuration: Double = 1.5
    @State private var showAddRow: Bool = false

    private let effectPresets = [
        "バウンス", "フェードイン", "ディゾルブ", "スライドイン", "ムーブイン",
        "タイプライター", "ワイプ", "ズームイン", "ポップ", "回転",
        "小刻みに揺れる", "ドロップ", "パルス", "フェードアウト", "スライドアウト"
    ]

    public init(
        slide: Binding<SlideItem>,
        onPlayAnimation: @escaping () -> Void,
        onModified: @escaping () -> Void
    ) {
        self._slide = slide
        self.onPlayAnimation = onPlayAnimation
        self.onModified = onModified
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("アニメーション＆ビルド順", systemImage: "sparkles.tv")
                    .font(.caption)
                    .bold()
                Text("\(slide.animations.count)件")
                    .font(.system(size: 9, weight: .bold))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(slide.animations.isEmpty ? Color.secondary.opacity(0.15) : Color.orange.opacity(0.2))
                    .foregroundColor(slide.animations.isEmpty ? .secondary : .orange)
                    .cornerRadius(3)

                Spacer()

                Button(action: onPlayAnimation) {
                    HStack(spacing: 3) {
                        Image(systemName: "play.fill")
                        Text("再生")
                    }
                    .font(.system(size: 9.5, weight: .bold))
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
                .controlSize(.mini)
                .help("このスライドのアニメーションとテロップをリアルタイムプレビュー再生")

                Button(action: { showAddRow.toggle() }) {
                    Image(systemName: showAddRow ? "minus.circle" : "plus.circle")
                        .font(.system(size: 11))
                }
                .buttonStyle(.plain)
                .help("アニメーションを追加")
            }

            if slide.animations.isEmpty {
                Text("このスライドにはアニメーションが未設定です（右上の「+」から追加できます）。")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
                    .padding(6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.secondary.opacity(0.08))
                    .cornerRadius(5)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(slide.animations.enumerated()), id: \.element.id) { idx, anim in
                        animationRowCard(index: idx, anim: anim)
                    }
                }
            }

            if showAddRow {
                addAnimationCard
            }
        }
    }

    private func animationRowCard(index: Int, anim: SlideAnimationItem) -> some View {
        let matchedOrder = slide.buildOrder.first(where: { $0.order == anim.order })
            ?? (index < slide.buildOrder.count ? slide.buildOrder[index] : nil)
        let kindInfo = kindBadgeInfo(anim.animationKind)

        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Text("#\(anim.order)")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(Color.orange)
                    .cornerRadius(3)

                Text(kindInfo.label)
                    .font(.system(size: 8.5, weight: .bold))
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(kindInfo.color.opacity(0.18))
                    .foregroundColor(kindInfo.color)
                    .cornerRadius(3)

                Text(anim.effect)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.primary)

                Spacer()

                Text(String(format: "%.1f秒", anim.duration))
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundColor(.secondary)

                Button(action: { removeAnimation(at: index) }) {
                    Image(systemName: "trash")
                        .font(.system(size: 9))
                        .foregroundColor(.red.opacity(0.75))
                }
                .buttonStyle(.plain)
                .help("このアニメーションを削除")
            }

            HStack(spacing: 6) {
                Text("対象: \(anim.targetObjectName)")
                    .font(.system(size: 9.5))
                    .foregroundColor(.secondary)
                    .lineLimit(1)

                if let b = anim.bounceCount {
                    Text("・\(b)回バウンス")
                        .font(.system(size: 9))
                        .foregroundColor(.purple)
                }
                if let r = anim.rotationAngle {
                    Text("・\(Int(r))°回転")
                        .font(.system(size: 9))
                        .foregroundColor(.blue)
                }
                if let dir = anim.rotationDirection, !dir.isEmpty, dir != "none" {
                    Text("・方向:\(dir)")
                        .font(.system(size: 9))
                        .foregroundColor(.secondary)
                }
            }

            if let bo = matchedOrder {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.turn.down.right")
                        .font(.system(size: 8))
                        .foregroundColor(.secondary)
                    Text("開始: \(bo.trigger)")
                        .font(.system(size: 9))
                        .foregroundColor(.secondary)
                    if bo.delay > 0 {
                        Text(String(format: "遅延: %.1f秒", bo.delay))
                            .font(.system(size: 9))
                            .foregroundColor(.orange)
                    }
                }
            }
        }
        .padding(6)
        .background(Color.orange.opacity(0.06))
        .cornerRadius(6)
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.orange.opacity(0.22), lineWidth: 0.8))
    }

    private var addAnimationCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("新規アニメーションを追加")
                .font(.caption2)
                .bold()

            HStack(spacing: 6) {
                TextField("対象 (例: テロップ / キャラクター立ち絵)", text: $newTargetName)
                    .textFieldStyle(.roundedBorder)
                    .font(.caption2)
            }

            HStack(spacing: 6) {
                Picker("種別", selection: $newKind) {
                    Text("ビルドイン").tag("buildIn")
                    Text("アクション").tag("action")
                    Text("ビルドアウト").tag("buildOut")
                }
                .labelsHidden()
                .frame(width: 95)

                Picker("効果", selection: $newEffect) {
                    ForEach(effectPresets, id: \.self) { eff in
                        Text(eff).tag(eff)
                    }
                }
                .labelsHidden()
            }

            HStack {
                Text("時間:").font(.caption2).foregroundColor(.secondary)
                TextField("秒", value: $newDuration, formatter: NumberFormatter())
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 50)
                Text("秒").font(.caption2)

                Spacer()

                Button("追加") {
                    addNewAnimation()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.mini)
            }
        }
        .padding(8)
        .background(Color.secondary.opacity(0.1))
        .cornerRadius(6)
    }

    private func kindBadgeInfo(_ kind: String) -> (label: String, color: Color) {
        switch kind.lowercased() {
        case "in", "buildin":
            return ("ビルドイン", .green)
        case "out", "buildout":
            return ("ビルドアウト", .red)
        default:
            return ("アクション", .orange)
        }
    }

    private func addNewAnimation() {
        let nextOrder = slide.animations.count + 1
        let target = newTargetName.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedTarget = target.isEmpty ? "キャラクター立ち絵" : target
        let dur = max(0.2, newDuration)

        let item = SlideAnimationItem(
            targetObjectName: resolvedTarget,
            animationKind: newKind,
            effect: newEffect,
            duration: dur,
            order: nextOrder,
            bounceCount: newEffect.contains("バウンス") ? 3 : nil,
            decay: newEffect.contains("バウンス") ? true : nil,
            rotationAngle: newEffect.contains("回転") ? 360.0 : nil,
            rotationCount: newEffect.contains("回転") ? 1 : nil
        )
        slide.animations.append(item)
        slide.buildOrder.append(BuildOrderItem(
            order: nextOrder,
            objectName: resolvedTarget,
            effect: newEffect,
            trigger: nextOrder == 1 ? "クリック時" : "前のアニメーションの後",
            delay: 0.0
        ))
        slide.animationTag = slide.animations.first?.effect ?? "なし"
        showAddRow = false
        onModified()
    }

    private func removeAnimation(at index: Int) {
        guard index >= 0 && index < slide.animations.count else { return }
        slide.animations.remove(at: index)
        if index < slide.buildOrder.count {
            slide.buildOrder.remove(at: index)
        }
        for i in 0..<slide.animations.count {
            slide.animations[i].order = i + 1
        }
        for i in 0..<slide.buildOrder.count {
            slide.buildOrder[i].order = i + 1
        }
        slide.animationTag = slide.animations.first?.effect ?? "なし"
        onModified()
    }
}
