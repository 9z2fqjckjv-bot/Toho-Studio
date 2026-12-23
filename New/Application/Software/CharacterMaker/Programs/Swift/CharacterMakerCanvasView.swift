import TohoCore
import SwiftUI
import AppKit

public struct CharacterMakerView: View {
    @ObservedObject var appState = AppState.shared
    @ObservedObject var imageService = CharacterImageService.shared
    @ObservedObject var psdService = PSDToolService.shared
    @ObservedObject var aiImageService = AIImageGeneratorService.shared

    // AI立ち絵・差分生成
    @State private var aiPrompt: String = "博麗霊夢 笑顔 巫女服 立ち絵"
    @State private var aiPartType: String = "part"
    @State private var isAIGeneratingPart: Bool = false

    @State private var showHomeScreen: Bool = false
    @State private var selectedPartIndex: Int = 0
    @State private var showExportDialog: Bool = false
    @State private var showLoadDialog: Bool = false
    @State private var showAddPartDialog: Bool = false
    @State private var exportImageFormat: String = "PNG (透過立ち絵)"

    // ツールモード
    @State private var activeTool: CharacterMakerTool = .select
    @State private var canvasZoom: Double = 1.0

    // トリミングモード (cmd+t)
    @State private var isTrimmingMode: Bool = false
    @State private var cropRectNorm: CGRect = CGRect(x: 0.2, y: 0.3, width: 0.6, height: 0.5)
    @State private var cropZoomFactor: Double = 1.5

    // 統合ネイティブSwiftUI基本機能セクション (Template 5)
    @State private var inspectorTab: InspectorTab = .psd
    @State private var usePSDStudioCanvas: Bool = false

    private let embeddedLeftPanel: AnyView?
    private let embeddedRightPanel: AnyView?
    private let useEmbeddedTemplateLayout: Bool
    private let aspectRatio: V3AspectRatio
    private let landscapeFramingMode: String
    private let activeV3Template: CharacterMakerV3Template

    public init(
        embeddedLeftPanel: AnyView? = nil,
        embeddedRightPanel: AnyView? = nil,
        useEmbeddedTemplateLayout: Bool = false,
        aspectRatio: V3AspectRatio = .portrait,
        landscapeFramingMode: String = "16:9",
        activeV3Template: CharacterMakerV3Template = .template1AssetsDetail
    ) {
        self.embeddedLeftPanel = embeddedLeftPanel
        self.embeddedRightPanel = embeddedRightPanel
        self.useEmbeddedTemplateLayout = useEmbeddedTemplateLayout
        self.aspectRatio = aspectRatio
        self.landscapeFramingMode = landscapeFramingMode
        self.activeV3Template = activeV3Template
        self._usePSDStudioCanvas = State(initialValue: PSDToolService.shared.isStudioModeRequested || PSDToolService.shared.pendingPSDFilePath != nil || !PSDToolService.shared.currentPSDFilePath.isEmpty)
    }

    enum CharacterMakerTool: String, CaseIterable {
        case select = "選択"
        case move = "移動"
        case eyedropper = "スポイト"
        case crop = "トリミング"
        case split = "パーツ分割"
    }

    enum InspectorTab: String, CaseIterable {
        case layers = "レイヤー"
        case transform = "変形"
        case color = "色変え"
        case psd = "PSD差分"
        case extensions = "拡張機能"
    }

    public var body: some View {
        Group {
            if showHomeScreen {
                // 仕様書スライド 193: キャラクターメーカー ホーム画面（左右にGoogle広告枠）
                CharacterMakerSpecHomeView(
                    onImportMaterial: {
                        appState.currentModule = .materialStudio
                        showHomeScreen = false
                    },
                    onImportJpg: {
                        let panel = NSOpenPanel()
                        panel.allowsMultipleSelection = false
                        panel.canChooseFiles = true
                        panel.allowedContentTypes = [.jpeg, .png]
                        panel.message = "立ち絵画像 (JPEG/PNG) を選択してください"
                        if panel.runModal() == .OK, let url = panel.url {
                            let name = url.deletingPathExtension().lastPathComponent
                            let part = CharacterPart(name: name, assetPath: url.path, scale: 1.0)
                            appState.currentCharacter.parts.append(part)
                            showHomeScreen = false
                        }
                    },
                    onStartEmpty: {
                        showHomeScreen = false
                    },
                    onLoadExisting: {
                        let panel = NSOpenPanel()
                        panel.allowsMultipleSelection = false
                        panel.canChooseFiles = true
                        panel.message = "既存のキャラクターファイル (.tscm) を選択してください"
                        if panel.runModal() == .OK, let url = panel.url {
                            appState.loadCharacterProject(from: url)
                            showHomeScreen = false
                        }
                    }
                )
            } else {
                // 仕様書スライド 194: 編集画面（原則方針スライド246準拠: 編集画面上には一切の広告を表示しない）
                editorView
            }
        }
    }

