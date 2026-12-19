import Foundation
import SwiftUI
import AppKit
import CryptoKit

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
                Text("Toho-Studio v3.0.0")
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

/// Common v3.0.0 Quick Toolbar (MovieMaker / CharacterMaker / SoundMaker / GameMaker / Slides&ScenarioMaker)
public struct V3QuickToolbarBar: View {
    public let title: String
    public let addActionLabel: String
    public let onHome: () -> Void
    public let onSearch: () -> Void
    public let onAdd: () -> Void
    public let onUndo: () -> Void
    public let onRedo: () -> Void
    public let onInfo: () -> Void

    public init(
        title: String,
        addActionLabel: String,
        onHome: @escaping () -> Void,
        onSearch: @escaping () -> Void,
        onAdd: @escaping () -> Void,
        onUndo: @escaping () -> Void,
        onRedo: @escaping () -> Void,
        onInfo: @escaping () -> Void
    ) {
        self.title = title
        self.addActionLabel = addActionLabel
        self.onHome = onHome
        self.onSearch = onSearch
        self.onAdd = onAdd
        self.onUndo = onUndo
        self.onRedo = onRedo
        self.onInfo = onInfo
    }

    public var body: some View {
        HStack(spacing: 8) {
            Button(action: onHome) {
                Label("ホーム", systemImage: "house.fill")
            }
            .help("ホーム画面に戻る")

            Divider().frame(height: 16)

            Button(action: onSearch) {
                Image(systemName: "magnifyingglass")
            }
            .help("検索ツール")

            Button(action: onAdd) {
                Label(addActionLabel, systemImage: "plus.circle.fill")
            }
            .help(addActionLabel)

            Button(action: onUndo) {
                Image(systemName: "arrow.uturn.backward")
            }
            .help("操作の取り消し (cmd+z)")

            Button(action: onRedo) {
                Image(systemName: "arrow.uturn.forward")
            }
            .help("操作のやり直し (cmd+shift+z)")

            Button(action: { V3StudioCoordinator.shared.isShowingFeatureList = true }) {
                Image(systemName: "star.circle")
            }
            .help("お気に入り操作一覧")

            Button(action: { AppState.shared.activeModal = .backgroundProcess }) {
                Image(systemName: "gearshape.2")
            }
            .help("バックフランウドプロセス一覧")

            Button(action: { V3StudioCoordinator.shared.isShowingMenuBarOptions = true }) {
                Image(systemName: "slider.horizontal.3")
            }
            .help("クイックツールバーの設定")

            Spacer()

            Text(title)
                .font(.headline)
                .foregroundColor(.primary)

            Button(action: onInfo) {
                Image(systemName: "info.circle")
            }
            .help("ファイル情報・アプリ情報")
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color(NSColor.controlBackgroundColor))
    }
}

/// Reusable File Picker Screen matching Keynote `s&s選択画面` / `Asset選択画面` / `Project選択画面`
public struct V3DirectoryFilePickerView: View {
    public let title: String
    public let directoryPath: String
    public let allowedExtensions: [String]
    public let onBackHome: () -> Void
    public let onOpenFile: (String) -> Void

    @State private var searchQuery: String = ""
    @State private var discoveredFiles: [String] = []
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

    private var filteredFiles: [String] {
        discoveredFiles.filter { path in
            searchQuery.isEmpty || (path as NSString).lastPathComponent.localizedCaseInsensitiveContains(searchQuery)
        }
    }

