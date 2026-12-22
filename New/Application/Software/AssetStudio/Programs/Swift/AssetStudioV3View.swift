import Foundation
import SwiftUI
import AppKit
import UniformTypeIdentifiers
import TohoCore

// MARK: - AssetStudio v3.0.0 (AseetsStudio.key 8 Slides + main.key Slides 66-71 + guide.md 準拠)

public enum AssetStudioV3Tab: String, CaseIterable, Identifiable {
    case editFiles = "編集ファイル"
    case assetList = "素材一覧"
    case builtInApps = "内蔵ソフト一覧"
    case miniApps = "ミニソフト一覧"
    case other = "その他"

    public var id: String { rawValue }
}

public struct AssetStudioFileEntry: Identifiable, Hashable {
    public let id: String
    public let name: String
    public let path: String
    public let ext: String
    public let fileSizeBytes: Int64
    public let modifiedAt: Date
    public let sourceLabel: String
    public let relativeFolder: String

    public init(
        id: String,
        name: String,
        path: String,
        ext: String,
        fileSizeBytes: Int64,
        modifiedAt: Date,
        sourceLabel: String,
        relativeFolder: String = ""
    ) {
        self.id = id
        self.name = name
        self.path = path
        self.ext = ext
        self.fileSizeBytes = fileSizeBytes
        self.modifiedAt = modifiedAt
        self.sourceLabel = sourceLabel
        self.relativeFolder = relativeFolder
    }

    public var topLevelFolder: String? {
        guard !relativeFolder.isEmpty else { return nil }
        return relativeFolder.split(separator: "/").first.map(String.init)
    }
}

public struct AssetStudioV3View: View {
    @ObservedObject private var appState = AppState.shared
    @ObservedObject private var coordinator = V3StudioCoordinator.shared
    @ObservedObject private var entitlements = PaidEntitlementEngine.shared
    @ObservedObject private var paths = TohoStudioV3Paths.shared
    @ObservedObject private var storageManager = StorageManager.shared

    @State private var activeTab: AssetStudioV3Tab = .editFiles
    @State private var isIconGridMode: Bool = true
    @State private var searchQuery: String = ""
    @State private var selectedProjectExtFilter: String = "すべて" // tsmm / tssm / tscm / tsgm / tsssm (main.md 準拠)
    @State private var showOldProjectVersions: Bool = false
    @State private var selectedAssetChipFilter: String = "すべて"  // mp4 / mp3 / ymmp / jpg / Microsoft / Google / Apple / Adobe / テキスト
    @State private var selectedFolderFilter: String = "すべて"
    @State private var projectEntries: [AssetStudioFileEntry] = []
    @State private var assetEntries: [AssetStudioFileEntry] = []
    @State private var assetFolders: [String] = []
    @State private var systemOtherEntries: [AssetStudioFileEntry] = []

    // External Folder Import State
    @State private var importOptions = AssetStudioImportOptions()
    @State private var isShowingImportSettingsSheet: Bool = false
    @State private var isImportingItems: Bool = false
    @State private var isDropTargeted: Bool = false
    @State private var lastImportResult: AssetStudioImportResult? = nil
    @State private var isShowingImportResultAlert: Bool = false

    // Built-in Text/Code Editor Modal (main.md lines 872-873)
    @State private var isShowingTextEditor: Bool = false
    @State private var editingFileName: String = "new_extension.swift"
    @State private var editingFileContent: String = "// Toho-Studio \(V3StudioCoordinator.displayVersion) 追加機能・テキストファイル\n"
    @State private var isShowingRenameSheet: Bool = false
    @State private var renamingEntry: AssetStudioFileEntry? = nil
    @State private var newFileNameInput: String = ""

    private let projectExtChips = ["すべて", "tsmm", "tssm", "tscm", "tsgm", "tsssm"]
    private let assetFilterChips = ["すべて", "mp4", "mp3", "ymmp", "jpg", "Microsoft", "Google", "Apple", "Adobe", "テキスト", "書き出し作品"]

    public init() {}

