import Foundation
import SwiftUI
import AppKit
import TohoCore

// MARK: - Toho-Studio v3.0.0 アプリトップ画面 (main.key Slide 104 完全準拠)

public struct V3AppTopScreenView: View {
    @ObservedObject private var coordinator = V3StudioCoordinator.shared
    @ObservedObject private var authBridge = NanndemoyaWebKitBridge.shared
    @ObservedObject private var entitlements = PaidEntitlementEngine.shared

    @State private var isShowingLinuxConnectAlert: Bool = false

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            // Top Branding Banner
            HStack(spacing: 14) {
                AppLogoView(size: 52, cornerRadius: 12)
                VStack(alignment: .leading, spacing: 3) {
                    Text("TohoStudio").font(.largeTitle.bold())
                    Text("アプリトップ — 内蔵ソフト6種 ＆ ミニソフト10種 統合ランチャー")
                        .font(.subheadline).foregroundColor(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text(authBridge.receivedProfile.map { "認証済み: \($0.name) (\($0.accountType))" } ?? "アカウント未認証 (SecurityToolsで設定)")
                        .font(.caption.bold())
                        .foregroundColor(authBridge.receivedProfile != nil ? .green : .orange)
                    HStack(spacing: 8) {
                        Button("PaidApp") { coordinator.open(.paidApp) }.buttonStyle(.bordered).controlSize(.small)
                        Button("Paid-Info") { coordinator.openPaidInfo() }.buttonStyle(.bordered).controlSize(.small)
                        Button("初回ツアー") { coordinator.isShowingOnboarding = true }.buttonStyle(.bordered).controlSize(.small)
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
            .background(Color(NSColor.controlBackgroundColor))

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    // 6 Built-in Base Software
                    VStack(alignment: .leading, spacing: 10) {
                        Label("内蔵ソフト (6種)", systemImage: "apps.ipad")
                            .font(.title3.bold())
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 14)], spacing: 14) {
                            ForEach(V3AppDestination.baseSoftwares) { dest in
                                appLauncherCard(dest)
                            }
                        }
                    }

                    Divider()

                    // 10 MiniApps
                    VStack(alignment: .leading, spacing: 10) {
                        Label("ミニソフト (10種)", systemImage: "square.grid.3x3.fill")
                            .font(.title3.bold())
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), spacing: 12)], spacing: 12) {
                            ForEach(V3AppDestination.miniApps) { dest in
                                miniAppLauncherCard(dest)
                            }
                        }
                    }

                    V3AdFrameBanner(slotLabel: "広告枠", adType: .processing)
                }
                .padding(24)
            }

            Divider()

            // Bottom Footer matching main.key Slide 104 verbatim
            HStack(spacing: 14) {
                Text(V3StudioCoordinator.brandFooter)
                    .font(.caption.bold())
                    .foregroundColor(.secondary)
                Spacer()
                Button {
                    let cmdPath = (TohoStudioV3Paths.shared.commonCommandsDir as NSString).appendingPathComponent("connect.command")
                    if FileManager.default.fileExists(atPath: cmdPath) {
                        NSWorkspace.shared.open(URL(fileURLWithPath: cmdPath))
                    } else {
                        isShowingLinuxConnectAlert = true
                    }
                    coordinator.showToast("仮想Linux環境 (connect.command / gcloud) への接続を開始しました")
                } label: {
                    Label("仮想Linuxに接続", systemImage: "terminal.fill")
                }
                .buttonStyle(.bordered)

                Button {
                    coordinator.openDocument(relativePath: nil, title: "Application/Documents ビューアー")
                } label: {
                    Label("ドキュメントを見る", systemImage: "book.fill")
                }
                .buttonStyle(.bordered)

                Button(role: .destructive) {
                    OptionalAdEngine.shared.syncCountsToVirtualLinux()
                    NSApplication.shared.terminate(nil)
                } label: {
                    Label("アプリケーションを終了", systemImage: "power")
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .background(Color(NSColor.controlBackgroundColor))
        }
        .alert("仮想Linux接続 (connect.command)", isPresented: $isShowingLinuxConnectAlert) {
            Button("OK") {}
        } message: {
            Text("Software/Program/Command/connect.command および Software/Program/Gcloud/gcloud_connect_linux.sh を用いて仮想Linux (tohostudio-linux / MacMini) へ接続します。")
        }
    }

    private func appLauncherCard(_ dest: V3AppDestination) -> some View {
        Button(action: { coordinator.open(dest) }) {
            HStack(spacing: 14) {
                Image(systemName: dest.iconName)
                    .font(.title)
                    .foregroundColor(dest.accentColor)
                    .frame(width: 48, height: 48)
                    .background(dest.accentColor.opacity(0.16))
                    .cornerRadius(12)
                VStack(alignment: .leading, spacing: 4) {
                    Text(dest.rawValue).font(.headline).foregroundColor(.primary)
                    Text(dest.subtitle).font(.caption).foregroundColor(.secondary).lineLimit(2)
                }
                Spacer()
            }
            .padding(14)
            .background(Color(NSColor.controlBackgroundColor))
            .cornerRadius(12)
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(dest.accentColor.opacity(0.25), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func miniAppLauncherCard(_ dest: V3AppDestination) -> some View {
        Button(action: { coordinator.open(dest) }) {
            HStack(spacing: 10) {
                Image(systemName: dest.iconName)
                    .font(.title3)
                    .foregroundColor(dest.accentColor)
                    .frame(width: 34, height: 34)
                    .background(dest.accentColor.opacity(0.15))
                    .cornerRadius(8)
                VStack(alignment: .leading, spacing: 2) {
                    Text(dest.rawValue).font(.subheadline.bold()).foregroundColor(.primary)
                    Text(dest.subtitle).font(.caption2).foregroundColor(.secondary).lineLimit(1)
                }
                Spacer()
            }
            .padding(10)
            .background(Color(NSColor.controlBackgroundColor))
            .cornerRadius(10)
        }
        .buttonStyle(.plain)
    }
}
