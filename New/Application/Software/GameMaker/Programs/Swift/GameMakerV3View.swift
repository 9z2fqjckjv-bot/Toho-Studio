import Foundation
import SwiftUI
import AppKit
import WebKit
import TohoCore

// MARK: - GameMaker v3.0.0 (GameMaker.key 31 Slides + main.key Slides 58-60, 127 準拠)

public enum GameMakerV3Screen: Equatable {
    case home
    case pickAsset
    case pickProject
    case editor
}

public enum GameMakerOrientation: String, CaseIterable, Identifiable {
    case landscape = "横長 (16:9)"
    case portrait = "縦長 (9:16)"
    case square = "正方形 (1:1)"

    public var id: String { rawValue }

    public var aspectRatioValue: CGFloat {
        switch self {
        case .landscape: return 16.0 / 9.0
        case .portrait: return 9.0 / 16.0
        case .square: return 1.0
        }
    }
}

public enum GameMakerWorkspaceTab: String, CaseIterable, Identifiable {
    case blockly = "ブロックとプログラム"
    case assetStudio = "素材スタジオ"
    case optionalAd = "任意広告"
    case manual = "取扱説明書"

    public var id: String { rawValue }

    public var landscapeCode: String {
        switch self {
        case .blockly: return "1"
        case .assetStudio: return "2"
        case .optionalAd: return "3"
        case .manual: return "4"
        }
    }

    public var portraitSquareCode: String {
        switch self {
        case .blockly: return "a"
        case .assetStudio: return "b"
        case .optionalAd: return "c"
        case .manual: return "d"
        }
    }
}

public enum GameMakerInspectorTab: String, CaseIterable, Identifiable {
    case selectedObject = "選択中のオブジェクト情報"
    case selectedScene = "選択中のシーン情報"
    case objectList = "オブジェクト一覧"
    case sceneList = "シーン一覧"

    public var id: String { rawValue }

    public var codeNumber: String {
        switch self {
        case .selectedObject: return "1"
        case .selectedScene: return "2"
        case .objectList: return "3"
        case .sceneList: return "4"
        }
    }
}

public struct GameBlockItem: Identifiable, Codable, Equatable {
    public var id: UUID = UUID()
    public var category: String // イベント / 制御 / キャラクター / 変数・配列 / 関数 / サードパーティ追加ブロック
    public var blockTitle: String
    public var targetObjectName: String
    public var parameterSummary: String
    public var jsCode: String
    public var swiftCode: String

    public init(category: String, blockTitle: String, targetObjectName: String, parameterSummary: String, jsCode: String, swiftCode: String) {
        self.category = category
        self.blockTitle = blockTitle
        self.targetObjectName = targetObjectName
        self.parameterSummary = parameterSummary
        self.jsCode = jsCode
        self.swiftCode = swiftCode
    }
}

public struct GameSceneObject: Identifiable, Codable, Equatable {
    public var id: UUID = UUID()
    public var name: String
    public var kind: String // キャラクター / 背景 / オブジェクト / テロップ
    public var x: Double
    public var y: Double
    public var scale: Double
    public var visible: Bool

    public init(name: String, kind: String, x: Double = 0.5, y: Double = 0.5, scale: Double = 1.0, visible: Bool = true) {
        self.name = name
        self.kind = kind
        self.x = x
        self.y = y
        self.scale = scale
        self.visible = visible
    }
}

public struct GameMakerV3View: View {
    @ObservedObject private var appState = AppState.shared
    @ObservedObject private var coordinator = V3StudioCoordinator.shared
    @ObservedObject private var paths = TohoStudioV3Paths.shared

    @State private var screen: GameMakerV3Screen = .home
    @State private var orientation: GameMakerOrientation = .landscape // 横長 (1-4) / 縦長・正方形 (a1-d4)
    @State private var objectCategoryFilter: String = "すべて"
    @State private var advancedDevModeEnabled: Bool = false // 高度な開発機能：オフ / オン
    @State private var workspaceTab: GameMakerWorkspaceTab = .blockly
    @State private var inspectorTab: GameMakerInspectorTab = .selectedObject
    @State private var codeModeKind: String = "Blockly" // Blockly / Web (HTML/JS/CSS) / Advanced (Swift/Python)
    @State private var isPlaytestingFullscreen: Bool = false
    @State private var isRecordingPlaytest: Bool = false
    @State private var isShowingExportModal: Bool = false
    @State private var isShowingPublishModal: Bool = false