    public var body: some View {
        HStack(spacing: 0) {
            // Left White Sidebar (Exact AseetsStudio.key Slides 3-7 + v3.0.1 External Folder Import)
            VStack(spacing: 10) {
                Text("素材スタジオ")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(.black)
                    .padding(.top, 14)
                    .padding(.bottom, 4)

                VStack(spacing: 8) {
                    ForEach(AssetStudioV3Tab.allCases) { tab in
                        V3KeynoteSidebarButton(tab.rawValue, isSelected: activeTab == tab, height: 42) {
                            activeTab = tab
                        }
                    }
                }

                Divider().padding(.vertical, 6)

                VStack(spacing: 6) {
                    V3KeynoteButton("素材をインポート", color: V3KeynoteTheme.primaryBlue, height: 32, font: .caption.bold()) {
                        importItemsIntoAssetStudio(allowFiles: true, allowDirectories: true)
                    }
                    .disabled(isImportingItems)

                    V3KeynoteButton("フォルダごと取り込む", color: V3KeynoteTheme.paleBlue, height: 30, font: .caption.bold()) {
                        importItemsIntoAssetStudio(allowFiles: false, allowDirectories: true)
                    }
                    .disabled(isImportingItems)

                    V3KeynoteButton("新規テキスト/コード作成", color: V3KeynoteTheme.paleBlue, height: 30, font: .caption.bold()) {
                        editingFileName = "custom_script.py"
                        editingFileContent = "# Toho-Studio \(V3StudioCoordinator.displayVersion) Custom Add-on\n"
                        isShowingTextEditor = true
                    }

                    HStack(spacing: 4) {
                        sidebarMiniActionButton("取り込み設定") { isShowingImportSettingsSheet = true }
                        sidebarMiniActionButton("ストア↗️") { coordinator.open(.store) }
                        sidebarMiniActionButton("クラウド↗️") { coordinator.open(.cloudAlignment) }
                    }
                }

                Spacer()

                Button("ドキュメント（ヘルプ）はこちら↗️") {
                    coordinator.openDocument(relativePath: nil, title: "Toho-Studio \(V3StudioCoordinator.displayVersion) 取扱説明書・ヘルプ")
                }
                .buttonStyle(.plain)
                .font(.caption.bold())
                .foregroundColor(.black)
                .underline()
                .multilineTextAlignment(.center)
                .padding(.bottom, 6)

                V3KeynoteButton("アプリトップ", color: V3KeynoteTheme.primaryBlue, height: 34, font: .caption.bold()) {
                    coordinator.returnToAppTop()
                }
                .padding(.bottom, 12)
            }
            .padding(.horizontal, 12)
            .frame(width: 225)
            .background(Color.white)
            .colorScheme(.light)

            // Right Main Area: Light-gray Top Bar (unified single search bar) + Dark Gray Content Canvas + Drag & Drop Folder Import
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(Color(white: 0.35))
                        TextField("", text: $searchQuery, prompt: Text("ファイル名・拡張子・キーワードで検索").foregroundColor(Color(white: 0.42)))
                            .textFieldStyle(.plain)
                            .foregroundColor(.black)
                        if !searchQuery.isEmpty {
                            Button { searchQuery = "" } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(Color(white: 0.45))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.white)
                    .cornerRadius(8)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.black.opacity(0.18), lineWidth: 1))
                    .frame(maxWidth: 340)

