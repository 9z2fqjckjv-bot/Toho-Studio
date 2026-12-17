import Foundation
import SwiftUI
import AVFoundation

// MARK: - Batch Voice Item Model
public struct BatchVoiceItem: Identifiable, Equatable {
    public var id: UUID = UUID()
    public var slideIndex: Int
    public var slideTitle: String
    public var slideType: String = "content"
    public var characterName: String
    public var text: String
    public var selectedTemplateId: UUID? = nil
    public var templateName: String = "標準"
    public var voiceType: VoiceType
    public var speed: Int = 100
    public var pitch: Int = 100
    public var effect: AudioEffectType = .none
    public var quality: AudioQualitySetting = .enhanced
    public var volume: Double = 1.0
    public var isSkipped: Bool = false
    public var skipReason: String? = nil
    public var isGenerated: Bool = false
    public var generatedWavData: Data? = nil
    public var generatedWavURL: URL? = nil
    public var audioDuration: Double = 3.0
    public var waveformPoints: [Float] = []
    public var animationDuration: Double? = nil
    public var animationNote: String? = nil
    public var slideDuration: Double = 3.0

    public var isTitleOrSectionHeader: Bool {
        return slideType == "title" || slideType == "sectionHeader" || (skipReason?.contains("タイトル") == true || skipReason?.contains("セクション") == true)
    }

    /// アニメーション指定時間または音声長に合わせたシーン表示時間（秒数）
    public var effectiveSceneDuration: Double {
        if let animDur = animationDuration, animDur > 0 {
            if isSkipped {
                return animDur
            }
            return max(animDur, audioDuration + 0.6)
        }
        let base = max(2.0, slideDuration)
        return isSkipped ? max(3.0, base) : max(base, audioDuration + 0.6)
    }

    public init(
        id: UUID = UUID(),
        slideIndex: Int,
        slideTitle: String,
        slideType: String = "content",
        characterName: String,
        text: String,
        selectedTemplateId: UUID? = nil,
        templateName: String = "標準",
        voiceType: VoiceType,
        speed: Int = 100,
        pitch: Int = 100,
        effect: AudioEffectType = .none,
        quality: AudioQualitySetting = .enhanced,
        volume: Double = 1.0,
        isSkipped: Bool = false,
        skipReason: String? = nil,
        animationDuration: Double? = nil,
        animationNote: String? = nil,
        slideDuration: Double = 3.0
    ) {
        self.id = id
        self.slideIndex = slideIndex
        self.slideTitle = slideTitle
        self.slideType = slideType
        self.characterName = characterName
        self.text = text
        self.selectedTemplateId = selectedTemplateId
        self.templateName = templateName
        self.voiceType = voiceType
        self.speed = speed
        self.pitch = pitch
        self.effect = effect
        self.quality = quality
        self.volume = volume
        self.isSkipped = isSkipped
        self.skipReason = skipReason
        self.animationDuration = animationDuration
        self.animationNote = animationNote
        self.slideDuration = slideDuration
    }
}

// MARK: - Speaker Template Mapping Model
public struct SpeakerTemplateMapping: Identifiable, Equatable {
    public var id: String { characterName }
    public var characterName: String
    public var templateId: UUID?
    public var templateName: String
    public var voiceType: VoiceType
    public var speed: Int
    public var pitch: Int
    public var isSkipped: Bool = false
    public var isCustomized: Bool = false

    public init(
        characterName: String,
        templateId: UUID? = nil,
        templateName: String = "標準",
        voiceType: VoiceType = .f1,
        speed: Int = 100,
        pitch: Int = 100,
        isSkipped: Bool = false,
        isCustomized: Bool = false
    ) {
        self.characterName = characterName
        self.templateId = templateId
        self.templateName = templateName
        self.voiceType = voiceType
        self.speed = speed
        self.pitch = pitch
        self.isSkipped = isSkipped
        self.isCustomized = isCustomized
    }
}

// MARK: - Slide Voice Batch Service
public final class SlideVoiceBatchService: ObservableObject {
    public static let shared = SlideVoiceBatchService()

    @Published public var isGenerating: Bool = false
    @Published public var progressCurrent: Int = 0
    @Published public var progressTotal: Int = 0
    @Published public var currentProcessingMessage: String = ""
    @Published public var lastBatchItems: [BatchVoiceItem] = []