    private var editorView: some View {
        Group {
            if useEmbeddedTemplateLayout && activeV3Template == .template1AssetsDetail {
                // Template 1 (素材スタジオ＆詳細情報):
                // Left = Image Preview, Top-Right = Asset Studio, Bottom-Right = Detailed Info
                // Freely resizable (NO maxWidth: 440 cap), non-hideable, NO bottom horizontal panel
                HSplitView {
                    framedPreviewViewport
                        .frame(minWidth: 320, maxWidth: .infinity, minHeight: 200, maxHeight: .infinity)

                    VSplitView {
                        if let topRight = embeddedLeftPanel {
                            topRight
                                .frame(minHeight: 160, maxHeight: .infinity)
                                .background(Color(NSColor.controlBackgroundColor).opacity(0.55))
                        }
                        if let bottomRight = embeddedRightPanel {
                            bottomRight
                                .frame(minHeight: 140, maxHeight: .infinity)
                                .background(Color(NSColor.controlBackgroundColor).opacity(0.5))
                        }
                    }
                    .frame(minWidth: 240, idealWidth: 320, maxWidth: .infinity)
                }
            } else if useEmbeddedTemplateLayout {
                // Templates 2-7:
                // Left = Unified Native Template Panel, Right = Image Preview ONLY (no right-side inspectorSidebar)
                // Freely resizable (NO maxWidth: 440 cap), non-hideable, NO bottom horizontal panel
                HSplitView {
                    unifiedLeftTemplatePanel
                        .frame(minWidth: 240, idealWidth: 340, maxWidth: .infinity, minHeight: 200, maxHeight: .infinity)
                        .background(Color(NSColor.controlBackgroundColor).opacity(0.55))

                    framedPreviewViewport
                        .frame(minWidth: 320, maxWidth: .infinity, minHeight: 200, maxHeight: .infinity)
                }
            } else {
                HSplitView {
                    unifiedBasicFeaturesPanel
                        .frame(minWidth: 240, idealWidth: 340, maxWidth: .infinity)
                        .background(Color(NSColor.controlBackgroundColor).opacity(0.55))

                    framedPreviewViewport
                        .frame(minWidth: 320, maxWidth: .infinity)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .sheet(isPresented: $showExportDialog) {
            exportDialogView
        }
        .sheet(isPresented: $showLoadDialog) {
            loadDialogView
        }
        .sheet(isPresented: $showAddPartDialog) {
            addPartDialogView
        }
        .onAppear {
            if psdService.isStudioModeRequested || psdService.pendingPSDFilePath != nil || !psdService.currentPSDFilePath.isEmpty {
                usePSDStudioCanvas = true
            }
            if appState.currentCharacter.parts.isEmpty || appState.currentCharacter.baseImagePath.isEmpty {
                appState.loadCharacterPreset(name: appState.currentCharacter.name)
            }
        }
        .onChange(of: psdService.isStudioModeRequested) { requested in
            usePSDStudioCanvas = requested
        }
        .onChange(of: psdService.pendingPSDFilePath) { pending in
            if pending != nil {
                usePSDStudioCanvas = true
            }
        }
        .onChange(of: psdService.currentPSDFilePath) { path in
            if !path.isEmpty {
                usePSDStudioCanvas = true
            }
        }
    }

    /// Landscape 6:4 viewport with exact proportional 16:9 black letterbox bars; Portrait 9:16; Square 1:1
    private var framedPreviewViewport: some View {
        ZStack {
            Color(white: 0.12)
            Group {
                switch aspectRatio {
                case .landscape:
                    ZStack {
                        Color.black
                        if landscapeFramingMode.contains("16:9") {
                            integratedWorkspaceArea
                                .aspectRatio(16.0 / 9.0, contentMode: .fit)
                        } else {
                            integratedWorkspaceArea
                        }
                    }
                    .aspectRatio(6.0 / 4.0, contentMode: .fit)
                    .clipped()
                case .portrait:
                    integratedWorkspaceArea
                        .aspectRatio(9.0 / 16.0, contentMode: .fit)
                        .clipped()
                case .square:
                    integratedWorkspaceArea
                        .aspectRatio(1.0, contentMode: .fit)
                        .clipped()
                }
            }
            .padding(8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var unifiedLeftTemplatePanel: some View {
        switch activeV3Template {
        case .template5BasicFeatures:
            unifiedBasicFeaturesPanel
        case .template6PaidFeatures:
            V3PaidTemplateGateView(software: .characterMaker, templateTitle: "有料機能一覧 (AI生成・拡張機能)") {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Text("有料機能一覧").font(.headline)
                            Spacer()
                            Button("TohoAIStudio↗️") {
                                V3StudioCoordinator.shared.open(.tohoAIStudio)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                        aiCharacterGeneratorCard
                        Divider()
                        extensionsTabContent
                    }
                    .padding(12)
                }
            }
        default:
            if let leftPanel = embeddedLeftPanel {
                leftPanel
            } else {
                unifiedBasicFeaturesPanel
            }
        }
    }

    /// Template 5 (基本機能一覧): Unifies ALL 東方キャラ立ち絵スタジオ & native SwiftUI editing controls
    private var unifiedBasicFeaturesPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text("基本機能一覧").font(.headline)
                Spacer()
                Button(action: { psdService.openLocalPSDFileDialog() }) {
                    Label("PSD読込", systemImage: "doc.badge.plus").font(.caption2)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                Button(action: { showExportDialog = true }) {
                    Label("書き出し", systemImage: "square.and.arrow.up").font(.caption2)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
            .padding(.horizontal, 10)
            .padding(.top, 8)
            .padding(.bottom, 6)

            Picker("", selection: $inspectorTab) {
                Text("キャラ/PSD").tag(InspectorTab.psd)
                Text("レイヤー").tag(InspectorTab.layers)
                Text("変形").tag(InspectorTab.transform)
                Text("色彩").tag(InspectorTab.color)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .padding(.horizontal, 10)
            .padding(.bottom, 8)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch inspectorTab {
                    case .psd:
                        psdTabContent
                        Divider()
                        GroupBox("立ち絵スタジオ キャンバス操作＆書き出し") {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(spacing: 6) {
                                    Text("背景:").font(.caption2).foregroundColor(.secondary)
                                    ForEach([("透過", "checker"), ("暗", "dark"), ("白", "white"), ("GB", "green"), ("BB", "blue")], id: \.1) { label, key in
                                        Button(label) { psdService.setCanvasBackground(key) }
                                            .buttonStyle(.bordered)
                                            .controlSize(.mini)
                                    }
                                }
                                HStack(spacing: 6) {
                                    Button("左右反転") { psdService.toggleFlipX() }
                                    Button("自動トリミング") { psdService.toggleAutoTrim() }
                                    Button("ズームリセット") { psdService.triggerStudioButton(id: "btnZoomFit") }
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                HStack(spacing: 6) {
                                    Button("PNG/JPG/PXD/PSD書き出し…") { showExportDialog = true }
                                        .buttonStyle(.borderedProminent)
                                        .controlSize(.small)
                                    Button("素材スタジオ登録") { psdService.requestExport(target: "materialStudio") }
                                        .buttonStyle(.bordered)
                                        .controlSize(.small)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    case .layers:
                        layersTabContent
                    case .transform:
                        transformTabContent
                    case .color:
                        colorTabContent
                    case .extensions:
                        extensionsTabContent
                    }
                }
                .padding(12)
            }
        }
    }

    // MARK: - 3. 統合ワークスペース領域 (一本化プレビュー)
    private var integratedWorkspaceArea: some View {
        VStack(spacing: 0) {
            if usePSDStudioCanvas {
                psdToolHostArea
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                mainCanvasArea
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    // PSDTool / 立絵スタジオ ホストエリア (上部インラインバー + WebKit)
    private var psdToolHostArea: some View {
        VStack(spacing: 0) {
            // Web版 / ローカル保存版 PSDTool 使用時のみインラインバーを表示 (東方キャラ立絵スタジオ内蔵時は立絵スタジオ自身のヘッダーを使用)
            if psdService.sourceMode != .tohoStudio {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .foregroundColor(.pink)
                    Text(psdService.currentPsdName.isEmpty ? "🌸 東方キャラ立絵スタジオ" : "🌸 \(psdService.currentPsdName)")
                        .font(.caption)
                        .bold()

                    // モード切り替え (内蔵立絵スタジオ / ローカル / Web版)
                    Picker("", selection: Binding(
                        get: { psdService.sourceMode },
                        set: { newMode in
                            psdService.sourceMode = newMode
                            psdService.loadPSDToolPage()
                        }
                    )) {
                        ForEach(PSDToolService.PSDToolSourceMode.allCases, id: \.self) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 290)

                    if psdService.sourceMode == .local {
                        Button(action: { psdService.openCustomHTMLFileDialog() }) {
                            HStack(spacing: 3) {
                                Image(systemName: "doc.badge.plus")
                                Text("再保存HTML選択")
                            }
                            .font(.caption2)
                        }
                        .buttonStyle(.bordered)
                        .help("ブラウザ等から再保存した PSDTool.html を指定して開きます")
                    }

                    if psdService.isLoadingPSD {
                        ProgressView().scaleEffect(0.6)
                    }

                    Text("(\(psdService.statusMessage))")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .lineLimit(1)

                    Spacer()

                    Button(action: { psdService.reloadPSDTool() }) {
                        Image(systemName: "arrow.clockwise")
                    }
                    .buttonStyle(.bordered)
                    .help("PSDToolを再読み込み")

                    Button(action: { psdService.openLocalPSDFileDialog() }) {
                        HStack(spacing: 3) {
                            Image(systemName: "folder")
                            Text("PSDを開く")
                        }
                        .font(.caption2)
                    }
                    .buttonStyle(.bordered)

                    Button(action: { psdService.toggleAutoTrim() }) {
                        HStack(spacing: 3) {
                            Image(systemName: psdService.isAutoTrimEnabled ? "checkmark.circle.fill" : "circle")
                            Text("自動トリム")
                        }
                        .font(.caption2)
                    }
                    .buttonStyle(.bordered)

                    Button(action: { psdService.toggleFlipX() }) {
                        HStack(spacing: 3) {
                            Image(systemName: psdService.isFlippedX ? "arrow.left.and.right.circle.fill" : "arrow.left.and.right.circle")
                            Text("左右反転")
                        }
                        .font(.caption2)
                    }
                    .buttonStyle(.bordered)

                    Button(action: { psdService.requestExport(target: "characterMaker") }) {
                        HStack(spacing: 3) {
                            Image(systemName: "arrow.down.doc.fill")
                            Text("キャンバスに反映")
                        }
                        .font(.caption2)
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color(NSColor.controlBackgroundColor))

                Divider()
            }

            PSDToolHostView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - 3-1. メインキャンバス領域 (Google図形描画)
    private var mainCanvasArea: some View {
        GeometryReader { geo in
            ZStack {
                // 透過市松模様背景
                checkerboardBackground

                // レイヤー合成プレビュー (各パーツをリアルタイム描画)
                // 背面表示時は、前面で奥にあったパーツ（後ろ髪、羽、リボン等）が手前に来るよう重なり順を反転
                let displayIndices: [Int] = appState.currentCharacter.isBackView ?
                    Array((0..<appState.currentCharacter.parts.count).reversed()) :
                    Array(0..<appState.currentCharacter.parts.count)

                ZStack {
                    ForEach(displayIndices, id: \.self) { idx in
                        let part = appState.currentCharacter.parts[idx]
                        if part.isVisible {
                            partCanvasItemView(part: part, index: idx)
                        }
                    }
                }
                .scaleEffect(canvasZoom)
                .frame(width: geo.size.width, height: geo.size.height)

                // トリミングモード表示枠 (cmd+t)
                if isTrimmingMode {
                    cropOverlayView(canvasSize: geo.size)
                }

                // ガイド表示 (左上)
                VStack(alignment: .leading, spacing: 4) {
                    Text("💡 ガイド: パーツをクリックして選択・ドラッグ移動、右側パネルで変形や色変えができます")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .padding(6)
                        .background(Color(NSColor.windowBackgroundColor).opacity(0.85))
                        .cornerRadius(6)
                    Spacer()
                }
                .padding(10)

                // 背中側（後ろ姿）表示中インジケーター (右上)
                if appState.currentCharacter.isBackView {
                    VStack {
                        HStack {
                            Spacer()
                            HStack(spacing: 5) {
                                Image(systemName: "figure.walk.arrival")
                                Text("🔙 背中側 (後ろ姿) 表示中")
                                    .font(.caption2)
                                    .bold()
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(Color.purple.opacity(0.9))
                            .foregroundColor(.white)
                            .cornerRadius(6)
                            .shadow(color: .black.opacity(0.2), radius: 3, x: 0, y: 1)
                        }
                        Spacer()
                    }
                    .padding(10)
                }
            }
            .clipped()
        }
    }

    // 各パーツの描画アイテム
    private func partCanvasItemView(part: CharacterPart, index: Int) -> some View {
        let isSelected = (selectedPartIndex == index)
        let resolvedImage = imageService.resolvePartImage(
            part: part,
            isBackView: appState.currentCharacter.isBackView,
            characterName: appState.currentCharacter.name
        )

        return Group {
            if let nsImg = resolvedImage {
                let processed = imageService.applyAdjustments(
                    image: nsImg,
                    hue: part.hue,
                    saturation: part.saturation,
                    brightness: part.brightness,
                    contrast: part.contrast,
                    colorTintHex: part.colorTintHex,
                    blendMode: part.blendMode,
                    filterEffects: part.filterEffects,
                    colorReplacements: part.colorReplacements
                )

                Image(nsImage: processed)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 320 * CGFloat(part.scale), height: 420 * CGFloat(part.scale))
                    .rotationEffect(.degrees(part.rotation))
                    .opacity(part.opacity)
                    .offset(x: CGFloat(part.offsetX), y: -CGFloat(part.offsetY))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 2)
                            .offset(x: CGFloat(part.offsetX), y: -CGFloat(part.offsetY))
                    )
                    .gesture(
                        DragGesture()
                            .onChanged { val in
                                if selectedPartIndex == index {
                                    appState.currentCharacter.parts[index].offsetX += Double(val.translation.width * 0.1)
                                    appState.currentCharacter.parts[index].offsetY -= Double(val.translation.height * 0.1)
                                }
                            }
                    )
                    .onTapGesture {
                        selectedPartIndex = index
                    }
            } else if !appState.currentCharacter.isBackView {
                // 正面表示時で画像未解決の場合のみプレースホルダー表示
                VStack(spacing: 4) {
                    Image(systemName: "person.crop.rectangle.stack")
                        .font(.title)
                        .foregroundColor(.accentColor)
                    Text(part.name)
                        .font(.caption)
                }
                .frame(width: 140, height: 140)
                .background(Color.secondary.opacity(0.1))
                .cornerRadius(8)
                .offset(x: CGFloat(part.offsetX), y: -CGFloat(part.offsetY))
                .onTapGesture {
                    selectedPartIndex = index
                }
            }
        }
    }

    // 市松模様背景 (透過チェッカー)
    private var checkerboardBackground: some View {
        Canvas { context, size in
            let step: CGFloat = 20
            let cols = Int(ceil(size.width / step))
            let rows = Int(ceil(size.height / step))

            for r in 0..<rows {
                for c in 0..<cols {
                    let isEven = (r + c) % 2 == 0
                    let rect = CGRect(x: CGFloat(c) * step, y: CGFloat(r) * step, width: step, height: step)
                    context.fill(Path(rect), with: .color(isEven ? Color(NSColor.controlBackgroundColor) : Color(NSColor.windowBackgroundColor)))
                }
            }
        }
    }

    // トリミング枠オーバーレイ (cmd+t)
    private func cropOverlayView(canvasSize: CGSize) -> some View {
        let cropW = max(100, canvasSize.width * cropRectNorm.size.width)
        let cropH = max(100, canvasSize.height * cropRectNorm.size.height)
        let cropX = canvasSize.width * cropRectNorm.origin.x - (canvasSize.width / 2.0) + (cropW / 2.0)
        let cropY = (canvasSize.height * cropRectNorm.origin.y) - (canvasSize.height / 2.0) + (cropH / 2.0)

        return ZStack {
            // 暗転マスク
            Color.black.opacity(0.35)

            // 切り抜き対象枠
            VStack {
                HStack {
                    Text("トリミング範囲 (拡大率: \(String(format: "%.1f", cropZoomFactor))x)")
                        .font(.caption2)
                        .bold()
                        .padding(4)
                        .background(Color.accentColor)
                        .foregroundColor(.white)
                        .cornerRadius(3)
                    Spacer()
                }
                Spacer()

                HStack {
                    Button("キャンセル") {
                        isTrimmingMode = false
                    }
                    .buttonStyle(.bordered)

                    Spacer()

                    Button("切り取り＆拡大を確定") {
                        appState.performCharacterCrop(normalizedRect: cropRectNorm, zoomFactor: cropZoomFactor)
                        isTrimmingMode = false
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(8)
                .background(Color(NSColor.windowBackgroundColor).opacity(0.9))
            }
            .frame(width: cropW, height: cropH)
            .overlay(
                Rectangle()
                    .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
            )
            .offset(x: cropX, y: cropY)
        }
    }

    // MARK: - 4-1. レイヤータブ
    private var layersTabContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("パーツ・構成レイヤー")
                    .font(.headline)
                Spacer()
                Button(action: { showAddPartDialog = true }) {
                    Label("パーツ追加", systemImage: "plus")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
            }

            // レイヤーリスト
            VStack(spacing: 4) {
                ForEach(0..<appState.currentCharacter.parts.count, id: \.self) { idx in
                    let part = appState.currentCharacter.parts[idx]
                    HStack(spacing: 8) {
                        Button(action: {
                            appState.currentCharacter.parts[idx].isVisible.toggle()
                        }) {
                            Image(systemName: part.isVisible ? "eye.fill" : "eye.slash")
                                .foregroundColor(part.isVisible ? .accentColor : .secondary)
                        }
                        .buttonStyle(.plain)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 4) {
                                Text(part.name)
                                    .font(.subheadline)
                                    .bold(selectedPartIndex == idx)

                                // 表示面バッジ（両面 / 前面のみ / 背面のみ）
                                Menu {
                                    Button("両面表示 (正面・背中共通)") {
                                        appState.currentCharacter.parts[idx].facingMode = "両面"
                                    }
                                    Button("前面のみ (背中側時は非表示)") {
                                        appState.currentCharacter.parts[idx].facingMode = "前面のみ"
                                    }
                                    Button("背面のみ (背中側時のみ表示)") {
                                        appState.currentCharacter.parts[idx].facingMode = "背面のみ"
                                    }
                                } label: {
                                    Text(facingModeBadgeText(part.facingMode))
                                        .font(.system(size: 9))
                                        .padding(.horizontal, 4)
                                        .padding(.vertical, 1)
                                        .background(facingModeBadgeColor(part.facingMode).opacity(0.18))
                                        .foregroundColor(facingModeBadgeColor(part.facingMode))
                                        .cornerRadius(3)
                                }
                                .menuStyle(.borderlessButton)
                            }

                            Text((part.assetPath as NSString).lastPathComponent)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }

                        Spacer()

                        // 並び替えボタン
                        HStack(spacing: 2) {
                            Button(action: { movePart(from: idx, to: max(0, idx - 1)) }) {
                                Image(systemName: "chevron.up").font(.caption2)
                            }
                            .disabled(idx == 0)
                            .buttonStyle(.plain)

                            Button(action: { movePart(from: idx, to: min(appState.currentCharacter.parts.count - 1, idx + 1)) }) {
                                Image(systemName: "chevron.down").font(.caption2)
                            }
                            .disabled(idx == appState.currentCharacter.parts.count - 1)
                            .buttonStyle(.plain)
                        }

                        // 削除
                        Button(action: {
                            appState.saveUndoSnapshot()
                            appState.currentCharacter.parts.remove(at: idx)
                            selectedPartIndex = max(0, selectedPartIndex - 1)
                        }) {
                            Image(systemName: "trash").font(.caption2).foregroundColor(.red)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(8)
                    .background(selectedPartIndex == idx ? Color.accentColor.opacity(0.15) : Color(NSColor.controlBackgroundColor))
                    .cornerRadius(6)
                    .onTapGesture {
                        selectedPartIndex = idx
                    }
                }
            }

            Divider()

            // アクションボタン
            VStack(spacing: 8) {
                Button(action: { appState.performCharacterSplit() }) {
                    Label("立ち絵からパーツ分割 (cmd+e+c)", systemImage: "scissors")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)

                Button(action: {
                    isTrimmingMode = true
                }) {
                    Label("一部分を切り取り＆拡大 (cmd+t)", systemImage: "crop")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private func movePart(from: Int, to: Int) {
        appState.saveUndoSnapshot()
        let item = appState.currentCharacter.parts.remove(at: from)
        appState.currentCharacter.parts.insert(item, at: to)
        selectedPartIndex = to
    }

    private func facingModeBadgeText(_ mode: String) -> String {
        switch mode {
        case "前面のみ": return "正面のみ"
        case "背面のみ": return "背中のみ"
        default: return "両面"
        }
    }

    private func facingModeBadgeColor(_ mode: String) -> Color {
        switch mode {
        case "前面のみ": return .blue
        case "背面のみ": return .purple
        default: return .secondary
        }
    }

    // MARK: - 4-2. 変形プロパティタブ (Google図形描画)
    private var transformTabContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            // キャラクター全体の向き・前後反転コントロール
            GroupBox(label: Label("キャラクター向き (前後反転 / 後ろ姿)", systemImage: "figure.walk.arrival")) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("表示向き:")
                            .font(.caption)
                        Picker("", selection: Binding(
                            get: { appState.currentCharacter.isBackView },
                            set: { newValue in
                                if appState.currentCharacter.isBackView != newValue {
                                    appState.toggleCharacterFacingDirection()
                                }
                            }
                        )) {
                            Text("👤 前面 (正面)").tag(false)
                            Text("🔙 背面 (背中側)").tag(true)
                        }
                        .pickerStyle(.segmented)
                    }

                    HStack(spacing: 8) {
                        Button(action: {
                            appState.toggleCharacterFacingDirection()
                        }) {
                            HStack(spacing: 3) {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                Text(appState.currentCharacter.isBackView ? "正面に戻す" : "背中側に反転")
                            }
                            .font(.caption)
                        }
                        .buttonStyle(.borderedProminent)

                        Button(action: {
                            // 背中側用画像の指定
                            let panel = NSOpenPanel()
                            panel.allowsMultipleSelection = false
                            panel.canChooseFiles = true
                            panel.allowedContentTypes = [.png, .jpeg]
                            panel.message = "背中側用の画像を選択してください"
                            if panel.runModal() == .OK, let url = panel.url {
                                appState.saveUndoSnapshot()
                                appState.currentCharacter.backImagePath = url.path
                                if selectedPartIndex < appState.currentCharacter.parts.count {
                                    appState.currentCharacter.parts[selectedPartIndex].backAssetPath = url.path
                                }
                                appState.log("キャラクターメーカー: 背中側画像を登録しました: \(url.lastPathComponent)")
                            }
                        }) {
                            HStack(spacing: 3) {
                                Image(systemName: "photo.badge.plus")
                                Text("背中用画像指定...")
                            }
                            .font(.caption2)
                        }
                        .buttonStyle(.bordered)
                    }

                    if !appState.currentCharacter.backImagePath.isEmpty {
                        HStack {
                            Text("指定画像: \((appState.currentCharacter.backImagePath as NSString).lastPathComponent)")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                            Spacer()
                            Button("解除") {
                                appState.saveUndoSnapshot()
                                appState.currentCharacter.backImagePath = ""
                            }
                            .buttonStyle(.borderless)
                            .font(.caption2)
                        }
                    } else {
                        Text("💡 背中用画像が未指定の場合は、正面の立ち絵から自動で後ろ姿（後頭部・背中）を生成して表示します")
                            .font(.system(size: 10))
                            .foregroundColor(.secondary)
                    }
                }
                .padding(6)
            }

            if selectedPartIndex < appState.currentCharacter.parts.count {
                let part = appState.currentCharacter.parts[selectedPartIndex]
                Text("【\(part.name)】変形調整")
                    .font(.headline)

                GroupBox(label: Text("位置 (Position)")) {
                    VStack(spacing: 8) {
                        HStack {
                            Text("X (水平):")
                            Spacer()
                            Text("\(Int(part.offsetX)) px").monospacedDigit()
                        }
                        .font(.caption)
                        Slider(value: Binding(
                            get: { part.offsetX },
                            set: { appState.currentCharacter.parts[selectedPartIndex].offsetX = $0 }
                        ), in: -300...300)

                        HStack {
                            Text("Y (垂直):")
                            Spacer()
                            Text("\(Int(part.offsetY)) px").monospacedDigit()
                        }
                        .font(.caption)
                        Slider(value: Binding(
                            get: { part.offsetY },
                            set: { appState.currentCharacter.parts[selectedPartIndex].offsetY = $0 }
                        ), in: -300...300)
                    }
                    .padding(6)
                }

                GroupBox(label: Text("サイズ & 角度 (Scale & Rotation)")) {
                    VStack(spacing: 8) {
                        HStack {
                            Text("拡大縮小:")
                            Spacer()
                            Text("\(String(format: "%.2f", part.scale))x").monospacedDigit()
                        }
                        .font(.caption)
                        Slider(value: Binding(
                            get: { part.scale },
                            set: { appState.currentCharacter.parts[selectedPartIndex].scale = $0 }
                        ), in: 0.2...2.5)

                        HStack {
                            Text("回転角度:")
                            Spacer()
                            Text("\(Int(part.rotation))°").monospacedDigit()
                        }
                        .font(.caption)
                        Slider(value: Binding(
                            get: { part.rotation },
                            set: { appState.currentCharacter.parts[selectedPartIndex].rotation = $0 }
                        ), in: -180...180)
                    }
                    .padding(6)
                }

                GroupBox(label: Text("不透明度 (Opacity)")) {
                    VStack(spacing: 6) {
                        HStack {
                            Text("透明度:")
                            Spacer()
                            Text("\(Int(part.opacity * 100))%").monospacedDigit()
                        }
                        .font(.caption)
                        Slider(value: Binding(
                            get: { part.opacity },
                            set: { appState.currentCharacter.parts[selectedPartIndex].opacity = $0 }
                        ), in: 0.0...1.0)
                    }
                    .padding(6)
                }

                // クイック反転操作
                HStack {
                    Button("水平反転") {
                        appState.saveUndoSnapshot()
                        appState.currentCharacter.parts[selectedPartIndex].scale = -appState.currentCharacter.parts[selectedPartIndex].scale
                    }
                    .buttonStyle(.bordered)

                    Button("90° 回転") {
                        appState.saveUndoSnapshot()
                        appState.currentCharacter.parts[selectedPartIndex].rotation = (appState.currentCharacter.parts[selectedPartIndex].rotation + 90.0).truncatingRemainder(dividingBy: 360.0)
                    }
                    .buttonStyle(.bordered)

                    Button("前後反転 (背中側)") {
                        appState.toggleCharacterFacingDirection()
                    }
                    .buttonStyle(.bordered)

                    Spacer()

                    Button("位置リセット") {
                        appState.saveUndoSnapshot()
                        appState.currentCharacter.parts[selectedPartIndex].offsetX = 0
                        appState.currentCharacter.parts[selectedPartIndex].offsetY = 0
                        appState.currentCharacter.parts[selectedPartIndex].scale = 1.0
                        appState.currentCharacter.parts[selectedPartIndex].rotation = 0
                    }
                    .buttonStyle(.borderless)
                    .font(.caption)
                }
            } else {
                Text("パーツを選択してください").foregroundColor(.secondary)
            }
        }
    }

    // MARK: - 4-3. 色変え・カラー調整タブ (Google図形描画 / ピンポイント色変え)
    private var colorTabContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            if selectedPartIndex < appState.currentCharacter.parts.count {
                let part = appState.currentCharacter.parts[selectedPartIndex]

                HStack {
                    Text("【\(part.name)】色変え・カラー調整")
                        .font(.headline)
                    Spacer()
                    Button(action: {
                        startEyedropperSampling()
                    }) {
                        Label("スポイト追加", systemImage: "eyedropper.halffull")
                            .font(.caption)
                    }
                    .buttonStyle(.borderedProminent)
                    .help("立ち絵や画面から色をスポイトで読み取り、ピンポイント色変えルールを新規作成します")
                }

                // 1. ピンポイント色変えカード (特定色を別の色に変える)
                pinpointColorReplacementSection(part: part, partIndex: selectedPartIndex)

                // 2. カラーティント (着色)
                colorTintSection(part: part, partIndex: selectedPartIndex)

                // 3. 色調補正 (Color Adjustments)
                colorAdjustmentsSection(part: part, partIndex: selectedPartIndex)

                Button("色調・色変え設定を初期値に戻す") {
                    appState.saveUndoSnapshot()
                    appState.currentCharacter.parts[selectedPartIndex].colorReplacements.removeAll()
                    appState.currentCharacter.parts[selectedPartIndex].colorTintHex = "#FFFFFF"
                    appState.currentCharacter.parts[selectedPartIndex].hue = 0.0
                    appState.currentCharacter.parts[selectedPartIndex].saturation = 1.0
                    appState.currentCharacter.parts[selectedPartIndex].brightness = 0.0
                    appState.currentCharacter.parts[selectedPartIndex].contrast = 1.0
                }
                .font(.caption)
                .buttonStyle(.bordered)
            } else {
                Text("パーツを選択してください").foregroundColor(.secondary)
            }
        }
    }

    // MARK: - ピンポイント色変え (スポイト特定色置換) セクション
    private func pinpointColorReplacementSection(part: CharacterPart, partIndex: Int) -> some View {
        GroupBox(label: HStack(spacing: 5) {
            Image(systemName: "eyedropper.halffull")
                .foregroundColor(.accentColor)
            Text("ピンポイント色変え (特定色置換)")
                .bold()
            Spacer()
            if !part.colorReplacements.isEmpty {
                Text("\(part.colorReplacements.filter { $0.isEnabled }.count)件有効")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }) {
            VStack(alignment: .leading, spacing: 10) {
                Text("💡 スポイトで画像から読み取った色（服の赤色や髪の色など）を、陰影やシワを保ったまま別の色（紫や青など）に置き換えます。")
                    .font(.caption2)
                    .foregroundColor(.secondary)

                // クイックおすすめプリセット
                VStack(alignment: .leading, spacing: 4) {
                    Text("クイックプリセット:")
                        .font(.caption2)
                        .foregroundColor(.secondary)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            Button("🟣 フラン風 (赤→紫)") {
                                applyQuickColorPreset(
                                    name: "フラン風 (赤→紫)",
                                    sourceHex: "#D52020",
                                    targetHex: "#8A2BE2",
                                    partIndex: partIndex
                                )
                            }
                            Button("🌸 髪色チェンジ (金→桃)") {
                                applyQuickColorPreset(
                                    name: "髪色チェンジ (金→桃)",
                                    sourceHex: "#E6B800",
                                    targetHex: "#FF77A9",
                                    partIndex: partIndex
                                )
                            }
                            Button("🔵 チルノ風 (赤→水色)") {
                                applyQuickColorPreset(
                                    name: "チルノ風 (赤→水色)",
                                    sourceHex: "#D52020",
                                    targetHex: "#00BFFF",
                                    partIndex: partIndex
                                )
                            }
                            Button("🟢 抹茶風 (赤→緑)") {
                                applyQuickColorPreset(
                                    name: "抹茶風 (赤→緑)",
                                    sourceHex: "#D52020",
                                    targetHex: "#2E8B57",
                                    partIndex: partIndex
                                )
                            }
                            Button("⚫ ダーク調 (赤→濃紺)") {
                                applyQuickColorPreset(
                                    name: "ダーク調 (赤→濃紺)",
                                    sourceHex: "#D52020",
                                    targetHex: "#2A2A48",
                                    partIndex: partIndex
                                )
                            }
                        }
                        .font(.caption2)
                        .buttonStyle(.bordered)
                    }
                }

                Divider()

                // アクションボタン
                HStack {
                    Button(action: {
                        startEyedropperSampling()
                    }) {
                        HStack(spacing: 4) {
                            Image(systemName: "eyedropper.halffull")
                            Text("スポイトで色を読み取って追加")
                        }
                        .font(.caption)
                    }
                    .buttonStyle(.borderedProminent)

                    Button(action: {
                        appState.saveUndoSnapshot()
                        let newRule = ColorReplacementRule(
                            name: "色変え #\(part.colorReplacements.count + 1)",
                            sourceColorHex: "#D52020",
                            targetColorHex: "#8A2BE2",
                            tolerance: 0.35,
                            smoothness: 0.15,
                            preserveLuminosity: true
                        )
                        appState.currentCharacter.parts[partIndex].colorReplacements.append(newRule)
                    }) {
                        HStack(spacing: 4) {
                            Image(systemName: "plus")
                            Text("ルール手動追加")
                        }
                        .font(.caption)
                    }
                    .buttonStyle(.bordered)

                    Spacer()

                    if !part.colorReplacements.isEmpty {
                        Button("全消去") {
                            appState.saveUndoSnapshot()
                            appState.currentCharacter.parts[partIndex].colorReplacements.removeAll()
                        }
                        .font(.caption2)
                        .buttonStyle(.plain)
                        .foregroundColor(.red)
                    }
                }

                // ルールリスト
                if part.colorReplacements.isEmpty {
                    VStack(spacing: 6) {
                        Image(systemName: "eyedropper.and.waves.of.air")
                            .font(.largeTitle)
                            .foregroundColor(.secondary.opacity(0.6))
                        Text("ピンポイント色変えルールが登録されていません")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Text("「スポイトで色を読み取って追加」を押すと、画面上のイラストをクリックして特定色を瞬時に置き換えられます。")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(Color.secondary.opacity(0.05))
                    .cornerRadius(8)
                } else {
                    VStack(spacing: 10) {
                        ForEach(Array(part.colorReplacements.enumerated()), id: \.element.id) { ruleIdx, rule in
                            colorReplacementRuleCard(rule: rule, ruleIndex: ruleIdx, partIndex: partIndex)
                        }
                    }
                }
            }
            .padding(6)
        }
    }

    // 個別のピンポイント色変えルールカード
    private func colorReplacementRuleCard(rule: ColorReplacementRule, ruleIndex: Int, partIndex: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            // 上段: 有効化トグル、ルール名、削除ボタン
            HStack(spacing: 6) {
                Toggle("", isOn: Binding(
                    get: { rule.isEnabled },
                    set: { val in
                        appState.currentCharacter.parts[partIndex].colorReplacements[ruleIndex].isEnabled = val
                    }
                ))
                .toggleStyle(.checkbox)

                TextField("ルール名", text: Binding(
                    get: { rule.name },
                    set: { val in
                        appState.currentCharacter.parts[partIndex].colorReplacements[ruleIndex].name = val
                    }
                ))
                .font(.caption)
                .textFieldStyle(.roundedBorder)

                Spacer()

                Button(action: {
                    appState.saveUndoSnapshot()
                    appState.currentCharacter.parts[partIndex].colorReplacements.remove(at: ruleIndex)
                }) {
                    Image(systemName: "trash")
                        .foregroundColor(.red)
                }
                .buttonStyle(.plain)
                .help("この色変えルールを削除")
            }

            // 中段: 元カラー (スポイト) ➔ 置換先カラー
            HStack(spacing: 12) {
                // 置換元カラー
                VStack(alignment: .leading, spacing: 3) {
                    Text("置き換え元色:")
                        .font(.caption2)
                        .foregroundColor(.secondary)

                    HStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Color(charHex: rule.sourceColorHex))
                            .frame(width: 24, height: 24)
                            .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color.secondary.opacity(0.5), lineWidth: 1))

                        Text(rule.sourceColorHex)
                            .font(.system(size: 10, design: .monospaced))

                        ColorPicker("", selection: Binding(
                            get: { Color(charHex: rule.sourceColorHex) },
                            set: { appState.currentCharacter.parts[partIndex].colorReplacements[ruleIndex].sourceColorHex = $0.toCharHex() }
                        ))
                        .labelsHidden()

                        Button(action: {
                            startEyedropperSampling(for: ruleIndex)
                        }) {
                            Image(systemName: "eyedropper.halffull")
                                .font(.caption)
                        }
                        .buttonStyle(.bordered)
                        .help("スポイトツールで画面上の色をクリックして取得")
                    }
                }

                Image(systemName: "arrow.right.circle.fill")
                    .font(.title3)
                    .foregroundColor(.accentColor)

                // 置換先カラー
                VStack(alignment: .leading, spacing: 3) {
                    Text("置き換え先色:")
                        .font(.caption2)
                        .foregroundColor(.secondary)

                    HStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Color(charHex: rule.targetColorHex))
                            .frame(width: 24, height: 24)
                            .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color.secondary.opacity(0.5), lineWidth: 1))

                        Text(rule.targetColorHex)
                            .font(.system(size: 10, design: .monospaced))

                        ColorPicker("", selection: Binding(
                            get: { Color(charHex: rule.targetColorHex) },
                            set: { appState.currentCharacter.parts[partIndex].colorReplacements[ruleIndex].targetColorHex = $0.toCharHex() }
                        ))
                        .labelsHidden()
                    }
                }
            }

