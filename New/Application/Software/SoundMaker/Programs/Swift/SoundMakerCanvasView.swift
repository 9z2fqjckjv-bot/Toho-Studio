import TohoCore
import SwiftUI
import AppKit
import AVFoundation

// MARK: - Logic Pro Style Colors
private struct DAWTheme {
    static let windowBackground = Color(red: 0.12, green: 0.13, blue: 0.14) // #1F2124
    static let timelineBackground = Color(red: 0.15, green: 0.16, blue: 0.17) // #26292C
    static let trackHeaderBackground = Color(red: 0.18, green: 0.19, blue: 0.21) // #2E3136
    static let trackBorder = Color(red: 0.24, green: 0.25, blue: 0.28) // #3D4047
    static let gridLine = Color.white.opacity(0.06)
    static let rulerBackground = Color(red: 0.14, green: 0.15, blue: 0.16) // #242629
    static let stripBackground = Color(red: 0.10, green: 0.11, blue: 0.12)
    static let playheadColor = Color(red: 0.22, green: 0.65, blue: 1.0) // Logic cyan
    static let meterGreen = Color(red: 0.2, green: 0.85, blue: 0.4)
    static let meterYellow = Color(red: 0.95, green: 0.8, blue: 0.2)
    static let meterRed = Color(red: 0.95, green: 0.3, blue: 0.3)
}

public struct SoundMakerView: View {
    @ObservedObject var appState = AppState.shared
    @ObservedObject var aquesTalk = AquesTalkBridge.shared
    @ObservedObject var soundManager = SoundMakerAudioManager.shared
    @ObservedObject var aiSoundService = AISoundGeneratorService.shared

    // AIサウンド生成ステート
    @State private var aiSoundMode: String = "bgm"
    @State private var showAIDrawer: Bool = true

    // Timeline State
    @State private var currentTime: Double = 0.0
    @State private var isPlaying: Bool = false
    @State private var playbackTimer: Timer? = nil
    @State private var playbackStartMediaTime: Double = 0.0
    @State private var playbackStartTimeOffset: Double = 0.0
    @State private var zoomScale: Double = 28.0 // pixels per second
    @State private var selectedClipId: UUID? = nil
    @State private var selectedTrackId: String = "track_movie"
    @State private var draggingClipId: UUID? = nil
    @State private var dragInitialStartTime: Double = 0.0
    @State private var showAquesTalkDrawer: Bool = false
    @State private var showTemplate2AIGenerator: Bool = false
    @State private var showTemplate2AquesTalk: Bool = false

    // Scene Selection & Editor State (シーン欄から切り替えて編集)
    @State private var selectedSceneIndex: Int = 1
    @State private var inspectorTab: String = "scene" // "scene", "region", "generator"
    @State private var showSpanAudioInsertSheet: Bool = false
    @State private var isRegeneratingVoice: Bool = false
    @State private var playingClipPreviewId: UUID? = nil

    // LCD Transport State
    @State private var tempoBPM: Int = 120
    @State private var timeSignature: String = "4/4 Cmaj"

    // AquesTalk Generator State (ゆっくりボイスメーカー準拠)
    @State private var inputSpeechText: String = "ゆっくりしていってね！"
    @State private var convertedVoiceSymbol: String = "ユックリシテイッテネ"
    @State private var speechSpeed: Int = 100
    @State private var isSynthesizing: Bool = false
    @State private var targetCharacter: String = "博麗霊夢"
    @State private var selectedEffect: AudioEffectType = .none
    @State private var selectedQuality: AudioQualitySetting = .enhanced

    // Batch Voice Generation Sheet
    @State private var showBatchVoiceGenerationSheet: Bool = false
    @State private var showSceneVoiceManagerSheet: Bool = false
    @State private var showDictionarySheet: Bool = false
    @State private var showScoreViewerSheet: Bool = false
    @State private var scoreViewerInitialURL: URL? = nil
    @State private var selectedClipForCharFade: SoundClip? = nil
    @ObservedObject var cloudLinuxService = CloudVirtualLinuxService.shared

    @State private var showHomeScreen: Bool = false
    @State private var showExportAudioSheet: Bool = false
    @State private var audioExportFormat: String = "WAV (非圧縮・最高音質)"
    @State private var audioExportScope: SoundMakerExporter.ExportScope = .masterMix
    @State private var audioExportSampleRate: Int = 44100
    @State private var audioExportBitDepth: Int = 16
    @State private var audioExportBitrate: String = "192k"
    @State private var audioExportNormalize: Bool = true
    @State private var isExportingAudio: Bool = false
    @State private var audioExportProgress: Double = 0.0
    @State private var audioExportStatusText: String = ""
    @State private var showExportAudioErrorAlert: Bool = false
    @State private var exportAudioErrorMessage: String = ""

    // Meter animation level (0.0 ... 1.0)
    @State private var currentMeterLevel: Double = 0.65

    private let embeddedLeftPanel: AnyView?
    private let embeddedBottomBar: AnyView?
    private let useEmbeddedTemplateLayout: Bool
    private let activeV3Template: SoundMakerV3Template
    private let onSelectTemplate: ((SoundMakerV3Template) -> Void)?
    private let onOpenDialogueGenerator: (() -> Void)?
    private let onOpenSlidePicker: (() -> Void)?
    private let onOpenSESettings: (() -> Void)?
    private let onOpenInstrumentSheet: (() -> Void)?
    private let onOpenOptions: (() -> Void)?
    private let onSelectedClipChanged: ((UUID?) -> Void)?

    /// 全シーン・全クリップの総尺に応じた動的タイムライン時間長
    private var totalTimelineDuration: Double {
        let scenes = activeSceneList()
        let scenesTotal = scenes.reduce(0.0) { $0 + $1.duration }
        let maxClipEnd = appState.soundClips.compactMap { clip -> Double? in
            if let sIdx = clip.spanStartSceneIndex ?? clip.sceneIndex, !scenes.isEmpty, sIdx > scenes.count {
                return nil
            }
            let start = resolvedClipDisplayStartTime(clip, scenes: scenes)
            let dur = resolvedClipDisplayDuration(clip, displayStartTime: start, scenes: scenes)
            return start + dur
        }.max() ?? 0.0
        return max(120.0, max(scenesTotal, maxClipEnd) + 15.0)
    }

    private func resolvedClipDisplayStartTime(_ clip: SoundClip, scenes: [MovieScene]) -> Double {
        if draggingClipId == clip.id {
            return clip.startTime
        }
        if let sIdx = clip.spanStartSceneIndex ?? clip.sceneIndex,
           sIdx >= 1 && sIdx <= scenes.count,
           let rel = clip.sceneRelativeStartTime {
            let sRange = sceneTimeRange(index: sIdx - 1)
            return sRange.start + rel
        }
        return clip.startTime
    }

    private func resolvedClipDisplayDuration(_ clip: SoundClip, displayStartTime: Double, scenes: [MovieScene]) -> Double {
        let baseDur = clip.duration
        guard (clip.type == "SE" || clip.type == "BGM"),
              clip.isCutOffOnSceneEnd,
              let targetCutIdx = clip.spanEndSceneIndex ?? clip.sceneIndex,
              targetCutIdx >= 1 && targetCutIdx <= scenes.count else {
            return baseDur
        }
        let sRange = sceneTimeRange(index: targetCutIdx - 1)
        let evaluatedDur = clip.isLooping ? max(clip.duration, clip.effectiveDuration) : clip.effectiveDuration
        if (displayStartTime + evaluatedDur) > sRange.end {
            return max(0.1, sRange.end - displayStartTime)
        }
        return baseDur
    }

    private var inspectorWidthForLayout: CGFloat {
        switch appState.layoutMode {
        case "インスペクター重視": return 400
        case "プレビュー最大化": return 380
        case "タイムライン重視": return 280
        default: return 350
        }
    }

    public init(
        embeddedLeftPanel: AnyView? = nil,
        embeddedBottomBar: AnyView? = nil,
        useEmbeddedTemplateLayout: Bool = false,
        activeV3Template: SoundMakerV3Template = .template1TrackHeaders,
        onSelectTemplate: ((SoundMakerV3Template) -> Void)? = nil,
        onOpenDialogueGenerator: (() -> Void)? = nil,
        onOpenSlidePicker: (() -> Void)? = nil,
        onOpenSESettings: (() -> Void)? = nil,
        onOpenInstrumentSheet: (() -> Void)? = nil,
        onOpenOptions: (() -> Void)? = nil,
        onSelectedClipChanged: ((UUID?) -> Void)? = nil
    ) {
        self.embeddedLeftPanel = embeddedLeftPanel
        self.embeddedBottomBar = embeddedBottomBar
        self.useEmbeddedTemplateLayout = useEmbeddedTemplateLayout
        self.activeV3Template = activeV3Template
        self.onSelectTemplate = onSelectTemplate
        self.onOpenDialogueGenerator = onOpenDialogueGenerator
        self.onOpenSlidePicker = onOpenSlidePicker
        self.onOpenSESettings = onOpenSESettings
        self.onOpenInstrumentSheet = onOpenInstrumentSheet
        self.onOpenOptions = onOpenOptions
        self.onSelectedClipChanged = onSelectedClipChanged
    }

    public var body: some View {
        Group {
            if showHomeScreen {
                // 仕様書スライド 215: サウンドメーカー ホーム画面（左右にGoogle広告枠）
                SoundMakerSpecHomeView(
                    onImportMaterial: {
                        appState.currentModule = .materialStudio
                        showHomeScreen = false
                    },
                    onImportMp3: {
                        let panel = NSOpenPanel()
                        panel.allowsMultipleSelection = false
                        panel.canChooseFiles = true
                        panel.allowedContentTypes = [.mp3, .audio]
                        panel.message = "音声ファイル (MP3/WAV) を選択してください"
                        if panel.runModal() == .OK, let url = panel.url {
                            let asset = AVURLAsset(url: url)
                            let seconds = CMTimeGetSeconds(asset.duration)
                            let duration = (seconds.isFinite && seconds > 0.05) ? seconds : 5.0
                            let clip = SoundClip(
                                id: UUID(),
                                name: url.deletingPathExtension().lastPathComponent,
                                type: "SE",
                                duration: duration,
                                startTime: currentTime,
                                trackId: "track_se",
                                colorHex: "#33C759",
                                audioFilePath: url.path
                            )
                            appState.soundClips.append(clip)
                            appState.updateClipSceneTiming(clipId: clip.id)
                            showHomeScreen = false
                        }
                    },
                    onGenerateVoice: {
                        showAquesTalkDrawer = true
                        showHomeScreen = false
                    },
                    onStartEmpty: {
                        showHomeScreen = false
                    },
                    onLoadExisting: {
                        let panel = NSOpenPanel()
                        panel.allowsMultipleSelection = false
                        panel.canChooseFiles = true
                        panel.message = "既存のサウンドファイル (.tssm) を選択してください"
                        if panel.runModal() == .OK, let url = panel.url {
                            appState.loadSoundMakerProject(from: url)
                            showHomeScreen = false
                        }
                    }
                )
            } else {
                // 仕様書スライド 220: 編集画面（原則方針スライド246準拠: 編集画面上には一切の広告を表示しない）
                editorView
            }
        }
    }

    private var editorView: some View {
        VStack(spacing: 0) {
            if useEmbeddedTemplateLayout {
                // 3-Zone Resizable, Non-Hideable Layout:
                // Left = ALL Template Content (Templates 1-9)
                // Right = Timeline ONLY (with compact transport + zoom header)
                // Bottom = 「全機能一覧」 ALWAYS displayed (fixed, non-hideable)
                VSplitView {
                    HSplitView {
                        embeddedV3LeftTemplateView
                            .frame(minWidth: 240, idealWidth: 340, maxWidth: .infinity, minHeight: 200, maxHeight: .infinity)
                            .background(DAWTheme.windowBackground)

                        VStack(spacing: 0) {
                            compactTimelineTransportBar
                            Divider().background(DAWTheme.trackBorder)
                            dawTimelineAreaView
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                        .frame(minWidth: 420, maxWidth: .infinity, minHeight: 200, maxHeight: .infinity)
                        .background(DAWTheme.timelineBackground)
                    }
                    .frame(minHeight: 240, maxHeight: .infinity)

                    soundAllFeaturesBottomPanel
                        .frame(minHeight: 115, idealHeight: 145, maxHeight: .infinity)
                        .background(Color(red: 0.14, green: 0.15, blue: 0.17))
                }
            } else {
                // Standalone fallback (non-hideable, freely resizable)
                compactTimelineTransportBar
                Divider().background(DAWTheme.trackBorder)
                HSplitView {
                    dawInspectorAndMixerView
                        .frame(minWidth: 260, idealWidth: inspectorWidthForLayout, maxWidth: .infinity)
                        .background(DAWTheme.windowBackground)

                    dawTimelineAreaView
                        .frame(minWidth: 420, maxWidth: .infinity)
                        .background(DAWTheme.timelineBackground)
                }
            }
        }
        .onChange(of: selectedClipId) { newId in
            onSelectedClipChanged?(newId)
        }
        .background(DAWTheme.windowBackground)
        .sheet(isPresented: $showExportAudioSheet) {
            exportAudioDialog
        }
        .sheet(isPresented: $showBatchVoiceGenerationSheet) {
            BatchVoiceGenerationSheet()
        }
        .sheet(isPresented: $showSceneVoiceManagerSheet) {
            SceneVoiceManagerSheet(initialSceneIndex: selectedSceneIndex)
        }
        .sheet(isPresented: $showSpanAudioInsertSheet) {
            SpanAudioInsertSheet(initialStartScene: selectedSceneIndex)
        }
        .sheet(isPresented: $showScoreViewerSheet) {
            ScoreViewerSheetView(initialAudioURL: scoreViewerInitialURL)
        }
        .sheet(isPresented: $showDictionarySheet) {
            SoundMakerDictionarySheet()
        }
        .sheet(item: $selectedClipForCharFade) { clip in
            charFadeSelectorSheet(for: clip)
        }
        .alert(isPresented: $showExportAudioErrorAlert) {
            Alert(
                title: Text("音声書き出しエラー"),
                message: Text(exportAudioErrorMessage),
                dismissButton: .default(Text("OK"))
            )
        }
        .onAppear {
            ensureDefaultTracksAndClips()
            if !appState.soundClips.isEmpty {
                appState.purgeOrphanSoundClips()
                let repaired = appState.resolveAndRepairAudioPaths(for: appState.soundClips)
                appState.soundClips = repaired
                appState.ensureTracksForClips(repaired)
                appState.syncClipsToMovieScenes(repaired)
            }

            let scenes = activeSceneList()
            // サウンドメーカー以外の画面から戻ってきた際に、直前のシーン表示位置を正確に復元
            let targetScene = (appState.soundMakerSelectedSceneIndex >= 1 && appState.soundMakerSelectedSceneIndex <= scenes.count)
                ? appState.soundMakerSelectedSceneIndex
                : ((appState.selectedSceneIndex + 1 >= 1 && appState.selectedSceneIndex + 1 <= scenes.count) ? (appState.selectedSceneIndex + 1) : 1)

            selectedSceneIndex = targetScene
            appState.soundMakerSelectedSceneIndex = targetScene
            appState.selectedSceneIndex = targetScene - 1

            if appState.soundMakerCurrentTime > 0.0 {
                currentTime = min(totalTimelineDuration, appState.soundMakerCurrentTime)
            } else {
                seekToScene(index: targetScene - 1)
            }

            let sceneClips = voiceClips(for: targetScene)
            if let firstSceneClip = sceneClips.first {
                selectedClipId = firstSceneClip.id
            } else if let firstClip = appState.soundClips.first {
                selectedClipId = firstClip.id
            }
            syncSelectionToLoadedProject(scenes: scenes)
        }
        .onChange(of: appState.movieScenes) { newScenes in
            syncSelectionToLoadedProject(scenes: newScenes)
        }
        .onChange(of: appState.soundClips.count) { _ in
            syncSelectionToLoadedProject(scenes: activeSceneList())
        }
        .onDisappear {
            stopPlayback()
        }
    }

    // MARK: - V3 Consolidated Left Panel Templates (Zero v2.9.5 Feature Loss)
    @ViewBuilder
    private var embeddedV3LeftTemplateView: some View {
        switch activeV3Template {
        case .template1TrackHeaders:
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    // 全ライン見出しとトラック一覧
                    VStack(alignment: .leading, spacing: 6) {
                        Text("全ライン見出しとトラック情報")
                            .font(.caption.bold())
                            .foregroundColor(.white)
                        ForEach(appState.audioTracks) { track in
                            HStack(spacing: 8) {
                                Circle().fill(Color.accentColor).frame(width: 8, height: 8)
                                Text(track.name)
                                    .font(.caption.bold())
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                Spacer()
                                Text(track.isMuted ? "MUTE" : "ON")
                                    .font(.caption2)
                                    .foregroundColor(track.isMuted ? .orange : .green)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(selectedTrackId == track.id ? Color.accentColor.opacity(0.25) : Color.white.opacity(0.05))
                            .cornerRadius(5)
                            .contentShape(Rectangle())
                            .onTapGesture { selectedTrackId = track.id }
                        }
                    }
                    .padding(8)
                    .background(DAWTheme.trackHeaderBackground)
                    .cornerRadius(8)

                    // 同期動画プレビュー
                    sceneMoviePreviewCard

                    // シーン別キャラクターボイス・BGM・SEエディタ
                    sceneAudioEditorCard

                    // トラック＆マスターチャンネルストリップ（ボリューム・パン・ミュート・ソロ・メーター）
                    dualChannelStripView
                }
                .padding(8)
            }
            .environment(\.colorScheme, .dark)

        case .template2AssetStudio:
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    V3EmbeddedAssetStudioPanel(
                        title: "素材スタジオ (音声 — クリックでタイムラインへ追加＆試聴)",
                        allowedTypes: ["音声"],
                        actionLabel: "挿入＆試聴",
                        onSelect: { item in
                            insertAndAuditionAssetMaterial(item)
                        }
                    )
                    .frame(minHeight: 240)

                    DisclosureGroup(isExpanded: $showTemplate2AIGenerator) {
                        aiSoundGeneratorCard
                            .padding(.top, 6)
                    } label: {
                        Label("AIサウンド生成 (BGM / SE)", systemImage: "sparkles")
                            .font(.caption.bold())
                            .foregroundColor(.yellow)
                    }
                    .padding(8)
                    .background(DAWTheme.trackHeaderBackground)
                    .cornerRadius(8)

                    DisclosureGroup(isExpanded: $showTemplate2AquesTalk) {
                        aquesTalkQuickGeneratorCard
                            .padding(.top, 6)
                    } label: {
                        Label("AquesTalk クイック音声生成", systemImage: "waveform.badge.mic")
                            .font(.caption.bold())
                            .foregroundColor(.cyan)
                    }
                    .padding(8)
                    .background(DAWTheme.trackHeaderBackground)
                    .cornerRadius(8)
                }
                .padding(8)
            }
            .environment(\.colorScheme, .dark)

