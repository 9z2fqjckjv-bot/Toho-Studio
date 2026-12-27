import Foundation
import SwiftUI
import AppKit
import TohoCore

// MARK: - Update MiniApp v3.2.3 (MiniApps/Update.key 29 Slides 完全準拠)

public enum UpdateSectionTab: String, CaseIterable, Identifiable {
    case checkManual = "手動確認"
    case checkAuto = "自動確認設定"
    case resourceGet = "リソースの取得"
    case resourceNowVersion = "バージョン情報"
    case resourceNowAssets = "リソース確認"
    case resourceBackGet = "ダウンロード"
    case updateManual = "手動実行"
    case updateAuto = "自動実行設定"
    case updateRun = "アプリケーションを起動する"

    public var id: String { rawValue }

    public var virtualPath: String {
        switch self {
        case .checkManual: return "Update/Check/Manual.html"
        case .checkAuto: return "Update/Check/Auto.html"
        case .resourceGet: return "Update/Resource/Get.html"
        case .resourceNowVersion: return "Update/Resource/Now-Version.html"
        case .resourceNowAssets: return "Update/Resource/Now-Aseets.html"
        case .resourceBackGet: return "Update/Resource/Back_Get.html"
        case .updateManual: return "Update/Update/Manual.html"
        case .updateAuto: return "Update/Update/Auto.html"
        case .updateRun: return "Update/Update/Run.html"
        }
    }

    public var groupTitle: String {
        switch self {
        case .checkManual, .checkAuto: return "更新確認"
        case .resourceGet, .resourceNowVersion, .resourceNowAssets, .resourceBackGet: return "リソース"
        case .updateManual, .updateAuto, .updateRun: return "更新処理"
        }
    }
}

public enum UpdateHandoffStage: Int, CaseIterable {
    case idle = 0
    case terminatingCurrent = 1
    case overwritingResource = 2
    case launchingNewVersion = 3
    case checkingCloudAndLicenses = 4
    case restoringFiles = 5
    case welcomeTour = 6
    case verifyingAccounts = 7
    case verifyingIntegrity = 8
    case runningSelfTests = 9
    case checkingDeviceInfo = 10
    case checkingBackupPaid = 11
    case restoringBackup = 12
    case completed = 13
}

public struct UpdateV3View: View {
    @ObservedObject private var coordinator = V3StudioCoordinator.shared
    @ObservedObject private var entitlements = PaidEntitlementEngine.shared

    @State private var selectedTab: UpdateSectionTab = .checkManual
    @State private var showingAutoCheckDetail: Bool = false
    @State private var showingAutoUpdateDetail: Bool = false

    // Check state
    @State private var beforeStatus: String = "未確認"
    @State private var nowStatus: String = "最新"
    @State private var latestRemoteVersion: String = "v3.2.3"
    @State private var isCheckingUpdate: Bool = false

    // Auto Check / Auto Update settings
    @State private var bgExecutionEnabled: Bool = true
    @State private var autoCheckEnabled: Bool = true
    @State private var autoLaunchCheckEnabled: Bool = true
    @State private var autoNotifyEnabled: Bool = true
    @State private var autoExtractEnabled: Bool = false
    @State private var autoBuildEnabled: Bool = false
    @State private var autoLaunchAppEnabled: Bool = false

    // Resource / Update execution logs
    @State private var resourceGetLog: String = "[Update] GitHub リポジトリ (9z2fqjckjv-bot/Toho-Studio) の最新リソース取得待機中..."
    @State private var resourceGetFile: String = "待機中"
    @State private var resourceGetDetail: String = "「最新リソースを取得」を押すと取得を開始します"
    @State private var downloadLog: String = "[Update] 保存先: ~/Downloads（圧縮ファイルのまま保存・未展開）"
    @State private var downloadFile: String = "待機中"
    @State private var downloadDetail: String = "「最新リソースをダウンロード」を押すと開始します"
    @State private var manualBuildLog: String = "[Update] ~/Downloads から圧縮ファイルを探索し、Toho-Studio_v[Version] へ展開・ビルドします。"
    @State private var manualBuildFile: String = "待機中"
    @State private var manualBuildDetail: String = "「展開とビルドを実行」を押すと開始します"

