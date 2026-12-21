import Foundation
import SwiftUI
import AppKit
import TohoCore
import PaidAppExtensionModule

// MARK: - TohoStudio-PaidApp v3.0.0
// Paid/{Ads, Cloud, Add_supported_extensions, AI, App_Extension, Super_Bundle}.key 完全準拠

public enum PaidAppFlowStep: Equatable {
    case connecting
    case loading
    case linuxAuthGate
    case actionMenu
    case purchaseForm
    case confirmPurchase
    case checkoutProcessing(String)
    case checkoutCompleted
    case superBundleActivationPrompt
    case superBundleActivating
    case listOwned
    case trialVouchers
}

public struct PaidAppV3View: View {
    @ObservedObject private var coordinator = V3StudioCoordinator.shared
    @ObservedObject private var entitlements = PaidEntitlementEngine.shared
    @ObservedObject private var optionalAds = OptionalAdEngine.shared
    @ObservedObject private var linuxAuth = LinuxAuthService.shared

    @State private var selectedCategory: V3PaidCategory = .adsFree
    @State private var step: PaidAppFlowStep = .connecting
    @State private var isAuthenticatedForPaidSession: Bool = false

    // Category Purchase Form Selections
    @State private var selectedAdProduct: AdsFreeProductType = .processing
    @State private var selectedAdUnit: PaidTicketUnit = .time
    @State private var selectedAdQty: Int = 1

    @State private var selectedCloudProduct: CloudPaidProductType = .backup
    @State private var selectedCloudUnit: PaidTicketUnit = .time
    @State private var selectedCloudQty: Int = 1

    @State private var selectedExtTier: ExtensionTierPlan = .yen100
    @State private var selectedAIPlanId: String = "standard_380"

    // App Extension 2-step selection (Paid__App_Extension.key)
    @State private var appExtStep: Int = 1 // 1 = select software, 2 = select feature
    @State private var selectedAppExtSoftware: AppExtensionTargetSoftware = .movieMaker
    @State private var selectedAppExtKind: AppExtensionKind = .apple

    // Super Bundle & Sequential Blackout State Machine (Paid__Super_Bundle.key Slides 16-37)
    @State private var selectedSuperBundle: SuperBundleTier = .single
    @State private var sbIsBlackout: Bool = false
    @State private var sbStatusText: String = ""
    @State private var sbProgressIndex: Int = 0
    @State private var sbTotalSteps: Int = 10

    @State private var statusFeedback: String = ""

    public init() {}