        case .template7AudioDetail:
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("選択中の音声ファイル詳細")
                            .font(.headline)
                            .foregroundColor(.white)
                        Spacer()
                        Text("\(appState.soundClips.count)件")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    regionInspectorCard
                }
                .padding(8)
            }
            .environment(\.colorScheme, .dark)

        case .template8ScoreInfo:
            V3PaidTemplateGateView(software: .soundMaker, templateTitle: "楽譜情報 (Spotify Basic Pitch 自動採譜)") {
                let initialURL: URL? = {
                    if let selId = selectedClipId,
                       let clip = appState.soundClips.first(where: { $0.id == selId }),
                       let path = clip.audioFilePath,
                       !path.isEmpty {
                        return URL(fileURLWithPath: path)
                    }
                    return scoreViewerInitialURL
                }()
                ScoreViewerSheetView(initialAudioURL: initialURL)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

        default:
            if let leftPanel = embeddedLeftPanel {
                leftPanel
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                dawInspectorAndMixerView
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func insertAndAuditionAssetMaterial(_ item: MaterialItem) {
        let path = item.filePath
        var dur = 5.0
        if !path.isEmpty, FileManager.default.fileExists(atPath: path) {
            let asset = AVURLAsset(url: URL(fileURLWithPath: path))
            let sec = CMTimeGetSeconds(asset.duration)
            if sec.isFinite && sec > 0.05 { dur = sec }
        }
        let isBGM = item.category.localizedCaseInsensitiveContains("bgm") || dur >= 15.0
        let clip = SoundClip(
            id: UUID(),
            name: item.title,
            type: isBGM ? "BGM" : "SE",
            duration: dur,
            startTime: currentTime,
            trackId: isBGM ? "track_bgm" : "track_se",
            colorHex: isBGM ? "#AF52DE" : "#33C759",
            audioFilePath: path.isEmpty ? nil : path
        )
        appState.soundClips.append(clip)
        appState.ensureTracksForClips(appState.soundClips)
        appState.updateClipSceneTiming(clipId: clip.id)
        selectedClipId = clip.id
        if clip.audioFilePath != nil {
            soundManager.togglePreview(clip: clip)
        }
        V3StudioCoordinator.shared.showToast("音声素材「\(item.title)」をタイムラインへ挿入しました")
    }

    // MARK: - Compact Timeline Transport & Zoom Header (Right-Side Timeline Pane Only)
    private var compactTimelineTransportBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Button(action: { currentTime = 0.0 }) {
                    Image(systemName: "backward.end.fill").font(.system(size: 12))
                }
                .buttonStyle(TransportButtonStyle())

                Button(action: { togglePlayback() }) {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(isPlaying ? .green : .white)
                }
                .buttonStyle(TransportButtonStyle(isActive: isPlaying, activeColor: .green))

                Button(action: { stopPlayback() }) {
                    Image(systemName: "square.fill").font(.system(size: 10))
                }
                .buttonStyle(TransportButtonStyle())

                Button(action: { appState.log("録音待機モードが切り替えられました") }) {
                    Image(systemName: "circle.fill").font(.system(size: 10)).foregroundColor(.red)
                }
                .buttonStyle(TransportButtonStyle())
            }

            let minutes = Int(currentTime) / 60
            let seconds = Int(currentTime) % 60
            let centis = Int((currentTime.truncatingRemainder(dividingBy: 1.0)) * 100)
            Text(String(format: "%02d:%02d.%02d", minutes, seconds, centis))
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .foregroundColor(.cyan)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.black.opacity(0.6))
                .cornerRadius(4)

            Spacer()

            HStack(spacing: 4) {
                Image(systemName: "minus.magnifyingglass").font(.caption2).foregroundColor(.secondary)
                Slider(value: $zoomScale, in: 16...60).frame(width: 90)
                Image(systemName: "plus.magnifyingglass").font(.caption2).foregroundColor(.secondary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color(red: 0.16, green: 0.17, blue: 0.19))
        .environment(\.colorScheme, .dark)
    }

    // MARK: - Always-Visible Bottom Panel: 「全機能一覧」 (Consolidates ALL DAW + V3 Features)
    private var soundAllFeaturesBottomPanel: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Label("全機能一覧", systemImage: "square.grid.2x2.fill")
                    .font(.caption.bold())
                    .foregroundColor(.white)
                Text("基本機能・DAW連携・AI生成・楽譜採譜・書き出し（常時表示）")
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.65))
                Spacer()
                if let customBottom = embeddedBottomBar {
                    customBottom
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 6)

            ScrollView(.horizontal, showsIndicators: true) {
                HStack(spacing: 8) {
                    bottomFeatureButton("セリフ音声生成", icon: "waveform.badge.mic", tint: .cyan) {
                        if let cb = onOpenDialogueGenerator { cb() } else { showAquesTalkDrawer = true }
                    }

                    Menu {
                        Button(action: { showBatchVoiceGenerationSheet = true }) {
                            Label("スライドから全音声一括生成...", systemImage: "sparkles.rectangle.stack.fill")
                        }
                        Divider()
                        Button("スライド＆シナリオファイルを選択 (.tsssm / .key)...") {
                            if let cb = onOpenSlidePicker {
                                cb()
                            } else {
                                let panel = NSOpenPanel()
                                panel.allowsMultipleSelection = false
                                panel.canChooseFiles = true
                                if panel.runModal() == .OK, let url = panel.url {
                                    appState.importSlideScenarioFile(from: url, targetModule: .soundMaker) { _, _ in }
                                }
                            }
                        }
                        if !appState.slides.isEmpty {
                            Button("現在のスライド (\(appState.slides.count)枚) から波形トラック生成") {
                                appState.importCurrentSlides(to: .soundMaker)
                            }
                        }
                    } label: {
                        Label("スライド連携", systemImage: "arrow.down.doc")
                            .font(.caption.bold())
                            .foregroundColor(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(Color.white.opacity(0.1))
                            .cornerRadius(6)
                    }
                    .menuStyle(.borderlessButton)

                    bottomFeatureButton("全音声一括生成", icon: "sparkles.rectangle.stack", tint: .cyan) {
                        showBatchVoiceGenerationSheet = true
                    }
                    bottomFeatureButton("シーン別音声管理", icon: "person.wave.2", tint: .teal) {
                        showSceneVoiceManagerSheet = true
                    }
                    bottomFeatureButton("辞書設定", icon: "character.book.closed.fill", tint: .yellow) {
                        showDictionarySheet = true
                    }
                    bottomFeatureButton("AIサウンド生成", icon: "sparkles", tint: .yellow) {
                        showTemplate2AIGenerator = true
                        onSelectTemplate?(.template2AssetStudio)
                    }
                    bottomFeatureButton("跨ぎBGM/SE挿入", icon: "arrow.triangle.merge", tint: Color(hex: "#DDA0DD")) {
                        showSpanAudioInsertSheet = true
                    }
                    bottomFeatureButton("SE詳細設定", icon: "slider.horizontal.3", tint: .green) {
                        onOpenSESettings?()
                    }
                    bottomFeatureButton("五線譜自動採譜", icon: "music.quarternote.3", tint: .cyan) {
                        if let selId = selectedClipId, let clip = appState.soundClips.first(where: { $0.id == selId }), let path = clip.audioFilePath {
                            scoreViewerInitialURL = URL(fileURLWithPath: path)
                        }
                        onSelectTemplate?(.template8ScoreInfo)
                    }
                    bottomFeatureButton("肉声・内蔵楽器収録", icon: "pianokeys", tint: .orange) {
                        onOpenInstrumentSheet?()
                    }
                    bottomFeatureButton("外部AI音響API設定", icon: "key.fill", tint: aiSoundService.hasConfiguredExternalBGMAPI || aiSoundService.hasConfiguredExternalSEAPI ? .green : .orange) {
                        TohoAIService.shared.activeProgramTab = .externalAPI
                        V3StudioCoordinator.shared.open(.tohoAIStudio)
                    }
                    bottomFeatureButton("LogicPro / Audition拡張", icon: "puzzlepiece.extension", tint: .purple) {
                        V3StudioCoordinator.shared.openPaidApp(category: .appExtension)
                    }
                    bottomFeatureButton("ストア / 素材パック", icon: "bag.fill", tint: .green) {
                        V3StudioCoordinator.shared.open(.store)
                    }
                    bottomFeatureButton("AquesTalk管理", icon: "key.viewfinder", tint: .red) {
                        V3StudioCoordinator.shared.open(.aquesTalk)
                    }
                    bottomFeatureButton("オプション", icon: "gearshape", tint: .gray) {
                        onOpenOptions?()
                    }
                    bottomFeatureButton("音声書き出し", icon: "square.and.arrow.up", tint: .blue) {
                        showExportAudioSheet = true
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(\.colorScheme, .dark)
    }

    private func bottomFeatureButton(_ title: String, icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(tint)
                Text(title)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color.white.opacity(0.08))
            .cornerRadius(7)
        }
        .buttonStyle(.plain)
    }

    // MARK: - LCD Display Component
    private var lcdDisplayView: some View {
        HStack(spacing: 16) {
            // Bars & Beats
            VStack(alignment: .leading, spacing: 2) {
                let bar = Int(currentTime / 2.0) + 1
                let beat = (Int(currentTime * 2.0) % 4) + 1
                let div = Int(currentTime * 8.0) % 4
                HStack(spacing: 6) {
                    Text(String(format: "%03d", bar))
                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                    Text(String(format: "%d", beat))
                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                    Text(String(format: "%d", div))
                        .font(.system(size: 13, weight: .medium, design: .monospaced))
                }
                .foregroundColor(.cyan)
                HStack(spacing: 16) {
                    Text("BAR").font(.system(size: 8, weight: .medium)).foregroundColor(.secondary)
                    Text("BEAT").font(.system(size: 8, weight: .medium)).foregroundColor(.secondary)
                    Text("DIV").font(.system(size: 8, weight: .medium)).foregroundColor(.secondary)
                }
            }

            Divider().frame(height: 22).background(Color.white.opacity(0.2))

            // Tempo & Time Signature
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text("\(tempoBPM)")
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                    Text("KEEP")
                        .font(.system(size: 9, weight: .semibold))
                }
                .foregroundColor(.cyan)
                Text(timeSignature)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundColor(.white)
            }

            Divider().frame(height: 22).background(Color.white.opacity(0.2))

            // Timecode (MM:SS.ms)
            VStack(alignment: .trailing, spacing: 2) {
                let minutes = Int(currentTime) / 60
                let seconds = Int(currentTime) % 60
                let centis = Int((currentTime.truncatingRemainder(dividingBy: 1.0)) * 100)
                Text(String(format: "%02d:%02d.%02d", minutes, seconds, centis))
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                    .foregroundColor(Color(red: 0.95, green: 0.8, blue: 0.2))
                Text("SMPTE TIME")
                    .font(.system(size: 8, weight: .medium))
                    .foregroundColor(.secondary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
        .background(Color.black.opacity(0.75))
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        )
        .cornerRadius(6)
    }

    // MARK: - Left Inspector & Mixer
    private var dawInspectorAndMixerView: some View {
        VStack(spacing: 0) {
            // Inspector Tab Switcher
            HStack(spacing: 4) {
                inspectorTabButton(title: "シーン編集", icon: "film.stack", tag: "scene")
                inspectorTabButton(title: "リージョン", icon: "slider.horizontal.below.rectangle", tag: "region")
                inspectorTabButton(title: "AI & 音声生成", icon: "sparkles", tag: "generator")
                inspectorTabButton(title: "ミキサー", icon: "slider.vertical.3", tag: "mixer")
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Color(red: 0.14, green: 0.15, blue: 0.17))

            Divider().background(DAWTheme.trackBorder)

            ScrollView(.vertical, showsIndicators: true) {
                VStack(spacing: 12) {
                    // Movie Scene Preview (プレビューは共通で上部に配置)
                    sceneMoviePreviewCard

                    if inspectorTab == "scene" {
                        // 🎬 シーン別オーディオ編集 (キャラ音声、BGM、SE)
                        sceneAudioEditorCard
                    } else if inspectorTab == "region" {
                        // 🎚️ 選択リージョン情報
                        regionInspectorCard
                        dualChannelStripView
                    } else if inspectorTab == "generator" {
                        // ✨ AI BGM & 効果音 作曲・生成
                        aiSoundGeneratorCard
                        // 🎙️ AquesTalk クイック生成
                        aquesTalkQuickGeneratorCard
                        regionInspectorCard
                    } else if inspectorTab == "mixer" {
                        // 🎛️ フルミキサーチャンネルストリップ
                        dualChannelStripView
                    }
                }
                .padding(10)
            }
        }
    }

    private func inspectorTabButton(title: String, icon: String, tag: String) -> some View {
        let isSelected = inspectorTab == tag
        return Button(action: {
            withAnimation(.easeInOut(duration: 0.15)) {
                inspectorTab = tag
            }
        }) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 9))
                Text(title)
                    .font(.system(size: 10, weight: isSelected ? .bold : .medium))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 5)
            .background(isSelected ? Color.cyan.opacity(0.25) : Color.white.opacity(0.06))
            .foregroundColor(isSelected ? .cyan : .white.opacity(0.8))
            .cornerRadius(4)
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(isSelected ? Color.cyan.opacity(0.6) : DAWTheme.trackBorder, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Scene Audio Editor Card (シーン欄連動のキャラ音声・BGM・SE編集パネル)
    private var sceneAudioEditorCard: some View {
        let scenes = activeSceneList()
        let currentScene = (selectedSceneIndex >= 1 && selectedSceneIndex <= scenes.count) ? scenes[selectedSceneIndex - 1] : scenes.first
        let sRange = sceneTimeRange(index: max(0, min(selectedSceneIndex - 1, scenes.count - 1)))
        let sDuration = sRange.end - sRange.start
        let vClips = voiceClips(for: selectedSceneIndex)
        let bClips = bgmClips(for: selectedSceneIndex)
        let sClips = seClips(for: selectedSceneIndex)

        return VStack(alignment: .leading, spacing: 10) {
            // Scene Navigation Header
            HStack(spacing: 6) {
                // Prev Scene Button
                Button(action: {
                    if selectedSceneIndex > 1 {
                        selectScene(index: selectedSceneIndex - 1)
                    }
                }) {
                    Image(systemName: "chevron.left.circle.fill")
                        .font(.system(size: 14))
                        .foregroundColor(selectedSceneIndex > 1 ? .cyan : Color.white.opacity(0.2))
                }
                .buttonStyle(.plain)
                .disabled(selectedSceneIndex <= 1)

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text("シーン \(selectedSceneIndex) / \(scenes.count)")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.white)
                        Text(String(format: "%.1fs (%.1fs〜%.1fs)", sDuration, sRange.start, sRange.end))
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundColor(.cyan)
                    }
                    if let note = currentScene?.animationNote ?? currentActiveSlide()?.animationTimingNote {
                        HStack(spacing: 4) {
                            Image(systemName: "film.stack.fill")
                                .font(.system(size: 8))
                                .foregroundColor(.orange)
                            Text("🎬 \(note) に合わせて表示")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundColor(.orange)
                        }
                    } else if let animDur = currentScene?.animationDuration ?? currentActiveSlide()?.animationTimingDuration {
                        HStack(spacing: 4) {
                            Image(systemName: "film.stack.fill")
                                .font(.system(size: 8))
                                .foregroundColor(.orange)
                            Text("🎬 アニメーション: \(String(format: "%.1f", animDur))秒に合わせて表示")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundColor(.orange)
                        }
                    }
                    Text(currentScene?.displayCleanTitle ?? "タイトルなし")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                // Next Scene Button
                Button(action: {
                    if selectedSceneIndex < scenes.count {
                        selectScene(index: selectedSceneIndex + 1)
                    }
                }) {
                    Image(systemName: "chevron.right.circle.fill")
                        .font(.system(size: 14))
                        .foregroundColor(selectedSceneIndex < scenes.count ? .cyan : Color.white.opacity(0.2))
                }
                .buttonStyle(.plain)
                .disabled(selectedSceneIndex >= scenes.count)
            }
            .padding(8)
            .background(Color(red: 0.16, green: 0.17, blue: 0.19))
            .cornerRadius(6)
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(DAWTheme.trackBorder, lineWidth: 1)
            )

            Divider().background(DAWTheme.trackBorder)

            // ① キャラクター音声セクション (Voice)
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("キャラ音声 (\(vClips.count)件)", systemImage: "person.wave.2.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                    Spacer()

                    // ポップアップで管理ボタン
                    Button(action: {
                        showSceneVoiceManagerSheet = true
                    }) {
                        HStack(spacing: 3) {
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                            Text("ポップアップで管理")
                        }
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(.cyan)
                    }
                    .buttonStyle(.plain)
                    .help("このシーンの音声をポップアップウインドウで集中管理・微調整・再生成")

                    Button(action: {
                        addVoiceClipToCurrentScene()
                    }) {
                        HStack(spacing: 3) {
                            Image(systemName: "plus.circle.fill")
                            Text("音声追加")
                        }
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(.cyan)
                    }
                    .buttonStyle(.plain)
                }

                if vClips.isEmpty {
                    VStack(spacing: 4) {
                        Text("このシーンには音声がありません")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                        Button(action: { showBatchVoiceGenerationSheet = true }) {
                            Text("スライドから全音声一括生成...")
                                .font(.caption2)
                                .foregroundColor(.cyan)
                        }
                        .buttonStyle(.plain)
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 8)
                    .background(Color(red: 0.13, green: 0.14, blue: 0.16))
                    .cornerRadius(4)
                } else {
                    ForEach(Array(vClips.enumerated()), id: \.element.id) { index, clip in
                        sceneVoiceClipRow(clip: clip, index: index, totalCount: vClips.count, vClips: vClips, sceneStart: sRange.start)
                    }
                }
            }
            .padding(8)
            .background(Color(red: 0.16, green: 0.17, blue: 0.19))
            .cornerRadius(6)
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(DAWTheme.trackBorder, lineWidth: 1)
            )

            // ② BGMセクション (ファイル読み込み画面で読み込む)
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("BGM (\(bClips.count)件)", systemImage: "music.note")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                    Spacer()

                    Menu {
                        Button(action: {
                            selectAudioFileViaOpenPanel(type: "BGM")
                        }) {
                            Label("音楽ファイルを選択して配置 (.wav / .mp3 / .m4a)...", systemImage: "doc.badge.plus")
                        }

                        Button(action: {
                            showSpanAudioInsertSheet = true
                        }) {
                            Label("複数シーン跨ぎBGM設定...", systemImage: "arrow.triangle.merge")
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "folder.badge.plus")
                            Text("BGM読み込み")
                        }
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(Color.purple)
                    }
                    .menuStyle(.borderlessButton)
                    .help("編集ファイル読み込み時のようにファイル選択画面からBGMを読み込んでこのシーンに配置")
                }

                if bClips.isEmpty {
                    VStack(spacing: 4) {
                        Text("このシーンで再生中のBGMはありません")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                        Button(action: {
                            selectAudioFileViaOpenPanel(type: "BGM")
                        }) {
                            Text("ファイルからBGMを選択して読み込む...")
                                .font(.caption2)
                                .foregroundColor(Color.purple)
                        }
                        .buttonStyle(.plain)
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 6)
                    .background(Color(red: 0.13, green: 0.14, blue: 0.16))
                    .cornerRadius(4)
                } else {
                    ForEach(bClips) { bgm in
                        sceneBgmClipRow(clip: bgm)
                    }
                }
            }
            .padding(8)
            .background(Color(red: 0.16, green: 0.17, blue: 0.19))
            .cornerRadius(6)
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(DAWTheme.trackBorder, lineWidth: 1)
            )

            // ③ SE (効果音) セクション (ファイル読み込み画面で読み込む)
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("効果音 / SE (\(sClips.count)件)", systemImage: "bolt.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                    Spacer()

                    Menu {
                        Button(action: {
                            selectAudioFileViaOpenPanel(type: "SE")
                        }) {
                            Label("効果音ファイルを選択して配置 (.wav / .mp3)...", systemImage: "doc.badge.plus")
                        }

                        Divider()

                        Button("プリセット: 決定音") { addPresetSE(name: "SE: 決定音") }
                        Button("プリセット: キャンセル音") { addPresetSE(name: "SE: キャンセル音") }
                        Button("プリセット: 打撃・衝突音") { addPresetSE(name: "SE: 打撃音") }
                        Button("プリセット: 弾幕・魔法発動") { addPresetSE(name: "SE: 弾幕魔法音") }
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "folder.badge.plus")
                            Text("SE読み込み")
                        }
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(Color(red: 0.1, green: 0.8, blue: 0.3))
                    }
                    .menuStyle(.borderlessButton)
                    .help("編集ファイル読み込み時のようにファイル選択画面からSEを読み込んでこのシーンに配置")
                }

                if sClips.isEmpty {
                    VStack(spacing: 4) {
                        Text("このシーンで鳴る効果音はありません")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                        Button(action: {
                            selectAudioFileViaOpenPanel(type: "SE")
                        }) {
                            Text("ファイルからSEを選択して読み込む...")
                                .font(.caption2)
                                .foregroundColor(Color(red: 0.1, green: 0.8, blue: 0.3))
                        }
                        .buttonStyle(.plain)
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 6)
                    .background(Color(red: 0.13, green: 0.14, blue: 0.16))
                    .cornerRadius(4)
                } else {
                    ForEach(sClips) { se in
                        sceneSeClipRow(clip: se)
                    }
                }
            }
            .padding(8)
            .background(Color(red: 0.16, green: 0.17, blue: 0.19))
            .cornerRadius(6)
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(DAWTheme.trackBorder, lineWidth: 1)
            )
        }
    }

    // MARK: - Scene Voice Clip Row
    private func sceneVoiceClipRow(clip: SoundClip, index: Int, totalCount: Int, vClips: [SoundClip], sceneStart: Double) -> some View {
        let isSelected = selectedClipId == clip.id
        let charName = clip.character ?? "博麗霊夢"
        let charColor = Color(hex: clip.colorHex ?? "#E74C3C")
        let isPlayingThis = playingClipPreviewId == clip.id || (soundManager.currentlyPlayingClipId == clip.id && soundManager.isPreviewPlaying)
        let offsetFromStart = max(0.0, clip.startTime - sceneStart)
        let scenes = activeSceneList()
        let sRange = sceneTimeRange(index: max(0, min(selectedSceneIndex - 1, scenes.count - 1)))
        let sDuration = max(2.5, sRange.end - sRange.start)

        return VStack(alignment: .leading, spacing: 6) {
            // Header: Order badge, Move buttons, Character Picker, Slide Mover, VoiceType, Timing Toggle, Preview, Regenerate, Delete
            HStack(spacing: 6) {
                // 再生順序バッジ
                Text("順序 \(index + 1)")
                    .font(.system(size: 8, weight: .bold))
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background(Color.cyan.opacity(0.2))
                    .foregroundColor(.cyan)
                    .cornerRadius(3)

                // 順序入替ボタン (▲ / ▼)
                if totalCount > 1 {
                    HStack(spacing: 2) {
                        Button(action: {
                            moveVoiceClipOrder(clip: clip, direction: -1)
                        }) {
                            Image(systemName: "chevron.up")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundColor(index > 0 ? .white : Color.white.opacity(0.2))
                        }
                        .buttonStyle(.plain)
                        .disabled(index == 0)
                        .help("このセリフの再生順序を上（先）へ移動")

                        Button(action: {
                            moveVoiceClipOrder(clip: clip, direction: 1)
                        }) {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundColor(index < totalCount - 1 ? .white : Color.white.opacity(0.2))
                        }
                        .buttonStyle(.plain)
                        .disabled(index >= totalCount - 1)
                        .help("このセリフの再生順序を下（後）へ移動")
                    }
                }

                // 🎭 キャラクター名 選択＆指定メニュー
                Menu {
                    let standardChars = [
                        "メイン", "フランドール・スカーレット", "レミリア・スカーレット",
                        "博麗霊夢", "霧雨魔理沙", "東風谷早苗", "萃香", "美鈴",
                        "妹紅", "藤原妹紅", "アリス・マーガトロイド", "射命丸文",
                        "十六夜咲夜", "チルノ", "パチュリー", "ナレーション"
                    ]
                    let existingTrackChars = appState.audioTracks.compactMap { $0.characterName }
                    let combined = Array(Set(standardChars + existingTrackChars + [charName])).filter { $0 != "操夢" }.sorted { a, b in
                        if a == b { return false }
                        if a == "メイン" { return true }
                        if b == "メイン" { return false }
                        return a < b
                    }
                    ForEach(combined, id: \.self) { c in
                        Button(action: {
                            changeVoiceClipCharacter(clip: clip, newCharacter: c)
                        }) {
                            HStack {
                                if c == charName {
                                    Image(systemName: "checkmark")
                                }
                                Text(c)
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 3) {
                        Circle().fill(charColor).frame(width: 8, height: 8)
                        Text(charName)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 7))
                            .foregroundColor(.secondary)
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background(Color.white.opacity(0.08))
                    .cornerRadius(3)
                }
                .menuStyle(.borderlessButton)
                .help("キャラクターを変更（クリックして一覧から指定）")

                // 📑 スライド直接移動メニュー (別のスライドへ直接スライド移動)
                Menu {
                    ForEach(1...max(1, scenes.count), id: \.self) { sIdx in
                        Button("スライド \(sIdx) へ移動" + (sIdx == (clip.sceneIndex ?? selectedSceneIndex) ? " (現在)" : "")) {
                            moveVoiceClipToScene(clip: clip, targetSceneIndex: sIdx)
                        }
                    }
                } label: {
                    HStack(spacing: 2) {
                        Image(systemName: "arrow.right.to.line.compact")
                            .font(.system(size: 8))
                        Text("S\(clip.sceneIndex ?? selectedSceneIndex)")
                            .font(.system(size: 8, weight: .bold))
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background(Color.purple.opacity(0.2))
                    .foregroundColor(Color(hex: "#DDA0DD"))
                    .cornerRadius(3)
                }
                .menuStyle(.borderlessButton)
                .help("この音声を別のスライド（シーン）へ直接スライド移動")

                Spacer(minLength: 0)
            }

            HStack(spacing: 6) {
                // VoiceType Picker
                Picker("", selection: Binding(
                    get: { clip.voiceType ?? aquesTalk.voiceType(for: charName) },
                    set: { newV in
                        if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                            appState.soundClips[idx].voiceType = newV
                        }
                    }
                )) {
                    ForEach(VoiceType.allCases) { v in
                        Text(v.displayShortName).tag(v)
                    }
                }
                .pickerStyle(.menu)
                .frame(width: 80)

                // 2件目以降: 連続再生 / 同時再生 切り替えトグル
                if index > 0 {
                    Button(action: {
                        toggleVoiceClipSequential(clip: clip, index: index, vClips: vClips, sceneStart: sceneStart)
                    }) {
                        HStack(spacing: 2) {
                            Image(systemName: offsetFromStart > 0.05 ? "arrow.turn.down.right" : "equal.circle")
                            Text(offsetFromStart > 0.05 ? "連続再生" : "同時再生")
                        }
                        .font(.system(size: 8, weight: .bold))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 2)
                        .background(offsetFromStart > 0.05 ? Color.cyan.opacity(0.2) : Color.gray.opacity(0.25))
                        .foregroundColor(offsetFromStart > 0.05 ? .cyan : .secondary)
                        .cornerRadius(3)
                    }
                    .buttonStyle(.plain)
                    .help(offsetFromStart > 0.05 ? "前のセリフの後に連続して再生中 (クリックで同時再生に切替)" : "同時再生中 (クリックで前のセリフの後に連続再生に切替)")
                }

                Spacer()

                // Play / Stop Preview (音量設定・実ファイルを反映した試聴)
                Button(action: {
                    togglePlayVoiceClip(clip)
                }) {
                    Image(systemName: isPlayingThis ? "stop.fill" : "play.circle.fill")
                        .font(.system(size: 14))
                        .foregroundColor(isPlayingThis ? .green : .cyan)
                }
                .buttonStyle(.plain)
                .help("この音声を現在の音量設定で試聴")

                // Regenerate Voice Button (⚡️ 指定キャラクター名・音量・パラメータで再生成)
                Button(action: {
                    regenerateVoiceClip(clip)
                }) {
                    HStack(spacing: 2) {
                        Image(systemName: "bolt.fill")
                        Text("再生成")
                    }
                    .font(.system(size: 8, weight: .bold))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Color.orange.opacity(0.15))
                    .foregroundColor(.orange)
                    .cornerRadius(3)
                }
                .buttonStyle(.plain)
                .help("指定キャラクター名・セリフ・声種・速度・音量でAquesTalk音声を再生成")

                // Delete Clip
                Button(action: {
                    deleteClip(clip)
                }) {
                    Image(systemName: "trash")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .help("音声を削除")
            }

            // Dialogue Text Field (その場で直接セリフ編集可能)
            TextField(
                "セリフ",
                text: Binding(
                    get: { clip.text ?? clip.name },
                    set: { newText in
                        if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                            appState.soundClips[idx].text = newText
                            appState.soundClips[idx].name = "[\(charName)] \(newText)"
                            appState.soundClips[idx].voiceSymbol = aquesTalk.convertToVoiceSymbol(text: newText)
                        }
                    }
                )
            )
            .textFieldStyle(.roundedBorder)
            .font(.system(size: 11))

            // Speed & Pitch & Volume & Timing Sliders (狭いインスペクター幅でも潰れないよう 2x2 グリッドで配置)
            LazyVGrid(columns: [GridItem(.flexible(minimum: 120), spacing: 8), GridItem(.flexible(minimum: 120), spacing: 8)], alignment: .leading, spacing: 4) {
                // Speed (速度)
                HStack(spacing: 2) {
                    Text("速:").font(.system(size: 9)).foregroundColor(.secondary)
                    Slider(
                        value: Binding(
                            get: { Double(clip.speed) },
                            set: { val in
                                if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                                    appState.soundClips[idx].speed = Int(val)
                                }
                            }
                        ),
                        in: 50...200,
                        step: 5
                    )
                    Text("\(clip.speed)%").font(.system(size: 8, design: .monospaced)).foregroundColor(Color(hex: "#0066CC"))
                }

                // Pitch (音程) - レミリア等キャラクターの高音・低音調整
                HStack(spacing: 2) {
                    Text("高:").font(.system(size: 9)).foregroundColor(.secondary)
                    Slider(
                        value: Binding(
                            get: { Double(clip.pitch) },
                            set: { val in
                                if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                                    appState.soundClips[idx].pitch = Int(val)
                                }
                            }
                        ),
                        in: 50...200,
                        step: 5
                    )
                    Text("\(clip.pitch)%").font(.system(size: 8, design: .monospaced)).foregroundColor(.orange)
                }

                // Volume (音量) - 変更時に即時反映 (Max 200%)
                HStack(spacing: 2) {
                    Text("音:").font(.system(size: 9)).foregroundColor(.secondary)
                    Slider(
                        value: Binding(
                            get: { clip.volume },
                            set: { val in
                                if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                                    appState.soundClips[idx].volume = val
                                }
                            }
                        ),
                        in: 0...2.0
                    )
                    Text("\(Int(clip.volume * 100))%").font(.system(size: 8, design: .monospaced)).foregroundColor(Color(hex: "#0066CC"))
                }

                // Timing / Start Offset Slider (音声の再生開始位置を直接スライド調整)
                HStack(spacing: 2) {
                    Text("位置:").font(.system(size: 9)).foregroundColor(.secondary)
                    Slider(
                        value: Binding(
                            get: { offsetFromStart },
                            set: { val in
                                if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                                    let newStart = sceneStart + val
                                    appState.soundClips[idx].startTime = newStart
                                    appState.soundClips[idx].sceneRelativeStartTime = val
                                }
                            }
                        ),
                        in: 0...max(3.0, sDuration - 0.5),
                        step: 0.1
                    )
                    Text(String(format: "+%.1fs", offsetFromStart))
                        .font(.system(size: 8, design: .monospaced))
                        .foregroundColor(offsetFromStart > 0.05 ? .cyan : .secondary)
                }
            }

            // Audio File Badge (実音声ファイルの割り当て表示 & 直接スライド割り当て・ファイル変更ボタン)
            HStack(spacing: 4) {
                if let p = clip.audioFilePath, FileManager.default.fileExists(atPath: p) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.green)
                        .font(.system(size: 8))
                    Text("音声: \((p as NSString).lastPathComponent)")
                        .font(.system(size: 8, design: .monospaced))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                } else {
                    Image(systemName: "waveform")
                        .foregroundColor(.orange)
                        .font(.system(size: 8))
                    Text("AquesTalk音声記号 (自動発音)")
                        .font(.system(size: 8))
                        .foregroundColor(.secondary)
                }

                Button(action: {
                    selectAudioFileForClip(clip)
                }) {
                    HStack(spacing: 2) {
                        Image(systemName: "folder")
                        Text("ファイル指定...")
                    }
                    .font(.system(size: 7.5))
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1.5)
                    .background(Color.white.opacity(0.12))
                    .cornerRadius(3)
                }
                .buttonStyle(.plain)
                .help("音声ファイル (.wav, .mp3, .m4a) を直接選択してこのスライドに割り当て")

                Spacer()
                Text(String(format: "%.2fs", clip.duration))
                    .font(.system(size: 8, design: .monospaced))
                    .foregroundColor(.cyan)
            }
            .padding(.top, 2)
        }
        .padding(6)
        .background(isSelected ? Color.cyan.opacity(0.18) : Color(red: 0.13, green: 0.14, blue: 0.16))
        .cornerRadius(4)
        .overlay(
            RoundedRectangle(cornerRadius: 4)
                .stroke(isSelected ? Color.cyan : DAWTheme.trackBorder, lineWidth: 1)
        )
        .onTapGesture {
            selectedClipId = clip.id
        }
    }

    // MARK: - Scene Duration Resolver for Spanning and Single Clips
    private func clipTargetSceneDuration(_ clip: SoundClip) -> Double? {
        let scenes = activeSceneList()
        guard !scenes.isEmpty else { return nil }

        if let start = clip.spanStartSceneIndex, let end = clip.spanEndSceneIndex, end >= start {
            let sIdx = max(0, start - 1)
            let eIdx = min(scenes.count, end)
            if sIdx < eIdx {
                return scenes[sIdx..<eIdx].reduce(0.0) { $0 + $1.duration }
            }
        } else if let sIdx = clip.sceneIndex, sIdx >= 1 && sIdx <= scenes.count {
            return scenes[sIdx - 1].duration
        }
        return nil
    }

    // MARK: - Scene BGM Clip Row
    private func sceneBgmClipRow(clip: SoundClip) -> some View {
        let isSpanning = clip.isSpanningScenes
        let isSelected = selectedClipId == clip.id
        let isPlayingThis = soundManager.currentlyPlayingClipId == clip.id && soundManager.isPreviewPlaying
        let targetDuration = clipTargetSceneDuration(clip)

        return VStack(alignment: .leading, spacing: 6) {
            // Header: Play Button, Icon, Title, Spanning Badge, Cutoff Badge, Delete
            HStack(spacing: 6) {
                // Play / Stop Button (試聴プレビュー)
                Button(action: {
                    soundManager.togglePreview(clip: clip, sceneDuration: targetDuration)
                }) {
                    Image(systemName: isPlayingThis ? "stop.circle.fill" : "play.circle.fill")
                        .font(.system(size: 15))
                        .foregroundColor(isPlayingThis ? .purple : Color.purple.opacity(0.85))
                }
                .buttonStyle(.plain)
                .help(isPlayingThis ? "再生を停止" : "このBGMを倍速・逆再生・ループ・即切り設定で試聴再生")

                Image(systemName: "music.note")
                    .font(.system(size: 11))
                    .foregroundColor(.purple)

                Text(clip.name)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)

                Spacer()

                // Spanning badge
                if isSpanning, let start = clip.spanStartSceneIndex, let end = clip.spanEndSceneIndex {
                    Text("★ S\(start)〜S\(end) 跨ぎ")
                        .font(.system(size: 8, weight: .bold))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Color.purple.opacity(0.15))
                        .foregroundColor(.purple)
                        .cornerRadius(3)
                }

                // 即切りバッジ
                if clip.isCutOffOnSceneEnd {
                    HStack(spacing: 2) {
                        Image(systemName: "scissors")
                            .font(.system(size: 7))
                        Text("即切り")
                            .font(.system(size: 7, weight: .bold))
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(Color.cyan.opacity(0.25))
                    .foregroundColor(.cyan)
                    .cornerRadius(3)
                }

                // ボイス文字連動バッジ
                if clip.voiceTriggerEnabled {
                    HStack(spacing: 2) {
                        Image(systemName: "text.cursor")
                            .font(.system(size: 7))
                        Text(clip.fadeInCharIndex != nil ? "文字連動(#\(clip.fadeInCharIndex! + 1))" : "文字連動")
                            .font(.system(size: 7, weight: .bold))
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(Color.green.opacity(0.25))
                    .foregroundColor(.green)
                    .cornerRadius(3)
                }

                // Delete Button
                Button(action: {
                    deleteClip(clip)
                }) {
                    Image(systemName: "trash")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }

            // Controls: 倍速再生セレクター & 逆再生トグル & ループ & 即切り
            HStack(spacing: 6) {
                // 倍速再生セレクター (Playback Speed Menu)
                Menu {
                    ForEach([0.5, 0.75, 1.0, 1.25, 1.5, 2.0], id: \.self) { rate in
                        Button(action: {
                            if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                                appState.soundClips[idx].playbackRate = rate
                                if isPlayingThis {
                                    soundManager.playPreview(clip: appState.soundClips[idx], sceneDuration: targetDuration)
                                }
                            }
                        }) {
                            HStack {
                                Text(String(format: "%.2fx %@", rate, rate == 1.0 ? "(標準)" : ""))
                                if clip.playbackRate == rate {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "gauge.with.needle")
                        Text(String(format: "%.2fx", clip.playbackRate))
                    }
                    .font(.system(size: 9, weight: .bold))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(clip.playbackRate != 1.0 ? Color.purple.opacity(0.25) : Color.white.opacity(0.06))
                    .foregroundColor(clip.playbackRate != 1.0 ? Color(hex: "#DDA0DD") : .white)
                    .cornerRadius(3)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("BGMの再生速度（倍速）を変更")

                // 逆再生トグルボタン (Reverse Playback Toggle)
                Button(action: {
                    if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                        appState.soundClips[idx].isReversed.toggle()
                        if isPlayingThis {
                            soundManager.playPreview(clip: appState.soundClips[idx], sceneDuration: targetDuration)
                        }
                    }
                }) {
                    HStack(spacing: 3) {
                        Image(systemName: "arrow.uturn.backward")
                        Text(clip.isReversed ? "逆再生 ON" : "逆再生")
                    }
                    .font(.system(size: 9, weight: .bold))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(clip.isReversed ? Color.orange.opacity(0.25) : Color.white.opacity(0.06))
                    .foregroundColor(clip.isReversed ? .orange : .secondary)
                    .cornerRadius(3)
                }
                .buttonStyle(.plain)
                .help(clip.isReversed ? "逆再生中（クリックで通常再生に戻す）" : "BGMを逆再生（リバース）する")

                // ループ再生トグル
                Button(action: {
                    if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                        appState.soundClips[idx].isLooping.toggle()
                    }
                }) {
                    HStack(spacing: 2) {
                        Image(systemName: "repeat")
                        if clip.isLooping {
                            Text("LOOP").font(.system(size: 8, weight: .bold))
                        }
                    }
                    .font(.system(size: 9))
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background(clip.isLooping ? Color.purple.opacity(0.25) : Color.white.opacity(0.06))
                    .foregroundColor(clip.isLooping ? .purple : .secondary)
                    .cornerRadius(3)
                }
                .buttonStyle(.plain)
                .help("BGMの繰り返し再生（ループ）のON/OFFを切り替えます")

                // 即切りトグルボタン
                Button(action: {
                    if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                        appState.soundClips[idx].isCutOffOnSceneEnd.toggle()
                        let newState = appState.soundClips[idx].isCutOffOnSceneEnd
                        appState.log("BGM『\(clip.name)』のシーン切替時即切りを \(newState ? "有効 (ON)" : "無効 (OFF)") に設定しました")
                    }
                }) {
                    HStack(spacing: 2) {
                        Image(systemName: clip.isCutOffOnSceneEnd ? "scissors" : "scissors.badge.ellipsis")
                            .font(.system(size: 8))
                        Text(clip.isCutOffOnSceneEnd ? "即切:ON" : "即切:OFF")
                            .font(.system(size: 8, weight: .bold))
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background(clip.isCutOffOnSceneEnd ? Color.cyan.opacity(0.25) : Color.white.opacity(0.06))
                    .foregroundColor(clip.isCutOffOnSceneEnd ? .cyan : .secondary)
                    .cornerRadius(3)
                }
                .buttonStyle(.plain)
                .help("シーンまたは跨ぎ区間終了時にBGMを即座に停止（即切り）します")

                // BGM フェードイン (FI) 設定メニュー (秒数 + セリフ文字連動)
                Menu {
                    Section(header: Text("フェードイン秒数指定")) {
                        ForEach([0.0, 0.5, 1.0, 1.5, 2.0, 3.0, 5.0], id: \.self) { fi in
                            Button(action: {
                                if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                                    appState.soundClips[idx].fadeInDuration = fi
                                    appState.log("BGM『\(clip.name)』のフェードイン時間を \(String(format: "%.1f", fi))秒に設定しました")
                                }
                            }) {
                                HStack {
                                    Text(fi == 0.0 ? "フェードインなし (0.0s)" : String(format: "%.1f 秒", fi))
                                    if abs(clip.fadeInDuration - fi) < 0.01 {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    }

                    charTriggerMenuSection(clip: clip, isStart: true)
                } label: {
                    HStack(spacing: 2) {
                        Image(systemName: "chart.line.uptrend.xyaxis")
                            .font(.system(size: 7))
                        if let sIdx = clip.startCharIndex ?? clip.fadeInCharIndex {
                            Text("FI: 文字[\(sIdx)]")
                        } else {
                            Text("FI: \(clip.fadeInDuration, specifier: "%.1f")s")
                        }
                    }
                    .font(.system(size: 8, weight: .bold))
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background((clip.fadeInDuration > 0 || clip.startCharIndex != nil) ? Color.cyan.opacity(0.25) : Color.white.opacity(0.06))
                    .foregroundColor((clip.fadeInDuration > 0 || clip.startCharIndex != nil) ? .cyan : .secondary)
                    .cornerRadius(3)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("BGMの開始フェードイン秒数、またはセリフの文字を指定して再生開始")

                // BGM フェードアウト (FO) 設定メニュー (秒数 + セリフ文字連動)
                Menu {
                    Section(header: Text("フェードアウト秒数指定")) {
                        ForEach([0.0, 0.5, 1.0, 1.5, 2.0, 3.0, 5.0, 8.0], id: \.self) { fo in
                            Button(action: {
                                if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                                    appState.soundClips[idx].fadeOutDuration = fo
                                    appState.log("BGM『\(clip.name)』のフェードアウト時間を \(String(format: "%.1f", fo))秒に設定しました")
                                }
                            }) {
                                HStack {
                                    Text(fo == 0.0 ? "フェードアウトなし (0.0s)" : String(format: "%.1f 秒", fo))
                                    if abs(clip.fadeOutDuration - fo) < 0.01 {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    }

                    charTriggerMenuSection(clip: clip, isStart: false)
                } label: {
                    HStack(spacing: 2) {
                        Image(systemName: "chart.line.downtrend.xyaxis")
                            .font(.system(size: 7))
                        if let foIdx = clip.fadeOutCharIndex {
                            Text("FO: 文字[\(foIdx)]")
                        } else {
                            Text("FO: \(clip.fadeOutDuration, specifier: "%.1f")s")
                        }
                    }
                    .font(.system(size: 8, weight: .bold))
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background((clip.fadeOutDuration > 0 || clip.fadeOutCharIndex != nil) ? Color.purple.opacity(0.25) : Color.white.opacity(0.06))
                    .foregroundColor((clip.fadeOutDuration > 0 || clip.fadeOutCharIndex != nil) ? Color(hex: "#DDA0DD") : .secondary)
                    .cornerRadius(3)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("BGMの終了フェードアウト秒数、またはセリフの文字を指定してフェードアウト")

                Spacer()
            }

            // Volume Slider (Max 200%)
            HStack(spacing: 8) {
                HStack(spacing: 2) {
                    Text("音量:").font(.system(size: 9)).foregroundColor(.secondary)
                    Slider(
                        value: Binding(
                            get: { clip.volume },
                            set: { val in
                                if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                                    appState.soundClips[idx].volume = val
                                }
                            }
                        ),
                        in: 0...2.0
                    )
                    Text("\(Int(clip.volume * 100))%").font(.system(size: 8, design: .monospaced)).foregroundColor(.cyan)
                }
            }

            // BGM File Badge
            HStack(spacing: 4) {
                if let p = clip.audioFilePath, FileManager.default.fileExists(atPath: p) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.green)
                        .font(.system(size: 8))
                    Text("BGM音源: \((p as NSString).lastPathComponent)")
                        .font(.system(size: 8, design: .monospaced))
                        .foregroundColor(.purple)
                        .lineLimit(1)
                } else {
                    Image(systemName: "music.note")
                        .foregroundColor(.orange)
                        .font(.system(size: 8))
                    Text("プリセットBGM音源")
                        .font(.system(size: 8))
                        .foregroundColor(.secondary)
                }
                Spacer()
                Text(String(format: "%.1fs", clip.duration))
                    .font(.system(size: 8, design: .monospaced))
                    .foregroundColor(.secondary)
            }
            .padding(.top, 2)
        }
        .padding(6)
        .background(isSelected ? Color.purple.opacity(0.20) : Color(red: 0.13, green: 0.14, blue: 0.16))
        .cornerRadius(4)
        .overlay(
            RoundedRectangle(cornerRadius: 4)
                .stroke(isSelected ? Color.purple : DAWTheme.trackBorder, lineWidth: 1)
        )
        .onTapGesture {
            selectedClipId = clip.id
        }
    }

    // MARK: - Scene SE Clip Row
    private func sceneSeClipRow(clip: SoundClip) -> some View {
        let isSelected = selectedClipId == clip.id
        let isPlayingThis = soundManager.currentlyPlayingClipId == clip.id && soundManager.isPreviewPlaying
        let isSpanning = clip.isSpanningScenes || (clip.spanStartSceneIndex != nil && clip.spanEndSceneIndex != nil)
        let sRange = sceneTimeRange(index: max(0, selectedSceneIndex - 1))
        let singleSceneDuration = max(0.1, sRange.end - sRange.start)
        let effectiveSceneDur = clipTargetSceneDuration(clip) ?? singleSceneDuration
        let isExceedingScene = clip.effectiveDuration > (effectiveSceneDur + 0.05)
        let targetDuration = effectiveSceneDur

        return VStack(alignment: .leading, spacing: 6) {
            // Header: Preview Button, Icon, Title, Duration, Exceeding Warning, Delete
            HStack(spacing: 6) {
                // Preview Play Button (SoundMakerAudioManager で本物のSE音を流す: 即切りシミュレート付き)
                Button(action: {
                    soundManager.togglePreview(clip: clip, sceneDuration: targetDuration)
                }) {
                    Image(systemName: isPlayingThis ? "stop.circle.fill" : "play.circle.fill")
                        .font(.system(size: 15))
                        .foregroundColor(isPlayingThis ? .green : Color(red: 0.1, green: 0.8, blue: 0.3))
                }
                .buttonStyle(.plain)
                .help(isPlayingThis ? "再生を停止" : "この効果音を倍速・逆再生・ループ・即切り設定で試聴再生")

                Image(systemName: "bolt.fill")
                    .font(.system(size: 10))
                    .foregroundColor(Color(red: 0.1, green: 0.8, blue: 0.3))

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        Text(clip.name)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white)
                            .lineLimit(1)

                        if isSpanning, let start = clip.spanStartSceneIndex, let end = clip.spanEndSceneIndex {
                            Text("★ S\(start)〜S\(end) 跨ぎ")
                                .font(.system(size: 7, weight: .bold))
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(Color.purple.opacity(0.25))
                                .foregroundColor(Color(hex: "#DDA0DD"))
                                .cornerRadius(3)
                        }

                        if clip.isCutOffOnSceneEnd {
                            HStack(spacing: 2) {
                                Image(systemName: "scissors")
                                    .font(.system(size: 7))
                                Text("即切り")
                                    .font(.system(size: 7, weight: .bold))
                            }
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Color.cyan.opacity(0.25))
                            .foregroundColor(.cyan)
                            .cornerRadius(3)
                        }

                        if clip.voiceTriggerEnabled {
                            HStack(spacing: 2) {
                                Image(systemName: "text.cursor")
                                    .font(.system(size: 7))
                                Text(clip.fadeInCharIndex != nil ? "文字連動(#\(clip.fadeInCharIndex! + 1))" : "文字連動")
                                    .font(.system(size: 7, weight: .bold))
                            }
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Color.green.opacity(0.25))
                            .foregroundColor(.green)
                            .cornerRadius(3)
                        }
                    }

                    HStack(spacing: 4) {
                        Text(String(format: "実効長: %.2fs", clip.effectiveDuration))
                            .font(.system(size: 8))
                            .foregroundColor(.secondary)

                        if isExceedingScene {
                            Text(isSpanning ? "(跨ぎ区間: \(String(format: "%.1f", effectiveSceneDur))s)" : "(シーン: \(String(format: "%.1f", singleSceneDuration))s)")
                                .font(.system(size: 8, weight: .medium))
                                .foregroundColor(.orange)
                        }
                    }
                }

                Spacer()

                // Delete
                Button(action: {
                    deleteClip(clip)
                }) {
                    Image(systemName: "trash")
                        .font(.system(size: 9))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .help("この効果音を削除")
            }

            // シーン長超過警告バッジ & 即切り案内
            if isExceedingScene {
                HStack(spacing: 4) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 8))
                        .foregroundColor(.orange)
                    Text(isSpanning ? "効果音が指定跨ぎ区間を超過しています" : "効果音の長さがシーン長を超過しています")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundColor(.orange)
                    Spacer()
                    Text(clip.isCutOffOnSceneEnd ? (isSpanning ? "✂️ 跨ぎ末尾で即切り" : "✂️ シーン切替時に即切り") : "⚠️ 次シーンへ鳴り継続")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(clip.isCutOffOnSceneEnd ? .cyan : .orange)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(Color.orange.opacity(0.12))
                .cornerRadius(3)
            }

            // Controls 1: 即切りトグル & ループ再生トグル & フェードイン (FI) & フェードアウト (FO)
            HStack(spacing: 6) {
                // シーン終了時 即切りトグルボタン
                Button(action: {
                    if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                        appState.soundClips[idx].isCutOffOnSceneEnd.toggle()
                        let newState = appState.soundClips[idx].isCutOffOnSceneEnd
                        appState.log("SE『\(clip.name)』のシーン切替時即切りを \(newState ? "有効 (ON)" : "無効 (OFF)") に設定しました")
                    }
                }) {
                    HStack(spacing: 3) {
                        Image(systemName: clip.isCutOffOnSceneEnd ? "scissors" : "scissors.badge.ellipsis")
                            .font(.system(size: 8))
                        Text(clip.isCutOffOnSceneEnd ? "即切り: ON" : "即切り: OFF")
                            .font(.system(size: 8, weight: .bold))
                    }
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(clip.isCutOffOnSceneEnd ? Color.cyan.opacity(0.25) : Color.white.opacity(0.06))
                    .foregroundColor(clip.isCutOffOnSceneEnd ? .cyan : .secondary)
                    .cornerRadius(3)
                }
                .buttonStyle(.plain)
                .help("シーンまたは跨ぎ区間の長さより効果音が長い場合に、区間終了と同時に即座に再生を停止（即切り）します")

                // ループ再生（繰り返し）トグルボタン
                Button(action: {
                    if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                        appState.soundClips[idx].isLooping.toggle()
                    }
                }) {
                    HStack(spacing: 2) {
                        Image(systemName: "repeat")
                        if clip.isLooping {
                            Text("LOOP").font(.system(size: 8, weight: .bold))
                        }
                    }
                    .font(.system(size: 9))
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background(clip.isLooping ? Color.purple.opacity(0.25) : Color.white.opacity(0.06))
                    .foregroundColor(clip.isLooping ? .purple : .secondary)
                    .cornerRadius(3)
                }
                .buttonStyle(.plain)
                .help("効果音の繰り返し再生（ループ）のON/OFFを切り替えます")

                // 効果音 フェードイン (FI) 設定メニュー (秒数 + セリフ文字連動)
                Menu {
                    Section(header: Text("フェードイン秒数指定")) {
                        ForEach([0.0, 0.1, 0.2, 0.5, 1.0, 1.5, 2.0], id: \.self) { fi in
                            Button(action: {
                                if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                                    appState.soundClips[idx].fadeInDuration = fi
                                    appState.log("SE『\(clip.name)』のフェードイン時間を \(String(format: "%.1f", fi))秒に設定しました")
                                }
                            }) {
                                HStack {
                                    Text(fi == 0.0 ? "フェードインなし (0.0s)" : String(format: "%.1f 秒", fi))
                                    if abs(clip.fadeInDuration - fi) < 0.01 {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    }

                    charTriggerMenuSection(clip: clip, isStart: true)
                } label: {
                    HStack(spacing: 2) {
                        Image(systemName: "chart.line.uptrend.xyaxis")
                            .font(.system(size: 7))
                        if let sIdx = clip.startCharIndex ?? clip.fadeInCharIndex {
                            Text("FI: 文字[\(sIdx)]")
                        } else {
                            Text("FI: \(clip.fadeInDuration, specifier: "%.1f")s")
                        }
                    }
                    .font(.system(size: 8, weight: .bold))
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background((clip.fadeInDuration > 0 || clip.startCharIndex != nil) ? Color.cyan.opacity(0.25) : Color.white.opacity(0.06))
                    .foregroundColor((clip.fadeInDuration > 0 || clip.startCharIndex != nil) ? .cyan : .secondary)
                    .cornerRadius(3)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("効果音の開始フェードイン秒数、またはセリフの文字を指定して再生開始")

                // 効果音 フェードアウト (FO) 設定メニュー (秒数 + セリフ文字連動)
                Menu {
                    Section(header: Text("フェードアウト秒数指定")) {
                        ForEach([0.0, 0.1, 0.2, 0.5, 1.0, 1.5, 2.0, 3.0], id: \.self) { fo in
                            Button(action: {
                                if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                                    appState.soundClips[idx].fadeOutDuration = fo
                                    appState.log("SE『\(clip.name)』のフェードアウト時間を \(String(format: "%.1f", fo))秒に設定しました")
                                }
                            }) {
                                HStack {
                                    Text(fo == 0.0 ? "フェードアウトなし (0.0s)" : String(format: "%.1f 秒", fo))
                                    if abs(clip.fadeOutDuration - fo) < 0.01 {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    }

                    charTriggerMenuSection(clip: clip, isStart: false)
                } label: {
                    HStack(spacing: 2) {
                        Image(systemName: "chart.line.downtrend.xyaxis")
                            .font(.system(size: 7))
                        if let foIdx = clip.fadeOutCharIndex {
                            Text("FO: 文字[\(foIdx)]")
                        } else {
                            Text("FO: \(clip.fadeOutDuration, specifier: "%.1f")s")
                        }
                    }
                    .font(.system(size: 8, weight: .bold))
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background((clip.fadeOutDuration > 0 || clip.fadeOutCharIndex != nil) ? Color.purple.opacity(0.25) : Color.white.opacity(0.06))
                    .foregroundColor((clip.fadeOutDuration > 0 || clip.fadeOutCharIndex != nil) ? Color(hex: "#DDA0DD") : .secondary)
                    .cornerRadius(3)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("効果音の終了フェードアウト秒数、またはセリフの文字を指定してフェードアウト")

                Spacer()
            }

            // Controls 2: 倍速再生セレクター & 逆再生トグル & 音量スライダー
            HStack(spacing: 6) {
                // 倍速再生セレクター
                Menu {
                    ForEach([0.5, 0.75, 1.0, 1.25, 1.5, 2.0], id: \.self) { rate in
                        Button(action: {
                            if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                                appState.soundClips[idx].playbackRate = rate
                                if isPlayingThis {
                                    soundManager.playPreview(clip: appState.soundClips[idx], sceneDuration: targetDuration)
                                }
                            }
                        }) {
                            HStack {
                                Text(String(format: "%.2fx %@", rate, rate == 1.0 ? "(標準)" : ""))
                                if clip.playbackRate == rate {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 2) {
                        Image(systemName: "gauge.with.needle")
                        Text(String(format: "%.2fx", clip.playbackRate))
                    }
                    .font(.system(size: 8, weight: .bold))
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background(clip.playbackRate != 1.0 ? Color.green.opacity(0.25) : Color.white.opacity(0.06))
                    .foregroundColor(clip.playbackRate != 1.0 ? Color(red: 0.1, green: 0.8, blue: 0.3) : .white)
                    .cornerRadius(3)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("SEの再生速度（倍速）を変更")

                // 逆再生トグル
                Button(action: {
                    if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                        appState.soundClips[idx].isReversed.toggle()
                        if isPlayingThis {
                            soundManager.playPreview(clip: appState.soundClips[idx], sceneDuration: targetDuration)
                        }
                    }
                }) {
                    HStack(spacing: 2) {
                        Image(systemName: "arrow.uturn.backward")
                        Text(clip.isReversed ? "逆再生 ON" : "逆再生")
                    }
                    .font(.system(size: 8, weight: .bold))
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background(clip.isReversed ? Color.orange.opacity(0.25) : Color.white.opacity(0.06))
                    .foregroundColor(clip.isReversed ? .orange : .secondary)
                    .cornerRadius(3)
                }
                .buttonStyle(.plain)
                .help(clip.isReversed ? "逆再生中（クリックで通常再生に戻す）" : "効果音を逆再生（リバース効果音）にする")

                Spacer()

                // Volume mini slider (Max 200%)
                HStack(spacing: 2) {
                    Text("音量:").font(.system(size: 8)).foregroundColor(.secondary)
                    Slider(
                        value: Binding(
                            get: { clip.volume },
                            set: { val in
                                if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                                    appState.soundClips[idx].volume = val
                                }
                            }
                        ),
                        in: 0...2.0
                    )
                    .frame(width: 45)
                    Text("\(Int(clip.volume * 100))%").font(.system(size: 7, design: .monospaced)).foregroundColor(.cyan)
                }
            }

            // SE File Badge
            HStack(spacing: 4) {
                if let p = clip.audioFilePath, FileManager.default.fileExists(atPath: p) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.green)
                        .font(.system(size: 8))
                    Text("効果音: \((p as NSString).lastPathComponent)")
                        .font(.system(size: 8, design: .monospaced))
                        .foregroundColor(Color(red: 0.1, green: 0.8, blue: 0.3))
                        .lineLimit(1)
                } else {
                    Image(systemName: "bolt.fill")
                        .foregroundColor(.orange)
                        .font(.system(size: 8))
                    Text("プリセットSE音源")
                        .font(.system(size: 8))
                        .foregroundColor(.secondary)
                }
                Spacer()
                Text(String(format: "%.2fs", clip.duration))
                    .font(.system(size: 8, design: .monospaced))
                    .foregroundColor(.secondary)
            }
            .padding(.top, 2)
        }
        .padding(6)
        .background(isSelected ? Color.green.opacity(0.20) : Color(red: 0.13, green: 0.14, blue: 0.16))
        .cornerRadius(4)
        .overlay(
            RoundedRectangle(cornerRadius: 4)
                .stroke(isSelected ? Color(red: 0.1, green: 0.8, blue: 0.3) : DAWTheme.trackBorder, lineWidth: 1)
        )
        .onTapGesture {
            selectedClipId = clip.id
        }
    }

    // MARK: - Scene Movie Preview Card (アニメーション付きムービープレビュー)
    private var sceneMoviePreviewCard: some View {
        let activeScene = currentActiveScene()
        let activeSlide = currentActiveSlide()

        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("ムービープレビュー", systemImage: "film")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white)

                if isPlaying {
                    HStack(spacing: 3) {
                        Circle()
                            .fill(Color.green)
                            .frame(width: 6, height: 6)
                        Text("再生中")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundColor(.green)
                    }
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Color.green.opacity(0.15))
                    .cornerRadius(3)
                }

                Spacer()

                if let scene = activeScene {
                    Text("S\(sceneIndex(for: scene)): 16:9 HD")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundColor(.cyan)
                } else {
                    Text("16:9 HD")
                        .font(.system(size: 9))
                        .foregroundColor(.secondary)
                }
            }

            let soundPreviewRatio: CGFloat = appState.effectiveAspectRatio()
            ZStack {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color(red: 0.12, green: 0.13, blue: 0.15))
                    .aspectRatio(soundPreviewRatio, contentMode: .fit)

                // 1. Keynote Native Recorded Movie Player
                if let videoPath = activeSlide?.animationVideoPath, FileManager.default.fileExists(atPath: videoPath) {
                    SlideVideoPlayerView(videoPath: videoPath)
                        .id(videoPath)
                        .aspectRatio(contentMode: .fit)
                        .cornerRadius(6)
                        .clipped()
                } else if let slidePath = (activeSlide?.slideImagePath.flatMap { FileManager.default.fileExists(atPath: $0) ? $0 : nil })
                                ?? (activeScene?.slideImagePath.flatMap { FileManager.default.fileExists(atPath: $0) ? $0 : nil })
                                ?? AppState.findLatestSlideImagePath(forProject: appState.currentProjectName, slideIndex: activeSlide?.slideIndex ?? (activeScene.flatMap { sceneIndex(for: $0) } ?? selectedSceneIndex)),
                          let slideImg = resolveImage(path: slidePath, name: nil, subfolder: nil) {
                    // 2. High-Resolution Slide Image (Keynote Native) with animated breathing & ambient glow
                    TimelineView(.animation) { timeline in
                        let time = timeline.date.timeIntervalSinceReferenceDate
                        let pulse = isPlaying ? (sin(time * 2.5) * 0.02 + 1.01) : 1.0

                        ZStack {
                            Image(nsImage: slideImg)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .scaleEffect(pulse)

                            if isPlaying {
                                LinearGradient(
                                    colors: [Color.cyan.opacity(0.06), Color.clear, Color.purple.opacity(0.06)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                                .blendMode(.screen)
                            }
                        }
                    }
                    .cornerRadius(6)
                    .clipped()
                } else {
                    // 3. Layer Render (Background + Character + Motion animation)
                    let bgImg = resolveImage(path: activeSlide?.backgroundImagePath, name: activeSlide?.backgroundName ?? activeScene?.backgroundName, subfolder: "背景")
                    let charImg = resolveImage(path: activeSlide?.characterImagePath, name: activeSlide?.characterName ?? activeScene?.characterName, subfolder: "立ち絵")

                    TimelineView(.animation) { timeline in
                        let time = timeline.date.timeIntervalSinceReferenceDate
                        let charBounce = isPlaying ? sin(time * 6.0) * 3.5 : sin(time * 1.8) * 1.2

                        ZStack {
                            // Background
                            if let bg = bgImg {
                                Image(nsImage: bg)
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                                    .clipped()
                            } else {
                                LinearGradient(
                                    colors: [Color(red: 0.18, green: 0.19, blue: 0.22), Color(red: 0.10, green: 0.11, blue: 0.13)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            }

                            // Character with breathing/lip-sync bounce
                            if let ch = charImg {
                                VStack {
                                    Spacer()
                                    HStack {
                                        Spacer()
                                        Image(nsImage: ch)
                                            .resizable()
                                            .aspectRatio(contentMode: .fit)
                                            .frame(maxHeight: 110)
                                            .offset(y: charBounce)
                                            .shadow(color: .black.opacity(0.3), radius: 4, x: 0, y: 2)
                                        Spacer()
                                    }
                                }
                            } else {
                                VStack(spacing: 4) {
                                    Image(systemName: "film.stack.fill")
                                        .font(.system(size: 24))
                                        .foregroundColor(Color.cyan.opacity(0.85))
                                        .rotationEffect(.degrees(isPlaying ? (time * 60).truncatingRemainder(dividingBy: 360) : 0))
                                    if let scene = activeScene {
                                        Text(scene.title)
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundColor(.white)
                                    }
                                }
                            }
                        }
                    }
                    .cornerRadius(6)
                    .clipped()
                }

                // Subtitle Overlay (テロップ字幕)
                if let scene = activeScene, !scene.telop.isEmpty {
                    VStack {
                        Spacer()
                        Text(scene.displayTelop.isEmpty ? scene.telop : scene.displayTelop)
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundColor(.white)
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.black.opacity(0.75))
                            .cornerRadius(4)
                            .padding(.horizontal, 6)
                            .padding(.bottom, 6)
                    }
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(isPlaying ? Color.blue : Color.gray.opacity(0.25), lineWidth: 1)
            )
        }
        .padding(8)
        .background(Color(red: 0.16, green: 0.17, blue: 0.19))
        .cornerRadius(6)
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(DAWTheme.trackBorder, lineWidth: 1)
        )
        .id(appState.slideAssetsVersion)
    }

    // MARK: - Region Inspector Card
    private var regionInspectorCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("リージョン情報", systemImage: "slider.horizontal.below.rectangle")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white)
                Spacer()
                if let clip = selectedClip() {
                    Text(clip.type)
                        .font(.system(size: 9, weight: .bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(colorForType(clip.type).opacity(0.25))
                        .foregroundColor(colorForType(clip.type))
                        .cornerRadius(3)
                }
            }

            if let clip = selectedClip() {
                VStack(spacing: 6) {
                    HStack {
                        Text("名前:").font(.caption2).foregroundColor(Color(white: 0.7))
                        Spacer()
                        Text(clip.name).font(.caption2).bold().foregroundColor(.white).lineLimit(1)
                    }
                    HStack {
                        Text("開始位置:").font(.caption2).foregroundColor(Color(white: 0.7))
                        Spacer()
                        Text(String(format: "%.2f s", clip.startTime)).font(.caption2).foregroundColor(.white)
                    }
                    HStack {
                        Text("長さ:").font(.caption2).foregroundColor(Color(white: 0.7))
                        Spacer()
                        Text(String(format: "%.2f s", clip.duration)).font(.caption2).foregroundColor(.white)
                    }
                    if let text = clip.text, !text.isEmpty {
                        HStack(alignment: .top) {
                            Text("セリフ:").font(.caption2).foregroundColor(Color(white: 0.7))
                            Spacer()
                            Text(text)
                                .font(.caption2)
                                .foregroundColor(.cyan)
                                .lineLimit(2)
                                .multilineTextAlignment(.trailing)
                        }
                    }

                    Divider().background(DAWTheme.trackBorder).padding(.vertical, 2)

                    // BGM / SE / 音声 再生コントロール
                    let isPlayingThis = soundManager.currentlyPlayingClipId == clip.id && soundManager.isPreviewPlaying
                    HStack {
                        Button(action: {
                            soundManager.togglePreview(clip: clip)
                        }) {
                            HStack(spacing: 4) {
                                Image(systemName: isPlayingThis ? "stop.fill" : "play.fill")
                                Text(isPlayingThis ? "停止" : "試聴再生")
                            }
                            .font(.caption2.bold())
                            .foregroundColor(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(isPlayingThis ? Color.red : Color.cyan.opacity(0.8))
                            .cornerRadius(4)
                        }
                        .buttonStyle(.plain)

                        Spacer()

                        // 逆再生トグル
                        Button(action: {
                            if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                                appState.soundClips[idx].isReversed.toggle()
                                if isPlayingThis {
                                    soundManager.playPreview(clip: appState.soundClips[idx])
                                }
                            }
                        }) {
                            HStack(spacing: 2) {
                                Image(systemName: "arrow.uturn.backward")
                                Text(clip.isReversed ? "逆再生 ON" : "逆再生")
                            }
                            .font(.caption2.bold())
                            .padding(.horizontal, 6)
                            .padding(.vertical, 4)
                            .background(clip.isReversed ? Color.orange.opacity(0.3) : Color.white.opacity(0.08))
                            .foregroundColor(clip.isReversed ? .orange : Color(white: 0.8))
                            .cornerRadius(4)
                        }
                        .buttonStyle(.plain)
                    }

                    // 倍速再生スライダー & プリセット
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text("再生速度 (倍速):").font(.caption2).foregroundColor(Color(white: 0.7))
                            Spacer()
                            Text(String(format: "%.2fx", clip.playbackRate))
                                .font(.caption2.bold())
                                .foregroundColor(clip.playbackRate != 1.0 ? .cyan : .white)
                        }

                        HStack(spacing: 4) {
                            ForEach([0.5, 0.75, 1.0, 1.25, 1.5, 2.0], id: \.self) { rate in
                                Button(action: {
                                    if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                                        appState.soundClips[idx].playbackRate = rate
                                        if isPlayingThis {
                                            soundManager.playPreview(clip: appState.soundClips[idx])
                                        }
                                    }
                                }) {
                                    Text(String(format: "%.2f", rate))
                                        .font(.system(size: 8, weight: .bold))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 2)
                                        .background(clip.playbackRate == rate ? Color.cyan.opacity(0.3) : Color.white.opacity(0.08))
                                        .foregroundColor(clip.playbackRate == rate ? .cyan : .white)
                                        .cornerRadius(2)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // 音量スライダー (Max 200%)
                    HStack {
                        Text("音量:").font(.caption2).foregroundColor(Color(white: 0.7))
                        Slider(
                            value: Binding(
                                get: { clip.volume },
                                set: { val in
                                    if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                                        appState.soundClips[idx].volume = val
                                    }
                                }
                            ),
                            in: 0...2.0
                        )
                        Text("\(Int(clip.volume * 100))%").font(.caption2.monospaced()).foregroundColor(.cyan)
                    }

                    // フェードイン (FI) スライダー & クイック設定
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text("フェードイン:").font(.caption2).foregroundColor(Color(white: 0.7))
                            Slider(
                                value: Binding(
                                    get: { clip.fadeInDuration },
                                    set: { val in
                                        if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                                            appState.soundClips[idx].fadeInDuration = (val * 10).rounded() / 10
                                        }
                                    }
                                ),
                                in: 0...10.0,
                                step: 0.1
                            )
                            Text(String(format: "%.1fs", clip.fadeInDuration)).font(.caption2.monospaced()).foregroundColor(.cyan)
                        }
                        HStack(spacing: 3) {
                            ForEach([0.0, 0.5, 1.0, 1.5, 2.0, 3.0, 5.0], id: \.self) { fi in
                                Button(action: {
                                    if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                                        appState.soundClips[idx].fadeInDuration = fi
                                    }
                                }) {
                                    Text(fi == 0 ? "0s" : String(format: "%.1fs", fi))
                                        .font(.system(size: 7.5, weight: abs(clip.fadeInDuration - fi) < 0.05 ? .bold : .regular))
                                        .padding(.horizontal, 4)
                                        .padding(.vertical, 1.5)
                                        .background(abs(clip.fadeInDuration - fi) < 0.05 ? Color.cyan.opacity(0.35) : Color.white.opacity(0.08))
                                        .foregroundColor(abs(clip.fadeInDuration - fi) < 0.05 ? .cyan : .secondary)
                                        .cornerRadius(2)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // フェードアウト (FO) スライダー & クイック設定
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text("フェードアウト:").font(.caption2).foregroundColor(Color(white: 0.7))
                            Slider(
                                value: Binding(
                                    get: { clip.fadeOutDuration },
                                    set: { val in
                                        if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                                            appState.soundClips[idx].fadeOutDuration = (val * 10).rounded() / 10
                                        }
                                    }
                                ),
                                in: 0...10.0,
                                step: 0.1
                            )
                            Text(String(format: "%.1fs", clip.fadeOutDuration)).font(.caption2.monospaced()).foregroundColor(Color(hex: "#DDA0DD"))
                        }
                        HStack(spacing: 3) {
                            ForEach([0.0, 0.5, 1.0, 1.5, 2.0, 3.0, 5.0, 8.0], id: \.self) { fo in
                                Button(action: {
                                    if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                                        appState.soundClips[idx].fadeOutDuration = fo
                                    }
                                }) {
                                    Text(fo == 0 ? "0s" : String(format: "%.1fs", fo))
                                        .font(.system(size: 7.5, weight: abs(clip.fadeOutDuration - fo) < 0.05 ? .bold : .regular))
                                        .padding(.horizontal, 4)
                                        .padding(.vertical, 1.5)
                                        .background(abs(clip.fadeOutDuration - fo) < 0.05 ? Color.purple.opacity(0.35) : Color.white.opacity(0.08))
                                        .foregroundColor(abs(clip.fadeOutDuration - fo) < 0.05 ? Color(hex: "#DDA0DD") : .secondary)
                                        .cornerRadius(2)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // クリップ共通設定: ループ再生 (繰り返し) & 即切り (シーン超過時カット)
                    if clip.type == "SE" || clip.type == "BGM" {
                        Divider().background(DAWTheme.trackBorder).padding(.vertical, 2)

                        // ループ再生 (繰り返し) トグル
                        Toggle(isOn: Binding(
                            get: { clip.isLooping },
                            set: { val in
                                if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                                    appState.soundClips[idx].isLooping = val
                                }
                            }
                        )) {
                            HStack(spacing: 4) {
                                Image(systemName: "repeat")
                                    .foregroundColor(.purple)
                                Text("繰り返し再生 (ループ)")
                                    .font(.caption2.bold())
                                    .foregroundColor(.white)
                            }
                        }
                        .toggleStyle(.switch)
                        .help("音声が途切れることなく指定シーン区間またはタイムライン長に合わせて繰り返し鳴り続けます")

                        // シーン切替時 即切りトグル
                        let isSpanning = clip.isSpanningScenes || (clip.spanStartSceneIndex != nil && clip.spanEndSceneIndex != nil)
                        Toggle(isOn: Binding(
                            get: { clip.isCutOffOnSceneEnd },
                            set: { val in
                                if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                                    appState.soundClips[idx].isCutOffOnSceneEnd = val
                                }
                            }
                        )) {
                            HStack(spacing: 4) {
                                Image(systemName: "scissors")
                                    .foregroundColor(.cyan)
                                Text(isSpanning ? "跨ぎ終了時に即切り" : "シーン切替時に即切り")
                                    .font(.caption2.bold())
                                    .foregroundColor(.white)
                            }
                        }
                        .toggleStyle(.switch)
                        .help(isSpanning ? "指定した跨ぎ終了シーンの末尾時刻で即座に再生を停止します" : "シーンの長さより音声が長い場合に、シーン終了時刻で即座に再生を停止します")

                        // シーン超過判定表示
                        let effectiveTargetDur = clipTargetSceneDuration(clip)
                        if let targetDur = effectiveTargetDur {
                            let evaluatedDur = clip.isLooping ? max(clip.duration, clip.effectiveDuration) : clip.effectiveDuration
                            if evaluatedDur > (targetDur + 0.05) {
                                HStack(spacing: 3) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .font(.system(size: 8))
                                        .foregroundColor(.orange)
                                    Text("\(clip.type)長(\(String(format: "%.1f", evaluatedDur))s) > \(isSpanning ? "跨ぎ" : "シーン")(\(String(format: "%.1f", targetDur))s)")
                                        .font(.system(size: 8, weight: .bold))
                                        .foregroundColor(.orange)
                                    Spacer()
                                    Text(clip.isCutOffOnSceneEnd ? "✂️ 即切り有効" : "⚠️ 跨いで継続")
                                        .font(.system(size: 8, weight: .bold))
                                        .foregroundColor(clip.isCutOffOnSceneEnd ? .cyan : .orange)
                                }
                                .padding(4)
                                .background(Color.orange.opacity(0.12))
                                .cornerRadius(3)
                            }
                        }

                        // ボイス文字連動フェード (1文字単位) セレクター
                        Divider().background(DAWTheme.trackBorder).padding(.vertical, 2)
                        let targetSceneIdx = clip.spanStartSceneIndex ?? clip.sceneIndex ?? selectedSceneIndex
                        let matchedVoice = appState.soundClips.first(where: {
                            if let vId = clip.voiceTriggerClipId {
                                return $0.id == vId
                            }
                            return $0.type == "Voice" && $0.sceneIndex == targetSceneIdx
                        })

                        if let clipIdx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                            VoiceCharFadeSelectorView(
                                clip: $appState.soundClips[clipIdx],
                                voiceClip: matchedVoice,
                                onUpdated: {
                                    appState.objectWillChange.send()
                                }
                            )
                        }
                    }
                }
            } else {
                Text("リージョンを選択すると詳細が表示されます")
                    .font(.caption2)
                    .foregroundColor(Color(white: 0.6))
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 4)
            }
        }
        .padding(8)
        .background(Color(red: 0.16, green: 0.17, blue: 0.19))
        .cornerRadius(6)
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(DAWTheme.trackBorder, lineWidth: 1)
        )
    }

    // MARK: - AI Sound Generator Card (MusicGen / SE / プロシージャルシンセ)
    private var aiSoundGeneratorCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            DisclosureGroup(
                isExpanded: $showAIDrawer,
                content: {
                    VStack(alignment: .leading, spacing: 8) {
                        // AI Engine Badge
                        HStack {
                            let isExtReady = aiSoundMode == "bgm" ? aiSoundService.hasConfiguredExternalBGMAPI : aiSoundService.hasConfiguredExternalSEAPI
                            Circle()
                                .fill(isExtReady ? Color.green : Color.blue)
                                .frame(width: 6, height: 6)
                            Text(aiSoundMode == "bgm" ? aiSoundService.activeBGMEngineSummary : aiSoundService.activeSEEngineSummary)
                                .font(.system(size: 10))
                                .lineLimit(1)
                                .foregroundColor(Color(white: 0.8))
                            Spacer()
                            Button(action: {
                                TohoAIService.shared.activeProgramTab = .externalAPI
                                appState.currentModule = .tohoAIStudio
                            }) {
                                Text("API設定")
                                    .font(.system(size: 9))
                                    .foregroundColor(.cyan)
                            }
                            .buttonStyle(.plain)
                        }

                        // モードセレクター
                        Picker("", selection: $aiSoundMode) {
                            Text("🎵 AI BGM 作曲").tag("bgm")
                            Text("⚡️ AI 効果音 (SE)").tag("se")
                        }
                        .pickerStyle(.segmented)

                        if aiSoundMode == "bgm" {
                            // クイックサジェスト
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 4) {
                                    Button("東方戦闘") { aiSoundService.bgmPrompt = "東方風 激しい戦闘曲 140bpm 弾幕バトル" }.buttonStyle(.bordered).font(.system(size: 9))
                                    Button("博麗神社") { aiSoundService.bgmPrompt = "東方・博麗神社 少女綺想曲風 巫女の日常と疾走" }.buttonStyle(.bordered).font(.system(size: 9))
                                    Button("魔法の森") { aiSoundService.bgmPrompt = "東方・魔法の森 恋色マスタースパーク風 シンセロック" }.buttonStyle(.bordered).font(.system(size: 9))
                                    Button("街角カフェ") { aiSoundService.bgmPrompt = "街角カフェ アコースティックギターとピアノのBGM" }.buttonStyle(.bordered).font(.system(size: 9))
                                    Button("深夜Lo-Fi") { aiSoundService.bgmPrompt = "深夜のデスク Lo-Fi チルビート 穏やかな作業用" }.buttonStyle(.bordered).font(.system(size: 9))
                                }
                            }

                            // プロンプト入力
                            TextField("BGMの情景・スタイルを入力", text: $aiSoundService.bgmPrompt)
                                .textFieldStyle(.roundedBorder)
                                .font(.caption)

                            // 尺とBPM
                            HStack {
                                Text("尺: \(Int(aiSoundService.bgmDurationSeconds))秒")
                                    .font(.system(size: 10))
                                    .foregroundColor(Color(white: 0.7))
                                Slider(value: $aiSoundService.bgmDurationSeconds, in: 5...30, step: 1)
                            }

                            // アクション
                            HStack(spacing: 6) {
                                Button(action: {
                                    aiSoundService.togglePlayBGM()
                                }) {
                                    HStack(spacing: 3) {
                                        Image(systemName: aiSoundService.isBGMPlaying ? "stop.fill" : "play.fill")
                                        Text(aiSoundService.isBGMPlaying ? "停止" : "試聴")
                                    }
                                    .font(.caption2)
                                }
                                .buttonStyle(.bordered)
                                .disabled(aiSoundService.generatedBGMURL == nil)

                                Button(action: {
                                    aiSoundService.generateBGM()
                                }) {
                                    HStack(spacing: 4) {
                                        if aiSoundService.isBGMGenerating {
                                            ProgressView().controlSize(.small)
                                        } else {
                                            Image(systemName: "sparkles")
                                        }
                                        Text(aiSoundService.isBGMGenerating ? "作曲中..." : "AI BGM 作曲")
                                            .font(.caption2)
                                            .bold()
                                    }
                                }
                                .buttonStyle(.borderedProminent)
                                .disabled(aiSoundService.isBGMGenerating)

                                if let item = aiSoundService.soundHistory.first(where: { $0.type == "BGM" }) {
                                    Button(action: {
                                        aiSoundService.insertToSoundMaker(item: item, trackType: "bgm")
                                    }) {
                                        HStack(spacing: 3) {
                                            Image(systemName: "plus.circle.fill")
                                            Text("タイムライン配置")
                                        }
                                        .font(.caption2)
                                        .foregroundColor(.green)
                                    }
                                    .buttonStyle(.bordered)
                                }
                            }
                        } else {
                            // SE モード
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 4) {
                                    Button("スペルカード") { aiSoundService.sePrompt = "スペルカード発動 レーザービーム 衝撃波 効果音" }.buttonStyle(.bordered).font(.system(size: 9))
                                    Button("打撃・爆発") { aiSoundService.sePrompt = "重い打撃と爆発音 ドカーン" }.buttonStyle(.bordered).font(.system(size: 9))
                                    Button("決定チャイム") { aiSoundService.sePrompt = "ゲームの決定音 ピロリン クリアなチャイム" }.buttonStyle(.bordered).font(.system(size: 9))
                                    Button("スマホ通知") { aiSoundService.sePrompt = "スマホのチャット着信音 ポロンと鳴るクリアな通知音" }.buttonStyle(.bordered).font(.system(size: 9))
                                    Button("光・魔法") { aiSoundService.sePrompt = "キラキラ光る魔法効果音 シャラララン" }.buttonStyle(.bordered).font(.system(size: 9))
                                }
                            }

                            // プロンプト入力
                            TextField("効果音の情景を入力", text: $aiSoundService.sePrompt)
                                .textFieldStyle(.roundedBorder)
                                .font(.caption)

                            // アクション
                            HStack(spacing: 6) {
                                Button(action: {
                                    aiSoundService.togglePlaySE()
                                }) {
                                    HStack(spacing: 3) {
                                        Image(systemName: aiSoundService.isSEPlaying ? "stop.fill" : "play.fill")
                                        Text(aiSoundService.isSEPlaying ? "停止" : "試聴")
                                    }
                                    .font(.caption2)
                                }
                                .buttonStyle(.bordered)
                                .disabled(aiSoundService.generatedSEURL == nil)

                                Button(action: {
                                    aiSoundService.generateSE()
                                }) {
                                    HStack(spacing: 4) {
                                        if aiSoundService.isSEGenerating {
                                            ProgressView().controlSize(.small)
                                        } else {
                                            Image(systemName: "bolt.fill")
                                        }
                                        Text(aiSoundService.isSEGenerating ? "生成中..." : "AI SE 生成")
                                            .font(.caption2)
                                            .bold()
                                    }
                                }
                                .buttonStyle(.borderedProminent)
                                .disabled(aiSoundService.isSEGenerating)

                                if let item = aiSoundService.soundHistory.first(where: { $0.type == "SE" }) {
                                    Button(action: {
                                        aiSoundService.insertToSoundMaker(item: item, trackType: "se")
                                    }) {
                                        HStack(spacing: 3) {
                                            Image(systemName: "plus.circle.fill")
                                            Text("タイムライン配置")
                                        }
                                        .font(.caption2)
                                        .foregroundColor(.green)
                                    }
                                    .buttonStyle(.bordered)
                                }
                            }
                        }
                    }
                    .padding(8)
                    .background(Color(red: 0.12, green: 0.13, blue: 0.15))
                    .cornerRadius(4)
                },
                label: {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                            .foregroundColor(.yellow)
                        Text("✨ AI BGM & 効果音 作曲・生成")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.white)
                        Spacer()
                    }
                }
            )
        }
        .padding(8)
        .background(Color(red: 0.16, green: 0.17, blue: 0.19))
        .cornerRadius(6)
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(DAWTheme.trackBorder, lineWidth: 1)
        )
    }

    /// クイック生成で選択可能な話者一覧（メイン/サブ/ナレーター + 主要東方キャラ + 既存トラック話者）
    private var quickGeneratorCharacters: [String] {
        let base = [
            "メイン", "サブ", "ナレ1", "ナレ2",
            "博麗霊夢", "霧雨魔理沙", "十六夜咲夜", "魂魄妖夢",
            "レミリア・スカーレット", "フランドール・スカーレット", "パチュリー・ノーレッジ",
            "東風谷早苗", "アリス・マーガトロイド", "射命丸文", "チルノ", "紅美鈴",
            "古明地さとり", "古明地こいし", "藤原妹紅", "伊吹萃香", "みとり"
        ]
        var result: [String] = []
        var seen = Set<String>()
        let trackChars = appState.audioTracks.compactMap { $0.characterName }.map { AppState.canonicalSpeakerName($0) }
        for c in base + trackChars + [targetCharacter] where !c.isEmpty && c != "操夢" && !seen.contains(c) {
            seen.insert(c)
            result.append(c)
        }
        return result
    }

    // MARK: - AquesTalk Quick Generator Card
    private var aquesTalkQuickGeneratorCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            DisclosureGroup(
                isExpanded: $showAquesTalkDrawer,
                content: {
                    VStack(alignment: .leading, spacing: 8) {
                        // Character / Voice Type Picker
                        HStack {
                            Text("キャラ:").font(.caption2).foregroundColor(Color(white: 0.7))
                            Picker("", selection: $targetCharacter) {
                                ForEach(quickGeneratorCharacters, id: \.self) { c in
                                    Text(c).tag(c)
                                }
                            }
                            .pickerStyle(.menu)
                            .frame(maxWidth: .infinity)
                        }

                        // Input Text
                        TextField("セリフを入力", text: $inputSpeechText)
                            .textFieldStyle(.roundedBorder)
                            .font(.caption)
                            .onChange(of: inputSpeechText) { newVal in
                                convertedVoiceSymbol = aquesTalk.convertToVoiceSymbol(text: newVal)
                            }

                        // ゆっくりボイスメーカー準拠: 音質改善 & 効果設定
                        VStack(spacing: 6) {
                            HStack {
                                Text("音質改善:").font(.caption2).foregroundColor(Color(white: 0.7))
                                Picker("", selection: $selectedQuality) {
                                    ForEach(AudioQualitySetting.allCases) { q in
                                        Text(q.displayName).tag(q)
                                    }
                                }
                                .pickerStyle(.menu)
                            }

                            HStack {
                                Text("効果指定:").font(.caption2).foregroundColor(Color(white: 0.7))
                                Picker("", selection: $selectedEffect) {
                                    ForEach(AudioEffectType.allCases) { eff in
                                        Text(eff.displayName).tag(eff)
                                    }
                                }
                                .pickerStyle(.menu)
                            }
                        }
                        .padding(6)
                        .background(Color(red: 0.12, green: 0.13, blue: 0.15))
                        .cornerRadius(4)
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .stroke(DAWTheme.trackBorder, lineWidth: 1)
                        )

                        // Actions: Preview & Place on Timeline
                        HStack(spacing: 8) {
                            Button(action: {
                                if aquesTalk.isCurrentlyPlaying {
                                    aquesTalk.stopPlayback()
                                    isSynthesizing = false
                                    return
                                }
                                isSynthesizing = true
                                if targetCharacter.contains("&") {
                                    aquesTalk.synthesizeDuoAndPlay(
                                        text: SlideItem.cleanDialogueText(from: inputSpeechText),
                                        speakerName: targetCharacter,
                                        customSpeed: speechSpeed != 100 ? speechSpeed : nil,
                                        quality: selectedQuality,
                                        effect: selectedEffect
                                    ) {
                                        DispatchQueue.main.async {
                                            self.isSynthesizing = false
                                        }
                                    }
                                } else {
                                    let preset = aquesTalk.characterPreset(for: targetCharacter)
                                    let vType = preset.voice
                                    aquesTalk.synthesizeAndPlay(
                                        text: SlideItem.cleanDialogueText(from: inputSpeechText),
                                        speed: speechSpeed,
                                        voice: vType,
                                        pitch: preset.pitch,
                                        quality: selectedQuality,
                                        effect: selectedEffect
                                    ) {
                                        DispatchQueue.main.async {
                                            self.isSynthesizing = false
                                        }
                                    }
                                }
                            }) {
                                HStack(spacing: 4) {
                                    Image(systemName: (isSynthesizing || aquesTalk.isCurrentlyPlaying) ? "stop.fill" : "play.circle")
                                    Text((isSynthesizing || aquesTalk.isCurrentlyPlaying) ? "停止" : "試聴")
                                }
                                .font(.caption2)
                                .foregroundColor((isSynthesizing || aquesTalk.isCurrentlyPlaying) ? .orange : .primary)
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)

                            Button(action: {
                                addVoiceClipToTimeline()
                            }) {
                                HStack(spacing: 4) {
                                    Image(systemName: "plus.rectangle.fill")
                                    Text("波形配置")
                                }
                                .font(.caption2)
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                        }

                        Divider().background(DAWTheme.trackBorder)

                        // 全スライド一括生成ボタン
                        Button(action: {
                            showBatchVoiceGenerationSheet = true
                        }) {
                            HStack(spacing: 6) {
                                Image(systemName: "sparkles.rectangle.stack.fill")
                                Text("スライド全音声一括生成...")
                            }
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.cyan)
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding(.top, 6)
                },
                label: {
                    Label("AquesTalk ゆっくりボイス配置", systemImage: "character.bubble")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                }
            )
        }
        .padding(8)
        .background(Color(red: 0.16, green: 0.17, blue: 0.19))
        .cornerRadius(6)
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(DAWTheme.trackBorder, lineWidth: 1)
        )
    }

    // MARK: - Dual Channel Strip (Track & Master Stereo Out)
    private var dualChannelStripView: some View {
        HStack(spacing: 12) {
            // Selected Track Channel Strip
            channelStripColumn(
                title: selectedTrack()?.name ?? "Track 1",
                isMaster: false,
                volume: Binding(
                    get: { selectedTrack()?.volume ?? 0.8 },
                    set: { val in
                        if let idx = appState.audioTracks.firstIndex(where: { $0.id == selectedTrackId }) {
                            appState.audioTracks[idx].volume = val
                        }
                    }
                ),
                pan: Binding(
                    get: { selectedTrack()?.pan ?? 0.0 },
                    set: { val in
                        if let idx = appState.audioTracks.firstIndex(where: { $0.id == selectedTrackId }) {
                            appState.audioTracks[idx].pan = val
                        }
                    }
                )
            )

            Divider().background(DAWTheme.trackBorder)

            // Master Stereo Out Strip
            channelStripColumn(
                title: "Stereo Out",
                isMaster: true,
                volume: .constant(0.9),
                pan: .constant(0.0)
            )
        }
        .padding(10)
        .background(Color(red: 0.16, green: 0.17, blue: 0.19))
        .cornerRadius(6)
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(DAWTheme.trackBorder, lineWidth: 1)
        )
    }

    private func channelStripColumn(title: String, isMaster: Bool, volume: Binding<Double>, pan: Binding<Double>) -> some View {
        VStack(spacing: 8) {
            Text(title)
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(.white)
                .lineLimit(1)

            // Pan Knob
            VStack(spacing: 2) {
                ZStack {
                    Circle()
                        .fill(Color(red: 0.22, green: 0.24, blue: 0.27))
                        .frame(width: 28, height: 28)
                        .overlay(Circle().stroke(DAWTheme.trackBorder, lineWidth: 1))
                    Rectangle()
                        .fill(Color.cyan)
                        .frame(width: 2, height: 10)
                        .offset(y: -6)
                        .rotationEffect(.degrees(pan.wrappedValue * 90.0))
                }
                Text(String(format: "%+.1f", pan.wrappedValue))
                    .font(.system(size: 8, design: .monospaced))
                    .foregroundColor(.secondary)
            }

            // Fader + dB Level Meter
            HStack(spacing: 6) {
                // dB Scale Numbers
                VStack(spacing: 12) {
                    Text("+6").font(.system(size: 7))
                    Text("0").font(.system(size: 7))
                    Text("-6").font(.system(size: 7))
                    Text("-12").font(.system(size: 7))
                    Text("-24").font(.system(size: 7))
                    Text("-48").font(.system(size: 7))
                }
                .foregroundColor(.secondary)

                // Fader Slider (Max 200%)
                Slider(value: volume, in: 0...2.0)
                    .frame(height: 120)
                    .rotationEffect(.degrees(-90))
                    .frame(width: 24, height: 120)

                // Peak Level Meter
                VStack(spacing: 1) {
                    ForEach(0..<20, id: \.self) { seg in
                        let segLevel = Double(19 - seg) / 20.0
                        let isActive = isPlaying && (currentMeterLevel * volume.wrappedValue >= segLevel)
                        Rectangle()
                            .fill(meterColor(for: segLevel, isActive: isActive))
                            .frame(width: 8, height: 5)
                    }
                }
                .background(Color.black.opacity(0.6))
                .cornerRadius(2)
            }
            .frame(height: 125)

            // Mute / Solo Buttons
            HStack(spacing: 4) {
                if !isMaster {
                    Button(action: {
                        if let idx = appState.audioTracks.firstIndex(where: { $0.id == selectedTrackId }) {
                            appState.audioTracks[idx].isMuted.toggle()
                        }
                    }) {
                        Text("M")
                            .font(.system(size: 9, weight: .bold))
                            .frame(width: 20, height: 16)
                            .background(selectedTrack()?.isMuted == true ? Color.orange : Color.secondary.opacity(0.3))
                            .foregroundColor(.white)
                            .cornerRadius(3)
                    }
                    .buttonStyle(.plain)

                    Button(action: {
                        if let idx = appState.audioTracks.firstIndex(where: { $0.id == selectedTrackId }) {
                            appState.audioTracks[idx].isSolo.toggle()
                        }
                    }) {
                        Text("S")
                            .font(.system(size: 9, weight: .bold))
                            .frame(width: 20, height: 16)
                            .background(selectedTrack()?.isSolo == true ? Color.yellow : Color.secondary.opacity(0.3))
                            .foregroundColor(selectedTrack()?.isSolo == true ? .black : .white)
                            .cornerRadius(3)
                    }
                    .buttonStyle(.plain)
                } else {
                    Text("Bnc")
                        .font(.system(size: 8, weight: .bold))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 2)
                        .background(Color.blue.opacity(0.3))
                        .foregroundColor(.cyan)
                        .cornerRadius(3)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func meterColor(for level: Double, isActive: Bool) -> Color {
        guard isActive else { return Color.white.opacity(0.08) }
        if level > 0.85 { return DAWTheme.meterRed }
        if level > 0.65 { return DAWTheme.meterYellow }
        return DAWTheme.meterGreen
    }

    // MARK: - Main Timeline Area View (ルーラー・シーン分割・トラック波形の完全同期スクロール)
    private var dawTimelineAreaView: some View {
        ScrollViewReader { timelineProxy in
            ScrollView([.horizontal, .vertical], showsIndicators: true) {
                let totalWidth = max(900, CGFloat(totalTimelineDuration) * CGFloat(zoomScale))

                HStack(alignment: .top, spacing: 0) {
                    // Left Fixed Header Column (Width: 210)
                    VStack(alignment: .leading, spacing: 0) {
                        // 1. Ruler Header Spacer
                        Rectangle()
                            .fill(DAWTheme.rulerBackground)
                            .frame(width: 210, height: 26)
                            .overlay(
                                HStack {
                                    Text("トラック / シーン")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundColor(.secondary)
                                        .padding(.leading, 12)
                                    Spacer()
                                }
                            )

                        Divider().background(DAWTheme.trackBorder)

                        // 2. Movie Scene Thumbnails Header
                        Rectangle()
                            .fill(DAWTheme.stripBackground)
                            .frame(width: 210, height: 38)
                            .overlay(
                                HStack(spacing: 6) {
                                    Image(systemName: "film")
                                        .font(.system(size: 11))
                                        .foregroundColor(.cyan)
                                    Text("シーン分割 (Scenes)")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundColor(.white)
                                    Spacer()
                                }
                                .padding(.leading, 12)
                            )

                        Divider().background(DAWTheme.trackBorder)

                        // 3. Audio Tracks Headers
                        VStack(spacing: 0) {
                            ForEach(appState.audioTracks) { track in
                                trackHeaderView(track: track)
                                    .frame(width: 210, height: 68)
                                    .background(selectedTrackId == track.id ? DAWTheme.trackHeaderBackground.opacity(1.3) : DAWTheme.trackHeaderBackground)
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        selectedTrackId = track.id
                                    }
                                Divider().background(DAWTheme.trackBorder)
                            }

                            // Bottom Add Track Bar Header Spacer
                            Rectangle()
                                .fill(DAWTheme.windowBackground)
                                .frame(width: 210, height: 36)
                        }
                    }
                    .frame(width: 210)

                    Divider().background(DAWTheme.trackBorder)

                    // Right Main Timeline Body (Shared Horizontal Scale & Coordinates)
                    ZStack(alignment: .topLeading) {
                        // Background Grid Lines across full width
                        timelineGridLinesView
                            .frame(width: totalWidth)

                        // Selected Scene Highlight Overlay across full tracks (選択シーンの区間ハイライト)
                        selectedSceneHighlightBackground

                        VStack(alignment: .leading, spacing: 0) {
                            // 1. Ruler Scale Measures (同期ルーラー)
                            rulerScaleContentView(width: totalWidth)
                                .frame(width: totalWidth, height: 26)

                            Divider().background(DAWTheme.trackBorder)

                            // 2. Movie Scene Thumbnails Strip (シーン分割レーン: 絶対座標配置)
                            sceneThumbnailsLaneView(proxy: timelineProxy, width: totalWidth)
                                .frame(width: totalWidth, height: 38)

                            Divider().background(DAWTheme.trackBorder)

                            // 3. Waveform Track Lanes
                            VStack(spacing: 0) {
                                ForEach(appState.audioTracks) { track in
                                    trackLaneContentView(track: track, width: totalWidth)
                                        .frame(width: totalWidth, height: 68)
                                    Divider().background(DAWTheme.trackBorder)
                                }

                                // Bottom Action Bar Content
                                addTrackBottomBarContent(width: totalWidth)
                                    .frame(width: totalWidth, height: 36)
                            }
                        }

                        // Playhead Vertical Line across all tracks
                        playheadVerticalLineView
                    }
                    .frame(width: totalWidth)
                }
            }
            .onChange(of: selectedSceneIndex) { newIndex in
                withAnimation(.easeInOut(duration: 0.3)) {
                    timelineProxy.scrollTo("scene_anchor_\(newIndex)", anchor: .center)
                }
            }
            .onAppear {
                // サウンドメーカー復帰時に直前の選択シーン位置へタイムライン表示を即時スクロール復元
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    withAnimation(.easeInOut(duration: 0.3)) {
                        timelineProxy.scrollTo("scene_anchor_\(selectedSceneIndex)", anchor: .center)
                    }
                }
            }
        }
    }

    // MARK: - Selected Scene Highlight Background
    private var selectedSceneHighlightBackground: some View {
        let scenes = activeSceneList()
        let sIdx = max(0, min(selectedSceneIndex - 1, scenes.count - 1))
        let (sStart, sEnd) = sceneTimeRange(index: sIdx)
        let startX = CGFloat(sStart) * CGFloat(zoomScale)
        let sWidth = max(2.0, CGFloat(sEnd - sStart) * CGFloat(zoomScale))

        return Rectangle()
            .fill(Color.cyan.opacity(0.08))
            .overlay(
                Rectangle()
                    .stroke(Color.cyan.opacity(0.35), lineWidth: 1.5)
            )
            .frame(width: sWidth)
            .offset(x: startX)
            .allowsHitTesting(false)
    }

    // MARK: - Ruler Scale Content (秒数・タイムコードが正確に視認できるルーラー)
    private func rulerScaleContentView(width: CGFloat) -> some View {
        HStack(spacing: 0) {
            ForEach(0..<Int(totalTimelineDuration / 2.0), id: \.self) { bar in
                let seconds = bar * 2
                let isMajor = (seconds % 10 == 0) // 10秒ごとにタイムコード表示
                let timeString = String(format: "%02d:%02d", seconds / 60, seconds % 60)

                HStack(alignment: .top, spacing: 0) {
                    if isMajor {
                        Text(timeString)
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundColor(.white.opacity(0.9))
                            .padding(.leading, 3)
                            .padding(.top, 3)
                    } else {
                        // 2秒ごとの小目盛り
                        VStack(spacing: 0) {
                            Rectangle()
                                .fill(Color.white.opacity(0.25))
                                .frame(width: 1, height: 6)
                                .padding(.leading, 2)
                                .padding(.top, 2)
                            Spacer()
                        }
                    }
                    Spacer()
                }
                .frame(width: CGFloat(zoomScale * 2.0), height: 26)
                .overlay(
                    Rectangle()
                        .stroke(DAWTheme.trackBorder.opacity(isMajor ? 0.6 : 0.25), lineWidth: 0.5)
                )
            }
        }
        .frame(width: width, alignment: .leading)
        .background(DAWTheme.rulerBackground)
    }

    // MARK: - Scene Strip Lane (シーン分割トラック: 音声クリップ・ルーラーと絶対座標で完全一致)
    private func sceneThumbnailsLaneView(proxy: ScrollViewProxy, width: CGFloat) -> some View {
        let scenes = activeSceneList()

        return HStack(spacing: 0) {
            ForEach(Array(scenes.enumerated()), id: \.element.id) { index, scene in
                let sNum = index + 1
                let itemWidth = max(2.0, CGFloat(scene.duration) * CGFloat(zoomScale))

                sceneStripItemView(scene: scene, index: index, width: itemWidth, proxy: proxy)
                    .frame(width: itemWidth, height: 32)
                    .clipped()
                    .id("scene_anchor_\(sNum)")
            }
            Spacer(minLength: 0)
        }
        .frame(width: width, height: 38, alignment: .leading)
        .background(DAWTheme.stripBackground)
    }

    private func sceneStripItemView(scene: MovieScene, index: Int, width: CGFloat, proxy: ScrollViewProxy? = nil) -> some View {
        let sNum = index + 1
        let isSelected = selectedSceneIndex == sNum
        let cleanTitle = scene.displayCleanTitle
        // 重複を除去したタイトル (例: "シーン 46: タイトル" -> "タイトル")
        let shortTitle: String = {
            if cleanTitle.hasPrefix("シーン \(sNum): ") {
                return String(cleanTitle.dropFirst("シーン \(sNum): ".count)).trimmingCharacters(in: .whitespacesAndNewlines)
            } else if cleanTitle == "シーン \(sNum)" || cleanTitle == "スライド #\(sNum)" {
                return ""
            }
            return cleanTitle
        }()

        let hasAnimation = scene.animationDuration != nil || scene.animationNote != nil

        return Button(action: {
            selectScene(index: sNum, proxy: proxy)
        }) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 3)
                    .fill(
                        isSelected ?
                            LinearGradient(
                                colors: [Color.cyan.opacity(0.85), Color.blue.opacity(0.75)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ) :
                            (hasAnimation ?
                                LinearGradient(
                                    colors: [Color.purple.opacity(0.60), Color.blue.opacity(0.40)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ) :
                                LinearGradient(
                                    colors: [Color.blue.opacity(0.40), Color.purple.opacity(0.30)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ))
                    )

                HStack(spacing: 3) {
                    if width >= 55 {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : (hasAnimation ? "film.stack.fill" : "film"))
                            .font(.system(size: 8))
                            .foregroundColor(isSelected ? .white : (hasAnimation ? .yellow : .cyan))
                    }

                    VStack(alignment: .leading, spacing: 1) {
                        if width >= 85 && !shortTitle.isEmpty {
                            Text("S\(sNum): \(shortTitle)")
                                .font(.system(size: 9, weight: isSelected ? .black : .bold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                        } else {
                            Text("S\(sNum)")
                                .font(.system(size: 9, weight: isSelected ? .black : .bold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                        }

                        if width >= 40 {
                            HStack(spacing: 2) {
                                if hasAnimation {
                                    Text("🎬")
                                        .font(.system(size: 6))
                                }
                                Text(String(format: "%.1fs", scene.duration))
                                    .font(.system(size: 7.5, design: .monospaced))
                                    .foregroundColor(hasAnimation ? .yellow : .white.opacity(isSelected ? 0.95 : 0.7))
                                    .lineLimit(1)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 3)
            }
            .frame(width: max(2, width), height: 32)
            .clipped()
            .overlay(
                RoundedRectangle(cornerRadius: 3)
                    .stroke(isSelected ? Color.cyan : (hasAnimation ? Color.yellow.opacity(0.5) : Color.cyan.opacity(0.3)), lineWidth: isSelected ? 2.5 : 1)
            )
            .shadow(color: isSelected ? Color.cyan.opacity(0.7) : Color.clear, radius: isSelected ? 3 : 0)
            .contextMenu {
                Button(action: {
                    selectScene(index: sNum, proxy: proxy)
                    showSceneVoiceManagerSheet = true
                }) {
                    Label("このシーンの音声をポップアップで管理...", systemImage: "waveform.badge.mic")
                }

                Button(action: {
                    selectScene(index: sNum, proxy: proxy)
                    showBatchVoiceGenerationSheet = true
                }) {
                    Label("スライドから全音声一括生成...", systemImage: "sparkles")
                }
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Track Waveform Lane View
    private func trackLaneContentView(track: AudioTrack, width: CGFloat) -> some View {
        let scenes = activeSceneList()
        return ZStack(alignment: .leading) {
            // Background Track Lane
            Rectangle()
                .fill(DAWTheme.timelineBackground)
                .frame(width: width, height: 68)

            // Clips on this Track (シーン範囲外の孤立クリップは描画除外)
            let clipsOnTrack = appState.soundClips.filter { clip in
                guard clip.trackId == track.id else { return false }
                if !scenes.isEmpty, let sIdx = clip.spanStartSceneIndex ?? clip.sceneIndex, sIdx > scenes.count {
                    return false
                }
                return true
            }
            ForEach(clipsOnTrack) { clip in
                clipWaveformRegionView(clip: clip, track: track)
            }
        }
        .frame(width: width, height: 68)
        .contentShape(Rectangle())
        .onTapGesture { location in
            let clickedSeconds = Double(location.x) / zoomScale
            currentTime = max(0, min(totalTimelineDuration, clickedSeconds))
            if isPlaying {
                soundManager.startTimelinePlayback(from: currentTime, clips: appState.soundClips, scenes: activeSceneList())
            }
        }
    }

    // MARK: - Track Header View
    private func trackHeaderView(track: AudioTrack) -> some View {
        let trackIndex = (appState.audioTracks.firstIndex(where: { $0.id == track.id }) ?? 0) + 1
        let isSelected = selectedTrackId == track.id

        return HStack(spacing: 8) {
            // Track Number & Color Accent Indicator
            HStack(spacing: 4) {
                Rectangle()
                    .fill(Color(hex: track.colorHex))
                    .frame(width: 4, height: 50)
                    .cornerRadius(2)

                Text("\(trackIndex)")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundColor(.secondary)
                    .frame(width: 14)
            }

            // Track Icon & Info
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: track.icon)
                        .font(.system(size: 12))
                        .foregroundColor(Color(hex: track.colorHex))

                    Text(track.name)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(isSelected ? .white : .white.opacity(0.85))
                        .lineLimit(1)
                }

                // Volume slider & Pan Knob inside header
                HStack(spacing: 6) {
                    // Mute / Solo / Rec buttons
                    HStack(spacing: 3) {
                        trackStateButton(title: "M", isActive: track.isMuted, activeColor: .orange) {
                            if let idx = appState.audioTracks.firstIndex(where: { $0.id == track.id }) {
                                appState.audioTracks[idx].isMuted.toggle()
                            }
                        }
                        trackStateButton(title: "S", isActive: track.isSolo, activeColor: .yellow) {
                            if let idx = appState.audioTracks.firstIndex(where: { $0.id == track.id }) {
                                appState.audioTracks[idx].isSolo.toggle()
                            }
                        }
                        trackStateButton(title: "R", isActive: track.isRecordArm, activeColor: .red) {
                            if let idx = appState.audioTracks.firstIndex(where: { $0.id == track.id }) {
                                appState.audioTracks[idx].isRecordArm.toggle()
                            }
                        }
                    }

                    // Mini Volume Slider (Max 200%)
                    Slider(
                        value: Binding(
                            get: { track.volume },
                            set: { val in
                                if let idx = appState.audioTracks.firstIndex(where: { $0.id == track.id }) {
                                    appState.audioTracks[idx].volume = val
                                }
                            }
                        ),
                        in: 0...2.0
                    )
                    .frame(width: 50)
                }
            }

            Spacer()
        }
        .padding(.horizontal, 8)
        .overlay(
            isSelected ?
                RoundedRectangle(cornerRadius: 0)
                    .stroke(Color.cyan.opacity(0.6), lineWidth: 1)
                : nil
        )
    }

    private func trackStateButton(title: String, isActive: Bool, activeColor: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 8, weight: .bold))
                .frame(width: 16, height: 16)
                .background(isActive ? activeColor : Color.white.opacity(0.1))
                .foregroundColor(isActive ? (activeColor == .yellow ? .black : .white) : .secondary)
                .cornerRadius(2)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Waveform Region View (波の形で表示する機能)
    private func clipWaveformRegionView(clip: SoundClip, track: AudioTrack) -> some View {
        let scenes = activeSceneList()
        let displayStartTime = resolvedClipDisplayStartTime(clip, scenes: scenes)
        let displayDuration = resolvedClipDisplayDuration(clip, displayStartTime: displayStartTime, scenes: scenes)
        let clipX = CGFloat(displayStartTime) * CGFloat(zoomScale)
        let clipWidth = max(35, CGFloat(displayDuration) * CGFloat(zoomScale))
        let isSelected = selectedClipId == clip.id
        let clipColor = Color(hex: clip.colorHex ?? track.colorHex)
        let isSpanning = clip.isSpanningScenes || (clip.spanStartSceneIndex != nil && clip.spanEndSceneIndex != nil)

        // シーン長超過 & 即切りカットオフ判定
        var sceneEndOffsetInClip: CGFloat? = nil
        var isCutOffApplicable = false
        let targetCutSceneIndex = clip.spanEndSceneIndex ?? clip.sceneIndex

        if (clip.type == "SE" || clip.type == "BGM"),
           let sIdx = targetCutSceneIndex, sIdx >= 1 && sIdx <= scenes.count {
            let sRange = sceneTimeRange(index: sIdx - 1)
            let sceneEndT = sRange.end
            let evaluatedDuration = clip.isLooping ? max(clip.duration, clip.effectiveDuration) : clip.effectiveDuration
            if (displayStartTime + evaluatedDuration) > sceneEndT {
                isCutOffApplicable = true
                let cutSeconds = max(0, sceneEndT - displayStartTime)
                sceneEndOffsetInClip = CGFloat(cutSeconds) * CGFloat(zoomScale)
            }
        }

        return ZStack(alignment: .topLeading) {
            // Region Box Background
            RoundedRectangle(cornerRadius: 4)
                .fill(isSpanning ? Color.purple.opacity(0.35) : clipColor.opacity(0.25))

            // Upper Title Ribbon
            VStack(spacing: 0) {
                HStack(spacing: 3) {
                    Image(systemName: isSpanning ? "arrow.triangle.merge" : "waveform")
                        .font(.system(size: 8))

                    // シーン跨ぎバッジ または 所属シーンバッジ
                    if isSpanning, let start = clip.spanStartSceneIndex, let end = clip.spanEndSceneIndex {
                        Text("★ S\(start)〜S\(end) 跨ぎ")
                            .font(.system(size: 7, weight: .bold))
                            .padding(.horizontal, 3)
                            .padding(.vertical, 1)
                            .background(Color.white.opacity(0.25))
                            .cornerRadius(2)
                    } else if let sIdx = clip.sceneIndex {
                        Text("S\(sIdx)")
                            .font(.system(size: 7, weight: .bold))
                            .padding(.horizontal, 3)
                            .padding(.vertical, 1)
                            .background(Color.black.opacity(0.35))
                            .cornerRadius(2)
                    }

                    // ループバッジ
                    if clip.isLooping {
                        HStack(spacing: 1) {
                            Image(systemName: "repeat").font(.system(size: 6))
                            Text("LOOP").font(.system(size: 6.5, weight: .bold))
                        }
                        .padding(.horizontal, 3)
                        .padding(.vertical, 1)
                        .background(Color.purple.opacity(0.40))
                        .foregroundColor(.white)
                        .cornerRadius(2)
                    }

                    // 即切りバッジ
                    if clip.isCutOffOnSceneEnd {
                        HStack(spacing: 1) {
                            Image(systemName: "scissors").font(.system(size: 6))
                            Text("即切").font(.system(size: 6.5, weight: .bold))
                        }
                        .padding(.horizontal, 3)
                        .padding(.vertical, 1)
                        .background(Color.cyan.opacity(0.40))
                        .foregroundColor(.white)
                        .cornerRadius(2)
                    }

                    Text(clip.name)
                        .font(.system(size: 9, weight: .bold))
                        .lineLimit(1)

                    // 倍速バッジ
                    if clip.playbackRate != 1.0 {
                        Text(String(format: "%.2fx", clip.playbackRate))
                            .font(.system(size: 7, weight: .bold))
                            .padding(.horizontal, 3)
                            .padding(.vertical, 1)
                            .background(Color.cyan.opacity(0.35))
                            .foregroundColor(.cyan)
                            .cornerRadius(2)
                    }

                    // フェードバッジ
                    if clip.fadeInDuration > 0 || clip.fadeOutDuration > 0 {
                        HStack(spacing: 2) {
                            if clip.fadeInDuration > 0 {
                                let fiStr = String(format: "%.1f", clip.fadeInDuration)
                                Text("FI:" + fiStr + "s")
                            }
                            if clip.fadeOutDuration > 0 {
                                let foStr = String(format: "%.1f", clip.fadeOutDuration)
                                Text("FO:" + foStr + "s")
                            }
                        }
                        .font(.system(size: 6.5, weight: .bold))
                        .padding(.horizontal, 3)
                        .padding(.vertical, 1)
                        .background(Color.purple.opacity(0.35))
                        .foregroundColor(Color(hex: "#DDA0DD"))
                        .cornerRadius(2)
                    }

                    // 文字連動バッジ (再生開始文字 / フェードアウト文字)
                    if clip.voiceTriggerEnabled || clip.startCharIndex != nil || clip.fadeOutCharIndex != nil {
                        HStack(spacing: 3) {
                            if let sIdx = clip.startCharIndex ?? clip.fadeInCharIndex {
                                HStack(spacing: 1) {
                                    Text("🟢")
                                        .font(.system(size: 6))
                                    Text("文字[\(sIdx)]")
                                        .font(.system(size: 6.5, weight: .bold))
                                }
                            }
                            if let foIdx = clip.fadeOutCharIndex {
                                HStack(spacing: 1) {
                                    Text("🟣")
                                        .font(.system(size: 6))
                                    Text("FO[\(foIdx)]")
                                        .font(.system(size: 6.5, weight: .bold))
                                }
                            }
                        }
                        .padding(.horizontal, 3)
                        .padding(.vertical, 1)
                        .background(Color.green.opacity(0.35))
                        .foregroundColor(.green)
                        .cornerRadius(2)
                    }

                    // 逆再生バッジ
                    if clip.isReversed {
                        Text("◀ REV")
                            .font(.system(size: 7, weight: .bold))
                            .padding(.horizontal, 3)
                            .padding(.vertical, 1)
                            .background(Color.orange.opacity(0.45))
                            .foregroundColor(.orange)
                            .cornerRadius(2)
                    }

                    Spacer()

                    Text(String(format: "%.1fs", displayDuration))
                        .font(.system(size: 8))
                        .opacity(0.8)
                }
                .foregroundColor(.white)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(isSpanning ? Color.purple.opacity(0.85) : clipColor.opacity(0.75))

                // Realistic Audio Waveform Shape (波の形 / 逆再生時は反転)
                let basePoints = clip.waveformPoints ?? sampleWaveform(for: clip.name)
                let renderPoints = clip.isReversed ? Array(basePoints.reversed()) : basePoints
                WaveformDisplayShape(points: renderPoints)
                    .fill(isSpanning ? Color(hex: "#DDA0DD") : clipColor)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 3)
            }

            // シーン切り替え時の即切り境界ライン (カットライン)
            if isCutOffApplicable, let cutX = sceneEndOffsetInClip, cutX > 0, cutX < clipWidth {
                if clip.isCutOffOnSceneEnd {
                    // 即切り有効時の赤いカット境界線 & ハサミマーク
                    ZStack(alignment: .topTrailing) {
                        Rectangle()
                            .fill(Color.black.opacity(0.50))
                            .frame(width: max(0, clipWidth - cutX), height: 58)
                            .offset(x: cutX)

                        VStack(spacing: 2) {
                            Image(systemName: "scissors")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundColor(.cyan)
                                .background(Color.black.opacity(0.7))
                                .clipShape(Circle())
                            Rectangle()
                                .fill(Color.cyan)
                                .frame(width: 1.5, height: 44)
                        }
                        .offset(x: cutX - 4, y: 2)
                    }
                    .allowsHitTesting(false)
                } else {
                    // 即切りOFF時の警告境界線
                    Rectangle()
                        .stroke(Color.orange.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                        .frame(width: 1, height: 58)
                        .offset(x: cutX)
                        .allowsHitTesting(false)
                }
            }

            // フェードイン (FI) の視覚的ランプ表示 (DAW風)
            let activeEndWidth: CGFloat = {
                if isCutOffApplicable && clip.isCutOffOnSceneEnd, let cutX = sceneEndOffsetInClip, cutX > 0 && cutX < clipWidth {
                    return cutX
                }
                return clipWidth
            }()

            if clip.fadeInDuration > 0.001 {
                let fiWidth = min(activeEndWidth, CGFloat(clip.fadeInDuration) * CGFloat(zoomScale))
                if fiWidth > 1 {
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: 0))
                        path.addLine(to: CGPoint(x: fiWidth, y: 0))
                        path.addLine(to: CGPoint(x: 0, y: 58))
                        path.closeSubpath()
                    }
                    .fill(
                        LinearGradient(
                            gradient: Gradient(colors: [Color.black.opacity(0.45), Color.clear]),
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .allowsHitTesting(false)

                    // フェードインの傾斜カーブライン
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: 58))
                        path.addLine(to: CGPoint(x: fiWidth, y: 0))
                    }
                    .stroke(Color.cyan.opacity(0.85), style: StrokeStyle(lineWidth: 1.2, dash: [3, 2]))
                    .allowsHitTesting(false)
                }
            }

            // フェードアウト (FO) の視覚的ランプ表示 (DAW風)
            if clip.fadeOutDuration > 0.001 {
                let foWidth = min(activeEndWidth, CGFloat(clip.fadeOutDuration) * CGFloat(zoomScale))
                let foStart = max(0, activeEndWidth - foWidth)
                if foWidth > 1 {
                    Path { path in
                        path.move(to: CGPoint(x: foStart, y: 0))
                        path.addLine(to: CGPoint(x: activeEndWidth, y: 0))
                        path.addLine(to: CGPoint(x: activeEndWidth, y: 58))
                        path.closeSubpath()
                    }
                    .fill(
                        LinearGradient(
                            gradient: Gradient(colors: [Color.clear, Color.black.opacity(0.45)]),
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .allowsHitTesting(false)

                    // フェードアウトの傾斜カーブライン
                    Path { path in
                        path.move(to: CGPoint(x: foStart, y: 0))
                        path.addLine(to: CGPoint(x: activeEndWidth, y: 58))
                    }
                    .stroke(Color(hex: "#DDA0DD").opacity(0.85), style: StrokeStyle(lineWidth: 1.2, dash: [3, 2]))
                    .allowsHitTesting(false)
                }
            }
        }
        .frame(width: clipWidth, height: 58)
        .overlay(
            RoundedRectangle(cornerRadius: 4)
                .stroke(isSelected ? Color.white : (isSpanning ? Color(hex: "#DDA0DD") : clipColor), lineWidth: isSelected ? 2 : 1)
        )
        .offset(x: clipX, y: 5)
        .contentShape(Rectangle())
        .onTapGesture {
            selectedClipId = clip.id
            selectedTrackId = track.id
            if let sIdx = clip.sceneIndex ?? clip.spanStartSceneIndex {
                selectScene(index: sIdx)
            }
        }
        .gesture(
            DragGesture()
                .onChanged { gesture in
                    if draggingClipId != clip.id {
                        draggingClipId = clip.id
                        dragInitialStartTime = displayStartTime
                    }
                    let deltaSeconds = Double(gesture.translation.width) / zoomScale
                    if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                        let newStart = max(0, dragInitialStartTime + deltaSeconds)
                        appState.soundClips[idx].startTime = newStart
                        
                        // ドラッグ位置がどのシーンにあるかをリアルタイムに動的検出して即座に追従
                        var acc: Double = 0.0
                        var targetSceneIdx = 1
                        var relTime = newStart
                        for (sI, sc) in scenes.enumerated() {
                            let nextAcc = acc + sc.duration
                            if newStart >= acc && (newStart < nextAcc || sI == scenes.count - 1) {
                                targetSceneIdx = sI + 1
                                relTime = max(0.0, newStart - acc)
                                break
                            }
                            acc = nextAcc
                        }
                        appState.soundClips[idx].sceneIndex = targetSceneIdx
                        appState.soundClips[idx].sceneRelativeStartTime = relTime
                    }
                }
                .onEnded { _ in
                    if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                        appState.soundClips[idx].voiceTriggerEnabled = false
                        appState.updateClipSceneTiming(clipId: clip.id)
                        appState.saveUndoSnapshot()
                    }
                    draggingClipId = nil
                }
        )
        .contextMenu {
            Button(action: {
                let targetDur = clipTargetSceneDuration(clip)
                soundManager.togglePreview(clip: clip, sceneDuration: targetDur)
            }) {
                Label(soundManager.currentlyPlayingClipId == clip.id && soundManager.isPreviewPlaying ? "停止" : "試聴再生", systemImage: soundManager.currentlyPlayingClipId == clip.id && soundManager.isPreviewPlaying ? "stop.circle" : "play.circle")
            }

            Divider()

            // ループ再生（繰り返し）トグル
            Button(action: {
                if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                    appState.soundClips[idx].isLooping.toggle()
                }
            }) {
                Label(
                    clip.isLooping ? "ループ再生 (繰り返し): ON (クリックでOFF)" : "ループ再生 (繰り返し): OFF (クリックでON)",
                    systemImage: "repeat"
                )
            }

            // シーン切替時 即切りトグル
            Button(action: {
                if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                    appState.soundClips[idx].isCutOffOnSceneEnd.toggle()
                }
            }) {
                Label(
                    clip.isCutOffOnSceneEnd ? "シーン切替時の即切り: ON (クリックでOFF)" : "シーン切替時の即切り: OFF (クリックでON)",
                    systemImage: clip.isCutOffOnSceneEnd ? "scissors" : "scissors.badge.ellipsis"
                )
            }

            if clip.type == "SE" || clip.type == "BGM" {
                Menu("フェードイン (FI) 設定") {
                    Section(header: Text("秒数指定")) {
                        ForEach([0.0, 0.2, 0.5, 1.0, 1.5, 2.0, 3.0, 5.0], id: \.self) { fi in
                            Button(action: {
                                if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                                    appState.soundClips[idx].fadeInDuration = fi
                                    appState.log("\(clip.type)『\(clip.name)』のフェードイン時間を \(String(format: "%.1f", fi))秒に設定しました")
                                }
                            }) {
                                HStack {
                                    Text(fi == 0.0 ? "なし (0.0s)" : String(format: "%.1f 秒", fi))
                                    if abs(clip.fadeInDuration - fi) < 0.01 {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    }

                    charTriggerMenuSection(clip: clip, isStart: true)
                }

                Menu("フェードアウト (FO) 設定") {
                    Section(header: Text("秒数指定")) {
                        ForEach([0.0, 0.2, 0.5, 1.0, 1.5, 2.0, 3.0, 5.0, 8.0], id: \.self) { fo in
                            Button(action: {
                                if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                                    appState.soundClips[idx].fadeOutDuration = fo
                                    appState.log("\(clip.type)『\(clip.name)』のフェードアウト時間を \(String(format: "%.1f", fo))秒に設定しました")
                                }
                            }) {
                                HStack {
                                    Text(fo == 0.0 ? "なし (0.0s)" : String(format: "%.1f 秒", fo))
                                    if abs(clip.fadeOutDuration - fo) < 0.01 {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    }

                    charTriggerMenuSection(clip: clip, isStart: false)
                }

                Button(action: {
                    selectedClipForCharFade = clip
                }) {
                    Label("セリフ文字連動 再生 & フェード詳細設定...", systemImage: "text.cursor")
                }
            }

            Divider()

            Button(action: {
                if let path = clip.audioFilePath {
                    scoreViewerInitialURL = URL(fileURLWithPath: path)
                } else {
                    scoreViewerInitialURL = nil
                }
                showScoreViewerSheet = true
            }) {
                Label("この音声を五線譜PDF楽譜化 (自動採譜)...", systemImage: "music.quarternote.3")
            }

            Divider()
            Button(role: .destructive, action: {
                deleteClip(clip)
            }) {
                Label("このクリップを削除", systemImage: "trash")
            }
        }
    }

    // MARK: - Playhead & Grid Lines
    private var timelineGridLinesView: some View {
        HStack(spacing: 0) {
            ForEach(0..<Int(totalTimelineDuration), id: \.self) { sec in
                Rectangle()
                    .fill(DAWTheme.gridLine)
                    .frame(width: 1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(width: CGFloat(zoomScale))
            }
        }
    }

    private var playheadVerticalLineView: some View {
        let playheadX = CGFloat(currentTime) * CGFloat(zoomScale)
        return ZStack(alignment: .top) {
            // Top Triangle Marker
            Path { path in
                path.move(to: CGPoint(x: playheadX - 6, y: 0))
                path.addLine(to: CGPoint(x: playheadX + 6, y: 0))
                path.addLine(to: CGPoint(x: playheadX, y: 10))
                path.closeSubpath()
            }
            .fill(DAWTheme.playheadColor)

            // Vertical Line down
            Rectangle()
                .fill(DAWTheme.playheadColor)
                .frame(width: 1.5)
                .offset(x: playheadX - 0.75)
        }
    }

    // MARK: - Bottom Add Track Action Bar Content (ファイル画面から読み込み可能)
    private func addTrackBottomBarContent(width: CGFloat) -> some View {
        HStack(spacing: 12) {
            Button(action: {
                let newTrack = AudioTrack(
                    name: "Track \(appState.audioTracks.count + 1)",
                    type: "voice",
                    icon: "waveform",
                    colorHex: "#00CEC9",
                    characterName: "東方キャラクター"
                )
                appState.audioTracks.append(newTrack)
            }) {
                Label("トラックを追加", systemImage: "plus")
                    .font(.caption)
            }
            .buttonStyle(.plain)
            .padding(.leading, 14)

            Button(action: {
                addVoiceClipToTimeline()
            }) {
                Label("ボイス配置", systemImage: "person.wave.2")
                    .font(.caption)
            }
            .buttonStyle(.plain)

            // ファイル画面からSEを読み込む
            Button(action: {
                selectAudioFileViaOpenPanel(type: "SE")
            }) {
                HStack(spacing: 3) {
                    Image(systemName: "folder.badge.plus")
                    Text("SEファイル読み込み...")
                }
                .font(.caption)
                .foregroundColor(.green)
            }
            .buttonStyle(.plain)
            .help("効果音ファイルをファイル選択画面から読み込んでタイムラインに配置")

            // ファイル画面からBGMを読み込む
            Button(action: {
                selectAudioFileViaOpenPanel(type: "BGM")
            }) {
                HStack(spacing: 3) {
                    Image(systemName: "folder.badge.plus")
                    Text("BGMファイル読み込み...")
                }
                .font(.caption)
                .foregroundColor(Color(hex: "#DDA0DD"))
            }
            .buttonStyle(.plain)
            .help("音楽ファイルをファイル選択画面から読み込んでタイムラインに配置")

            Spacer()
        }
        .padding(.vertical, 8)
        .frame(width: width, alignment: .leading)
        .background(DAWTheme.windowBackground)
    }

    // MARK: - Playback Timer Logic
    private func togglePlayback() {
        if isPlaying {
            stopPlayback()
        } else {
            startPlayback()
        }
    }

    private func startPlayback() {
        isPlaying = true
        soundManager.startTimelinePlayback(from: currentTime, clips: appState.soundClips, scenes: activeSceneList())
        playbackStartMediaTime = CACurrentMediaTime()
        playbackStartTimeOffset = currentTime
        playbackTimer?.invalidate()
        let timer = Timer(timeInterval: 0.033, repeats: true) { _ in
            let now = CACurrentMediaTime()
            let elapsed = now - playbackStartMediaTime
            var newTime = playbackStartTimeOffset + elapsed
            if newTime >= totalTimelineDuration {
                newTime = 0.0
                playbackStartMediaTime = CACurrentMediaTime()
                playbackStartTimeOffset = 0.0
                soundManager.startTimelinePlayback(from: 0.0, clips: appState.soundClips, scenes: activeSceneList())
            }
            currentTime = newTime
            soundManager.updateTimelinePlayback(currentTime: newTime, clips: appState.soundClips, scenes: activeSceneList())
            // Animate meter
            currentMeterLevel = Double.random(in: 0.4...0.95)
        }
        RunLoop.main.add(timer, forMode: .common)
        playbackTimer = timer
    }

    private func stopPlayback() {
        isPlaying = false
        soundManager.stopTimelinePlayback()
        aquesTalk.stopPlayback()
        playingClipPreviewId = nil
        playbackTimer?.invalidate()
        playbackTimer = nil
        currentMeterLevel = 0.0
    }

    // MARK: - Scene Navigation & Helper Methods (2つの青枠連動)
    private func syncSelectionToLoadedProject(scenes: [MovieScene]) {
        guard !scenes.isEmpty else { return }

        // 現在選択中のシーンが有効範囲内なら、勝手にジャンプさせない
        if selectedSceneIndex >= 1 && selectedSceneIndex <= scenes.count {
            return
        }

        // 読み込まれたクリップに所属シーン情報があれば、最初のクリップのシーン番号に自動選択
        let validClips = appState.soundClips.filter { $0.sceneIndex != nil }
        let targetIndex: Int
        if let minSceneIdx = validClips.compactMap({ $0.sceneIndex }).min(),
           minSceneIdx >= 1 && minSceneIdx <= scenes.count {
            targetIndex = minSceneIdx
        } else {
            targetIndex = 1
        }

        selectScene(index: targetIndex)
    }

    private func selectScene(index: Int, proxy: ScrollViewProxy? = nil) {
        let scenes = activeSceneList()
        guard index >= 1 && index <= scenes.count else { return }
        selectedSceneIndex = index
        appState.soundMakerSelectedSceneIndex = index
        appState.selectedSceneIndex = index - 1
        seekToScene(index: index - 1)

        // タイムラインをそのシーン位置へスクロール
        if let p = proxy {
            withAnimation(.easeInOut(duration: 0.3)) {
                p.scrollTo("scene_anchor_\(index)", anchor: .center)
            }
        }

        // そのシーンに音声クリップがあれば選択クリップを連動
        let clips = voiceClips(for: index)
        if let first = clips.first {
            selectedClipId = first.id
        }
    }

    // MARK: - Audio File Import via OpenPanel (編集ファイル読み込み時のようなファイル画面)
    private func selectAudioFileViaOpenPanel(type: String) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.message = "シーン \(selectedSceneIndex) に配置する\(type)ファイル (.wav, .mp3, .m4a, .aiff, .ogg, .flac) を選択してください"
        panel.prompt = "タイムラインに読み込み"

        if panel.runModal() == .OK {
            let urls = panel.urls
            for (offset, url) in urls.enumerated() {
                let fileName = url.deletingPathExtension().lastPathComponent
                let ext = url.pathExtension.uppercased()

                // 音声の長さと波形を精密取得
                var audioDuration: Double = (type == "BGM") ? 30.0 : 1.2
                if let player = try? AVAudioPlayer(contentsOf: url) {
                    audioDuration = max(0.4, player.duration)
                }

                let sRange = sceneTimeRange(index: max(0, selectedSceneIndex - 1))
                let clipStartTime = sRange.start + (Double(offset) * 0.4)

                let trackId: String
                let trackColor: String
                if type == "BGM" {
                    trackId = appState.audioTracks.first(where: { $0.type == "bgm" })?.id ?? "track_bgm"
                    trackColor = "#9B59B6"
                } else {
                    trackId = appState.audioTracks.first(where: { $0.type == "se" })?.id ?? "track_se"
                    trackColor = "#2ECC71"
                }

                let waveCount = max(16, min(48, Int(audioDuration * 4)))
                let relStart = max(0.0, clipStartTime - sRange.start)
                let newClip = SoundClip(
                    name: "\(type): \(fileName)",
                    type: type,
                    duration: audioDuration,
                    volume: (type == "BGM") ? 0.65 : 0.85,
                    startTime: clipStartTime,
                    trackId: trackId,
                    colorHex: trackColor,
                    waveformPoints: generateRandomWaveform(count: waveCount),
                    sceneIndex: selectedSceneIndex,
                    sceneRelativeStartTime: relStart,
                    audioFilePath: url.path
                )
                appState.soundClips.append(newClip)
                selectedClipId = newClip.id
                appState.syncClipsToMovieScenes(appState.soundClips)
                appState.log("シーン \(selectedSceneIndex) に\(type)「\(fileName) (\(ext))」を読み込み配置しました (長さ: \(String(format: "%.2f", audioDuration))秒)")
            }
        }
    }

    private func addPresetSE(name: String) {
        let sRange = sceneTimeRange(index: max(0, selectedSceneIndex - 1))
        let seClip = SoundClip(
            name: name,
            type: "SE",
            duration: 0.8,
            volume: 0.85,
            startTime: sRange.start + 0.1,
            trackId: "track_se",
            colorHex: "#2ECC71",
            waveformPoints: [0.9, 0.7, 0.4, 0.2, 0.05],
            sceneIndex: selectedSceneIndex,
            sceneRelativeStartTime: 0.1
        )
        appState.soundClips.append(seClip)
        selectedClipId = seClip.id
        appState.syncClipsToMovieScenes(appState.soundClips)
        appState.log("シーン \(selectedSceneIndex) に\(name)を追加しました")
    }

    private func seekToScene(index: Int) {
        let scenes = activeSceneList()
        guard index >= 0 && index < scenes.count else { return }
        var acc: Double = 0.0
        for i in 0..<index {
            acc += scenes[i].duration
        }
        currentTime = min(totalTimelineDuration, acc)
        appState.soundMakerCurrentTime = currentTime
    }

    private func sceneTimeRange(index: Int) -> (start: Double, end: Double) {
        let scenes = activeSceneList()
        guard index >= 0 && index < scenes.count else { return (0, 0) }
        var acc: Double = 0.0
        for i in 0..<index {
            acc += scenes[i].duration
        }
        let dur = scenes[index].duration
        return (acc, acc + dur)
    }

    // 特定のシーンに属する音声クリップ (Voice、再生開始時刻順にソート)
    private func voiceClips(for sceneIdx: Int) -> [SoundClip] {
        let scenes = activeSceneList()
        guard sceneIdx >= 1 && sceneIdx <= scenes.count else { return [] }
        let (sStart, sEnd) = sceneTimeRange(index: sceneIdx - 1)

        return appState.soundClips.filter { clip in
            if clip.type != "Voice" { return false }
            if let cIdx = clip.sceneIndex {
                return cIdx == sceneIdx
            }
            // sceneIndex 未設定の場合は時間帯で判定
            let clipMid = clip.startTime + (clip.duration * 0.5)
            return clipMid >= sStart && clipMid < sEnd
        }.sorted { $0.startTime < $1.startTime }
    }

    /// シーン内の音声クリップの再生順序を入れ替え（direction: -1 で上へ/先へ、+1 で下へ/後へ）
    private func moveVoiceClipOrder(clip: SoundClip, direction: Int) {
        let vClips = voiceClips(for: selectedSceneIndex)
        guard let curIdx = vClips.firstIndex(where: { $0.id == clip.id }) else { return }
        let targetIdx = curIdx + direction
        guard targetIdx >= 0 && targetIdx < vClips.count else { return }

        // クリップリストを並び替え
        var reordered = vClips
        reordered.swapAt(curIdx, targetIdx)

        // シーン先頭時刻
        let scenes = activeSceneList()
        guard selectedSceneIndex >= 1 && selectedSceneIndex <= scenes.count else { return }
        let (sStart, _) = sceneTimeRange(index: selectedSceneIndex - 1)

        // 並び順に従って startTime を順次再計算（各セリフの終了後 0.2 秒に次のセリフ）
        var pos = sStart
        for item in reordered {
            if let gIdx = appState.soundClips.firstIndex(where: { $0.id == item.id }) {
                appState.soundClips[gIdx].startTime = pos
                pos += item.duration + 0.2
            }
        }

        // MovieScene の voice / voice2 と voice2StartTimeOffset も同期
        if selectedSceneIndex - 1 < appState.movieScenes.count {
            let scIdx = selectedSceneIndex - 1
            if reordered.count >= 1 {
                appState.movieScenes[scIdx].voiceCharacter = reordered[0].character
                appState.movieScenes[scIdx].voiceAudioPath = reordered[0].audioFilePath
                appState.movieScenes[scIdx].voiceDuration = reordered[0].duration
            }
            if reordered.count >= 2 {
                appState.movieScenes[scIdx].voice2Character = reordered[1].character
                appState.movieScenes[scIdx].voice2AudioPath = reordered[1].audioFilePath
                appState.movieScenes[scIdx].voice2Duration = reordered[1].duration
                let v1Dur = reordered[0].duration
                appState.movieScenes[scIdx].voice2StartTimeOffset = v1Dur + 0.2
            }
            // シーンの長さも必要に応じて拡張
            let totalDur = reordered.reduce(0.0) { $0 + $1.duration } + Double(max(0, reordered.count - 1)) * 0.2 + 0.6
            appState.movieScenes[scIdx].duration = max(appState.movieScenes[scIdx].duration, totalDur)
        }

        appState.saveUndoSnapshot()
        appState.log("音声順序変更: 『\(clip.name)』を順序 \(targetIdx + 1) に移動しました")
    }

    /// 音声クリップの再生タイミング（連続再生 / 同時再生）を切り替え
    private func toggleVoiceClipSequential(clip: SoundClip, index: Int, vClips: [SoundClip], sceneStart: Double) {
        guard let gIdx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) else { return }
        let offset = clip.startTime - sceneStart

        if offset > 0.05 {
            // 現在連続再生 -> 同時再生（シーン先頭）へ
            appState.soundClips[gIdx].startTime = sceneStart
            if selectedSceneIndex - 1 < appState.movieScenes.count {
                appState.movieScenes[selectedSceneIndex - 1].voice2StartTimeOffset = 0.0
            }
            appState.log("再生タイミング変更: 『\(clip.name)』を同時再生に変更")
        } else {
            // 現在同時再生 -> 連続再生（前のクリップの直後）へ
            let prevClip = vClips[index - 1]
            let newStart = prevClip.startTime + prevClip.duration + 0.2
            appState.soundClips[gIdx].startTime = newStart
            if selectedSceneIndex - 1 < appState.movieScenes.count {
                appState.movieScenes[selectedSceneIndex - 1].voice2StartTimeOffset = prevClip.duration + 0.2
            }
            appState.log("再生タイミング変更: 『\(clip.name)』を連続再生に変更 (+ \(String(format: "%.1f", prevClip.duration + 0.2))s)")
        }
        appState.saveUndoSnapshot()
    }

    /// クリップを削除し、タイムラインおよびムービーメーカーのシーン情報（BGM/SE/ボイス）と即時完全同期
    private func deleteClip(_ clip: SoundClip) {
        if soundManager.currentlyPlayingClipId == clip.id {
            soundManager.stopPreview()
        }
        appState.soundClips.removeAll(where: { $0.id == clip.id })
        if selectedClipId == clip.id {
            selectedClipId = nil
        }
        // シーン時間・タイムライン配置を完全再同期（最後の1件を削除した場合もムービーシーン側をクリア）
        appState.syncSceneAndClipTimings(autoFitDuration: false)
        if appState.soundClips.isEmpty {
            appState.syncClipsToMovieScenes([])
        }
    }

    // 特定のシーンに属する、またはそのシーンをカバーしているBGM
    private func bgmClips(for sceneIdx: Int) -> [SoundClip] {
        let scenes = activeSceneList()
        guard sceneIdx >= 1 && sceneIdx <= scenes.count else { return [] }
        let (sStart, sEnd) = sceneTimeRange(index: sceneIdx - 1)

        return appState.soundClips.filter { clip in
            if clip.type != "BGM" { return false }
            // 複数シーン跨ぎの場合
            if let start = clip.spanStartSceneIndex, let end = clip.spanEndSceneIndex {
                guard start >= 1 && start <= scenes.count else { return false }
                let clampedEnd = min(scenes.count, end)
                if sceneIdx >= start && sceneIdx <= clampedEnd {
                    return true
                }
                if clip.isCutOffOnSceneEnd {
                    return false
                }
                let clipStart = resolvedClipDisplayStartTime(clip, scenes: scenes)
                let clipEnd = clipStart + clip.effectiveDuration
                return clipStart < sEnd && clipEnd > sStart
            }
            // 単一シーン所属の場合: 即切りONならそのシーンのみで終了し後続シーンに重複表示しない
            if let cIdx = clip.sceneIndex {
                guard cIdx >= 1 && cIdx <= scenes.count else { return false }
                if cIdx == sceneIdx {
                    return true
                }
                if clip.isCutOffOnSceneEnd {
                    return false
                }
                let clipStart = resolvedClipDisplayStartTime(clip, scenes: scenes)
                let clipEnd = clipStart + clip.effectiveDuration
                return clipStart < sEnd && clipEnd > sStart
            }
            // シーン番号未指定クリップの時間重複判定
            let clipStart = clip.startTime
            let clipEnd = clip.startTime + clip.effectiveDuration
            return (clipStart < sEnd && clipEnd > sStart)
        }
    }

    // 特定のシーンに属する、またはそのシーンをカバーしているSE
    private func seClips(for sceneIdx: Int) -> [SoundClip] {
        let scenes = activeSceneList()
        guard sceneIdx >= 1 && sceneIdx <= scenes.count else { return [] }
        let (sStart, sEnd) = sceneTimeRange(index: sceneIdx - 1)

        return appState.soundClips.filter { clip in
            if clip.type != "SE" { return false }
            if let start = clip.spanStartSceneIndex, let end = clip.spanEndSceneIndex {
                guard start >= 1 && start <= scenes.count else { return false }
                let clampedEnd = min(scenes.count, end)
                if sceneIdx >= start && sceneIdx <= clampedEnd {
                    return true
                }
                if clip.isCutOffOnSceneEnd {
                    return false
                }
                let clipStart = resolvedClipDisplayStartTime(clip, scenes: scenes)
                let clipEnd = clipStart + clip.effectiveDuration
                return clipStart < sEnd && clipEnd > sStart
            }
            if let cIdx = clip.sceneIndex {
                guard cIdx >= 1 && cIdx <= scenes.count else { return false }
                if cIdx == sceneIdx {
                    return true
                }
                if clip.isCutOffOnSceneEnd {
                    return false
                }
                let clipStart = resolvedClipDisplayStartTime(clip, scenes: scenes)
                let clipEnd = clipStart + clip.effectiveDuration
                return clipStart < sEnd && clipEnd > sStart
            }
            let clipMid = clip.startTime + (clip.duration * 0.5)
            return clipMid >= sStart && clipMid < sEnd
        }
    }

    // 音声クリップの試聴プレビュー再生 (実ファイル優先 & 音量・速度完全適用)
    private func togglePlayVoiceClip(_ clip: SoundClip) {
        if playingClipPreviewId == clip.id {
            aquesTalk.stopPlayback()
            soundManager.stopPreview()
            playingClipPreviewId = nil
            return
        }

        aquesTalk.stopPlayback()
        soundManager.stopPreview()
        playingClipPreviewId = clip.id

        // 実音声ファイルが存在する場合は指定音量 (clip.volume) を適用して実音声ファイル再生
        if let p = clip.audioFilePath, FileManager.default.fileExists(atPath: p) {
            soundManager.playPreview(clip: clip) {
                DispatchQueue.main.async {
                    if self.playingClipPreviewId == clip.id {
                        self.playingClipPreviewId = nil
                    }
                }
            }
            return
        }

        let text = clip.text ?? clip.name
        let char = clip.character ?? "博麗霊夢"
        let vType = clip.voiceType ?? aquesTalk.voiceType(for: char)
        let effectivePitch = clip.pitch != 100 ? clip.pitch : aquesTalk.characterPreset(for: char).pitch

        // 実ファイルがない場合は AquesTalk で合成試聴
        DispatchQueue.global(qos: .userInitiated).async {
            let wavData: Data?
            if char.contains("&") {
                wavData = self.aquesTalk.synthesizeDuoVoiceToWavData(
                    text: text,
                    speakerName: char,
                    customSpeed: clip.speed != 100 ? clip.speed : nil,
                    quality: self.selectedQuality,
                    effect: self.selectedEffect
                )
            } else {
                wavData = self.aquesTalk.synthesizeToWavData(
                    text: text,
                    speed: clip.speed,
                    voice: vType,
                    pitch: effectivePitch,
                    quality: self.selectedQuality,
                    effect: self.selectedEffect
                )
            }

            DispatchQueue.main.async {
                guard self.playingClipPreviewId == clip.id else { return }
                if let data = wavData, let player = try? AVAudioPlayer(data: data) {
                    player.volume = Float(max(0.0, min(2.0, clip.volume)))
                    player.play()
                    // 終了待ち
                    DispatchQueue.main.asyncAfter(deadline: .now() + clip.duration) {
                        if self.playingClipPreviewId == clip.id {
                            self.playingClipPreviewId = nil
                        }
                    }
                } else {
                    self.playingClipPreviewId = nil
                }
            }
        }
    }

    // ⚡️ この音声を指定されたキャラクター名・パラメータで再生成
    private func regenerateVoiceClip(_ clip: SoundClip) {
        guard let rawText = clip.text, !rawText.isEmpty else { return }
        let text = SlideItem.cleanDialogueText(from: rawText)
        guard !text.isEmpty else { return }
        let char = clip.character ?? targetCharacter
        let vType = clip.voiceType ?? aquesTalk.voiceType(for: char)
        let speed = clip.speed
        let effectivePitch = clip.pitch != 100 ? clip.pitch : aquesTalk.characterPreset(for: char).pitch

        isRegeneratingVoice = true
        appState.log("スライド \(clip.sceneIndex ?? selectedSceneIndex) のキャラクター[\(char)]セリフ『\(text)』を再生成中 (音量: \(Int(clip.volume * 100))%, 音程: \(effectivePitch)%)...")

        DispatchQueue.global(qos: .userInitiated).async {
            let wavData: Data?
            let safeChar = char.replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: ":", with: "_")
            if char.contains("&") && !char.components(separatedBy: "&").allSatisfy({ $0 == char.components(separatedBy: "&")[0] }) {
                wavData = self.aquesTalk.synthesizeDuoVoiceToWavData(
                    text: text,
                    speakerName: char,
                    customSpeed: speed != 100 ? speed : nil,
                    quality: self.selectedQuality,
                    effect: self.selectedEffect
                )
            } else {
                let singleChar = char.contains("&") ? (char.components(separatedBy: "&").first ?? char) : char
                let finalVType = self.aquesTalk.voiceType(for: singleChar)
                wavData = self.aquesTalk.synthesizeToWavData(
                    text: text,
                    speed: speed,
                    voice: finalVType,
                    pitch: effectivePitch,
                    quality: self.selectedQuality,
                    effect: self.selectedEffect
                )
            }

            // 音声ファイル保存先を決定・更新
            var targetFilePath: String? = clip.audioFilePath
            if let data = wavData {
                let audioDir = URL(fileURLWithPath: TohoStudioPaths.shared.generatedAudioDir, isDirectory: true)
                try? FileManager.default.createDirectory(at: audioDir, withIntermediateDirectories: true)
                let sIdx = clip.sceneIndex ?? self.selectedSceneIndex

                // 同一スライド内の同一キャラクターの先行クリップ数を考慮してサフィックスを付与
                let sameSlideClips = self.appState.soundClips.filter { $0.type == "Voice" && ($0.sceneIndex ?? 0) == sIdx && $0.character == char }
                let myIdxInSame = sameSlideClips.firstIndex(where: { $0.id == clip.id }) ?? 0
                let suffix = myIdxInSame > 0 ? "_\(myIdxInSame + 1)" : ""
                let fileName = String(format: "Slide_%03d_%@%@.wav", sIdx, safeChar, suffix)
                let fileURL = audioDir.appendingPathComponent(fileName)
                if (try? data.write(to: fileURL)) != nil {
                    targetFilePath = fileURL.path
                }
            }

            DispatchQueue.main.async {
                self.isRegeneratingVoice = false
                guard let idx = self.appState.soundClips.firstIndex(where: { $0.id == clip.id }) else { return }

                var finalAudioDuration: Double = clip.duration
                if let data = wavData, data.count > 44 {
                    // WAVヘッダからサンプリングレート・チャンネル数・ビット深度を正確に取得し実再生時間を算出
                    let sampleRate = Double(data.withUnsafeBytes { $0.load(fromByteOffset: 24, as: UInt32.self) })
                    let channels = Double(data.withUnsafeBytes { $0.load(fromByteOffset: 22, as: UInt16.self) })
                    let bitsPerSample = Double(data.withUnsafeBytes { $0.load(fromByteOffset: 34, as: UInt16.self) })

                    if sampleRate > 0 && channels > 0 && bitsPerSample > 0 {
                        let bytesPerSec = sampleRate * channels * (bitsPerSample / 8.0)
                        let pcmBytes = Double(data.count - 44)
                        finalAudioDuration = max(0.8, pcmBytes / bytesPerSec)
                    } else {
                        finalAudioDuration = max(1.2, Double(data.count - 44) / 88200.0)
                    }

                    self.appState.soundClips[idx].duration = finalAudioDuration
                    self.appState.soundClips[idx].waveformPoints = self.generateRandomWaveform(count: 24)
                }

                self.appState.soundClips[idx].character = char
                self.appState.soundClips[idx].name = "[\(char)] \(text)"
                self.appState.soundClips[idx].text = text
                self.appState.soundClips[idx].voiceSymbol = self.aquesTalk.convertToVoiceSymbol(text: text)
                self.appState.soundClips[idx].voiceType = vType
                self.appState.soundClips[idx].speed = speed
                self.appState.soundClips[idx].pitch = effectivePitch
                if let path = targetFilePath {
                    self.appState.soundClips[idx].audioFilePath = path
                }

                // トラックの適切な設定
                if let track = self.appState.audioTracks.first(where: { $0.characterName == char || $0.name.contains(char) }) {
                    self.appState.soundClips[idx].trackId = track.id
                    self.appState.soundClips[idx].colorHex = track.colorHex
                }

                // ⚡️ 画面上部のシーン時間と実際の音声再生時間を即時・完全連動同期
                self.appState.syncSceneAndClipTimings(autoFitDuration: true)

                // タイムライン位置を現在のシーン開始位置に更新
                self.seekToScene(index: max(0, self.selectedSceneIndex - 1))

                let sIdx = max(0, min(self.selectedSceneIndex - 1, self.activeSceneList().count - 1))
                let currentSceneDur = self.activeSceneList()[sIdx].duration
                self.appState.log("スライド \(self.selectedSceneIndex) のキャラクター[\(char)]音声『\(text)』を再生成しました (音声長: \(String(format: "%.2f", finalAudioDuration))秒, シーン長: \(String(format: "%.1f", currentSceneDur))秒)")
            }
        }
    }

    /// キャラクター名を指定・変更
    private func changeVoiceClipCharacter(clip: SoundClip, newCharacter: String) {
        guard let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) else { return }
        let cleanChar = SlideItem.normalizeSpeakerName(newCharacter)
        appState.soundClips[idx].character = cleanChar
        let text = appState.soundClips[idx].text ?? appState.soundClips[idx].name
        appState.soundClips[idx].name = "[\(cleanChar)] \(text)"

        // トラックの検索または割り当て
        let track = appState.ensureVoiceTrack(for: cleanChar)
        appState.soundClips[idx].trackId = track.id
        appState.soundClips[idx].colorHex = track.colorHex

        // キャラクター固有のプリセット声種とピッチを適用
        let preset = aquesTalk.characterPreset(for: cleanChar)
        appState.soundClips[idx].voiceType = preset.voice
        appState.soundClips[idx].pitch = preset.pitch
        if preset.speed != 100 && appState.soundClips[idx].speed == 100 {
            appState.soundClips[idx].speed = preset.speed
        }

        // ムービーシーンにも即時反映
        let sIdx = clip.sceneIndex ?? selectedSceneIndex
        if sIdx >= 1 && sIdx <= appState.movieScenes.count {
            let scIdx = sIdx - 1
            let vClips = voiceClips(for: sIdx)
            if let firstV = vClips.first, firstV.id == clip.id {
                appState.movieScenes[scIdx].voiceCharacter = cleanChar
            } else if vClips.count >= 2 && vClips[1].id == clip.id {
                appState.movieScenes[scIdx].voice2Character = cleanChar
            }
        }
        appState.saveUndoSnapshot()
        appState.log("キャラクター指定: 『\(cleanChar)』に変更しました")
    }

    /// 音声を別のスライド（シーン）へ直接スライド移動
    private func moveVoiceClipToScene(clip: SoundClip, targetSceneIndex: Int) {
        guard let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) else { return }
        let scenes = activeSceneList()
        guard targetSceneIndex >= 1 && targetSceneIndex <= scenes.count else { return }
        let oldSceneIndex = clip.sceneIndex ?? selectedSceneIndex
        if oldSceneIndex == targetSceneIndex { return }

        let targetRange = sceneTimeRange(index: targetSceneIndex - 1)
        // 移動先シーンの既存ボイスクリップ一覧
        let targetVoices = voiceClips(for: targetSceneIndex).filter { $0.id != clip.id }
        let newStartTime: Double
        let newRelativeTime: Double
        if let lastVoice = targetVoices.last {
            newStartTime = lastVoice.startTime + lastVoice.duration + 0.2
            newRelativeTime = max(0.0, newStartTime - targetRange.start)
        } else {
            newStartTime = targetRange.start
            newRelativeTime = 0.0
        }

        appState.soundClips[idx].sceneIndex = targetSceneIndex
        appState.soundClips[idx].startTime = newStartTime
        appState.soundClips[idx].sceneRelativeStartTime = newRelativeTime

        // シーン時間の自動調整と同期
        appState.syncSceneAndClipTimings(autoFitDuration: true)
        selectedSceneIndex = targetSceneIndex
        appState.saveUndoSnapshot()
        appState.log("音声スライド移動: 『\(clip.name)』をスライド \(targetSceneIndex) へ移動しました")
    }

    /// 音声ファイルを直接選択してスライドに割り当て
    private func selectAudioFileForClip(_ clip: SoundClip) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.wav, .mp3, .audio]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canCreateDirectories = false
        panel.message = "スライド \(clip.sceneIndex ?? selectedSceneIndex) のセリフ「\(clip.name)」に割り当てる音声ファイルを選択してください"

        if panel.runModal() == .OK, let url = panel.url {
            guard let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) else { return }
            let asset = AVURLAsset(url: url)
            let seconds = CMTimeGetSeconds(asset.duration)
            let duration = (seconds.isFinite && seconds > 0.05) ? seconds : 2.5

            appState.soundClips[idx].audioFilePath = url.path
            appState.soundClips[idx].duration = duration
            appState.soundClips[idx].waveformPoints = generateRandomWaveform(count: 24)

            // ムービーシーンにも即時反映
            let sIdx = clip.sceneIndex ?? selectedSceneIndex
            if sIdx >= 1 && sIdx <= appState.movieScenes.count {
                let scIdx = sIdx - 1
                let vClips = voiceClips(for: sIdx)
                if let firstV = vClips.first, firstV.id == clip.id {
                    appState.movieScenes[scIdx].voiceAudioPath = url.path
                    appState.movieScenes[scIdx].voiceDuration = duration
                } else if vClips.count >= 2 && vClips[1].id == clip.id {
                    appState.movieScenes[scIdx].voice2AudioPath = url.path
                    appState.movieScenes[scIdx].voice2Duration = duration
                }
            }

            appState.syncSceneAndClipTimings(autoFitDuration: true)
            appState.saveUndoSnapshot()
            appState.log("音声ファイル指定: 『\(url.lastPathComponent)』をスライド \(sIdx) に設定しました")
        }
    }

    // 現在選択中のシーンに新規音声クリップを追加
    private func addVoiceClipToCurrentScene() {
        let sRange = sceneTimeRange(index: max(0, selectedSceneIndex - 1))
        let scenes = activeSceneList()
        let activeScene = (selectedSceneIndex >= 1 && selectedSceneIndex <= scenes.count) ? scenes[selectedSceneIndex - 1] : nil
        let sceneTelop = activeScene?.telop ?? ""
        let cleanedTelop = SlideItem.cleanDialogueText(from: sceneTelop)
        let sampleText = cleanedTelop.isEmpty ? "シーン\(selectedSceneIndex)のセリフです。" : cleanedTelop

        let sceneChar = activeScene?.characterName
        let effectiveChar = (sceneChar != nil && !sceneChar!.isEmpty && sceneChar != "ナレーション") ? sceneChar! : targetCharacter

        let voiceTrack = appState.ensureVoiceTrack(for: effectiveChar)
        let trackId = voiceTrack.id
        let clipColor = voiceTrack.colorHex

        let preset = aquesTalk.characterPreset(for: effectiveChar)
        let vType = preset.voice
        let effectiveSpeed = speechSpeed != 100 ? speechSpeed : preset.speed
        let effectivePitch = preset.pitch

        let newClip = SoundClip(
            name: "[\(effectiveChar)] \(sampleText)",
            type: "Voice",
            character: effectiveChar,
            text: sampleText,
            voiceSymbol: aquesTalk.convertToVoiceSymbol(text: sampleText),
            duration: max(2.0, Double(sampleText.count) * 0.22),
            volume: 1.0,
            speed: effectiveSpeed,
            startTime: sRange.start + 0.2,
            trackId: trackId,
            pan: 0.0,
            colorHex: clipColor,
            waveformPoints: generateRandomWaveform(count: 20),
            sceneIndex: selectedSceneIndex,
            voiceType: vType,
            pitch: effectivePitch
        )
        appState.soundClips.append(newClip)
        selectedClipId = newClip.id
        appState.syncSceneAndClipTimings(autoFitDuration: true)
        appState.log("シーン \(selectedSceneIndex) に新規音声『\(sampleText)』を追加しました (音程: \(effectivePitch)%)")
    }

    // 現在選択中のシーンに効果音を追加
    private func addSEToCurrentScene() {
        let sRange = sceneTimeRange(index: max(0, selectedSceneIndex - 1))
        let seClip = SoundClip(
            name: "SE: 決定音",
            type: "SE",
            duration: 0.8,
            volume: 0.85,
            startTime: sRange.start + 0.1,
            trackId: "track_se",
            colorHex: "#2ECC71",
            waveformPoints: [0.9, 0.7, 0.4, 0.2, 0.05],
            sceneIndex: selectedSceneIndex,
            sceneRelativeStartTime: 0.1
        )
        appState.soundClips.append(seClip)
        selectedClipId = seClip.id
        appState.syncClipsToMovieScenes(appState.soundClips)
        appState.log("シーン \(selectedSceneIndex) にSEを追加しました")
    }

    // MARK: - Helpers
    private func selectedClip() -> SoundClip? {
        guard let id = selectedClipId else { return nil }
        return appState.soundClips.first(where: { $0.id == id })
    }

    private func selectedTrack() -> AudioTrack? {
        return appState.audioTracks.first(where: { $0.id == selectedTrackId })
    }

    private func activeSceneList() -> [MovieScene] {
        if !appState.movieScenes.isEmpty {
            return appState.movieScenes
        }
        if !appState.slides.isEmpty {
            return appState.slides.map { s in
                MovieScene(
                    title: s.title.isEmpty ? "スライド #\(s.slideIndex)" : s.title,
                    duration: max(2.5, s.duration),
                    slideTitle: "スライド #\(s.slideIndex)",
                    backgroundName: s.backgroundName,
                    characterName: s.characterName,
                    telop: SlideItem.cleanDialogueText(from: s.telop)
                )
            }
        }
        return [
            MovieScene(title: "シーン 1: 霊夢と魔理沙の会話", duration: 15.0, slideTitle: "第1幕", backgroundName: "神社", characterName: "博麗霊夢", telop: "また異変の気配がするわね"),
            MovieScene(title: "シーン 2: 異変の兆候", duration: 12.0, slideTitle: "第2幕", backgroundName: "魔法の森", characterName: "霧雨魔理沙", telop: "よし、調査に出発だぜ！"),
            MovieScene(title: "シーン 3: 紅魔館前", duration: 18.0, slideTitle: "第3幕", backgroundName: "紅魔館", characterName: "十六夜咲夜", telop: "お嬢様がお待ちかねです")
        ]
    }

    private func currentActiveScene() -> MovieScene? {
        let scenes = activeSceneList()
        guard !scenes.isEmpty else { return nil }

        // 再生中(isPlaying == true)の場合はタイムライン再生ヘッド位置のシーンを追従
        if isPlaying {
            var acc: Double = 0.0
            for s in scenes {
                if currentTime >= acc && currentTime < (acc + s.duration) {
                    return s
                }
                acc += s.duration
            }
        }

        // 停止中は選択中のシーン(selectedSceneIndex)を優先表示
        if selectedSceneIndex >= 1 && selectedSceneIndex <= scenes.count {
            return scenes[selectedSceneIndex - 1]
        }
        return scenes.first
    }

    private func currentActiveSlide() -> SlideItem? {
        let scenes = activeSceneList()
        guard !scenes.isEmpty else { return nil }

        let targetIndex: Int
        if isPlaying {
            var acc: Double = 0.0
            var found = 1
            for (idx, s) in scenes.enumerated() {
                if currentTime >= acc && currentTime < (acc + s.duration) {
                    found = idx + 1
                    break
                }
                acc += s.duration
            }
            targetIndex = found
        } else {
            targetIndex = selectedSceneIndex
        }

        if targetIndex >= 1 && targetIndex <= appState.slides.count {
            return appState.slides[targetIndex - 1]
        }
        return appState.slides.first
    }

    private func sceneIndex(for scene: MovieScene) -> Int {
        let scenes = activeSceneList()
        if let idx = scenes.firstIndex(where: { $0.id == scene.id }) {
            return idx + 1
        }
        return selectedSceneIndex
    }

    private func resolveImage(path: String?, name: String?, subfolder: String?) -> NSImage? {
        let fm = FileManager.default

        if let directPath = path, !directPath.isEmpty, fm.fileExists(atPath: directPath) {
            return AppState.loadFreshImage(from: directPath)
        }

        guard let targetName = name, !targetName.isEmpty else { return nil }

        let cleanName = targetName.replacingOccurrences(of: ".png", with: "")
            .replacingOccurrences(of: ".jpg", with: "")
            .replacingOccurrences(of: ".jpeg", with: "")

        for cacheRoot in TohoStudioPaths.shared.allCacheBaseDirectories() {
            for sub in ["keynote_extracted", "keynote_slides"] {
                let dir = (cacheRoot as NSString).appendingPathComponent(sub)
                if fm.fileExists(atPath: dir), let enumerator = fm.enumerator(atPath: dir) {
                    for case let file as String in enumerator {
                        if file.contains(targetName) || file.contains(cleanName) {
                            let fullPath = (dir as NSString).appendingPathComponent(file)
                            if let img = NSImage(contentsOfFile: fullPath) {
                                return img
                            }
                        }
                    }
                }
            }
        }

        for repoBase in TohoStudioPaths.shared.allVideoAssetDirectories() {
            let searchFolder = subfolder != nil ? (repoBase as NSString).appendingPathComponent(subfolder!) : repoBase
            if fm.fileExists(atPath: searchFolder), let enumerator = fm.enumerator(atPath: searchFolder) {
                for case let file as String in enumerator {
                    if file.contains(targetName) || file.contains(cleanName) {
                        let fullPath = (searchFolder as NSString).appendingPathComponent(file)
                        if let img = NSImage(contentsOfFile: fullPath) {
                            return img
                        }
                    }
                }
            }
        }

        return nil
    }

    private func colorForType(_ type: String) -> Color {
        switch type {
        case "Movie": return Color(hex: "#3897F0")
        case "Voice": return Color(hex: "#E74C3C")
        case "SE": return Color(hex: "#2ECC71")
        case "BGM": return Color(hex: "#9B59B6")
        default: return .cyan
        }
    }

    private func addVoiceClipToTimeline() {
        let cleanedSpeech = SlideItem.cleanDialogueText(from: inputSpeechText)
        let targetSpeech = cleanedSpeech.isEmpty ? inputSpeechText : cleanedSpeech

        let duo = aquesTalk.duoSpeakers(from: targetCharacter)
        let speakers = duo.isDuo ? [duo.speaker1, duo.speaker2] : [targetCharacter]

        let audioDir = URL(fileURLWithPath: TohoStudioPaths.shared.generatedAudioDir)
        try? FileManager.default.createDirectory(at: audioDir, withIntermediateDirectories: true)

        var lastAddedClipId: UUID? = nil

        for spk in speakers {
            // トラック検索または自動追加
            let voiceTrack = appState.ensureVoiceTrack(for: spk)
            let trackId = voiceTrack.id
            let clipColor = voiceTrack.colorHex

            let preset = aquesTalk.characterPreset(for: spk)
            let vType = preset.voice
            let effectivePitch = preset.pitch

            let wavData = aquesTalk.synthesizeToWavData(
                text: targetSpeech,
                speed: speechSpeed != 100 ? speechSpeed : preset.speed,
                voice: vType,
                pitch: effectivePitch,
                quality: selectedQuality,
                effect: selectedEffect
            )

            var audioFilePath: String? = nil
            let duration: Double
            let waveform: [Float]

            if let data = wavData, data.count > 44 {
                let safeChar = spk.replacingOccurrences(of: "/", with: "_")
                let suffix = String(UUID().uuidString.prefix(6))
                let fileName = String(format: "Slide_%03d_%@_%@.wav", selectedSceneIndex, safeChar, suffix)
                let fileURL = audioDir.appendingPathComponent(fileName)
                if (try? data.write(to: fileURL)) != nil {
                    audioFilePath = fileURL.path
                }

                let sampleRate = Double(data.withUnsafeBytes { $0.load(fromByteOffset: 24, as: UInt32.self) })
                let channels = Double(data.withUnsafeBytes { $0.load(fromByteOffset: 22, as: UInt16.self) })
                let bitsPerSample = Double(data.withUnsafeBytes { $0.load(fromByteOffset: 34, as: UInt16.self) })

                if sampleRate > 0 && channels > 0 && bitsPerSample > 0 {
                    let bytesPerSec = sampleRate * channels * (bitsPerSample / 8.0)
                    let pcmBytes = Double(data.count - 44)
                    duration = Swift.max(0.8, pcmBytes / bytesPerSec)
                } else {
                    duration = Swift.max(1.2, Double(data.count - 44) / 88200.0)
                }
                waveform = generateRandomWaveform(count: 24)
            } else {
                duration = Swift.max(2.0, Double(targetSpeech.count) * 0.25)
                waveform = generateRandomWaveform(count: 20)
            }

            // 同一トラックかつほぼ同一時刻（0.1秒以内）の重複ボイスがあれば除去して二重発話を防止
            appState.soundClips.removeAll(where: {
                $0.trackId == trackId && abs($0.startTime - currentTime) < 0.1
            })

            let newClip = SoundClip(
                name: "\(spk): \(targetSpeech)",
                type: "Voice",
                character: spk,
                text: targetSpeech,
                voiceSymbol: aquesTalk.convertToVoiceSymbol(text: targetSpeech),
                duration: duration,
                volume: 1.0,
                speed: speechSpeed,
                startTime: currentTime,
                trackId: trackId,
                colorHex: clipColor,
                waveformPoints: waveform,
                sceneIndex: selectedSceneIndex,
                audioFilePath: audioFilePath,
                voiceType: vType,
                pitch: effectivePitch
            )
            appState.soundClips.append(newClip)
            lastAddedClipId = newClip.id
        }

        if let lId = lastAddedClipId {
            selectedClipId = lId
        }
        appState.syncSceneAndClipTimings(autoFitDuration: true)
        let effStr = selectedEffect == .echo ? " (エコー付加)" : ""
        let qualStr = selectedQuality.isEnabled ? " (高音質44.1kHz)" : " (原音8kHz)"
        let duoStr = duo.isDuo ? " (2人同時発話: \(duo.speaker1) & \(duo.speaker2))" : ""
        appState.log("タイムライン \(String(format: "%.1fs", currentTime)) にボイス波形クリップを配置しました\(qualStr)\(effStr)\(duoStr)")
    }

    private func ensureDefaultTracksAndClips() {
        if appState.audioTracks.isEmpty {
            appState.audioTracks = [
                AudioTrack(id: "track_movie", name: "video", type: "movie", icon: "film.fill", colorHex: "#3897F0", volume: 0.85, pan: 0.0),
                AudioTrack(id: "track_voice_main", name: "メイン (メイン話者)", type: "voice", icon: "person.wave.2.fill", colorHex: "#3498DB", volume: 1.0, pan: 0.0, characterName: "メイン"),
                AudioTrack(id: "track_voice_reimu", name: "博麗霊夢 (Voice)", type: "voice", icon: "waveform", colorHex: "#E74C3C", volume: 1.0, pan: -0.2, characterName: "博麗霊夢"),
                AudioTrack(id: "track_voice_marisa", name: "霧雨魔理沙 (Voice)", type: "voice", icon: "waveform", colorHex: "#F1C40F", volume: 0.95, pan: 0.2, characterName: "霧雨魔理沙"),
                AudioTrack(id: "track_se", name: "SE (効果音)", type: "se", icon: "bolt.fill", colorHex: "#2ECC71", volume: 0.8, pan: 0.0),
                AudioTrack(id: "track_bgm", name: "BGM (背景音楽)", type: "bgm", icon: "music.note", colorHex: "#9B59B6", volume: 0.65, pan: 0.0)
            ]
        }
        appState.normalizeAndConsolidateAudioTracksAndClips()
        ensureTracksForExistingClips()
    }

    /// クリップ内に存在するすべてのトラックをスキャンし、未登録のトラックがあれば自動追加して復元
    private func ensureTracksForExistingClips() {
        var existingTrackIds = Set(appState.audioTracks.map { $0.id })

        if !existingTrackIds.contains("track_movie") {
            appState.audioTracks.insert(AudioTrack(id: "track_movie", name: "video", type: "movie", icon: "film.fill", colorHex: "#3897F0", volume: 0.85, pan: 0.0), at: 0)
            existingTrackIds.insert("track_movie")
        }
        if !existingTrackIds.contains("track_se") {
            appState.audioTracks.append(AudioTrack(id: "track_se", name: "SE (効果音)", type: "se", icon: "bolt.fill", colorHex: "#2ECC71", volume: 0.8, pan: 0.0))
            existingTrackIds.insert("track_se")
        }
        if !existingTrackIds.contains("track_bgm") {
            appState.audioTracks.append(AudioTrack(id: "track_bgm", name: "BGM (背景音楽)", type: "bgm", icon: "music.note", colorHex: "#9B59B6", volume: 0.65, pan: 0.0))
            existingTrackIds.insert("track_bgm")
        }

        for clip in appState.soundClips {
            guard let tid = clip.trackId, !tid.isEmpty, !existingTrackIds.contains(tid) else { continue }
            let charName = clip.character ?? clip.name
            let color = clip.colorHex ?? (charName.contains("霊夢") ? "#E74C3C" : (charName.contains("魔理沙") ? "#F1C40F" : "#00CEC9"))
            let icon = (clip.type == "SE") ? "bolt.fill" : ((clip.type == "BGM") ? "music.note" : "waveform")
            let typeName = clip.type.lowercased()
            let trackName = charName.isEmpty ? "トラック (\(clip.type))" : "\(charName) (\(clip.type))"

            let newTrack = AudioTrack(
                id: tid,
                name: trackName,
                type: typeName,
                icon: icon,
                colorHex: color,
                volume: clip.volume > 0 ? clip.volume : 1.0,
                pan: clip.pan,
                characterName: clip.character
            )

            if let seIdx = appState.audioTracks.firstIndex(where: { $0.id == "track_se" || $0.type == "se" }) {
                appState.audioTracks.insert(newTrack, at: seIdx)
            } else {
                appState.audioTracks.append(newTrack)
            }
            existingTrackIds.insert(tid)
        }
    }

    private func sampleWaveform(for name: String) -> [Float] {
        return [0.2, 0.4, 0.7, 0.9, 0.75, 0.5, 0.8, 0.95, 0.6, 0.3, 0.7, 0.85, 0.5, 0.2]
    }

    private func generateRandomWaveform(count: Int) -> [Float] {
        return (0..<count).map { _ in Float.random(in: 0.15...0.95) }
    }

    // MARK: - Export Dialog
    private var exportAudioDialog: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Header
            HStack(spacing: 10) {
                Image(systemName: "square.and.arrow.up.circle.fill")
                    .font(.system(size: 26))
                    .foregroundColor(.cyan)
                VStack(alignment: .leading, spacing: 2) {
                    Text("サウンドメーカー 音声書き出し (Export Audio)")
                        .font(.headline)
                        .foregroundColor(.white)
                    Text("タイムラインの音声トラック・クリップを高品質オーディオまたはDAWセッション形式でエクスポートします。")
                        .font(.caption2)
                        .foregroundColor(Color(white: 0.7))
                }
                Spacer()
            }
            .padding(.bottom, 2)

            // Timeline Summary Status Box
            HStack(spacing: 12) {
                summaryBadge(
                    icon: "waveform",
                    title: "総クリップ数",
                    value: "\(appState.soundClips.count) 個",
                    color: .cyan
                )
                summaryBadge(
                    icon: "slider.horizontal.3",
                    title: "アクティブトラック",
                    value: "\(appState.audioTracks.count) トラック",
                    color: .green
                )
                summaryBadge(
                    icon: "clock.fill",
                    title: "タイムライン長",
                    value: formatExportDuration(totalTimelineDuration),
                    color: .purple
                )
            }
            .padding(10)
            .background(Color.white.opacity(0.04))
            .cornerRadius(8)
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.08), lineWidth: 1))

            // Export Format & Scope Options
            GroupBox(label: Label("出力フォーマット設定", systemImage: "gearshape.fill").foregroundColor(.white).font(.caption)) {
                VStack(alignment: .leading, spacing: 12) {
                    // Format Picker
                    HStack {
                        Text("書き出し形式:")
                            .font(.caption)
                            .foregroundColor(Color(white: 0.8))
                            .frame(width: 120, alignment: .leading)
                        Picker("", selection: $audioExportFormat) {
                            Text("WAV (非圧縮・最高音質)").tag("WAV (非圧縮・最高音質)")
                            Text("MP3 (192kbps - 軽量)").tag("MP3 (192kbps - 軽量)")
                            Text("M4A (AAC - Mac標準)").tag("M4A (AAC - Mac標準)")
                            Text("AIFF (リニアPCM)").tag("AIFF (リニアPCM)")
                            Text("LOGICX (Logic Proプロジェクト)").tag("LOGICX (Logic Proプロジェクト)")
                            Text("SESX (Auditionセッション)").tag("SESX (Auditionセッション)")
                            Text("ZIP (全トラック・ステム一括アーカイブ)").tag("ZIP (全トラック・ステム一括アーカイブ)")
                        }
                        .pickerStyle(.menu)
                    }

                    // Scope Picker
                    HStack {
                        Text("書き出し範囲:")
                            .font(.caption)
                            .foregroundColor(Color(white: 0.8))
                            .frame(width: 120, alignment: .leading)
                        Picker("", selection: $audioExportScope) {
                            ForEach(SoundMakerExporter.ExportScope.allCases) { scope in
                                Text(scope.rawValue).tag(scope)
                            }
                        }
                        .pickerStyle(.menu)
                        .disabled(audioExportFormat.contains("LOGICX") || audioExportFormat.contains("SESX") || audioExportFormat.contains("ZIP"))
                    }

                    // Format-specific settings
                    if audioExportFormat.contains("WAV") || audioExportFormat.contains("AIFF") {
                        HStack {
                            Text("サンプリングレート:")
                                .font(.caption)
                                .foregroundColor(Color(white: 0.8))
                                .frame(width: 120, alignment: .leading)
                            Picker("", selection: $audioExportSampleRate) {
                                Text("44.1 kHz (CD音質・標準)").tag(44100)
                                Text("48.0 kHz (映像・放送標準)").tag(48000)
                            }
                            .pickerStyle(.menu)
                        }

                        HStack {
                            Text("ビット深度:")
                                .font(.caption)
                                .foregroundColor(Color(white: 0.8))
                                .frame(width: 120, alignment: .leading)
                            Picker("", selection: $audioExportBitDepth) {
                                Text("16-bit PCM (標準)").tag(16)
                                Text("24-bit PCM (スタジオ高音質)").tag(24)
                            }
                            .pickerStyle(.menu)
                        }
                    }

                    if audioExportFormat.contains("MP3") || audioExportFormat.contains("M4A") {
                        HStack {
                            Text("音声ビットレート:")
                                .font(.caption)
                                .foregroundColor(Color(white: 0.8))
                                .frame(width: 120, alignment: .leading)
                            Picker("", selection: $audioExportBitrate) {
                                Text("320 kbps (最高音質)").tag("320k")
                                Text("192 kbps (標準・推奨)").tag("192k")
                                Text("128 kbps (軽量・Web用)").tag("128k")
                            }
                            .pickerStyle(.menu)
                        }
                    }

                    // Normalization
                    Toggle("トゥルーピーク・ノーマライズ (-0.45 dBFS 音割れ防止 & 音圧最適化)", isOn: $audioExportNormalize)
                        .font(.caption)
                        .foregroundColor(Color(white: 0.9))
                }
                .padding(8)
            }

            // Progress Bar & Status (when exporting)
            if isExportingAudio {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(audioExportStatusText.isEmpty ? "書き出し処理中..." : audioExportStatusText)
                            .font(.caption)
                            .foregroundColor(.cyan)
                        Spacer()
                        Text("\(Int(audioExportProgress * 100))%")
                            .font(.caption)
                            .bold()
                            .foregroundColor(.white)
                    }
                    ProgressView(value: audioExportProgress, total: 1.0)
                        .progressViewStyle(.linear)
                }
                .padding(10)
                .background(Color.black.opacity(0.3))
                .cornerRadius(6)
            }

            // Footer
            HStack {
                if isExportingAudio {
                    Button("中止") {
                        SoundMakerExporter.cancelExport()
                    }
                    .foregroundColor(.red)
                } else {
                    Button("キャンセル") {
                        showExportAudioSheet = false
                    }
                    .foregroundColor(Color(white: 0.8))
                }

                Spacer()

                Button("素材スタジオへ書き出し開始") {
                    startAudioExportProcess()
                }
                .buttonStyle(.borderedProminent)
                .disabled(isExportingAudio || appState.soundClips.isEmpty)
            }
        }
        .padding(24)
        .frame(width: 520)
        .background(DAWTheme.windowBackground)
        .foregroundColor(.white)
    }

    private func formatExportDuration(_ seconds: Double) -> String {
        let mins = Int(seconds) / 60
        let secs = Int(seconds) % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    private func summaryBadge(icon: String, title: String, value: String, color: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundColor(color)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 9))
                    .foregroundColor(.secondary)
                Text(value)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func startAudioExportProcess() {
        let fmt = audioExportFormat.uppercased()
        let ext: String = {
            if fmt.contains("WAV") { return "wav" }
            if fmt.contains("MP3") { return "mp3" }
            if fmt.contains("M4A") { return "m4a" }
            if fmt.contains("AIFF") { return "aiff" }
            if fmt.contains("LOGICX") { return "logicx" }
            if fmt.contains("SESX") { return "sesx" }
            if fmt.contains("ZIP") || audioExportScope == .trackStems || audioExportScope == .individualClips { return "zip" }
            return "wav"
        }()

        let cleanBase = SlideRecognitionService.cleanProjectBaseName(from: appState.currentProjectName)
        let defaultBase = cleanBase.isEmpty ? "新規サウンド" : cleanBase
        let targetURL = StorageManager.shared.uniqueExportFileURL(
            module: .soundMaker,
            baseName: "\(defaultBase)_audio",
            ext: ext
        )

        let options = SoundMakerExporter.ExportOptions(
            format: audioExportFormat,
            scope: audioExportScope,
            sampleRate: audioExportSampleRate,
            bitDepth: audioExportBitDepth,
            audioBitrate: audioExportBitrate,
            normalize: audioExportNormalize,
            includeEffects: true
        )

        isExportingAudio = true
        audioExportProgress = 0.0
        audioExportStatusText = "書き出しの準備中..."

        Task {
            do {
                // 最新の音声ファイルパスを自動検証・修復
                let clipsToExport = self.appState.resolveAndRepairAudioPaths(for: self.appState.soundClips)
                let tracksToExport = self.appState.audioTracks
                let scenesToExport = self.appState.movieScenes

                try await SoundMakerExporter.export(
                    clips: clipsToExport,
                    tracks: tracksToExport,
                    scenes: scenesToExport,
                    outputURL: targetURL,
                    options: options
                ) { progress, status in
                    self.audioExportProgress = progress
                    self.audioExportStatusText = status
                }

                await MainActor.run {
                    self.isExportingAudio = false
                    self.showExportAudioSheet = false
                    self.appState.log("音声書き出し完了（素材スタジオ保存）: \(targetURL.lastPathComponent) (\(self.audioExportFormat))")
                    self.appState.addHistory("ファイル: 音声書き出し完了 (\(targetURL.lastPathComponent))")
                    StorageManager.shared.syncExportedWork(localURL: targetURL, module: .soundMaker)
                    V3StudioCoordinator.shared.showToast("素材スタジオ（AppsExport/SoundMaker）へ保存しました: \(targetURL.lastPathComponent)")
                }
            } catch {
                await MainActor.run {
                    self.isExportingAudio = false
                    if case SoundMakerExporter.ExportError.cancelled = error {
                        self.appState.log("音声書き出しがキャンセルされました", level: "WARN")
                    } else {
                        self.exportAudioErrorMessage = error.localizedDescription
                        self.showExportAudioErrorAlert = true
                        self.appState.log("音声書き出し失敗: \(error.localizedDescription)", level: "ERROR")
                    }
                }
            }
        }
    }
}

