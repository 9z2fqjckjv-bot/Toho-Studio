import Foundation
import SwiftUI
import AppKit
import TohoCore
import MovieMakerModule
import CharacterMakerModule
import SoundMakerModule
import GameMakerModule
import SlidesScenarioMakerModule
import AssetStudioModule
import PaidProgramModule
import TohoAIStudioModule
import StoreModule
import CloudAlignmentModule
import StoragePerformanceSaverModule
import LanguageAreaModule
import AquesTalkModule
import SecurityToolsModule
import BrowzerModule
import PolicyCheckerModule
import RreseterModule
import UpdateModule

// MARK: - Toho-Studio v3.0.0 Root Container View (Multi-Tab & Multi-Window Workspace)

public struct RootViewV3: View {
    @Environment(\.openWindow) private var openWindow
    @StateObject private var session: V3WorkspaceSession
    @ObservedObject private var coordinator = V3StudioCoordinator.shared
    @ObservedObject private var appState = AppState.shared
    @ObservedObject private var optionalAds = OptionalAdEngine.shared
    @ObservedObject private var linuxAuth = LinuxAuthService.shared
    @State private var isShowingLaunchLock: Bool = false
    @State private var globalMemoText: String = UserDefaults.standard.string(forKey: "TohoStudio_V3_GlobalMemoPad") ?? ""
    @State private var bugReportInput: String = ""

    public init(initialDestination: V3AppDestination? = nil) {
        _session = StateObject(wrappedValue: V3WorkspaceSession(initialDestination: initialDestination))
    }

    private var isActiveWindowSession: Bool {
        coordinator.activeSession == nil || coordinator.activeSession?.id == session.id
    }

    private var shouldShowTabBar: Bool {
        if appState.isFullScreen || coordinator.isMovieFullscreenActive { return false }
        guard coordinator.isPanelTabMode else { return false }
        return session.tabs.count > 1 || !session.isShowingAppTop
    }

