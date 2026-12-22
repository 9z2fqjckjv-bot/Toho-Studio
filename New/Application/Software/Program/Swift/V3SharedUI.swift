import Foundation
import SwiftUI
import AppKit
import CryptoKit

// MARK: - Keynote UI Design System (Viewer/*.key 24 Files Unified Theme)

public enum V3KeynoteTheme {
    /// Primary sky blue background used across App Top, Onboarding, MiniApps, and Paid views
    public static let skyBlue = Color(red: 0.651, green: 0.824, blue: 0.961)          // #A6D2F5
    /// Primary action button & active sidebar item fill
    public static let primaryBlue = Color(red: 0.424, green: 0.608, blue: 0.949)      // #6C9BF2
    /// Inactive sidebar item & bottom workspace tab fill
    public static let paleBlue = Color(red: 0.682, green: 0.784, blue: 0.925)         // #AEC8EC
    /// Built-in software home & file picker action button fill
    public static let cyanButton = Color(red: 0.165, green: 0.659, blue: 1.0)         // #2AA8FF
    /// Quit / destructive action button fill (e.g. アプリケーションを終了)
    public static let orangeAction = Color(red: 0.961, green: 0.545, blue: 0.231)     // #F58B3B
    /// Secondary return / consent checkbox fill
    public static let pinkAction = Color(red: 0.961, green: 0.639, blue: 0.780)       // #F5A3C7
    /// Deep crimson icon tint used on App Top icons
    public static let darkRedIcon = Color(red: 0.553, green: 0.082, blue: 0.0)        // #8D1500
    /// Bright high-contrast crimson icon tint on dark gray editor toolbar
    public static let toolbarIconRed = Color(red: 1.0, green: 0.353, blue: 0.212)    // #FF5A36
    /// Editor top toolbar background
    public static let editorToolbarGray = Color(red: 0.376, green: 0.376, blue: 0.376)// #606060
    /// Built-in software home center column background
    public static let homeCenterGray = Color(red: 0.412, green: 0.412, blue: 0.412)   // #696969
    /// Built-in software home side column header bar
    public static let homeSideHeaderGray = Color(red: 0.667, green: 0.667, blue: 0.667)// #AAAAAA
    /// Editor panel background & vertical ad column fill
    public static let editorBlack = Color.black
    /// Editor canvas / preview area & bottom tab strip fill
    public static let previewCanvasGray = Color(red: 0.824, green: 0.824, blue: 0.824)// #D2D2D2
    /// MiniApp / Paid top navigation bar fill
    public static let miniAppTopBarGray = Color(red: 0.878, green: 0.878, blue: 0.878)// #E0E0E0
    /// Light sidebar background for Store, AssetStudio, PolicyChecker, Paid-Info
    public static let sidebarBg = Color(red: 0.955, green: 0.955, blue: 0.960)        // #F4F4F5
}

/// Keynote-faithful sharp rectangular action button
public struct V3KeynoteButton: View {
    public let title: String
    public let color: Color
    public let textColor: Color
    public let width: CGFloat?
    public let height: CGFloat
    public let font: Font
    public let action: () -> Void

    public init(
        _ title: String,
        color: Color = V3KeynoteTheme.primaryBlue,
        textColor: Color = .black,
        width: CGFloat? = nil,
        height: CGFloat = 40,
        font: Font = .headline,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.color = color
        self.textColor = textColor
        self.width = width
        self.height = height
        self.font = font
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Text(title)
                .font(font)
                .foregroundColor(textColor)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 14)
                .frame(width: width, height: height)
                .frame(minWidth: width == nil ? 120 : nil)
                .background(color)
        }
        .buttonStyle(.plain)
    }
}

/// Keynote-faithful sidebar button (pale blue when inactive, primary blue when selected)
public struct V3KeynoteSidebarButton: View {
    public let title: String
    public let isSelected: Bool
    public let height: CGFloat
    public let font: Font
    public let action: () -> Void

    public init(
        _ title: String,
        isSelected: Bool,
        height: CGFloat = 38,
        font: Font = .subheadline.bold(),
        action: @escaping () -> Void
    ) {
        self.title = title
        self.isSelected = isSelected
        self.height = height
        self.font = font
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Text(title)
                .font(font)
                .foregroundColor(isSelected ? .black : Color(white: 0.22))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .background(isSelected ? V3KeynoteTheme.primaryBlue : V3KeynoteTheme.paleBlue)
        }
        .buttonStyle(.plain)
    }
}

/// Keynote-faithful MiniApp / Paid top navigation bar:
/// [AppLogo]      [<-]  Virtual/Path.html  [->]      [Blue Home Icon]
public struct V3MiniAppTopBar: View {
    public let virtualPath: String
    public let showNavArrows: Bool
    public let onBack: (() -> Void)?
    public let onForward: (() -> Void)?
    public let onHome: () -> Void

    public init(
        virtualPath: String,
        showNavArrows: Bool = false,
        onBack: (() -> Void)? = nil,
        onForward: (() -> Void)? = nil,
        onHome: @escaping () -> Void = { V3StudioCoordinator.shared.returnToAppTop() }
    ) {
        self.virtualPath = virtualPath
        self.showNavArrows = showNavArrows
        self.onBack = onBack
        self.onForward = onForward
        self.onHome = onHome
    }