    public var body: some View {
        ZStack {
            VStack(spacing: 0) {
                V3MiniAppTopBar(virtualPath: "Paid/PaidApp/\(selectedCategory.rawValue).html")

                HStack(spacing: 0) {
                    // Left Category Sidebar (Keynote White Sidebar + Pale/Primary Blue Buttons)
                    VStack(spacing: 7) {
                        Text("公式有料機能")
                            .font(.headline)
                            .foregroundColor(.black)
                            .padding(.top, 4)

                        ForEach(V3PaidCategory.allCases) { cat in
                            V3KeynoteSidebarButton(cat.rawValue, isSelected: selectedCategory == cat, height: 38, font: .caption.bold()) {
                                selectedCategory = cat
                                if isAuthenticatedForPaidSession {
                                    step = .actionMenu
                                }
                            }
                        }

                        Divider().padding(.vertical, 4)

                        V3KeynoteSidebarButton("有料機能お試し券", isSelected: step == .trialVouchers, height: 34, font: .caption.bold()) {
                            if isAuthenticatedForPaidSession { step = .trialVouchers }
                        }
                        V3KeynoteSidebarButton("Paid-Info↗️", isSelected: false, height: 34, font: .caption.bold()) {
                            coordinator.openPaidInfo()
                        }
                        V3KeynoteSidebarButton("ストアに戻る", isSelected: false, height: 34, font: .caption.bold()) {
                            coordinator.open(.store)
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
                    .padding(10)
                    .frame(width: 215)
                    .background(V3KeynoteTheme.sidebarBg)
                    .colorScheme(.light)

                    // Right Step View on SkyBlue Background
                    VStack {
                        stepContentView
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(V3KeynoteTheme.skyBlue)
                    .colorScheme(.light)
                }
            }

            // Super Bundle Screen Blackout Overlay (Paid__Super_Bundle.key)
            if sbIsBlackout {
                Color.black.ignoresSafeArea()
                    .overlay(
                        VStack(spacing: 12) {
                            ProgressView().colorScheme(.dark)
                            Text("画面が何度か暗転します — 有料機能を有効化中...")
                                .foregroundColor(.white.opacity(0.85))
                                .font(.headline)
                            Text(sbStatusText)
                                .foregroundColor(.white.opacity(0.65))
                                .font(.caption)
                        }
                    )
                    .transition(.opacity)
            }
        }
        .onAppear {
            selectedCategory = coordinator.paidAppInitialCategory
            step = .connecting
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                if step == .connecting {
                    step = .loading
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                        if step == .loading {
                            if linuxAuth.isAuthenticatedSession {
                                isAuthenticatedForPaidSession = true
                                step = .actionMenu
                            } else {
                                step = .linuxAuthGate
                            }
                        }
                    }
                }
            }
        }
        .onChange(of: coordinator.paidAppInitialCategory) { newCategory in
            selectedCategory = newCategory
            if isAuthenticatedForPaidSession {
                step = .actionMenu
            }
        }
    }

    @ViewBuilder
    private var stepContentView: some View {
        switch step {
        case .connecting:
            VStack(spacing: 14) {
                ProgressView().scaleEffect(1.2)
                Text("PaidApp サーバーへ接続中…")
                    .font(.title3.bold())
                    .foregroundColor(.black)
                Text("対象カテゴリ: \(selectedCategory.rawValue)")
                    .font(.caption)
                    .foregroundColor(.black.opacity(0.7))
            }
            .padding(28)
            .background(Color.white.opacity(0.92))
            .cornerRadius(12)

        case .loading:
            VStack(spacing: 14) {
                ProgressView().scaleEffect(1.2)
                Text("プラン・購入情報を読み込み中…")
                    .font(.title3.bold())
                    .foregroundColor(.black)
            }
            .padding(28)
            .background(Color.white.opacity(0.92))
            .cornerRadius(12)

        case .linuxAuthGate:
            V3LinuxAuthModalView(
                purposeTitle: "PaidApp (\(selectedCategory.rawValue)) — 仮想Linuxアカウント認証",
                onDismiss: { coordinator.open(.store) },
                onAuthenticated: {
                    isAuthenticatedForPaidSession = true
                    step = .actionMenu
                }
            )

        case .actionMenu:
            actionMenuView

        case .purchaseForm:
            purchaseFormView

        case .confirmPurchase:
            confirmPurchaseView

        case .checkoutProcessing(let msg):
            VStack(spacing: 16) {
                ProgressView().scaleEffect(1.3)
                Text(msg).font(.title3.bold())
                Text("Macの電源を切らず、このままお待ちください。").font(.caption).foregroundColor(.secondary)
            }

        case .checkoutCompleted:
            VStack(spacing: 16) {
                Image(systemName: "checkmark.seal.fill").font(.system(size: 56)).foregroundColor(.green)
                Text("購入処理が終了しました").font(.title2.bold())
                Text(statusFeedback).foregroundColor(.secondary)
                HStack(spacing: 12) {
                    Button("一覧を開く") { step = .listOwned }.buttonStyle(.bordered)
                    Button("ストアアプリに戻る") { coordinator.open(.store) }.buttonStyle(.bordered)
                    Button("プログラムを終了") { coordinator.returnToAppTop() }.buttonStyle(.borderedProminent)
                }
            }
            .padding(24)

        case .superBundleActivationPrompt:
            VStack(spacing: 18) {
                Image(systemName: "sparkles.rectangle.stack.fill").font(.system(size: 54)).foregroundColor(.purple)
                Text("購入した機能の一括有効化をしますか？").font(.title2.bold())
                Text("有効化処理中は画面が何度か暗転し、4ソフトのアプリ拡張\(selectedSuperBundle.includesNonExtensionFeatures ? "およびバンドル対象有料機能" : "")を順次有効化・検証します。")
                    .font(.callout).foregroundColor(.secondary).multilineTextAlignment(.center).frame(maxWidth: 480)
                HStack(spacing: 14) {
                    Button("プログラムを終了") { coordinator.returnToAppTop() }.buttonStyle(.bordered)
                    Button("一括有効化を実行") { runSuperBundleSequentialActivation() }.buttonStyle(.borderedProminent)
                }
            }
            .padding(28)

        case .superBundleActivating:
            VStack(spacing: 16) {
                ProgressView(value: Double(sbProgressIndex), total: Double(max(1, sbTotalSteps)))
                    .frame(maxWidth: 420)
                Text(sbStatusText).font(.title3.bold())
                Text("進行状況: \(sbProgressIndex) / \(sbTotalSteps)").font(.caption).foregroundColor(.secondary)
            }
            .padding(28)

        case .listOwned:
            ownedEntitlementsListView

        case .trialVouchers:
            trialVouchersView
        }
    }

    // MARK: - Slide 20/21: Common Action Menu

    private var actionMenuView: some View {
        VStack(spacing: 20) {
            Text("\(selectedCategory.rawValue) — 操作内容を選択してください").font(.title2.bold())
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                menuCard("新規購入", "ベースパック残高から購入・ライセンス登録", "cart.badge.plus", .purple) {
                    appExtStep = 1
                    step = .purchaseForm
                }
                menuCard("一覧を開く / 登録確認", "現在の有効ステータス・ライセンスキー一覧を確認", "list.bullet.rectangle", .blue) {
                    step = .listOwned
                }
                if selectedCategory != .superBundle {
                    menuCard("有料機能お試し券を獲得", "お試し広告を視聴して事前にお試し券を取得", "play.rectangle.on.rectangle.fill", .orange) {
                        step = .trialVouchers
                    }
                }
                if selectedCategory == .cloud {
                    menuCard("CloudAlignment↗️", "クラウド接続・データ移行・独自ストレージを開く", "icloud.and.arrow.up", .cyan) {
                        coordinator.open(.cloudAlignment)
                    }
                } else if selectedCategory == .aiFeature {
                    menuCard("TohoAIStudio↗️", "TohoAIStudioミニソフトを開く", "sparkles", .teal) {
                        coordinator.open(.tohoAIStudio)
                    }
                } else {
                    menuCard("ストアアプリに戻る", "TohoStudioストアへ戻る", "bag.fill", .green) {
                        coordinator.open(.store)
                    }
                }
                menuCard("プログラムを終了", "PaidAppを終了してアプリトップへ戻る", "xmark.circle.fill", .red) {
                    coordinator.returnToAppTop()
                }
            }
            .frame(maxWidth: 620)
            Spacer()
        }
        .padding(28)
    }