            // 代表色パレットチップ
            HStack(spacing: 5) {
                Text("代表色:")
                    .font(.caption2)
                    .foregroundColor(.secondary)

                let palette = [
                    ("#8A2BE2", "紫"),
                    ("#1E90FF", "青"),
                    ("#00CED1", "水"),
                    ("#2E8B57", "緑"),
                    ("#FFD700", "黄"),
                    ("#FF8C00", "橙"),
                    ("#FF69B4", "桃"),
                    ("#DC143C", "赤"),
                    ("#2B2B36", "黒"),
                    ("#F5F5F5", "白")
                ]
                ForEach(palette, id: \.0) { hex, tip in
                    Button(action: {
                        appState.currentCharacter.parts[partIndex].colorReplacements[ruleIndex].targetColorHex = hex
                    }) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color(charHex: hex))
                            .frame(width: 16, height: 16)
                            .overlay(
                                RoundedRectangle(cornerRadius: 2)
                                    .stroke(rule.targetColorHex.uppercased() == hex ? Color.accentColor : Color.secondary.opacity(0.4), lineWidth: rule.targetColorHex.uppercased() == hex ? 2 : 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .help(tip)
                }
            }

            // 詳細設定 (折りたたみ)
            DisclosureGroup("詳細パラメータ調整 (許容度・陰影保持)") {
                VStack(spacing: 8) {
                    HStack {
                        Text("許容範囲 (Tolerance):")
                        Spacer()
                        Text("\(Int(rule.tolerance * 100))%").monospacedDigit()
                    }
                    .font(.caption)
                    Slider(value: Binding(
                        get: { rule.tolerance },
                        set: { appState.currentCharacter.parts[partIndex].colorReplacements[ruleIndex].tolerance = $0 }
                    ), in: 0.05...0.80)

                    HStack {
                        Text("境界の滑らかさ (Smoothness):")
                        Spacer()
                        Text("\(Int(rule.smoothness * 100))%").monospacedDigit()
                    }
                    .font(.caption)
                    Slider(value: Binding(
                        get: { rule.smoothness },
                        set: { appState.currentCharacter.parts[partIndex].colorReplacements[ruleIndex].smoothness = $0 }
                    ), in: 0.01...0.35)

                    Toggle(isOn: Binding(
                        get: { rule.preserveLuminosity },
                        set: { appState.currentCharacter.parts[partIndex].colorReplacements[ruleIndex].preserveLuminosity = $0 }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("陰影・立体感を維持 (シワやハイライトを残す)")
                                .font(.caption)
                            Text("ONにすると服のシワや立体的な光と影の陰影を保ったまま変色します")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }

                    HStack {
                        Text("判定方式:")
                            .font(.caption)
                        Picker("", selection: Binding(
                            get: { rule.matchMode },
                            set: { appState.currentCharacter.parts[partIndex].colorReplacements[ruleIndex].matchMode = $0 }
                        )) {
                            Text("色相・彩度 (広域・おすすめ)").tag("色相・彩度")
                            Text("RGB距離 (厳密)").tag("RGB距離")
                        }
                        .pickerStyle(.menu)
                    }
                }
                .padding(.top, 4)
            }
            .font(.caption)
        }
        .padding(8)
        .background(Color.secondary.opacity(0.08))
        .cornerRadius(6)
    }

