import Foundation
import SwiftUI
import AppKit
import TohoCore

// MARK: - MovieMaker v3.0.0 (MovieMaker.key 40 Slides + main.md + guide.md 準拠)

public enum MovieMakerV3Screen: Equatable {
    case home
    case pickSlideScenario
    case pickAsset
    case pickProject
    case loading(String)
    case editor
}

public enum MovieMakerV3Template: String, CaseIterable, Identifiable {
    case template1AssetsInfo = "テンプレート1: 素材スタジオ＆素材情報"
    case template2SceneFileInfo = "テンプレート2: シーン情報＆編集ファイル情報"
    case template3OptionalAd = "テンプレート3: 任意広告"
    case template4Fullscreen = "テンプレート4: 全画面表示"
    case templateAUsedAssets = "テンプレートa: 使用素材の一覧"
    case templateBBrowser = "テンプレートb: ブラウザ (有料)"
    case templateCAllScenes = "テンプレートc: 全シーン一覧"
    case templateDManual = "テンプレートd: 取扱説明書"
    case templateEBasicFeatures = "テンプレートe: 基本機能一覧"
    case templateFPaidFeatures = "テンプレートf: 有料機能一覧 (有料)"
    case templateGStore = "テンプレートg: ストア (有料)"
    case template5AssetsAndScenes = "テンプレート5: 使用素材＆全シーン一覧"
    case template6ManualAndBasic = "テンプレート6: 取扱説明書＆基本機能一覧"
    case template7BrowserAndPaid = "テンプレート7: ブラウザ＆有料機能一覧 (有料)"

    public var id: String { rawValue }

    public static func available(for aspect: V3AspectRatio) -> [MovieMakerV3Template] {
        switch aspect {
        case .landscape:
            return [
                .template1AssetsInfo, .template2SceneFileInfo, .template3OptionalAd, .template4Fullscreen,
                .templateAUsedAssets, .templateBBrowser, .templateCAllScenes, .templateDManual,
                .templateEBasicFeatures, .templateFPaidFeatures, .templateGStore
            ]
        case .portrait, .square:
            return [
                .template1AssetsInfo, .template2SceneFileInfo, .template3OptionalAd, .template4Fullscreen,
                .template5AssetsAndScenes, .template6ManualAndBasic, .template7BrowserAndPaid
            ]
        }
    }
}

public struct MovieMakerV3View: View {
    @ObservedObject private var appState = AppState.shared
    @ObservedObject private var coordinator = V3StudioCoordinator.shared
    @ObservedObject private var entitlements = PaidEntitlementEngine.shared
    @ObservedObject private var paths = TohoStudioV3Paths.shared

    @State private var screen: MovieMakerV3Screen = .home
    @State private var aspectRatio: V3AspectRatio = .landscape
    @State private var activeTemplate: MovieMakerV3Template = .template1AssetsInfo
    @State private var lastNonFullscreenTemplate: MovieMakerV3Template = .template1AssetsInfo
    @State private var selectedMaterialId: UUID? = nil
    @State private var isShowingOptionsModal: Bool = false
    @State private var isShowingCameraCaptureSheet: Bool = false
    @State private var showRemainingTime: Bool = false
    @State private var autoFitDurationWithVoice: Bool = true

    // Options state (MovieMaker.key Slide 10 - persisted)
    @State private var videoInputMode: String = UserDefaults.standard.string(forKey: "TohoStudio_V3_MM_VideoIn") ?? "デフォルト"
    @State private var audioInputMode: String = UserDefaults.standard.string(forKey: "TohoStudio_V3_MM_AudioIn") ?? "デフォルト"
    @State private var videoOutputMode: String = UserDefaults.standard.string(forKey: "TohoStudio_V3_MM_VideoOut") ?? "デフォルト"
    @State private var audioOutputMode: String = UserDefaults.standard.string(forKey: "TohoStudio_V3_MM_AudioOut") ?? "デフォルト"
    @State private var cameraSource: String = "内蔵カメラ (内)"

    public init() {}

    public var body: some View {
        ZStack {
            switch screen {
            case .home:
                movieHomeScreen
            case .pickSlideScenario:
                V3DirectoryFilePickerView(
                    title: "ムービーメーカー　s&s選択画面",
                    directoryPath: paths.slidesScenarioProjectDir,
                    allowedExtensions: ["tsssm", "tspm", "key", "pptx", "json"],
                    onBackHome: { screen = .home },
                    onOpenFile: { path in beginLoadFile(path: path, sourceLabel: "スライド＆シナリオ") }
                )
            case .pickAsset:
                V3DirectoryFilePickerView(
                    title: "ムービーメーカー　Asset選択画面",
                    directoryPath: paths.assetStudioAssetDir,
                    allowedExtensions: entitlements.activeExtensionTier.movieExtensions,
                    onBackHome: { screen = .home },
                    onOpenFile: { path in beginLoadFile(path: path, sourceLabel: "素材スタジオ") }
                )
            case .pickProject:
                V3DirectoryFilePickerView(
                    title: "ムービーメーカー　Project選択画面",
                    directoryPath: paths.movieMakerProjectDir,
                    allowedExtensions: ["tsmm", "tsvm", "json"],
                    onBackHome: { screen = .home },
                    onOpenFile: { path in beginLoadFile(path: path, sourceLabel: "既存プロジェクト") }
                )
            case .loading(let label):
                V3LoadingWithOptionalAdView(
                    statusText: "\(label) を読み込み中…",
                    destination: .movieMaker,
                    onCancelHome: { screen = .home }
                )
            case .editor:
                movieEditorScreen
            }
        }
        .sheet(isPresented: $isShowingOptionsModal) {
            movieOptionsSheet
        }
        .sheet(isPresented: $isShowingCameraCaptureSheet) {
            cameraCaptureSheet
        }
    }