    public var body: some View {
        HStack(spacing: 12) {
            AppLogoView(size: 24, cornerRadius: 4)

            Spacer()

            HStack(spacing: 18) {
                if showNavArrows {
                    Button(action: { onBack?() }) {
                        Image(systemName: "arrow.left")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(onBack != nil ? V3KeynoteTheme.primaryBlue : Color.gray.opacity(0.45))
                    }
                    .buttonStyle(.plain)
                    .disabled(onBack == nil)
                }

                Text(virtualPath)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.black)
                    .lineLimit(1)

                if showNavArrows {
                    Button(action: { onForward?() }) {
                        Image(systemName: "arrow.right")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(onForward != nil ? V3KeynoteTheme.primaryBlue : Color.gray.opacity(0.45))
                    }
                    .buttonStyle(.plain)
                    .disabled(onForward == nil)
                }
            }

            Spacer()

            Button(action: onHome) {
                Image(systemName: "house.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(V3KeynoteTheme.primaryBlue)
            }
            .buttonStyle(.plain)
            .help("アプリトップを表示")
        }
        .padding(.horizontal, 12)
        .frame(height: 36)
        .background(
            LinearGradient(
                colors: [Color(white: 0.94), V3KeynoteTheme.miniAppTopBarGray],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .overlay(
            Rectangle()
                .fill(Color.black.opacity(0.15))
                .frame(height: 1),
            alignment: .bottom
        )
    }
}

/// Keynote-faithful vertical black Ad Frame side column for Built-in Software Home & Picker screens
public struct V3KeynoteAdSideColumn: View {
    public let headerText: String
    public let adType: AdsFreeProductType

    @ObservedObject private var entitlements = PaidEntitlementEngine.shared
    @ObservedObject private var adManager = AdManager.shared

    public init(headerText: String, adType: AdsFreeProductType = .processing) {
        self.headerText = headerText
        self.adType = adType
    }

    public var body: some View {
        VStack(spacing: 0) {
            Text(headerText)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.black)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .frame(height: 32)
                .background(V3KeynoteTheme.homeSideHeaderGray)

            ZStack {
                V3KeynoteTheme.editorBlack
                if entitlements.isAdFree(for: adType) && !adManager.isForceShowAdsForTesting {
                    VStack(spacing: 10) {
                        AppLogoView(size: 48, cornerRadius: 10)
                        Text("広告フリー有効中")
                            .font(.caption.bold())
                            .foregroundColor(.white.opacity(0.7))
                    }
                    .padding(12)
                } else {
                    let ad = adManager.sampleAds[adManager.currentLeftAdIndex % max(1, adManager.sampleAds.count)]
                    VStack(spacing: 14) {
                        Spacer()
                        Text("広告枠")
                            .font(.title3.bold())
                            .foregroundColor(.white)
                        Text(ad.title)
                            .font(.caption.bold())
                            .foregroundColor(.white.opacity(0.8))
                            .multilineTextAlignment(.center)
                        Text(ad.headline)
                            .font(.caption2)
                            .foregroundColor(.white.opacity(0.6))
                            .multilineTextAlignment(.center)
                            .lineLimit(3)
                        Button(ad.callToAction) {
                            V3StudioCoordinator.shared.openBrowzer(url: ad.targetURL.absoluteString)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        Spacer()
                    }
                    .padding(14)
                }
            }
            .padding(8)
            .background(V3KeynoteTheme.homeSideHeaderGray)
        }
        .frame(minWidth: 210, idealWidth: 245, maxWidth: 270)
    }
}

/// Keynote-faithful 3-column Home Shell shared by MovieMaker, CharacterMaker, SoundMaker, GameMaker, Slides&ScenarioMaker
public struct V3SoftwareHomeShell<ButtonsContent: View>: View {
    public let rightHeaderTitle: String
    public let headingText: String
    public let adType: AdsFreeProductType
    public let buttonsContent: () -> ButtonsContent

    public init(
        rightHeaderTitle: String,
        headingText: String = "いずれかを選択",
        adType: AdsFreeProductType = .processing,
        @ViewBuilder buttonsContent: @escaping () -> ButtonsContent
    ) {
        self.rightHeaderTitle = rightHeaderTitle
        self.headingText = headingText
        self.adType = adType
        self.buttonsContent = buttonsContent
    }

    public var body: some View {
        HStack(spacing: 0) {
            V3KeynoteAdSideColumn(headerText: "TohoStudio \(V3StudioCoordinator.displayVersion)", adType: adType)

            VStack(spacing: 18) {
                Text(headingText)
                    .font(.system(size: 26, weight: .medium))
                    .foregroundColor(.white)
                    .padding(.top, 20)

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 16) {
                        buttonsContent()
                    }
                    .frame(maxWidth: 320)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }

                Text("TohoStudio")
                    .font(.system(size: 48, weight: .regular))
                    .foregroundColor(.white)
                    .padding(.bottom, 16)
            }
            .padding(.horizontal, 28)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(V3KeynoteTheme.homeCenterGray)

            V3KeynoteAdSideColumn(headerText: rightHeaderTitle, adType: adType)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Keynote-Faithful Shared UI Components for Toho-Studio v3.0.0

public struct V3AdFrameBanner: View {
    public let slotLabel: String
    public let adType: AdsFreeProductType

    @ObservedObject private var entitlements = PaidEntitlementEngine.shared
    @ObservedObject private var adManager = AdManager.shared

    public init(slotLabel: String = "広告枠", adType: AdsFreeProductType = .processing) {
        self.slotLabel = slotLabel
        self.adType = adType
    }

    public var body: some View {
        if entitlements.isAdFree(for: adType) && !adManager.isForceShowAdsForTesting {
            HStack(spacing: 8) {
                AppLogoView(size: 20, cornerRadius: 4)
                Text("広告フリー有効中 (\(adType.rawValue))")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
                Text("Toho-Studio \(V3StudioCoordinator.displayVersion)")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color(NSColor.controlBackgroundColor).opacity(0.6))
            .cornerRadius(8)
        } else {
            let ad = adManager.sampleAds[adManager.currentLeftAdIndex % max(1, adManager.sampleAds.count)]
            HStack(spacing: 12) {
                Text(slotLabel)
                    .font(.caption2.bold())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.orange.opacity(0.2))
                    .foregroundColor(.orange)
                    .cornerRadius(4)
                Image(systemName: ad.iconSystemName)
                    .foregroundColor(ad.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(ad.title) — \(ad.headline)")
                        .font(.caption.bold())
                        .lineLimit(1)
                    Text(ad.bodyText)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Button(ad.callToAction) {
                    V3StudioCoordinator.shared.openBrowzer(url: ad.targetURL.absoluteString)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(NSColor.controlBackgroundColor))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.orange.opacity(0.35), lineWidth: 1))
            )
        }
    }
}

/// Optional Ad Panel obeying main.key Slides 107-115 (全表示 / 何でも屋 / ストア / 非表示[ロゴ])
public struct V3OptionalAdSlotView: View {
    public let destination: V3AppDestination
    public let title: String

    @ObservedObject private var coordinator = V3StudioCoordinator.shared
    @ObservedObject private var optionalAds = OptionalAdEngine.shared
    @State private var isFullscreenPresented = false

    public init(destination: V3AppDestination, title: String = "任意広告") {
        self.destination = destination
        self.title = title
    }

    public var body: some View {
        let mode = coordinator.optionalAdMode(for: destination)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(title, systemImage: "megaphone.fill")
                    .font(.headline)
                Spacer()
                Text("表示: \(mode.rawValue)")
                    .font(.caption2)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.secondary.opacity(0.15))
                    .cornerRadius(4)
                Text("累計: \(optionalAds.totalOptionalAdCount)回")
                    .font(.caption.bold())
                    .foregroundColor(.blue)
            }

            if mode == .hidden {
                VStack(spacing: 10) {
                    AppLogoView(size: 96, cornerRadius: 16)
                    Text("任意広告は非表示です")
                        .font(.callout.bold())
                    Text("各ソフトのオプション画面から「全表示」「何でも屋」「ストア」へ切替可能です。")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding()
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(optionalAds.currentCycleStage.rawValue)
                            .font(.caption.bold())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.blue.opacity(0.15))
                            .foregroundColor(.blue)
                            .cornerRadius(6)
                        Spacer()
                        Text("切替まで \(max(0, 60 - optionalAds.stageElapsedSeconds)) 秒")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }

