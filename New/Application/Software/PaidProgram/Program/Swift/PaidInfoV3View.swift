import Foundation
import SwiftUI
import AppKit
import TohoCore

// MARK: - Paid-Info v3.0.0 (Paid/Paid-Info.key 9 Slides 準拠)

public struct PaidInfoV3View: View {
    @ObservedObject private var coordinator = V3StudioCoordinator.shared
    @ObservedObject private var entitlements = PaidEntitlementEngine.shared
    @ObservedObject private var linuxService = CloudVirtualLinuxService.shared

    @State private var mainSection: String = "課金情報" // 課金情報 / 使用量
    @State private var billingSubTab: String = "公式" // ストア / 公式
    @State private var usageSubTab: String = "ストレージ" // メモリ / ストレージ / AIプロンプト

    public init() {}

    private var currentRouteString: String {
        if mainSection == "課金情報" {
            return billingSubTab == "ストア" ? "Paid/Paid-Info/Payments/Store.html" : "Paid/Paid-Info/Payments/Official.html"
        }
        switch usageSubTab {
        case "メモリ": return "Paid/Paid-Info/Usage/Memory.html"
        case "AIプロンプト": return "Paid/Paid-Info/Usage/AI.html"
        default: return "Paid/Paid-Info/Usage/Storage.html"
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Header & Route Bar
            HStack(spacing: 12) {
                AppLogoView(size: 28, cornerRadius: 6)
                Text("Paid-Info (課金情報＆使用量)").font(.title3.bold())
                Text(currentRouteString)
                    .font(.caption.monospaced())
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Color(NSColor.textBackgroundColor))
                    .cornerRadius(6)
                Spacer()
                Button("Store↗️") { coordinator.open(.store) }
                Button("認証システム↗️") { coordinator.open(.securityTools) }
                Button("ブラウザ版↗️") { coordinator.openBrowzer(url: "https://www.nanndemoya.net/cloud/tohostudio") }
                Button("アプリトップ") { coordinator.returnToAppTop() }.buttonStyle(.borderedProminent)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .padding(12)
            .background(Color(NSColor.controlBackgroundColor))

            Divider()

            HSplitView {
                // Left Navigation
                VStack(alignment: .leading, spacing: 10) {
                    Text("メイン項目").font(.caption.bold()).foregroundColor(.secondary)
                    Button(action: { mainSection = "課金情報" }) {
                        Label("課金情報", systemImage: "yensign.circle.fill")
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8)
                            .background(mainSection == "課金情報" ? Color.accentColor.opacity(0.18) : Color.clear)
                            .cornerRadius(8)
                    }.buttonStyle(.plain)

                    Button(action: { mainSection = "使用量" }) {
                        Label("使用量", systemImage: "chart.pie.fill")
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8)
                            .background(mainSection == "使用量" ? Color.accentColor.opacity(0.18) : Color.clear)
                            .cornerRadius(8)
                    }.buttonStyle(.plain)

                    Divider()
                    GroupBox("ベースパック残高") {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("¥\(entitlements.basePackBalanceJPY.formatted())")
                                .font(.title2.bold())
                                .foregroundColor(.green)
                            Text("支払い方法: ベースパック専用").font(.caption2).foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Button("PaidApp を開く↗️") { coordinator.open(.paidApp) }
                        .buttonStyle(.borderedProminent)
                        .frame(maxWidth: .infinity)
                    Spacer()
                }
                .padding(12)
                .frame(minWidth: 200, idealWidth: 220, maxWidth: 260)

                // Right Content
                VStack(alignment: .leading, spacing: 14) {
                    if mainSection == "課金情報" {
                        billingSectionView
                    } else {
                        usageSectionView
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onAppear {
            if !coordinator.paidInfoInitialSection.isEmpty {
                mainSection = coordinator.paidInfoInitialSection
            }
        }
    }

    private var billingSectionView: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Picker("課金種別", selection: $billingSubTab) {
                    Text("公式 (Official)").tag("公式")
                    Text("ストア (サードパーティ製)").tag("ストア")
                }
                .pickerStyle(.segmented)
                .frame(width: 300)
                Spacer()
                Button("[Billing-Information] 請求照会フォーム↗️") {
                    coordinator.openBrowzer(url: PaidEntitlementEngine.billingInfoFormURL)
                }
                .buttonStyle(.borderedProminent)
            }

            let filtered = entitlements.purchaseHistory.filter { $0.source == billingSubTab }
            if filtered.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "doc.text.magnifyingglass").font(.largeTitle).foregroundColor(.secondary)
                    Text("\(billingSubTab) の購入履歴はまだありません").foregroundColor(.secondary)
                    Button("PaidApp で有料機能を確認する") { coordinator.open(.paidApp) }
                        .buttonStyle(.bordered)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(filtered) { rec in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(rec.itemName).font(.headline)
                            Text("\(rec.category) / \(rec.paymentMethod) / \(rec.status)")
                                .font(.caption).foregroundColor(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing) {
                            Text("¥\(rec.amountJPY.formatted())").font(.headline.monospacedDigit())
                            Text(rec.purchasedAt.formatted(date: .numeric, time: .shortened))
                                .font(.caption2).foregroundColor(.secondary)
                        }
                    }
                }
            }
        }
    }

    private var usageSectionView: some View {
        VStack(alignment: .leading, spacing: 16) {
            Picker("使用量カテゴリ", selection: $usageSubTab) {
                Text("ストレージ").tag("ストレージ")
                Text("メモリ").tag("メモリ")
                Text("AIプロンプト").tag("AIプロンプト")
            }
            .pickerStyle(.segmented)
            .frame(width: 360)

            if usageSubTab == "ストレージ" {
                GroupBox("ストレージ使用状況 (仮想Mac / 統一保存先)") {
                    VStack(alignment: .leading, spacing: 10) {
                        ProgressView(value: 70.15, total: 153.0)
                            .tint(.blue)
                        HStack(spacing: 24) {
                            LabeledContent("使用容量", value: "70.15 GB")
                            LabeledContent("空き容量", value: "82.85 GB")
                            LabeledContent("容量上限", value: "153 GB")
                        }
                        Text("保存先ルート: \(TohoStudioV3Paths.shared.applicationRoot)")
                            .font(.caption).foregroundColor(.secondary)
                        GroupBox("Newフォルダ配下パス・主なファイル・備考 (ストレージ内訳)") {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack { Text("仮想MacOS (Tahoe 26.6.2)").bold(); Spacer(); Text("約 48.20 GB — システム領域・SwiftPMビルド環境") }.font(.caption)
                                HStack { Text("New/Application/Software/").bold(); Spacer(); Text("約 16.45 GB — 6内蔵ソフト・10ミニソフト・PaidProgram") }.font(.caption)
                                HStack { Text("New/Application/Documents/").bold(); Spacer(); Text("約 5.50 GB — 取扱説明書・MaikingBook・ヘルプ") }.font(.caption)
                            }.padding(4)
                        }
                        Button("Storage&PerformanceSaver で詳細削減を開く↗️") {
                            coordinator.open(.storagePerformanceSaver)
                        }.buttonStyle(.bordered)
                    }
                    .padding(10)
                }
            } else if usageSubTab == "メモリ" {
                GroupBox("メモリ使用状況 (仮想Mac RAM)") {
                    VStack(alignment: .leading, spacing: 10) {
                        ProgressView(value: 5600.0, total: 8192.0)
                            .tint(.purple)
                        HStack(spacing: 24) {
                            LabeledContent("全体使用量", value: "5600 MB")
                            LabeledContent("空き容量", value: "2592 MB")
                            LabeledContent("容量上限", value: "8192 MB")
                        }
                        GroupBox("Newフォルダ配下パス・主なファイル・備考 (メモリ内訳)") {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack { Text("仮想MacOSシステム (Tahoe 26.6.2)").bold(); Spacer(); Text("3200 MB — macOS カーネル・WindowServer") }.font(.caption)
                                HStack { Text("Store (:memory: カタログDB)").bold(); Spacer(); Text("480 MB — Ed25519検証済みインメモリSQLite") }.font(.caption)
                                HStack { Text("その他MiniApps・PaidProgram").bold(); Spacer(); Text("1920 MB — 6内蔵ソフト・TohoAIStudio・WKWebView") }.font(.caption)
                            }.padding(4)
                        }
                        Button("パフォーマンス設定を開く↗️") {
                            coordinator.open(.storagePerformanceSaver)
                        }.buttonStyle(.bordered)
                    }
                    .padding(10)
                }
            } else {
                GroupBox("AIプロンプト使用量") {
                    VStack(alignment: .leading, spacing: 10) {
                        LabeledContent("現在プラン", value: linuxService.userQuota.plan_name)
                        LabeledContent("残りプロンプト数", value: "\(linuxService.userQuota.remaining_prompts) / \(linuxService.userQuota.total_monthly_cap)")
                        LabeledContent("5時間上限残数", value: "\(linuxService.userQuota.windows.remaining_5hour) / \(linuxService.userQuota.windows.limit_5hour)")
                        LabeledContent("週間上限残数", value: "\(linuxService.userQuota.windows.remaining_weekly) / \(linuxService.userQuota.windows.limit_weekly)")
                        HStack(spacing: 12) {
                            Button("TohoAIStudio↗️") { coordinator.open(.tohoAIStudio) }.buttonStyle(.borderedProminent)
                            Button("PaidApp-AI↗️") { coordinator.openPaidApp(category: .aiFeature) }.buttonStyle(.bordered)
                        }
                    }
                    .padding(10)
                }
            }
            Spacer()
        }
    }
}
