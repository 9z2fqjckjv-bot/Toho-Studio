import Foundation
import SwiftUI
import AppKit
import TohoCore

// MARK: - CharacterMaker v3.0.0 (CharacterMaker.key 34 Slides + main.md 準拠)

public enum CharacterMakerV3Screen: Equatable {
    case home
    case pickAsset
    case pickProject
    case editor
}

public enum CharacterMakerV3Template: String, CaseIterable, Identifiable {
    case template1AssetsDetail = "テンプレート1: 素材スタジオ＆詳細情報"
    case template2Browser = "テンプレート2: ブラウザ (有料)"
    case template3OptionalAd = "テンプレート3: 任意広告"
    case template4Manual = "テンプレート4: 取扱説明書"
    case template5BasicFeatures = "テンプレート5: 基本機能一覧"
    case template6PaidFeatures = "テンプレート6: 有料機能一覧 (有料)"
    case template7Store = "テンプレート7: ストア (有料)"

    public var id: String { rawValue }
}

public struct CharacterMakerV3View: View {
    @ObservedObject private var appState = AppState.shared
    @ObservedObject private var coordinator = V3StudioCoordinator.shared
    @ObservedObject private var entitlements = PaidEntitlementEngine.shared
    @ObservedObject private var paths = TohoStudioV3Paths.shared
    @ObservedObject private var psdService = PSDToolService.shared

    @State private var screen: CharacterMakerV3Screen = .home
    @State private var aspectRatio: V3AspectRatio = .portrait
    @State private var horizontalPreviewRatio: String = "16:9" // 6:4 vs 16:9 (上下黒帯) rule
    @State private var activeTemplate: CharacterMakerV3Template = .template1AssetsDetail
    @State private var isShowingOptions: Bool = false

    public init() {}

    public var body: some View {
        ZStack {
            switch screen {
            case .home:
                characterHomeScreen
            case .pickAsset:
                V3DirectoryFilePickerView(
                    title: "キャラメーカー　Asset選択画面",
                    directoryPath: paths.assetStudioAssetDir,
                    allowedExtensions: entitlements.activeExtensionTier.characterImportExtensions,
                    onBackHome: { screen = .home },
                    onOpenFile: { path in
                        loadAssetIntoCanvas(path: path)
                        screen = .editor
                    }
                )
            case .pickProject:
                V3DirectoryFilePickerView(
                    title: "キャラメーカー　Project選択画面",
                    directoryPath: paths.characterMakerProjectDir,
                    allowedExtensions: ["tscm", "psd", "psb", "png", "jpg", "jpeg", "json"],
                    onBackHome: { screen = .home },
                    onOpenFile: { path in
                        let ext = URL(fileURLWithPath: path).pathExtension.lowercased()
                        if ext == "psd" || ext == "psb" {
                            loadAssetIntoCanvas(path: path)
                        } else if ext == "png" || ext == "jpg" || ext == "jpeg" {
                            loadAssetIntoCanvas(path: path)
                        } else {
                            let loaded = appState.loadProjectFile(at: path, for: .characterMaker)
                            if loaded, let savedPsd = appState.currentCharacter.psdFilePath, !savedPsd.isEmpty {
                                psdService.loadPSD(filePath: savedPsd)
                            }
                        }
                        screen = .editor
                    }
                )
            case .editor:
                characterEditorScreen
            }
        }
        .sheet(isPresented: $isShowingOptions) {
            characterOptionsSheet
        }
    }

    // MARK: - Slide 4: キャラクターメーカーホーム画面

    private var characterHomeScreen: some View {
        V3SoftwareHomeShell(rightHeaderTitle: "キャラクターメーカーホーム画面", adType: .processing) {
            V3KeynoteButton("素材スタジオから読み込み", color: V3KeynoteTheme.cyanButton, width: 300, height: 44) {
                screen = .pickAsset
            }
            V3KeynoteButton("既存ファイルの読み込み", color: V3KeynoteTheme.cyanButton, width: 300, height: 44) {
                screen = .pickProject
            }
            V3KeynoteButton("空のファイルを作成", color: V3KeynoteTheme.cyanButton, width: 300, height: 44) {
                appState.currentProjectName = "新規キャラクター.tscm"
                screen = .editor
            }
            V3KeynoteButton("ストアを起動", color: V3KeynoteTheme.cyanButton, width: 300, height: 44) {
                coordinator.open(.store)
            }
            V3KeynoteButton("オプションを開く", color: V3KeynoteTheme.cyanButton, width: 300, height: 44) {
                isShowingOptions = true
            }
            V3KeynoteButton("トップに戻る", color: V3KeynoteTheme.cyanButton, width: 300, height: 44) {
                coordinator.returnToAppTop()
            }
        }
    }