    // MARK: - Slide 4-5: ムービーメーカーホーム画面 (3カラム Keynote 準拠)

    private var movieHomeScreen: some View {
        V3SoftwareHomeShell(rightHeaderTitle: "ムービーメーカーホーム画面", adType: .processing) {
            V3KeynoteButton("スライド＆シナリオメーカーから読み込み", color: V3KeynoteTheme.cyanButton, width: 310, height: 42, font: .subheadline.bold()) {
                screen = .pickSlideScenario
            }
            V3KeynoteButton("素材スタジオから読み込み", color: V3KeynoteTheme.cyanButton, width: 310, height: 42) {
                screen = .pickAsset
            }
            V3KeynoteButton("既存ファイルの読み込み", color: V3KeynoteTheme.cyanButton, width: 310, height: 42) {
                screen = .pickProject
            }
            V3KeynoteButton("空のファイルを作成", color: V3KeynoteTheme.cyanButton, width: 310, height: 42) {
                appState.currentProjectName = "新規ムービープロジェクト.tsmm"
                screen = .editor
            }
            V3KeynoteButton("ストアを起動", color: V3KeynoteTheme.cyanButton, width: 310, height: 42) {
                coordinator.open(.store)
            }
            V3KeynoteButton("オプションを開く", color: V3KeynoteTheme.cyanButton, width: 310, height: 42) {
                isShowingOptionsModal = true
            }
            V3KeynoteButton("トップに戻る", color: V3KeynoteTheme.cyanButton, width: 310, height: 42) {
                coordinator.returnToAppTop()
            }
        }
    }

    // MARK: - Editor Screen (3 Aspect Ratios + Templates + Quick Toolbar + Edit Bar + Playback Bar)

    private var isMovieFullscreenMode: Bool {
        activeTemplate == .template4Fullscreen || appState.isFullScreen
    }