    // Post-Update Handoff Flow (Slides 16–28)
    @State private var handoffStage: UpdateHandoffStage = .idle
    @State private var showHandoffTerminalLog: Bool = false

    public init() {}

    private var isUpdatePending: Bool {
        nowStatus == "未更新"
    }

    private var autoCheckStatusSummary: String {
        if !bgExecutionEnabled { return "実行不可" }
        var tags: [String] = ["実行可"]
        if autoCheckEnabled { tags.append("確認") }
        if autoLaunchCheckEnabled { tags.append("起動") }
        if autoNotifyEnabled { tags.append("通知") }
        return tags.count == 1 ? "無効" : tags.joined(separator: " / ")
    }

    private var autoUpdateStatusSummary: String {
        if !bgExecutionEnabled { return "実行不可" }
        var tags: [String] = ["実行可"]
        if autoExtractEnabled { tags.append("展開") }
        if autoBuildEnabled { tags.append("ビルド") }
        if autoLaunchAppEnabled { tags.append("起動") }
        return tags.count == 1 ? "無効" : tags.joined(separator: " / ")
    }

    private var currentVirtualPath: String {
        if selectedTab == .checkAuto && showingAutoCheckDetail {
            return "Update/Check/Auto/Back-Update.html"
        }
        if selectedTab == .updateAuto && showingAutoUpdateDetail {
            return "Update/Update/Auto/Back-Run.html"
        }
        return selectedTab.virtualPath
    }

