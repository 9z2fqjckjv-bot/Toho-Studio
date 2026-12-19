import Foundation
import SwiftUI
import AppKit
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
}

public struct AssetStudioV3View: View {
    @ObservedObject private var appState = AppState.shared
    @ObservedObject private var coordinator = V3StudioCoordinator.shared
    @ObservedObject private var entitlements = PaidEntitlementEngine.shared
    @ObservedObject private var paths = TohoStudioV3Paths.shared

    @State private var activeTab: AssetStudioV3Tab = .editFiles
    @State private var isIconGridMode: Bool = true
    @State private var searchQuery: String = ""
    @State private var selectedProjectExtFilter: String = "すべて" // tsvm / tscm / tsmm / tsgm / tssm
    @State private var selectedAssetChipFilter: String = "すべて"  // mp4 / mp3 / ymmp / jpg / Microsoft / Google / Apple / Adobe / テキスト
    @State private var projectEntries: [AssetStudioFileEntry] = []
    @State private var assetEntries: [AssetStudioFileEntry] = []
    @State private var systemOtherEntries: [AssetStudioFileEntry] = []

    // Built-in Text/Code Editor Modal (main.md lines 872-873)
    @State private var isShowingTextEditor: Bool = false
    @State private var editingFileName: String = "new_extension.swift"
    @State private var editingFileContent: String = "// Toho-Studio v3.0.0 追加機能・テキストファイル\n"
    @State private var isShowingRenameSheet: Bool = false
    @State private var renamingEntry: AssetStudioFileEntry? = nil
    @State private var newFileNameInput: String = ""

    private let projectExtChips = ["すべて", "tsvm", "tscm", "tsmm", "tsgm", "tssm", "tsssm"]
    private let assetFilterChips = ["すべて", "mp4", "mp3", "ymmp", "jpg", "Microsoft", "Google", "Apple", "Adobe", "テキスト"]

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            // Shared Header (AseetsStudio.key Slides 3-7)
            HStack(spacing: 12) {
                AppLogoView(size: 32, cornerRadius: 8)
                VStack(alignment: .leading, spacing: 2) {
                    Text("素材スタジオ").font(.title2.bold())
                    Text("TohoStudio v3.0.0 — 全作品・編集ファイル・素材・クラウドの一元管理中枢")
                        .font(.caption).foregroundColor(.secondary)
                }
                Spacer()
                Button("ドキュメント（ヘルプ）はこちら↗️") {
                    coordinator.openDocument(relativePath: nil, title: "Toho-Studio v3.0.0 取扱説明書・ヘルプ")
                }
                .buttonStyle(.bordered)
                Button("アプリトップ") { coordinator.returnToAppTop() }
                    .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color(NSColor.controlBackgroundColor))

            Divider()

            HSplitView {
                // Left 5-Tab Shell (Exact Keynote Navigation)
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(AssetStudioV3Tab.allCases) { tab in
                        Button(action: { activeTab = tab }) {
                            HStack(spacing: 10) {
                                Image(systemName: icon(for: tab))
                                Text(tab.rawValue).font(.headline)
                                Spacer()
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(activeTab == tab ? Color.accentColor.opacity(0.18) : Color.clear)
                            .foregroundColor(activeTab == tab ? .accentColor : .primary)
                            .cornerRadius(8)
                        }
                        .buttonStyle(.plain)
                    }
                    Divider().padding(.vertical, 6)
                    Button("素材をインポート (cmd+e+i)") { importFilesIntoAssetStudio() }
                        .buttonStyle(.borderedProminent)
                        .frame(maxWidth: .infinity)
                    Button("新規テキスト/コード作成") {
                        editingFileName = "custom_script.py"
                        editingFileContent = "# Toho-Studio v3.0.0 Custom Add-on\n"
                        isShowingTextEditor = true
                    }
                    .buttonStyle(.bordered)
                    .frame(maxWidth: .infinity)
                    Button("ストアへ公開・出品↗️") { coordinator.open(.store) }
                        .buttonStyle(.bordered)
                        .frame(maxWidth: .infinity)
                    Button("クラウド連携↗️") { coordinator.open(.cloudAlignment) }
                        .buttonStyle(.bordered)
                        .frame(maxWidth: .infinity)
                    Spacer()
                }
                .padding(12)
                .frame(minWidth: 200, idealWidth: 220, maxWidth: 250)

                // Right Active Tab Content
                VStack(spacing: 0) {
                    tabContentView
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onAppear { rescanAll() }
        .sheet(isPresented: $isShowingTextEditor) { textCodeEditorSheet }
        .sheet(isPresented: $isShowingRenameSheet) { renameFileSheet }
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

    // MARK: - Tab 1: 編集ファイル (tsvm, tscm, tsmm, tsgm, tssm)

    private var editFilesTabView: some View {
        let filtered = projectEntries.filter { entry in
            let matchExt = selectedProjectExtFilter == "すべて" || entry.ext == selectedProjectExtFilter
            let matchSearch = searchQuery.isEmpty || entry.name.localizedCaseInsensitiveContains(searchQuery)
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
                }
                .padding(.horizontal, 14)
            }
            fileCollectionView(entries: filtered, allowDelete: true, onOpen: openProjectFile)
        }
        .padding(.top, 10)
    }