    private var movieEditorScreen: some View {
        Group {
            if isMovieFullscreenMode {
                // True Fullscreen Mode (Template 4 / Fullscreen Playback):
                // NO workspaceTabBar, NO quick toolbar, NO edit bar, NO timeline, NO duplicate playback bar.
                MovieFullScreenPlayerView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 0) {
                    V3QuickToolbarBar(
                        title: "TohoStudio ムービーメーカー \(V3StudioCoordinator.displayVersion)",
                        addActionLabel: "シーンの新規追加",
                        onHome: { screen = .home },
                        onSearch: { coordinator.showToast("タイムライン＆シーン検索を開きました") },
                        onAdd: {
                            let nextNum = appState.movieScenes.count + 1
                            appState.movieScenes.append(MovieScene(
                                title: "新規シーン #\(nextNum)",
                                duration: 5.0,
                                slideTitle: "第\(nextNum)シーン",
                                backgroundName: "標準背景",
                                characterName: "博麗霊夢",
                                telop: ""
                            ))
                            coordinator.showToast("新規シーン #\(nextNum) を追加しました")
                        },
                        onUndo: { appState.performUndo() },
                        onRedo: { appState.performRedo() },
                        onInfo: { appState.activeModal = .fileInfo }
                    )

                    // Aspect Ratio + Template Selector + Edit Bar + Import/Export (single compact bar; no 4-bar stack)
                    ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        Picker("画面形式", selection: $aspectRatio) {
                            ForEach(V3AspectRatio.allCases) { ratio in
                                Text(ratio.rawValue).tag(ratio)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 310)
                        .onChange(of: aspectRatio) { newAspect in
                            let list = MovieMakerV3Template.available(for: newAspect)
                            if !list.contains(activeTemplate), let first = list.first {
                                activeTemplate = first
                            }
                            switch newAspect {
                            case .landscape: appState.videoAspectRatioPreset = "16:9 (横長)"
                            case .portrait: appState.videoAspectRatioPreset = "9:16 (縦長・Shorts)"
                            case .square: appState.videoAspectRatioPreset = "1:1 (正方形)"
                            }
                        }

                        Picker("レイアウト", selection: $activeTemplate) {
                            ForEach(MovieMakerV3Template.available(for: aspectRatio)) { tpl in
                                Text(tpl.rawValue).tag(tpl)
                            }
                        }
                        .frame(maxWidth: 320)

                        Divider().frame(height: 18)

                        // Edit Bar (MovieMaker.key Slide 9 + consolidated Slide/Audio Import & Export)
                        Group {
                            Button { coordinator.showToast("選択クリップをタイムラインにピン留めしました") } label: {
                                Image(systemName: "pin.fill")
                            }.help("ピン留め")
                            Button { appState.activeModal = .trimmingPopup } label: {
                                Image(systemName: "scissors")
                            }.help("切り取り / トリミング")
                            Button { coordinator.showToast("クリップボード表示を開きました") } label: {
                                Image(systemName: "doc.on.clipboard")
                            }.help("クリップボード表示")
                            Button { isShowingCameraCaptureSheet = true } label: {
                                Label("新規撮影", systemImage: "video.badge.plus")
                            }.help("内蔵カメラ(外/内)・外部機器で新規撮影")

                            Menu {
                                Button("スライド＆シナリオファイルを選択 (.tspm / .key)...") {
                                    let panel = NSOpenPanel()
                                    panel.allowsMultipleSelection = false
                                    panel.canChooseFiles = true
                                    panel.canChooseDirectories = false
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
                            }
                            .menuStyle(.borderedButton)

                            Menu {
                                Button("サウンドメーカーファイルを選択 (.tssm)...") {
                                    let panel = NSOpenPanel()
                                    panel.allowsMultipleSelection = false
                                    panel.canChooseFiles = true
                                    panel.canChooseDirectories = false
                                    if panel.runModal() == .OK, let url = panel.url {
                                        let res = appState.assignAudioFromSoundMaker(url: url, autoFitDuration: autoFitDurationWithVoice)
                                        coordinator.showToast(res.message)
                                    }
                                }
                                if !appState.soundClips.isEmpty {
                                    Button("現在のサウンドメーカー音声 (\(appState.soundClips.count)件) を自動割り当て") {
                                        let res = appState.assignAudioFromSoundMaker(url: nil, autoFitDuration: autoFitDurationWithVoice)
                                        coordinator.showToast(res.message)
                                    }
                                }
                                Divider()
                                Button("全シーンの表示秒数を割り当て音声に一括同期") {
                                    appState.syncSceneAndClipTimings(autoFitDuration: true)
                                }
                                Toggle("音声長さに合わせてシーン秒数を自動調整", isOn: $autoFitDurationWithVoice)
                            } label: {
                                Label("音声自動割当", systemImage: "waveform.badge.plus")
                            }
                            .menuStyle(.borderedButton)

                            Button { appState.activeModal = .fileExport } label: {
                                Label("書き出し", systemImage: "square.and.arrow.up")
                            }.help("動画を書き出し")

                            Button { isShowingOptionsModal = true } label: {
                                Image(systemName: "gearshape")
                            }.help("ムービーメーカーオプション")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    }
                    .background(Color(NSColor.windowBackgroundColor))

                    Divider()

                    // Template 1..7 / a..g: Left = left slot, Center = Preview (+ resizable Timeline), Right = right slot
                    MovieMakerView(
                        embeddedLeftPanel: movieLeftTemplatePanel,
                        embeddedRightPanel: movieRightTemplatePanel,
                        useEmbeddedTemplateLayout: true,
                        showNativeInspectorInRightSlot: activeTemplate == .template2SceneFileInfo,
                        useSlide9SplitLayout: false
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    Divider()
                    // Editor Playback Bar (auto-hide toggleable via isPlaybackBarPinned, defaults to false)
                    movieV3PlaybackBar
                }
            }
        }
        .onChange(of: activeTemplate) { newVal in
            if newVal == .template4Fullscreen {
                if !appState.isFullScreen { appState.isFullScreen = true }
                coordinator.isMovieFullscreenActive = true
            } else {
                lastNonFullscreenTemplate = newVal
                if appState.isFullScreen { appState.isFullScreen = false }
                coordinator.isMovieFullscreenActive = false
            }
        }
        .onChange(of: appState.isFullScreen) { isFS in
            coordinator.isMovieFullscreenActive = isFS
            if isFS {
                if activeTemplate != .template4Fullscreen {
                    lastNonFullscreenTemplate = activeTemplate
                    activeTemplate = .template4Fullscreen
                }
            } else {
                if activeTemplate == .template4Fullscreen {
                    activeTemplate = lastNonFullscreenTemplate
                }
            }
        }
        .onChange(of: coordinator.isMovieFullscreenActive) { isFS in
            if isFS {
                if activeTemplate != .template4Fullscreen {
                    lastNonFullscreenTemplate = activeTemplate
                    activeTemplate = .template4Fullscreen
                }
            } else {
                if appState.isFullScreen { appState.isFullScreen = false }
                if activeTemplate == .template4Fullscreen {
                    activeTemplate = lastNonFullscreenTemplate
                }
            }
        }
        .onDisappear {
            if coordinator.isMovieFullscreenActive {
                coordinator.isMovieFullscreenActive = false
            }
        }
    }

    // MARK: - Keynote MovieMaker.key 準拠の左・右統合テンプレートスロット

    private var movieLeftTemplatePanel: AnyView? {
        switch activeTemplate {
        case .template1AssetsInfo:
            return AnyView(movieAssetStudioPanel)
        case .template2SceneFileInfo:
            return AnyView(movieEditFileInfoPanel)
        case .template3OptionalAd:
            let title = aspectRatio == .landscape ? "任意広告" : "任意広告枠１"
            return AnyView(V3OptionalAdSlotView(destination: .movieMaker, title: title).padding(10))
        case .templateAUsedAssets, .template5AssetsAndScenes:
            return AnyView(usedAssetsTableView)
        case .templateBBrowser, .template7BrowserAndPaid:
            return AnyView(movieBrowserPanel)
        case .templateCAllScenes:
            return AnyView(allScenesTableView)
        case .templateDManual, .template6ManualAndBasic:
            return AnyView(movieManualPanel)
        case .templateEBasicFeatures:
            return AnyView(basicFeaturesView)
        case .templateFPaidFeatures:
            return AnyView(moviePaidFeaturesPanel)
        case .templateGStore:
            return AnyView(movieStorePanel)
        case .template4Fullscreen:
            return nil
        }
    }

    private var movieRightTemplatePanel: AnyView? {
        switch activeTemplate {
        case .template1AssetsInfo:
            return AnyView(movieSelectedAssetInfoPanel)
        case .template2SceneFileInfo:
            // showNativeInspectorInRightSlot = true により既存 sceneInspectorView を統合表示
            return nil
        case .template3OptionalAd:
            // テンプレート3は横長・縦長・正方形すべてで「左=任意広告、右=動画プレビュー画面（右パネルなし）」
            return nil
        case .template5AssetsAndScenes:
            return AnyView(allScenesTableView)
        case .template6ManualAndBasic:
            return AnyView(basicFeaturesView)
        case .template7BrowserAndPaid:
            return AnyView(moviePaidFeaturesWithStorePanel)
        default:
            // 横長専用単一テンプレート (a〜g) は左ペイン + 右プレビューの2カラム構成（右側固定パネルなし）
            return nil
        }
    }

    private var movieAssetStudioPanel: some View {
        V3EmbeddedAssetStudioPanel(
            title: "素材スタジオ (AssetStudio/Asset)",
            selectedMaterialId: $selectedMaterialId
        )
    }

    private static let dateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "yyyy/MM/dd HH:mm"
        return df
    }()

    private func fileModifiedDateString(at path: String) -> String {
        guard !path.isEmpty,
              let attrs = try? FileManager.default.attributesOfItem(atPath: path),
              let modDate = attrs[.modificationDate] as? Date else {
            return Self.dateFormatter.string(from: Date())
        }
        return Self.dateFormatter.string(from: modDate)
    }

    private var movieSelectedAssetInfoPanel: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("選択中の素材情報").font(.headline)
                let currentMat = appState.materials.first(where: { $0.id == selectedMaterialId }) ?? appState.materials.first
                if let mat = currentMat {
                    let ext = (mat.filePath as NSString).pathExtension.uppercased()
                    GroupBox("素材詳細") {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("ファイル名: \(mat.title)")
                            Text("作成者: \(NanndemoyaWebKitBridge.shared.receivedProfile?.name ?? "zuyasi")")
                            Text("共有履歴: ローカル管理")
                            Text("最終更新日時: \(fileModifiedDateString(at: mat.filePath))")
                            Text("ファイル形式: \(ext.isEmpty ? mat.type : ext) (\(mat.category))")
                            Text("パス: \(mat.filePath)").lineLimit(2)
                        }
                        .font(.caption)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else {
                    Text("素材を選択してください（ファイル名 / 作成者 / 共有履歴 / 最終更新日時 / ファイル形式）")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .padding(10)
        }
    }

    private var movieEditFileInfoPanel: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                GroupBox("編集ファイルの情報") {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("ファイル名: \(appState.currentProjectName)")
                        Text("保存先: \(coordinator.saveDestination(for: .movieMaker).rawValue)")
                        Text("作成者: \(NanndemoyaWebKitBridge.shared.receivedProfile?.name ?? "zuyasi")")
                        Text("前回保存日時: \(fileModifiedDateString(at: appState.currentProjectPath))")
                        Text("共有履歴: ローカル管理（共有なし）")
                        Text("総シーン数: \(appState.movieScenes.count)")
                        Text("旧版(Old): \(paths.baseAppOldProjectDir("MovieMaker"))").lineLimit(2)
                    }
                    .font(.caption)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                GroupBox("編集履歴") {
                    let edits = Array(appState.historyRecords.prefix(6))
                    if edits.isEmpty {
                        Text("編集履歴はまだありません。").font(.caption2).foregroundColor(.secondary)
                    } else {
                        VStack(alignment: .leading, spacing: 3) {
                            ForEach(Array(edits.enumerated()), id: \.offset) { _, h in
                                Text("• \(h)").font(.caption2).lineLimit(2)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                GroupBox("保存履歴") {
                    let saves = Array(appState.historyRecords.filter { $0.contains("保存") || $0.contains("書き出し") }.prefix(5))
                    if saves.isEmpty {
                        Text("直近保存: \(fileModifiedDateString(at: appState.currentProjectPath))").font(.caption2).foregroundColor(.secondary)
                    } else {
                        VStack(alignment: .leading, spacing: 3) {
                            ForEach(Array(saves.enumerated()), id: \.offset) { _, s in
                                Text("• \(s)").font(.caption2).lineLimit(2)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                GroupBox("バックアップ履歴") {
                    let oldDir = paths.baseAppOldProjectDir("MovieMaker")
                    let backups = (try? FileManager.default.contentsOfDirectory(atPath: oldDir))?.filter { !$0.hasPrefix(".") }.sorted().reversed() ?? []
                    if backups.isEmpty {
                        Text("バックアップファイルなし (\(oldDir))").font(.caption2).foregroundColor(.secondary).lineLimit(2)
                    } else {
                        VStack(alignment: .leading, spacing: 3) {
                            ForEach(Array(backups.prefix(5)), id: \.self) { b in
                                Text("• \(b)").font(.caption2).lineLimit(1)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(10)
        }
    }

    private var movieBrowserPanel: some View {
        V3PaidTemplateGateView(software: .movieMaker, templateTitle: "ブラウザ") {
            VStack(spacing: 8) {
                HStack {
                    Text("埋め込みブラウザ（DL素材は素材一覧へ自動追加）").font(.caption.bold())
                    Spacer()
                    Button("Browzerで全画面開く↗️") { coordinator.open(.browzer) }.buttonStyle(.bordered).controlSize(.small)
                }
                BrowserWebRepresentable(url: URL(string: "https://www.nanndemoya.net/top")!)
            }
            .padding(8)
        }
    }

    private var movieManualPanel: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text("取扱説明書（ムービーメーカー）").font(.headline)
                Text("・横長(16:9) / 縦長(9:16) / 正方形(1:1) 編集対応\n・タイムライン編集・トリミング・分割・再生成\n・倍速再生(2倍速以上ミュート) / 逆再生(ミュート)\n・内蔵カメラ(外/内)＆外部機器からの新規撮影\n・拡張子プラン(無料/100/200/300円)書き出し対応")
                    .font(.caption)
                Button("完全版マニュアルを開く") {
                    coordinator.openDocument(relativePath: nil, title: "Toho-Studio \(V3StudioCoordinator.displayVersion) 取扱説明書")
                }.buttonStyle(.borderedProminent)
            }
            .padding(12)
        }
    }

    private var moviePaidFeaturesPanel: some View {
        V3PaidTemplateGateView(software: .movieMaker, templateTitle: "有料機能一覧 (TohoAIStudio)") {
            VStack(alignment: .leading, spacing: 10) {
                Text("TohoAIStudio クイック連携").font(.headline)
                Button("AIチャットを開く") { coordinator.open(.tohoAIStudio) }.buttonStyle(.borderedProminent)
                Button("AI画像・動画・音声生成へ") { coordinator.open(.tohoAIStudio) }.buttonStyle(.bordered)
                Button("FinalCutPro / PremierePro 拡張管理") { coordinator.openPaidApp(category: .appExtension) }.buttonStyle(.bordered)
                Spacer()
            }
            .padding(12)
        }
    }

    private var movieStorePanel: some View {
        V3PaidTemplateGateView(software: .movieMaker, templateTitle: "ストア") {
            VStack(alignment: .leading, spacing: 10) {
                Text("TohoStudio ストア（動画素材・追加エフェクト）").font(.headline)
                Button("ストアをメイン画面で開く↗️") { coordinator.open(.store) }.buttonStyle(.borderedProminent)
                Spacer()
            }
            .padding(12)
        }
    }

    private var moviePaidFeaturesWithStorePanel: some View {
        V3PaidTemplateGateView(software: .movieMaker, templateTitle: "有料機能一覧（ストア対応）") {
            VStack(alignment: .leading, spacing: 10) {
                Text("TohoAIStudio / ストア統合パネル").font(.headline)
                Button("TohoAIStudio を開く") { coordinator.open(.tohoAIStudio) }.buttonStyle(.borderedProminent)
                Button("ストアを開く↗️") { coordinator.open(.store) }.buttonStyle(.bordered)
                Button("FinalCutPro / PremierePro 拡張管理") { coordinator.openPaidApp(category: .appExtension) }.buttonStyle(.bordered)
                Spacer()
            }
            .padding(12)
        }
    }

    private var usedAssetsTableView: some View {
        let usedEntries: [(material: MaterialItem, sceneNumbers: [Int])] = appState.materials.compactMap { m in
            let hits = appState.movieScenes.enumerated().compactMap { idx, sc -> Int? in
                if sc.characterName.contains(m.title) ||
                    sc.backgroundName.contains(m.title) ||
                    (sc.bgmName?.contains(m.title) ?? false) ||
                    (sc.seName?.contains(m.title) ?? false) ||
                    (sc.characterImagePath == m.filePath && !m.filePath.isEmpty) ||
                    (sc.backgroundImagePath == m.filePath && !m.filePath.isEmpty) {
                    return idx + 1
                }
                return nil
            }
            return hits.isEmpty ? nil : (m, hits)
        }

        return VStack(alignment: .leading, spacing: 6) {
            Text("使用素材の一覧 (\(usedEntries.count)件)").font(.headline)
            HStack {
                Text("素材名").bold()
                Spacer()
                Text("種別 / 組み入れ日 / 使用回数 / 使用シーン").foregroundColor(.secondary)
            }.font(.caption2).padding(.horizontal, 6)
            if usedEntries.isEmpty {
                Text("現在のシーンで使用されている素材はまだありません。")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .padding(12)
                Spacer()
            } else {
                List(usedEntries, id: \.material.id) { entry in
                    let sceneList = entry.sceneNumbers.map { "#\($0)" }.joined(separator: ", ")
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(entry.material.title).font(.caption.bold())
                            Spacer()
                            Text("\(entry.material.type) | 使用\(entry.sceneNumbers.count)回")
                                .font(.caption2).foregroundColor(.secondary)
                        }
                        HStack {
                            Text("組み入れ日: \(fileModifiedDateString(at: entry.material.filePath))")
                            Spacer()
                            Text("使用シーン: \(sceneList)")
                        }
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    }
                }
            }
        }
        .padding(8)
    }

    private var allScenesTableView: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("全シーン一覧 (\(appState.movieScenes.count)件)").font(.headline)
            List(Array(appState.movieScenes.enumerated()), id: \.offset) { idx, scene in
                let media = MovieSceneMediaResolver.resolve(scene: scene, index: idx, appState: appState)
                HStack(spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 4).fill(Color.black.opacity(0.8))
                        if let img = media.slideImage ?? media.bgImage ?? media.charImage {
                            Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
                        } else {
                            Image(systemName: "film").font(.caption).foregroundColor(.secondary)
                        }
                    }
                    .frame(width: 52, height: 32)
                    .clipped()
                    .cornerRadius(4)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text("#\(idx + 1) \(scene.voiceCharacter ?? scene.characterName)").font(.caption.bold())
                            Spacer()
                            Text(String(format: "%.1fs", scene.duration)).font(.caption2.monospacedDigit()).foregroundColor(.secondary)
                            if let anim = scene.animationName, !anim.isEmpty, anim != "なし" {
                                Text(anim).font(.caption2).foregroundColor(.purple)
                            }
                        }
                        Text(scene.telop).font(.caption2).lineLimit(1)
                        Text("BGM: \(scene.bgmName ?? "なし") / SE: \(scene.seName ?? "なし")").font(.caption2).foregroundColor(.secondary)
                    }
                }
                .padding(.vertical, 2)
                .background(appState.selectedSceneIndex == idx ? Color.accentColor.opacity(0.15) : Color.clear)
                .cornerRadius(4)
                .contentShape(Rectangle())
                .onTapGesture {
                    appState.selectedSceneIndex = idx
                    appState.seekMoviePlayback(to: appState.sceneStartTime(at: idx) + 0.001)
                }
            }
        }
        .padding(8)
    }