                    GroupBox {
                        VStack(alignment: .leading, spacing: 6) {
                            if optionalAds.currentCycleStage == .image {
                                HStack(spacing: 8) {
                                    AppLogoView(size: 36, cornerRadius: 6)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(adHeadline(for: mode)).font(.subheadline.bold())
                                        Text("画像広告 / PRバナー表示中").font(.caption2).foregroundColor(.blue)
                                    }
                                }
                            } else if optionalAds.currentCycleStage == .video {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(LinearGradient(colors: [.black, .blue.opacity(0.45)], startPoint: .topLeading, endPoint: .bottomTrailing))
                                        .frame(height: 54)
                                    HStack(spacing: 8) {
                                        Image(systemName: "play.circle.fill").font(.title2).foregroundColor(.white)
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(adHeadline(for: mode)).font(.caption.bold()).foregroundColor(.white)
                                            Text("PR動画クリップ再生中 (60s)").font(.caption2).foregroundColor(.white.opacity(0.8))
                                        }
                                        Spacer()
                                    }.padding(.horizontal, 8)
                                }
                            } else {
                                Text(adHeadline(for: mode))
                                    .font(.subheadline.bold())
                            }
                            Text(adBody(for: mode))
                                .font(.caption)
                                .foregroundColor(.secondary)
                            HStack(spacing: 8) {
                                Button("詳細を見る (+1カウント)") {
                                    optionalAds.recordClick()
                                    V3StudioCoordinator.shared.showToast("任意広告クリックを記録しました (+1)")
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)

                                Button("全画面で表示 (+1カウント)") {
                                    optionalAds.recordFullscreenView()
                                    isFullscreenPresented = true
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        }
                        .padding(4)
                    }

                    HStack(spacing: 4) {
                        Text("5段階評価 (+1):")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                        ForEach(1...5, id: \.self) { star in
                            Button(action: { optionalAds.recordRating(star) }) {
                                Image(systemName: star <= optionalAds.lastRatedStars ? "star.fill" : "star")
                                    .foregroundColor(.yellow)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(Color(NSColor.windowBackgroundColor))
        .cornerRadius(10)
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.secondary.opacity(0.2)))
        .onAppear {
            if mode != .hidden {
                optionalAds.registerActiveAdSlot()
            }
        }
        .onDisappear {
            if mode != .hidden {
                optionalAds.unregisterActiveAdSlot()
            }
        }
        .onChange(of: mode) { newMode in
            if newMode == .hidden {
                optionalAds.unregisterActiveAdSlot()
            } else {
                optionalAds.registerActiveAdSlot()
            }
        }
        .sheet(isPresented: $isFullscreenPresented) {
            VStack(spacing: 16) {
                AppLogoView(size: 72, cornerRadius: 14)
                Text("任意広告 全画面プレビュー (\(optionalAds.currentCycleStage.rawValue))")
                    .font(.title2.bold())
                Text(adBody(for: mode))
                    .foregroundColor(.secondary)
                Button("閉じる") { isFullscreenPresented = false }
                    .buttonStyle(.borderedProminent)
            }
            .padding(32)
            .frame(minWidth: 520, minHeight: 340)
        }
    }

    private func adHeadline(for mode: V3OptionalAdMode) -> String {
        switch mode {
        case .nanndemoya: return "何でも屋 クラウド＆東方制作サポート PR"
        case .store: return "TohoStudioストア クリエイター公開作品＆素材ピックアップ"
        case .all: return "Google広告 / 何でも屋 / ストア ミックス配信中"
        case .hidden: return "Toho-Studio"
        }
    }

    private func adBody(for mode: V3OptionalAdMode) -> String {
        switch mode {
        case .nanndemoya:
            return "NanndemoyaCloud・独自ストレージ・AquesTalk正規ライセンス代理購入をご案内中。"
        case .store:
            return "オープンコモンズDBで公開中の最新東方二次創作素材・BGM・立ち絵・追加機能を今すぐチェック。"
        case .all:
            return "テキスト→画像→動画を1分ずつ循環再生し、1巡ごとに特典カウントが加算されます。"
        case .hidden:
            return ""
        }
    }
}

/// App Logo fallback shown when Paid `独自機能スイッチ` is OFF on paid editor templates
public struct V3PaidTemplateGateView<Content: View>: View {
    public let software: AppExtensionTargetSoftware
    public let templateTitle: String
    public let content: () -> Content

    @ObservedObject private var entitlements = PaidEntitlementEngine.shared

    public init(software: AppExtensionTargetSoftware, templateTitle: String, @ViewBuilder content: @escaping () -> Content) {
        self.software = software
        self.templateTitle = templateTitle
        self.content = content
    }

    public var body: some View {
        if entitlements.hasOriginalSwitch(for: software) {
            content()
        } else {
            VStack(spacing: 14) {
                AppLogoView(size: 92, cornerRadius: 16)
                Text("\(templateTitle)（有料機能）")
                    .font(.headline)
                Text("\(software.rawValue) の「リモートサポート＆独自機能追加」またはスーパーバンドルを有効化すると利用できます。")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 320)
                HStack(spacing: 10) {
                    Button("PaidAppで有効化↗️") {
                        V3StudioCoordinator.shared.openPaidApp(category: .appExtension)
                    }
                    .buttonStyle(.borderedProminent)
                    Button("お試し券を使用") {
                        if entitlements.consumeTrialVoucher(category: .appExtension, itemName: "\(software.rawValue):独自機能＆サポート") {
                            entitlements.unlockedAppExtensions.insert("\(software.rawValue):独自機能＆サポート")
                            V3StudioCoordinator.shared.showToast("有料機能お試し券を消費し、独自機能を一時解放しました")
                        } else {
                            V3StudioCoordinator.shared.showToast("事前にお試し券をPaidProgramから獲得してください")
                            V3StudioCoordinator.shared.openPaidApp(category: .appExtension)
                        }
                    }
                    .buttonStyle(.bordered)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding()
            .background(Color(NSColor.controlBackgroundColor).opacity(0.45))
        }
    }
}

/// Common v3.0.0 Quick Toolbar (Keynote-faithful dark gray bar + 8 deep crimson icons + right title)
public struct V3QuickToolbarBar: View {
    public let title: String
    public let addActionLabel: String
    public let onHome: () -> Void
    public let onSearch: () -> Void
    public let onAdd: () -> Void
    public let onUndo: () -> Void
    public let onRedo: () -> Void
    public let onInfo: () -> Void
    public let onSave: (() -> Void)?