    public var body: some View {
        ZStack {
            VStack(spacing: 0) {
                // Multi-Tab & Multi-Window Workspace Bar
                if shouldShowTabBar {
                    workspaceTabBar
                    Divider()
                }

                // Active Workspace (keeps each open tab's view state alive while switching tabs)
                ZStack {
                    ForEach(session.tabs) { tab in
                        let isSelected = (tab.id == session.selectedTabID)
                        Group {
                            if let dest = tab.destination {
                                destinationView(for: dest)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    .scaleEffect(appState.zoomScale)
                            } else {
                                V3AppTopScreenView()
                            }
                        }
                        .opacity(isSelected ? 1 : 0)
                        .allowsHitTesting(isSelected)
                        .zIndex(isSelected ? 1 : 0)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            // Fullscreen Software List Overlay (cmd+d+option+s / cmd+t+s)
            if isActiveWindowSession && coordinator.isShowingSoftwareGridOverlay {
                ZStack {
                    Color(NSColor.windowBackgroundColor).opacity(0.96).ignoresSafeArea()
                    VStack(spacing: 16) {
                        HStack {
                            Text("インストール済みソフト＆内蔵ソフト・ミニソフト一覧").font(.title2.bold())
                            Spacer()
                            Button("元の画面に戻る (cmd+d+option+s)") { coordinator.isShowingSoftwareGridOverlay = false }
                                .buttonStyle(.borderedProminent)
                        }
                        ScrollView {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: 12)], spacing: 12) {
                                ForEach(V3AppDestination.allCases) { dest in
                                    HStack(spacing: 8) {
                                        Button(action: { coordinator.openInNewTab(dest) }) {
                                            HStack {
                                                Image(systemName: dest.iconName).foregroundColor(dest.accentColor)
                                                Text(dest.rawValue).font(.headline).foregroundColor(.primary)
                                                Spacer()
                                            }
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                        .help("このウィンドウのタブで開く")

                                        Button(action: { coordinator.openInNewWindow(dest) }) {
                                            Image(systemName: "macwindow.badge.plus")
                                                .foregroundColor(.accentColor)
                                        }
                                        .buttonStyle(.bordered)
                                        .controlSize(.small)
                                        .help("\(dest.rawValue) を別ウィンドウで同時表示")
                                    }
                                    .padding(12)
                                    .background(Color(NSColor.controlBackgroundColor))
                                    .cornerRadius(10)
                                }
                            }
                        }
                    }
                    .padding(24)
                }
                .zIndex(50)
            }

            // Global Trial Video Ad Overlay
            if isActiveWindowSession && optionalAds.isPlayingTrialVideo {
                V3TrialAdOverlayView()
                    .zIndex(150)
            }

            // Global Toast Feedback
            if isActiveWindowSession, let toast = coordinator.toastMessage {
                VStack {
                    Spacer()
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
                        Text(toast).font(.callout.bold()).foregroundColor(.white)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Color.black.opacity(0.86))
                    .cornerRadius(10)
                    .padding(.bottom, 26)
                }
                .zIndex(180)
            }
            // Launch Password Lock Overlay (requirePasswordOnAppLaunch)
            if isShowingLaunchLock {
                Color.black.opacity(0.65).ignoresSafeArea()
                    .zIndex(190)
                V3LinuxAuthModalView(
                    purposeTitle: "起動時パスワードロック (Local_Security_Linux)",
                    onDismiss: { NSApplication.shared.terminate(nil) },
                    onAuthenticated: { isShowingLaunchLock = false }
                )
                .zIndex(195)
            }
        }
        .background(
            V3WindowKeyObserver(
                onBecomeKey: {
                    coordinator.registerActiveSession(session)
                }
            )
        )
        .navigationTitle(session.windowTitle)
        .frame(minWidth: 1120, minHeight: 720)
        .onAppear {
            coordinator.openWindowHandler = { request in
                openWindow(id: V3WindowID.moduleWorkspace, value: request)
            }
            coordinator.registerActiveSession(session)
            // Silent v3.0.4 Program Integrity Guard sweep (NO blocking alert popup!)
            TohoStudioV3Paths.shared.ensureStandardDirectoriesExist()
            ResourceIntegrityProtectionService.shared.runSilentProgramGuardSweep()
            if linuxAuth.account.requirePasswordOnAppLaunch && !linuxAuth.isAuthenticatedSession && coordinator.hasCompletedV3Setup {
                isShowingLaunchLock = true
            }
            V3ChordShortcutMonitor.shared.installIfNeeded()
        }
        .onChange(of: session.selectedTabID) { _ in
            if isActiveWindowSession {
                coordinator.syncCoordinatorState(from: session)
            }
        }
        .onChange(of: session.tabs) { _ in
            if isActiveWindowSession {
                coordinator.syncCoordinatorState(from: session)
            }
        }
        .sheet(isPresented: Binding(
            get: { isActiveWindowSession && coordinator.isShowingOnboarding },
            set: { coordinator.isShowingOnboarding = $0 }
        )) {
            OnboardingWizardV3View()
        }
        .sheet(isPresented: Binding(
            get: { isActiveWindowSession && coordinator.isShowingFeatureList },
            set: { coordinator.isShowingFeatureList = $0 }
        )) {
            V3FeatureListModalView()
        }
        .sheet(isPresented: Binding(
            get: { isActiveWindowSession && coordinator.isShowingMenuBarOptions },
            set: { coordinator.isShowingMenuBarOptions = $0 }
        )) {
            V3MenuBarOptionsModalView()
        }
        .sheet(isPresented: Binding(
            get: { isActiveWindowSession && coordinator.isShowingCodeMode },
            set: { coordinator.isShowingCodeMode = $0 }
        )) {
            V3CodeModeOverlayView()
        }
        .sheet(isPresented: Binding(
            get: { isActiveWindowSession && coordinator.isShowingDocumentViewer },
            set: { coordinator.isShowingDocumentViewer = $0 }
        )) {
            V3HelpDocumentViewerSheet(
                title: coordinator.activeDocumentTitle,
                relativePath: coordinator.activeDocumentRelativePath,
                onClose: { coordinator.isShowingDocumentViewer = false }
            )
        }
        .sheet(item: Binding(
            get: { isActiveWindowSession ? appState.activeModal : nil },
            set: { appState.activeModal = $0 }
        )) { modal in
            v3SystemModalSheet(for: modal)
        }
    }