    // クイックプリセット適用ヘルパー
    private func applyQuickColorPreset(name: String, sourceHex: String, targetHex: String, partIndex: Int) {
        appState.saveUndoSnapshot()
        let rule = ColorReplacementRule(
            name: name,
            sourceColorHex: sourceHex,
            targetColorHex: targetHex,
            tolerance: 0.38,
            smoothness: 0.15,
            preserveLuminosity: true
        )
        appState.currentCharacter.parts[partIndex].colorReplacements.append(rule)
        appState.log("ピンポイント色変えプリセット『\(name)』を適用しました")
    }

    // スポイトによる色読み取り開始
    private func startEyedropperSampling(for ruleIndex: Int? = nil) {
        let sampler = NSColorSampler()
        sampler.show { selectedColor in
            guard let color = selectedColor else {
                DispatchQueue.main.async {
                    if activeTool == .eyedropper {
                        activeTool = .select
                    }
                }
                return
            }
            DispatchQueue.main.async {
                appState.saveUndoSnapshot()
                let hex = color.toHex()
                if selectedPartIndex < appState.currentCharacter.parts.count {
                    if let rIdx = ruleIndex, rIdx < appState.currentCharacter.parts[selectedPartIndex].colorReplacements.count {
                        appState.currentCharacter.parts[selectedPartIndex].colorReplacements[rIdx].sourceColorHex = hex
                        appState.log("スポイトで置換元色 \(hex) を再取得しました")
                    } else {
                        let newRule = ColorReplacementRule(
                            name: "色変え (\(hex))",
                            sourceColorHex: hex,
                            targetColorHex: "#8A2BE2",
                            tolerance: 0.35,
                            smoothness: 0.15,
                            preserveLuminosity: true
                        )
                        appState.currentCharacter.parts[selectedPartIndex].colorReplacements.append(newRule)
                        appState.log("スポイトで色 \(hex) を読み取り、ピンポイント色変えルールを追加しました")
                    }
                }
                if activeTool == .eyedropper {
                    activeTool = .select
                }
            }
        }
    }