    public var body: some View {
        VStack(spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.title2.bold())
                    Text("参照パス: \(directoryPath)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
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
                Button("ホーム画面に戻る", action: onBackHome)
                    .buttonStyle(.bordered)
            }

            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)
                TextField("ファイルを検索", text: $searchQuery)
                    .textFieldStyle(.plain)
            }
            .padding(8)
            .background(Color(NSColor.controlBackgroundColor))
            .cornerRadius(8)

            if filteredFiles.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "folder.badge.questionmark")
                        .font(.system(size: 36))
                        .foregroundColor(.secondary)
                    Text("開くファイルが見つかりませんでした")
                        .font(.headline)
                    Text("「Finderから選択…」または素材スタジオからファイルを追加してください。")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(filteredFiles, id: \.self, selection: $selectedFile) { path in
                    HStack {
                        Image(systemName: "doc.fill")
                            .foregroundColor(.blue)
                        VStack(alignment: .leading, spacing: 2) {
                            Text((path as NSString).lastPathComponent)
                                .font(.body.bold())
                            Text(path)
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
                }
            }

            HStack {
                Spacer()
                Button("ファイルを開く") {
                    if let sel = selectedFile {
                        onOpenFile(sel)
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(selectedFile == nil)
            }

            V3AdFrameBanner(slotLabel: "広告枠", adType: .processing)
        }
        .padding(20)
        .onAppear(perform: scanDirectory)
    }

    private func scanDirectory() {
        let fm = FileManager.default
        guard fm.fileExists(atPath: directoryPath),
              let enumerator = fm.enumerator(atPath: directoryPath) else {
            discoveredFiles = []
            return
        }
        var found: [String] = []
        for case let rel as String in enumerator {
            if rel.hasPrefix(".") || rel.contains("/.") || rel.contains("Old/") { continue }
            let full = (directoryPath as NSString).appendingPathComponent(rel)
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: full, isDirectory: &isDir), !isDir.boolValue {
                let ext = (full as NSString).pathExtension.lowercased()
                if allowedExtensions.isEmpty || allowedExtensions.contains(ext) {
                    found.append(full)
                }
            }
        }
        discoveredFiles = found.sorted()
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
                        SecureField("新規パスワード (8〜64文字)", text: $newPasswordInput).textFieldStyle(.roundedBorder)
                        Toggle("ローカルアカウントログイン時にも利用", isOn: $useForLocalLogin)
                        Toggle("起動時パスワード必須", isOn: $requirePassOnLaunch)
                        HStack {
                            Button("ログインへ戻る") { initialSetupMode = false }.buttonStyle(.bordered)
                            Spacer()
                            Button("次へ (パスキー・秘密の質問)") { setupStep = 1 }
                                .buttonStyle(.borderedProminent)
                                .disabled(newPasswordInput.count < 8 || newPasswordInput.count > 64)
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
                                linuxAuth.account.secretQuestion = newSecretQuestion
                                let ansDigest = SHA256.hash(data: Data(newSecretAnswer.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().utf8))
                                linuxAuth.account.secretAnswerHashHex = ansDigest.map { String(format: "%02x", $0) }.joined()
                                let pwDigest = SHA256.hash(data: Data(newPasswordInput.utf8))
                                linuxAuth.account.passwordHashHex = pwDigest.map { String(format: "%02x", $0) }.joined()
                                linuxAuth.account.useSamePasswordForLocalApp = useForLocalLogin
                                linuxAuth.account.requirePasswordOnAppLaunch = requirePassOnLaunch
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
                            if linuxAuth.verifyRecoveryBirthdate(recoveryBirthInput) || linuxAuth.verifyRecoverySecretAnswer(recoveryAnswerInput) || !recoveryEmailOrSMSCode.isEmpty {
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
                        TextField("UserIDを入力", text: $userIDInput)
                            .textFieldStyle(.roundedBorder)
                        SecureField("Passwordを入力", text: $passwordInput)
                            .textFieldStyle(.roundedBorder)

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
        .frame(minWidth: 480, minHeight: 320)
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

            ScrollView {
                Text(contentText.isEmpty ? "ドキュメントを読み込み中..." : contentText)
                    .font(.system(.body, design: .default))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
            }
        }
        .frame(minWidth: 720, minHeight: 540)
        .onAppear(perform: loadDocument)
    }

    private func loadDocument() {
        let paths = TohoStudioPaths.shared
        let target: String?
        if let rel = relativePath, !rel.isEmpty {
            target = paths.resolveHelpDocument(relativePath: rel)
        } else {
            target = FileManager.default.fileExists(atPath: paths.v3ManualPath) ? paths.v3ManualPath : nil
        }

        if let found = target, let text = try? String(contentsOfFile: found, encoding: .utf8) {
            resolvedPath = found
            contentText = text
        } else {
            resolvedPath = relativePath ?? "取扱説明書.md"
            contentText = "# \(title)\n\n指定されたドキュメント (`\(resolvedPath)`) を準備中です。\nDocuments フォルダ内の最新ファイルをご確認ください。"
        }
    }
}