    // MARK: - Per-Category Purchase Forms

    private var purchaseFormView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("\(selectedCategory.rawValue) — 購入内容の選択").font(.title2.bold())

                switch selectedCategory {
                case .adsFree:
                    Picker("広告種類", selection: $selectedAdProduct) {
                        ForEach(AdsFreeProductType.allCases) { Text($0.rawValue).tag($0) }
                    }
                    Picker("単位", selection: $selectedAdUnit) {
                        ForEach(PaidTicketUnit.allCases) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented)
                    Picker("数量", selection: $selectedAdQty) {
                        ForEach([1, 3, 6, 12], id: \.self) { Text("\($0)").tag($0) }
                    }.pickerStyle(.segmented)
                    Text("合計金額: ¥\(PaidEntitlementEngine.adsFreePriceJPY(product: selectedAdProduct, unit: selectedAdUnit, quantity: selectedAdQty).formatted())")
                        .font(.title3.bold()).foregroundColor(.purple)

                case .cloud:
                    Picker("機能を選択", selection: $selectedCloudProduct) {
                        ForEach(CloudPaidProductType.allCases) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented)
                    Picker("単位", selection: $selectedCloudUnit) {
                        ForEach(PaidTicketUnit.allCases) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented)
                    Picker("枚数 (1/3/6/12)", selection: $selectedCloudQty) {
                        ForEach([1, 3, 6, 12], id: \.self) { Text("\($0)").tag($0) }
                    }.pickerStyle(.segmented)
                    Text("合計金額: ¥\(PaidEntitlementEngine.cloudPriceJPY(product: selectedCloudProduct, unit: selectedCloudUnit, quantity: selectedCloudQty).formatted())")
                        .font(.title3.bold()).foregroundColor(.purple)
                    Button("機能の違いと仕様に関しては、取扱説明書をご参考ください↗️") {
                        coordinator.openDocument(relativePath: nil, title: "Toho-Studio \(V3StudioCoordinator.displayVersion) 取扱説明書")
                    }.buttonStyle(.link)

                case .addSupportedExtensions:
                    ForEach(ExtensionTierPlan.allCases) { tier in
                        Button(action: { selectedExtTier = tier }) {
                            HStack {
                                Image(systemName: selectedExtTier == tier ? "checkmark.circle.fill" : "circle")
                                VStack(alignment: .leading) {
                                    Text("\(tier.rawValue) (¥\(tier.priceJPY))").font(.headline)
                                    Text(tier.summaryDescription).font(.caption).foregroundColor(.secondary)
                                }
                                Spacer()
                            }
                            .padding(10)
                            .background(Color(NSColor.controlBackgroundColor))
                            .cornerRadius(8)
                        }.buttonStyle(.plain)
                    }
                    Button("有料プランの解約（無料版へ戻す）", role: .destructive) {
                        selectedExtTier = .free
                        step = .confirmPurchase
                    }

                case .aiFeature:
                    ForEach(FlatRatePlanInfo.defaultPlans) { plan in
                        Button(action: { selectedAIPlanId = plan.plan_id }) {
                            HStack {
                                Image(systemName: selectedAIPlanId == plan.plan_id ? "checkmark.circle.fill" : "circle")
                                VStack(alignment: .leading) {
                                    Text("\(plan.name) — ¥\(plan.price_jpy)/月 (最大\(plan.max_monthly_total)回)").font(.headline)
                                    Text(plan.description).font(.caption).foregroundColor(.secondary)
                                }
                                Spacer()
                            }
                            .padding(10)
                            .background(Color(NSColor.controlBackgroundColor))
                            .cornerRadius(8)
                        }.buttonStyle(.plain)
                    }
                    Button("有料プランの解約（無料プランへ）", role: .destructive) {
                        selectedAIPlanId = "free"
                        step = .confirmPurchase
                    }

                case .appExtension:
                    if appExtStep == 1 {
                        Text("Step 1: 利用するソフトを選択してください").font(.headline)
                        ForEach(AppExtensionTargetSoftware.allCases) { sw in
                            Button(action: {
                                selectedAppExtSoftware = sw
                                if sw != .slidesScenarioMaker && selectedAppExtKind == .powerPoint {
                                    selectedAppExtKind = .apple
                                }
                                if sw == .slidesScenarioMaker && selectedAppExtKind == .adobe {
                                    selectedAppExtKind = .apple
                                }
                                appExtStep = 2
                            }) {
                                HStack {
                                    Text(sw.rawValue).font(.headline)
                                    Spacer()
                                    Text("バンドル: ¥\(sw.bundlePriceJPY)").font(.caption).foregroundColor(.secondary)
                                    Image(systemName: "chevron.right")
                                }
                                .padding(12)
                                .background(Color(NSColor.controlBackgroundColor))
                                .cornerRadius(8)
                            }.buttonStyle(.plain)
                        }
                    } else {
                        Text("Step 2: \(selectedAppExtSoftware.rawValue) で利用する機能を選択してください").font(.headline)
                        let specs = AppExtensionRegistry.specs(for: selectedAppExtSoftware)
                        ForEach(AppExtensionKind.allCases) { kind in
                            let isPowerPointLocked = (kind == .powerPoint && selectedAppExtSoftware != .slidesScenarioMaker)
                            let isAdobeLocked = (kind == .adobe && selectedAppExtSoftware == .slidesScenarioMaker)
                            let disabled = isPowerPointLocked || isAdobeLocked
                            let matchedSpec: AppExtensionFeatureSpec? = {
                                switch kind {
                                case .apple: return specs.first(where: { $0.baseVendor == "Apple" })
                                case .adobe: return specs.first(where: { $0.baseVendor == "Adobe" })
                                case .powerPoint: return specs.first(where: { $0.baseVendor == "Microsoft" })
                                case .originalSupport: return specs.first(where: { $0.baseVendor == "何でも屋" })
                                case .bundle: return nil
                                }
                            }()
                            Button(action: { selectedAppExtKind = kind }) {
                                HStack {
                                    Image(systemName: selectedAppExtKind == kind ? "checkmark.circle.fill" : "circle")
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(matchedSpec?.displayName ?? kind.rawValue).font(.headline)
                                        if let caps = matchedSpec?.capabilities, !caps.isEmpty {
                                            Text(caps.joined(separator: " / ")).font(.caption2).foregroundColor(.secondary)
                                        }
                                    }
                                    Spacer()
                                    Text(disabled ? "このソフト非対応" : "¥\(kind.priceJPY(for: selectedAppExtSoftware))")
                                        .font(.caption)
                                }
                                .padding(10)
                                .background(Color(NSColor.controlBackgroundColor))
                                .opacity(disabled ? 0.4 : 1.0)
                                .cornerRadius(8)
                            }
                            .buttonStyle(.plain)
                            .disabled(disabled)
                        }
                        Button("◀ ソフト選択に戻る") { appExtStep = 1 }.buttonStyle(.bordered)
                    }