    public init(
        title: String,
        addActionLabel: String,
        onHome: @escaping () -> Void,
        onSearch: @escaping () -> Void,
        onAdd: @escaping () -> Void,
        onUndo: @escaping () -> Void,
        onRedo: @escaping () -> Void,
        onInfo: @escaping () -> Void,
        onSave: (() -> Void)? = nil
    ) {
        self.title = title
        self.addActionLabel = addActionLabel
        self.onHome = onHome
        self.onSearch = onSearch
        self.onAdd = onAdd
        self.onUndo = onUndo
        self.onRedo = onRedo
        self.onInfo = onInfo
        self.onSave = onSave
    }

    public var body: some View {
        HStack(spacing: 14) {
            // 8 Keynote Quick Toolbar Icons in Deep Crimson (#8D1500) + Save to Material Studio
            quickIcon("house.fill", help: "ホーム画面に戻る", action: onHome)
            quickIcon("magnifyingglass", help: "検索ツール", action: onSearch)
            quickIcon("plus.circle.fill", help: addActionLabel, action: onAdd)
            quickIcon("square.and.arrow.down.fill", help: "素材スタジオ＞編集ファイルへ保存 (cmd+s)") {
                if let customSave = onSave {
                    customSave()
                } else {
                    let appState = AppState.shared
                    appState.performSave()
                    let ext = appState.currentModule.projectExtension
                    V3StudioCoordinator.shared.showToast("素材スタジオ＞編集ファイルへ保存しました: \(appState.currentProjectName).\(ext)")
                }
            }
            quickIcon("arrow.uturn.backward", help: "操作の取り消し (cmd+z)", action: onUndo)
            quickIcon("arrow.uturn.forward", help: "操作のやり直し (cmd+shift+z)", action: onRedo)
            quickIcon("star.circle.fill", help: "お気に入り操作一覧") {
                V3StudioCoordinator.shared.isShowingFeatureList = true
            }
            quickIcon("list.bullet.rectangle.portrait.fill", help: "バックグラウンドプロセス一覧") {
                AppState.shared.activeModal = .backgroundProcess
            }
            quickIcon("info.circle.fill", help: "ファイル情報") {
                onInfo()
            }
            quickIcon("gearshape.fill", help: "クイックツールバーの設定") {
                V3StudioCoordinator.shared.isShowingMenuBarOptions = true
            }

            Spacer()

            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 14)
        .frame(height: 40)
        .background(V3KeynoteTheme.editorToolbarGray)
    }