    @State private var sceneNames: [String] = ["シーン1: 博麗神社・昼", "シーン2: 紅魔館ロビー", "シーン3: 選択肢分岐イベント"]
    @State private var selectedSceneIdx: Int = 0
    @State private var objects: [GameSceneObject] = [
        GameSceneObject(name: "博麗霊夢", kind: "キャラクター", x: 0.35, y: 0.62, scale: 1.0),
        GameSceneObject(name: "霧雨魔理沙", kind: "キャラクター", x: 0.68, y: 0.62, scale: 1.0),
        GameSceneObject(name: "神社境内背景", kind: "背景", x: 0.5, y: 0.5, scale: 1.0),
        GameSceneObject(name: "会話ウィンドウ", kind: "テロップ", x: 0.5, y: 0.86, scale: 1.0)
    ]
    @State private var selectedObjectIdx: Int = 0
    @State private var assembledBlocks: [GameBlockItem] = [
        GameBlockItem(
            category: "イベント",
            blockTitle: "シーン開始時に実行",
            targetObjectName: "神社境内背景",
            parameterSummary: "フェードイン 0.5秒",
            jsCode: "scene.onStart(() => background.fadeIn(0.5));",
            swiftCode: "scene.onStart { background.fadeIn(duration: 0.5) }"
        ),
        GameBlockItem(
            category: "キャラクター",
            blockTitle: "立ち絵を表示＆セリフ再生",
            targetObjectName: "博麗霊夢",
            parameterSummary: "表情=笑顔 / セリフ=「ようこそ幻想郷へ！」",
            jsCode: "reimu.show({ expression: 'smile', say: 'ようこそ幻想郷へ！' });",
            swiftCode: "reimu.show(expression: .smile, dialogue: \"ようこそ幻想郷へ！\")"
        ),
        GameBlockItem(
            category: "制御",
            blockTitle: "選択肢分岐を表示",
            targetObjectName: "会話ウィンドウ",
            parameterSummary: "A: 紅魔館へ向かう -> シーン2 / B: 神社で休む -> シーン3",
            jsCode: "ui.choice([{ label: '紅魔館へ向かう', goto: 2 }, { label: '神社で休む', goto: 3 }]);",
            swiftCode: "ui.presentChoices([(\"紅魔館へ向かう\", 2), (\"神社で休む\", 3)])"
        )
    ]

    @State private var selectedExportEngine: String = "Godot Engine (.tscn / GDScript)"
    @State private var exportOutputMessage: String = ""

    private let blockCatalog: [(category: String, title: String, params: String, js: String, swift: String)] = [
        ("イベント", "クリック/タップ時に実行", "対象=選択オブジェクト", "obj.onTap(() => nextEvent());", "obj.onTap { nextEvent() }"),
        ("制御", "変数・配列の更新", "affection['霊夢'] += 10", "vars.affection['reimu'] += 10;", "vars.affection[\"reimu\", default: 0] += 10"),
        ("制御", "関数定義＆呼び出し", "func checkEnding()", "function checkEnding() { return vars.flag; }", "func checkEnding() -> Bool { return vars.flag }"),
        ("キャラクター", "表情・ポーズ切り替え", "表情=照れ / 移動(x+50)", "char.setPose('shy'); char.moveBy(50, 0);", "char.setPose(.shy); char.moveBy(dx: 50, dy: 0)"),
        ("サードパーティ追加ブロック", "弾幕パーティクル生成 (Store公式)", "弾数=24 / 色=#FF5588", "danmaku.spawnRing({ count: 24, color: '#FF5588' });", "danmaku.spawnRing(count: 24, color: \"#FF5588\")")
    ]

    public init() {}