                case .superBundle:
                    Text("※スーパーバンドルはお試し広告非対応です。").font(.caption).foregroundColor(.orange)
                    ForEach(SuperBundleTier.allCases) { tier in
                        Button(action: { selectedSuperBundle = tier }) {
                            HStack {
                                Image(systemName: selectedSuperBundle == tier ? "checkmark.circle.fill" : "circle")
                                VStack(alignment: .leading) {
                                    Text(tier.rawValue).font(.headline)
                                    Text("4ソフト全アプリ拡張\(tier.includesExtensions300 ? " + 拡張子300円" : "")\(tier.includesAdsFree ? " + 月間広告フリー" : "")\(tier.includesCloudFree ? " + 月間クラウドフリー" : "")\(tier.includesBestAI ? " + 最強AI券" : "")")
                                        .font(.caption).foregroundColor(.secondary)
                                }
                                Spacer()
                                Text("¥\(tier.priceJPY.formatted())").font(.headline.monospacedDigit())
                            }
                            .padding(10)
                            .background(Color(NSColor.controlBackgroundColor))
                            .cornerRadius(8)
                        }.buttonStyle(.plain)
                    }
                }

                HStack {
                    Button("操作メニューに戻る") { step = .actionMenu }.buttonStyle(.bordered)
                    Button("プログラムを終了") { coordinator.open(.store) }.buttonStyle(.bordered)
                    Spacer()
                    if selectedCategory != .appExtension || appExtStep == 2 {
                        Button("購入内容の確認に進む") { step = .confirmPurchase }.buttonStyle(.borderedProminent)
                    }
                }
            }
            .padding(24)
        }
    }

    // MARK: - Confirmation & 4-Step BasePack Settlement

    private var confirmPurchaseView: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("購入内容の確認").font(.title2.bold())
            GroupBox("決済詳細 (支払い方法: ベースパック)") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("カテゴリ: \(selectedCategory.rawValue)")
                    Text("内容: \(purchaseSummaryText)")
                    Text("現在のベースパック残高: ¥\(entitlements.basePackBalanceJPY.formatted())")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(6)
            }
            if !statusFeedback.isEmpty {
                Text(statusFeedback).foregroundColor(.red).font(.caption)
            }
            HStack {
                if selectedCategory == .appExtension {
                    Button("ソフト選択に戻る") { appExtStep = 1; step = .purchaseForm }
                    Button("機能選択に戻る") { appExtStep = 2; step = .purchaseForm }
                } else {
                    Button("プラン選択に戻る") { step = .purchaseForm }
                }
                Spacer()
                Button("購入する") { runCheckoutSequence() }.buttonStyle(.borderedProminent)
            }
            Spacer()
        }
        .padding(24)
    }

    private var purchaseSummaryText: String {
        switch selectedCategory {
        case .adsFree:
            return "\(selectedAdProduct.rawValue) (\(selectedAdQty)\(selectedAdUnit.rawValue)) — ¥\(PaidEntitlementEngine.adsFreePriceJPY(product: selectedAdProduct, unit: selectedAdUnit, quantity: selectedAdQty).formatted())"
        case .cloud:
            return "\(selectedCloudProduct.rawValue) (\(selectedCloudQty)\(selectedCloudUnit.rawValue)) — ¥\(PaidEntitlementEngine.cloudPriceJPY(product: selectedCloudProduct, unit: selectedCloudUnit, quantity: selectedCloudQty).formatted())"
        case .addSupportedExtensions:
            return "\(selectedExtTier.rawValue) — ¥\(selectedExtTier.priceJPY)"
        case .aiFeature:
            let p = FlatRatePlanInfo.defaultPlans.first(where: { $0.plan_id == selectedAIPlanId }) ?? FlatRatePlanInfo.defaultPlans[0]
            return "\(p.name) — ¥\(p.price_jpy)/月"
        case .appExtension:
            return "\(selectedAppExtSoftware.rawValue) / \(selectedAppExtKind.rawValue) — ¥\(selectedAppExtKind.priceJPY(for: selectedAppExtSoftware))"
        case .superBundle:
            return "\(selectedSuperBundle.rawValue) — ¥\(selectedSuperBundle.priceJPY.formatted())"
        }
    }

    private func runCheckoutSequence() {
        statusFeedback = ""
        step = .checkoutProcessing("確認中です…")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            step = .checkoutProcessing("利用金額を引き落とし中です…")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                step = .checkoutProcessing("ベースパック残高を更新中です…")
                let result: Result<String, Error>
                switch selectedCategory {
                case .adsFree:
                    result = entitlements.purchaseAdsFree(product: selectedAdProduct, unit: selectedAdUnit, quantity: selectedAdQty)
                case .cloud:
                    result = entitlements.purchaseCloud(product: selectedCloudProduct, unit: selectedCloudUnit, quantity: selectedCloudQty)
                case .addSupportedExtensions:
                    result = entitlements.changeExtensionTier(to: selectedExtTier)
                case .aiFeature:
                    result = entitlements.changeAIPlan(planId: selectedAIPlanId)
                case .appExtension:
                    result = entitlements.purchaseAppExtension(software: selectedAppExtSoftware, kind: selectedAppExtKind)
                case .superBundle:
                    result = entitlements.purchaseSuperBundle(selectedSuperBundle)
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    switch result {
                    case .success(let msg):
                        statusFeedback = msg
                        if selectedCategory == .superBundle {
                            step = .superBundleActivationPrompt
                        } else {
                            step = .checkoutCompleted
                        }
                    case .failure(let err):
                        statusFeedback = err.localizedDescription
                        step = .confirmPurchase
                    }
                }
            }
        }
    }

    /// Exact Paid__Super_Bundle.key Slides 16-37 Sequential Blackout -> Activate -> Verify -> Blackout State Machine
    private func runSuperBundleSequentialActivation() {
        var components = [
            "FinalCutPro", "AdobePremierePro", "PixelmatorPro", "AdobePhotoShop",
            "LogicPro", "AdobeAudition", "Keynote", "PowerPoint",
            "4ソフトの独自機能とリモートサポート"
        ]
        if selectedSuperBundle.includesAdsFree { components.append("広告フリー") }
        if selectedSuperBundle.includesCloudFree { components.append("クラウド") }
        if selectedSuperBundle.includesExtensions300 { components.append("対応拡張子の追加") }
        if selectedSuperBundle.includesBestAI { components.append("AI機能") }

        sbTotalSteps = components.count
        sbProgressIndex = 0
        sbStatusText = "有料機能を有効化するための準備しています…"
        step = .superBundleActivating

        func processIndex(_ idx: Int) {
            if idx >= components.count {
                sbIsBlackout = false
                sbStatusText = "一括有効化の最終検証が完了しました！ストアアプリへ戻ります。"
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                    coordinator.showToast("スーパーバンドル (\(selectedSuperBundle.rawValue)) の一括有効化が完了しました")
                    coordinator.open(.store)
                }
                return
            }
            let comp = components[idx]
            sbStatusText = "\(comp) を有効化しています…"
            withAnimation { sbIsBlackout = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                entitlements.activateSuperBundleComponent(comp)
                withAnimation { sbIsBlackout = false }
                sbProgressIndex = idx + 1
                sbStatusText = "\(comp) の有効化と検証が完了しました"
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                    processIndex(idx + 1)
                }
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            processIndex(0)
        }
    }

    private var ownedEntitlementsListView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("現在の有料機能ステータス・登録確認").font(.title2.bold())
                    Spacer()
                    Button("戻る") { step = .actionMenu }.buttonStyle(.bordered)
                }
                GroupBox("契約・有効化サマリー") {
                    VStack(alignment: .leading, spacing: 6) {
                        LabeledContent("対応拡張子プラン", value: entitlements.activeExtensionTier.rawValue)
                        LabeledContent("AI定額プラン", value: entitlements.activeAIPlanId)
                        LabeledContent("クラウド バックアップ残時間", value: "\(entitlements.cloudBackupHours) 時間")
                        LabeledContent("クラウド 同期残時間", value: "\(entitlements.cloudSyncHours) 時間")
                        LabeledContent("3広告まとめフリー残時間", value: "\(entitlements.adsFreeHours[.bundle3] ?? 0) 時間")
                        LabeledContent("スーパーバンドル", value: entitlements.activeSuperBundle?.rawValue ?? "未契約")
                        LabeledContent("解放済みアプリ拡張数", value: "\(entitlements.unlockedAppExtensions.count) 件")
                    }.padding(6)
                }
                GroupBox("アプリ拡張 利用状況マトリクス (4ソフト×5機能)") {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("ソフト").font(.caption2.bold()).frame(width: 140, alignment: .leading)
                            Text("Apple").font(.caption2.bold()).frame(maxWidth: .infinity)
                            Text("Adobe/MS").font(.caption2.bold()).frame(maxWidth: .infinity)
                            Text("独自機能").font(.caption2.bold()).frame(maxWidth: .infinity)
                        }
                        Divider()
                        ForEach(AppExtensionTargetSoftware.allCases) { sw in
                            HStack {
                                Text(sw.rawValue).font(.caption2).frame(width: 140, alignment: .leading)
                                Text(entitlements.hasAppExtension(software: sw, feature: sw.appleFeatureName) ? "⚪︎" : "×").frame(maxWidth: .infinity)
                                Text(entitlements.hasAppExtension(software: sw, feature: sw.adobeOrOfficeFeatureName) ? "⚪︎" : "×").frame(maxWidth: .infinity)
                                Text(entitlements.hasOriginalSwitch(for: sw) ? "⚪︎" : "×").frame(maxWidth: .infinity)
                            }.font(.caption)
                        }
                    }.padding(6)
                }
                GroupBox("保有中の有料機能お試し券 (\(entitlements.trialVouchers.count)種)") {
                    if entitlements.trialVouchers.isEmpty {
                        Text("保有中のお試し券はありません").font(.caption).foregroundColor(.secondary)
                    } else {
                        ForEach(entitlements.trialVouchers) { v in
                            HStack {
                                Text("\(v.itemName) [\(v.unitLabel)]").font(.callout)
                                Spacer()
                                Text("残り \(v.remainingUses) 回").bold().foregroundColor(.orange)
                            }
                        }
                    }
                }
            }
            .padding(24)
        }
    }

    private var trialVouchersView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("有料機能お試し券の事前獲得（お試し広告）").font(.title2.bold())
                    Spacer()
                    Button("戻る") { step = .actionMenu }.buttonStyle(.bordered)
                }
                Text("guide.md 準拠：各ソフトから直接お試し広告を再生することはできません。事前にここで動画を視聴して「有料機能お試し券」を獲得してから、各ソフトで利用してください。")
                    .font(.caption).foregroundColor(.secondary)

                let catalog: [(V3PaidCategory, String, String, Int)] = [
                    (.cloud, "クラウド: バックアップ", "1時間", PaidEntitlementEngine.cloudTrialAdSeconds(unit: .time, quantity: 1)),
                    (.addSupportedExtensions, "対応拡張子: 100円プラン", "1時間", PaidEntitlementEngine.extensionTrialAdSeconds(tier: .yen100, unit: .time)),
                    (.addSupportedExtensions, "対応拡張子: 300円プラン", "1時間", PaidEntitlementEngine.extensionTrialAdSeconds(tier: .yen300, unit: .time)),
                    (.aiFeature, "AI機能: 無料追加プロンプト", "1プロンプト", PaidEntitlementEngine.aiTrialAdSeconds(planId: entitlements.activeAIPlanId, promptIndex: 1)),
                    (.appExtension, "ムービーメーカー:独自機能＆サポート", "1回利用", 15),
                    (.appExtension, "サウンドメーカー:独自機能＆サポート", "1回利用", 15),
                    (.appExtension, "ムービーメーカー:FinalCutPro", "1回利用", 30),
                    (.appExtension, "キャラクターメーカー:AdobePhotoShop", "1回利用", 45)
                ]

                ForEach(Array(catalog.enumerated()), id: \.offset) { _, row in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(row.1).font(.headline)
                            Text("単位: \(row.2) / 必要視聴時間: \(row.3)秒").font(.caption).foregroundColor(.secondary)
                        }
                        Spacer()
                        Button("お試し広告視聴 (\(row.3)秒) → 券を獲得") {
                            optionalAds.startTrialVideoAd(durationSeconds: row.3, itemDescription: row.1) {
                                entitlements.grantTrialVoucher(category: row.0, itemName: row.1, unitLabel: row.2, uses: 1, adSeconds: row.3)
                                coordinator.showToast("有料機能お試し券を獲得しました: \(row.1) [\(row.2)]")
                            }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding(10)
                    .background(Color(NSColor.controlBackgroundColor))
                    .cornerRadius(8)
                }
            }
            .padding(24)
        }
    }

    private func menuCard(_ title: String, _ subtitle: String, _ icon: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: icon).font(.title).foregroundColor(color)
                Text(title).font(.headline).foregroundColor(.primary)
                Text(subtitle).font(.caption).foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Color(NSColor.controlBackgroundColor))
            .cornerRadius(12)
        }
        .buttonStyle(.plain)
    }
}