    // MARK: - Multi-Tab & Multi-Window Bar

    private var workspaceTabBar: some View {
        HStack(spacing: 6) {
            Button {
                session.openNewAppTopTab()
                coordinator.registerActiveSession(session)
            } label: {
                Image(systemName: "square.grid.2x2.fill")
                    .font(.system(size: 12, weight: .semibold))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help("アプリトップを開く (cmd+0)")

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(session.tabs) { tab in
                        workspaceTabPill(tab)
                    }
                }
                .padding(.vertical, 2)
            }

            Divider().frame(height: 18)

            Menu {
                Button("アプリトップ (新規タブ)") {
                    session.openNewAppTopTab()
                    coordinator.registerActiveSession(session)
                }
                Divider()
                Section {
                    ForEach(V3AppDestination.baseSoftwares) { dest in
                        Button {
                            session.openInTab(dest, forceNewTab: true)
                            coordinator.registerActiveSession(session)
                        } label: {
                            Label(dest.rawValue, systemImage: dest.iconName)
                        }
                    }
                } header: {
                    Text("内蔵ソフトをタブで追加")
                }
                Section {
                    ForEach(V3AppDestination.miniApps) { dest in
                        Button {
                            session.openInTab(dest, forceNewTab: true)
                            coordinator.registerActiveSession(session)
                        } label: {
                            Label(dest.rawValue, systemImage: dest.iconName)
                        }
                    }
                } header: {
                    Text("ミニソフトをタブで追加")
                }
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .bold))
            }
            .menuStyle(.borderlessButton)
            .frame(width: 26, height: 22)
            .help("内蔵ソフト・ミニソフトを新しいタブで追加")

            Menu {
                Button("新しい空ウィンドウ (アプリトップ)") {
                    coordinator.openInNewWindow(nil)
                }
                if let currentDest = session.activeDestination {
                    Button("現在の「\(currentDest.rawValue)」を別ウィンドウに切り出す") {
                        coordinator.popOutTab(session.selectedTabID, from: session)
                    }
                }
                Divider()
                Section {
                    ForEach(V3AppDestination.baseSoftwares) { dest in
                        Button {
                            coordinator.openInNewWindow(dest)
                        } label: {
                            Label(dest.rawValue, systemImage: dest.iconName)
                        }
                    }
                } header: {
                    Text("内蔵ソフトを別ウィンドウで同時表示")
                }
                Section {
                    ForEach(V3AppDestination.miniApps) { dest in
                        Button {
                            coordinator.openInNewWindow(dest)
                        } label: {
                            Label(dest.rawValue, systemImage: dest.iconName)
                        }
                    }
                } header: {
                    Text("ミニソフトを別ウィンドウで同時表示")
                }
            } label: {
                Image(systemName: "macwindow.badge.plus")
                    .font(.system(size: 12, weight: .semibold))
            }
            .menuStyle(.borderlessButton)
            .frame(width: 28, height: 22)
            .help("内蔵ソフト・ミニソフトを別ウィンドウで同時表示")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color(NSColor.controlBackgroundColor))
    }

    private func workspaceTabPill(_ tab: V3WorkspaceTab) -> some View {
        let isSelected = (tab.id == session.selectedTabID)
        return HStack(spacing: 6) {
            Image(systemName: tab.iconName)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(isSelected ? tab.accentColor : .secondary)

            Text(tab.title)
                .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                .foregroundColor(isSelected ? .primary : .secondary)
                .lineLimit(1)

            Button {
                coordinator.popOutTab(tab.id, from: session)
            } label: {
                Image(systemName: "arrow.up.right.square")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.plain)
            .help("このタブを別ウィンドウに切り出して同時表示")

            Button {
                session.closeTab(tab.id)
                coordinator.registerActiveSession(session)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.plain)
            .help("タブを閉じる")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(isSelected ? Color.accentColor.opacity(0.18) : Color.secondary.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(isSelected ? Color.accentColor.opacity(0.55) : Color.clear, lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            session.selectTab(tab.id)
            coordinator.registerActiveSession(session)
        }
        .contextMenu {
            Button("別ウィンドウに切り出す") {
                coordinator.popOutTab(tab.id, from: session)
            }
            if let dest = tab.destination {
                Button("同じソフトをもう1つ別ウィンドウで開く") {
                    coordinator.openInNewWindow(dest)
                }
            }
            Divider()
            Button("タブを閉じる") {
                session.closeTab(tab.id)
                coordinator.registerActiveSession(session)
            }
        }
    }

    @ViewBuilder
    private func destinationView(for destination: V3AppDestination) -> some View {
        switch destination {
        // 6 Base Software
        case .movieMaker: MovieMakerV3View()
        case .characterMaker: CharacterMakerV3View()
        case .soundMaker: SoundMakerV3View()
        case .gameMaker: GameMakerV3View()
        case .slidesScenarioMaker: SlidesScenarioMakerV3View()
        case .assetStudio: AssetStudioV3View()
        // 11 MiniApps
        case .tohoAIStudio: TohoAIStudioV3View()
        case .store: StoreV3View()
        case .cloudAlignment: CloudAlignmentV3View()
        case .storagePerformanceSaver: StoragePerformanceSaverV3View()
        case .languageArea: LanguageAreaV3View()
        case .aquesTalk: AquesTalkV3View()
        case .securityTools: SecurityToolsV3View()
        case .browzer: BrowzerV3View()
        case .policyChecker: PolicyCheckerV3View()
        case .rreseter: RreseterV3View()
        case .update: UpdateV3View()
        // PaidProgram
        case .paidApp: PaidAppV3View()
        case .paidInfo: PaidInfoV3View()
        }
    }

    @ViewBuilder
    private func v3SystemModalSheet(for modal: ActiveModal) -> some View {
        if modal == .batchVoiceGenerator {
            BatchVoiceGenerationSheet()
        } else {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("\(modal.rawValue) — Toho-Studio \(V3StudioCoordinator.displayVersion)").font(.title3.bold())
                Spacer()
                Button("閉じる") { appState.activeModal = nil }.buttonStyle(.borderedProminent)
            }
            Divider()
            switch modal {
            case .statusComparison:
                let totalMemMB = Double(ProcessInfo.processInfo.physicalMemory) / 1_048_576.0
                let usedMemMB = Self.currentResidentMemoryMB()
                let freeMemMB = max(0, totalMemMB - usedMemMB)
                let diskStats = Self.currentDiskStatsGB()
                VStack(alignment: .leading, spacing: 12) {
                    Text(String(format: "メモリ使用状況 (アプリ常駐): %.0f MB / %.0f MB (空き目安 %.0f MB)", usedMemMB, totalMemMB, freeMemMB)).font(.headline)
                    ProgressView(value: min(usedMemMB, totalMemMB), total: max(1, totalMemMB)).tint(.purple)
                    Text(String(format: "ストレージ使用状況: %.2f GB / %.2f GB (空き %.2f GB)", diskStats.usedGB, diskStats.totalGB, diskStats.freeGB)).font(.headline)
                    ProgressView(value: min(diskStats.usedGB, diskStats.totalGB), total: max(1, diskStats.totalGB)).tint(.blue)
                    Button("Storage&PerformanceSaver を開く") {
                        appState.activeModal = nil
                        coordinator.open(.storagePerformanceSaver)
                    }.buttonStyle(.bordered)
                }
            case .logsAndAchievements, .historyList, .debugScreen:
                List(ResourceIntegrityProtectionService.shared.executionCallHistory.prefix(50)) { rec in
                    HStack {
                        Text(rec.moduleName).font(.caption.bold())
                        Text(rec.action).font(.caption)
                        Spacer()
                        Text(rec.outcome).font(.caption2).foregroundColor(.secondary)
                    }
                }
            case .fileSaveAs:
                V3SaveProjectAsSheetView(
                    onClose: { appState.activeModal = nil },
                    onOpenAssetStudio: {
                        appState.activeModal = nil
                        coordinator.open(.assetStudio)
                    }
                )
            case .fileInfo, .sceneInfo:
                VStack(alignment: .leading, spacing: 6) {
                    Text("プロジェクト名: \(appState.currentProjectName)")
                    Text("編集ファイルパス: \(appState.currentProjectPath.isEmpty ? "未保存" : appState.currentProjectPath)")
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                    Text("保存先フォルダ (main.md): \(StorageManager.shared.projectDirectoryURL(for: appState.currentModule).path)")
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                    Text("バージョン: Toho-Studio \(V3StudioCoordinator.displayVersion)")
                    Text("アクティブソフト: \(coordinator.activeDestination.rawValue)")
                    Text("保存ルート: \(TohoStudioV3Paths.shared.applicationRoot)")
                    Text("シーン数: \(appState.movieScenes.count) / 音声クリップ数: \(appState.soundClips.count)")
                }.font(.callout)
            case .memoPad:
                Text("編集メモ・備考録").font(.headline)
                Text("プロジェクト横断メモは自動保存されます。").font(.caption).foregroundColor(.secondary)
                TextEditor(text: $globalMemoText)
                    .font(.body)
                    .frame(minHeight: 220)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.3)))
                    .onChange(of: globalMemoText) { newValue in
                        UserDefaults.standard.set(newValue, forKey: "TohoStudio_V3_GlobalMemoPad")
                    }
            case .newProject:
                VStack(alignment: .leading, spacing: 10) {
                    Text("新規プロジェクト作成").font(.headline)
                    Text("現在のアクティブソフト (\(coordinator.activeDestination.rawValue)) で新規プロジェクトを初期化します。")
                        .font(.caption).foregroundColor(.secondary)
                    Button("新規プロジェクトを作成して開始") {
                        appState.currentProjectName = "新規プロジェクト_\(Int(Date().timeIntervalSince1970))"
                        appState.currentProjectPath = ""
                        coordinator.showToast("新規プロジェクトを作成しました: \(appState.currentProjectName)")
                        appState.activeModal = nil
                    }.buttonStyle(.borderedProminent)
                }
            case .fileExport:
                VStack(alignment: .leading, spacing: 10) {
                    Text("作品書き出し (AppsExport)").font(.headline)
                    Text("出力先: \(TohoStudioV3Paths.shared.assetStudioAppsExportDir)").font(.caption.monospaced()).foregroundColor(.secondary)
                    Button("素材スタジオの書き出しフォルダを開く") {
                        appState.activeModal = nil
                        coordinator.open(.assetStudio)
                    }.buttonStyle(.borderedProminent)
                }
            case .backgroundProcess:
                VStack(alignment: .leading, spacing: 8) {
                    Text("バックグラウンドプロセス一覧").font(.headline)
                    let recent = Array(ResourceIntegrityProtectionService.shared.executionCallHistory.prefix(20))
                    if recent.isEmpty {
                        Text("現在実行中・直近のバックグラウンドプロセスはありません。").font(.caption).foregroundColor(.secondary)
                    } else {
                        List(recent) { rec in
                            HStack {
                                Text(rec.moduleName).font(.caption.bold())
                                Text(rec.action).font(.caption)
                                Spacer()
                                Text(rec.outcome).font(.caption2).foregroundColor(.secondary)
                            }
                        }
                    }
                }
            case .bugReport:
                VStack(alignment: .leading, spacing: 10) {
                    Text("バグレポート送信").font(.headline)
                    TextEditor(text: $bugReportInput)
                        .frame(height: 140)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.3)))
                    Button("バグレポートをローカルログに保存") {
                        AppState.shared.addSystemLog(level: "BUG", message: bugReportInput)
                        bugReportInput = ""
                        coordinator.showToast("バグレポートを保存しました")
                        appState.activeModal = nil
                    }.buttonStyle(.borderedProminent).disabled(bugReportInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            case .developer:
                VStack(alignment: .leading, spacing: 8) {
                    Text("開発者ツール (developer)").font(.headline)
                    Text("バージョン: \(V3StudioCoordinator.displayVersion)").font(.caption)
                    Text("ルート: \(TohoStudioV3Paths.shared.applicationRoot)").font(.caption.monospaced()).foregroundColor(.secondary)
                    Button("Store > 開発者設定を開く") {
                        appState.activeModal = nil
                        coordinator.open(.store)
                    }.buttonStyle(.bordered)
                }
            default:
                Text("「\(modal.rawValue)」は Toho-Studio \(V3StudioCoordinator.displayVersion) の各内蔵ソフトおよびミニソフトと連携して動作します。")
                    .foregroundColor(.secondary)
            }
            Spacer()
        }
        .padding(20)
        .frame(minWidth: 560, minHeight: 400)
        }
    }

    private static func currentResidentMemoryMB() -> Double {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size) / 4
        let kerr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: 1) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }
        if kerr == KERN_SUCCESS {
            return Double(info.resident_size) / 1_048_576.0
        }
        return 0
    }

    private static func currentDiskStatsGB() -> (usedGB: Double, totalGB: Double, freeGB: Double) {
        let url = URL(fileURLWithPath: TohoStudioV3Paths.shared.applicationRoot)
        if let vals = try? url.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityKey]),
           let total = vals.volumeTotalCapacity, let avail = vals.volumeAvailableCapacity {
            let totalGB = Double(total) / 1_073_741_824.0
            let freeGB = Double(avail) / 1_073_741_824.0
            return (max(0, totalGB - freeGB), totalGB, freeGB)
        }
        return (0, 1, 1)
    }
}