    private func quickIcon(_ systemName: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(V3KeynoteTheme.toolbarIconRed)
                .frame(width: 28, height: 28)
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

/// Directory scan result used by `V3DirectoryFilePickerView` (and unit tests)
public struct V3DirectoryScanResult: Equatable, Sendable {
    public let files: [String]
    public let excludedByExtensionCount: Int
    public let excludedExtensionCounts: [String: Int]
    public let topLevelFolders: [String]

    public init(
        files: [String],
        excludedByExtensionCount: Int,
        excludedExtensionCounts: [String: Int],
        topLevelFolders: [String]
    ) {
        self.files = files
        self.excludedByExtensionCount = excludedByExtensionCount
        self.excludedExtensionCounts = excludedExtensionCounts
        self.topLevelFolders = topLevelFolders
    }
}

/// Reusable File Picker Screen matching Keynote `s&s選択画面` / `Asset選択画面` / `Project選択画面` (3-column layout)
public struct V3DirectoryFilePickerView: View {
    public let title: String
    public let directoryPath: String
    public let allowedExtensions: [String]
    public let onBackHome: () -> Void
    public let onOpenFile: (String) -> Void

    @State private var searchQuery: String = ""
    @State private var discoveredFiles: [String] = []
    @State private var topLevelFolders: [String] = []
    @State private var selectedFolder: String = "すべて"
    @State private var excludedByExtensionCount: Int = 0
    @State private var excludedExtensionCounts: [String: Int] = [:]
    @State private var isScanning: Bool = false
    @State private var displayLimit: Int = 200
    @State private var selectedFile: String? = nil

    public init(
        title: String,
        directoryPath: String,
        allowedExtensions: [String] = [],
        onBackHome: @escaping () -> Void,
        onOpenFile: @escaping (String) -> Void
    ) {
        self.title = title
        self.directoryPath = directoryPath
        self.allowedExtensions = allowedExtensions
        self.onBackHome = onBackHome
        self.onOpenFile = onOpenFile
    }

    public static func scanDirectorySync(
        at directoryPath: String,
        allowedExtensions: [String]
    ) -> V3DirectoryScanResult {
        let fm = FileManager.default
        guard fm.fileExists(atPath: directoryPath),
              let enumerator = fm.enumerator(atPath: directoryPath) else {
            return V3DirectoryScanResult(files: [], excludedByExtensionCount: 0, excludedExtensionCounts: [:], topLevelFolders: [])
        }
        let normalizedAllowed = Set(allowedExtensions.map { $0.lowercased() })
        var found: [String] = []
        var excludedCount = 0
        var excludedExts: [String: Int] = [:]

        for case let rel as String in enumerator {
            let fileName = (rel as NSString).lastPathComponent
            let lowerName = fileName.lowercased()
            let lowerRel = rel.lowercased()
            if fileName.hasPrefix(".") ||
               rel.hasPrefix(".") ||
               rel.contains("/.") ||
               rel.contains("Old/") ||
               lowerRel.contains("__macosx") ||
               lowerRel.contains("__pycache__") ||
               lowerName == "thumbs.db" ||
               lowerName == "desktop.ini" {
                continue
            }
            let full = (directoryPath as NSString).appendingPathComponent(rel)
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: full, isDirectory: &isDir) {
                let ext = (full as NSString).pathExtension.lowercased()
                if isDir.boolValue {
                    // macOS Keynote (.key) パッケージディレクトリは1つのファイルとして扱う
                    if ext == "key" {
                        enumerator.skipDescendants()
                        if normalizedAllowed.isEmpty || normalizedAllowed.contains(ext) {
                            found.append(full)
                        } else {
                            excludedCount += 1
                            excludedExts[ext, default: 0] += 1
                        }
                    }
                } else {
                    if normalizedAllowed.isEmpty || normalizedAllowed.contains(ext) {
                        found.append(full)
                    } else {
                        excludedCount += 1
                        let key = ext.isEmpty ? "(拡張子なし)" : ext
                        excludedExts[key, default: 0] += 1
                    }
                }
            }
        }
        let folders = AssetStudioFolderImportService.listTopLevelFolders(in: directoryPath)
        return V3DirectoryScanResult(
            files: found.sorted(),
            excludedByExtensionCount: excludedCount,
            excludedExtensionCounts: excludedExts,
            topLevelFolders: folders
        )
    }

    private func relativePath(for fullPath: String) -> String {
        let base = directoryPath.hasSuffix("/") ? directoryPath : directoryPath + "/"
        if fullPath.hasPrefix(base) {
            return String(fullPath.dropFirst(base.count))
        }
        return (fullPath as NSString).lastPathComponent
    }

    private var filteredFiles: [String] {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        return discoveredFiles.filter { path in
            let rel = relativePath(for: path)
            if selectedFolder != "すべて" {
                if !rel.hasPrefix(selectedFolder + "/") {
                    return false
                }
            }
            if query.isEmpty { return true }
            return rel.localizedCaseInsensitiveContains(query)
        }
    }

    private var excludedSummaryText: String {
        let top = excludedExtensionCounts
            .sorted { $0.value > $1.value }
            .prefix(4)
            .map { ".\($0.key): \($0.value)件" }
            .joined(separator: ", ")
        return top
    }

    public var body: some View {
        HStack(spacing: 0) {
            V3KeynoteAdSideColumn(headerText: "TohoStudio \(V3StudioCoordinator.displayVersion)", adType: .processing)

            VStack(spacing: 10) {
                Text("開くファイルを選択…")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundColor(.white)
                    .padding(.top, 12)

                // White pill search bar matching Keynote Slide 6/7
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(Color(white: 0.35))
                    TextField("", text: $searchQuery, prompt: Text("ファイル名・フォルダ名で検索").foregroundColor(Color(white: 0.4)))
                        .textFieldStyle(.plain)
                        .foregroundColor(.black)
                    Spacer()
                    Button("更新") { scanDirectory() }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    Button("Finderから選択…") {
                        let panel = NSOpenPanel()
                        panel.canChooseFiles = true
                        panel.canChooseDirectories = false
                        panel.allowsMultipleSelection = false
                        if panel.runModal() == .OK, let url = panel.url {
                            onOpenFile(url.path)
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Color(white: 0.92))
                .cornerRadius(14)
                .colorScheme(.light)

                // Top-level folder filter chips
                if !topLevelFolders.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            Button("すべて (\(discoveredFiles.count))") {
                                selectedFolder = "すべて"
                                displayLimit = 200
                            }
                            .buttonStyle(.bordered)
                            .tint(selectedFolder == "すべて" ? V3KeynoteTheme.cyanButton : .gray)
                            .controlSize(.small)

                            ForEach(topLevelFolders, id: \.self) { folder in
                                Button("📁 \(folder)") {
                                    selectedFolder = folder
                                    displayLimit = 200
                                }
                                .buttonStyle(.bordered)
                                .tint(selectedFolder == folder ? V3KeynoteTheme.cyanButton : .gray)
                                .controlSize(.small)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }

                // File list panel
                Group {
                    if isScanning {
                        VStack(spacing: 12) {
                            ProgressView()
                                .controlSize(.large)
                            Text("フォルダをスキャン中…")
                                .font(.headline)
                                .foregroundColor(.white)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.black.opacity(0.78))
                    } else if filteredFiles.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: excludedByExtensionCount > 0 ? "lock.doc.fill" : "folder.badge.questionmark")
                                .font(.system(size: 36))
                                .foregroundColor(.white.opacity(0.8))
                            if excludedByExtensionCount > 0 && discoveredFiles.isEmpty {
                                Text("対象形式 (\(allowedExtensions.map { ".\($0)" }.joined(separator: ", "))) のファイルが見つかりませんでした")
                                    .font(.headline)
                                    .foregroundColor(.white)
                                    .multilineTextAlignment(.center)
                                Text("このフォルダ内には他の形式のファイルが \(excludedByExtensionCount) 件あります（例: \(excludedSummaryText)）")
                                    .font(.caption)
                                    .foregroundColor(.yellow)
                                    .multilineTextAlignment(.center)
                                Button("対応拡張子プランを確認・解放する") {
                                    V3StudioCoordinator.shared.openPaidApp(category: .addSupportedExtensions)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(V3KeynoteTheme.cyanButton)
                            } else {
                                Text("開くファイルが見つかりませんでした")
                                    .font(.headline)
                                    .foregroundColor(.white)
                            }
                            Text("参照パス: \(directoryPath)")
                                .font(.caption2)
                                .foregroundColor(.white.opacity(0.65))
                                .multilineTextAlignment(.center)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.black.opacity(0.78))
                    } else {
                        let visibleFiles = Array(filteredFiles.prefix(displayLimit))
                        VStack(spacing: 0) {
                            HStack {
                                Text("\(filteredFiles.count)件中 \(visibleFiles.count)件を表示")
                                    .font(.caption2)
                                    .foregroundColor(.white.opacity(0.75))
                                Spacer()
                                if excludedByExtensionCount > 0 {
                                    Text("他形式 \(excludedByExtensionCount)件除外")
                                        .font(.caption2)
                                        .foregroundColor(.white.opacity(0.6))
                                }
                            }
                            .padding(.horizontal, 6)
                            .padding(.bottom, 4)

                            List(selection: $selectedFile) {
                                ForEach(visibleFiles, id: \.self) { path in
                                    let rel = relativePath(for: path)
                                    HStack {
                                        Image(systemName: "doc.fill")
                                            .foregroundColor(V3KeynoteTheme.cyanButton)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text((path as NSString).lastPathComponent)
                                                .font(.body.bold())
                                            Text(rel)
                                                .font(.caption2)
                                                .foregroundColor(.secondary)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                        Button("開く") { onOpenFile(path) }
                                            .buttonStyle(.borderedProminent)
                                            .controlSize(.small)
                                    }
                                    .padding(.vertical, 2)
                                    .tag(path)
                                }
                                if filteredFiles.count > visibleFiles.count {
                                    HStack {
                                        Spacer()
                                        Button("さらに200件表示（残り \(filteredFiles.count - visibleFiles.count)件）") {
                                            displayLimit += 200
                                        }
                                        .buttonStyle(.bordered)
                                        Spacer()
                                    }
                                    .padding(.vertical, 6)
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Bottom 2 Cyan Buttons: ホーム画面に戻る / ファイルを開く
                HStack {
                    V3KeynoteButton("ホーム画面に戻る", color: V3KeynoteTheme.cyanButton, width: 170, height: 42, action: onBackHome)
                    Spacer()
                    V3KeynoteButton("ファイルを開く", color: selectedFile != nil ? V3KeynoteTheme.cyanButton : V3KeynoteTheme.cyanButton.opacity(0.45), width: 170, height: 42) {
                        if let sel = selectedFile {
                            onOpenFile(sel)
                        }
                    }
                    .disabled(selectedFile == nil)
                }
                .padding(.bottom, 12)
            }
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(V3KeynoteTheme.homeCenterGray)

            V3KeynoteAdSideColumn(headerText: title, adType: .processing)
        }
        .onAppear(perform: scanDirectory)
        .onChange(of: searchQuery) { _ in
            displayLimit = 200
        }
    }

    private func scanDirectory() {
        let dir = directoryPath
        let exts = allowedExtensions
        isScanning = true
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Self.scanDirectorySync(at: dir, allowedExtensions: exts)
            DispatchQueue.main.async {
                self.discoveredFiles = result.files
                self.excludedByExtensionCount = result.excludedByExtensionCount
                self.excludedExtensionCounts = result.excludedExtensionCounts
                self.topLevelFolders = result.topLevelFolders
                if self.selectedFolder != "すべて" && !result.topLevelFolders.contains(self.selectedFolder) {
                    self.selectedFolder = "すべて"
                }
                self.displayLimit = 200
                self.isScanning = false
            }
        }
    }
}

/// Reusable embedded AssetStudio panel for all 5 makers (search, folder chips, paging, real-file sync)
public struct V3EmbeddedAssetStudioPanel: View {
    public let title: String
    public let allowedTypes: [String]?
    public let actionLabel: String?
    public let selectedMaterialId: Binding<UUID?>?
    public let onSelect: ((MaterialItem) -> Void)?

    @ObservedObject private var appState = AppState.shared
    @ObservedObject private var coordinator = V3StudioCoordinator.shared
    @State private var searchQuery: String = ""
    @State private var selectedFolder: String = "すべて"
    @State private var displayLimit: Int = 200

    public init(
        title: String = "素材スタジオ (AssetStudio/Asset)",
        allowedTypes: [String]? = nil,
        actionLabel: String? = nil,
        selectedMaterialId: Binding<UUID?>? = nil,
        onSelect: ((MaterialItem) -> Void)? = nil
    ) {
        self.title = title
        self.allowedTypes = allowedTypes
        self.actionLabel = actionLabel
        self.selectedMaterialId = selectedMaterialId
        self.onSelect = onSelect
    }

    private var baseMaterials: [MaterialItem] {
        guard let allowedTypes, !allowedTypes.isEmpty else {
            return appState.materials
        }
        return appState.materials.filter { allowedTypes.contains($0.type) }
    }

    private var availableFolders: [String] {
        Array(Set(baseMaterials.map { $0.category })).sorted()
    }

    private var filteredMaterials: [MaterialItem] {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        return baseMaterials.filter { item in
            if selectedFolder != "すべて" && item.category != selectedFolder {
                return false
            }
            if query.isEmpty { return true }
            return item.title.localizedCaseInsensitiveContains(query) ||
                   item.category.localizedCaseInsensitiveContains(query) ||
                   item.filePath.localizedCaseInsensitiveContains(query)
        }
    }

    private func displayFolderPath(for item: MaterialItem) -> String {
        let paths = TohoStudioV3Paths.shared
        let bases = [paths.assetStudioAssetDir, paths.assetStudioAppsExportDir]
        for base in bases {
            let prefix = base.hasSuffix("/") ? base : base + "/"
            if item.filePath.hasPrefix(prefix) {
                let rel = String(item.filePath.dropFirst(prefix.count))
                let parent = (rel as NSString).deletingLastPathComponent
                if !parent.isEmpty && parent != "." && parent != "/" {
                    return parent
                }
            }
        }
        return item.category
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.headline)
                    .lineLimit(1)
                Spacer()
                Button {
                    appState.syncMaterialsFromAssetStudio()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .help("素材スタジオの実ファイルを再スキャン")

                Button("開く") { coordinator.open(.assetStudio) }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
            }

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.caption)
                    .foregroundColor(.secondary)
                TextField("素材を検索…", text: $searchQuery)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)
            }

            if !availableFolders.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        Button("すべて (\(baseMaterials.count))") {
                            selectedFolder = "すべて"
                            displayLimit = 200
                        }
                        .buttonStyle(.bordered)
                        .tint(selectedFolder == "すべて" ? .accentColor : .secondary)
                        .controlSize(.mini)

                        ForEach(availableFolders, id: \.self) { folder in
                            Button("📁 \(folder)") {
                                selectedFolder = folder
                                displayLimit = 200
                            }
                            .buttonStyle(.bordered)
                            .tint(selectedFolder == folder ? .accentColor : .secondary)
                            .controlSize(.mini)
                        }
                    }
                }
            }

            if filteredMaterials.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.title2)
                        .foregroundColor(.secondary)
                    Text("素材スタジオに素材がありません。「開く」からインポートしてください。")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(12)
            } else {
                let visibleItems = Array(filteredMaterials.prefix(displayLimit))
                List {
                    ForEach(visibleItems) { item in
                        HStack(spacing: 6) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title)
                                    .font(.caption.bold())
                                    .lineLimit(1)
                                Text("\(item.type) / 📁 \(displayFolderPath(for: item))")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            Spacer()
                            if let actionLabel {
                                Button(actionLabel) {
                                    selectedMaterialId?.wrappedValue = item.id
                                    onSelect?(item)
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.mini)
                            }
                        }
                        .padding(.vertical, 1)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            selectedMaterialId?.wrappedValue = item.id
                            onSelect?(item)
                        }
                        .listRowBackground(
                            selectedMaterialId?.wrappedValue == item.id
                                ? Color.accentColor.opacity(0.18)
                                : Color.clear
                        )
                    }
                    if filteredMaterials.count > visibleItems.count {
                        Button("さらに200件表示（残り \(filteredMaterials.count - visibleItems.count)件）") {
                            displayLimit += 200
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }
        }
        .padding(10)
        .onAppear {
            if appState.materials.isEmpty {
                appState.syncMaterialsFromAssetStudio()
            }
        }
        .onChange(of: searchQuery) { _ in
            displayLimit = 200
        }
    }
}