    // MARK: - Editor Screen (3 Aspect Ratios × 7 Templates + Real CharacterMakerCanvas)

    private var characterEditorScreen: some View {
        VStack(spacing: 0) {
            V3QuickToolbarBar(
                title: "TohoStudio キャラクターメーカー \(V3StudioCoordinator.displayVersion)",
                addActionLabel: "画像の追加",
                onHome: { screen = .home },
                onSearch: { coordinator.showToast("パーツ・立ち絵検索を開きました") },
                onAdd: { screen = .pickAsset },
                onUndo: { appState.performUndo() },
                onRedo: { appState.performRedo() },
                onInfo: { appState.activeModal = .fileInfo }
            )

            ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                Picker("形式", selection: $aspectRatio) {
                    Text("立ち絵 (縦長)").tag(V3AspectRatio.portrait)
                    Text("背景 (横長)").tag(V3AspectRatio.landscape)
                    Text("正方形").tag(V3AspectRatio.square)
                }
                .pickerStyle(.segmented)
                .frame(width: 280)

                if aspectRatio == .landscape {
                    Picker("横長比率", selection: $horizontalPreviewRatio) {
                        Text("6:4 (そのまま)").tag("6:4")
                        Text("16:9 (上下黒帯)").tag("16:9")
                    }
                    .frame(width: 170)
                }

                Picker("テンプレート", selection: $activeTemplate) {
                    ForEach(CharacterMakerV3Template.allCases) { tpl in
                        Text(tpl.rawValue).tag(tpl)
                    }
                }
                .frame(maxWidth: 300)

                Spacer()
                Button("スライドへ直接エクスポート") {
                    coordinator.showToast("テロップ・図形・立ち絵をスライド＆シナリオメーカーへ直接エクスポートしました")
                    coordinator.open(.slidesScenarioMaker)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button("オプション") { isShowingOptions = true }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            }
            .background(Color(NSColor.windowBackgroundColor))

            Divider()

            // Unified Native SwiftUI CharacterMakerView:
            // Template 1: Left = Image Preview, Top-Right = Asset Studio, Bottom-Right = Detail Info
            // Templates 2-7: Left = Template Content (unified native controls), Right = Image Preview
            // NO bottom horizontal panel, NO split-brain canvasViewMode toggle
            CharacterMakerView(
                embeddedLeftPanel: characterLeftTemplatePanel,
                embeddedRightPanel: characterRightTemplatePanel,
                useEmbeddedTemplateLayout: true,
                aspectRatio: aspectRatio,
                landscapeFramingMode: horizontalPreviewRatio,
                activeV3Template: activeTemplate
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func loadAssetIntoCanvas(path: String) {
        let url = URL(fileURLWithPath: path)
        let name = url.deletingPathExtension().lastPathComponent
        let ext = url.pathExtension.lowercased()

        let wasEmpty = appState.currentCharacter.parts.isEmpty
        appState.currentProjectName = url.lastPathComponent
        if wasEmpty || ext == "psd" || ext == "psb" {
            appState.currentCharacter.name = name
        }

        if ext == "psd" || ext == "psb" {
            appState.currentCharacter.psdFilePath = path
            if appState.currentCharacter.baseImagePath.isEmpty {
                appState.currentCharacter.baseImagePath = path
            }
            psdService.loadPSD(filePath: path)
            coordinator.showToast("PSDファイル「\(url.lastPathComponent)」を読み込みました")
        } else {
            let part = CharacterPart(name: name, assetPath: path, scale: 1.0)
            appState.currentCharacter.parts.append(part)
            if appState.currentCharacter.baseImagePath.isEmpty {
                appState.currentCharacter.baseImagePath = path
            }
            psdService.isStudioModeRequested = false
            coordinator.showToast("画像素材「\(url.lastPathComponent)」をキャンバスへ読み込みました")
        }
        appState.saveUndoSnapshot()
    }

    private var characterLeftTemplatePanel: AnyView? {
        switch activeTemplate {
        case .template1AssetsDetail:
            return AnyView(
                V3EmbeddedAssetStudioPanel(
                    title: "素材スタジオ (AssetStudio/Asset)",
                    allowedTypes: ["画像"],
                    actionLabel: "追加",
                    onSelect: { item in
                        loadAssetIntoCanvas(path: item.filePath)
                    }
                )
            )

        case .template2Browser:
            return AnyView(
                V3PaidTemplateGateView(software: .characterMaker, templateTitle: "ブラウザ") {
                    VStack(spacing: 6) {
                        HStack {
                            Text("アプリ内ブラウザ（ダウンロードした素材は素材スタジオへ追加可能）")
                                .font(.caption.bold())
                            Spacer()
                            Button("Browzerで全画面開く↗️") {
                                coordinator.open(.browzer)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                        BrowserWebRepresentable(url: URL(string: "https://www.nanndemoya.net/top")!)
                    }
                    .padding(8)
                }
            )

        case .template3OptionalAd:
            return AnyView(
                V3OptionalAdSlotView(destination: .characterMaker, title: "任意広告")
                    .padding(10)
            )

        case .template4Manual:
            return AnyView(
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("取扱説明書（キャラクターメーカー）").font(.headline)
                        Text("・PSDパーツ切り出し・特殊ツール編集(PSDTool準拠)\n・指定フォルダ→PSD化変換\n・立ち絵改変（箒魔理沙・色変え・カスタムパーツ）\n・背景独自フィルター・Pixel編集・透明度調整\n・テロップ＆図形作成とスライド直接エクスポート")
                            .font(.caption)
                        Button("取扱説明書を開く") { coordinator.openDocument(relativePath: nil, title: "取扱説明書") }
                            .buttonStyle(.borderedProminent)
                    }
                    .padding(12)
                }
            )

        case .template5BasicFeatures:
            return AnyView(
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("基本機能一覧").font(.headline)
                        GroupBox("キャラクター") {
                            Text("PSDTool準拠パーツ編集 / ゼロからペイント / フォルダPSD化 / 立ち絵改変").font(.caption)
                        }
                        GroupBox("背景") {
                            Text("JPEG背景フィルター / 色合い・Pixel・透明度編集 / 新規背景ペイント").font(.caption)
                        }
                        GroupBox("オブジェクト") {
                            Text("テロップ・図形作成とスライド直接出力 / テンプレート / パーツ単体保存").font(.caption)
                        }
                    }
                    .padding(12)
                }
            )

        case .template6PaidFeatures:
            return AnyView(
                V3PaidTemplateGateView(software: .characterMaker, templateTitle: "有料機能一覧 (TohoAIStudio)") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("TohoAIStudio 立ち絵・背景生成連携").font(.headline)
                        Button("AIチャット / 画像生成を開く") { coordinator.open(.tohoAIStudio) }.buttonStyle(.borderedProminent)
                        Button("PixelmatorPro / PhotoShop 拡張管理") { coordinator.openPaidApp(category: .appExtension) }.buttonStyle(.bordered)
                        Spacer()
                    }
                    .padding(12)
                }
            )

        case .template7Store:
            return AnyView(
                V3PaidTemplateGateView(software: .characterMaker, templateTitle: "ストア") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("TohoStudio ストア（立ち絵・パーツ・テンプレート）").font(.headline)
                        Button("ストアを開く↗️") { coordinator.open(.store) }.buttonStyle(.borderedProminent)
                        Spacer()
                    }
                    .padding(12)
                }
            )
        }
    }

    private var characterRightTemplatePanel: AnyView? {
        switch activeTemplate {
        case .template1AssetsDetail:
            return AnyView(
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("詳細情報").font(.headline)
                        GroupBox("編集ファイルの詳細情報") {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("編集ファイル: \(appState.currentProjectName)")
                                Text("読み込み中 PSD: \(psdService.currentPsdName.isEmpty ? "未選択" : psdService.currentPsdName)")
                                Text("ステータス: \(psdService.statusMessage)")
                                    .foregroundColor(.secondary)
                                Divider()
                                Text("キャラクター: \(appState.currentCharacter.name)")
                                Text("レイヤー / パーツ数: \(appState.currentCharacter.parts.count)")
                                Text("形式: \(aspectRatio.rawValue)\(aspectRatio == .landscape ? " (\(horizontalPreviewRatio))" : "")")
                            }
                            .font(.caption)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        VStack(spacing: 6) {
                            if !psdService.currentPSDFilePath.isEmpty || psdService.isStudioModeRequested {
                                Button(action: {
                                    psdService.requestExport(target: "characterMaker")
                                    coordinator.showToast("PSD合成画像をプロジェクトへ反映しました")
                                }) {
                                    Label("プロジェクトへ反映", systemImage: "arrow.down.doc.fill")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                            }
                            Button(action: {
                                psdService.requestExport(target: "materialStudio")
                                coordinator.showToast("素材スタジオへ書き出しました")
                            }) {
                                Label("素材スタジオへ書き出し", systemImage: "folder.badge.plus")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                    .padding(10)
                }
            )
        default:
            // テンプレート2〜7は左テンプレート + 右プレビューの2カラム構成（右側固定パネルなし）
            return nil
        }
    }

    // MARK: - Slide 8: キャラクターメーカーオプション画面

    private var characterOptionsSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("キャラクターメーカーの設定 — オプション").font(.title2.bold())
                Spacer()
                Button("閉じる") { isShowingOptions = false }.buttonStyle(.borderedProminent)
            }
            Divider()
            Form {
                Section("有料機能スイッチ（PaidApp 管理）") {
                    LabeledContent("対応拡張子", value: entitlements.activeExtensionTier.rawValue)
                    LabeledContent("PixelmatorPro", value: entitlements.hasAppExtension(software: .characterMaker, feature: "PixelmatorPro") ? "オン" : "オフ")
                    LabeledContent("AdobePhotoShop", value: entitlements.hasAppExtension(software: .characterMaker, feature: "AdobePhotoShop") ? "オン" : "オフ")
                    LabeledContent("独自機能＆リモートサポート", value: entitlements.hasOriginalSwitch(for: .characterMaker) ? "オン" : "オフ")
                    Button("PaidApp で変更する↗️") {
                        isShowingOptions = false
                        coordinator.openPaidApp(category: .appExtension)
                    }
                }
                Section("保存先を変更") {
                    Picker("保存先", selection: Binding(
                        get: { coordinator.saveDestination(for: .characterMaker) },
                        set: { coordinator.setSaveDestination($0, for: .characterMaker) }
                    )) {
                        Text("ローカル (CharacterMaker/Project)").tag(V3SaveDestination.local)
                        Text("Googleアカウント").tag(V3SaveDestination.google)
                        Text("NanndemoyaCloud").tag(V3SaveDestination.nanndemoyaCloud)
                    }
                }
                Section("任意広告表示の設定") {
                    Picker("表示モード", selection: Binding(
                        get: { coordinator.optionalAdMode(for: .characterMaker) },
                        set: { coordinator.setOptionalAdMode($0, for: .characterMaker) }
                    )) {
                        ForEach(V3OptionalAdMode.allCases) { Text($0.rawValue).tag($0) }
                    }
                }
            }
            .formStyle(.grouped)
            HStack {
                Button("全てリセット", role: .destructive) {
                    coordinator.setSaveDestination(.local, for: .characterMaker)
                    coordinator.setOptionalAdMode(.hidden, for: .characterMaker)
                    coordinator.showToast("キャラクターメーカーの設定をリセットしました")
                }
                Spacer()
            }
            V3AdFrameBanner(slotLabel: "広告枠", adType: .processing)
        }
        .padding(20)
        .frame(minWidth: 540, minHeight: 460)
    }
}