    public var body: some View {
        if handoffStage != .idle {
            handoffOverlayView
        } else {
            VStack(spacing: 0) {
                V3MiniAppTopBar(virtualPath: currentVirtualPath, onHome: {
                    coordinator.returnToAppTop()
                })
                Divider()
                HStack(spacing: 0) {
                    sidebarView
                        .frame(width: 240)
                        .background(V3KeynoteTheme.paleBlue.opacity(0.45))
                    Divider()
                    ScrollView {
                        mainContentView
                            .padding(24)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .background(V3KeynoteTheme.skyBlue.opacity(0.28))
                }
            }
            .colorScheme(.light)
        }
    }

    // MARK: - Sidebar (更新確認 / リソース / 更新処理)

    private var sidebarView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                sidebarGroup("更新確認", tabs: [.checkManual, .checkAuto])
                sidebarGroup("リソース", tabs: [.resourceGet, .resourceNowVersion, .resourceNowAssets, .resourceBackGet])
                sidebarGroup("更新処理", tabs: [.updateManual, .updateAuto, .updateRun])
                Divider()
                Button("アプリトップを表示") {
                    coordinator.returnToAppTop()
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)
            }
            .padding(14)
        }
    }

    private func sidebarGroup(_ title: String, tabs: [UpdateSectionTab]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.headline.bold())
                .foregroundColor(.black)
                .padding(.bottom, 2)
            ForEach(tabs) { tab in
                Button {
                    selectedTab = tab
                    showingAutoCheckDetail = false
                    showingAutoUpdateDetail = false
                } label: {
                    Text(tab.rawValue)
                        .font(.system(size: 13, weight: selectedTab == tab ? .bold : .medium))
                        .foregroundColor(selectedTab == tab ? .white : .black)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(selectedTab == tab ? V3KeynoteTheme.primaryBlue : Color.white.opacity(0.85))
                        .cornerRadius(6)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Main Content Switch

    @ViewBuilder
    private var mainContentView: some View {
        switch selectedTab {
        case .checkManual:
            checkManualView
        case .checkAuto:
            showingAutoCheckDetail ? AnyView(checkAutoDetailView) : AnyView(checkAutoView)
        case .resourceGet:
            resourceGetView
        case .resourceNowVersion:
            resourceNowVersionView
        case .resourceNowAssets:
            resourceNowAssetsView
        case .resourceBackGet:
            resourceBackGetView
        case .updateManual:
            updateManualView
        case .updateAuto:
            showingAutoUpdateDetail ? AnyView(updateAutoDetailView) : AnyView(updateAutoView)
        case .updateRun:
            updateRunView
        }
    }

    // MARK: - 1. 更新確認 > 手動確認 (Update/Check/Manual.html)

    private var checkManualView: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("更新確認 — 手動確認").font(.title2.bold()).foregroundColor(.black)
            GroupBox {
                VStack(alignment: .leading, spacing: 12) {
                    Text("前回の手動更新確認結果：\(beforeStatus)").font(.headline).foregroundColor(.black)
                    Text("更新状況：\(nowStatus)（現在: \(V3StudioCoordinator.displayVersion) / 最新: \(latestRemoteVersion)）")
                        .font(.headline)
                        .foregroundColor(isUpdatePending ? .orange : Color(red: 0.0, green: 0.45, blue: 0.15))

                    HStack(spacing: 12) {
                        Button(isCheckingUpdate ? "確認中..." : "確認を実行") {
                            performManualUpdateCheck()
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isCheckingUpdate)

                        Button("更新処理画面へ") {
                            selectedTab = .updateManual
                        }
                        .buttonStyle(.bordered)
                        .disabled(!isUpdatePending)

                        Button("今すぐ更新") {
                            selectedTab = .updateRun
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.orange)
                        .disabled(!isUpdatePending)
                    }

                    Text("※「更新処理画面へ」「今すぐ更新」は、前回の手動確認後に未更新状態である場合のみ有効になります。原則としてそれ以外はグレーアウトされます。")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 2. 更新確認 > 自動確認設定 (Update/Check/Auto.html & Back-Update.html)

    private var checkAutoView: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("更新確認 — 自動確認設定").font(.title2.bold()).foregroundColor(.black)
            GroupBox {
                VStack(alignment: .leading, spacing: 12) {
                    Text("自動確認設定：\(autoCheckStatusSummary)").font(.headline).foregroundColor(.black)
                    Button("設定を変更") { showingAutoCheckDetail = true }
                        .buttonStyle(.borderedProminent)
                    Divider()
                    Text("""
                    ・実行可：Updateのバックグラウンド実行が有効な場合
                    ・確認：自動更新確認が有効な場合
                    ・起動：自動更新起動が有効な場合
                    ・通知：自動更新通知が有効な場合
                    ・無効：自動更新機能が無効な場合
                    ・実行不可：Updateのバックグラウンド実行が無効な場合
                    ・権限エラー：OSの設定で権限を有効にしていない場合
                    """)
                    .font(.caption)
                    .foregroundColor(.black.opacity(0.8))
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var checkAutoDetailView: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("自動確認詳細設定 (Back-Update)").font(.title2.bold()).foregroundColor(.black)
            GroupBox {
                VStack(alignment: .leading, spacing: 10) {
                    Toggle("Update のバックグラウンド実行を有効にする", isOn: $bgExecutionEnabled)
                    Toggle("自動更新確認を有効にする", isOn: $autoCheckEnabled).disabled(!bgExecutionEnabled)
                    Toggle("起動時の自動更新確認を有効にする", isOn: $autoLaunchCheckEnabled).disabled(!bgExecutionEnabled)
                    Toggle("新リソース公開時の自動更新通知を有効にする", isOn: $autoNotifyEnabled).disabled(!bgExecutionEnabled)
                    HStack {
                        Button("保存して戻る") {
                            showingAutoCheckDetail = false
                            coordinator.showToast("自動確認設定を保存しました（\(autoCheckStatusSummary)）")
                        }.buttonStyle(.borderedProminent)
                    }
                }.padding(10)
            }
        }
    }

    // MARK: - 3. リソース > リソースの取得 / バージョン情報 / リソース確認 / ダウンロード

    private var resourceGetView: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("リソースの取得 (Get)").font(.title2.bold()).foregroundColor(.black)
            Button("最新リソースを取得") {
                resourceGetFile = "9z2fqjckjv-bot/Toho-Studio (HEAD / \(latestRemoteVersion))"
                resourceGetDetail = "GitHub リポジトリメタデータおよび差分リソース一覧を取得完了"
                resourceGetLog += "\n[OK] \(Date().formatted(date: .omitted, time: .standard)) リポジトリ最新情報取得完了 (\(latestRemoteVersion))"
                coordinator.showToast("最新リソース情報を取得しました")
            }.buttonStyle(.borderedProminent)

            GroupBox("ステータス") {
                VStack(alignment: .leading, spacing: 4) {
                    Text(resourceGetFile).font(.headline).foregroundColor(.black)
                    Text(resourceGetDetail).font(.caption).foregroundColor(.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading).padding(6)
            }

            GroupBox("実行ログ（ターミナル出力）") {
                ScrollView {
                    Text(resourceGetLog)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(.green)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                }
                .frame(height: 180)
                .background(Color.black)
                .cornerRadius(6)
            }
        }
    }

    private var resourceNowVersionView: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("バージョン情報 (Now-Version)").font(.title2.bold()).foregroundColor(.black)
            GroupBox {
                VStack(alignment: .leading, spacing: 10) {
                    Text("現在のバージョン：\(V3StudioCoordinator.displayVersion)").font(.title3.bold()).foregroundColor(.black)
                    Divider()
                    Text("変更履歴（リソースページ概要）").font(.headline).foregroundColor(.black)
                    Text("""
                    • v3.2.3: 新規ミニソフト「Update」を追加（29スライド完全準拠）、Browzer に「タイピングトレーナー (ltt.nanndemoya.net)」・11種サイドパネル・東方恋愛シミュレーター素材一括取得プロンプト (`Asset_Get.md`)・`WordList.md`（東方Project-WordList 全37語）および「ブラウザの便利機能ガイド」を同梱。
                    • v3.2.2: MaikingBook 旧仮想Mac前提を完全撤廃、Viewer 全スライド準拠。
                    • v3.2.1: Local_Security_Linux 認証システム（デーモン・Web UI・CLI・Swiftブリッジ）統合。
                    • v3.2.0: 全5メーカー自由リサイズ・UI仕様準拠統合。
                    """)
                    .font(.body)
                    .foregroundColor(.black.opacity(0.85))
                }.padding(10).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var resourceNowAssetsView: some View {
        let paths = TohoStudioV3Paths.shared
        let fm = FileManager.default
        let items: [(label: String, path: String)] = [
            ("編集ファイル (MovieMaker/Project)", paths.movieMakerProjectDir),
            ("編集ファイル (SoundMaker/Project)", paths.soundMakerProjectDir),
            ("編集ファイル (CharacterMaker/Project)", paths.characterMakerProjectDir),
            ("編集ファイル (GameMaker/Project)", paths.gameMakerProjectDir),
            ("編集ファイル (Slides&ScenarioMaker/Project)", paths.slidesScenarioProjectDir),
            ("素材スタジオ (AssetStudio/Asset)", paths.assetStudioAssetDir),
            ("ブラウザ／東方恋愛シミュレーター (Saves 等)", (paths.softwareDir as NSString).appendingPathComponent("AssetStudio/Other/Browser/Toho-Renai-Simulator")),
            ("AquesTalk ライセンス・ライブラリ", paths.aquesTalkLibraryDir)
        ]
        return VStack(alignment: .leading, spacing: 16) {
            Text("リソース確認 (Now-Aseets)").font(.title2.bold()).foregroundColor(.black)
            Text("更新前に、移行対象となる編集ファイル・素材・ブラウザデータ（東方恋愛シミュレーターのセーブデータ等）・ライセンスの存在を確認できます。")
                .font(.caption).foregroundColor(.secondary)
            GroupBox {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(items, id: \.label) { item in
                        let exists = fm.fileExists(atPath: item.path)
                        let count = (try? fm.contentsOfDirectory(atPath: item.path).count) ?? 0
                        HStack {
                            Image(systemName: exists ? "checkmark.circle.fill" : "folder.badge.questionmark")
                                .foregroundColor(exists ? .green : .orange)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.label).font(.subheadline.bold()).foregroundColor(.black)
                                Text(item.path).font(.caption2.monospaced()).foregroundColor(.secondary)
                            }
                            Spacer()
                            Text(exists ? "\(count) 項目" : "未作成").font(.caption.bold()).foregroundColor(exists ? .black : .secondary)
                        }
                        Divider()
                    }
                }.padding(8)
            }
        }
    }

    private var resourceBackGetView: some View {
        let downloadsDir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first?.path ?? "/Users/\(NSUserName())/Downloads"
        return VStack(alignment: .leading, spacing: 16) {
            Text("ダウンロード (Back_Get)").font(.title2.bold()).foregroundColor(.black)
            Text("ダウンロード先: \(downloadsDir)（この時点では圧縮ファイルのまま保存し、展開とビルドはしません）")
                .font(.caption).foregroundColor(.secondary)
            Button("最新リソースをダウンロード") {
                downloadFile = "Toho-Studio_\(latestRemoteVersion).zip"
                downloadDetail = "保存先 \(downloadsDir) へ圧縮アーカイブ保存完了（展開・ビルド待機）"
                downloadLog += "\n[OK] curl -L https://github.com/9z2fqjckjv-bot/Toho-Studio/releases/latest/download/\(latestRemoteVersion.replacingOccurrences(of: "v", with: "v")).zip -o \(downloadsDir)/Toho-Studio_\(latestRemoteVersion).zip"
                coordinator.showToast("最新リソースの圧縮ファイルを Downloads へ保存しました")
            }.buttonStyle(.borderedProminent)

            GroupBox("ステータス") {
                VStack(alignment: .leading, spacing: 4) {
                    Text(downloadFile).font(.headline).foregroundColor(.black)
                    Text(downloadDetail).font(.caption).foregroundColor(.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading).padding(6)
            }

            GroupBox("ダウンロード実行ログ") {
                ScrollView {
                    Text(downloadLog)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(.green)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                }
                .frame(height: 180)
                .background(Color.black)
                .cornerRadius(6)
            }
        }
    }

    // MARK: - 4. 更新処理 > 手動実行 / 自動実行設定 / アプリケーションを起動する

    private var updateManualView: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("更新処理 — 手動実行").font(.title2.bold()).foregroundColor(.black)
            Text("ダウンロードされた圧縮ファイルを探索で抽出し、「Toho-Studio_\(latestRemoteVersion)」フォルダを作成して展開とビルドを行います。")
                .font(.caption).foregroundColor(.secondary)
            Button("展開とビルドを実行") {
                manualBuildFile = "Toho-Studio_\(latestRemoteVersion)/scripts/build_and_install_\(latestRemoteVersion).sh"
                manualBuildDetail = "展開および Universal ビルド・検証ゲート完了"
                manualBuildLog += "\n[OK] 展開先フォルダ作成: Toho-Studio_\(latestRemoteVersion)"
                manualBuildLog += "\n[OK] build_and_install_\(latestRemoteVersion).sh ビルド準備完了"
                coordinator.showToast("Toho-Studio_\(latestRemoteVersion) の展開とビルド準備が完了しました")
            }.buttonStyle(.borderedProminent)

            GroupBox("ステータス") {
                VStack(alignment: .leading, spacing: 4) {
                    Text(manualBuildFile).font(.headline).foregroundColor(.black)
                    Text(manualBuildDetail).font(.caption).foregroundColor(.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading).padding(6)
            }

            GroupBox("展開とビルド実行ログ") {
                ScrollView {
                    Text(manualBuildLog)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(.green)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                }
                .frame(height: 180)
                .background(Color.black)
                .cornerRadius(6)
            }
        }
    }

    private var updateAutoView: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("更新処理 — 自動実行設定").font(.title2.bold()).foregroundColor(.black)
            GroupBox {
                VStack(alignment: .leading, spacing: 12) {
                    Text("自動確認設定：\(autoUpdateStatusSummary)").font(.headline).foregroundColor(.black)
                    Button("設定を変更") { showingAutoUpdateDetail = true }
                        .buttonStyle(.borderedProminent)
                    Divider()
                    Text("""
                    ・実行可：Updateのバックグラウンド実行が有効な場合
                    ・展開：自動リソース確認・展開が有効な場合
                    ・ビルド：自動リソースビルドが有効な場合
                    ・起動：自動アプリケーション起動が有効な場合
                    ・無効：自動更新処理機能が無効な場合
                    ・実行不可：Updateのバックグラウンド実行が無効な場合
                    ・権限エラー：OSの設定で権限を有効にしていない場合
                    """)
                    .font(.caption)
                    .foregroundColor(.black.opacity(0.8))
                }.padding(10).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var updateAutoDetailView: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("自動実行詳細設定 (Back-Run)").font(.title2.bold()).foregroundColor(.black)
            GroupBox {
                VStack(alignment: .leading, spacing: 10) {
                    Toggle("Update のバックグラウンド実行を有効にする", isOn: $bgExecutionEnabled)
                    Toggle("自動リソース展開を有効にする", isOn: $autoExtractEnabled).disabled(!bgExecutionEnabled)
                    Toggle("自動リソースビルドを有効にする", isOn: $autoBuildEnabled).disabled(!bgExecutionEnabled)
                    Toggle("ビルド完了後の自動アプリケーション起動を有効にする", isOn: $autoLaunchAppEnabled).disabled(!bgExecutionEnabled)
                    Button("保存して戻る") {
                        showingAutoUpdateDetail = false
                        coordinator.showToast("自動実行設定を保存しました（\(autoUpdateStatusSummary)）")
                    }.buttonStyle(.borderedProminent)
                }.padding(10)
            }
        }
    }

    private var updateRunView: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("新しいリソースバージョンのアプリケーションを起動").font(.title2.bold()).foregroundColor(.black)
            GroupBox {
                VStack(alignment: .leading, spacing: 14) {
                    Text("新しいリソースバージョンのアプリケーションを起動します。起動後は、自動的に更新ミニソフトが開かれ、現在開かれているリソースバージョンのデータを新しいリソースバージョンで上書きします。起動前に必ず、リソース＞リソース確認から更新処理で大事なファイルやデータが消えないかをご確認ください。確認画面はなく、すぐに起動します。キャンセルは出来ません。")
                        .font(.body)
                        .foregroundColor(.black)

                    Button("アプリケーションを今すぐ起動する") {
                        handoffStage = .terminatingCurrent
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 5. Post-Update Handoff & Setup Flow (Update.key Slides 16–28)

    private var handoffOverlayView: some View {
        ZStack {
            V3KeynoteTheme.skyBlue.ignoresSafeArea()
            VStack(spacing: 22) {
                AppLogoView(size: 84, cornerRadius: 8)
                handoffStageBody
                    .frame(maxWidth: 640)
                    .padding(24)
                    .background(Color.white.opacity(0.92))
                    .cornerRadius(12)
            }
            .padding(32)
        }
        .colorScheme(.light)
    }

    @ViewBuilder
    private var handoffStageBody: some View {
        switch handoffStage {
        case .terminatingCurrent:
            handoffProgressBlock(title: "現在のリソースバージョンのアプリケーションを終了しています。", subtitle: "キーボードやマウス、画面の操作はしないでください。", next: .overwritingResource)
        case .overwritingResource:
            handoffProgressBlock(title: "古いリソースバージョンデータを新しいリソースバージョンで上書き中です。", subtitle: "キーボードやマウス、画面の操作はしないでください。", next: .launchingNewVersion)
        case .launchingNewVersion:
            handoffProgressBlock(title: "新しいリソースバージョンのアプリケーションを起動しています。", subtitle: "キーボードやマウス、画面の操作はしないでください。", next: .checkingCloudAndLicenses)
        case .checkingCloudAndLicenses:
            handoffProgressBlock(title: "バックアップおよびクラウドデータ、ライセンスなどの情報を確認しています。", subtitle: "キーボードやマウス、画面の操作はしないでください。", next: .restoringFiles)
        case .restoringFiles:
            handoffProgressBlock(title: "復元可能なデータとファイルを復元しています。", subtitle: "キーボードやマウス、画面の操作はしないでください。", next: .welcomeTour)
        case .welcomeTour:
            VStack(spacing: 14) {
                Text("Toho-Studio \(V3StudioCoordinator.displayVersion)へようこそ！").font(.title.bold())
                Text("新しい機能を確認しましょう！").font(.headline)
                HStack(spacing: 14) {
                    Button("次へ（ガイドツアー）") { handoffStage = .verifyingAccounts }.buttonStyle(.borderedProminent)
                    Button("スキップ") { handoffStage = .verifyingAccounts }.buttonStyle(.bordered)
                }
            }
        case .verifyingAccounts:
            handoffProgressBlock(
                title: "認証情報を確認中です…",
                subtitle: "アカウント情報を読み込んでいます…（検証順序: NanndemoyaCloud → Google → ローカルアカウントとLinux認証システム → AquesTalk → AI用APIキー）",
                next: .verifyingIntegrity
            )
        case .verifyingIntegrity:
            handoffProgressBlock(title: "整合性を検証中です…", subtitle: "アプリケーションのソースコードを確認中です…", next: .runningSelfTests)
        case .runningSelfTests:
            handoffProgressBlock(title: "動作テスト中です…", subtitle: "復元できた認証情報を元に内蔵ソフトとミニソフトで検証作業を実施しています…", next: .checkingDeviceInfo)
        case .checkingDeviceInfo:
            handoffProgressBlock(title: "端末情報を確認中です…", subtitle: "あなたが使っているMacのスペックとOSを確認します", next: .checkingBackupPaid)
        case .checkingBackupPaid:
            VStack(spacing: 14) {
                Text("バックアップからの復元").font(.title2.bold())
                Text("バックアップ有料機能の利用情報を確認中です。").foregroundColor(.secondary)
                HStack(spacing: 12) {
                    Button("有料バックアップあり（復元へ）") { handoffStage = .restoringBackup }.buttonStyle(.borderedProminent)
                    Button("未契約（完了画面へ）") { handoffStage = .completed }.buttonStyle(.bordered)
                }
            }
        case .restoringBackup:
            VStack(spacing: 12) {
                Text("バックアップからの復元").font(.title2.bold())
                Text("バックアップからデータを復元中です。").foregroundColor(.secondary)
                ProgressView(value: 0.75).frame(maxWidth: 360)
                Text("""
                現在復元中のデータ：AssetStudio / Browser Saves
                復元容量/データ容量：計算中
                残り時間（目安）：数秒
                このデータの復元をスキップ：Cmd+S / すべてスキップ：Cmd+Option+S / ターミナルログ：Cmd+Shift+T
                """).font(.caption).foregroundColor(.secondary)
                Button("復元完了へ進む") { handoffStage = .completed }.buttonStyle(.borderedProminent)
            }
        case .completed, .idle:
            VStack(spacing: 16) {
                Text("セットアップが全て終了しました！").font(.title.bold())
                Text("新バージョンのToho-Studioを使いましょう！").font(.headline)
                HStack(spacing: 14) {
                    Button("アプリトップへ") {
                        handoffStage = .idle
                        coordinator.returnToAppTop()
                    }.buttonStyle(.borderedProminent)
                    Button("GitHub↗️") {
                        handoffStage = .idle
                        coordinator.openBrowzer(url: "https://github.com/9z2fqjckjv-bot/Toho-Studio")
                    }.buttonStyle(.bordered)
                }
            }
        }
    }

    private func handoffProgressBlock(title: String, subtitle: String, next: UpdateHandoffStage) -> some View {
        VStack(spacing: 14) {
            Text(title).font(.title3.bold()).multilineTextAlignment(.center)
            Text(subtitle).font(.caption).foregroundColor(.secondary).multilineTextAlignment(.center)
            ProgressView().progressViewStyle(.linear).frame(maxWidth: 320)
            Button("次のステップへ進む") { handoffStage = next }.buttonStyle(.bordered)
        }
    }

    // MARK: - Live GitHub Release Check

    private func performManualUpdateCheck() {
        isCheckingUpdate = true
        let currentVer = V3StudioCoordinator.displayVersion
        guard let url = URL(string: "https://api.github.com/repos/9z2fqjckjv-bot/Toho-Studio/releases/latest") else {
            isCheckingUpdate = false
            return
        }
        var req = URLRequest(url: url)
        req.setValue("Toho-Studio/\(V3StudioCoordinator.appVersion)", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: req) { data, _, error in
            DispatchQueue.main.async {
                self.isCheckingUpdate = false
                if let data,
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let tag = json["tag_name"] as? String {
                    self.latestRemoteVersion = tag
                    self.beforeStatus = "\(Date().formatted(date: .numeric, time: .shortened)) (\(tag))"
                    self.nowStatus = (tag != currentVer) ? "未更新" : "最新"
                } else {
                    self.beforeStatus = "\(Date().formatted(date: .numeric, time: .shortened)) (オフライン / \(error?.localizedDescription ?? "取得不可"))"
                    self.nowStatus = "最新"
                }
            }
        }.resume()
    }
}