    private var basicFeaturesView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text("基本機能一覧 (MovieMaker \(V3StudioCoordinator.displayVersion))").font(.headline)
                Text("・動画作成 / タイムライン編集 / トリミング / 分割\n・書き出し対応拡張子: \(entitlements.activeExtensionTier.movieExtensions.joined(separator: ", "))\n・新規撮影 (内蔵カメラ外/内・外部機器)\n・パッケージ保存 (.tsmm)\n・FinalCutPro / AdobePremierePro 拡張対応")
                    .font(.caption)
                HStack(spacing: 8) {
                    Button("スライド読込") {
                        if !appState.slides.isEmpty {
                            appState.importCurrentSlides(to: .movieMaker)
                            appState.resolveMovieScenesMedia()
                            coordinator.showToast("現在のスライドをタイムラインへ反映しました")
                        } else {
                            screen = .pickSlideScenario
                        }
                    }.buttonStyle(.bordered)
                    Button("音声自動割当") {
                        let res = appState.assignAudioFromSoundMaker(url: nil, autoFitDuration: autoFitDurationWithVoice)
                        coordinator.showToast(res.message)
                    }.buttonStyle(.bordered)
                }
                Button("書き出しを実行 (cmd+f+e)") { appState.activeModal = .fileExport }
                    .buttonStyle(.borderedProminent)
            }
            .padding(12)
        }
    }

    // MARK: - Playback Bar with Right-Click Context Menus (Slide 13, 26, 31)

    private var movieV3PlaybackBar: some View {
        HStack(spacing: 12) {
            Button(action: { appState.jumpToScene(offset: -1) }) {
                Image(systemName: "backward.fill")
            }
            .contextMenu {
                ForEach([1.5, 2.0, 3.0, 5.0, 10.0], id: \.self) { spd in
                    Button("\(spd, specifier: "%.1f")倍速戻し (ミュート)") {
                        appState.isReversePlayback = true
                        appState.playbackSpeed = spd
                        if !appState.isPlaying { appState.startMoviePlayback() }
                        coordinator.showToast("\(spd)倍速戻し (逆再生は音声ミュート)")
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

            Button(action: {
                if appState.isPlaying { appState.stopMoviePlayback() } else { appState.startMoviePlayback() }
            }) {
                Image(systemName: appState.isPlaying ? "pause.fill" : "play.fill")
            }
            .contextMenu {
                Button("再生") { appState.startMoviePlayback() }
                Button("一時停止") { appState.stopMoviePlayback() }
                Button("停止 (先頭へ戻す)") { appState.stopMoviePlayback(); appState.seekMoviePlayback(to: 0) }
                Divider()
                Button(appState.isLoopSingleScene ? "✓ 1シーンループ再生" : "1シーンループ再生") { appState.isLoopSingleScene.toggle() }
                Button(appState.isLooping ? "✓ 全シーンループ再生" : "全シーンループ再生") { appState.isLooping.toggle() }
                Button(appState.isDebugPlayback ? "✓ デバック再生" : "デバック再生") { appState.isDebugPlayback.toggle() }
                Button(appState.isShufflePlayback ? "✓ シーンシャッフル再生" : "シーンシャッフル再生") { appState.isShufflePlayback.toggle() }
                Divider()
                Button("全画面再生の開始") { appState.enterMovieFullScreenPlayback(startPlaying: true) }
                Button("全画面再生の終了") { appState.exitMovieFullScreenPlayback() }
                Button(appState.isPlaybackBarPinned ? "✓ 全画面再生バー固定表示" : "全画面再生バー固定表示") { appState.isPlaybackBarPinned.toggle() }
            }

            Button(action: { appState.jumpToScene(offset: 1) }) {
                Image(systemName: "forward.fill")
            }
            .contextMenu {
                ForEach([1.5, 2.0, 3.0, 5.0, 10.0], id: \.self) { spd in
                    Button("\(spd, specifier: "%.1f")倍速送り\(spd >= 2.0 ? " (音声ミュート)" : "")") {
                        appState.isReversePlayback = false
                        appState.playbackSpeed = spd
                        if !appState.isPlaying { appState.startMoviePlayback() }
                        coordinator.showToast("\(spd)倍速再生を設定しました\(spd >= 2.0 ? "（2倍速以上は音声処理スキップ）" : "")")
                    }
                }
                Divider()
                Button("10秒送り") { appState.seekMoviePlayback(to: min(appState.movieTotalDuration, appState.currentTime + 10)) }
                Button("1シーン送り") { appState.jumpToScene(offset: 1) }
                Button("5シーン送り") { appState.jumpToScene(offset: 5) }
                Button("10シーン送り") { appState.jumpToScene(offset: 10) }
            }

            // Working scrub/seek slider synced with AppState
            Slider(
                value: Binding(
                    get: { min(appState.currentTime, appState.movieTotalDuration) },
                    set: { appState.seekMoviePlayback(to: $0) }
                ),
                in: 0...max(appState.movieTotalDuration, 0.1)
            )
            .frame(minWidth: 160, maxWidth: .infinity)

            // Underlined Playback Time toggling Remaining vs Total
            Button(action: { showRemainingTime.toggle() }) {
                let rem = max(0, appState.movieTotalDuration - appState.currentTime)
                Text(showRemainingTime
                     ? String(format: "残り %.1fs", rem)
                     : String(format: "%.1fs / %.1fs", appState.currentTime, appState.movieTotalDuration))
                    .underline()
                    .font(.caption.monospacedDigit())
            }
            .buttonStyle(.plain)
            .help("クリックで残り時間と全体時間を切り替え")

            if appState.playbackSpeed != 1.0 || appState.isReversePlayback {
                Text("\(appState.isReversePlayback ? "◀" : "▶") \(appState.playbackSpeed, specifier: "%.1f")x\(appState.playbackSpeed >= 2.0 || appState.isReversePlayback ? " (Mute)" : "")")
                    .font(.caption2.bold())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.orange.opacity(0.2))
                    .cornerRadius(4)
            }

            Button("全画面再生") { appState.enterMovieFullScreenPlayback(startPlaying: true) }
                .buttonStyle(.bordered)
                .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(Color(NSColor.controlBackgroundColor))
    }

    // MARK: - Slide 10: ムービーメーカーオプション画面

    private var movieOptionsSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("ムービーメーカーの設定 — オプション").font(.title2.bold())
                Spacer()
                Button("閉じる") { isShowingOptionsModal = false }.buttonStyle(.borderedProminent)
            }
            Divider()

            Form {
                Section("デフォルトの入出力") {
                    Picker("動画入力", selection: $videoInputMode) {
                        ForEach(["デフォルト", "内蔵", "外部機器"], id: \.self) { Text($0) }
                    }.onChange(of: videoInputMode) { UserDefaults.standard.set($0, forKey: "TohoStudio_V3_MM_VideoIn") }
                    Picker("音声入力", selection: $audioInputMode) {
                        ForEach(["デフォルト", "内蔵", "外部機器"], id: \.self) { Text($0) }
                    }.onChange(of: audioInputMode) { UserDefaults.standard.set($0, forKey: "TohoStudio_V3_MM_AudioIn") }
                    Picker("動画出力", selection: $videoOutputMode) {
                        ForEach(["デフォルト", "内蔵", "外部機器"], id: \.self) { Text($0) }
                    }.onChange(of: videoOutputMode) { UserDefaults.standard.set($0, forKey: "TohoStudio_V3_MM_VideoOut") }
                    Picker("音声出力", selection: $audioOutputMode) {
                        ForEach(["デフォルト", "内蔵", "外部機器"], id: \.self) { Text($0) }
                    }.onChange(of: audioOutputMode) { UserDefaults.standard.set($0, forKey: "TohoStudio_V3_MM_AudioOut") }
                }

                Section("有料機能スイッチ（PaidApp で管理）") {
                    LabeledContent("対応拡張子", value: entitlements.activeExtensionTier.rawValue)
                    LabeledContent("FinalCutPro", value: entitlements.hasAppExtension(software: .movieMaker, feature: "FinalCutPro") ? "オン" : "オフ")
                    LabeledContent("AdobePremierePro", value: entitlements.hasAppExtension(software: .movieMaker, feature: "AdobePremierePro") ? "オン" : "オフ")
                    LabeledContent("独自機能＆リモートサポート", value: entitlements.hasOriginalSwitch(for: .movieMaker) ? "オン" : "オフ")
                    Button("PaidApp で変更する↗️") {
                        isShowingOptionsModal = false
                        coordinator.openPaidApp(category: .appExtension)
                    }
                }

                Section("保存先を変更") {
                    Picker("保存先", selection: Binding(
                        get: { coordinator.saveDestination(for: .movieMaker) },
                        set: { coordinator.setSaveDestination($0, for: .movieMaker) }
                    )) {
                        Text("ローカル (Application/Software/MovieMaker/Project)").tag(V3SaveDestination.local)
                        Text("Googleアカウント").tag(V3SaveDestination.google)
                        Text("NanndemoyaCloud").tag(V3SaveDestination.nanndemoyaCloud)
                    }
                }

                Section("任意広告表示の設定") {
                    Picker("表示モード", selection: Binding(
                        get: { coordinator.optionalAdMode(for: .movieMaker) },
                        set: { coordinator.setOptionalAdMode($0, for: .movieMaker) }
                    )) {
                        ForEach(V3OptionalAdMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                }
            }
            .formStyle(.grouped)

            HStack {
                Button("デフォルト入出力をリセット") {
                    videoInputMode = "デフォルト"; audioInputMode = "デフォルト"
                    videoOutputMode = "デフォルト"; audioOutputMode = "デフォルト"
                    coordinator.showToast("デフォルトの入出力設定をリセットしました")
                }.buttonStyle(.bordered)
                Button("全てリセット", role: .destructive) {
                    videoInputMode = "デフォルト"; audioInputMode = "デフォルト"
                    videoOutputMode = "デフォルト"; audioOutputMode = "デフォルト"
                    coordinator.setSaveDestination(.local, for: .movieMaker)
                    coordinator.setOptionalAdMode(.hidden, for: .movieMaker)
                }
                Spacer()
            }

            V3AdFrameBanner(slotLabel: "広告枠", adType: .processing)
        }
        .padding(20)
        .frame(minWidth: 580, minHeight: 540)
    }

    private var cameraCaptureSheet: some View {
        VStack(spacing: 16) {
            Text("新規撮影 (MovieMaker \(V3StudioCoordinator.displayVersion))").font(.title2.bold())
            Picker("カメラ機器", selection: $cameraSource) {
                Text("内蔵カメラ (外)").tag("内蔵カメラ (外)")
                Text("内蔵カメラ (内)").tag("内蔵カメラ (内)")
                Text("外部機器 (USB/HDMIキャプチャ)").tag("外部機器")
            }
            .pickerStyle(.segmented)
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.black.opacity(0.85))
                .frame(height: 220)
                .overlay(
                    VStack(spacing: 8) {
                        Image(systemName: "video.fill").font(.largeTitle).foregroundColor(.white)
                        Text("カメラプレビュー待機中: \(cameraSource)").foregroundColor(.white)
                    }
                )
            HStack {
                Button("閉じる") { isShowingCameraCaptureSheet = false }.buttonStyle(.bordered)
                Spacer()
                Button("撮影して素材スタジオへ保存") {
                    coordinator.showToast("\(cameraSource) からの撮影クリップを素材スタジオへ登録しました")
                    isShowingCameraCaptureSheet = false
                }.buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(minWidth: 520)
    }

    private func beginLoadFile(path: String, sourceLabel: String) {
        screen = .loading((path as NSString).lastPathComponent)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            let ext = (path as NSString).pathExtension.lowercased()
            if ext == "key" || ext == "pptx" || ext == "tsssm" || ext == "tspm" {
                SlideRecognitionService.shared.loadAndRecognizeSlides(filePath: path) { _ in
                    screen = .editor
                }
            } else if ext == "tsmm" || ext == "tsvm" || ext == "json" {
                _ = appState.loadProjectFile(at: path, for: .movieMaker)
                screen = .editor
            } else {
                let fileName = (path as NSString).lastPathComponent
                appState.currentProjectName = fileName
                appState.movieScenes.append(MovieScene(
                    title: fileName,
                    duration: 5.0,
                    slideTitle: fileName,
                    backgroundName: fileName,
                    characterName: "なし",
                    telop: ""
                ))
                coordinator.showToast("\(sourceLabel)から「\(fileName)」を読み込みました")
                screen = .editor
            }
        }
    }
}