/// Loading Splash with `任意広告で暇つぶし` (MovieMaker S8, SoundMaker S71)
public struct V3LoadingWithOptionalAdView: View {
    public let statusText: String
    public let destination: V3AppDestination
    public let onCancelHome: () -> Void

    @State private var showOptionalVideoAd = false

    public init(statusText: String = "読み込み中…", destination: V3AppDestination, onCancelHome: @escaping () -> Void) {
        self.statusText = statusText
        self.destination = destination
        self.onCancelHome = onCancelHome
    }

    public var body: some View {
        VStack(spacing: 20) {
            Spacer()
            ProgressView()
                .scaleEffect(1.4)
            Text(statusText)
                .font(.title2.bold())
            HStack(spacing: 12) {
                Button("任意広告で暇つぶし (動画広告)") {
                    showOptionalVideoAd = true
                    OptionalAdEngine.shared.recordClick()
                }
                .buttonStyle(.borderedProminent)
                Button("ホーム画面に戻る", action: onCancelHome)
                    .buttonStyle(.bordered)
            }
            if showOptionalVideoAd {
                V3OptionalAdSlotView(destination: destination, title: "任意広告 (動画広告再生中)")
                    .frame(maxWidth: 520, maxHeight: 220)
            }
            Spacer()
            V3AdFrameBanner(slotLabel: "広告枠", adType: .processing)
        }
        .padding(24)
    }
}