    // カラーティント (着色) セクション
    private func colorTintSection(part: CharacterPart, partIndex: Int) -> some View {
        GroupBox(label: Text("カラーティント (着色)")) {
            VStack(spacing: 8) {
                HStack {
                    Text("ティントカラー:")
                    Spacer()
                    ColorPicker("", selection: Binding(
                        get: { Color(charHex: part.colorTintHex) },
                        set: { appState.currentCharacter.parts[partIndex].colorTintHex = $0.toCharHex() }
                    ))
                }
                .font(.caption)

                HStack {
                    Button("白 (標準)") { appState.currentCharacter.parts[partIndex].colorTintHex = "#FFFFFF" }
                    Button("赤") { appState.currentCharacter.parts[partIndex].colorTintHex = "#FF5555" }
                    Button("青") { appState.currentCharacter.parts[partIndex].colorTintHex = "#5555FF" }
                    Button("黄") { appState.currentCharacter.parts[partIndex].colorTintHex = "#FFFF55" }
                    Button("黒 (影)") { appState.currentCharacter.parts[partIndex].colorTintHex = "#333333" }
                }
                .font(.caption2)
                .buttonStyle(.bordered)
            }
            .padding(6)
        }
    }

    // 色調補正セクション
    private func colorAdjustmentsSection(part: CharacterPart, partIndex: Int) -> some View {
        GroupBox(label: Text("色調補正 (Color Adjustments)")) {
            VStack(spacing: 8) {
                HStack {
                    Text("色相 (Hue):")
                    Spacer()
                    Text("\(Int(part.hue))°").monospacedDigit()
                }
                .font(.caption)
                Slider(value: Binding(
                    get: { part.hue },
                    set: { appState.currentCharacter.parts[partIndex].hue = $0 }
                ), in: -180...180)

                HStack {
                    Text("彩度 (Saturation):")
                    Spacer()
                    Text("\(Int(part.saturation * 100))%").monospacedDigit()
                }
                .font(.caption)
                Slider(value: Binding(
                    get: { part.saturation },
                    set: { appState.currentCharacter.parts[partIndex].saturation = $0 }
                ), in: 0.0...2.0)

                HStack {
                    Text("明度 (Brightness):")
                    Spacer()
                    Text("\(Int(part.brightness * 100))%").monospacedDigit()
                }
                .font(.caption)
                Slider(value: Binding(
                    get: { part.brightness },
                    set: { appState.currentCharacter.parts[partIndex].brightness = $0 }
                ), in: -0.8...0.8)

                HStack {
                    Text("コントラスト:")
                    Spacer()
                    Text("\(Int(part.contrast * 100))%").monospacedDigit()
                }
                .font(.caption)
                Slider(value: Binding(
                    get: { part.contrast },
                    set: { appState.currentCharacter.parts[partIndex].contrast = $0 }
                ), in: 0.2...2.0)
            }
            .padding(6)
        }
    }

