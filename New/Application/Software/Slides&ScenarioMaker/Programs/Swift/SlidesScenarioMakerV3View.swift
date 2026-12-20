import Foundation
import SwiftUI
import AppKit
import TohoCore

// MARK: - Slides&ScenarioMaker v3.0.0 (Slides&ScenarioMaker.key 44 Slides + main.md 準拠)

public enum SlidesV3Screen: Equatable {
    case home
    case pickAsset
    case pickProject
    case editor
}

public enum SlidesV3Template: String, CaseIterable, Identifiable {
    case t1SlideOnly = "テンプレート1: スライドのみ (横長専用)"
    case t2ListAndNotes = "テンプレート2: スライド一覧＆ノート [A]"
    case t3Features = "テンプレート3: [A]＆機能一覧"
    case t4UsedAssets = "テンプレート4: [A]＆素材一覧"
    case t5SlideInfo = "テンプレート5: [A]＆スライド情報"
    case t6EditHistory = "テンプレート6: [A]＆編集履歴"
    case t7AssetStudio = "テンプレート7: [A]＆素材スタジオ"
    case t8Browser = "テンプレート8: ([A]＆ブラウザ・有料)"
    case t9Store = "テンプレート9: ([A]＆ストア・有料)"
    case t10TohoAIStudio = "テンプレート10: ([A]＆TohoAIStudio・有料)"
    case t11SlideExtractor = "テンプレート11: ([A]＆スライド抽出・有料)"

    public var id: String { rawValue }

    public static func available(for aspect: V3AspectRatio) -> [SlidesV3Template] {
        if aspect == .landscape {
            return allCases
        }
        return allCases.filter { $0 != .t1SlideOnly }
    }
}

public struct SlidesScenarioMakerV3View: View {
    @ObservedObject private var appState = AppState.shared
    @ObservedObject private var coordinator = V3StudioCoordinator.shared
    @ObservedObject private var entitlements = PaidEntitlementEngine.shared
    @ObservedObject private var paths = TohoStudioV3Paths.shared

    @State private var screen: SlidesV3Screen = .home
    @State private var aspectRatio: V3AspectRatio = .landscape
    @State private var activeTemplate: SlidesV3Template = .t2ListAndNotes
    @State private var isShowingOptions: Bool = false

    // Slide Extractor Filter State (Template 11 / guide.md cmd+t)
    @State private var extractorMode: String = "立ち絵抽出"
    @State private var extractorQuery: String = ""
    @State private var extractorReplaceTarget: String = ""

    public init() {}

    public var body: some View {
        ZStack {
            switch screen {
            case .home:
                slidesHomeScreen
            case .pickAsset:
                V3DirectoryFilePickerView(
                    title: "スライド＆シナリオメーカー　Asset選択画面",
                    directoryPath: paths.assetStudioAssetDir,
                    allowedExtensions: ["key", "pptx", "gslides", "txt", "md", "csv"],
                    onBackHome: { screen = .home },
                    onOpenFile: { path in importSlideOrScenario(path: path) }
                )
            case .pickProject:
                V3DirectoryFilePickerView(
                    title: "スライド＆シナリオメーカー　Project選択画面",
                    directoryPath: paths.slidesScenarioProjectDir,
                    allowedExtensions: ["tsssm", "tspm", "key", "json"],
                    onBackHome: { screen = .home },
                    onOpenFile: { path in importSlideOrScenario(path: path) }
                )
            case .editor:
                slidesEditorScreen
            }
        }
        .sheet(isPresented: $isShowingOptions) { slidesOptionsSheet }
    }

    // MARK: - Slide 5: スライド＆シナリオメーカーホーム画面 (3カラム Keynote 準拠)

    private var slidesHomeScreen: some View {
        V3SoftwareHomeShell(rightHeaderTitle: "スライド＆シナリオメーカーホーム画面", adType: .processing) {
            V3KeynoteButton("素材スタジオから読み込み", color: V3KeynoteTheme.cyanButton, width: 300, height: 44) {
                screen = .pickAsset
            }
            V3KeynoteButton("既存ファイルの読み込み", color: V3KeynoteTheme.cyanButton, width: 300, height: 44) {
                screen = .pickProject
            }
            V3KeynoteButton("空のファイルを作成", color: V3KeynoteTheme.cyanButton, width: 300, height: 44) {
                appState.currentProjectName = "新規スライドシナリオ.tsssm"
                screen = .editor
            }
            V3KeynoteButton("ストアを起動", color: V3KeynoteTheme.cyanButton, width: 300, height: 44) {
                coordinator.open(.store)
            }
            V3KeynoteButton("オブションを開く", color: V3KeynoteTheme.cyanButton, width: 300, height: 44) {
                isShowingOptions = true
            }
            V3KeynoteButton("トップに戻る", color: V3KeynoteTheme.cyanButton, width: 300, height: 44) {
                coordinator.returnToAppTop()
            }
        }
    }