                    Spacer()
                    Text("TohoStudio \(V3StudioCoordinator.displayVersion)")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.black)
                        .fixedSize(horizontal: true, vertical: false)
                    Button(action: { coordinator.returnToAppTop() }) {
                        Image(systemName: "house.fill")
                            .foregroundColor(V3KeynoteTheme.primaryBlue)
                    }
                    .buttonStyle(.plain)
                    .help("アプリトップを表示")
                }
                .padding(.horizontal, 14)
                .frame(height: 40)
                .background(V3KeynoteTheme.miniAppTopBarGray)
                .colorScheme(.light)

                ZStack {
                    tabContentView
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color(red: 0.11, green: 0.12, blue: 0.14))
                        .environment(\.colorScheme, .dark)

                    if isDropTargeted {
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 3, dash: [8, 6]))
                            .background(Color.accentColor.opacity(0.16).cornerRadius(12))
                            .overlay(
                                VStack(spacing: 10) {
                                    Image(systemName: "folder.badge.plus")
                                        .font(.system(size: 44))
                                        .foregroundColor(.white)
                                    Text("ここにフォルダまたはファイルをドロップして素材スタジオへ取り込む")
                                        .font(.headline)
                                        .foregroundColor(.white)
                                    Text(importOptions.preserveFolderHierarchy ? "フォルダの階層構造を維持して AssetStudio/Asset にコピーします" : "配下のファイルをフラットに AssetStudio/Asset へコピーします")
                                        .font(.caption)
                                        .foregroundColor(.white.opacity(0.85))
                                }
                                .padding(24)
                            )
                            .padding(12)
                            .allowsHitTesting(false)
                    }

                    if isImportingItems {
                        ZStack {
                            Color.black.opacity(0.45)
                            VStack(spacing: 12) {
                                ProgressView()
                                    .controlSize(.large)
                                Text("フォルダ・素材を取り込み中...")
                                    .font(.headline)
                                    .foregroundColor(.white)
                            }
                            .padding(24)
                            .background(Color(white: 0.15))
                            .cornerRadius(12)
                            .shadow(radius: 8)
                        }
                    }
                }
                .onDrop(of: [UTType.fileURL], isTargeted: $isDropTargeted) { providers in
                    handleDroppedProviders(providers)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear { rescanAll() }
        .onChange(of: storageManager.lastSavedTime) { _ in rescanAll() }
        .onChange(of: showOldProjectVersions) { _ in rescanAll() }
        .sheet(isPresented: $isShowingTextEditor) { textCodeEditorSheet }
        .sheet(isPresented: $isShowingRenameSheet) { renameFileSheet }
        .sheet(isPresented: $isShowingImportSettingsSheet) { importSettingsSheet }
        .alert("取り込み完了（一部エラーあり）", isPresented: $isShowingImportResultAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            if let result = lastImportResult {
                Text(([result.summaryMessage] + Array(result.failedItems.prefix(5))).joined(separator: "\n"))
            }
        }
    }

    @ViewBuilder
    private var tabContentView: some View {
        switch activeTab {
        case .editFiles:
            editFilesTabView
        case .assetList:
            assetListTabView
        case .builtInApps:
            builtInAppsTabView
        case .miniApps:
            miniAppsTabView
        case .other:
            otherSystemAndPaidTabView
        }
    }

    // MARK: - Tab 1: 編集ファイル (tsmm, tssm, tscm, tsgm, tsssm — MaikingBook/main.md 準拠)

    private var editFilesTabView: some View {
        let filtered = projectEntries.filter { entry in
            let matchExt: Bool
            switch selectedProjectExtFilter {
            case "すべて": matchExt = true
            case "tsmm": matchExt = entry.ext == "tsmm" || entry.ext == "tsvm"
            case "tsssm": matchExt = entry.ext == "tsssm" || entry.ext == "tspm"
            default: matchExt = entry.ext == selectedProjectExtFilter
            }
            let matchSearch = searchQuery.isEmpty
                || entry.name.localizedCaseInsensitiveContains(searchQuery)
                || entry.sourceLabel.localizedCaseInsensitiveContains(searchQuery)
            return matchExt && matchSearch
        }
        return VStack(spacing: 10) {
            topSearchAndViewBar
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(projectExtChips, id: \.self) { chip in
                        chipButton(chip, selected: selectedProjectExtFilter == chip) {
                            selectedProjectExtFilter = chip
                        }
                    }
                    Divider().frame(height: 16)
                    Toggle("過去バージョン (Old) を表示", isOn: $showOldProjectVersions)
                        .toggleStyle(.checkbox)
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.9))
                }
                .padding(.horizontal, 14)
            }
            fileCollectionView(entries: filtered, allowDelete: true, onOpen: openProjectFile)
        }
        .padding(.top, 10)
    }

    // MARK: - Tab 2: 素材一覧 (9 Vendor/Extension Chips Gated by Paid Plan + Imported Folder Filter)

    private var assetListTabView: some View {
        let visibleChips = assetFilterChips
        let filtered = assetEntries.filter { entry in
            let matchSearch = searchQuery.isEmpty
                || entry.name.localizedCaseInsensitiveContains(searchQuery)
                || entry.relativeFolder.localizedCaseInsensitiveContains(searchQuery)
            let matchChip = matchesAssetChip(entry: entry, chip: selectedAssetChipFilter)
            let matchFolder: Bool
            if selectedFolderFilter == "すべて" {
                matchFolder = true
            } else {
                matchFolder = entry.sourceLabel == "Asset" && entry.topLevelFolder == selectedFolderFilter
            }
            return matchSearch && matchChip && matchFolder
        }
        return VStack(spacing: 10) {
            topSearchAndViewBar
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(visibleChips, id: \.self) { chip in
                        let isPaidLocked = (chip == "Adobe" || chip == "Apple") && entitlements.activeExtensionTier == .free && entitlements.activeSuperBundle == nil
                        chipButton(isPaidLocked ? "🔒 \(chip)" : chip, selected: selectedAssetChipFilter == chip) {
                            if isPaidLocked {
                                coordinator.showToast("\(chip) 形式の拡張子フィルターは有料プランで解放されます")
                                coordinator.openPaidApp(category: .addSupportedExtensions)
                            } else {
                                selectedAssetChipFilter = chip
                            }
                        }
                    }
                    if entitlements.activeExtensionTier != .yen300 {
                        Button("+ Adobe/Apple有料拡張子を解放") {
                            coordinator.openPaidApp(category: .addSupportedExtensions)
                        }
                        .buttonStyle(.link)
                        .font(.caption)
                    }
                }
                .padding(.horizontal, 14)
            }

            if !assetFolders.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Label("フォルダ:", systemImage: "folder.fill")
                            .font(.caption.bold())
                            .foregroundColor(.secondary)
                        chipButton("すべて", selected: selectedFolderFilter == "すべて") {
                            selectedFolderFilter = "すべて"
                        }
                        ForEach(assetFolders, id: \.self) { folder in
                            chipButton("📁 \(folder)", selected: selectedFolderFilter == folder) {
                                selectedFolderFilter = folder
                            }
                            .contextMenu {
                                Button("Finderで表示") {
                                    let folderPath = (paths.assetStudioAssetDir as NSString).appendingPathComponent(folder)
                                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: folderPath)])
                                }
                                Button("このフォルダごと削除", role: .destructive) {
                                    deleteAssetFolder(folder)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                }
            }

            fileCollectionView(entries: filtered, allowDelete: true, onOpen: openAssetFile)
        }
        .padding(.top, 10)
    }

    // MARK: - Tab 3: 内蔵ソフト一覧 (View-Only + Launchable)

    private var builtInAppsTabView: some View {
        let items = [V3AppDestination.movieMaker, .characterMaker, .soundMaker, .gameMaker, .slidesScenarioMaker].filter {
            searchQuery.isEmpty || $0.rawValue.localizedCaseInsensitiveContains(searchQuery) || $0.subtitle.localizedCaseInsensitiveContains(searchQuery)
        }
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("内蔵ソフト一覧（閲覧専用・クリックで起動）").font(.headline)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 14)], spacing: 14) {
                    ForEach(items) { dest in
                        launchTile(dest)
                    }
                }
            }
            .padding(18)
        }
    }

    // MARK: - Tab 4: ミニソフト一覧 (All 10 MiniApps, View-Only + Launchable)

    private var miniAppsTabView: some View {
        let items = V3AppDestination.miniApps.filter {
            searchQuery.isEmpty || $0.rawValue.localizedCaseInsensitiveContains(searchQuery) || $0.subtitle.localizedCaseInsensitiveContains(searchQuery)
        }
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("ミニソフト一覧（閲覧専用・クリックで起動）").font(.headline)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 14)], spacing: 14) {
                    ForEach(items) { dest in
                        launchTile(dest)
                    }
                }
            }
            .padding(18)
        }
    }

    // MARK: - Tab 5: その他 (Hidden System/Code Files + Launchable PaidProgram Softwares)

    private var otherSystemAndPaidTabView: some View {
        let filteredOther = systemOtherEntries.filter {
            searchQuery.isEmpty || $0.name.localizedCaseInsensitiveContains(searchQuery) || $0.sourceLabel.localizedCaseInsensitiveContains(searchQuery)
        }
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("PaidProgram（有料機能管理ソフト・ここから起動可能）").font(.headline)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 12)], spacing: 12) {
                    launchTile(.paidApp)
                    launchTile(.paidInfo)
                    ForEach(V3PaidCategory.allCases) { cat in
                        Button(action: { coordinator.openPaidApp(category: cat) }) {
                            HStack(spacing: 10) {
                                Image(systemName: "creditcard.fill").foregroundColor(.purple)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("PaidApp: \(cat.rawValue)").font(.subheadline.bold()).foregroundColor(.primary)
                                    Text("Software/PaidProgram/\(cat.rawValue)").font(.caption2).foregroundColor(.secondary)
                                }
                                Spacer()
                            }
                            .padding(12)
                            .background(Color(NSColor.controlBackgroundColor))
                            .cornerRadius(10)
                        }.buttonStyle(.plain)
                    }
                }

                Divider()
                HStack {
                    Text("システムファイル・プログラムコード（閲覧専用）").font(.headline)
                    Spacer()
                    Picker("表示形式", selection: $isIconGridMode) {
                        Label("アイコン式", systemImage: "square.grid.2x2").tag(true)
                        Label("リスト式", systemImage: "list.bullet").tag(false)
                    }.pickerStyle(.segmented).frame(width: 190)
                    Text("\(filteredOther.count) 件").font(.caption).foregroundColor(.secondary)
                }
                if isIconGridMode {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), spacing: 10)], spacing: 10) {
                        ForEach(filteredOther) { entry in
                            VStack(alignment: .leading, spacing: 4) {
                                Image(systemName: "chevron.left.forwardslash.chevron.right").foregroundColor(.secondary)
                                Text(entry.name).font(.caption.monospaced()).lineLimit(2)
                                Text(entry.sourceLabel).font(.caption2).foregroundColor(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8)
                            .background(Color(NSColor.controlBackgroundColor))
                            .cornerRadius(8)
                        }
                    }
                } else {
                    ForEach(filteredOther) { entry in
                        HStack {
                            Image(systemName: "chevron.left.forwardslash.chevron.right").foregroundColor(.secondary)
                            Text(entry.name).font(.caption.monospaced())
                            Spacer()
                            Text(entry.sourceLabel).font(.caption2).foregroundColor(.secondary)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
            .padding(18)
        }
    }

    // MARK: - Shared Subviews & File Helpers

    private func sidebarMiniActionButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption2.bold())
                .foregroundColor(.black)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 6)
                .padding(.vertical, 5)
                .background(Color(white: 0.90))
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.black.opacity(0.2), lineWidth: 1))
                .cornerRadius(5)
        }
        .buttonStyle(.plain)
    }

    private var topSearchAndViewBar: some View {
        HStack(spacing: 10) {
            Text(activeTab.rawValue)
                .font(.subheadline.bold())
                .foregroundColor(.white)
            Spacer()

            Picker("", selection: $isIconGridMode) {
                Label("アイコン式", systemImage: "square.grid.2x2").tag(true)
                Label("リスト式", systemImage: "list.bullet").tag(false)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 190)

            Button("更新") { rescanAll() }
                .buttonStyle(.bordered)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 14)
    }

    @ViewBuilder
    private func fileCollectionView(entries: [AssetStudioFileEntry], allowDelete: Bool, onOpen: @escaping (AssetStudioFileEntry) -> Void) -> some View {
        if entries.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "tray").font(.largeTitle).foregroundColor(.secondary)
                Text("表示するファイルがありません").foregroundColor(.secondary)
                if activeTab == .assetList {
                    Text("左の「フォルダごと取り込む」または Finder からのドラッグ＆ドロップで外部フォルダを一括追加できます")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if isIconGridMode {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                    ForEach(entries) { entry in
                        VStack(spacing: 6) {
                            Image(systemName: "doc.fill").font(.system(size: 32)).foregroundColor(.accentColor)
                            Text(entry.name).font(.caption.bold()).lineLimit(2).multilineTextAlignment(.center)
                            if !entry.relativeFolder.isEmpty {
                                Label(entry.relativeFolder, systemImage: "folder")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                            }
                            Text(entry.ext.isEmpty ? "FILE" : entry.ext.uppercased())
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity)
                        .background(Color(NSColor.controlBackgroundColor))
                        .cornerRadius(10)
                        .onTapGesture(count: 2) { onOpen(entry) }
                        .contextMenu {
                            Button("開く") { onOpen(entry) }
                            Button("Finderで表示") {
                                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: entry.path)])
                            }
                            Button("名称変更") {
                                renamingEntry = entry
                                newFileNameInput = entry.name
                                isShowingRenameSheet = true
                            }
                            if allowDelete {
                                Button("削除", role: .destructive) { deleteEntry(entry) }
                            }
                        }
                    }
                }
                .padding(14)
            }
        } else {
            List(entries) { entry in
                HStack {
                    Image(systemName: "doc.fill").foregroundColor(.accentColor)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.name).font(.body)
                        let folderPrefix = entry.relativeFolder.isEmpty ? entry.sourceLabel : "\(entry.sourceLabel) / \(entry.relativeFolder)"
                        Text("\(folderPrefix) — \(entry.path)").font(.caption2).foregroundColor(.secondary).lineLimit(1)
                    }
                    Spacer()
                    Text(ByteCountFormatter.string(fromByteCount: entry.fileSizeBytes, countStyle: .file))
                        .font(.caption2).foregroundColor(.secondary)
                    Button("開く") { onOpen(entry) }.buttonStyle(.bordered).controlSize(.small)
                    if allowDelete {
                        Button("削除", role: .destructive) { deleteEntry(entry) }.buttonStyle(.bordered).controlSize(.small)
                    }
                }
            }
        }
    }

    private func launchTile(_ dest: V3AppDestination) -> some View {
        Button(action: { coordinator.open(dest) }) {
            HStack(spacing: 12) {
                Image(systemName: dest.iconName)
                    .font(.title2)
                    .foregroundColor(dest.accentColor)
                    .frame(width: 44, height: 44)
                    .background(dest.accentColor.opacity(0.15))
                    .cornerRadius(10)
                VStack(alignment: .leading, spacing: 3) {
                    Text(dest.rawValue).font(.headline).foregroundColor(.primary)
                    Text(dest.subtitle).font(.caption2).foregroundColor(.secondary).lineLimit(2)
                }
                Spacer()
            }
            .padding(12)
            .background(Color(NSColor.controlBackgroundColor))
            .cornerRadius(12)
        }
        .buttonStyle(.plain)
    }

    private func chipButton(_ label: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.caption.bold())
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(selected ? Color.accentColor : Color(NSColor.controlBackgroundColor))
                .foregroundColor(selected ? .white : .primary)
                .cornerRadius(14)
        }
        .buttonStyle(.plain)
    }

    private var textCodeEditorSheet: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("テキスト / 追加機能コードエディタ").font(.title3.bold())
            TextField("ファイル名 (例: addon.swift / scenario.md)", text: $editingFileName).textFieldStyle(.roundedBorder)
            TextEditor(text: $editingFileContent)
                .font(.system(.body, design: .monospaced))
                .frame(minHeight: 280)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.3)))
            HStack {
                Button("キャンセル") { isShowingTextEditor = false }.buttonStyle(.bordered)
                Spacer()
                Button("素材スタジオに保存") {
                    let assetDir = paths.resolveWritableAssetStudioAssetDir()
                    let target = (assetDir as NSString).appendingPathComponent(editingFileName)
                    try? FileManager.default.createDirectory(atPath: assetDir, withIntermediateDirectories: true)
                    try? editingFileContent.write(toFile: target, atomically: true, encoding: .utf8)
                    isShowingTextEditor = false
                    rescanAll()
                    coordinator.showToast("素材スタジオへ保存しました: \(editingFileName)")
                }.buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(minWidth: 560, minHeight: 420)
    }

    private var renameFileSheet: some View {
        VStack(spacing: 14) {
            Text("ファイル名称変更").font(.headline)
            TextField("新しいファイル名", text: $newFileNameInput).textFieldStyle(.roundedBorder)
            HStack {
                Button("キャンセル") { isShowingRenameSheet = false }
                Spacer()
                Button("変更") {
                    if let entry = renamingEntry, !newFileNameInput.isEmpty {
                        let parent = (entry.path as NSString).deletingLastPathComponent
                        let dest = (parent as NSString).appendingPathComponent(newFileNameInput)
                        try? FileManager.default.moveItem(atPath: entry.path, toPath: dest)
                        rescanAll()
                    }
                    isShowingRenameSheet = false
                }.buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(minWidth: 380)
    }

    private var importSettingsSheet: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("フォルダ・素材取り込み設定").font(.title3.bold())
            Text("外部フォルダやファイルを素材スタジオ（AssetStudio/Asset）へ取り込む際の動作を設定します。")
                .font(.caption)
                .foregroundColor(.secondary)

            VStack(alignment: .leading, spacing: 6) {
                Text("現在の保存先フォルダ").font(.caption.bold())
                HStack {
                    Text(paths.assetStudioAssetDir)
                        .font(.caption.monospaced())
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                        .textSelection(.enabled)
                    Spacer()
                    Button("保存先を変更...") {
                        if let picked = TohoStudioPaths.presentFolderOpenPanel(
                            title: "素材スタジオのデータ保存先ルートを選択",
                            message: "Toho-Studio のデータ保存先フォルダを選択してください（配下に New/Application/Software/AssetStudio/Asset を作成します）",
                            initialPath: paths.applicationRoot
                        ) {
                            let directSoft = (picked as NSString).appendingPathComponent("Software")
                            let nextRoot = FileManager.default.fileExists(atPath: directSoft)
                                ? picked
                                : (picked as NSString).appendingPathComponent("New/Application")
                            paths.updateApplicationRoot(nextRoot)
                            rescanAll()
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
            .padding(10)
            .background(Color(NSColor.controlBackgroundColor))
            .cornerRadius(8)

            Picker("同名のファイル・フォルダがある場合", selection: $importOptions.conflictPolicy) {
                ForEach(AssetStudioImportConflictPolicy.allCases) { policy in
                    Text(policy.rawValue).tag(policy)
                }
            }
            .pickerStyle(.segmented)

            Toggle("フォルダの階層構造をそのまま維持して取り込む", isOn: $importOptions.preserveFolderHierarchy)
            Toggle("隠しファイル・システムファイル（.DS_Store / __MACOSX 等）を除外する", isOn: $importOptions.skipHiddenFiles)

            HStack {
                Button("閉じる") { isShowingImportSettingsSheet = false }
                    .buttonStyle(.bordered)
                Spacer()
                Button("フォルダを選択して取り込む") {
                    isShowingImportSettingsSheet = false
                    importItemsIntoAssetStudio(allowFiles: false, allowDirectories: true)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(minWidth: 500)
    }

    private func matchesAssetChip(entry: AssetStudioFileEntry, chip: String) -> Bool {
        if chip == "すべて" { return true }
        if chip == "書き出し作品" { return entry.sourceLabel == "AppsExport" }
        let e = entry.ext.lowercased()
        switch chip {
        case "mp4", "ymmp": return e == chip
        case "mp3": return ["mp3", "aac"].contains(e)
        case "jpg": return ["jpg", "jpeg", "png", "svg"].contains(e)
        case "Microsoft": return ["pptx", "docx", "xlsx", "wav"].contains(e)
        case "Google": return ["gslides", "gvid", "gdraw", "gdoc"].contains(e)
        case "Apple": return ["key", "mov", "fcpbundle", "pxd", "logicx", "aif", "m4a"].contains(e)
        case "Adobe": return ["psd", "prproj", "sesx", "ai"].contains(e)
        case "テキスト": return ["txt", "md", "csv", "json", "swift", "py"].contains(e)
        default: return true
        }
    }

    private func rescanAll() {
        let projectDirs: [(String, String)] = [
            ("MovieMaker", paths.resolveWritableProjectDir(for: "MovieMaker")),
            ("SoundMaker", paths.resolveWritableProjectDir(for: "SoundMaker")),
            ("CharacterMaker", paths.resolveWritableProjectDir(for: "CharacterMaker")),
            ("GameMaker", paths.resolveWritableProjectDir(for: "GameMaker")),
            ("Slides&ScenarioMaker", paths.resolveWritableProjectDir(for: "Slides&ScenarioMaker"))
        ]
        var projs: [AssetStudioFileEntry] = []
        for (label, dir) in projectDirs {
            let scanned = scanFiles(in: dir, sourceLabel: label, skipOld: !showOldProjectVersions)
                .filter { !$0.name.hasSuffix("_sync.json") && !$0.name.hasSuffix("_movie_sync.json") }
            projs.append(contentsOf: scanned)
        }
        projectEntries = projs.sorted { $0.modifiedAt > $1.modifiedAt }

        var assets = scanFiles(in: paths.assetStudioAssetDir, sourceLabel: "Asset", skipOld: false)
        assets.append(contentsOf: scanFiles(in: paths.assetStudioAppsExportDir, sourceLabel: "AppsExport", skipOld: false))
        assetEntries = assets
        assetFolders = AssetStudioFolderImportService.listTopLevelFolders(in: paths.assetStudioAssetDir)
        if selectedFolderFilter != "すべて" && !assetFolders.contains(selectedFolderFilter) {
            selectedFolderFilter = "すべて"
        }

        systemOtherEntries = scanFiles(in: paths.commonProgramDir, sourceLabel: "Program", skipOld: false)
        appState.syncMaterialsFromAssetStudio()
    }

    private func scanFiles(in dir: String, sourceLabel: String, skipOld: Bool) -> [AssetStudioFileEntry] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: dir), let enumerator = fm.enumerator(atPath: dir) else { return [] }
        var out: [AssetStudioFileEntry] = []
        for case let rel as String in enumerator {
            if rel.hasPrefix(".") || rel.contains("/.") || rel.contains("__pycache__") || rel.contains("__MACOSX") { continue }
            if skipOld && rel.hasPrefix("Old/") { continue }
            let full = (dir as NSString).appendingPathComponent(rel)
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: full, isDirectory: &isDir), !isDir.boolValue {
                let attrs = try? fm.attributesOfItem(atPath: full)
                let size = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
                let mod = (attrs?[.modificationDate] as? Date) ?? Date()
                let parentRel = (rel as NSString).deletingLastPathComponent
                let relativeFolder = (parentRel == "." || parentRel == "/") ? "" : parentRel
                out.append(AssetStudioFileEntry(
                    id: full,
                    name: (full as NSString).lastPathComponent,
                    path: full,
                    ext: (full as NSString).pathExtension.lowercased(),
                    fileSizeBytes: size,
                    modifiedAt: mod,
                    sourceLabel: sourceLabel,
                    relativeFolder: relativeFolder
                ))
            }
        }
        return out.sorted { $0.name < $1.name }
    }

    private func openProjectFile(_ entry: AssetStudioFileEntry) {
        let targetModule: SoftwareModule
        let targetDestination: V3AppDestination
        switch entry.ext {
        case "tsmm", "tsvm":
            targetModule = .movieMaker
            targetDestination = .movieMaker
        case "tscm":
            targetModule = .characterMaker
            targetDestination = .characterMaker
        case "tssm":
            targetModule = .soundMaker
            targetDestination = .soundMaker
        case "tsgm":
            targetModule = .gameMaker
            targetDestination = .gameMaker
        case "tsssm", "tspm":
            targetModule = .slideScenarioMaker
            targetDestination = .slidesScenarioMaker
        default:
            switch entry.sourceLabel {
            case "CharacterMaker": targetModule = .characterMaker; targetDestination = .characterMaker
            case "SoundMaker": targetModule = .soundMaker; targetDestination = .soundMaker
            case "GameMaker": targetModule = .gameMaker; targetDestination = .gameMaker
            case "Slides&ScenarioMaker": targetModule = .slideScenarioMaker; targetDestination = .slidesScenarioMaker
            default: targetModule = .movieMaker; targetDestination = .movieMaker
            }
        }
        _ = appState.loadProjectFile(at: entry.path, for: targetModule)
        coordinator.open(targetDestination)
        coordinator.showToast("編集ファイルを開きました: \(entry.name)")
    }

    private func openAssetFile(_ entry: AssetStudioFileEntry) {
        if ["txt", "md", "csv", "json", "swift", "py"].contains(entry.ext),
           let content = try? String(contentsOfFile: entry.path, encoding: .utf8) {
            editingFileName = entry.name
            editingFileContent = content
            isShowingTextEditor = true
        } else {
            NSWorkspace.shared.open(URL(fileURLWithPath: entry.path))
        }
    }

    private func importItemsIntoAssetStudio(allowFiles: Bool, allowDirectories: Bool) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = allowFiles
        panel.canChooseDirectories = allowDirectories
        panel.allowsMultipleSelection = true
        if allowDirectories && !allowFiles {
            panel.title = "外部フォルダを素材スタジオへ取り込む"
            panel.message = "取り込みたい外部フォルダを選択してください（複数選択可・階層構造ごとコピーします）"
            panel.prompt = "フォルダを取り込む"
        } else {
            panel.title = "素材・フォルダを素材スタジオへ取り込む"
            panel.message = "取り込みたいファイルまたはフォルダを選択してください（複数選択可）"
            panel.prompt = "取り込む"
        }

        if panel.runModal() == .OK, !panel.urls.isEmpty {
            performImport(urls: panel.urls)
        }
    }

    private func handleDroppedProviders(_ providers: [NSItemProvider]) -> Bool {
        let fileProviders = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        guard !fileProviders.isEmpty else { return false }

        let group = DispatchGroup()
        let lock = NSLock()
        var collectedURLs: [URL] = []

        for provider in fileProviders {
            group.enter()
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                defer { group.leave() }
                let resolvedURL: URL?
                if let data = item as? Data {
                    resolvedURL = URL(dataRepresentation: data, relativeTo: nil)
                } else if let url = item as? URL {
                    resolvedURL = url
                } else if let nsURL = item as? NSURL {
                    resolvedURL = nsURL as URL
                } else {
                    resolvedURL = nil
                }
                if let url = resolvedURL, url.isFileURL {
                    lock.lock()
                    collectedURLs.append(url)
                    lock.unlock()
                }
            }
        }

        group.notify(queue: .main) {
            if !collectedURLs.isEmpty {
                performImport(urls: collectedURLs)
            }
        }
        return true
    }

    private func performImport(urls: [URL]) {
        guard !urls.isEmpty else { return }
        let destRoot = paths.resolveWritableAssetStudioAssetDir()
        let options = importOptions
        isImportingItems = true

        DispatchQueue.global(qos: .userInitiated).async {
            let result = AssetStudioFolderImportService.importItems(
                urls: urls,
                into: destRoot,
                options: options
            )
            DispatchQueue.main.async {
                isImportingItems = false
                lastImportResult = result
                rescanAll()
                activeTab = .assetList
                if result.importedRootNames.count == 1, let folderName = result.importedRootNames.first {
                    selectedFolderFilter = folderName
                } else if result.importedFoldersCount > 0 {
                    selectedFolderFilter = "すべて"
                }
                coordinator.showToast(result.summaryMessage)
                appState.addHistory("素材スタジオ: \(result.summaryMessage)")
                if !result.failedItems.isEmpty {
                    isShowingImportResultAlert = true
                }
            }
        }
    }

    private func deleteAssetFolder(_ folderName: String) {
        let folderPath = (paths.assetStudioAssetDir as NSString).appendingPathComponent(folderName)
        try? FileManager.default.removeItem(atPath: folderPath)
        if selectedFolderFilter == folderName {
            selectedFolderFilter = "すべて"
        }
        rescanAll()
        coordinator.showToast("フォルダを削除しました: \(folderName)")
    }

    private func deleteEntry(_ entry: AssetStudioFileEntry) {
        try? FileManager.default.removeItem(atPath: entry.path)
        rescanAll()
        coordinator.showToast("削除しました: \(entry.name)")
    }
}
