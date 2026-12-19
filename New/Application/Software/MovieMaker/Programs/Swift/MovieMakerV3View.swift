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
    @State private var isShowingOptionsModal: Bool = false
    @State private var isShowingCameraCaptureSheet: Bool = false
    @State private var showRemainingTime: Bool = false
    @State private var isPlaybackBarPinned: Bool = false
    @State private var playbackRate: Double = 1.0
    @State private var isLoopSingleScene: Bool = false
    @State private var isLoopAllScenes: Bool = false
    @State private var isDebugPlayback: Bool = false
    @State private var isShufflePlayback: Bool = false
    @State private var isReversePlayback: Bool = false

    // Options state (MovieMaker.key Slide 10)
    @State private var videoInputMode: String = "デフォルト"
    @State private var audioInputMode: String = "デフォルト"
    @State private var videoOutputMode: String = "デフォルト"
    @State private var audioOutputMode: String = "デフォルト"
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

    // MARK: - Slide 4: ムービーメーカーホーム画面

    private var movieHomeScreen: some View {
        VStack(spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("ムービーメーカーホーム画面")
                        .font(.largeTitle.bold())
                    Text("いずれかを選択 — 拡張子プラン: \(entitlements.activeExtensionTier.rawValue) (\(entitlements.activeExtensionTier.movieExtensions.joined(separator: ", ")))")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                Spacer()
                AppLogoView(size: 48, cornerRadius: 10)
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                homeActionCard(
                    title: "スライド＆シナリオメーカーから読み込み",
                    subtitle: "Application/Software/Slides&ScenarioMaker/Project から読み込み",
                    icon: "doc.richtext.fill",
                    color: .teal
                ) { screen = .pickSlideScenario }

                homeActionCard(
                    title: "素材スタジオから読み込み",
                    subtitle: "Application/Software/AssetStudio/Asset の動画素材を読み込み",
                    icon: "folder.badge.gearshape",
                    color: .indigo
                ) { screen = .pickAsset }

                homeActionCard(
                    title: "既存ファイルの読み込み",
                    subtitle: "Application/Software/MovieMaker/Project (.tsmm / .tsvm) を開く",
                    icon: "film.stack",
                    color: .blue
                ) { screen = .pickProject }

                homeActionCard(
                    title: "空のファイルを作成",
                    subtitle: "タイムラインに何も入れずに、編集ファイルを１から作成します。",
                    icon: "plus.rectangle.on.folder",
                    color: .green
                ) {
                    appState.currentProjectName = "新規ムービープロジェクト.tsmm"
                    screen = .editor
                }

                homeActionCard(
                    title: "ストアを起動",
                    subtitle: "有料機能の購入とインストールが出来ます。",
                    icon: "bag.fill",
                    color: .orange
                ) { coordinator.open(.store) }

                homeActionCard(
                    title: "オブションを開く",
                    subtitle: "入出力・有料機能スイッチ・保存先・任意広告の設定",
                    icon: "gearshape.fill",
                    color: .purple
                ) { isShowingOptionsModal = true }
            }

            HStack {
                Button(action: { coordinator.returnToAppTop() }) {
                    Label("トップに戻る（アプリトップを表示します。）", systemImage: "square.grid.2x2")
                }
                .buttonStyle(.bordered)
                Spacer()
                Button(action: { screen = .editor }) {
                    Label("現在の編集画面へ直接移動", systemImage: "arrow.right.circle.fill")
                }
                .buttonStyle(.borderedProminent)
            }

            Spacer()
            V3AdFrameBanner(slotLabel: "広告枠", adType: .processing)
        }
        .padding(24)
    }

    // MARK: - Editor Screen (3 Aspect Ratios + Templates + Quick Toolbar + Edit Bar + Playback Bar)

    private var movieEditorScreen: some View {
        VStack(spacing: 0) {
            V3QuickToolbarBar(
                title: "TohoStudio ムービーメーカー v3.0.0",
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

            // Aspect Ratio + Template Selector + Edit Bar + Camera Capture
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
                    appState.videoAspectRatioPreset = newAspect.rawValue
                }

                Picker("レイアウト", selection: $activeTemplate) {
                    ForEach(MovieMakerV3Template.available(for: aspectRatio)) { tpl in
                        Text(tpl.rawValue).tag(tpl)
                    }
                }
                .frame(maxWidth: 320)

                Divider().frame(height: 18)

                // Edit Bar (MovieMaker.key Slide 9)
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
            .background(Color(NSColor.windowBackgroundColor))

            Divider()

            if activeTemplate == .template4Fullscreen {
                MovieFullScreenPlayerView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HSplitView {
                    // Main Real v2.9.5 MovieMaker Timeline & Preview Canvas
                    MovieMakerView()
                        .frame(minWidth: 620, maxWidth: .infinity, maxHeight: .infinity)

                    // v3.0.0 Keynote Template Auxiliary Panel
                    movieAuxiliaryPanel
                        .frame(minWidth: 280, idealWidth: 340, maxWidth: 460)
                }
            }

            Divider()
            // v3.0.0 Playback Bar with Full Right-Click Context Menus (Slide 13, 26, 31)
            if isPlaybackBarPinned {
                movieV3PlaybackBar
            } else {
                HStack {
                    Button("再生バーを表示") { isPlaybackBarPinned = true }
                        .buttonStyle(.bordered).controlSize(.mini)
                    Spacer()
                }
                .padding(.horizontal, 14).padding(.vertical, 4)
            }
        }
    }

    @ViewBuilder
    private var movieAuxiliaryPanel: some View {
        switch activeTemplate {
        case .template1AssetsInfo:
            VStack(alignment: .leading, spacing: 10) {
                Text("素材スタジオ (AssetStudio/Asset)").font(.headline)
                List(appState.materials) { mat in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(mat.title).font(.caption.bold())
                        Text("\(mat.type) / \(mat.category) — \(mat.filePath)").font(.caption2).foregroundColor(.secondary).lineLimit(1)
                    }
                }
                Divider()
                Text("選択されている素材情報").font(.subheadline.bold())
                if let firstMat = appState.materials.first {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("ファイル名: \(firstMat.title)")
                        Text("作成者: \(NanndemoyaWebKitBridge.shared.receivedProfile?.name ?? "zuyasi")")
                        Text("カテゴリ / 形式: \(firstMat.type) / \(firstMat.category)")
                        Text("パス: \(firstMat.filePath)").lineLimit(1)
                    }
                    .font(.caption2).foregroundColor(.secondary)
                } else {
                    Text("素材を選択してください（ファイル名 / 作成者 / 共有履歴 / 最終更新日時 / ファイル形式）")
                        .font(.caption2).foregroundColor(.secondary)
                }
            }
            .padding(10)

        case .template2SceneFileInfo:
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    GroupBox("選択されているシーン情報") {
                        if appState.movieScenes.indices.contains(appState.selectedSceneIndex) {
                            let s = appState.movieScenes[appState.selectedSceneIndex]
                            VStack(alignment: .leading, spacing: 4) {
                                Text("シーン番号: #\(appState.selectedSceneIndex + 1)")
                                Text(String(format: "再生時間: %.2f秒", s.duration))
                                Text("話者: \(s.voiceCharacter ?? s.characterName)")
                                Text("テロップ: \(s.telop)")
                                Text("背景画像: \(s.backgroundName)")
                                Text("キャラクター・立ち絵: \(s.characterName)")
                                Text("BGM: \(s.bgmName ?? "なし") / SE: \(s.seName ?? "なし")")
                            }
                            .font(.caption)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            Text("シーン未選択").font(.caption).foregroundColor(.secondary)
                        }
                    }
                    GroupBox("編集ファイル情報") {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("ファイル名: \(appState.currentProjectName)")
                            Text("保存先: \(coordinator.saveDestination(for: .movieMaker).rawValue)")
                            Text("作成者: \(NanndemoyaWebKitBridge.shared.receivedProfile?.name ?? "zuyasi")")
                            Text("旧版(Old): \(paths.baseAppOldProjectDir("MovieMaker"))")
                        }
                        .font(.caption)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(10)
            }

        case .template3OptionalAd:
            if aspectRatio == .landscape {
                V3OptionalAdSlotView(destination: .movieMaker, title: "任意広告")
                    .padding(10)
            } else {
                VStack(spacing: 10) {
                    V3OptionalAdSlotView(destination: .movieMaker, title: "任意広告枠１")
                    V3OptionalAdSlotView(destination: .movieMaker, title: "任意広告枠２")
                }
                .padding(10)
            }

        case .templateAUsedAssets:
            usedAssetsTableView

        case .templateBBrowser:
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

        case .templateCAllScenes:
            allScenesTableView

        case .templateDManual:
            VStack(alignment: .leading, spacing: 8) {
                Text("取扱説明書（ムービーメーカー）").font(.headline)
                Text("・横長(16:9) / 縦長(9:16) / 正方形(1:1) 編集対応\n・タイムライン編集・トリミング・分割・再生成\n・倍速再生(2倍速以上ミュート) / 逆再生(ミュート)\n・内蔵カメラ(外/内)＆外部機器からの新規撮影\n・拡張子プラン(無料/100/200/300円)書き出し対応")
                    .font(.caption)
                Button("完全版マニュアルを開く") {
                    coordinator.openDocument(relativePath: nil, title: "Toho-Studio v3.0.0 取扱説明書")
                }.buttonStyle(.borderedProminent)
                Spacer()
            }
            .padding(12)

        case .templateEBasicFeatures:
            basicFeaturesView

        case .templateFPaidFeatures:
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

        case .templateGStore:
            V3PaidTemplateGateView(software: .movieMaker, templateTitle: "ストア") {
                VStack(spacing: 10) {
                    Text("TohoStudio ストア（動画素材・追加エフェクト）").font(.headline)
                    Button("ストアをメイン画面で開く↗️") { coordinator.open(.store) }.buttonStyle(.borderedProminent)
                    Spacer()
                }
                .padding(12)
            }

        case .template5AssetsAndScenes:
            VSplitView {
                usedAssetsTableView
                allScenesTableView
            }

        case .template6ManualAndBasic:
            VSplitView {
                VStack(alignment: .leading) {
                    Text("取扱説明書（ムービーメーカー）").font(.headline)
                    Button("取扱説明書を開く") { coordinator.openDocument(relativePath: nil, title: "取扱説明書") }
                }.padding(10)
                basicFeaturesView
            }

        case .template7BrowserAndPaid:
            V3PaidTemplateGateView(software: .movieMaker, templateTitle: "ブラウザ＆有料機能一覧") {
                VStack(spacing: 10) {
                    Text("ブラウザ / TohoAIStudio / ストア統合パネル").font(.headline)
                    HStack {
                        Button("Browzer") { coordinator.open(.browzer) }
                        Button("TohoAIStudio") { coordinator.open(.tohoAIStudio) }
                        Button("ストア") { coordinator.open(.store) }
                    }.buttonStyle(.borderedProminent)
                    Spacer()
                }.padding(12)
            }

        case .template4Fullscreen:
            EmptyView()
        }
    }

    private var usedAssetsTableView: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("使用素材の一覧").font(.headline)
            HStack {
                Text("素材名").bold()
                Spacer()
                Text("種別 / 組み入れ日 / 使用回数 / 使用シーン").foregroundColor(.secondary)
            }.font(.caption2).padding(.horizontal, 6)
            List(appState.materials) { m in
                let sceneHits = appState.movieScenes.filter {
                    $0.characterName.contains(m.title) || $0.backgroundName.contains(m.title) || ($0.bgmName?.contains(m.title) ?? false) || ($0.seName?.contains(m.title) ?? false)
                }.count
                HStack {
                    Text(m.title).font(.caption.bold())
                    Spacer()
                    Text("\(m.type) | 使用\(max(1, sceneHits))回 | シーン\(sceneHits > 0 ? "1〜\(sceneHits)" : "全体")")
                        .font(.caption2).foregroundColor(.secondary)
                }
            }
        }
        .padding(8)
    }

    private var allScenesTableView: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("全シーン一覧 (\(appState.movieScenes.count)件)").font(.headline)
            List(Array(appState.movieScenes.enumerated()), id: \.offset) { idx, scene in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text("#\(idx + 1) \(scene.characterName)").font(.caption.bold())
                        Spacer()
                        if let anim = scene.animationName, !anim.isEmpty, anim != "なし" {
                            Text(anim).font(.caption2).foregroundColor(.purple)
                        }
                    }
                    Text(scene.telop).font(.caption2).lineLimit(2)
                    Text("BGM: \(scene.bgmName ?? "なし") / SE: \(scene.seName ?? "なし")").font(.caption2).foregroundColor(.secondary)
                }
                .contentShape(Rectangle())
                .onTapGesture { appState.selectedSceneIndex = idx }
            }
        }
        .padding(8)
    }

    private var basicFeaturesView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text("基本機能一覧 (MovieMaker v3.0.0)").font(.headline)
                Text("・動画作成 / タイムライン編集 / トリミング / 分割\n・書き出し対応拡張子: \(entitlements.activeExtensionTier.movieExtensions.joined(separator: ", "))\n・新規撮影 (内蔵カメラ外/内・外部機器)\n・パッケージ保存 (.tsmm / .tsvm)\n・FinalCutPro / AdobePremirePro 拡張対応")
                    .font(.caption)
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
                        isReversePlayback = true
                        playbackRate = spd
                        coordinator.showToast("\(spd)倍速戻し (逆再生は音声ミュート)")
                    }
                }
                Divider()
                Button("10秒戻し") { appState.seekMoviePlayback(to: max(0, appState.currentTime - 10)) }
                Button("1シーン戻し") { appState.jumpToScene(offset: -1) }
                Button("5シーン戻し") { appState.jumpToScene(offset: -5) }
                Button("10シーン戻し") { appState.jumpToScene(offset: -10) }
                Button("最初から再生") { appState.seekMoviePlayback(to: 0) }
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
                Button(isLoopSingleScene ? "✓ 1シーンループ再生" : "1シーンループ再生") { isLoopSingleScene.toggle() }
                Button(isLoopAllScenes ? "✓ 全シーンループ再生" : "全シーンループ再生") { isLoopAllScenes.toggle() }
                Button(isDebugPlayback ? "✓ デバック再生" : "デバック再生") { isDebugPlayback.toggle() }
                Button(isShufflePlayback ? "✓ シーンシャッフル再生" : "シーンシャッフル再生") { isShufflePlayback.toggle() }
                Divider()
                Button("全画面再生の開始") { appState.enterMovieFullScreenPlayback(startPlaying: true) }
                Button("全画面再生の終了") { appState.exitMovieFullScreenPlayback() }
                Button(isPlaybackBarPinned ? "✓ 再生バー固定表示" : "再生バー固定表示") { isPlaybackBarPinned.toggle() }
            }

            Button(action: { appState.jumpToScene(offset: 1) }) {
                Image(systemName: "forward.fill")
            }
            .contextMenu {
                ForEach([1.5, 2.0, 3.0, 5.0, 10.0], id: \.self) { spd in
                    Button("\(spd, specifier: "%.1f")倍速送り\(spd >= 2.0 ? " (音声ミュート)" : "")") {
                        isReversePlayback = false
                        playbackRate = spd
                        coordinator.showToast("\(spd)倍速再生を設定しました\(spd >= 2.0 ? "（2倍速以上は音声処理スキップ）" : "")")
                    }
                }
                Divider()
                Button("10秒送り") { appState.seekMoviePlayback(to: appState.currentTime + 10) }
                Button("1シーン送り") { appState.jumpToScene(offset: 1) }
                Button("5シーン送り") { appState.jumpToScene(offset: 5) }
                Button("10シーン送り") { appState.jumpToScene(offset: 10) }
            }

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

            if playbackRate != 1.0 || isReversePlayback {
                Text("\(isReversePlayback ? "◀" : "▶") \(playbackRate, specifier: "%.1f")x\(playbackRate >= 2.0 || isReversePlayback ? " (Mute)" : "")")
                    .font(.caption2.bold())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.orange.opacity(0.2))
                    .cornerRadius(4)
            }

            Spacer()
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
                    }
                    Picker("音声入力", selection: $audioInputMode) {
                        ForEach(["デフォルト", "内蔵", "外部機器"], id: \.self) { Text($0) }
                    }
                    Picker("動画出力", selection: $videoOutputMode) {
                        ForEach(["デフォルト", "内蔵", "外部機器"], id: \.self) { Text($0) }
                    }
                    Picker("音声出力", selection: $audioOutputMode) {
                        ForEach(["デフォルト", "内蔵", "外部機器"], id: \.self) { Text($0) }
                    }
                }

                Section("有料機能スイッチ（PaidApp で管理）") {
                    LabeledContent("対応拡張子", value: entitlements.activeExtensionTier.rawValue)
                    LabeledContent("FinalCutPro", value: entitlements.hasAppExtension(software: .movieMaker, feature: "FinalCutPro") ? "オン" : "オフ")
                    LabeledContent("AdobePremirePro", value: entitlements.hasAppExtension(software: .movieMaker, feature: "AdobePremirePro") ? "オン" : "オフ")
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
            Text("新規撮影 (MovieMaker v3.0.0)").font(.title2.bold())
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
            if path.lowercased().hasSuffix(".key") {
                SlideRecognitionService.shared.loadAndRecognizeSlides(filePath: path) { _ in
                    screen = .editor
                }
            } else {
                appState.currentProjectName = (path as NSString).lastPathComponent
                screen = .editor
            }
        }
    }

    private func homeActionCard(title: String, subtitle: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.title2)
                    .foregroundColor(color)
                    .frame(width: 44, height: 44)
                    .background(color.opacity(0.14))
                    .cornerRadius(10)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.headline).foregroundColor(.primary)
                    Text(subtitle).font(.caption).foregroundColor(.secondary).lineLimit(2)
                }
                Spacer()
            }
            .padding(14)
            .background(Color(NSColor.controlBackgroundColor))
            .cornerRadius(12)
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(color.opacity(0.25), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}