/// Finderの保存ダイアログを開かず、MaikingBook/main.md 準拠のパス（素材スタジオ＞編集ファイル）へ名前をつけて保存するシート
private struct V3SaveProjectAsSheetView: View {
    @ObservedObject private var appState = AppState.shared
    @ObservedObject private var coordinator = V3StudioCoordinator.shared
    @State private var fileNameInput: String = ""
    let onClose: () -> Void
    let onOpenAssetStudio: () -> Void

    private var targetExt: String {
        appState.currentModule.projectExtension
    }

    private var resolvedFileName: String {
        let cleaned = SlideRecognitionService.cleanProjectBaseName(from: fileNameInput)
        let base = cleaned.isEmpty ? "新規プロジェクト" : cleaned
        return "\(base).\(targetExt)"
    }

    private var destinationPath: String {
        StorageManager.shared.projectDirectoryURL(for: appState.currentModule)
            .appendingPathComponent(resolvedFileName)
            .path
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("編集ファイルは Finder 上に直接保存せず、素材スタジオ＞編集ファイル（\(appState.currentModule.v3AppFolderName)/Project）へ保存されます。")
                .font(.caption)
                .foregroundColor(.secondary)

            VStack(alignment: .leading, spacing: 6) {
                Text("ファイル名（拡張子 .\(targetExt) は自動付与）")
                    .font(.caption.bold())
                TextField("例: 第1話_本編", text: $fileNameInput)
                    .textFieldStyle(.roundedBorder)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("保存先パス (MaikingBook/main.md 準拠)")
                    .font(.caption.bold())
                Text(destinationPath)
                    .font(.caption.monospaced())
                    .foregroundColor(.secondary)
                    .textSelection(.enabled)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(NSColor.controlBackgroundColor))
            .cornerRadius(8)

            HStack {
                Button("素材スタジオ＞編集ファイルを開く") {
                    onOpenAssetStudio()
                }
                .buttonStyle(.bordered)
                Spacer()
                Button("キャンセル") { onClose() }
                    .buttonStyle(.bordered)
                Button("素材スタジオ＞編集ファイルに保存") {
                    appState.performSaveAs(fileName: fileNameInput)
                    coordinator.showToast("素材スタジオ＞編集ファイルへ保存しました: \(resolvedFileName)")
                    onClose()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .onAppear {
            let cleaned = SlideRecognitionService.cleanProjectBaseName(from: appState.currentProjectName)
            fileNameInput = cleaned.isEmpty ? "新規プロジェクト" : cleaned
        }
    }
}

/// Process-wide singleton chord shortcut monitor so opening multiple windows never duplicates key events.
private final class V3ChordShortcutMonitor {
    static let shared = V3ChordShortcutMonitor()
    private var monitor: Any?

    private init() {}

    func installIfNeeded() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard let chars = event.charactersIgnoringModifiers?.lowercased(), !chars.isEmpty else { return event }
            let coordinator = V3StudioCoordinator.shared
            if flags == .command, ["t", "f", "e", "d", "p", "w", "h"].contains(chars) {
                coordinator.beginChordPrefix("cmd+\(chars)")
                return event
            }
            if coordinator.activeChordPrefix != nil, flags.isEmpty {
                if let chord = coordinator.completeChord(key: chars) {
                    self.handleCompletedChord(chord)
                    return nil
                }
            }
            return event
        }
    }