    public var body: some View {
        ZStack {
            switch screen {
            case .home:
                gameHomeScreen
            case .pickAsset:
                V3DirectoryFilePickerView(
                    title: "ゲームメーカー　Asset選択画面",
                    directoryPath: paths.assetStudioAssetDir,
                    allowedExtensions: ["png", "jpg", "jpeg", "svg", "psd"],
                    onBackHome: { screen = .home },
                    onOpenFile: { path in
                        objects.append(GameSceneObject(name: (path as NSString).lastPathComponent, kind: "オブジェクト"))
                        screen = .editor
                    }
                )
            case .pickProject:
                V3DirectoryFilePickerView(
                    title: "ゲームメーカー　Project選択画面",
                    directoryPath: paths.gameMakerProjectDir,
                    allowedExtensions: ["tsgm", "json"],
                    onBackHome: { screen = .home },
                    onOpenFile: { path in
                        _ = appState.loadProjectFile(at: path, for: .gameMaker)
                        screen = .editor
                    }
                )
            case .editor:
                gameEditorScreen
            }

            if isPlaytestingFullscreen {
                fullscreenPlaytestOverlay
            }
        }
        .sheet(isPresented: $isShowingExportModal) { engineExportSheet }
        .sheet(isPresented: $isShowingPublishModal) { storePublishSheet }
        .onAppear {
            advancedDevModeEnabled = coordinator.gameMakerAdvancedDevMode
        }
    }

    // MARK: - Slide 5: ゲームメーカーホーム画面 (3カラム Keynote 準拠)

    private var gameHomeScreen: some View {
        V3SoftwareHomeShell(rightHeaderTitle: "ゲームメーカーホーム画面", adType: .processing) {
            V3KeynoteButton("素材スタジオから読み込み", color: V3KeynoteTheme.cyanButton, width: 300, height: 44) {
                screen = .pickAsset
            }
            V3KeynoteButton("既存ファイルの読み込み", color: V3KeynoteTheme.cyanButton, width: 300, height: 44) {
                screen = .pickProject
            }
            V3KeynoteButton("空のファイルを作成", color: V3KeynoteTheme.cyanButton, width: 300, height: 44) {
                appState.currentProjectName = "新規ゲーム.tsgm"
                screen = .editor
            }
            V3KeynoteButton("ストアを起動", color: V3KeynoteTheme.cyanButton, width: 300, height: 44) {
                coordinator.open(.store)
            }
            V3KeynoteButton("トップに戻る", color: V3KeynoteTheme.cyanButton, width: 300, height: 44) {
                coordinator.returnToAppTop()
            }
            V3KeynoteButton(
                "高度な開発機能：\(advancedDevModeEnabled ? "オン" : "オフ")",
                color: advancedDevModeEnabled ? V3KeynoteTheme.primaryBlue : V3KeynoteTheme.paleBlue,
                textColor: .black,
                width: 300,
                height: 40,
                font: .subheadline.bold()
            ) {
                advancedDevModeEnabled.toggle()
                coordinator.gameMakerAdvancedDevMode = advancedDevModeEnabled
                if !advancedDevModeEnabled && codeModeKind == "Advanced" {
                    codeModeKind = "Blockly"
                }
                coordinator.persistV3Settings()
                coordinator.showToast("高度な開発機能を \(advancedDevModeEnabled ? "オン" : "オフ") に切り替えました")
            }
        }
    }

    // MARK: - Horizontal (4 templates) & Vertical (4×4 = 16 combinations) Editor Chrome

    private var activeTemplateCode: String {
        if orientation == .landscape {
            return "テンプレート\(workspaceTab.landscapeCode)"
        } else {
            return "テンプレート\(workspaceTab.portraitSquareCode)\(inspectorTab.codeNumber)"
        }
    }