    // MARK: - 4-4. 拡張機能タブ (PSDTool / Photoshop / Pixelmator Pro / 独自機能)
    // MARK: - AI 立ち絵・衣装・背景ジェネレーターカード
    private var aiCharacterGeneratorCard: some View {
        GroupBox(label: Label("✨ AI 立ち絵・衣装・背景ジェネレーター", systemImage: "sparkles.rectangle.stack.fill")) {
            VStack(alignment: .leading, spacing: 10) {
                Text("登録済みの外部AI画像生成API（Imagen 3/4・GPT Image 1・Stable Image・FLUX等）と連携し、自由なプロンプトから立ち絵パーツや背景を直接生成・取り込みます。")
                    .font(.caption2)
                    .foregroundColor(.secondary)

                // 生成種別選択
                Picker("生成種別:", selection: $aiPartType) {
                    Text("👤 立ち絵パーツ (レイヤー追加)").tag("part")
                    Text("🌄 背景画像 (最背面に配置)").tag("background")
                }
                .pickerStyle(.segmented)

                // クイックキャラクターサジェスト
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        Button("博麗霊夢") { aiPrompt = "博麗霊夢 笑顔 巫女服 赤リボン 立ち絵" }.buttonStyle(.bordered).font(.caption2)
                        Button("霧雨魔理沙") { aiPrompt = "霧雨魔理沙 魔法使い帽子 金髪 笑顔 立ち絵" }.buttonStyle(.bordered).font(.caption2)
                        Button("古明地こいし") { aiPrompt = "古明地こいし 第3の目 帽子 笑顔 立ち絵" }.buttonStyle(.bordered).font(.caption2)
                        Button("十六夜咲夜") { aiPrompt = "十六夜咲夜 メイド服 ナイフ 微笑み 立ち絵" }.buttonStyle(.bordered).font(.caption2)
                        Button("魂魄妖夢") { aiPrompt = "魂魄妖夢 楼観剣 凛々しい表情 立ち絵" }.buttonStyle(.bordered).font(.caption2)
                        Button("東風谷早苗") { aiPrompt = "東風谷早苗 巫女服 カエル髪飾り 立ち絵" }.buttonStyle(.bordered).font(.caption2)
                        Button("フランドール") { aiPrompt = "フランドール・スカーレット 虹色の翼 笑顔 立ち絵" }.buttonStyle(.bordered).font(.caption2)
                    }
                }

                // プロンプト入力欄
                VStack(alignment: .leading, spacing: 4) {
                    Text("生成プロンプト:").font(.caption).bold()
                    TextField("例: 博麗霊夢 笑顔 巫女服 立ち絵 高解像度", text: $aiPrompt)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption)
                }

                // AI状態＆生成ボタン
                HStack {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(aiImageService.hasConfiguredExternalImageAPI ? Color.green : Color.blue)
                            .frame(width: 6, height: 6)
                        Text(aiImageService.activeEngineSummary)
                            .font(.caption2)
                            .lineLimit(1)
                            .foregroundColor(.secondary)
                    }

                    Spacer()