    // MARK: - Tab 2: 素材一覧 (9 Vendor/Extension Chips Gated by Paid Plan)

    private var assetListTabView: some View {
        let visibleChips = assetFilterChips
        let filtered = assetEntries.filter { entry in
            let matchSearch = searchQuery.isEmpty || entry.name.localizedCaseInsensitiveContains(searchQuery)
            let matchChip = matchesAssetChip(entry: entry, chip: selectedAssetChipFilter)
            return matchSearch && matchChip
        }
        return VStack(spacing: 10) {
            topSearchAndViewBar
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(visibleChips, id: \.self) { chip in
                        chipButton(chip, selected: selectedAssetChipFilter == chip) {
                            selectedAssetChipFilter = chip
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
            fileCollectionView(entries: filtered, allowDelete: true, onOpen: openAssetFile)
        }
        .padding(.top, 10)
    }

    // MARK: - Tab 3: 内蔵ソフト一覧 (View-Only + Launchable)

    private var builtInAppsTabView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("内蔵ソフト一覧（閲覧専用・クリックで起動）").font(.headline)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 14)], spacing: 14) {
                    ForEach([V3AppDestination.movieMaker, .characterMaker, .soundMaker, .gameMaker, .slidesScenarioMaker]) { dest in
                        launchTile(dest)
                    }
                }
            }
            .padding(18)
        }
    }

    // MARK: - Tab 4: ミニソフト一覧 (All 10 MiniApps, View-Only + Launchable)

    private var miniAppsTabView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("ミニソフト一覧（閲覧専用・クリックで起動）").font(.headline)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 14)], spacing: 14) {
                    ForEach(V3AppDestination.miniApps) { dest in
                        launchTile(dest)
                    }
                }
            }
            .padding(18)
        }
    }

    // MARK: - Tab 5: その他 (Hidden System/Code Files + Launchable PaidProgram Softwares)

    private var otherSystemAndPaidTabView: some View {
        ScrollView {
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
                    Text("\(systemOtherEntries.count) 件").font(.caption).foregroundColor(.secondary)
                }
                if isIconGridMode {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), spacing: 10)], spacing: 10) {
                        ForEach(systemOtherEntries) { entry in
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
                    ForEach(systemOtherEntries) { entry in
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

    private var topSearchAndViewBar: some View {
        HStack(spacing: 10) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                TextField("ファイル名・拡張子・キーワードで検索", text: $searchQuery)
                    .textFieldStyle(.plain)
            }
            .padding(7)
            .background(Color(NSColor.controlBackgroundColor))
            .cornerRadius(8)

            Picker("表示", selection: $isIconGridMode) {
                Label("アイコン式", systemImage: "square.grid.2x2").tag(true)
                Label("リスト式", systemImage: "list.bullet").tag(false)
            }
            .pickerStyle(.segmented)
            .frame(width: 190)

            Button("更新") { rescanAll() }.buttonStyle(.bordered)
        }
        .padding(.horizontal, 14)
    }

    @ViewBuilder
    private func fileCollectionView(entries: [AssetStudioFileEntry], allowDelete: Bool, onOpen: @escaping (AssetStudioFileEntry) -> Void) -> some View {
        if entries.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "tray").font(.largeTitle).foregroundColor(.secondary)
                Text("表示するファイルがありません").foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if isIconGridMode {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                    ForEach(entries) { entry in
                        VStack(spacing: 8) {
                            Image(systemName: "doc.fill").font(.system(size: 32)).foregroundColor(.accentColor)
                            Text(entry.name).font(.caption.bold()).lineLimit(2).multilineTextAlignment(.center)
                            Text(entry.ext.uppercased()).font(.caption2).foregroundColor(.secondary)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity)
                        .background(Color(NSColor.controlBackgroundColor))
                        .cornerRadius(10)
                        .onTapGesture(count: 2) { onOpen(entry) }
                        .contextMenu {
                            Button("開く") { onOpen(entry) }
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
                    VStack(alignment: .leading) {
                        Text(entry.name).font(.body)
                        Text("\(entry.sourceLabel) — \(entry.path)").font(.caption2).foregroundColor(.secondary).lineLimit(1)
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
                    let target = (paths.assetStudioAssetDir as NSString).appendingPathComponent(editingFileName)
                    try? FileManager.default.createDirectory(atPath: paths.assetStudioAssetDir, withIntermediateDirectories: true)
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

    private func icon(for tab: AssetStudioV3Tab) -> String {
        switch tab {
        case .editFiles: return "doc.badge.gearshape"
        case .assetList: return "photo.on.rectangle.angled"
        case .builtInApps: return "apps.ipad"
        case .miniApps: return "square.grid.3x3.fill"
        case .other: return "wrench.and.screwdriver.fill"
        }
    }

    private func matchesAssetChip(entry: AssetStudioFileEntry, chip: String) -> Bool {
        if chip == "すべて" { return true }
        let e = entry.ext.lowercased()
        switch chip {
        case "mp4", "mp3", "ymmp", "jpg": return e == chip || (chip == "jpg" && e == "jpeg")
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
            ("MovieMaker", paths.movieMakerProjectDir),
            ("SoundMaker", paths.soundMakerProjectDir),
            ("CharacterMaker", paths.characterMakerProjectDir),
            ("GameMaker", paths.gameMakerProjectDir),
            ("Slides&ScenarioMaker", paths.slidesScenarioProjectDir)
        ]
        var projs: [AssetStudioFileEntry] = []
        for (label, dir) in projectDirs {
            projs.append(contentsOf: scanFiles(in: dir, sourceLabel: label, skipOld: true))
        }
        projectEntries = projs

        var assets = scanFiles(in: paths.assetStudioAssetDir, sourceLabel: "Asset", skipOld: false)
        assets.append(contentsOf: scanFiles(in: paths.assetStudioAppsExportDir, sourceLabel: "AppsExport", skipOld: false))
        assetEntries = assets

        systemOtherEntries = scanFiles(in: paths.commonProgramDir, sourceLabel: "Program", skipOld: false)
    }

    private func scanFiles(in dir: String, sourceLabel: String, skipOld: Bool) -> [AssetStudioFileEntry] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: dir), let enumerator = fm.enumerator(atPath: dir) else { return [] }
        var out: [AssetStudioFileEntry] = []
        for case let rel as String in enumerator {
            if rel.hasPrefix(".") || rel.contains("/.") || rel.contains("__pycache__") { continue }
            if skipOld && rel.hasPrefix("Old/") { continue }
            let full = (dir as NSString).appendingPathComponent(rel)
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: full, isDirectory: &isDir), !isDir.boolValue {
                let attrs = try? fm.attributesOfItem(atPath: full)
                let size = (attrs?[.size] as? Int64) ?? 0
                let mod = (attrs?[.modificationDate] as? Date) ?? Date()
                out.append(AssetStudioFileEntry(
                    id: full,
                    name: (full as NSString).lastPathComponent,
                    path: full,
                    ext: (full as NSString).pathExtension.lowercased(),
                    fileSizeBytes: size,
                    modifiedAt: mod,
                    sourceLabel: sourceLabel
                ))
            }
        }
        return out.sorted { $0.name < $1.name }
    }

    private func openProjectFile(_ entry: AssetStudioFileEntry) {
        appState.currentProjectName = entry.name
        switch entry.ext {
        case "tsvm", "tsmm": coordinator.open(.movieMaker)
        case "tscm": coordinator.open(.characterMaker)
        case "tssm": coordinator.open(.soundMaker)
        case "tsgm": coordinator.open(.gameMaker)
        case "tsssm", "tspm": coordinator.open(.slidesScenarioMaker)
        default: coordinator.open(.movieMaker)
        }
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

    private func importFilesIntoAssetStudio() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = true
        if panel.runModal() == .OK {
            try? FileManager.default.createDirectory(atPath: paths.assetStudioAssetDir, withIntermediateDirectories: true)
            for url in panel.urls {
                let dest = (paths.assetStudioAssetDir as NSString).appendingPathComponent(url.lastPathComponent)
                try? FileManager.default.copyItem(atPath: url.path, toPath: dest)
            }
            rescanAll()
            coordinator.showToast("\(panel.urls.count) 件の素材を素材スタジオへ取り込みました")
        }
    }

    private func deleteEntry(_ entry: AssetStudioFileEntry) {
        try? FileManager.default.removeItem(atPath: entry.path)
        rescanAll()
        coordinator.showToast("削除しました: \(entry.name)")
    }
}