/// Reusable Linux Auth Program Modal Sheet (Local_Security_Linux)
public struct V3LinuxAuthModalView: View {
    public let purposeTitle: String
    public let onDismiss: () -> Void
    public let onAuthenticated: () -> Void

    @ObservedObject private var linuxAuth = LinuxAuthService.shared
    @State private var userIDInput: String = ""
    @State private var passwordInput: String = ""
    @State private var recoveryMode: Bool = false
    @State private var initialSetupMode: Bool = false
    @State private var setupStep: Int = 0 // 0=password, 1=passkey+secretQ, 2=confirm, 3=writing
    @State private var newPasswordInput: String = ""
    @State private var useForLocalLogin: Bool = true
    @State private var requirePassOnLaunch: Bool = false
    @State private var enableLocalPasskey: Bool = false
    @State private var newSecretQuestion: String = "初めて飼ったペットの名前は？"
    @State private var newSecretAnswer: String = ""
    @State private var recoveryBirthInput: String = ""
    @State private var recoveryAnswerInput: String = ""
    @State private var recoveryEmailOrSMSCode: String = ""
    @State private var recoveryStatus: String? = nil

    public init(purposeTitle: String, onDismiss: @escaping () -> Void, onAuthenticated: @escaping () -> Void) {
        self.purposeTitle = purposeTitle
        self.onDismiss = onDismiss
        self.onAuthenticated = onAuthenticated
    }

    public var body: some View {
        VStack(spacing: 18) {
            HStack {
                Label("Linux認証プログラム (Local_Security_Linux)", systemImage: "terminal.fill")
                    .font(.headline)
                Spacer()
                Button("プログラムを終了", action: onDismiss)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
            Divider()

            Text(purposeTitle)
                .font(.subheadline)
                .foregroundColor(.secondary)

            if initialSetupMode {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Linux認証 初期設定 (Local_Security_Linux)").font(.title3.bold())
                    if setupStep == 0 {
                        SecureField("新規パスワード (半角英数字記号含む8〜64文字)", text: $newPasswordInput).textFieldStyle(.roundedBorder)
                        if !newPasswordInput.isEmpty && !linuxAuth.isValidPassword(newPasswordInput) {
                            Text("半角英字・数字・記号をすべて含む8〜64文字で入力してください。")
                                .font(.caption)
                                .foregroundColor(.red)
                        }
                        Toggle("ローカルアカウントログイン時にも利用", isOn: $useForLocalLogin)
                        Toggle("起動時パスワード必須", isOn: $requirePassOnLaunch)
                        HStack {
                            Button("ログインへ戻る") { initialSetupMode = false }.buttonStyle(.bordered)
                            Spacer()
                            Button("次へ (パスキー・秘密の質問)") { setupStep = 1 }
                                .buttonStyle(.borderedProminent)
                                .disabled(!linuxAuth.isValidPassword(newPasswordInput))
                        }
                    } else if setupStep == 1 {
                        Toggle("USB / ローカルパスキーを有効化する", isOn: $enableLocalPasskey)
                        TextField("秘密の質問", text: $newSecretQuestion).textFieldStyle(.roundedBorder)
                        TextField("秘密の質問の回答", text: $newSecretAnswer).textFieldStyle(.roundedBorder)
                        HStack {
                            Button("戻る") { setupStep = 0 }.buttonStyle(.bordered)
                            Spacer()
                            Button("最終確認へ") { setupStep = 2 }.buttonStyle(.borderedProminent)
                        }
                    } else if setupStep == 2 {
                        GroupBox("登録内容の最終確認") {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text("パスワード: •••••••• (\(newPasswordInput.count)文字)")
                                    Spacer()
                                    Button("変更する") { setupStep = 0 }.buttonStyle(.link)
                                }
                                HStack {
                                    Text("秘密の質問: \(newSecretQuestion)")
                                    Spacer()
                                    Button("変更する") { setupStep = 1 }.buttonStyle(.link)
                                }
                                Text("ローカルパスキー: \(enableLocalPasskey ? "有効" : "無効")").font(.caption)
                            }.padding(6)
                        }
                        HStack {
                            Button("戻る") { setupStep = 1 }.buttonStyle(.bordered)
                            Spacer()
                            Button("設定を書き込んで完了") {
                                setupStep = 3
                                linuxAuth.registerInitialPassword(
                                    userID: userIDInput.isEmpty ? linuxAuth.account.userID : userIDInput,
                                    password: newPasswordInput,
                                    sameForLocalApp: useForLocalLogin,
                                    requireOnLaunch: requirePassOnLaunch
                                )
                                linuxAuth.setSecretQuestion(question: newSecretQuestion, answer: newSecretAnswer)
                                linuxAuth.account.hasLocalPasskey = enableLocalPasskey
                                linuxAuth.saveAccount()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                                    initialSetupMode = false
                                    setupStep = 0
                                    onAuthenticated()
                                }
                            }.buttonStyle(.borderedProminent)
                        }
                    } else {
                        VStack(spacing: 10) {
                            ProgressView()
                            Text("ローカルアカウントの情報を書き込み中です… / 再起動中です…").font(.headline)
                        }.frame(maxWidth: .infinity).padding(20)
                    }
                }
            } else if recoveryMode {
                VStack(alignment: .leading, spacing: 12) {
                    Text("アカウント復旧")
                        .font(.title3.bold())
                    TextField("復旧したいUserIDを入力", text: $userIDInput)
                        .textFieldStyle(.roundedBorder)
                    TextField("生年月日 (yyyy/mm/dd)", text: $recoveryBirthInput)
                        .textFieldStyle(.roundedBorder)
                    Text("秘密の質問: \(linuxAuth.accountRecord.secretQuestion)")
                        .font(.caption.bold())
                    TextField("秘密の質問の回答を入力", text: $recoveryAnswerInput)
                        .textFieldStyle(.roundedBorder)
                    TextField("メール / SMS パスコード (任意)", text: $recoveryEmailOrSMSCode)
                        .textFieldStyle(.roundedBorder)

                    if let status = recoveryStatus {
                        Text(status)
                            .font(.caption)
                            .foregroundColor(.blue)
                    }

                    HStack {
                        Button("ログイン画面に戻る") { recoveryMode = false }
                            .buttonStyle(.bordered)
                        Spacer()
                        Button("復旧を確認") {
                            if linuxAuth.verifyRecoveryBirthdate(recoveryBirthInput) || linuxAuth.verifyRecoverySecretAnswer(recoveryAnswerInput) || linuxAuth.verifyRecoveryPasscode(recoveryEmailOrSMSCode) {
                                recoveryStatus = "アカウントの復旧は終了しました。開発者より新規パスワードを送付する通知を送信しました。"
                            } else {
                                recoveryStatus = "入力内容が一致しませんでした。再度ご確認ください。"
                            }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
            } else {
                switch linuxAuth.currentStep {
                case .loginForm:
                    VStack(alignment: .leading, spacing: 12) {
                        Text("ログインを実行する")
                            .font(.title3.bold())
                            .foregroundColor(.black)
                        TextField("", text: $userIDInput, prompt: Text("UserIDを入力").foregroundColor(Color(white: 0.42)))
                            .textFieldStyle(.plain)
                            .foregroundColor(.black)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(Color.white)
                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.black.opacity(0.28), lineWidth: 1))
                        SecureField("", text: $passwordInput, prompt: Text("Passwordを入力").foregroundColor(Color(white: 0.42)))
                            .textFieldStyle(.plain)
                            .foregroundColor(.black)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(Color.white)
                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.black.opacity(0.28), lineWidth: 1))

                        if let err = linuxAuth.lastError {
                            Text(err)
                                .font(.caption)
                                .foregroundColor(.red)
                        }

                        HStack {
                            Button("お困りの場合… (利用方法)") {
                                V3StudioCoordinator.shared.openDocument(
                                    relativePath: "Helps/Guide/Accounts/LocalAccounts/Linux認証プログラムの利用方法.md",
                                    title: "Linux認証プログラムの利用方法"
                                )
                            }
                            .buttonStyle(.link)
                            Button("アカウント復旧") {
                                recoveryMode = true
                            }
                            .buttonStyle(.link)
                            Button("新規初期設定") {
                                initialSetupMode = true
                                setupStep = 0
                            }
                            .buttonStyle(.link)
                            Spacer()
                            Button("ログインを実行") {
                                linuxAuth.performLogin(userID: userIDInput, password: passwordInput) {
                                    onAuthenticated()
                                }
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                default:
                    VStack(spacing: 14) {
                        ProgressView()
                            .scaleEffect(1.2)
                        Text(linuxAuth.currentStep.rawValue)
                            .font(.headline)
                    }
                    .padding(.vertical, 28)
                }
            }
        }
        .padding(24)
        .frame(minWidth: 500, maxWidth: 620, minHeight: 320)
        .background(Color.white.opacity(0.96))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.black.opacity(0.18), lineWidth: 1))
        .cornerRadius(12)
        .shadow(color: .black.opacity(0.12), radius: 8, y: 4)
        .foregroundColor(.black)
        .colorScheme(.light)
        .padding(20)
        .onAppear {
            if userIDInput.isEmpty {
                userIDInput = linuxAuth.accountRecord.userID
            }
            linuxAuth.startAuthenticationSequence()
        }
    }
}

