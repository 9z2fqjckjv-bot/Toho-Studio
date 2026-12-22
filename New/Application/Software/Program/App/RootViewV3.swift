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

// MARK: - Toho-Studio v3.0.0 Root Container View

public struct RootViewV3: View {
    @ObservedObject private var coordinator = V3StudioCoordinator.shared
    @ObservedObject private var appState = AppState.shared
    @ObservedObject private var optionalAds = OptionalAdEngine.shared
    @ObservedObject private var linuxAuth = LinuxAuthService.shared
    @State private var isShowingLaunchLock: Bool = false
    @State private var chordMonitor: Any? = nil
    @State private var globalMemoText: String = UserDefaults.standard.string(forKey: "TohoStudio_V3_GlobalMemoPad") ?? ""
    @State private var bugReportInput: String = ""

    public init() {}

    public var body: some View {
        ZStack {
            VStack(spacing: 0) {
                // Panel Tab Mode Bar (cmd+w+p)
                if coordinator.isPanelTabMode && !coordinator.isShowingAppTop {
                    HStack(spacing: 6) {
                        Button("アプリトップ") { coordinator.returnToAppTop() }.buttonStyle(.bordered).controlSize(.small)
                        ForEach(coordinator.openPanelTabs) { tab in
                            Button(tab.rawValue) { coordinator.open(tab, recordHistory: false) }
                                .buttonStyle(.bordered)
                                .tint(coordinator.activeDestination == tab ? .accentColor : .secondary)
                                .controlSize(.small)
                        }
                        Spacer()
                        Button("パネル表示終了") { coordinator.isPanelTabMode = false }.buttonStyle(.bordered).controlSize(.small)
                    }
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Color(NSColor.controlBackgroundColor))
                    Divider()
                }

                // Active Workspace
                if coordinator.isShowingAppTop {
                    V3AppTopScreenView()
                        .transition(.opacity)
                } else {
                    activeDestinationView
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .scaleEffect(appState.zoomScale)
                }
            }

            // Fullscreen Software List Overlay (cmd+d+option+s / cmd+t+s)
            if coordinator.isShowingSoftwareGridOverlay {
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
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 12)], spacing: 12) {
                                ForEach(V3AppDestination.allCases) { dest in
                                    Button(action: { coordinator.open(dest) }) {
                                        HStack {
                                            Image(systemName: dest.iconName).foregroundColor(dest.accentColor)
                                            Text(dest.rawValue).font(.headline).foregroundColor(.primary)
                                            Spacer()
                                        }
                                        .padding(12)
                                        .background(Color(NSColor.controlBackgroundColor))
                                        .cornerRadius(10)
                                    }.buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding(24)
                }
                .zIndex(50)
            }

            // Global Trial Video Ad Overlay
            if optionalAds.isPlayingTrialVideo {
                V3TrialAdOverlayView()
                    .zIndex(150)
            }

            // Global Toast Feedback
            if let toast = coordinator.toastMessage {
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
        .frame(minWidth: 1120, minHeight: 720)
        .onAppear {
            // Silent v3.0.4 Program Integrity Guard sweep (NO blocking alert popup!)
            TohoStudioV3Paths.shared.ensureStandardDirectoriesExist()
            ResourceIntegrityProtectionService.shared.runSilentProgramGuardSweep()
            if linuxAuth.account.requirePasswordOnAppLaunch && !linuxAuth.isAuthenticatedSession && coordinator.hasCompletedV3Setup {
                isShowingLaunchLock = true
            }
            installChordShortcutMonitor()
        }
        .onDisappear {
            if let monitor = chordMonitor {
                NSEvent.removeMonitor(monitor)
                chordMonitor = nil
            }
        }
        .sheet(isPresented: $coordinator.isShowingOnboarding) {
            OnboardingWizardV3View()
        }
        .sheet(isPresented: $coordinator.isShowingFeatureList) {
            V3FeatureListModalView()
        }
        .sheet(isPresented: $coordinator.isShowingMenuBarOptions) {
            V3MenuBarOptionsModalView()
        }
        .sheet(isPresented: $coordinator.isShowingCodeMode) {
            V3CodeModeOverlayView()
        }
        .sheet(isPresented: $coordinator.isShowingDocumentViewer) {
            V3HelpDocumentViewerSheet(
                title: coordinator.activeDocumentTitle,
                relativePath: coordinator.activeDocumentRelativePath,
                onClose: { coordinator.isShowingDocumentViewer = false }
            )
        }
        .sheet(item: $appState.activeModal) { modal in
            v3SystemModalSheet(for: modal)
        }
    }

    @ViewBuilder
    private var activeDestinationView: some View {
        switch coordinator.activeDestination {
        // 6 Base Software
        case .movieMaker: MovieMakerV3View()
        case .characterMaker: CharacterMakerV3View()
        case .soundMaker: SoundMakerV3View()
        case .gameMaker: GameMakerV3View()
        case .slidesScenarioMaker: SlidesScenarioMakerV3View()
        case .assetStudio: AssetStudioV3View()
        // 10 MiniApps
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

    private func installChordShortcutMonitor() {
        guard chordMonitor == nil else { return }
        chordMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard let chars = event.charactersIgnoringModifiers?.lowercased(), !chars.isEmpty else { return event }
            if flags == .command, ["t", "f", "e", "d", "p", "w", "h"].contains(chars) {
                coordinator.beginChordPrefix("cmd+\(chars)")
                return event
            }
            if coordinator.activeChordPrefix != nil, flags.isEmpty {
                if let chord = coordinator.completeChord(key: chars) {
                    handleCompletedChord(chord)
                    return nil
                }
            }
            return event
        }
    }

    private func handleCompletedChord(_ chord: String) {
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
        case "cmd+w+r": coordinator.softResetCurrentModule()
        case "cmd+w+p": coordinator.isPanelTabMode.toggle()
        case "cmd+w+o": coordinator.isShowingMenuBarOptions = true
        case "cmd+h+d": coordinator.openDocument(relativePath: nil, title: "Toho-Studio \(V3StudioCoordinator.displayVersion) 取扱説明書")
        default: break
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