    private init() {}

    /// スライド配列からセリフと話者を抽出して BatchVoiceItem の配列を作成
    public func extractBatchItems(
        from slides: [SlideItem],
        defaultEffect: AudioEffectType = .none,
        defaultQuality: AudioQualitySetting = .enhanced
    ) -> [BatchVoiceItem] {
        var items: [BatchVoiceItem] = []
        let appState = AppState.shared

        for slide in slides {
            let rawNote = slide.rawPresenterNote ?? slide.presenterNote
            let trimmedRawNote = rawNote.trimmingCharacters(in: .whitespacesAndNewlines)
            let isSilentTimingOnly = !trimmedRawNote.isEmpty &&
                SlideItem.cleanDialogueText(from: trimmedRawNote).isEmpty &&
                SlideItem.extractSpeakerFromBrackets(from: trimmedRawNote) == nil

            // セクション見出し・タイトルスライド、および表示時間指定のみの無音カードは音声を必ずスキップ
            let isHeaderOrTitle = slide.isTitleOrSectionHeader || isSilentTimingOnly
            let skipReason: String? = isHeaderOrTitle ? (
                slide.slideType == "title" ? "タイトルスライド (音声スキップ)" :
                (isSilentTimingOnly ? "表示時間指定のみ・無音カード (音声スキップ)" : "セクション見出し・クレジット (音声スキップ)")
            ) : nil
            let animDur = slide.animationTimingDuration
            let animNote = slide.animationTimingNote

            let sourceText = !trimmedRawNote.isEmpty ? rawNote : slide.telop
            let fallbackSpk = slide.characterName.isEmpty || slide.characterName == "なし" ? "メイン" : slide.characterName

            // 1. ノートまたはテロップを行ごとに解析（話者、セリフ、音量指定を完全分離）
            var dialogueLines = SlideItem.parseDialogueLines(from: sourceText, fallbackSpeaker: fallbackSpk)

            // パース結果が空の場合はフォールバック
            if dialogueLines.isEmpty {
                var speechText = slide.telop
                if !slide.displayPresenterNote.isEmpty && slide.displayPresenterNote != slide.title {
                    speechText = slide.displayPresenterNote
                }
                speechText = SlideItem.cleanDialogueText(from: speechText).trimmingCharacters(in: .whitespacesAndNewlines)
                if speechText.isEmpty {
                    speechText = slide.title.isEmpty ? "第\(slide.slideIndex)スライド" : slide.title
                }
                let normSpk = SlideItem.normalizeSpeakerName(fallbackSpk)
                dialogueLines = [SlideItem.ParsedDialogueLine(speaker: normSpk, text: speechText, volume: 1.0)]
            }

            for line in dialogueLines {
                let duo = AquesTalkBridge.duoSpeakers(from: line.speaker)
                let targetSpeakers = duo.isDuo ? [duo.speaker1, duo.speaker2] : [line.speaker]

                for rawSpk in targetSpeakers {
                    let spk = AppState.canonicalSpeakerName(rawSpk)
                    let speechText = line.text
                    let vol = line.volume

                    // 2. 話者に対応するVoiceTemplateを検索（旧「操夢」テンプレート名とも互換照合）
                    let matchedTemplate = appState.voiceTemplates.first(where: { tpl in
                        let tplChar = AppState.canonicalSpeakerName(tpl.characterName)
                        if tplChar == spk || tpl.characterName == spk || tpl.name.contains(spk) {
                            return true
                        }
                        if spk == "メイン" && (tpl.characterName == "操夢" || tpl.name.contains("操夢")) {
                            return true
                        }
                        if spk.contains("先代") && (tpl.characterName.contains("先代") || tpl.name.contains("先代")) {
                            return true
                        }
                        return false
                    })

                    let voiceType: VoiceType
                    let speed: Int
                    let pitch: Int
                    let tplId: UUID?
                    let tplName: String

                    if let tpl = matchedTemplate {
                        voiceType = tpl.voiceType
                        speed = tpl.speed
                        pitch = tpl.pitch
                        tplId = tpl.id
                        tplName = tpl.name
                    } else {
                        let preset = AquesTalkBridge.shared.characterPreset(for: spk)
                        voiceType = preset.voice
                        speed = preset.speed
                        pitch = preset.pitch
                        tplId = nil
                        tplName = "\(spk)標準 (\(preset.voice.rawValue))"
                    }

                    let item = BatchVoiceItem(
                        slideIndex: slide.slideIndex,
                        slideTitle: slide.title.isEmpty ? "スライド #\(slide.slideIndex)" : slide.title,
                        slideType: slide.slideType,
                        characterName: spk,
                        text: speechText,
                        selectedTemplateId: tplId,
                        templateName: tplName,
                        voiceType: voiceType,
                        speed: speed,
                        pitch: pitch,
                        effect: defaultEffect,
                        quality: defaultQuality,
                        volume: vol,
                        isSkipped: isHeaderOrTitle,
                        skipReason: skipReason,
                        animationDuration: animDur,
                        animationNote: animNote,
                        slideDuration: slide.duration
                    )
                    items.append(item)
                }
            }
        }

        return items
    }

