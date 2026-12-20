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
        }
        .frame(minWidth: 1120, minHeight: 720)
        .onAppear {
            // Silent v3.0.0 Program Integrity Guard sweep (NO blocking alert popup!)
            TohoStudioV3Paths.shared.ensureStandardDirectoriesExist()
            ResourceIntegrityProtectionService.shared.runSilentProgramGuardSweep()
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
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("\(modal.rawValue) — Toho-Studio \(V3StudioCoordinator.displayVersion)").font(.title3.bold())
                Spacer()
                Button("閉じる") { appState.activeModal = nil }.buttonStyle(.borderedProminent)
            }
            Divider()
            switch modal {
            case .statusComparison:
                VStack(alignment: .leading, spacing: 12) {
                    Text("メモリ使用状況: 5600 MB / 8192 MB (空き 2592 MB)").font(.headline)
                    ProgressView(value: 5600, total: 8192).tint(.purple)
                    Text("ストレージ使用状況: 70.15 GB / 153 GB (空き 82.85 GB)").font(.headline)
                    ProgressView(value: 70.15, total: 153).tint(.blue)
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
            case .fileInfo, .sceneInfo:
                VStack(alignment: .leading, spacing: 6) {
                    Text("プロジェクト名: \(appState.currentProjectName)")
                    Text("バージョン: Toho-Studio \(V3StudioCoordinator.displayVersion)")
                    Text("アクティブソフト: \(coordinator.activeDestination.rawValue)")
                    Text("保存ルート: \(TohoStudioV3Paths.shared.applicationRoot)")
                    Text("シーン数: \(appState.movieScenes.count) / 音声クリップ数: \(appState.soundClips.count)")
                }.font(.callout)
            case .memoPad:
                Text("編集メモ・備考録").font(.headline)
                Text("プロジェクト横断メモは自動保存されます。").font(.caption).foregroundColor(.secondary)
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
