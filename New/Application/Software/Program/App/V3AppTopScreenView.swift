import Foundation
import SwiftUI
import AppKit
import TohoCore

// MARK: - Toho-Studio v3.0.0 アプリトップ画面 (main.key Slide 118 完全準拠)

public struct V3AppTopScreenView: View {
    @ObservedObject private var coordinator = V3StudioCoordinator.shared
    @ObservedObject private var authBridge = NanndemoyaWebKitBridge.shared
    @ObservedObject private var entitlements = PaidEntitlementEngine.shared

    @State private var isShowingLinuxConnectAlert: Bool = false

    // Exact Slide 118 order for the 6 Built-in Software icons
    private let slide118BaseOrder: [V3AppDestination] = [
        .movieMaker,
        .characterMaker,
        .slidesScenarioMaker,
        .gameMaker,
        .soundMaker,
        .assetStudio
    ]

    // Exact Slide 118 order for the 10 MiniApps icons
    private let slide118MiniOrder: [V3AppDestination] = [
        .tohoAIStudio,
        .store,
        .cloudAlignment,
        .storagePerformanceSaver,
        .languageArea,
        .aquesTalk,
        .securityTools,
        .browzer,
        .policyChecker,
        .rreseter
    ]

    public init() {}

    public var body: some View {
        ZStack {
            V3KeynoteTheme.skyBlue.ignoresSafeArea()

            VStack(spacing: 0) {
                // Top Row: Subtle utility strip on left, Centered white "TohoStudio / アプリトップ", Top-right red Book icon "ドキュメントを見る"
                ZStack(alignment: .top) {
                    // Top-left subtle status / quick links
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(authBridge.receivedProfile.map { "認証済み: \($0.name)" } ?? "未認証 (SecurityToolsで設定)")
                                .font(.caption2.bold())
                                .foregroundColor(.black.opacity(0.75))
                            HStack(spacing: 6) {
                                Button("PaidApp") { coordinator.open(.paidApp) }
                                Button("Paid-Info") { coordinator.openPaidInfo() }
                                Button("初回ツアー") { coordinator.isShowingOnboarding = true }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                        }
                        Spacer()
                    }
                    .padding(.top, 14)
                    .padding(.leading, 20)

                    // Center White Title (Slide 118 exact typography)
                    VStack(spacing: 4) {
                        Text("TohoStudio")
                            .font(.system(size: 40, weight: .bold))
                            .foregroundColor(.white)
                        Text("アプリトップ")
                            .font(.system(size: 32, weight: .medium))
                            .foregroundColor(.white)
                    }
                    .padding(.top, 22)

                    // Top-Right Deep Red Book Icon ("ドキュメントを見る")
                    HStack {
                        Spacer()
                        Button {
                            coordinator.openDocument(relativePath: nil, title: "Application/Documents ビューアー")
                        } label: {
                            VStack(spacing: 6) {
                                Image(systemName: "book.fill")
                                    .font(.system(size: 46, weight: .regular))
                                    .foregroundColor(V3KeynoteTheme.darkRedIcon)
                                Text("ドキュメントを見る")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(.white)
                            }
                        }
                        .buttonStyle(.plain)
                        .help("Application/Documents のビューアーを表示")
                    }
                    .padding(.top, 16)
                    .padding(.trailing, 28)
                }

                Spacer(minLength: 24)

                // Middle Row: 6 Built-in Software in a single horizontal row (Slide 118)
                HStack(alignment: .bottom, spacing: 24) {
                    ForEach(slide118BaseOrder) { dest in
                        baseSoftwareIconButton(dest)
                    }
                }
                .padding(.horizontal, 36)

                Spacer(minLength: 28)

                // Lower Row: 10 MiniApps in a single horizontal row (Slide 118)
                HStack(alignment: .top, spacing: 14) {
                    ForEach(slide118MiniOrder) { dest in
                        miniAppIconButton(dest)
                    }
                }
                .padding(.horizontal, 28)

                Spacer(minLength: 24)

                // Bottom Footer Row matching main.key Slide 118 verbatim:
                // [Orange: アプリケーションを終了]   v3.0.0 Powerd By zuyasi & Nanndemoya   [Blue: 仮想Linuxに接続]
                HStack(alignment: .center) {
                    V3KeynoteButton(
                        "アプリケーションを終了",
                        color: V3KeynoteTheme.orangeAction,
                        textColor: .black,
                        width: 220,
                        height: 48,
                        font: .system(size: 16, weight: .semibold)
                    ) {
                        OptionalAdEngine.shared.syncCountsToVirtualLinux()
                        NSApplication.shared.terminate(nil)
                    }

                    Spacer()

                    Text(V3StudioCoordinator.brandFooter)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.black)

                    Spacer()

                    V3KeynoteButton(
                        "仮想Linuxに接続",
                        color: V3KeynoteTheme.primaryBlue,
                        textColor: .black,
                        width: 220,
                        height: 48,
                        font: .system(size: 16, weight: .semibold)
                    ) {
                        let cmdPath = (TohoStudioV3Paths.shared.commonCommandsDir as NSString).appendingPathComponent("connect.command")
                        if FileManager.default.fileExists(atPath: cmdPath) {
                            NSWorkspace.shared.open(URL(fileURLWithPath: cmdPath))
                        } else {
                            isShowingLinuxConnectAlert = true
                        }
                        coordinator.showToast("仮想Linux環境 (connect.command / gcloud) への接続を開始しました")
                    }
                }
                .padding(.horizontal, 36)
                .padding(.bottom, 24)
            }
        }
        .alert("仮想Linux接続 (connect.command)", isPresented: $isShowingLinuxConnectAlert) {
            Button("OK") {}
        } message: {
            Text("Software/Program/Command/connect.command および Software/Program/Gcloud/gcloud_connect_linux.sh を用いて仮想Linux (tohostudio-linux / MacMini) へ接続します。")
        }
    }

    private func baseSoftwareIconButton(_ dest: V3AppDestination) -> some View {
        Button(action: { coordinator.open(dest) }) {
            VStack(spacing: 10) {
                if dest == .characterMaker {
                    // Slide 118 uses the landscape artwork / app logo for CharacterMaker
                    AppLogoView(size: 94, cornerRadius: 4)
                } else {
                    Image(systemName: keynoteBaseIconName(for: dest))
                        .font(.system(size: 76, weight: .regular))
                        .foregroundColor(V3KeynoteTheme.darkRedIcon)
                        .frame(width: 106, height: 94)
                }
                Text(dest.rawValue)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(dest.subtitle)
    }

    private func miniAppIconButton(_ dest: V3AppDestination) -> some View {
        Button(action: { coordinator.open(dest) }) {
            VStack(spacing: 8) {
                Image(systemName: keynoteMiniIconName(for: dest))
                    .font(.system(size: 42, weight: .regular))
                    .foregroundColor(V3KeynoteTheme.darkRedIcon)
                    .frame(width: 56, height: 52)
                Text(dest.rawValue)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(dest.subtitle)
    }

    private func keynoteBaseIconName(for dest: V3AppDestination) -> String {
        switch dest {
        case .movieMaker: return "movieclapper.fill"
        case .characterMaker: return "photo.fill"
        case .slidesScenarioMaker: return "rectangle.inset.filled"
        case .gameMaker: return "gamecontroller.fill"
        case .soundMaker: return "music.note"
        case .assetStudio: return "doc.fill"
        default: return dest.iconName
        }
    }

    private func keynoteMiniIconName(for dest: V3AppDestination) -> String {
        switch dest {
        case .tohoAIStudio: return "sparkle"
        case .store: return "bag.fill"
        case .cloudAlignment: return "cloud.fill"
        case .storagePerformanceSaver: return "cylinder.split.1x2.fill"
        case .languageArea: return "globe"
        case .aquesTalk: return "mic.fill"
        case .securityTools: return "helm"
        case .browzer: return "camera.aperture"
        case .policyChecker: return "doc.badge.ellipsis"
        case .rreseter: return "power"
        default: return dest.iconName
        }
    }
}