    /// 特定の話者の全スライドに対してテンプレートを一括適用
    public func applyTemplateToSpeaker(
        speaker: String,
        template: VoiceTemplate,
        items: inout [BatchVoiceItem]
    ) {
        for i in 0..<items.count {
            if items[i].characterName == speaker {
                items[i].selectedTemplateId = template.id
                items[i].templateName = template.name
                items[i].voiceType = template.voiceType
                items[i].speed = template.speed
                items[i].pitch = template.pitch
            }
        }
    }

    /// スライドファイル (.tspm / .key / .json) からセリフと話者を抽出
    public func extractBatchItemsFromFile(
        url: URL,
        defaultEffect: AudioEffectType = .none,
        defaultQuality: AudioQualitySetting = .enhanced,
        completion: @escaping ([BatchVoiceItem]) -> Void
    ) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let loadedSlides = SlideRecognitionService.shared.extractSlidesFromPath(filePath: url.path)
            let items = self.extractBatchItems(from: loadedSlides, defaultEffect: defaultEffect, defaultQuality: defaultQuality)
            DispatchQueue.main.async {
                completion(items)
            }
        }
    }

    /// 全スライドの音声を一括生成 (非同期)
    public func synthesizeAll(
        items: [BatchVoiceItem],
        globalEffect: AudioEffectType? = nil,
        globalQuality: AudioQualitySetting? = nil,
        onProgress: ((Int, Int, BatchVoiceItem) -> Void)? = nil,
        completion: @escaping ([BatchVoiceItem]) -> Void
    ) {
        guard !items.isEmpty else {
            completion([])
            return
        }

        DispatchQueue.main.async {
            self.isGenerating = true
            self.progressTotal = items.count
            self.progressCurrent = 0
            self.currentProcessingMessage = "音声生成の準備中..."
        }

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            var updatedItems = items

            // プロジェクト保存先フォルダを用意
            let audioDir = self.getAudioStorageDirectory()

            for i in 0..<updatedItems.count {
                var item = updatedItems[i]

                // スキップ対象は音声生成を行わない
                if item.isSkipped {
                    DispatchQueue.main.async {
                        self.progressCurrent = i + 1
                        self.currentProcessingMessage = "スライド \(item.slideIndex)/\(items.count): スキップ [\(item.characterName)]"
                        onProgress?(i + 1, items.count, item)
                    }
                    updatedItems[i] = item
                    continue
                }

                let effect = globalEffect ?? item.effect
                let quality = globalQuality ?? item.quality

                DispatchQueue.main.async {
                    self.progressCurrent = i + 1
                    self.currentProcessingMessage = "スライド \(item.slideIndex)/\(items.count): \(item.characterName) 「\(item.text.prefix(20))...」 を生成中"
                    onProgress?(i + 1, items.count, item)
                }

                // AquesTalkで音声を合成 (音質改善 & エフェクト適用 & ピッチシフト、2人の場合はデュエット同時合成)
                let wavData: Data?
                if item.characterName.contains("&") {
                    wavData = AquesTalkBridge.shared.synthesizeDuoVoiceToWavData(
                        text: item.text,
                        speakerName: item.characterName,
                        customSpeed: item.speed != 100 ? item.speed : nil,
                        quality: quality,
                        effect: effect
                    )
                } else {
                    wavData = AquesTalkBridge.shared.synthesizeToWavData(
                        text: item.text,
                        speed: item.speed,
                        voice: item.voiceType,
                        pitch: item.pitch,
                        quality: quality,
                        effect: effect
                    )
                }

                if let data = wavData {
                    item.generatedWavData = data
                    item.isGenerated = true

                    // ディスクに保存 (同一スライド内に同一話者の複数セリフがある場合は連番サフィックスを付与)
                    let safeChar = item.characterName.replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: ":", with: "_")
                    let sameSlidePrevCount = updatedItems[0..<i].filter { $0.slideIndex == item.slideIndex && $0.characterName == item.characterName }.count
                    let suffix = sameSlidePrevCount > 0 ? "_\(sameSlidePrevCount + 1)" : ""
                    let fileName = String(format: "Slide_%03d_%@%@.wav", item.slideIndex, safeChar, suffix)
                    let fileURL = audioDir.appendingPathComponent(fileName)
                    try? data.write(to: fileURL)
                    item.generatedWavURL = fileURL

                    // 再生時間・波形データ推定 (WAVヘッダ情報またはサンプル数より)
                    let duration = self.estimateWavDuration(data: data)
                    item.audioDuration = max(1.5, duration)
                    item.waveformPoints = self.generateWaveformPoints(from: data, count: 24)
                } else {
                    item.audioDuration = max(2.0, Double(item.text.count) * 0.25)
                    item.waveformPoints = (0..<24).map { _ in Float.random(in: 0.2...0.8) }
                }

                item.effect = effect
                item.quality = quality
                updatedItems[i] = item

                // UI更新と軽微な間隔
                usleep(50000) // 50ms
            }

            DispatchQueue.main.async {
                self.isGenerating = false
                self.lastBatchItems = updatedItems
                let generatedCount = updatedItems.filter { $0.isGenerated && !$0.isSkipped }.count
                self.currentProcessingMessage = "全 \(items.count) 件中 \(generatedCount) スライドの音声を生成しました！"
                completion(updatedItems)
            }
        }
    }

    /// 生成した音声をサウンドメーカーのタイムライン（SoundClip）に一括配置
    public func applyToSoundMakerTimeline(items: [BatchVoiceItem]) {
        let appState = AppState.shared

        // 話者ごとのトラックがなければ自動追加
        ensureTracksExist(for: items.filter { !$0.isSkipped })

        // 既存の音声クリップ（Voice）をクリアまたは置き換え
        appState.soundClips.removeAll(where: { $0.type == "Voice" })

        // スライド順序を維持した一意なスライド番号一覧
        var orderedSlideIndices: [Int] = []
        for it in items {
            if !orderedSlideIndices.contains(it.slideIndex) {
                orderedSlideIndices.append(it.slideIndex)
            }
        }

        // スライド情報からMovieScene一覧を同期構築（既存アセット・アニメーション尺を保護）
        var existingSceneMap: [Int: MovieScene] = [:]
        for (i, sc) in appState.movieScenes.enumerated() {
            existingSceneMap[i + 1] = sc
        }
        var updatedScenes: [MovieScene] = []
        var currentPosition: Double = 0.0

        for slideIdx in orderedSlideIndices {
            let slideItems = items.filter { $0.slideIndex == slideIdx }
            guard let firstItem = slideItems.first else { continue }

            let matchedSlide = appState.slides.first(where: { $0.slideIndex == slideIdx })
            let existingScene = existingSceneMap[slideIdx]

            // スライドにアニメーションがある場合の最小必要尺を算出（同時実行ビルドを考慮）
            var minAnimDur: Double = max(firstItem.animationDuration ?? 0.0, matchedSlide?.animationTimingDuration ?? 0.0)
            let candidateVideo = (matchedSlide?.animationVideoPath?.isEmpty == false ? matchedSlide?.animationVideoPath : nil) ?? existingScene?.videoPath
            if let sAnims = matchedSlide?.animations, !sAnims.isEmpty {
                minAnimDur = max(minAnimDur, MovieScene.effectiveAnimationDuration(animations: sAnims, buildOrder: matchedSlide?.buildOrder ?? []))
            } else if let eAnims = existingScene?.slideAnimations, !eAnims.isEmpty {
                minAnimDur = max(minAnimDur, MovieScene.effectiveAnimationDuration(animations: eAnims))
            } else if let vPath = candidateVideo, !vPath.isEmpty, FileManager.default.fileExists(atPath: vPath) {
                let sec = CMTimeGetSeconds(AVURLAsset(url: URL(fileURLWithPath: vPath)).duration)
                if sec.isFinite && sec > 0.05 {
                    minAnimDur = max(minAnimDur, sec)
                }
            }

            // シーンの長さ決定: セリフ音声長に合わせつつ、アニメーションがあるスライドはアニメーション尺も保証
            // デュオユニゾン（2人が同一テキストをユニゾン発話）の場合は最大尺、掛け合いは合計尺
            let validVoicesForDur = slideItems.filter { !$0.isSkipped }
            let isDuoUnison = validVoicesForDur.count == 2 && validVoicesForDur[0].text == validVoicesForDur[1].text
            let totalVoiceDuration: Double
            if isDuoUnison {
                totalVoiceDuration = validVoicesForDur.map { $0.audioDuration }.max() ?? 0.0
            } else {
                totalVoiceDuration = validVoicesForDur.reduce(0.0) { $0 + $1.audioDuration }
            }
            let sceneDuration: Double
            if totalVoiceDuration > 0.05 {
                sceneDuration = max(totalVoiceDuration, minAnimDur)
            } else if minAnimDur > 0.05 {
                sceneDuration = minAnimDur
            } else {
                sceneDuration = max(2.5, firstItem.slideDuration)
            }

            // MovieScene の生成/更新
            var rawTitle = matchedSlide?.title.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if rawTitle.isEmpty {
                rawTitle = firstItem.slideTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            while rawTitle.hasPrefix("シーン \(slideIdx):") || rawTitle.hasPrefix("シーン\(slideIdx):") {
                let prefixLen = rawTitle.hasPrefix("シーン \(slideIdx):") ? ("シーン \(slideIdx):").count : ("シーン\(slideIdx):").count
                rawTitle = String(rawTitle.dropFirst(prefixLen)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            let finalTitle: String
            if rawTitle.isEmpty || rawTitle == "シーン \(slideIdx)" || rawTitle == "スライド #\(slideIdx)" {
                finalTitle = "シーン \(slideIdx)"
            } else {
                finalTitle = "シーン \(slideIdx): \(rawTitle)"
            }

            let telopText = matchedSlide?.telop.isEmpty == false ? SlideItem.cleanDialogueText(from: matchedSlide!.telop) : firstItem.text
            let resolvedAnimations: [SlideAnimationItem]? = (matchedSlide?.animations.isEmpty == false ? matchedSlide?.animations : nil) ?? existingScene?.slideAnimations
            let resolvedVideoPath: String? = candidateVideo
            let resolvedSlideImgPath: String? = (matchedSlide?.slideImagePath?.isEmpty == false ? matchedSlide?.slideImagePath : nil) ?? existingScene?.slideImagePath
            let resolvedBgPath: String? = (matchedSlide?.backgroundImagePath?.isEmpty == false ? matchedSlide?.backgroundImagePath : nil) ?? existingScene?.backgroundImagePath
            let resolvedCharPath: String? = (matchedSlide?.characterImagePath?.isEmpty == false ? matchedSlide?.characterImagePath : nil) ?? existingScene?.characterImagePath
            let slideHasAnim = (resolvedAnimations?.isEmpty == false) || (resolvedVideoPath?.isEmpty == false)
            let finalAnimName: String = {
                if let tag = matchedSlide?.animationTag, !tag.isEmpty, tag != "なし" { return tag }
                if let firstEff = resolvedAnimations?.first?.effect, !firstEff.isEmpty { return firstEff }
                if let exAnim = existingScene?.animationName, !exAnim.isEmpty, exAnim != "なし" { return exAnim }
                return slideHasAnim ? "アニメーション" : "なし"
            }()

            // 話者名: 2人の場合は "A&B"（同一話者の場合は重複させず単一話者名）
            let sceneCharacter: String
            if slideItems.count >= 2 {
                let c1 = AppState.canonicalSpeakerName(slideItems[0].characterName)
                let c2 = AppState.canonicalSpeakerName(slideItems[1].characterName)
                if c1 == c2 {
                    sceneCharacter = c1
                } else {
                    sceneCharacter = "\(c1)&\(c2)"
                }
            } else {
                sceneCharacter = AppState.canonicalSpeakerName(firstItem.characterName)
            }

            // スキップされていない音声アイテム
            let validVoices = slideItems.filter { !$0.isSkipped }
            let v1 = validVoices.first
            let v2 = validVoices.count >= 2 ? validVoices[1] : nil
            let v2Offset = (v1 != nil && v2 != nil && !isDuoUnison) ? (v1?.audioDuration ?? 0.0) : 0.0
            let hasSlideOrVideo = (resolvedSlideImgPath?.isEmpty == false) || (resolvedVideoPath?.isEmpty == false)
            let v1TrackId: String? = v1.map { AppState.canonicalVoiceTrackSpec(for: $0.characterName).id }

            let scene = MovieScene(
                title: finalTitle,
                duration: sceneDuration,
                slideTitle: "スライド #\(slideIdx)",
                backgroundName: matchedSlide?.backgroundName ?? existingScene?.backgroundName ?? "神社",
                characterName: sceneCharacter,
                telop: telopText,
                audioTrack: validVoices.isEmpty ? nil : (v1TrackId ?? "track_voice"),
                animationName: finalAnimName,
                transitionName: matchedSlide?.transitionEffect ?? existingScene?.transitionName,
                animationDuration: firstItem.animationDuration ?? matchedSlide?.animationTimingDuration ?? existingScene?.animationDuration,
                animationNote: firstItem.animationNote ?? matchedSlide?.animationTimingNote ?? existingScene?.animationNote,
                slideImagePath: resolvedSlideImgPath,
                videoPath: resolvedVideoPath,
                backgroundImagePath: resolvedBgPath,
                characterImagePath: resolvedCharPath,
                voiceAudioPath: v1?.generatedWavURL?.path,
                voiceCharacter: v1.map { AppState.canonicalSpeakerName($0.characterName) },
                voiceDuration: v1?.audioDuration,
                voice2AudioPath: v2?.generatedWavURL?.path,
                voice2Character: v2.map { AppState.canonicalSpeakerName($0.characterName) },
                voice2Duration: v2?.audioDuration,
                voice2StartTimeOffset: v2Offset,
                showTelopOverlay: existingScene?.showTelopOverlay ?? (hasSlideOrVideo ? false : nil),
                slideAnimations: resolvedAnimations,
                transitionDuration: matchedSlide?.transitionDuration ?? existingScene?.transitionDuration
            )
            updatedScenes.append(scene)

            // 各話者の音声クリップを作成して配置（デュオユニゾンの場合は同一開始時刻、複数セリフは順次再生）
            var clipStartTime = currentPosition
            for item in validVoices {
                if let track = findTrack(for: item.characterName) {
                    let clipName = "[\(item.characterName)] \(item.text)"
                    let phonetic = AquesTalkBridge.shared.convertToVoiceSymbol(text: item.text)

                    let clip = SoundClip(
                        name: clipName,
                        type: "Voice",
                        character: item.characterName,
                        text: item.text,
                        voiceSymbol: phonetic,
                        duration: item.audioDuration,
                        volume: item.volume,
                        speed: item.speed,
                        startTime: isDuoUnison ? currentPosition : clipStartTime,
                        trackId: track.id,
                        pan: track.pan,
                        colorHex: track.colorHex,
                        waveformPoints: item.waveformPoints,
                        sceneIndex: item.slideIndex,
                        audioFilePath: item.generatedWavURL?.path,
                        voiceType: item.voiceType,
                        pitch: item.pitch
                    )
                    appState.soundClips.append(clip)
                    // 次のセリフは前のセリフの終了直後に隙間なく開始
                    if !isDuoUnison {
                        clipStartTime += item.audioDuration
                    }
                }
            }

            // 次のシーンの開始位置（スライドごとに1回だけ進める）
            currentPosition += sceneDuration
        }

        if !updatedScenes.isEmpty {
            appState.movieScenes = updatedScenes
            appState.purgeOrphanSoundClips(maxSceneCount: updatedScenes.count)
        }

        // BGMトラックがなければデフォルトBGMクリップも用意（未設定の場合）
        if !appState.soundClips.contains(where: { $0.type == "BGM" }) && currentPosition > 0 {
            let bgmClip = SoundClip(
                name: "BGM: 少女綺想曲 〜 Dream Battle",
                type: "BGM",
                duration: currentPosition,
                volume: 0.6,
                startTime: 0.0,
                trackId: "track_bgm",
                colorHex: "#9B59B6",
                waveformPoints: [0.5, 0.6, 0.7, 0.55, 0.8, 0.65, 0.7, 0.6, 0.75, 0.6],
                spanStartSceneIndex: 1,
                spanEndSceneIndex: max(1, updatedScenes.count),
                fadeInDuration: 1.5,
                fadeOutDuration: 2.0,
                isLooping: true
            )
            appState.soundClips.append(bgmClip)
        }

        if let movieIdx = appState.soundClips.firstIndex(where: { $0.type == "Movie" }), currentPosition > 0 {
            appState.soundClips[movieIdx].duration = currentPosition
        }

        appState.totalDuration = max(currentPosition, 1.0)
        appState.resolveMovieScenesMedia()
        appState.syncSceneAndClipTimings(autoFitDuration: true)
        appState.log("全スライド (\(updatedScenes.count) シーン) の音声をシーンごとにタイムラインへ配置しました (総尺: \(String(format: "%.1f", appState.movieTotalDuration))秒)")
    }

    // MARK: - Helpers
    private func getAudioStorageDirectory() -> URL {
        let fileManager = FileManager.default
        var audioDir = URL(fileURLWithPath: TohoStudioPaths.shared.generatedAudioDir, isDirectory: true)
        let projKey = AppState.normalizeProjectKey(AppState.shared.currentProjectName)
        if !projKey.isEmpty {
            audioDir = audioDir.appendingPathComponent(projKey, isDirectory: true)
        }
        if !fileManager.fileExists(atPath: audioDir.path) {
            try? fileManager.createDirectory(at: audioDir, withIntermediateDirectories: true)
        }
        return audioDir
    }

    private func estimateWavDuration(data: Data) -> Double {
        guard data.count > 44 else { return 2.0 }
        // 簡易サンプリングレート取得
        let sampleRate = Double(data.withUnsafeBytes { $0.load(fromByteOffset: 24, as: UInt32.self) })
        let channels = Double(data.withUnsafeBytes { $0.load(fromByteOffset: 22, as: UInt16.self) })
        let bitsPerSample = Double(data.withUnsafeBytes { $0.load(fromByteOffset: 34, as: UInt16.self) })

        if sampleRate > 0 && channels > 0 && bitsPerSample > 0 {
            let bytesPerSec = sampleRate * channels * (bitsPerSample / 8.0)
            let pcmBytes = Double(data.count - 44)
            return pcmBytes / bytesPerSec
        }
        return 2.5
    }

    private func generateWaveformPoints(from wavData: Data, count: Int) -> [Float] {
        guard wavData.count > 44 else {
            return (0..<count).map { _ in Float.random(in: 0.2...0.9) }
        }

        let pcmData = wavData.subdata(in: 44..<wavData.count)
        let sampleCount = pcmData.count / 2
        guard sampleCount > count else {
            return (0..<count).map { _ in Float.random(in: 0.2...0.9) }
        }

        var points = [Float](repeating: 0.2, count: count)
        let step = sampleCount / count

        pcmData.withUnsafeBytes { rawPtr in
            let int16Ptr = rawPtr.bindMemory(to: Int16.self)
            for i in 0..<count {
                var maxAmp: Float = 0.0
                let start = i * step
                let end = min(sampleCount, (i + 1) * step)
                for s in start..<end {
                    let amp = abs(Float(int16Ptr[s])) / 32768.0
                    if amp > maxAmp { maxAmp = amp }
                }
                points[i] = max(0.12, min(1.0, maxAmp * 1.3))
            }
        }
        return points
    }

    private func ensureTracksExist(for items: [BatchVoiceItem]) {
        let appState = AppState.shared
        appState.normalizeAndConsolidateAudioTracksAndClips()
        var seen = Set<String>()
        for item in items {
            let norm = AppState.canonicalSpeakerName(item.characterName)
            guard !norm.isEmpty, !seen.contains(norm) else { continue }
            seen.insert(norm)
            _ = appState.ensureVoiceTrack(for: norm)
        }
    }

    private func findTrack(for characterName: String) -> AudioTrack? {
        let appState = AppState.shared
        let norm = AppState.canonicalSpeakerName(characterName)
        guard !norm.isEmpty else {
            return appState.audioTracks.first(where: { $0.type == "voice" }) ?? appState.audioTracks.first
        }
        return appState.ensureVoiceTrack(for: norm)
    }
}
