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
            // Keynote Paid-Info.key Slide 5 Top Bar
            V3MiniAppTopBar(virtualPath: currentRouteString, showNavArrows: true)

            // Keynote Slide 5 2-Column White Left Sidebars + SkyBlue Content Area
            HStack(spacing: 0) {
                // Column 1 Sidebar: 課金情報 / 使用量 / Store↗️ / 認証システム↗️ / ブラウザ版↗️
                VStack(spacing: 8) {
                    V3KeynoteSidebarButton("課金情報", isSelected: mainSection == "課金情報", height: 40) {
                        mainSection = "課金情報"
                    }
                    V3KeynoteSidebarButton("使用量", isSelected: mainSection == "使用量", height: 40) {
                        mainSection = "使用量"
                    }
                    V3KeynoteSidebarButton("Store↗️", isSelected: false, height: 40) {
                        coordinator.open(.store)
                    }
                    V3KeynoteSidebarButton("認証システム↗️", isSelected: false, height: 40) {
                        coordinator.open(.securityTools)
                    }
                    V3KeynoteSidebarButton("ブラウザ版↗️", isSelected: false, height: 40) {
                        coordinator.openBrowzer(url: "https://www.nanndemoya.net/cloud/tohostudio")
                    }
                    Spacer()
                    V3KeynoteButton("PaidApp↗️", color: V3KeynoteTheme.primaryBlue, textColor: .black, height: 34, font: .caption.bold()) {
                        coordinator.open(.paidApp)
                    }
                    .padding(.bottom, 16)
                }
                .padding(8)
                .frame(width: 140)
                .background(V3KeynoteTheme.sidebarBg)
                .colorScheme(.light)

                Rectangle().fill(Color.black.opacity(0.12)).frame(width: 1)

                // Column 2 Sub-Sidebar: ストア / 公式 (or ストレージ / メモリ / AIプロンプト)
                VStack(spacing: 8) {
                    if mainSection == "課金情報" {
                        V3KeynoteSidebarButton("ストア", isSelected: billingSubTab == "ストア", height: 40) {
                            billingSubTab = "ストア"
                        }
                        V3KeynoteSidebarButton("公式", isSelected: billingSubTab == "公式", height: 40) {
                            billingSubTab = "公式"
                        }
                    } else {
                        V3KeynoteSidebarButton("ストレージ", isSelected: usageSubTab == "ストレージ", height: 40) {
                            usageSubTab = "ストレージ"
                        }
                        V3KeynoteSidebarButton("メモリ", isSelected: usageSubTab == "メモリ", height: 40) {
                            usageSubTab = "メモリ"
                        }
                        V3KeynoteSidebarButton("AIプロンプト", isSelected: usageSubTab == "AIプロンプト", height: 40) {
                            usageSubTab = "AIプロンプト"
                        }
                    }
                    Spacer()
                    VStack(alignment: .leading, spacing: 2) {
                        Text("残高").font(.caption2.bold()).foregroundColor(Color(white: 0.3))
                        Text("¥\(entitlements.basePackBalanceJPY.formatted())")
                            .font(.caption.bold())
                            .foregroundColor(Color(red: 0.0, green: 0.45, blue: 0.12))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(Color.white)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.black.opacity(0.15), lineWidth: 1))
                    .cornerRadius(6)
                    .padding(.bottom, 16)
                }
                .padding(8)
                .frame(width: 130)
                .background(V3KeynoteTheme.sidebarBg)
                .colorScheme(.light)

                // Right Main Area on SkyBlue Background (Slide 5)
                ScrollView {
                    VStack(alignment: .center, spacing: 18) {
                        if mainSection == "課金情報" {
                            billingSectionView
                        } else {
                            usageSectionView
                        }
                    }
                    .padding(28)
                    .frame(maxWidth: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(V3KeynoteTheme.skyBlue)
                .foregroundColor(.black)
                .colorScheme(.light)
            }
        }
        .onAppear {
            if !coordinator.paidInfoInitialSection.isEmpty {
                mainSection = coordinator.paidInfoInitialSection
            }
        }
    }

    private var billingSectionView: some View {
        let filtered = entitlements.purchaseHistory.filter { $0.source == billingSubTab }
        return VStack(spacing: 16) {
            Text("請求情報").font(.title2.bold())
            Text("ベースパック残高: ¥\(entitlements.basePackBalanceJPY.formatted())（支払い方法: ベースパック専用）")
                .font(.callout)

            Text("購入明細").font(.headline).padding(.top, 10)

            // Keynote Slide 5 Black-bordered Purchase Details Table
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Text("購入日").font(.headline).frame(maxWidth: .infinity).padding(10)
                    Rectangle().fill(Color.black).frame(width: 1)
                    Text("購入内容").font(.headline).frame(maxWidth: .infinity).padding(10)
                    Rectangle().fill(Color.black).frame(width: 1)
                    Text("金額").font(.headline).frame(maxWidth: .infinity).padding(10)
                }
                .overlay(Rectangle().stroke(Color.black, lineWidth: 1))

                if filtered.isEmpty {
                    HStack(spacing: 0) {
                        Text("—").font(.callout.bold()).frame(maxWidth: .infinity).padding(14)
                        Rectangle().fill(Color.black).frame(width: 1)
                        Text("\(billingSubTab)の購入履歴はまだありません").font(.callout).frame(maxWidth: .infinity).padding(14)
                        Rectangle().fill(Color.black).frame(width: 1)
                        Text("¥0").font(.callout).frame(maxWidth: .infinity).padding(14)
                    }
                    .overlay(Rectangle().stroke(Color.black, lineWidth: 1))
                } else {
                    ForEach(filtered) { rec in
                        HStack(spacing: 0) {
                            Text(rec.purchasedAt.formatted(date: .numeric, time: .shortened)).font(.caption).frame(maxWidth: .infinity).padding(10)
                            Rectangle().fill(Color.black).frame(width: 1)
                            Text("\(rec.itemName) (\(rec.status))").font(.callout.bold()).frame(maxWidth: .infinity).padding(10)
                            Rectangle().fill(Color.black).frame(width: 1)
                            Text("¥\(rec.amountJPY.formatted())").font(.callout.monospacedDigit()).frame(maxWidth: .infinity).padding(10)
                        }
                        .overlay(Rectangle().stroke(Color.black, lineWidth: 1))
                    }
                }
            }
            .frame(maxWidth: 640)

            VStack(spacing: 6) {
                Button("見覚えのない明細が載っている場合…") {
                    coordinator.openBrowzer(url: PaidEntitlementEngine.billingInfoFormURL)
                }
                .buttonStyle(.plain)
                .foregroundColor(.blue)
                .underline()
                .font(.caption.bold())

                Button("購入内容・日付・金額が食い違っている場合…") {
                    coordinator.openBrowzer(url: PaidEntitlementEngine.billingInfoFormURL)
                }
                .buttonStyle(.plain)
                .foregroundColor(.blue)
                .underline()
                .font(.caption.bold())
            }
            .padding(.top, 4)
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