    // MARK: - Editor Screen (3 Aspect Ratios × 11 Templates + Real SlideScenarioMakerView)

    private var slidesEditorScreen: some View {
        VStack(spacing: 0) {
            V3QuickToolbarBar(
                title: "TohoStudio スライド＆シナリオメーカー \(V3StudioCoordinator.displayVersion)",
                addActionLabel: "スライドの追加",
                onHome: { screen = .home },
                onSearch: { coordinator.showToast("スライド＆ノート検索を開きました") },
                onAdd: {
                    let nextIdx = appState.slides.count + 1
                    appState.slides.append(SlideItem(
                        slideIndex: nextIdx,
                        title: "新規スライド #\(nextIdx)",
                        telop: "",
                        presenterNote: "",
                        backgroundName: "標準背景",
                        characterName: "博麗霊夢",
                        duration: 5.0
                    ))
                },
                onUndo: { appState.performUndo() },
                onRedo: { appState.performRedo() },
                onInfo: { appState.activeModal = .fileInfo }
            )

            HStack(spacing: 12) {
                HStack(spacing: 6) {
                    Text("形式:")
                        .font(.caption.bold())
                        .fixedSize(horizontal: true, vertical: false)
                    Picker("", selection: $aspectRatio) {
                        ForEach(V3AspectRatio.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 270)
                    .onChange(of: aspectRatio) { newAspect in
                        if newAspect != .landscape && activeTemplate == .t1SlideOnly {
                            activeTemplate = .t2ListAndNotes
                        }
                    }
                }

                HStack(spacing: 6) {
                    Text("テンプレート:")
                        .font(.caption.bold())
                        .fixedSize(horizontal: true, vertical: false)
                    Picker("", selection: $activeTemplate) {
                        ForEach(SlidesV3Template.available(for: aspectRatio)) { tpl in
                            Text(tpl.rawValue).tag(tpl)
                        }
                    }
                    .labelsHidden()
                    .frame(minWidth: 220, maxWidth: 330)
                }

                Spacer()

                Button("オプション") { isShowingOptions = true }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color(NSColor.windowBackgroundColor))

            Divider()

            // Keynote Slides&ScenarioMaker.key 準拠:
            // テンプレート1はスライドのみ、テンプレート2はスライド一覧+スライド+下部ノート、
            // テンプレート3〜11は下部ノートへ統合した上で右スロットに単一表示（二重右ペインを解消）
            SlideScenarioMakerView(
                useEmbeddedTemplateLayout: true,
                slideOnlyMode: activeTemplate == .t1SlideOnly,
                fullWidthBottomNotes: aspectRatio != .landscape,
                embeddedRightPanel: (activeTemplate == .t1SlideOnly || activeTemplate == .t2ListAndNotes)
                    ? nil
                    : AnyView(slidesAuxPanel)
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private var slidesAuxPanel: some View {
        switch activeTemplate {
        case .t3Features:
            VStack(alignment: .leading, spacing: 8) {
                Text("機能一覧 (有料機能含む)").font(.headline)
                Text("・.key / .gslides / .pptx スライド＆ノート読込\n・キャラクターDB照合および自動認識\n・.txt / .md / .csv シナリオセリフ抽出\n・アニメーション＆トランジション解析\n・Keynote / PowerPoint 拡張機能対応").font(.caption)
                Spacer()
            }.padding(12)

        case .t4UsedAssets:
            List(appState.materials) { m in
                Text("\(m.title) (\(m.category))").font(.caption)
            }

        case .t5SlideInfo:
            VStack(alignment: .leading, spacing: 8) {
                Text("スライド情報").font(.headline)
                let current = appState.slides.indices.contains(appState.selectedSceneIndex) ? appState.slides[appState.selectedSceneIndex] : appState.slides.first
                if let slide = current {
                    Text("スライド #\(slide.slideIndex): \(slide.title)\nキャラクター: \(slide.characterName)\nアニメーション: \(slide.animationTag)\nトランジション: \(slide.transitionEffect)\n編集ファイル: \(appState.currentProjectName)").font(.caption)
                } else {
                    Text("スライド未読込").font(.caption).foregroundColor(.secondary)
                }
                Spacer()
            }.padding(12)

        case .t6EditHistory:
            List(appState.historyRecords.prefix(25), id: \.self) { h in Text(h).font(.caption2) }

        case .t7AssetStudio:
            VStack {
                Text("素材スタジオクイック参照").font(.headline).padding(.top, 8)
                List(appState.materials) { m in Text(m.title).font(.caption) }
            }

        case .t8Browser:
            V3PaidTemplateGateView(software: .slidesScenarioMaker, templateTitle: "ブラウザ") {
                BrowserWebRepresentable(url: URL(string: "https://docs.google.com/presentation/")!)
            }

        case .t9Store:
            V3PaidTemplateGateView(software: .slidesScenarioMaker, templateTitle: "ストア") {
                VStack(spacing: 10) {
                    Text("ストア（スライドテンプレート・台本素材）").font(.headline)
                    Button("ストアを開く↗️") { coordinator.open(.store) }.buttonStyle(.borderedProminent)
                    Spacer()
                }.padding(12)
            }

        case .t10TohoAIStudio:
            V3PaidTemplateGateView(software: .slidesScenarioMaker, templateTitle: "TohoAIStudio") {
                VStack(spacing: 10) {
                    Text("TohoAIStudio 台本・構成アシスト").font(.headline)
                    Button("TohoAIStudioを開く↗️") { coordinator.open(.tohoAIStudio) }.buttonStyle(.borderedProminent)
                    Spacer()
                }.padding(12)
            }

        case .t11SlideExtractor:
            V3PaidTemplateGateView(software: .slidesScenarioMaker, templateTitle: "スライド抽出") {
                VStack(alignment: .leading, spacing: 10) {
                    Text("スライド抽出（メニューバー＞編集＞トリミング連動）").font(.headline)
                    Picker("抽出対象", selection: $extractorMode) {
                        ForEach(["立ち絵抽出", "アニメーション抽出", "トランジション抽出", "背景抽出"], id: \.self) { Text($0) }
                    }
                    TextField("検索名またはタグを入力", text: $extractorQuery).textFieldStyle(.roundedBorder)
                    TextField("一括変更先を入力", text: $extractorReplaceTarget).textFieldStyle(.roundedBorder)
                    HStack {
                        Button("一括置換を実行") {
                            guard !extractorQuery.isEmpty else { return }
                            var count = 0
                            for i in appState.slides.indices {
                                if extractorMode == "立ち絵抽出" && appState.slides[i].characterName.contains(extractorQuery) {
                                    appState.slides[i].characterName = extractorReplaceTarget
                                    count += 1
                                } else if extractorMode == "アニメーション抽出" && appState.slides[i].animationTag.contains(extractorQuery) {
                                    appState.slides[i].animationTag = extractorReplaceTarget
                                    count += 1
                                } else if extractorMode == "トランジション抽出" && appState.slides[i].transitionEffect.contains(extractorQuery) {
                                    appState.slides[i].transitionEffect = extractorReplaceTarget
                                    count += 1
                                } else if extractorMode == "背景抽出" && appState.slides[i].backgroundName.contains(extractorQuery) {
                                    appState.slides[i].backgroundName = extractorReplaceTarget
                                    count += 1
                                }
                            }
                            coordinator.showToast("\(extractorMode): \(count) 件を「\(extractorReplaceTarget)」へ一括更新しました")
                        }.buttonStyle(.borderedProminent)
                        Button("該当スライド削除", role: .destructive) {
                            guard !extractorQuery.isEmpty else { return }
                            let before = appState.slides.count
                            appState.slides.removeAll { s in
                                s.characterName.contains(extractorQuery) || s.title.contains(extractorQuery) || s.backgroundName.contains(extractorQuery) || s.animationTag.contains(extractorQuery)
                            }
                            coordinator.showToast("\(extractorMode): \(before - appState.slides.count) 件の該当スライドを削除しました")
                        }.buttonStyle(.bordered)
                    }
                    Spacer()
                }.padding(12)
            }

        default:
            EmptyView()
        }
    }

    // MARK: - Slide 8: スライド＆シナリオメーカーオプション画面

    private var slidesOptionsSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("スライド＆シナリオメーカーの設定 — オプション").font(.title2.bold())
                Spacer()
                Button("閉じる") { isShowingOptions = false }.buttonStyle(.borderedProminent)
            }
            Divider()
            Form {
                Section("他ソフト連携・同期") {
                    Button("全内蔵ソフトへスライドを同期 (\(appState.slides.count)枚)") {
                        SlideRecognitionService.shared.syncToMovieMaker(slides: appState.slides)
                        SlideRecognitionService.shared.syncToSoundMaker(slides: appState.slides)
                        SlideRecognitionService.shared.syncToGameMaker(slides: appState.slides)
                        SlideRecognitionService.shared.syncToMaterialStudio(slides: appState.slides)
                        coordinator.showToast("全 \(appState.slides.count) 枚のスライドをムービー・サウンド・ゲーム・素材スタジオへ同期しました")
                    }
                    .buttonStyle(.borderedProminent)
                }
                Section("有料機能スイッチ (PaidApp 管理)") {
                    LabeledContent("対応拡張子", value: entitlements.activeExtensionTier.rawValue)
                    LabeledContent("Keynote", value: entitlements.hasAppExtension(software: .slidesScenarioMaker, feature: "Keynote") ? "オン" : "オフ")
                    LabeledContent("PowerPoint", value: entitlements.hasAppExtension(software: .slidesScenarioMaker, feature: "PowerPoint") ? "オン" : "オフ")
                    LabeledContent("独自機能＆リモートサポート", value: entitlements.hasOriginalSwitch(for: .slidesScenarioMaker) ? "オン" : "オフ")
                    Button("PaidApp で変更↗️") {
                        isShowingOptions = false
                        coordinator.openPaidApp(category: .appExtension)
                    }
                }
                Section("保存先＆任意広告表示") {
                    Picker("保存先", selection: Binding(
                        get: { coordinator.saveDestination(for: .slidesScenarioMaker) },
                        set: { coordinator.setSaveDestination($0, for: .slidesScenarioMaker) }
                    )) {
                        Text("ローカル (Slides&ScenarioMaker/Project)").tag(V3SaveDestination.local)
                        Text("Googleアカウント").tag(V3SaveDestination.google)
                        Text("NanndemoyaCloud").tag(V3SaveDestination.nanndemoyaCloud)
                    }
                    Picker("任意広告表示", selection: Binding(
                        get: { coordinator.optionalAdMode(for: .slidesScenarioMaker) },
                        set: { coordinator.setOptionalAdMode($0, for: .slidesScenarioMaker) }
                    )) {
                        ForEach(V3OptionalAdMode.allCases) { Text($0.rawValue).tag($0) }
                    }
                }
            }
            .formStyle(.grouped)
            HStack {
                Button("全てリセット", role: .destructive) {
                    coordinator.setSaveDestination(.local, for: .slidesScenarioMaker)
                    coordinator.setOptionalAdMode(.hidden, for: .slidesScenarioMaker)
                    coordinator.showToast("スライド＆シナリオメーカーの設定をリセットしました")
                }
                Spacer()
            }
            V3AdFrameBanner(slotLabel: "広告枠", adType: .processing)
        }
        .padding(20)
        .frame(minWidth: 540, minHeight: 460)
    }

    private func importSlideOrScenario(path: String) {
        let ext = (path as NSString).pathExtension.lowercased()
        if ext == "key" || ext == "pptx" || ext == "tspm" || ext == "tsssm" {
            SlideRecognitionService.shared.loadAndRecognizeSlides(filePath: path) { _ in
                screen = .editor
            }
        } else if let text = try? String(contentsOfFile: path, encoding: .utf8) {
            let lines = text.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            appState.slides = lines.enumerated().map { idx, line in
                SlideItem(slideIndex: idx + 1, title: "シナリオ #\(idx + 1)", telop: line, presenterNote: line, backgroundName: "標準背景", characterName: "博麗霊夢", duration: 4.5)
            }
            screen = .editor
        } else {
            screen = .editor
        }
    }

    private func slideCard(_ title: String, _ subtitle: String, _ icon: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.title2).foregroundColor(color)
                    .frame(width: 42, height: 42).background(color.opacity(0.14)).cornerRadius(10)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.headline).foregroundColor(.primary)
                    Text(subtitle).font(.caption).foregroundColor(.secondary).lineLimit(2)
                }
                Spacer()
            }
            .padding(14)
            .background(Color(NSColor.controlBackgroundColor))
            .cornerRadius(12)
        }
        .buttonStyle(.plain)
    }
}