    private func handleCompletedChord(_ chord: String) {
        let coordinator = V3StudioCoordinator.shared
        let appState = AppState.shared
        switch chord {
        case "cmd+t+s": coordinator.isShowingSoftwareGridOverlay.toggle()
        case "cmd+t+d": appState.activeModal = .developer
        case "cmd+f+n": appState.activeModal = .newProject
        case "cmd+f+r": coordinator.open(.assetStudio)
        case "cmd+f+e": appState.activeModal = .fileExport
        case "cmd+f+i": appState.activeModal = .fileInfo
        case "cmd+d+s": appState.activeModal = .backgroundProcess
        case "cmd+d+l": appState.activeModal = .logsAndAchievements
        case "cmd+d+b": appState.activeModal = .bugReport
        case "cmd+w+n": coordinator.openInNewWindow(nil)
        case "cmd+w+r": coordinator.softResetCurrentModule()
        case "cmd+w+p": coordinator.isPanelTabMode.toggle()
        case "cmd+w+o": coordinator.isShowingMenuBarOptions = true
        case "cmd+h+d": coordinator.openDocument(relativePath: nil, title: "Toho-Studio \(V3StudioCoordinator.displayVersion) 取扱説明書")
        default: break
        }
    }
}

/// Observes NSWindow key focus so multi-window simultaneous workspaces automatically sync the active session to the menu bar.
private struct V3WindowKeyObserver: NSViewRepresentable {
    let onBecomeKey: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onBecomeKey: onBecomeKey)
    }

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        DispatchQueue.main.async {
            context.coordinator.attach(to: view.window)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.onBecomeKey = onBecomeKey
        DispatchQueue.main.async {
            context.coordinator.attach(to: nsView.window)
        }
    }

    final class Coordinator: NSObject {
        var onBecomeKey: () -> Void
        private weak var observedWindow: NSWindow?
        private var observer: NSObjectProtocol?

        init(onBecomeKey: @escaping () -> Void) {
            self.onBecomeKey = onBecomeKey
        }

        func attach(to window: NSWindow?) {
            guard let window, window !== observedWindow else { return }
            if let observer {
                NotificationCenter.default.removeObserver(observer)
            }
            observedWindow = window
            window.tabbingMode = .preferred
            observer = NotificationCenter.default.addObserver(
                forName: NSWindow.didBecomeKeyNotification,
                object: window,
                queue: .main
            ) { [weak self] _ in
                self?.onBecomeKey()
            }
            if window.isKeyWindow {
                onBecomeKey()
            }
        }

        deinit {
            if let observer {
                NotificationCenter.default.removeObserver(observer)
            }
        }
    }
}
