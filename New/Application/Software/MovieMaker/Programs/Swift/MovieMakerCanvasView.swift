import TohoCore
import SwiftUI
import AVFoundation

public struct MovieMakerView: View {
    @ObservedObject var appState = AppState.shared
    @State private var showHomeScreen: Bool = false
    @State private var isLoadingSpec: Bool = false
    @State private var specLoadingStatus: String = "スライドと音声ファイルを読み込み中…"
    @State private var selectedTrackIndex: Int = 0
    @State private var showExportSheet: Bool = false
    @State private var exportFormat: String = "MP4 (H.264)"
    @State private var autoFitDurationWithVoice: Bool = true
    @State private var showAssignAlert: Bool = false
    @State private var lastAssignSummary: String = ""
    @State private var isExporting: Bool = false
    @State private var exportProgress: Double = 0.0
    @State private var exportStatusText: String = ""
    @State private var exportErrorMessage: String? = nil
    @State private var showExportErrorAlert: Bool = false
    @State private var exportResolution: String = "1920x1080 (Full HD)"
    @State private var includeBurnedSubtitles: Bool = true
    @State private var exportSrtSubtitles: Bool = true
    @State private var copiedTarget: String? = nil

    private func copyToClipboard(_ text: String, targetKey: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        copiedTarget = targetKey
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            if copiedTarget == targetKey {
                copiedTarget = nil
            }
        }
    }

    private let embeddedLeftPanel: AnyView?
    private let embeddedRightPanel: AnyView?
    private let useEmbeddedTemplateLayout: Bool
    private let showNativeInspectorInRightSlot: Bool
    private let useSlide9SplitLayout: Bool

    public init(
        embeddedLeftPanel: AnyView? = nil,
        embeddedRightPanel: AnyView? = nil,
        useEmbeddedTemplateLayout: Bool = false,
        showNativeInspectorInRightSlot: Bool = false,
        useSlide9SplitLayout: Bool = false
    ) {
        self.embeddedLeftPanel = embeddedLeftPanel
        self.embeddedRightPanel = embeddedRightPanel
        self.useEmbeddedTemplateLayout = useEmbeddedTemplateLayout
        self.showNativeInspectorInRightSlot = showNativeInspectorInRightSlot
        self.useSlide9SplitLayout = useSlide9SplitLayout
    }

    public var body: some View {
        Group {
            if showHomeScreen {
                // 仕様書スライド 179: ホーム画面（左右にGoogle広告枠）
                MovieMakerSpecHomeView(
                    onStartEmpty: {
                        showHomeScreen = false
                    },
                    onImportSlideScenario: {
                        isLoadingSpec = true
                        specLoadingStatus = "スライド＆シナリオメーカーから読み込み中…"
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                            appState.importCurrentSlides(to: .movieMaker)
                            appState.resolveMovieScenesMedia()
                            isLoadingSpec = false
                            showHomeScreen = false
                        }
                    },
                    onImportYmmp: {
                        let panel = NSOpenPanel()
                        panel.allowsMultipleSelection = false
                        panel.canChooseFiles = true
                        panel.message = "ゆっくりムービーメーカー (ymmp) または動画プロジェクトを選択してください"
                        if panel.runModal() == .OK, let url = panel.url {
                            isLoadingSpec = true
                            specLoadingStatus = "プロジェクトを解析中…"
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                                appState.importSlideScenarioFile(from: url, targetModule: .movieMaker)
                                appState.resolveMovieScenesMedia()
                                isLoadingSpec = false
                                showHomeScreen = false
                            }
                        }
                    },
                    onLoadExisting: {
                        let panel = NSOpenPanel()
                        panel.allowsMultipleSelection = false
                        panel.canChooseFiles = true
                        panel.message = "既存の動画編集ファイル (.tsmm / .key) を選択してください"
                        if panel.runModal() == .OK, let url = panel.url {
                            isLoadingSpec = true
                            specLoadingStatus = "既存ファイルを展開中…"
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                                appState.currentProjectPath = url.path
                                let ext = url.pathExtension.lowercased()
                                if (ext == "tsmm" || ext == "tsvm"),
                                   let data = try? Data(contentsOf: url),
                                   let scenes = try? JSONDecoder().decode([MovieScene].self, from: data) {
                                    appState.movieScenes = scenes
                                    appState.totalDuration = scenes.reduce(0.0) { $0 + $1.duration }
                                    let cleanBase = SlideRecognitionService.cleanProjectBaseName(from: url.lastPathComponent)
                                    appState.currentProjectName = cleanBase.isEmpty ? url.deletingPathExtension().lastPathComponent : cleanBase
                                    appState.log("ムービーメーカープロジェクトを読み込みました: \(scenes.count)シーン")
                                } else {
                                    appState.importSlideScenarioFile(from: url, targetModule: .movieMaker)
                                }
                                appState.resolveMovieScenesMedia()
                                isLoadingSpec = false
                                showHomeScreen = false
                            }
                        }
                    }
                )
            } else if isLoadingSpec {
                // 仕様書スライド 180: 読込画面（左右にGoogle広告枠）
                SpecLoadingScreenWithAds(statusMessage: specLoadingStatus) {
                    isLoadingSpec = false
                    showHomeScreen = true
                }
            } else {
                // 仕様書スライド 181: 編集画面（原則方針スライド246準拠: 編集画面上には一切の広告を表示しない）
                editorContentView
            }
        }
    }

    private var editorContentView: some View {
        VStack(spacing: 0) {
            // Standalone legacy mode only: V3 embedded mode moves actions to MovieMakerV3View edit bar (no 4-bar stack)
            if !useEmbeddedTemplateLayout {
                movieMakerTopBar
                Divider()
            }

            // Main Editor Area (Preview + Panels + Resizable Timeline via VSplitView)
            if useEmbeddedTemplateLayout {
                VSplitView {
                    HSplitView {
                        // Left: Template Slot (freely resizable, non-hideable)
                        if let leftPanel = embeddedLeftPanel {
                            leftPanel
                                .frame(minWidth: 200, idealWidth: 280, maxWidth: .infinity)
                                .background(Color(NSColor.controlBackgroundColor).opacity(0.55))
                        }

                        // Center (or Right in 2-col mode): Preview Canvas
                        VStack(spacing: 8) {
                            previewCanvas
                        }
                        .frame(minWidth: 320, maxWidth: .infinity, minHeight: 180, maxHeight: .infinity)
                        .padding(appState.layoutMode == "プレビュー最大化" ? 6 : 10)

                        // Right: Optional Right Template Slot or Scene Inspector (freely resizable, non-hideable)
                        if showNativeInspectorInRightSlot {
                            sceneInspectorView
                                .frame(minWidth: 220, idealWidth: inspectorWidthForLayout, maxWidth: .infinity)
                                .background(Color(NSColor.controlBackgroundColor).opacity(0.5))
                        } else if let rightPanel = embeddedRightPanel {
                            rightPanel
                                .frame(minWidth: 200, idealWidth: 280, maxWidth: .infinity)
                                .background(Color(NSColor.controlBackgroundColor).opacity(0.55))
                        }
                    }
                    .frame(minHeight: 200, maxHeight: .infinity)

                    // Bottom Timeline Tracks (freely resizable, non-hideable)
                    timelineTrackView
                        .frame(minHeight: 120, idealHeight: timelineHeightForLayout, maxHeight: .infinity)
                        .background(Color(NSColor.windowBackgroundColor))
                }
            } else {
                VSplitView {
                    HSplitView {
                        // Left: Preview & Scene Info
                        VStack(spacing: 12) {
                            previewCanvas
                            playbackControlBar
                        }
                        .frame(minWidth: 360, maxWidth: .infinity)
                        .padding(appState.layoutMode == "プレビュー最大化" ? 6 : 12)

                        // Right: Inspector / Scene Properties (non-hideable, freely resizable)
                        sceneInspectorView
                            .frame(minWidth: 220, idealWidth: inspectorWidthForLayout, maxWidth: .infinity)
                            .background(Color(NSColor.controlBackgroundColor).opacity(0.5))
                    }
                    .frame(minHeight: 200, maxHeight: .infinity)

                    // Bottom Timeline Tracks
                    timelineTrackView
                        .frame(minHeight: 120, idealHeight: timelineHeightForLayout, maxHeight: .infinity)
                        .background(Color(NSColor.windowBackgroundColor))
                }
            }
        }
        .sheet(isPresented: $showExportSheet) {
            exportSheetView
        }
        .alert(isPresented: $showAssignAlert) {
            Alert(
                title: Text("音声の自動割り当て完了"),
                message: Text(lastAssignSummary),
                dismissButton: .default(Text("OK"))
            )
        }
        .alert(isPresented: $showExportErrorAlert) {
            Alert(
                title: Text("書き出しエラー"),
                message: Text(exportErrorMessage ?? "不明なエラーが発生しました。"),
                dismissButton: .default(Text("OK"))
            )
        }
        .onAppear {
            // サウンドメーカーのクリップとシーン時間のタイミング整合（セリフ音声長とシーン長の完全一致およびSE/BGM反映）
            appState.syncSceneAndClipTimings(autoFitDuration: autoFitDurationWithVoice)
            // サウンドメーカーのクリップ割り当て（BGM・SE・ボイス）の最新状態を同期
            appState.syncClipsToMovieScenes(appState.soundClips)
            // スライド情報からメディア（画像・動画）を自動解決
            appState.resolveMovieScenesMedia()
            // 縦長動画プロジェクトの場合は書き出し解像度の初期値を自動で1080x1920 (9:16) に設定
            if appState.isVerticalVideo() {
                exportResolution = "1080x1920 (縦長 9:16)"
            }
        }
    }

    private var timelineHeightForLayout: CGFloat {
        if appState.isVerticalVideo() && appState.layoutMode == "標準" {
            return 170
        }
        switch appState.layoutMode {
        case "タイムライン重視": return 340
        case "プレビュー最大化": return 120
        case "縦長動画 (9:16)": return 160
        case "正方形動画 (1:1)": return 180
        default: return 200
        }
    }

    private var inspectorWidthForLayout: CGFloat {
        switch appState.layoutMode {
        case "インスペクター重視": return 380
        case "プレビュー最大化": return 220
        case "タイムライン重視": return 240
        default: return 280
        }
    }

    private var canvasAspectRatio: CGFloat {
        return appState.effectiveAspectRatio(sceneIndex: appState.selectedSceneIndex)
    }

    // MARK: - Top Toolbar
    private var movieMakerTopBar: some View {
        HStack(spacing: 12) {
            Label("ムービーメーカー", systemImage: "film")
                .font(.headline)
            Text("(ベース: GoogleVids)")
                .font(.caption)
                .foregroundColor(.secondary)

            Button(action: { showHomeScreen = true }) {
                HStack(spacing: 4) {
                    Image(systemName: "house.fill")
                    Text("ホーム画面 (広告枠あり)")
                }
                .font(.caption)
            }
            .buttonStyle(.bordered)
            .help("仕様書スライド179のホーム画面（Google広告枠あり）を表示します")

            Spacer()

            // App Extensions Status
            HStack(spacing: 6) {
                extensionBadge(title: "FCP Pro機能", isUnlocked: appState.unlockedExtensions.contains("FCP非搭載機能"))
                extensionBadge(title: "Premiere Pro機能", isUnlocked: appState.unlockedExtensions.contains("PremierePro非搭載機能"))
                extensionBadge(title: "リモート独自機能", isUnlocked: appState.unlockedExtensions.contains("リモートサポート＆独自機能"))
            }

            Divider().frame(height: 18)

            // スライド＆シナリオメーカーからのインポートボタン
            Menu {
                Button("スライド＆シナリオファイルを選択 (.tspm / .key)...") {
                    let panel = NSOpenPanel()
                    panel.allowsMultipleSelection = false
                    panel.canChooseFiles = true
                    panel.canChooseDirectories = false
                    panel.message = "ムービーメーカーへインポートするスライド＆シナリオファイル (.tspm / .key) を選択してください"
                    if panel.runModal() == .OK, let url = panel.url {
                        appState.importSlideScenarioFile(from: url, targetModule: .movieMaker)
                        appState.resolveMovieScenesMedia()
                    }
                }
                if !appState.slides.isEmpty {
                    Button("現在のスライド＆シナリオ (\(appState.slides.count)枚) からタイムライン生成") {
                        appState.importCurrentSlides(to: .movieMaker)
                        appState.resolveMovieScenesMedia()
                    }
                }
            } label: {
                Label("スライド/シナリオをインポート", systemImage: "arrow.down.doc")
            }
            .menuStyle(.borderedButton)

            // サウンドメーカーからの音声読み込み・自動割り当てメニュー
            Menu {
                Button("サウンドメーカーファイルを選択 (.tssm)...") {
                    let panel = NSOpenPanel()
                    panel.allowsMultipleSelection = false
                    panel.canChooseFiles = true
                    panel.canChooseDirectories = false
                    panel.message = "音声を自動割り当てするサウンドメーカーファイル (.tssm) を選択してください"
                    if panel.runModal() == .OK, let url = panel.url {
                        let res = appState.assignAudioFromSoundMaker(url: url, autoFitDuration: autoFitDurationWithVoice)
                        lastAssignSummary = res.message
                        showAssignAlert = true
                    }
                }

                if !appState.soundClips.isEmpty {
                    Button("現在のサウンドメーカー音声 (\(appState.soundClips.count)件) を自動割り当て") {
                        let res = appState.assignAudioFromSoundMaker(url: nil, autoFitDuration: autoFitDurationWithVoice)
                        lastAssignSummary = res.message
                        showAssignAlert = true
                    }
                }

                Divider()

                Button("全シーンの表示秒数を割り当て音声に一括同期") {
                    appState.syncSceneAndClipTimings(autoFitDuration: true)
                }

                Button("スライド文字重複防止 (全スライドの字幕オーバーレイを一括OFF)") {
                    for i in 0..<appState.movieScenes.count {
                        let sc = appState.movieScenes[i]
                        let hasSlide = (sc.slideImagePath != nil && !sc.slideImagePath!.isEmpty) || (sc.videoPath != nil && !sc.videoPath!.isEmpty)
                        if hasSlide {
                            appState.movieScenes[i].showTelopOverlay = false
                        }
                    }
                }

                Divider()

                Toggle("音声長さに合わせてシーン秒数を自動調整", isOn: $autoFitDurationWithVoice)
            } label: {
                Label("サウンド音声を自動割り当て", systemImage: "waveform.badge.plus")
            }
            .menuStyle(.borderedButton)

            Button(action: { showExportSheet = true }) {
                Label("動画を書き出し", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color(NSColor.windowBackgroundColor))
    }

    // V3組み込み時のコンパクトアクションバー（圧縮拡張バッジを廃止し、縦潰れを防止）
    private var compactEmbeddedActionBar: some View {
        HStack(spacing: 10) {
            Menu {
                Button("スライド＆シナリオファイルを選択 (.tspm / .key)...") {
                    let panel = NSOpenPanel()
                    panel.allowsMultipleSelection = false
                    panel.canChooseFiles = true
                    panel.canChooseDirectories = false
                    panel.message = "ムービーメーカーへインポートするスライド＆シナリオファイル (.tspm / .key) を選択してください"
                    if panel.runModal() == .OK, let url = panel.url {
                        appState.importSlideScenarioFile(from: url, targetModule: .movieMaker)
                        appState.resolveMovieScenesMedia()
                    }
                }
                if !appState.slides.isEmpty {
                    Button("現在のスライド＆シナリオ (\(appState.slides.count)枚) からタイムライン生成") {
                        appState.importCurrentSlides(to: .movieMaker)
                        appState.resolveMovieScenesMedia()
                    }
                }
            } label: {
                Label("スライド読込", systemImage: "arrow.down.doc")
                    .fixedSize(horizontal: true, vertical: false)
            }
            .menuStyle(.borderedButton)
            .controlSize(.small)

            Menu {
                Button("サウンドメーカーファイルを選択 (.tssm)...") {
                    let panel = NSOpenPanel()
                    panel.allowsMultipleSelection = false
                    panel.canChooseFiles = true
                    panel.canChooseDirectories = false
                    panel.message = "音声を自動割り当てするサウンドメーカーファイル (.tssm) を選択してください"
                    if panel.runModal() == .OK, let url = panel.url {
                        let res = appState.assignAudioFromSoundMaker(url: url, autoFitDuration: autoFitDurationWithVoice)
                        lastAssignSummary = res.message
                        showAssignAlert = true
                    }
                }
                if !appState.soundClips.isEmpty {
                    Button("現在のサウンドメーカー音声 (\(appState.soundClips.count)件) を自動割り当て") {
                        let res = appState.assignAudioFromSoundMaker(url: nil, autoFitDuration: autoFitDurationWithVoice)
                        lastAssignSummary = res.message
                        showAssignAlert = true
                    }
                }
                Divider()
                Button("全シーンの表示秒数を割り当て音声に一括同期") {
                    appState.syncSceneAndClipTimings(autoFitDuration: true)
                }
                Toggle("音声長さに合わせてシーン秒数を自動調整", isOn: $autoFitDurationWithVoice)
            } label: {
                Label("音声自動割当", systemImage: "waveform.badge.plus")
                    .fixedSize(horizontal: true, vertical: false)
            }
            .menuStyle(.borderedButton)
            .controlSize(.small)

            Spacer()

            Button(action: { showExportSheet = true }) {
                Label("動画を書き出し", systemImage: "square.and.arrow.up")
                    .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(Color(NSColor.controlBackgroundColor).opacity(0.65))
    }

    private func extensionBadge(title: String, isUnlocked: Bool) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(isUnlocked ? Color.green : Color.secondary)
                .frame(width: 6, height: 6)
            Text(title)
                .font(.caption2)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .foregroundColor(isUnlocked ? .primary : .secondary)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(Color.secondary.opacity(0.1))
        .cornerRadius(4)
        .fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - Preview Canvas
    private var previewCanvas: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(white: 0.08))

            if !appState.movieScenes.isEmpty, appState.selectedSceneIndex < appState.movieScenes.count {
                let scene = appState.movieScenes[appState.selectedSceneIndex]
                let media = MovieSceneMediaResolver.resolve(scene: scene, index: appState.selectedSceneIndex, appState: appState)

                // 動画（Keynoteアニメーション記録）/ スライド画像 / レイヤー合成を、
                // スライドアニメーション・シーントランジション・再生ヘッドと同期して描画
                MovieAnimatedSceneCanvas(appState: appState, sceneIndex: appState.selectedSceneIndex, aspectRatio: canvasAspectRatio)
                    .cornerRadius(8)
                    .clipped()

                // オーバーレイ情報: シーン番号、情報バッジ
                VStack {
                    HStack {
                        HStack(spacing: 6) {
                            Text("SCENE #\(appState.selectedSceneIndex + 1)")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(Color.black.opacity(0.75))
                                .foregroundColor(.cyan)
                                .cornerRadius(4)

                            if media.videoPath != nil {
                                Label("動画プレビュー", systemImage: "video.fill")
                                    .font(.system(size: 10, weight: .medium))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 3)
                                    .background(Color.blue.opacity(0.85))
                                    .foregroundColor(.white)
                                    .cornerRadius(4)
                            } else if media.slideImage != nil {
                                Label("スライド高解像度", systemImage: "doc.richtext")
                                    .font(.system(size: 10, weight: .medium))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 3)
                                    .background(Color.green.opacity(0.85))
                                    .foregroundColor(.white)
                                    .cornerRadius(4)
                            }

                            if scene.hasSlideAnimation && media.videoPath == nil {
                                Label(scene.animationName ?? "アニメーション", systemImage: "sparkles")
                                    .font(.system(size: 10, weight: .medium))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 3)
                                    .background(Color.purple.opacity(0.85))
                                    .foregroundColor(.white)
                                    .cornerRadius(4)
                            }
                            if scene.hasTransitionEffect, let tn = scene.transitionName {
                                Label(tn, systemImage: "rectangle.2.swap")
                                    .font(.system(size: 10, weight: .medium))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 3)
                                    .background(Color.teal.opacity(0.85))
                                    .foregroundColor(.white)
                                    .cornerRadius(4)
                            }

                            if let vName = scene.voiceCharacter ?? (scene.voiceAudioPath != nil ? "ボイス割当済" : nil) {
                                Label("🎙️ \(vName)", systemImage: "waveform")
                                    .font(.system(size: 10, weight: .medium))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 3)
                                    .background(Color.orange.opacity(0.85))
                                    .foregroundColor(.white)
                                    .cornerRadius(4)
                            }
                        }
                        Spacer()

                        // 字幕表示切り替え & 解像度＆速度表示＆アスペクト比選択
                        HStack(spacing: 6) {
                            // 字幕オーバーレイ切り替えボタン
                            let hasSlideOrVideo = (scene.slideImagePath != nil && !scene.slideImagePath!.isEmpty) || (scene.videoPath != nil && !scene.videoPath!.isEmpty)
                            Button(action: {
                                let current = scene.shouldRenderTelopOverlay
                                appState.movieScenes[appState.selectedSceneIndex].showTelopOverlay = !current
                            }) {
                                HStack(spacing: 3) {
                                    Image(systemName: scene.shouldRenderTelopOverlay ? "captions.bubble.fill" : "captions.bubble")
                                    Text(scene.shouldRenderTelopOverlay ? "字幕:ON" : "字幕:OFF")
                                }
                                .font(.system(size: 10, weight: .bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(scene.shouldRenderTelopOverlay ? (hasSlideOrVideo ? Color.orange.opacity(0.85) : Color.cyan.opacity(0.85)) : Color.black.opacity(0.65))
                                .foregroundColor(scene.shouldRenderTelopOverlay ? .white : .white.opacity(0.7))
                                .cornerRadius(4)
                            }
                            .buttonStyle(.plain)
                            .help(hasSlideOrVideo ? "スライド画像に文字が含まれているためOFF推奨。クリックで切替" : "映像上の字幕テロップ表示切替")

                            HStack(spacing: 4) {
                                Text("\(String(format: "%.1f", appState.playbackSpeed))x")
                                    .font(.system(size: 10, design: .monospaced))
                                Text("|")
                                    .foregroundColor(.secondary)
                                Menu {
                                    Button("自動判別 (現在: \(appState.isVerticalVideo() ? "縦長 9:16" : "横長 16:9"))") {
                                        appState.videoAspectRatioPreset = "自動判別"
                                    }
                                    Divider()
                                    Button("16:9 (横長 1920x1080)") {
                                        appState.videoAspectRatioPreset = "16:9 (横長)"
                                    }
                                    Button("9:16 (縦長 1080x1920 Shorts/TikTok)") {
                                        appState.videoAspectRatioPreset = "9:16 (縦長・Shorts)"
                                    }
                                    Button("1:1 (正方形 1080x1080)") {
                                        appState.videoAspectRatioPreset = "1:1 (正方形)"
                                    }
                                } label: {
                                    HStack(spacing: 3) {
                                        Text(appState.currentResolutionText())
                                        if appState.isVerticalVideo() {
                                            Text("(9:16)")
                                                .foregroundColor(.cyan)
                                        }
                                        Image(systemName: "chevron.down")
                                            .font(.system(size: 7))
                                    }
                                    .font(.system(size: 10, design: .monospaced))
                                }
                                .menuStyle(.borderlessButton)
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Color.black.opacity(0.65))
                            .foregroundColor(.white.opacity(0.9))
                            .cornerRadius(4)

                            // 全画面再生ボタン
                            Button(action: { appState.enterMovieFullScreenPlayback(startPlaying: true) }) {
                                Image(systemName: "arrow.up.left.and.arrow.down.right")
                                    .font(.system(size: 11, weight: .bold))
                                    .padding(5)
                                    .background(Color.black.opacity(0.65))
                                    .foregroundColor(.white)
                                    .cornerRadius(4)
                            }
                            .buttonStyle(.plain)
                            .help("全画面で再生 (メニュー: 再生 > 全画面再生)")
                        }
                    }
                    .padding(10)

                    Spacer()

                    // クリーンなテロップ字幕 (YouTube / ゆっくり解説風)
                    // スライド画像や動画がある場合はスライド自体に文字が描画されているため、shouldRenderTelopOverlayが有効な場合のみ描画
                    let telopText = scene.displayTelop.isEmpty ? scene.telop : scene.displayTelop
                    let isVertical = appState.isVerticalVideo()
                    if !telopText.isEmpty && scene.shouldRenderTelopOverlay {
                        VStack(spacing: 4) {
                            if !scene.characterName.isEmpty {
                                HStack {
                                    Text(scene.characterName)
                                        .font(.system(size: isVertical ? 11 : 12, weight: .bold))
                                        .foregroundColor(.yellow)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 2)
                                        .background(Color.black.opacity(0.8))
                                        .cornerRadius(4)
                                    Spacer()
                                }
                                .padding(.horizontal, isVertical ? 10 : 16)
                            }

                            Text(telopText)
                                .font(.system(size: isVertical ? 13 : 15, weight: .bold))
                                .foregroundColor(.white)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, isVertical ? 10 : 16)
                                .padding(.vertical, isVertical ? 6 : 8)
                                .background(
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(Color.black.opacity(0.82))
                                        .shadow(color: .black.opacity(0.5), radius: 4, x: 0, y: 2)
                                )
                                .padding(.horizontal, isVertical ? 8 : 16)
                                .padding(.bottom, isVertical ? 10 : 16)
                        }
                    }
                }
            } else {
                // シーンが空の場合の初期ガイダンス画面
                VStack(spacing: 12) {
                    Image(systemName: "film")
                        .font(.system(size: 40))
                        .foregroundColor(.secondary)
                    Text("シーンが登録されていません")
                        .font(.headline)
                        .foregroundColor(.secondary)
                    Text("上部の「スライド/シナリオをインポート」または「サウンド音声を自動割り当て」を実行してください")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            // Debug Playback Overlay (cmd+p+shift+d)
            if appState.isDebugPlayback {
                VStack(alignment: .leading) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("【デバッグ再生モード】").bold().foregroundColor(.yellow)
                            Text("FPS: 60.0 | ビットレート: 14.8 Mbps | レンダラ: Metal")
                            Text("アクティブオブジェクト: 4 | レイヤー深度: 3")
                        }
                        .font(.system(size: 10, design: .monospaced))
                        .padding(6)
                        .background(Color.black.opacity(0.8))
                        .cornerRadius(4)
                        Spacer()
                    }
                    Spacer()
                }
                .padding(8)
            }

            // Material Info Overlay (cmd+p+特定キー)
            if let key = appState.activeMaterialInfoKey {
                VStack {
                    Spacer()
                    Text("素材情報表示 [\(key)]: キャラクター座標 (X: 120, Y: 450), 拡大率 1.0")
                        .font(.caption)
                        .padding(6)
                        .background(Color.blue.opacity(0.85))
                        .foregroundColor(.white)
                        .cornerRadius(6)
                        .padding(.bottom, 60)
                }
            }

            // Rate Overlay (cmd+p+r)
            if appState.showRateOverlay {
                VStack {
                    HStack {
                        Spacer()
                        Text("再生速度: \(String(format: "%.1f", appState.playbackSpeed))x")
                            .font(.caption)
                            .bold()
                            .padding(6)
                            .background(Color.purple.opacity(0.8))
                            .foregroundColor(.white)
                            .cornerRadius(6)
                    }
                    Spacer()
                }
                .padding(8)
            }
        }
        .id(appState.slideAssetsVersion)
        .aspectRatio(canvasAspectRatio, contentMode: .fit)
        .cornerRadius(8)
        .clipped()
        .shadow(color: Color.black.opacity(0.35), radius: 6, x: 0, y: 3)
    }

    // MARK: - Playback Control Bar
    private var playbackControlBar: some View {
        VStack(spacing: 8) {
            // Scrubber (ムービー全体の総尺 movieTotalDuration に完全連動)
            HStack(spacing: 10) {
                Text(formatTime(appState.currentTime))
                    .font(.caption)
                    .monospacedDigit()
                Slider(
                    value: Binding(
                        get: { min(appState.currentTime, appState.movieTotalDuration) },
                        set: { appState.seekMoviePlayback(to: $0) }
                    ),
                    in: 0...max(appState.movieTotalDuration, 0.1)
                )
                Text(formatTime(appState.movieTotalDuration))
                    .font(.caption)
                    .monospacedDigit()
            }

            // Buttons
            HStack(spacing: 16) {
                // Loop
                Button(action: { appState.isLooping.toggle() }) {
                    Image(systemName: appState.isLooping ? "repeat.1" : "repeat")
                        .foregroundColor(appState.isLooping ? .accentColor : .secondary)
                }
                .buttonStyle(.plain)
                .help(appState.isLooping ? "ループ再生ON" : "ループ再生OFF")

                // 最初から
                Button(action: { appState.seekMoviePlayback(to: 0.0) }) {
                    Image(systemName: "backward.end.fill")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .help("タイムラインの先頭へ")

                // Rewind 5s
                Button(action: { appState.seekMoviePlayback(to: max(appState.currentTime - 5.0, 0.0)) }) {
                    Image(systemName: "gobackward.5")
                }
                .buttonStyle(.plain)
                .help("5秒巻き戻し")

                // Play / Pause
                Button(action: { appState.toggleMoviePlayback() }) {
                    Image(systemName: appState.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 32))
                        .foregroundColor(.accentColor)
                }
                .buttonStyle(.plain)
                .help(appState.isPlaying ? "一時停止 (Space)" : "再生 (Space)")

                // Forward 5s
                Button(action: { appState.seekMoviePlayback(to: min(appState.currentTime + 5.0, appState.movieTotalDuration)) }) {
                    Image(systemName: "goforward.5")
                }
                .buttonStyle(.plain)
                .help("5秒早送り")

                // Speed Selector
                Menu {
                    Button("0.5x") { appState.playbackSpeed = 0.5 }
                    Button("1.0x (標準)") { appState.playbackSpeed = 1.0 }
                    Button("1.5x") { appState.playbackSpeed = 1.5 }
                    Button("2.0x") { appState.playbackSpeed = 2.0 }
                } label: {
                    Text("\(String(format: "%.1f", appState.playbackSpeed))x")
                        .font(.caption)
                }

                Spacer()

                // Volume
                HStack(spacing: 6) {
                    Image(systemName: appState.playbackVolume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.caption)
                    Slider(value: $appState.playbackVolume, in: 0...1.0)
                        .frame(width: 80)
                }

                // 全画面再生
                Button(action: { appState.enterMovieFullScreenPlayback(startPlaying: true) }) {
                    Label("全画面再生", systemImage: "arrow.up.left.and.arrow.down.right")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .help("ムービーを全画面で再生します（Esc で終了 / Space で再生・一時停止）")
            }
        }
        .padding(.horizontal, 8)
    }

    // MARK: - Scene Inspector
    private var sceneInspectorView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("選択されているシーン情報")
                    .font(.headline)

                if appState.selectedSceneIndex < appState.movieScenes.count {
                    let scene = appState.movieScenes[appState.selectedSceneIndex]
                    let thumbMedia = MovieSceneMediaResolver.resolve(scene: scene, index: appState.selectedSceneIndex, appState: appState)
                    VStack(alignment: .leading, spacing: 8) {
                        // シーンサムネイル
                        GroupBox("シーンサムネイル (#\(appState.selectedSceneIndex + 1))") {
                            ZStack {
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(Color.black.opacity(0.85))
                                if let img = thumbMedia.slideImage ?? thumbMedia.bgImage ?? thumbMedia.charImage {
                                    Image(nsImage: img)
                                        .resizable()
                                        .aspectRatio(contentMode: .fit)
                                        .cornerRadius(5)
                                } else {
                                    VStack(spacing: 4) {
                                        Image(systemName: "film").foregroundColor(.secondary)
                                        Text(scene.displayCleanTitle).font(.caption2).foregroundColor(.white).lineLimit(1)
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 110)
                            .clipped()
                        }

                        Text("シーンタイトル:").font(.caption).foregroundColor(.secondary)
                        TextField("タイトル", text: Binding(
                            get: { scene.title },
                            set: { appState.movieScenes[appState.selectedSceneIndex].title = $0 }
                        ))
                        .textFieldStyle(.roundedBorder)

                        Text("テロップ / セリフ:").font(.caption).foregroundColor(.secondary)
                        TextEditor(text: Binding(
                            get: { scene.displayTelop.isEmpty ? scene.telop : scene.displayTelop },
                            set: { appState.movieScenes[appState.selectedSceneIndex].telop = SlideItem.cleanDialogueText(from: $0) }
                        ))
                        .frame(height: 60)
                        .border(Color.secondary.opacity(0.2))

                        // 字幕オーバーレイ表示トグル
                        let hasSlideOrVideo = (scene.slideImagePath != nil && !scene.slideImagePath!.isEmpty) || (scene.videoPath != nil && !scene.videoPath!.isEmpty)
                        VStack(alignment: .leading, spacing: 3) {
                            Toggle("映像上にテロップ字幕を重ねる", isOn: Binding(
                                get: { scene.shouldRenderTelopOverlay },
                                set: { appState.movieScenes[appState.selectedSceneIndex].showTelopOverlay = $0 }
                            ))
                            .font(.caption)

                            if hasSlideOrVideo {
                                Text("※ スライド画像/動画自体に文字が含まれるため、重複防止のためOFFが推奨されます")
                                    .font(.system(size: 9.5))
                                    .foregroundColor(.orange)
                            }
                        }
                        .padding(.vertical, 2)

                        // 表示秒数コントロール & 音声同期
                        let voice1Dur = scene.voiceDuration ?? 0.0
                        let voice2Dur = scene.voice2Duration ?? 0.0
                        let isUnison = (scene.voice2StartTimeOffset ?? 0.0) == 0.0 && (scene.voiceCharacter == scene.voice2Character)
                        let targetVoiceDur: Double = isUnison ? max(voice1Dur, voice2Dur) : (voice1Dur + voice2Dur)
                        let hasVoice = targetVoiceDur > 0.05
                        let isDurationSynced = hasVoice && abs(scene.duration - targetVoiceDur) < 0.05

                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("表示秒数:")
                                    .font(.caption)
                                Spacer()
                                Text("\(String(format: "%.1f", scene.duration)) 秒")
                                    .font(.system(size: 13, weight: .bold, design: .monospaced))

                                // 微調整ボタン
                                HStack(spacing: 2) {
                                    Button("-0.1") {
                                        let newD = max(0.2, appState.movieScenes[appState.selectedSceneIndex].duration - 0.1)
                                        appState.movieScenes[appState.selectedSceneIndex].duration = newD
                                        appState.syncSceneAndClipTimings(autoFitDuration: false)
                                    }
                                    .buttonStyle(.bordered)
                                    .font(.system(size: 9))

                                    Button("+0.1") {
                                        let newD = appState.movieScenes[appState.selectedSceneIndex].duration + 0.1
                                        appState.movieScenes[appState.selectedSceneIndex].duration = newD
                                        appState.syncSceneAndClipTimings(autoFitDuration: false)
                                    }
                                    .buttonStyle(.bordered)
                                    .font(.system(size: 9))
                                }
                            }

                            if hasVoice {
                                if !isDurationSynced {
                                    HStack {
                                        Label("音声長 (\(String(format: "%.1f", targetVoiceDur))秒) と不一致", systemImage: "exclamationmark.triangle.fill")
                                            .font(.system(size: 10))
                                            .foregroundColor(.orange)
                                        Spacer()
                                        Button("音声長に合わせる") {
                                            appState.movieScenes[appState.selectedSceneIndex].duration = targetVoiceDur
                                            appState.syncSceneAndClipTimings(autoFitDuration: false)
                                        }
                                        .buttonStyle(.borderedProminent)
                                        .tint(.orange)
                                        .font(.system(size: 10, weight: .bold))
                                    }
                                } else {
                                    HStack {
                                        Label("音声実尺 (\(String(format: "%.1f", targetVoiceDur))秒) に完全一致", systemImage: "checkmark.circle.fill")
                                            .font(.system(size: 10))
                                            .foregroundColor(.green)
                                        Spacer()
                                    }
                                }
                            }
                        }
                        .padding(6)
                        .background(Color.secondary.opacity(0.06))
                        .cornerRadius(6)

                        Divider()

                        // MARK: - 割り当て音声セクション
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Label("割り当て音声", systemImage: "waveform")
                                    .font(.caption).bold()
                                Spacer()
                                Button("音声を選択...") {
                                    let panel = NSOpenPanel()
                                    panel.canChooseFiles = true
                                    panel.canChooseDirectories = false
                                    panel.message = "このシーンに割り当てる音声ファイル (.wav, .mp3, .aiff) を選択してください"
                                    if panel.runModal() == .OK, let url = panel.url {
                                        appState.movieScenes[appState.selectedSceneIndex].voiceAudioPath = url.path
                                        appState.movieScenes[appState.selectedSceneIndex].voiceCharacter = scene.characterName
                                    }
                                }
                                .font(.caption2)
                            }

                            if let vPath = scene.voiceAudioPath, FileManager.default.fileExists(atPath: vPath) {
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack {
                                        Image(systemName: "person.wave.2.fill")
                                            .foregroundColor(.orange)
                                        Text(scene.voiceCharacter ?? "話者1")
                                            .font(.caption).bold()
                                        Spacer()
                                        if let d = scene.voiceDuration {
                                            Text("\(String(format: "%.1f", d))秒")
                                                .font(.caption2).foregroundColor(.secondary)
                                        }
                                        // 試聴ボタン
                                        Button(action: {
                                            let clip = SoundClip(name: (vPath as NSString).lastPathComponent, type: "Voice", duration: scene.voiceDuration ?? scene.duration, audioFilePath: vPath)
                                            SoundMakerAudioManager.shared.togglePreview(clip: clip)
                                        }) {
                                            Image(systemName: SoundMakerAudioManager.shared.isPreviewPlaying && SoundMakerAudioManager.shared.currentlyPlayingClipId == nil ? "stop.circle.fill" : "play.circle.fill")
                                                .foregroundColor(.orange)
                                        }
                                        .buttonStyle(.plain)
                                        .help("話者1の音声を試聴")
                                    }
                                    Text((vPath as NSString).lastPathComponent)
                                        .font(.system(size: 9.5))
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                }
                                .padding(6)
                                .background(Color.orange.opacity(0.12))
                                .cornerRadius(6)
                            } else {
                                HStack {
                                    Text("ボイス: 未割り当て")
                                        .font(.caption2).foregroundColor(.secondary)
                                    Spacer()
                                }
                                .padding(6)
                                .background(Color.secondary.opacity(0.08))
                                .cornerRadius(6)
                            }

                            // 2人目のボイス（もし存在する場合）
                            if let v2Path = scene.voice2AudioPath, FileManager.default.fileExists(atPath: v2Path) {
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack {
                                        Image(systemName: "person.2.wave.2.fill")
                                            .foregroundColor(.yellow)
                                        Text(scene.voice2Character ?? "話者2")
                                            .font(.caption).bold()
                                        Spacer()
                                        if let d = scene.voice2Duration {
                                            Text("\(String(format: "%.1f", d))秒")
                                                .font(.caption2).foregroundColor(.secondary)
                                        }
                                        // 試聴ボタン
                                        Button(action: {
                                            let clip = SoundClip(name: (v2Path as NSString).lastPathComponent, type: "Voice", duration: scene.voice2Duration ?? scene.duration, audioFilePath: v2Path)
                                            SoundMakerAudioManager.shared.togglePreview(clip: clip)
                                        }) {
                                            Image(systemName: SoundMakerAudioManager.shared.isPreviewPlaying && SoundMakerAudioManager.shared.currentlyPlayingClipId == nil ? "stop.circle.fill" : "play.circle.fill")
                                                .foregroundColor(.yellow)
                                        }
                                        .buttonStyle(.plain)
                                        .help("話者2の音声を試聴")
                                    }
                                    Text((v2Path as NSString).lastPathComponent)
                                        .font(.system(size: 9.5))
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                }
                                .padding(6)
                                .background(Color.yellow.opacity(0.12))
                                .cornerRadius(6)
                            }

                            if let seName = scene.seName {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack {
                                        Image(systemName: "bolt.fill").foregroundColor(.green)
                                        Text("SE: \(seName)").font(.caption2).bold().lineLimit(1)
                                        Spacer()
                                        if let offset = scene.seStartTimeOffset, offset > 0.001 {
                                            Text("+\(String(format: "%.2f", offset))s").font(.caption2).foregroundColor(.secondary)
                                        }
                                    }
                                }
                                .padding(4)
                                .background(Color.green.opacity(0.1))
                                .cornerRadius(4)
                            }

                            if let bgmName = scene.bgmName {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack {
                                        Image(systemName: "music.note").foregroundColor(.purple)
                                        Text("BGM: \(bgmName)").font(.caption2).bold().lineLimit(1)
                                        Spacer()
                                        if let offset = scene.bgmStartTimeOffset, offset > 0.001 {
                                            Text("+\(String(format: "%.2f", offset))s").font(.caption2).foregroundColor(.secondary)
                                        } else if let offset = scene.bgmStartTimeOffset, offset < -0.001 {
                                            Text("跨ぎ継続中 (\(String(format: "%.1f", abs(offset)))s経過)").font(.system(size: 8.5)).foregroundColor(.secondary)
                                        }
                                    }
                                }
                                .padding(4)
                                .background(Color.purple.opacity(0.1))
                                .cornerRadius(4)
                            }
                        }

                        Divider()

                        MovieSceneAnimationInspector(appState: appState, sceneIndex: appState.selectedSceneIndex)

                        Divider()

                        // MARK: - メディア素材・ファイル情報設定（選択・コピー対応）
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Label("ファイル情報", systemImage: "doc.text.image")
                                    .font(.caption).bold()
                                Spacer()
                            }

                            let matchedSlide = appState.slides.first(where: { $0.slideIndex == appState.selectedSceneIndex + 1 })
                            let resolvedBgName: String = {
                                if !scene.backgroundName.isEmpty && scene.backgroundName != "単色背景" {
                                    return scene.backgroundName
                                }
                                if let sBg = matchedSlide?.backgroundName, !sBg.isEmpty && sBg != "単色背景" {
                                    return sBg
                                }
                                return scene.backgroundName.isEmpty ? "単色背景" : scene.backgroundName
                            }()
                            let resolvedBgPath = scene.backgroundImagePath ?? matchedSlide?.backgroundImagePath

                            // 1. 背景ファイル情報カード
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 5) {
                                    Image(systemName: "photo.artframe")
                                        .foregroundColor(.blue)
                                        .font(.system(size: 11))
                                    Text("背景:")
                                        .font(.caption2).bold()
                                    Spacer()
                                    if !resolvedBgName.isEmpty && resolvedBgName != "単色背景" {
                                        Button(action: {
                                            copyToClipboard(resolvedBgName, targetKey: "bg")
                                        }) {
                                            HStack(spacing: 3) {
                                                Image(systemName: copiedTarget == "bg" ? "checkmark.circle.fill" : "doc.on.doc")
                                                Text(copiedTarget == "bg" ? "コピー済" : "コピー")
                                            }
                                            .font(.system(size: 9.5))
                                        }
                                        .buttonStyle(.borderless)
                                        .foregroundColor(copiedTarget == "bg" ? .green : .blue)
                                        .help("背景ファイル名をクリップボードにコピー")
                                    }
                                }

                                HStack {
                                    Text(resolvedBgName)
                                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                                        .foregroundColor(resolvedBgName == "単色背景" ? .secondary : .primary)
                                        .lineLimit(2)
                                        .textSelection(.enabled)
                                    Spacer()
                                }
                                .padding(5)
                                .background(Color.secondary.opacity(0.08))
                                .cornerRadius(4)

                                if let p = resolvedBgPath, !p.isEmpty {
                                    HStack(spacing: 4) {
                                        Text("パス: \((p as NSString).lastPathComponent)")
                                            .font(.system(size: 8.5))
                                            .foregroundColor(.secondary)
                                            .lineLimit(1)
                                            .textSelection(.enabled)
                                        Spacer()
                                        if FileManager.default.fileExists(atPath: p) {
                                            Button(action: {
                                                NSWorkspace.shared.selectFile(p, inFileViewerRootedAtPath: "")
                                            }) {
                                                Image(systemName: "folder")
                                                    .font(.system(size: 9))
                                                    .foregroundColor(.secondary)
                                            }
                                            .buttonStyle(.plain)
                                            .help("Finderで表示")
                                        }
                                    }
                                }
                            }
                            .padding(6)
                            .background(Color.blue.opacity(0.05))
                            .cornerRadius(6)
                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.blue.opacity(0.2), lineWidth: 0.8))

                            // 2. 立ち絵ファイル情報カード
                            let resolvedCharName: String = {
                                if !scene.characterName.isEmpty && scene.characterName != "キャラクター" {
                                    return scene.characterName
                                }
                                if let sChar = matchedSlide?.characterName, !sChar.isEmpty && sChar != "キャラクター" {
                                    return sChar
                                }
                                return scene.characterName.isEmpty ? "なし" : scene.characterName
                            }()
                            let resolvedCharPath = scene.characterImagePath ?? matchedSlide?.characterImagePath

                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 5) {
                                    Image(systemName: "person.crop.artframe")
                                        .foregroundColor(.orange)
                                        .font(.system(size: 11))
                                    Text("立ち絵:")
                                        .font(.caption2).bold()
                                    Spacer()
                                    if !resolvedCharName.isEmpty && resolvedCharName != "なし" {
                                        Button(action: {
                                            copyToClipboard(resolvedCharName, targetKey: "char")
                                        }) {
                                            HStack(spacing: 3) {
                                                Image(systemName: copiedTarget == "char" ? "checkmark.circle.fill" : "doc.on.doc")
                                                Text(copiedTarget == "char" ? "コピー済" : "コピー")
                                            }
                                            .font(.system(size: 9.5))
                                        }
                                        .buttonStyle(.borderless)
                                        .foregroundColor(copiedTarget == "char" ? .green : .orange)
                                        .help("キャラクター・立ち絵名をクリップボードにコピー")
                                    }
                                }

                                HStack {
                                    Text(resolvedCharName)
                                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                                        .foregroundColor(resolvedCharName == "なし" ? .secondary : .primary)
                                        .lineLimit(2)
                                        .textSelection(.enabled)
                                    Spacer()
                                }
                                .padding(5)
                                .background(Color.secondary.opacity(0.08))
                                .cornerRadius(4)

                                if let cp = resolvedCharPath, !cp.isEmpty {
                                    HStack(spacing: 4) {
                                        Text("パス: \((cp as NSString).lastPathComponent)")
                                            .font(.system(size: 8.5))
                                            .foregroundColor(.secondary)
                                            .lineLimit(1)
                                            .textSelection(.enabled)
                                        Spacer()
                                        if FileManager.default.fileExists(atPath: cp) {
                                            Button(action: {
                                                NSWorkspace.shared.selectFile(cp, inFileViewerRootedAtPath: "")
                                            }) {
                                                Image(systemName: "folder")
                                                    .font(.system(size: 9))
                                                    .foregroundColor(.secondary)
                                            }
                                            .buttonStyle(.plain)
                                            .help("Finderで表示")
                                        }
                                    }
                                }
                            }
                            .padding(6)
                            .background(Color.orange.opacity(0.05))
                            .cornerRadius(6)
                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.orange.opacity(0.2), lineWidth: 0.8))
                        }

                        Divider()

                        // シーン更新履歴
                        GroupBox("更新履歴") {
                            let recent = Array(appState.historyRecords.prefix(8))
                            if recent.isEmpty {
                                Text("このシーンの更新履歴はまだありません。")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            } else {
                                VStack(alignment: .leading, spacing: 3) {
                                    ForEach(Array(recent.enumerated()), id: \.offset) { _, entry in
                                        Text("• \(entry)")
                                            .font(.caption2)
                                            .foregroundColor(.secondary)
                                            .lineLimit(2)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                }
                Spacer()
            }
            .padding()
        }
    }

    // MARK: - Timeline Tracks
    private var timelineTrackView: some View {
        VStack(alignment: .leading, spacing: 6) {
            // ヘッダー情報
            HStack {
                HStack(spacing: 8) {
                    Text("タイムライン")
                        .font(.caption)
                        .bold()
                    Text("全 \(appState.movieScenes.count) シーン")
                        .font(.caption2)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.secondary.opacity(0.2))
                        .cornerRadius(4)
                    Text("再生位置: \(formatTimePrecise(appState.currentTime)) / \(formatTimePrecise(appState.movieTotalDuration))")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundColor(.cyan)
                }

                Spacer()

                Menu {
                    Button("サウンドメーカーファイルを選択 (.tssm)...") {
                        let panel = NSOpenPanel()
                        panel.allowsMultipleSelection = false
                        panel.canChooseFiles = true
                        panel.canChooseDirectories = false
                        panel.message = "音声を自動割り当てするサウンドメーカーファイル (.tssm) を選択してください"
                        if panel.runModal() == .OK, let url = panel.url {
                            let res = appState.assignAudioFromSoundMaker(url: url, autoFitDuration: autoFitDurationWithVoice)
                            lastAssignSummary = res.message
                            showAssignAlert = true
                        }
                    }
                    if !appState.soundClips.isEmpty {
                        Button("現在のサウンドメーカー音声 (\(appState.soundClips.count)件) を自動割り当て") {
                            let res = appState.assignAudioFromSoundMaker(url: nil, autoFitDuration: autoFitDurationWithVoice)
                            lastAssignSummary = res.message
                            showAssignAlert = true
                        }
                    }
                } label: {
                    Label("サウンドから自動割り当て", systemImage: "waveform.badge.plus")
                        .font(.caption)
                }

                Menu {
                    Button("スライドファイルを選択 (.tspm / .key)...") {
                        let panel = NSOpenPanel()
                        panel.allowsMultipleSelection = false
                        panel.canChooseFiles = true
                        panel.canChooseDirectories = false
                        panel.message = "スライド＆シナリオファイル (.tspm / .key) を選択してください"
                        if panel.runModal() == .OK, let url = panel.url {
                            appState.importSlideScenarioFile(from: url, targetModule: .movieMaker)
                            appState.resolveMovieScenesMedia()
                        }
                    }
                    if !appState.slides.isEmpty {
                        Button("現在のスライド (\(appState.slides.count)枚) から再生成") {
                            appState.importCurrentSlides(to: .movieMaker)
                            appState.resolveMovieScenesMedia()
                        }
                    }
                } label: {
                    Label("スライドからインポート", systemImage: "arrow.down.doc")
                        .font(.caption)
                }

                Button(action: {
                    let newScene = MovieScene(
                        title: "シーン \(appState.movieScenes.count + 1)",
                        duration: 10.0,
                        slideTitle: "スライド \(appState.movieScenes.count + 1)",
                        backgroundName: "博麗神社_境内.png",
                        characterName: "博麗霊夢",
                        telop: "霊夢「新しいシーンよ」"
                    )
                    appState.movieScenes.append(newScene)
                    appState.totalDuration = appState.movieScenes.reduce(0.0) { $0 + $1.duration }
                    appState.syncSceneAndClipTimings(autoFitDuration: false)
                }) {
                    Label("シーン追加", systemImage: "plus")
                        .font(.caption)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 6)

            // 全体再生位置ルーラーバー (ムービー全体の現在位置インジケーター & クリックシーク)
            GeometryReader { rulerGeo in
                let totalDur = max(appState.movieTotalDuration, 0.1)
                let currentProgress = min(1.0, max(0.0, appState.currentTime / totalDur))
                ZStack(alignment: .leading) {
                    // 背景レール
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.secondary.opacity(0.18))
                        .frame(height: 8)

                    // シーン境界線の描画
                    HStack(spacing: 0) {
                        ForEach(0..<appState.movieScenes.count, id: \.self) { sIdx in
                            let scDur = appState.movieScenes[sIdx].duration
                            let fraction = CGFloat(scDur / totalDur)
                            Rectangle()
                                .fill(sIdx % 2 == 0 ? Color.white.opacity(0.06) : Color.white.opacity(0.02))
                                .frame(width: max(1.0, rulerGeo.size.width * fraction), height: 8)
                                .overlay(
                                    Rectangle()
                                        .fill(Color.secondary.opacity(0.3))
                                        .frame(width: 1),
                                    alignment: .trailing
                                )
                        }
                    }
                    .cornerRadius(3)

                    // 再生済み進捗ハイライト
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.accentColor.opacity(0.5))
                        .frame(width: rulerGeo.size.width * CGFloat(currentProgress), height: 8)

                    // 再生ヘッドピン (赤い針)
                    VStack(spacing: 0) {
                        Circle()
                            .fill(Color.red)
                            .frame(width: 9, height: 9)
                        Rectangle()
                            .fill(Color.red)
                            .frame(width: 2, height: 5)
                    }
                    .offset(x: max(0, min(rulerGeo.size.width - 5, rulerGeo.size.width * CGFloat(currentProgress) - 4.5)), y: 0)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { val in
                            let ratio = max(0.0, min(1.0, val.location.x / rulerGeo.size.width))
                            appState.seekMoviePlayback(to: Double(ratio) * totalDur)
                        }
                )
            }
            .frame(height: 14)
            .padding(.horizontal, 12)

            // シーンカード一覧（自動スクロール＆シーン内進捗表示連動）
            ScrollViewReader { scrollProxy in
                ScrollView(.horizontal, showsIndicators: true) {
                    HStack(spacing: 8) {
                        ForEach(0..<appState.movieScenes.count, id: \.self) { idx in
                            let scene = appState.movieScenes[idx]
                            let sStart = appState.sceneStartTime(at: idx)
                            let sEnd = sStart + scene.duration
                            let isSelected = appState.selectedSceneIndex == idx
                            let isPlayingNow = appState.isPlaying && appState.currentTime >= sStart && (appState.currentTime < sEnd || idx == appState.movieScenes.count - 1)
                            let relPlayTime = max(0.0, min(scene.duration, appState.currentTime - sStart))
                            let sceneProgress = scene.duration > 0.01 ? (relPlayTime / scene.duration) : 0.0

                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text("#\(idx + 1)")
                                        .font(.caption2)
                                        .bold()
                                        .padding(.horizontal, 4)
                                        .padding(.vertical, 1)
                                        .background(isSelected ? Color.accentColor : Color.secondary.opacity(0.3))
                                        .foregroundColor(isSelected ? .white : .primary)
                                        .cornerRadius(3)

                                    Text("\(formatTimePrecise(sStart)) - \(formatTimePrecise(sEnd))")
                                        .font(.system(size: 8, weight: .regular, design: .monospaced))
                                        .foregroundColor(.secondary)

                                    Spacer()

                                    if isPlayingNow {
                                        HStack(spacing: 2) {
                                            Circle()
                                                .fill(Color.red)
                                                .frame(width: 5, height: 5)
                                            Text(String(format: "%.1fs", relPlayTime))
                                                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                                .foregroundColor(.cyan)
                                        }
                                        .padding(.horizontal, 4)
                                        .padding(.vertical, 1)
                                        .background(Color.black.opacity(0.6))
                                        .cornerRadius(3)
                                    } else {
                                        Text(String(format: "%.1fs", scene.duration))
                                            .font(.caption2)
                                            .foregroundColor(.secondary)
                                    }
                                }

                                Text(scene.title)
                                    .font(.caption)
                                    .lineLimit(1)
                                    .bold()

                                Text(scene.displayTelop.isEmpty ? scene.telop : scene.displayTelop)
                                    .font(.system(size: 9))
                                    .lineLimit(2)
                                    .foregroundColor(.secondary)

                                Spacer()

                                // 音声割り当てバッジ
                                HStack(spacing: 4) {
                                    if let vc = scene.voiceCharacter ?? (scene.voiceAudioPath != nil ? "ボイス" : nil) {
                                        HStack(spacing: 2) {
                                            Image(systemName: "waveform")
                                            Text(vc)
                                        }
                                        .font(.system(size: 8.5, weight: .bold))
                                        .padding(.horizontal, 4)
                                        .padding(.vertical, 1)
                                        .background(Color.orange.opacity(0.2))
                                        .foregroundColor(.orange)
                                        .cornerRadius(3)
                                    }
                                    if scene.seName != nil {
                                        Image(systemName: "bolt.fill")
                                            .font(.system(size: 8))
                                            .foregroundColor(.green)
                                    }
                                    if scene.videoPath != nil {
                                        Image(systemName: "video.fill")
                                            .font(.system(size: 8))
                                            .foregroundColor(.blue)
                                    }
                                    Spacer()
                                }

                                // シーン内再生進捗バー
                                GeometryReader { cardGeo in
                                    ZStack(alignment: .leading) {
                                        RoundedRectangle(cornerRadius: 2)
                                            .fill(Color.secondary.opacity(0.2))
                                            .frame(height: 3)
                                        if isPlayingNow || isSelected {
                                            RoundedRectangle(cornerRadius: 2)
                                                .fill(isPlayingNow ? Color.cyan : Color.accentColor)
                                                .frame(width: max(0, min(cardGeo.size.width, cardGeo.size.width * CGFloat(sceneProgress))), height: 3)
                                        }
                                    }
                                }
                                .frame(height: 3)
                            }
                            .padding(8)
                            .frame(width: 160, height: 110)
                            .background(isSelected ? Color.accentColor.opacity(0.18) : Color(NSColor.controlBackgroundColor))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(isPlayingNow ? Color.cyan : (isSelected ? Color.accentColor : Color.secondary.opacity(0.2)), lineWidth: isPlayingNow ? 2.5 : (isSelected ? 2 : 1))
                            )
                            .cornerRadius(6)
                            .id(idx)
                            .onTapGesture {
                                appState.selectedSceneIndex = idx
                                // シーン開始時刻へ再生ヘッドをシーク
                                appState.seekMoviePlayback(to: sStart)
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 6)
                }
                .onChange(of: appState.selectedSceneIndex) { newIdx in
                    withAnimation(.easeInOut(duration: 0.25)) {
                        scrollProxy.scrollTo(newIdx, anchor: .center)
                    }
                }
            }
        }
    }

    // MARK: - Media Resolution Helpers
    private func resolveSceneMedia(scene: MovieScene, index: Int) -> (videoPath: String?, slideImage: NSImage?, bgImage: NSImage?, charImage: NSImage?) {
        let fm = FileManager.default
        var videoPath = scene.videoPath
        var slideImg: NSImage? = nil

        // 1. スライド連動フォールバック (もしシーン内にパスがなければ appState.slides から参照)
        let slideIndex = index + 1
        let matchedSlide = appState.slides.first(where: { $0.slideIndex == slideIndex })

        if videoPath == nil || videoPath?.isEmpty == true || !fm.fileExists(atPath: videoPath!) {
            if let v = matchedSlide?.animationVideoPath, fm.fileExists(atPath: v) {
                videoPath = v
            }
        }

        // 2. スライド画像の解決（最新スライドの画像パスを最優先で適用）
        let sPath: String?
        if let msPath = matchedSlide?.slideImagePath, fm.fileExists(atPath: msPath) {
            sPath = msPath
        } else if let scPath = scene.slideImagePath, fm.fileExists(atPath: scPath) {
            sPath = scPath
        } else {
            sPath = nil
        }

        if let sp = sPath {
            slideImg = AppState.loadFreshImage(from: sp)
        } else {
            // スライド画像フォールバック探索: 最新のキャッシュディレクトリから自動探索
            slideImg = resolveSlideFallbackImage(slideIndex: slideIndex)
        }

        // 3. 背景画像の解決
        let bgPath = scene.backgroundImagePath ?? matchedSlide?.backgroundImagePath
        let bgName = !scene.backgroundName.isEmpty ? scene.backgroundName : matchedSlide?.backgroundName
        let bgImg = resolveImage(path: bgPath, name: bgName, subfolder: "背景")

        // 4. キャラクター画像の解決
        let charPath = scene.characterImagePath ?? matchedSlide?.characterImagePath
        let charName = !scene.characterName.isEmpty ? scene.characterName : matchedSlide?.characterName
        let charImg = resolveImage(path: charPath, name: charName, subfolder: "キャラクター")

        return (videoPath, slideImg, bgImg, charImg)
    }

    private func resolveSlideFallbackImage(slideIndex: Int) -> NSImage? {
        if let freshPath = AppState.findLatestSlideImagePath(forProject: appState.currentProjectName, slideIndex: slideIndex) {
            return AppState.loadFreshImage(from: freshPath)
        }
        return nil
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

        var cacheBases: [String] = AppState.allVideoAssetDirectories()
        for cacheBase in AppState.allCacheBaseDirectories() {
            cacheBases.append((cacheBase as NSString).appendingPathComponent("keynote_extracted"))
            cacheBases.append((cacheBase as NSString).appendingPathComponent("keynote_slides"))
            cacheBases.append((cacheBase as NSString).appendingPathComponent("character_parts"))
        }

        for base in cacheBases {
            let searchDir = (subfolder != nil && base.contains("動画用")) ? (base as NSString).appendingPathComponent(subfolder!) : base
            guard fm.fileExists(atPath: searchDir) else { continue }
            if let enumerator = fm.enumerator(atPath: searchDir) {
                for case let file as String in enumerator {
                    if file.contains(targetName) || file.contains(cleanName) {
                        let fullPath = (searchDir as NSString).appendingPathComponent(file)
                        if let img = NSImage(contentsOfFile: fullPath) {
                            return img
                        }
                    }
                }
            }
        }

        return nil
    }

    // MARK: - Export Sheet
    private var exportSheetView: some View {
        VStack(spacing: 18) {
            HStack {
                Image(systemName: "film.fill")
                    .font(.title2)
                    .foregroundColor(.accentColor)
                Text("動画・プロジェクトの書き出し (エクスポート)")
                    .font(.headline)
            }

            VStack(alignment: .leading, spacing: 14) {
                Picker("出力形式:", selection: $exportFormat) {
                    Text("MP4 (H.264 - 汎用高画質)").tag("MP4 (H.264)")
                    Text("MOV (Apple ProRes 422 - 編集用最高画質)").tag("MOV (ProRes)")
                    Text("YMMP (ゆっくりMovieMaker4互換)").tag("YMMP")
                    Text("GVID (GoogleVids互換プロジェクト)").tag("GVID")
                    Text("FCPBUNDLE (Final Cut Pro用)").tag("FCPBUNDLE")
                    Text("PRPROJ (Premiere Pro用)").tag("PRPROJ")
                }
                .disabled(isExporting)

                let isVideo = exportFormat.contains("MP4") || exportFormat.contains("MOV") || exportFormat.contains("ProRes") || exportFormat.contains("H.264")
                if isVideo {
                    Picker("解像度:", selection: $exportResolution) {
                        Text("1920x1080 (Full HD 16:9)").tag("1920x1080 (Full HD)")
                        Text("3840x2160 (4K UHD 16:9)").tag("3840x2160 (4K UHD)")
                        Text("1280x720 (HD 16:9)").tag("1280x720 (HD)")
                        Text("1080x1920 (縦長動画 9:16 Shorts/TikTok)").tag("1080x1920 (縦長 9:16)")
                        Text("1080x1080 (正方形 1:1)").tag("1080x1080 (正方形 1:1)")
                    }
                    .disabled(isExporting)

                    // 字幕・テロップ設定
                    VStack(alignment: .leading, spacing: 8) {
                        Text("字幕・テロップ設定:")
                            .font(.caption)
                            .bold()
                            .foregroundColor(.secondary)

                        Toggle("映像内に字幕（テロップ）を焼き込む", isOn: $includeBurnedSubtitles)
                            .disabled(isExporting)

                        Toggle("YouTube / ニコ動用 字幕ファイル (.srt) を同時書き出し", isOn: $exportSrtSubtitles)
                            .disabled(isExporting)

                        Text("※ YouTube・ニコニコ動画の字幕登録機能を利用する場合は、SRTファイルをアップロードできます。字幕焼き込みをOFFにすると文字のないクリーン映像になります。")
                            .font(.system(size: 10))
                            .foregroundColor(.secondary)
                    }
                    .padding(10)
                    .background(Color(NSColor.controlBackgroundColor).opacity(0.6))
                    .cornerRadius(8)

                    HStack(spacing: 8) {
                        Image(systemName: "info.circle")
                            .foregroundColor(.secondary)
                        Text("全 \(appState.movieScenes.count) シーン (合計 \(formatTime(appState.movieTotalDuration))) をレンダリングして1本の動画に結合します。")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                } else {
                    HStack(spacing: 8) {
                        Image(systemName: "doc.text")
                            .foregroundColor(.secondary)
                        Text("タイムライン情報（シーン・テロップ・音声割当・画像）を外部アプリ用プロジェクト形式で書き出します。")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }

                if isExporting {
                    VStack(alignment: .leading, spacing: 6) {
                        ProgressView(value: exportProgress, total: 1.0)
                        HStack {
                            Text(exportStatusText)
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Spacer()
                            Text("\(Int(exportProgress * 100))%")
                                .font(.caption.monospacedDigit())
                                .bold()
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
            .padding(.horizontal, 4)

            HStack {
                if isExporting {
                    Button("キャンセル (中止)") {
                        MovieExporter.cancelExport()
                        isExporting = false
                        exportStatusText = "キャンセルされました"
                    }
                    .buttonStyle(.bordered)
                    Spacer()
                } else {
                    Button("閉じる") {
                        showExportSheet = false
                    }
                    Spacer()
                    Button("素材スタジオへ書き出し開始") {
                        startExportProcess()
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .padding(24)
        .frame(width: 480)
    }

    private func startExportProcess() {
        let isVideo = exportFormat.contains("MP4") || exportFormat.contains("MOV") || exportFormat.contains("ProRes") || exportFormat.contains("H.264")
        let isProRes = exportFormat.contains("ProRes") || exportFormat.contains("MOV")
        let ext: String = {
            if isVideo {
                return isProRes ? "mov" : "mp4"
            } else if exportFormat.contains("YMMP") {
                return "ymmp"
            } else {
                return "json"
            }
        }()

        let cleanBase = SlideRecognitionService.cleanProjectBaseName(from: appState.currentProjectName)
        let defaultBase = cleanBase.isEmpty ? "新規ムービー" : cleanBase
        let targetURL = StorageManager.shared.uniqueExportFileURL(
            module: .movieMaker,
            baseName: defaultBase,
            ext: ext
        )

        let (w, h): (Int, Int) = {
            if exportResolution.contains("4K") { return (3840, 2160) }
            if exportResolution.contains("720") { return (1280, 720) }
            if exportResolution.contains("縦長") { return (1080, 1920) }
            if exportResolution.contains("正方形") { return (1080, 1080) }
            return (1920, 1080)
        }()

        let options = MovieExporter.ExportOptions(
            format: exportFormat,
            width: w,
            height: h,
            fps: 30,
            videoBitrate: exportResolution.contains("4K") ? "16M" : "8M",
            audioBitrate: "192k",
            includeBurnedSubtitles: includeBurnedSubtitles,
            exportSrtFile: exportSrtSubtitles
        )

        isExporting = true
        exportProgress = 0.0
        exportStatusText = "書き出しの準備中..."

        Task {
            do {
                // 最新のメディアパスを解決
                appState.resolveMovieScenesMedia()
                let scenesToExport = appState.movieScenes

                try await MovieExporter.export(
                    scenes: scenesToExport,
                    outputURL: targetURL,
                    options: options
                ) { progress, status in
                    self.exportProgress = progress
                    self.exportStatusText = status
                }

                await MainActor.run {
                    self.isExporting = false
                    self.showExportSheet = false
                    let srtNote = self.exportSrtSubtitles ? " (+SRT字幕)" : ""
                    self.appState.log("動画書き出し完了（素材スタジオ保存）: \(targetURL.lastPathComponent)\(srtNote)")
                    self.appState.addHistory("ファイル: 動画書き出し完了 (\(targetURL.lastPathComponent)\(srtNote))")
                    StorageManager.shared.syncExportedWork(localURL: targetURL, module: .movieMaker)
                    V3StudioCoordinator.shared.showToast("素材スタジオ（AppsExport/MovieMaker）へ保存しました: \(targetURL.lastPathComponent)")
                }
            } catch {
                await MainActor.run {
                    self.isExporting = false
                    if case MovieExporter.ExportError.cancelled = error {
                        self.appState.log("書き出しがキャンセルされました", level: "WARN")
                    } else {
                        self.exportErrorMessage = error.localizedDescription
                        self.showExportErrorAlert = true
                        self.appState.log("書き出し失敗: \(error.localizedDescription)", level: "ERROR")
                    }
                }
            }
        }
    }

    private func formatTime(_ seconds: Double) -> String {
        let mins = Int(seconds) / 60
        let secs = Int(seconds) % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    private func formatTimePrecise(_ seconds: Double) -> String {
        let mins = Int(seconds) / 60
        let secs = seconds.truncatingRemainder(dividingBy: 60)
        return String(format: "%02d:%04.1f", mins, secs)
    }
}

// MARK: - Subviews for Movie Preview
public struct MovieSlideImageView: View {
    public let slideImage: NSImage
    public let isPlaying: Bool
    public let aspectRatio: CGFloat

    public init(slideImage: NSImage, isPlaying: Bool, aspectRatio: CGFloat) {
        self.slideImage = slideImage
        self.isPlaying = isPlaying
        self.aspectRatio = aspectRatio
    }

    public var body: some View {
        TimelineView(.animation) { timeline in
            slideContent(time: timeline.date.timeIntervalSinceReferenceDate)
        }
    }

    @ViewBuilder
    private func slideContent(time: Double) -> some View {
        let pulse = isPlaying ? (sin(time * 2.5) * 0.015 + 1.0) : 1.0
        ZStack {
            Image(nsImage: slideImage)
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
}

public struct MovieLayerCompositeView: View {
    public let bgImage: NSImage?
    public let charImage: NSImage?
    public let isPlaying: Bool
    public let aspectRatio: CGFloat
    public let title: String

    public init(bgImage: NSImage?, charImage: NSImage?, isPlaying: Bool, aspectRatio: CGFloat, title: String) {
        self.bgImage = bgImage
        self.charImage = charImage
        self.isPlaying = isPlaying
        self.aspectRatio = aspectRatio
        self.title = title
    }

    public var body: some View {
        TimelineView(.animation) { timeline in
            layerContent(time: timeline.date.timeIntervalSinceReferenceDate)
        }
    }

    @ViewBuilder
    private func layerContent(time: Double) -> some View {
        let isVertical = aspectRatio < 1.0
        let charBounce = isPlaying ? sin(time * 6.0) * 4.0 : sin(time * 1.8) * 1.0
        ZStack {
            // 背景
            if let bg = bgImage {
                Image(nsImage: bg)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .clipped()
            } else {
                LinearGradient(
                    colors: [Color(hex: "#1e272e"), Color(hex: "#2f3640"), Color(hex: "#1a1e24")],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }

            // キャラクター立ち絵
            if let ch = charImage {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Image(nsImage: ch)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(maxHeight: isVertical ? 380 : 280)
                            .offset(y: charBounce)
                            .shadow(color: .black.opacity(0.4), radius: 8, x: 0, y: 4)
                        Spacer()
                    }
                }
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "film.stack.fill")
                        .font(.system(size: 36))
                        .foregroundColor(Color.accentColor.opacity(0.8))
                        .rotationEffect(.degrees(isPlaying ? (time * 45).truncatingRemainder(dividingBy: 360) : 0))
                    Text(title)
                        .font(.headline)
                        .foregroundColor(.white.opacity(0.85))
                }
            }
        }
        .aspectRatio(aspectRatio, contentMode: .fit)
        .clipped()
    }
}

fileprivate extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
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
            blue:  Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