    private var gameEditorScreen: some View {
        VStack(spacing: 0) {
            V3QuickToolbarBar(
                title: "TohoStudio ゲームメーカー \(V3StudioCoordinator.displayVersion)",
                addActionLabel: "シーンの新規追加",
                onHome: { screen = .home },
                onSearch: { coordinator.showToast("ブロック・オブジェクト検索を開きました") },
                onAdd: {
                    sceneNames.append("シーン\(sceneNames.count + 1): 新規分岐")
                    selectedSceneIdx = sceneNames.count - 1
                },
                onUndo: { appState.performUndo() },
                onRedo: { appState.performRedo() },
                onInfo: { appState.activeModal = .fileInfo }
            )

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    HStack(spacing: 6) {
                        Text("画面形式:")
                            .font(.caption.bold())
                            .fixedSize(horizontal: true, vertical: false)
                        Picker("", selection: $orientation) {
                            ForEach(GameMakerOrientation.allCases) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 310)
                    }

                    Text(activeTemplateCode)
                        .font(.caption.bold().monospaced())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.accentColor.opacity(0.18))
                        .foregroundColor(.accentColor)
                        .cornerRadius(5)
                        .fixedSize(horizontal: true, vertical: false)

                    HStack(spacing: 6) {
                        Text("コードモード:")
                            .font(.caption.bold())
                            .fixedSize(horizontal: true, vertical: false)
                        Picker("", selection: $codeModeKind) {
                            Text("Blockly").tag("Blockly")
                            Text("Web (HTML/JS/CSS)").tag("Web")
                            if advancedDevModeEnabled {
                                Text("高度コード (Swift/Python)").tag("Advanced")
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: advancedDevModeEnabled ? 360 : 230)
                    }

                    Divider().frame(height: 18)

                    Button { isPlaytestingFullscreen = true } label: {
                        Label("全画面プレイテスト", systemImage: "play.fill")
                            .fixedSize(horizontal: true, vertical: false)
                    }.buttonStyle(.borderedProminent).controlSize(.small)

                    Button {
                        isRecordingPlaytest.toggle()
                        if !isRecordingPlaytest {
                            coordinator.showToast("プレイテスト収録映像をムービーメーカーへ直接インポートしました")
                        }
                    } label: {
                        Label(isRecordingPlaytest ? "収録停止→動画へ" : "プレイテスト収録", systemImage: "record.circle")
                            .fixedSize(horizontal: true, vertical: false)
                    }.buttonStyle(.bordered).controlSize(.small)

                    if advancedDevModeEnabled {
                        Button("Unity/UE/Godot書き出し") { isShowingExportModal = true }
                            .buttonStyle(.bordered).controlSize(.small)
                            .fixedSize(horizontal: true, vertical: false)
                    }

                    Button("Steam/Epic/Roblox公開") { isShowingPublishModal = true }
                        .buttonStyle(.bordered).controlSize(.small)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
            }
            .background(Color(NSColor.windowBackgroundColor))

            Divider()

            if orientation == .landscape {
                // Landscape (横長):
                // Left = Template Panel (1: Blockly / 2: Asset Studio / 3: Optional Ad / 4: Manual)
                // Right (VSplitView) = Top-Right: Game Preview (16:9), Bottom-Right: 4 Resizable Sub-Panels
                HSplitView {
                    workspaceTabPane
                        .frame(minWidth: 260, idealWidth: 440, maxWidth: .infinity, minHeight: 200, maxHeight: .infinity)

                    VSplitView {
                        gamePreviewViewport(orientation: .landscape)
                            .frame(minHeight: 180, idealHeight: 300, maxHeight: .infinity)

                        VSplitView {
                            HSplitView {
                                selectedObjectDetailPane
                                    .frame(minWidth: 180, maxWidth: .infinity, minHeight: 110, maxHeight: .infinity)
                                    .background(Color(NSColor.controlBackgroundColor).opacity(0.45))

                                objectListPane
                                    .frame(minWidth: 180, maxWidth: .infinity, minHeight: 110, maxHeight: .infinity)
                                    .background(Color(NSColor.controlBackgroundColor).opacity(0.35))
                            }
                            .frame(minHeight: 115, maxHeight: .infinity)

                            HSplitView {
                                selectedSceneDetailPane
                                    .frame(minWidth: 180, maxWidth: .infinity, minHeight: 110, maxHeight: .infinity)
                                    .background(Color(NSColor.controlBackgroundColor).opacity(0.45))

                                sceneListPane
                                    .frame(minWidth: 180, maxWidth: .infinity, minHeight: 110, maxHeight: .infinity)
                                    .background(Color(NSColor.controlBackgroundColor).opacity(0.35))
                            }
                            .frame(minHeight: 115, maxHeight: .infinity)
                        }
                        .frame(minHeight: 240, maxHeight: .infinity)
                    }
                    .frame(minWidth: 420, idealWidth: 560, maxWidth: .infinity)
                }
            } else {
                // Portrait (縦長 9:16) & Square (正方形 1:1) — 16 Combinations (a1-d4):
                // [Left (a-d): Workspace Template] | [Center: Game Preview (9:16 or 1:1)] | [Right (1-4): Inspector]
                HSplitView {
                    workspaceTabPane
                        .frame(minWidth: 240, idealWidth: 340, maxWidth: .infinity, minHeight: 200, maxHeight: .infinity)

                    gamePreviewViewport(orientation: orientation)
                        .frame(minWidth: 240, idealWidth: 340, maxWidth: .infinity, minHeight: 200, maxHeight: .infinity)

                    VStack(spacing: 0) {
                        inspectorTabContent
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        Divider()
                        keynoteInspectorBottomTabBar
                    }
                    .frame(minWidth: 240, idealWidth: 320, maxWidth: .infinity, minHeight: 200, maxHeight: .infinity)
                }
            }
        }
    }

    private func gamePreviewViewport(orientation: GameMakerOrientation) -> some View {
        VStack(spacing: 8) {
            HStack {
                Text("実際のゲーム画面 (\(orientation.rawValue)) — \(sceneNames[min(selectedSceneIdx, max(0, sceneNames.count - 1))])")
                    .font(.caption.bold())
                Spacer()
                Button("音声編集へ") { coordinator.open(.soundMaker) }.buttonStyle(.link).font(.caption2)
                Button("画像編集へ") { coordinator.open(.characterMaker) }.buttonStyle(.link).font(.caption2)
            }
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(LinearGradient(colors: [Color.indigo.opacity(0.45), Color.black.opacity(0.85)], startPoint: .top, endPoint: .bottom))
                VStack(spacing: 12) {
                    Spacer()
                    HStack(spacing: 28) {
                        ForEach(objects.filter { $0.kind == "キャラクター" && $0.visible }) { obj in
                            VStack(spacing: 4) {
                                Image(systemName: "person.fill").font(.system(size: 40)).foregroundColor(.white)
                                Text(obj.name).font(.caption.bold()).foregroundColor(.white)
                            }
                            .scaleEffect(CGFloat(obj.scale))
                            .padding(10)
                            .background(Color.white.opacity(0.12))
                            .cornerRadius(8)
                        }
                    }
                    Spacer()
                    VStack(alignment: .leading, spacing: 4) {
                        Text("博麗霊夢").font(.caption.bold()).foregroundColor(.yellow)
                        Text("「ブロック数 \(assembledBlocks.count) 個のイベントが待機中よ！」").font(.callout).foregroundColor(.white)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(Color.black.opacity(0.75))
                    .cornerRadius(8)
                    .padding(10)
                }
            }
            .aspectRatio(orientation.aspectRatioValue, contentMode: .fit)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(10)
    }

    private var workspaceTabPane: some View {
        VStack(spacing: 0) {
            Group {
                switch workspaceTab {
                case .blockly:
                    if codeModeKind == "Blockly" {
                        blocklyVisualBuilderView
                    } else if codeModeKind == "Web" {
                        generatedCodeView(lang: "HTML / JavaScript / CSS", code: generatedWebCode)
                    } else {
                        generatedCodeView(lang: "Swift / Python (高度コードモード)", code: generatedSwiftPythonCode)
                    }
                case .assetStudio:
                    V3EmbeddedAssetStudioPanel(
                        title: "素材スタジオ (AssetStudio/Asset)",
                        actionLabel: "シーンへ配置",
                        onSelect: { m in
                            objects.append(GameSceneObject(name: m.title, kind: m.category))
                            coordinator.showToast("\(m.title) をシーンへ配置しました")
                        }
                    )
                case .optionalAd:
                    V3OptionalAdSlotView(destination: .gameMaker, title: "任意広告").padding(10)
                case .manual:
                    VStack(alignment: .leading, spacing: 8) {
                        Text("取扱説明書（ゲームメーカー）").font(.headline)
                        Text("・Google Blockly＆スライド統合ゲーム制作\n・公式＆サードパーティ製追加ブロック対応\n・Webコードモード / 高度コードモード (Swift/Python)\n・Unity / Unreal Engine / Godot Engine 形式書き出し\n・EpicGames / Steam / Roblox 作品公開連携")
                            .font(.caption)
                        Button("取扱説明書を開く") { coordinator.openDocument(relativePath: nil, title: "取扱説明書") }.buttonStyle(.borderedProminent)
                        Spacer()
                    }.padding(12)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()

            // Keynote GameMaker.key 準拠: 下部4タブバー (ブロックとプログラム / 素材スタジオ / 任意広告 / 取扱説明書)
            HStack(spacing: 4) {
                ForEach(GameMakerWorkspaceTab.allCases) { tab in
                    V3KeynoteSidebarButton(
                        tab.rawValue,
                        isSelected: workspaceTab == tab,
                        height: 32,
                        font: .caption.bold()
                    ) {
                        workspaceTab = tab
                    }
                }
            }
            .padding(4)
            .background(V3KeynoteTheme.previewCanvasGray)
        }
    }

    private var keynoteInspectorBottomTabBar: some View {
        HStack(spacing: 4) {
            ForEach(GameMakerInspectorTab.allCases) { tab in
                V3KeynoteSidebarButton(
                    tab.rawValue,
                    isSelected: inspectorTab == tab,
                    height: 32,
                    font: .caption2.bold()
                ) {
                    inspectorTab = tab
                }
            }
        }
        .padding(4)
        .background(V3KeynoteTheme.previewCanvasGray)
    }

    private var blocklyVisualBuilderView: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Google Blockly ブロック一覧＆組み立てプログラム").font(.headline).padding(.horizontal, 10).padding(.top, 8)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(blockCatalog.enumerated()), id: \.offset) { _, tpl in
                        Button("+ [\(tpl.category)] \(tpl.title)") {
                            let target = objects.indices.contains(selectedObjectIdx) ? objects[selectedObjectIdx].name : "シーン全体"
                            assembledBlocks.append(GameBlockItem(
                                category: tpl.category,
                                blockTitle: tpl.title,
                                targetObjectName: target,
                                parameterSummary: tpl.params,
                                jsCode: tpl.js,
                                swiftCode: tpl.swift
                            ))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
                .padding(.horizontal, 10)
            }

            List {
                ForEach(assembledBlocks) { block in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(block.category)
                                .font(.caption2.bold())
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(Color.orange.opacity(0.2)).foregroundColor(.orange).cornerRadius(4)
                            Text(block.blockTitle).font(.subheadline.bold())
                            Spacer()
                            Text("対象: \(block.targetObjectName)").font(.caption2).foregroundColor(.secondary)
                        }
                        Text(block.parameterSummary).font(.caption).foregroundColor(.secondary)
                    }
                    .padding(.vertical, 3)
                }
                .onDelete { offsets in assembledBlocks.remove(atOffsets: offsets) }
            }
        }
    }

    private func generatedCodeView(lang: String, code: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(lang).font(.headline)
                Spacer()
                Button("コピー") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(code, forType: .string)
                    coordinator.showToast("\(lang) コードをコピーしました")
                }.buttonStyle(.bordered).controlSize(.small)
            }
            ScrollView {
                Text(code)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
            }
            .background(Color(NSColor.textBackgroundColor))
            .cornerRadius(8)
        }
        .padding(10)
    }

    private var generatedWebCode: String {
        let jsLines = assembledBlocks.map { "  \($0.jsCode)" }.joined(separator: "\n")
        return """
        <!-- Toho-Studio GameMaker \(V3StudioCoordinator.displayVersion) Web Export -->
        <div id="toho-game-stage"></div>
        <script>
        const vars = { affection: {}, flag: true };
        function runScene() {
        \(jsLines)
        }
        runScene();
        </script>
        """
    }

    private var generatedSwiftPythonCode: String {
        let swiftLines = assembledBlocks.map { "    \($0.swiftCode)" }.joined(separator: "\n")
        return """
        // Toho-Studio GameMaker \(V3StudioCoordinator.displayVersion) Advanced Code Mode (Swift)
        func runTohoScene() {
        \(swiftLines)
        }
        """
    }

    @ViewBuilder
    private var inspectorTabContent: some View {
        switch inspectorTab {
        case .selectedObject: selectedObjectDetailPane
        case .selectedScene: selectedSceneDetailPane
        case .objectList: objectListPane
        case .sceneList: sceneListPane
        }
    }

    private var selectedSceneDetailPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                Text("選択されているシーン情報（スライド情報）").font(.caption.bold())
                if sceneNames.indices.contains(selectedSceneIdx) {
                    Text("シーン名: \(sceneNames[selectedSceneIdx])").font(.caption)
                    Text("画面形式: \(orientation.rawValue)").font(.caption2).foregroundColor(.secondary)
                    Text("配置オブジェクト数: \(objects.count)").font(.caption2).foregroundColor(.secondary)
                    Text("割当ブロック数: \(assembledBlocks.count)").font(.caption2).foregroundColor(.secondary)
                }
                Spacer()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(8)
        }
    }

    private var sceneListPane: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("シーン一覧（スライド一覧） (\(sceneNames.count))").font(.caption.bold()).padding([.top, .horizontal], 8)
            List(Array(sceneNames.enumerated()), id: \.offset) { idx, name in
                Text(name)
                    .font(.caption)
                    .fontWeight(idx == selectedSceneIdx ? .bold : .regular)
                    .contentShape(Rectangle())
                    .onTapGesture { selectedSceneIdx = idx }
            }
        }
    }

    private var objectListPane: some View {
        let categories = ["すべて", "キャラクター", "背景", "オブジェクト", "テロップ"]
        let indexedFiltered = objects.enumerated().filter { _, obj in
            objectCategoryFilter == "すべて" || obj.kind == objectCategoryFilter
        }
        return VStack(alignment: .leading, spacing: 4) {
            Text("オブジェクト一覧 (\(indexedFiltered.count)/\(objects.count))")
                .font(.caption.bold())
                .padding([.top, .horizontal], 8)

            // Tab-switching UI when many objects exist
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(categories, id: \.self) { cat in
                        Button(cat) { objectCategoryFilter = cat }
                            .buttonStyle(.plain)
                            .font(.system(size: 10, weight: objectCategoryFilter == cat ? .bold : .regular))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(objectCategoryFilter == cat ? Color.accentColor.opacity(0.25) : Color.secondary.opacity(0.12))
                            .foregroundColor(objectCategoryFilter == cat ? .accentColor : .primary)
                            .cornerRadius(4)
                    }
                }
                .padding(.horizontal, 8)
            }

            List(indexedFiltered, id: \.element.id) { idx, obj in
                HStack {
                    Text(obj.name).font(.caption)
                    Spacer()
                    Text(obj.kind).font(.caption2).foregroundColor(.secondary)
                }
                .fontWeight(idx == selectedObjectIdx ? .bold : .regular)
                .contentShape(Rectangle())
                .onTapGesture { selectedObjectIdx = idx }
            }
        }
    }

    private var selectedObjectDetailPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                Text("選択中のオブジェクト情報").font(.caption.bold())
                if objects.indices.contains(selectedObjectIdx) {
                    Text("名称: \(objects[selectedObjectIdx].name)").font(.caption)
                    Text("種別: \(objects[selectedObjectIdx].kind)").font(.caption2).foregroundColor(.secondary)
                    Text(String(format: "座標: (%.2f, %.2f) / 倍率: %.1fx", objects[selectedObjectIdx].x, objects[selectedObjectIdx].y, objects[selectedObjectIdx].scale))
                        .font(.caption2).foregroundColor(.secondary)
                    Toggle("表示", isOn: $objects[selectedObjectIdx].visible).font(.caption)
                    Slider(value: $objects[selectedObjectIdx].scale, in: 0.2...2.5) { Text("拡大率").font(.caption2) }
                }
                Spacer()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(8)
        }
    }

    private var fullscreenPlaytestOverlay: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 16) {
                HStack {
                    Text("全画面プレイテスト — \(appState.currentProjectName)")
                        .font(.headline).foregroundColor(.white)
                    Spacer()
                    Button("プレイテスト終了 (Esc)") { isPlaytestingFullscreen = false }
                        .buttonStyle(.borderedProminent)
                }.padding()
                gamePreviewViewport(orientation: orientation)
                Spacer()
            }
        }
    }

    private var engineExportSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("高度な開発機能 — ゲームエンジン形式書き出し").font(.title2.bold())
            Picker("書き出しエンジン", selection: $selectedExportEngine) {
                Text("Unity (.unity / C# スクリプト)").tag("Unity (.unity / C# スクリプト)")
                Text("Unreal Engine (.uproject / Blueprint JSON)").tag("Unreal Engine (.uproject / Blueprint JSON)")
                Text("Godot Engine (.tscn / GDScript)").tag("Godot Engine (.tscn / GDScript)")
                Text("Web HTML5 (index.html + JS + CSS)").tag("Web HTML5 (index.html + JS + CSS)")
            }
            if !exportOutputMessage.isEmpty {
                Text(exportOutputMessage).font(.caption).foregroundColor(.green)
            }
            HStack {
                Button("閉じる") { isShowingExportModal = false }.buttonStyle(.bordered)
                Spacer()
                Button("AppsExport/GameMaker へ書き出し") {
                    let outDir = paths.appsExportDir(for: "GameMaker")
                    try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)
                    let ts = Int(Date().timeIntervalSince1970)
                    let tsgmPath = (outDir as NSString).appendingPathComponent("TohoGame_\(ts).tsgm")
                    let engineKey: String = {
                        if selectedExportEngine.contains("Unity") { return "unity" }
                        if selectedExportEngine.contains("Unreal") { return "unreal" }
                        if selectedExportEngine.contains("Godot") { return "godot" }
                        return "web"
                    }()
                    let tsgmObj: [String: Any] = [
                        "title": appState.currentProjectName,
                        "player_speed": 6.0,
                        "target_fps": 60,
                        "blocks": assembledBlocks.map { block -> [String: Any] in
                            [
                                "id": block.id.uuidString,
                                "category": block.category,
                                "type": block.blockTitle,
                                "targetObjectName": block.targetObjectName,
                                "parameterSummary": block.parameterSummary,
                                "jsCode": block.jsCode,
                                "swiftCode": block.swiftCode
                            ]
                        },
                        "scenes": sceneNames.map { ["name": $0] }
                    ]
                    if let data = try? JSONSerialization.data(withJSONObject: tsgmObj, options: [.prettyPrinted]) {
                        try? data.write(to: URL(fileURLWithPath: tsgmPath))
                    }
                    let exporterScript = (paths.commonProgramDir as NSString).appendingPathComponent("Python/gamemaker_exporter.py")
                    let targetSubdir = (outDir as NSString).appendingPathComponent("export_\(engineKey)_\(ts)")
                    let proc = Process()
                    proc.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
                    proc.arguments = ["-B", exporterScript, "--input", tsgmPath, "--engine", engineKey, "--output", targetSubdir]
                    var env = ProcessInfo.processInfo.environment
                    env["PYTHONDONTWRITEBYTECODE"] = "1"
                    proc.environment = env
                    try? proc.run()
                    proc.waitUntilExit()
                    exportOutputMessage = "\(selectedExportEngine) 形式で書き出し完了: \(targetSubdir)"
                    coordinator.showToast(exportOutputMessage)
                }.buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(minWidth: 520)
    }

    private var storePublishSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("外部プラットフォーム投稿・作品公開").font(.title2.bold())
            Text("ビルド済みパッケージまたは WebGL / デスクトップビルドを各ストアポータルへ提出します。")
                .font(.caption).foregroundColor(.secondary)
            HStack(spacing: 12) {
                Button("Steam (Steamworks)↗️") { coordinator.openBrowzer(url: "https://partner.steamgames.com/") }
                Button("EpicsGames (Epic Dev Portal)↗️") { coordinator.openBrowzer(url: "https://dev.epicgames.com/") }
                Button("Roblox (Creator Hub)↗️") { coordinator.openBrowzer(url: "https://create.roblox.com/") }
            }.buttonStyle(.borderedProminent)
            HStack {
                Spacer()
                Button("閉じる") { isShowingPublishModal = false }.buttonStyle(.bordered)
            }
        }
        .padding(24)
        .frame(minWidth: 520)
    }
}