                    Button(action: {
                        isAIGeneratingPart = true
                        aiImageService.selectedOutputType = .image
                        aiImageService.generateImage(userPrompt: aiPrompt) { item in
                            if let item = item {
                                if aiPartType == "background" {
                                    aiImageService.sendToCharacterMakerAsBackground(item: item)
                                } else {
                                    aiImageService.sendToCharacterMakerAsPart(item: item)
                                }
                            }
                            isAIGeneratingPart = false
                        }
                    }) {
                        HStack(spacing: 6) {
                            if isAIGeneratingPart || aiImageService.isGenerating {
                                ProgressView().controlSize(.small)
                                Text("生成中...")
                            } else {
                                Image(systemName: "sparkles")
                                Text(aiPartType == "background" ? "AI背景を生成して設定" : "AI立ち絵を生成して追加")
                                    .bold()
                            }
                        }
                        .font(.caption)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isAIGeneratingPart || aiImageService.isGenerating || aiPrompt.isEmpty)
                }
            }
            .padding(8)
        }
    }

    private var extensionsTabContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("アプリ拡張機能")
                .font(.headline)

            // ✨ AI立ち絵・衣装・背景ジェネレーター (外部AI画像生成API統合)
            aiCharacterGeneratorCard

            // PSDTool 拡張 (PSDTool_files完全統合)
            GroupBox(label: Label("東方キャラ立絵スタジオ (PSD差分・表情一括書き出し)", systemImage: "sparkles")) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("東方キャラ立絵スタジオを完全統合。全レイヤーツリー展開、表情・ポーズ差分パーツ自動分類、ワンクリックプリセット、色彩変換・スポイト色置換、全表情一括ZIP書き出しが利用可能です。")
                        .font(.caption2)
                        .foregroundColor(.secondary)

                    HStack(spacing: 8) {
                        Button(action: { usePSDStudioCanvas = true }) {
                            Label("🌸 立絵スタジオを開く", systemImage: "arrow.up.forward.app")
                        }
                        .buttonStyle(.borderedProminent)

                        Button("外部PSDを開く...") {
                            usePSDStudioCanvas = true
                            psdService.openLocalPSDFileDialog()
                        }
                        .buttonStyle(.bordered)
                    }

                    Divider()

                    Text("東方Project 立ち絵PSDを開く:").font(.caption).bold()
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(psdService.availablePresets.prefix(8)) { preset in
                                Button(preset.characterName) {
                                    usePSDStudioCanvas = true
                                    psdService.loadPSD(filePath: preset.path)
                                }
                                .buttonStyle(.bordered)
                                .font(.caption2)
                            }
                        }
                    }
                }
                .padding(6)
            }

            // Photoshop拡張
            GroupBox(label: Label("Adobe Photoshop 拡張機能", systemImage: "sparkles")) {
                VStack(alignment: .leading, spacing: 8) {
                    if selectedPartIndex < appState.currentCharacter.parts.count {
                        let part = appState.currentCharacter.parts[selectedPartIndex]
                        Picker("合成モード (Blend Mode):", selection: Binding(
                            get: { part.blendMode },
                            set: { appState.currentCharacter.parts[selectedPartIndex].blendMode = $0 }
                        )) {
                            Text("通常 (Normal)").tag("通常")
                            Text("乗算 (Multiply)").tag("乗算")
                            Text("スクリーン (Screen)").tag("スクリーン")
                            Text("オーバーレイ (Overlay)").tag("オーバーレイ")
                            Text("ソフトライト (Soft Light)").tag("ソフトライト")
                        }
                        .pickerStyle(.menu)

                        Divider()

                        Text("レイヤースタイル:").font(.caption).bold()
                        HStack {
                            filterToggle(name: "ドロップシャドウ", targetIndex: selectedPartIndex)
                            filterToggle(name: "境界線", targetIndex: selectedPartIndex)
                        }
                    } else {
                        Text("パーツを選択すると適用できます").font(.caption).foregroundColor(.secondary)
                    }
                }
                .padding(6)
            }

            // Pixelmator Pro拡張
            GroupBox(label: Label("Pixelmator Pro 拡張機能", systemImage: "wand.and.stars")) {
                VStack(alignment: .leading, spacing: 8) {
                    if selectedPartIndex < appState.currentCharacter.parts.count {
                        Text("スマートフィルター:").font(.caption).bold()
                        HStack {
                            filterToggle(name: "シャープ", targetIndex: selectedPartIndex)
                            filterToggle(name: "ぼかし", targetIndex: selectedPartIndex)
                        }
                        HStack {
                            filterToggle(name: "セピア", targetIndex: selectedPartIndex)
                            filterToggle(name: "モノクロ", targetIndex: selectedPartIndex)
                        }
                    } else {
                        Text("パーツを選択すると適用できます").font(.caption).foregroundColor(.secondary)
                    }
                }
                .padding(6)
            }

            // 独自機能 (仕様書補足事項: 箒跨り、第3の目等)
            GroupBox(label: Label("独自組み立てプリセット (仕様書補足事項)", systemImage: "star.fill")) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("仕様書補足事項に記載の特殊組み立てアクション:")
                        .font(.caption2)
                        .foregroundColor(.secondary)

                    Button("🧹 魔理沙: 箒に跨るポーズを自動組み立て") {
                        assembleMarisaBroomPose()
                    }
                    .buttonStyle(.bordered)
                    .font(.caption)

                    Button("👁️ こいし: 第3の目の開閉差分を追加") {
                        assembleKoishiEyePose()
                    }
                    .buttonStyle(.bordered)
                    .font(.caption)
                }
                .padding(6)
            }
        }
    }

    private func filterToggle(name: String, targetIndex: Int) -> some View {
        let isApplied = appState.currentCharacter.parts[targetIndex].filterEffects.contains(name)
        return Button(action: {
            appState.saveUndoSnapshot()
            if isApplied {
                appState.currentCharacter.parts[targetIndex].filterEffects.removeAll(where: { $0 == name })
            } else {
                appState.currentCharacter.parts[targetIndex].filterEffects.append(name)
            }
        }) {
            HStack(spacing: 4) {
                Image(systemName: isApplied ? "checkmark.square.fill" : "square")
                Text(name).font(.caption2)
            }
        }
        .buttonStyle(.plain)
    }

    // 仕様書補足事項の魔理沙の箒跨り組み立て
    private func assembleMarisaBroomPose() {
        appState.loadCharacterPreset(name: "霧雨魔理沙")
        appState.saveUndoSnapshot()
        // 箒パーツがなければ探索して追加
        let broomPath = "\(TohoStudioPaths.shared.basePath)/Documents/動画用/キャラクター/主人公たち/霧雨魔理沙/霧雨魔理沙（バトルっぽい）/箒.png"
        if !appState.currentCharacter.parts.contains(where: { $0.name.contains("箒") }) {
            let broomPart = CharacterPart(
                name: "箒 (跨りアイテム)",
                assetPath: broomPath,
                offsetX: -30.0,
                offsetY: -50.0,
                scale: 1.2,
                rotation: -30.0,
                isVisible: true
            )
            appState.currentCharacter.parts.insert(broomPart, at: 0) // 奥に配置
        }
        appState.log("独自機能: 魔理沙が箒に跨っている状態を自動組み立てしました (仕様書補足事項 614行目)")
    }

    // 仕様書補足事項のこいしの第3の目差分組み立て
    private func assembleKoishiEyePose() {
        appState.loadCharacterPreset(name: "古明地こいし")
        appState.saveUndoSnapshot()
        let eyePath = "\(TohoStudioPaths.shared.basePath)/Documents/動画用/手作り素材/psdtool/古明地姉妹/古明地こいし/帽子目なし目閉じ小口開け頬照り.png"
        if !appState.currentCharacter.parts.contains(where: { $0.name.contains("第3の目") }) {
            let eyePart = CharacterPart(
                name: "第3の目 (開閉差分)",
                assetPath: eyePath,
                offsetX: 110.0,
                offsetY: 70.0,
                scale: 0.5,
                rotation: 10.0,
                isVisible: true
            )
            appState.currentCharacter.parts.append(eyePart)
        }
        appState.log("独自機能: こいしの第3の目が開いている差分パーツを組み立てました (仕様書補足事項 614行目)")
    }

    // MARK: - 5. モーダルダイアログ群

    // パーツ追加ダイアログ
    private var addPartDialogView: some View {
        VStack(spacing: 16) {
            Text("新規パーツの追加")
                .font(.headline)

            VStack(spacing: 8) {
                Button("🧹 箒パーツを追加 (魔理沙用アイテム)") {
                    let broomPath = "\(TohoStudioPaths.shared.basePath)/Documents/動画用/キャラクター/主人公たち/霧雨魔理沙/霧雨魔理沙（バトルっぽい）/箒.png"
                    let part = CharacterPart(name: "箒パーツ", assetPath: broomPath, offsetX: -20, offsetY: -30, scale: 1.0)
                    appState.currentCharacter.parts.append(part)
                    showAddPartDialog = false
                }
                .buttonStyle(.bordered)

                Button("🎩 帽子パーツを追加 (魔理沙)") {
                    let hatPath = "\(TohoStudioPaths.shared.basePath)/Documents/動画用/キャラクター/主人公たち/霧雨魔理沙/霧雨魔理沙/霧雨魔理沙/帽子.png"
                    let part = CharacterPart(name: "帽子パーツ", assetPath: hatPath, offsetX: 0, offsetY: 220, scale: 1.0)
                    appState.currentCharacter.parts.append(part)
                    showAddPartDialog = false
                }
                .buttonStyle(.bordered)

                Button("👁️ 第3の目パーツを追加 (こいし)") {
                    let eyePath = "\(TohoStudioPaths.shared.basePath)/Documents/動画用/手作り素材/psdtool/古明地姉妹/古明地こいし/帽子目なし目閉じ小口開け頬照り.png"
                    let part = CharacterPart(name: "第3の目パーツ", assetPath: eyePath, offsetX: 90, offsetY: 60, scale: 0.5)
                    appState.currentCharacter.parts.append(part)
                    showAddPartDialog = false
                }
                .buttonStyle(.bordered)

                Divider()

                Button("ローカル画像ファイルからパーツ追加...") {
                    showAddPartDialog = false
                    let panel = NSOpenPanel()
                    panel.allowedContentTypes = [.png, .jpeg]
                    if panel.runModal() == .OK, let url = panel.url {
                        let name = url.deletingPathExtension().lastPathComponent
                        let part = CharacterPart(name: name, assetPath: url.path, scale: 1.0)
                        appState.currentCharacter.parts.append(part)
                        appState.log("パーツを追加しました: \(name)")
                    }
                }
                .buttonStyle(.borderedProminent)
            }

            HStack {
                Spacer()
                Button("閉じる") { showAddPartDialog = false }
            }
        }
        .padding(20)
        .frame(width: 420)
    }

    // 読み込みダイアログ (仕様書 Slide-3463564 準拠)
    private var loadDialogView: some View {
        VStack(spacing: 16) {
            Text("キャラクター立ち絵の読み込み (Slide-3463564)")
                .font(.headline)

            VStack(spacing: 10) {
                Button("素材スタジオから読み込む") {
                    showLoadDialog = false
                    appState.currentModule = .materialStudio
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)

                Button("JPEG / PNG 画像を読み込む") {
                    showLoadDialog = false
                    let panel = NSOpenPanel()
                    panel.allowedContentTypes = [.png, .jpeg]
                    if panel.runModal() == .OK, let url = panel.url {
                        appState.saveUndoSnapshot()
                        let name = url.deletingPathExtension().lastPathComponent
                        let part = CharacterPart(name: "ベース立ち絵", assetPath: url.path, scale: 1.0)
                        appState.currentCharacter = CharacterModel(
                            name: name,
                            baseImagePath: url.path,
                            parts: [part],
                            expression: "通常"
                        )
                        appState.log("立ち絵画像を読み込みました: \(url.lastPathComponent)")
                    }
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)

                Button("既存ファイル (.tscm) を読み込む") {
                    showLoadDialog = false
                    let panel = NSOpenPanel()
                    panel.allowedContentTypes = [.json]
                    if panel.runModal() == .OK, let url = panel.url {
                        appState.loadCharacterProject(from: url)
                    }
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)

                Button("空のファイルを作成") {
                    showLoadDialog = false
                    appState.saveUndoSnapshot()
                    appState.currentCharacter = CharacterModel(name: "新規キャラクター", parts: [])
                    appState.log("空のキャラクター編集ファイルを作成しました")
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)
            }

            HStack {
                Spacer()
                Button("キャンセル") { showLoadDialog = false }
            }
        }
        .padding(24)
        .frame(width: 440)
    }

    // 書き出しダイアログ
    private var exportDialogView: some View {
        VStack(spacing: 18) {
            Text("立ち絵画像の書き出し (仕様書準拠)")
                .font(.headline)

            Picker("画像フォーマット", selection: $exportImageFormat) {
                Text("PNG (透過立ち絵)").tag("PNG (透過立ち絵)")
                Text("JPG (高解像度背景付き)").tag("JPG (高解像度背景付き)")
                Text("SVG (ベクター図形)").tag("SVG (ベクター図形)")
                Text("PSD (Photoshopレイヤー別)").tag("PSD (Photoshopレイヤー別)")
                Text("PXD (Pixelmatorプロジェクト)").tag("PXD (Pixelmatorプロジェクト)")
                Text("GDRAW (Google図形互換)").tag("GDRAW (Google図形互換)")
            }
            .pickerStyle(.menu)

            HStack {
                Button("キャンセル") { showExportDialog = false }
                Spacer()
                Button("素材スタジオへ書き出し") {
                    showExportDialog = false
                    let ext: String
                    switch exportImageFormat {
                    case "PNG (透過立ち絵)": ext = "png"
                    case "JPG (高解像度背景付き)": ext = "jpg"
                    case "SVG (ベクター図形)": ext = "svg"
                    case "PSD (Photoshopレイヤー別)": ext = "psd"
                    case "PXD (Pixelmatorプロジェクト)": ext = "pxd"
                    case "GDRAW (Google図形互換)": ext = "gdraw"
                    default: ext = "png"
                    }
                    let url = StorageManager.shared.uniqueExportFileURL(
                        module: .characterMaker,
                        baseName: "\(appState.currentCharacter.name)_\(appState.currentCharacter.expression)",
                        ext: ext
                    )
                    do {
                        try imageService.exportCharacterImage(
                            model: appState.currentCharacter,
                            format: exportImageFormat,
                            destinationURL: url
                        )
                        StorageManager.shared.syncExportedWork(localURL: url, module: .characterMaker)
                        V3StudioCoordinator.shared.showToast("素材スタジオ（AppsExport/CharacterMaker）へ保存しました: \(url.lastPathComponent)")
                        appState.log("立ち絵画像を素材スタジオへ書き出しました: \(url.lastPathComponent)")
                        appState.addHistory("書き出し: \(url.lastPathComponent)")
                    } catch {
                        appState.log("書き出しエラー: \(error.localizedDescription)", level: "ERROR")
                    }
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(width: 420)
    }

    // MARK: - 4-4. PSD差分タブ (PSDTool_files機能完全統合)
    private var psdTabContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("PSD立ち絵・差分設定")
                .font(.headline)

            // アプリケーション内ブラウザ起動コントロール
            GroupBox(label: Label("PSDTool アプリ内ブラウザ", systemImage: "macwindow")) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("PSDTool を TohoStudio 内蔵ブラウザで表示・操作します。")
                        .font(.caption2)
                        .foregroundColor(.secondary)

                    HStack(spacing: 8) {
                        Button(action: {
                            usePSDStudioCanvas = true
                            psdService.loadPSDToolPage()
                        }) {
                            Label("立絵スタジオ表示", systemImage: "sparkles")
                        }
                        .buttonStyle(.borderedProminent)
                        .font(.caption)

                        Button(action: {
                            usePSDStudioCanvas = false
                        }) {
                            Label("静止画キャンバス", systemImage: "paintbrush")
                        }
                        .buttonStyle(.bordered)
                        .font(.caption)
                    }

                    HStack(spacing: 8) {
                        Picker("", selection: Binding(
                            get: { psdService.sourceMode },
                            set: { newMode in
                                psdService.sourceMode = newMode
                                psdService.loadPSDToolPage()
                            }
                        )) {
                            ForEach(PSDToolService.PSDToolSourceMode.allCases, id: \.self) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)

                        Button("再保存HTML...") {
                            psdService.openCustomHTMLFileDialog()
                        }
                        .buttonStyle(.bordered)
                        .font(.caption2)
                        .help("ブラウザで再保存した PSDTool.html を選択")
                    }
                }
                .padding(6)
            }

            // 現在のファイル
            GroupBox(label: Label("読み込み中のPSD", systemImage: "photo.stack")) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(psdService.currentPsdName.isEmpty ? "未選択 (プリセットから選択可)" : psdService.currentPsdName)
                            .font(.caption)
                            .bold()
                            .lineLimit(1)
                        Spacer()
                        if psdService.isLoadingPSD {
                            ProgressView().scaleEffect(0.6)
                        }
                    }

                    HStack(spacing: 8) {
                        Button("外部PSDを開く...") {
                            psdService.openLocalPSDFileDialog()
                        }
                        .buttonStyle(.bordered)
                        .font(.caption)

                        Button("差分を反映") {
                            psdService.requestExport(target: "characterMaker")
                        }
                        .buttonStyle(.borderedProminent)
                        .font(.caption)
                    }
                }
                .padding(6)
            }

            // レンダリング設定
            GroupBox(label: Label("レンダリング設定", systemImage: "slider.horizontal.3")) {
                VStack(alignment: .leading, spacing: 10) {
                    Toggle("自動トリミング (余白自動切り抜き)", isOn: Binding(
                        get: { psdService.isAutoTrimEnabled },
                        set: { _ in psdService.toggleAutoTrim() }
                    ))
                    .toggleStyle(.switch)
                    .font(.caption)

                    Toggle("左右反転", isOn: Binding(
                        get: { psdService.isFlippedX },
                        set: { _ in psdService.toggleFlipX() }
                    ))
                    .toggleStyle(.switch)
                    .font(.caption)

                    Divider()

                    HStack {
                        Button("タイムライン配置") {
                            psdService.requestExport(target: "timeline")
                        }
                        .buttonStyle(.bordered)
                        .font(.caption)

                        Button("素材スタジオ保存") {
                            psdService.requestExport(target: "materialStudio")
                        }
                        .buttonStyle(.bordered)
                        .font(.caption)
                    }
                }
                .padding(6)
            }

            // 東方Project 立ち絵PSDプリセット (16種)
            GroupBox(label: Label("東方Project 立ち絵PSDプリセット (\(psdService.availablePresets.count)種)", systemImage: "person.2.fill")) {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(psdService.availablePresets) { preset in
                        Button(action: {
                            psdService.loadPSD(filePath: preset.path)
                            usePSDStudioCanvas = true
                        }) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(preset.name)
                                        .font(.caption)
                                        .bold()
                                    Text(preset.detail)
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                                Image(systemName: "arrow.right.circle")
                                    .font(.caption)
                                    .foregroundColor(.accentColor)
                            }
                            .padding(.vertical, 3)
                        }
                        .buttonStyle(.plain)
                        Divider()
                    }
                }
                .padding(6)
            }
        }
    }

    private func expressionEmoji(for expression: String) -> String {
        switch expression {
        case "通常": return "😐"
        case "微笑": return "🙂"
        case "笑顔": return "😄"
        case "怒り": return "😠"
        case "驚き": return "😲"
        case "泣く": return "😢"
        case "困惑": return "😵"
        case "不満": return "😤"
        case "余裕": return "😏"
        default: return "🙂"
        }
    }
}