/// Markdown Document & Help Viewer Sheet (Documents/取扱説明書.md, Helps/**/*.md, Notes.md)
public struct V3HelpDocumentViewerSheet: View {
    public let title: String
    public let relativePath: String?
    public let onClose: () -> Void

    @State private var contentText: String = ""
    @State private var resolvedPath: String = ""
    @State private var availableDocs: [String] = []
    @State private var selectedDocPath: String = ""

    public init(title: String, relativePath: String?, onClose: @escaping () -> Void) {
        self.title = title
        self.relativePath = relativePath
        self.onClose = onClose
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label(title, systemImage: "doc.text.fill")
                    .font(.headline)
                Spacer()
                if !resolvedPath.isEmpty {
                    Text((resolvedPath as NSString).lastPathComponent)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Button("閉じる", action: onClose)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
            }
            .padding(14)
            .background(Color(NSColor.controlBackgroundColor))
            Divider()

            HStack(spacing: 0) {
                if relativePath == nil && !availableDocs.isEmpty {
                    List(availableDocs, id: \.self, selection: $selectedDocPath) { path in
                        let rel = path.replacingOccurrences(of: TohoStudioV3Paths.shared.documentsDir + "/", with: "")
                        Text(rel)
                            .font(.caption)
                            .lineLimit(2)
                            .onTapGesture {
                                openFile(path)
                            }
                    }
                    .frame(width: 240)
                    Divider()
                }

                ScrollView {
                    Text(contentText.isEmpty ? "ドキュメントを読み込み中..." : contentText)
                        .font(.system(.body, design: .default))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(20)
                }
            }
        }
        .frame(minWidth: 780, minHeight: 560)
        .onAppear(perform: loadDocument)
    }

    private func openFile(_ path: String) {
        selectedDocPath = path
        resolvedPath = path
        if let text = try? String(contentsOfFile: path, encoding: .utf8) {
            contentText = text
        } else {
            contentText = "# 読み込みエラー\n\nファイルを開けませんでした: `\(path)`"
        }
    }

    private func loadDocument() {
        let paths = TohoStudioV3Paths.shared
        let fm = FileManager.default
        if relativePath == nil {
            var docs: [String] = []
            if let enumerator = fm.enumerator(atPath: paths.documentsDir) {
                while let rel = enumerator.nextObject() as? String {
                    if rel.hasSuffix(".md") && !rel.hasPrefix(".") {
                        docs.append((paths.documentsDir as NSString).appendingPathComponent(rel))
                    }
                }
            }
            availableDocs = docs.sorted()
            if fm.fileExists(atPath: paths.manualPath) {
                openFile(paths.manualPath)
                return
            } else if let first = availableDocs.first {
                openFile(first)
                return
            }
        }

        let target: String?
        if let rel = relativePath, !rel.isEmpty {
            target = paths.resolveHelpDocument(relativePath: rel)
        } else {
            target = fm.fileExists(atPath: paths.manualPath) ? paths.manualPath : nil
        }

        if let found = target, let text = try? String(contentsOfFile: found, encoding: .utf8) {
            resolvedPath = found
            selectedDocPath = found
            contentText = text
        } else {
            resolvedPath = relativePath ?? "取扱説明書.md"
            contentText = "# \(title)\n\n指定されたドキュメント (`\(resolvedPath)`) を準備中です。\nDocuments フォルダ内の最新ファイルをご確認ください。"
        }
    }
}