// MARK: - Waveform Display Shape (上下対称のリアルなオーディオ波形)
public struct WaveformDisplayShape: Shape {
    public var points: [Float]

    public func path(in rect: CGRect) -> Path {
        var path = Path()
        guard !points.isEmpty else { return path }

        let midY = rect.midY
        let stepX = rect.width / CGFloat(max(1, points.count))

        // Upper Waveform Curve
        path.move(to: CGPoint(x: 0, y: midY))
        for (i, p) in points.enumerated() {
            let x = CGFloat(i) * stepX + (stepX * 0.5)
            let amp = CGFloat(p) * (rect.height * 0.45)
            let y = midY - amp
            path.addLine(to: CGPoint(x: x, y: y))
        }
        path.addLine(to: CGPoint(x: rect.width, y: midY))

        // Lower Waveform Curve (Symmetric)
        for (i, p) in points.enumerated().reversed() {
            let x = CGFloat(i) * stepX + (stepX * 0.5)
            let amp = CGFloat(p) * (rect.height * 0.45)
            let y = midY + amp
            path.addLine(to: CGPoint(x: x, y: y))
        }
        path.closeSubpath()

        return path
    }
}

// MARK: - Extension SoundMakerView: Character Trigger & Sheets
extension SoundMakerView {
    // MARK: - セリフ文字連動 FI / FO メニューコンテンツ
    @ViewBuilder
    func charTriggerMenuSection(clip: SoundClip, isStart: Bool) -> some View {
        let dialogueCtx = VoiceTextTimingService.resolveDialogueContext(
            clip: clip,
            clips: appState.soundClips,
            scenes: activeSceneList()
        )

        Divider()

        if let ctx = dialogueCtx, !ctx.timings.isEmpty {
            Menu(isStart ? "🔤 セリフの文字から再生開始 (1文字単位)" : "🔤 セリフの文字でフェードアウト") {
                let previewText = ctx.text.prefix(20) + (ctx.text.count > 20 ? "..." : "")
                Text("台詞: 『\(previewText)』 (\(ctx.character))")

                Divider()

                ForEach(ctx.timings.prefix(50)) { item in
                    let isCurrent = isStart ? (clip.startCharIndex == item.index) : (clip.fadeOutCharIndex == item.index)
                    Button(action: {
                        if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                            if isStart {
                                appState.soundClips[idx].applyCharacterStart(charIndex: item.index, context: ctx)
                                appState.log("\(clip.type)『\(clip.name)』をセリフ文字「\(item.character)」(\(String(format: "%.2f", item.startSeconds))s)から再生開始するように設定しました")
                            } else {
                                appState.soundClips[idx].applyCharacterFadeOut(charIndex: item.index, context: ctx)
                                appState.log("\(clip.type)『\(clip.name)』をセリフ文字「\(item.character)」(\(String(format: "%.2f", item.startSeconds))s)でフェードアウトするように設定しました")
                            }
                            appState.objectWillChange.send()
                        }
                    }) {
                        HStack {
                            Text("『\(item.character)』  (\(String(format: "%.2f", item.startSeconds))秒)")
                            if isCurrent {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }

            Button(action: {
                selectedClipForCharFade = clip
            }) {
                HStack {
                    Image(systemName: "text.cursor")
                    Text("🔤 セリフ文字セレクターを開く (詳細・連動試聴)...")
                }
            }

            if isStart && clip.startCharIndex != nil {
                Button(role: .destructive, action: {
                    if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                        appState.soundClips[idx].clearCharacterStart()
                        appState.log("\(clip.type)『\(clip.name)』の文字連動開始を解除しました")
                        appState.objectWillChange.send()
                    }
                }) {
                    Text("❌ セリフ文字連動開始を解除")
                }
            } else if !isStart && clip.fadeOutCharIndex != nil {
                Button(role: .destructive, action: {
                    if let idx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                        appState.soundClips[idx].clearCharacterFadeOut()
                        appState.log("\(clip.type)『\(clip.name)』の文字連動フェードアウトを解除しました")
                        appState.objectWillChange.send()
                    }
                }) {
                    Text("❌ セリフ文字連動フェードアウトを解除")
                }
            }
        } else {
            Button(action: {
                selectedClipForCharFade = clip
            }) {
                HStack {
                    Image(systemName: "text.cursor")
                    Text("🔤 セリフ文字セレクターを開く...")
                }
            }
        }
    }

    // MARK: - セリフ文字フェードセレクター用モーダルシート
    @ViewBuilder
    func charFadeSelectorSheet(for clip: SoundClip) -> some View {
        let matchedVoice = appState.soundClips.first(where: {
            if let vId = clip.voiceTriggerClipId {
                return $0.id == vId
            }
            let targetScene = clip.spanStartSceneIndex ?? clip.sceneIndex ?? selectedSceneIndex
            return $0.type == "Voice" && $0.sceneIndex == targetScene
        })

        VStack(spacing: 0) {
            // Sheet Header
            HStack {
                HStack(spacing: 8) {
                    Image(systemName: "waveform.badge.magnifyingglass")
                        .foregroundColor(.cyan)
                        .font(.title3)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("セリフ文字連動 再生開始 & フェード設定")
                            .font(.headline)
                            .foregroundColor(.white)
                        Text("対象クリップ: \(clip.name) (\(clip.type))")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                Spacer()
                Button("閉じる") {
                    selectedClipForCharFade = nil
                }
                .buttonStyle(.borderedProminent)
                .tint(.cyan)
            }
            .padding()
            .background(Color(red: 0.14, green: 0.15, blue: 0.17))

            Divider().background(DAWTheme.trackBorder)

            ScrollView {
                VStack(spacing: 16) {
                    if let clipIdx = appState.soundClips.firstIndex(where: { $0.id == clip.id }) {
                        VoiceCharFadeSelectorView(
                            clip: $appState.soundClips[clipIdx],
                            voiceClip: matchedVoice,
                            onUpdated: {
                                appState.objectWillChange.send()
                            }
                        )
                        .padding()
                    } else {
                        Text("クリップが見つかりません")
                            .foregroundColor(.secondary)
                            .padding()
                    }
                }
            }
            .background(DAWTheme.windowBackground)
        }
        .frame(minWidth: 720, minHeight: 480)
    }
}

// MARK: - Transport Button Style
private struct TransportButtonStyle: ButtonStyle {
    var isActive: Bool = false
    var activeColor: Color = .cyan

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(width: 28, height: 26)
            .background(isActive ? activeColor.opacity(0.2) : Color.white.opacity(configuration.isPressed ? 0.15 : 0.08))
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(isActive ? activeColor : Color.white.opacity(0.12), lineWidth: 1)
            )
            .cornerRadius(4)
    }
}

// MARK: - Color Hex Extension
private extension Color {
    init(hex: String) {
        let scanner = Scanner(string: hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted))
        var int: UInt64 = 0
        scanner.scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}