// MARK: - Color Hex Helper for CharacterMaker
fileprivate extension Color {
    init(charHex: String) {
        var hexSanitized = charHex.trimmingCharacters(in: .whitespacesAndNewlines)
        hexSanitized = hexSanitized.replacingOccurrences(of: "#", with: "")

        var rgb: UInt64 = 0
        guard Scanner(string: hexSanitized).scanHexInt64(&rgb) else {
            self.init(.white)
            return
        }

        let r, g, b, a: Double
        if hexSanitized.count == 6 {
            r = Double((rgb & 0xFF0000) >> 16) / 255.0
            g = Double((rgb & 0x00FF00) >> 8) / 255.0
            b = Double(rgb & 0x0000FF) / 255.0
            a = 1.0
        } else if hexSanitized.count == 8 {
            r = Double((rgb & 0xFF000000) >> 24) / 255.0
            g = Double((rgb & 0x00FF0000) >> 16) / 255.0
            b = Double((rgb & 0x0000FF00) >> 8) / 255.0
            a = Double(rgb & 0x000000FF) / 255.0
        } else {
            self.init(.white)
            return
        }

        self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
    }

    func toCharHex() -> String {
        guard let nsColor = NSColor(self).usingColorSpace(.sRGB) else { return "#FFFFFF" }
        let r = Int(nsColor.redComponent * 255)
        let g = Int(nsColor.greenComponent * 255)
        let b = Int(nsColor.blueComponent * 255)
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}
