import Foundation
import SwiftUI
import AppKit
import TohoCore

// MARK: - SecurityTools v3.0.0 (MiniApps/SecurityTools.key 13 Slides + main.md lines 530-580, 980-983 準拠)

public enum SecurityToolsServiceTab: String, CaseIterable, Identifiable {
    case top = "サービス一覧"
    case nanndemoyaCloud = "NanndemoyaCloud"
    case google = "Google"
    case googleCloud = "GoogleCloud"
    case github = "GitHub"
    case iCloud = "iCloud"
    case localAccount = "ローカルアカウント"
    case linuxAuth = "Linux認証システム"
    case openCommonsReadOnly = "公開作品データベース (閲覧専用)"

    public var id: String { rawValue }
}

public struct SecurityToolsV3View: View {
    @ObservedObject private var coordinator = V3StudioCoordinator.shared
    @ObservedObject private var authBridge = NanndemoyaWebKitBridge.shared
    @ObservedObject private var linuxAuth = LinuxAuthService.shared
    @ObservedObject private var accountManager = AccountAuthManager.shared
    @ObservedObject private var commons = CommonsDatabaseService.shared

    @State private var selectedTab: SecurityToolsServiceTab = .top
    @State private var selectedNanndemoyaDomain: NanndemoyaDomain = .net
    @State private var isShowingNanndemoyaWebAuth: Bool = false
    @State private var isShowingLinuxAuthModal: Bool = false

    // Read-only Cloud Open Commons Search (NO download / NO upload per main.md & guide.md)
    @State private var commonsQuery: String = ""
    @State private var commonsKindFilter: String = ""

    public init() {}

    private var securityVirtualPath: String {
        switch selectedTab {
        case .top: return "SecurityTools/top.html"
        case .nanndemoyaCloud: return "SecurityTools/NanndemoyaCloud.html"
        case .google: return "SecurityTools/Google.html"
        case .googleCloud: return "SecurityTools/GoogleCloud.html"
        case .github: return "SecurityTools/GitHub.html"
        case .iCloud: return "SecurityTools/iCloud.html"
        case .localAccount: return "SecurityTools/LocalAccount.html"
        case .linuxAuth: return "SecurityTools/LinuxAuth.html"
        case .openCommonsReadOnly: return "SecurityTools/OpenCommons.html"
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            V3MiniAppTopBar(virtualPath: securityVirtualPath)

            HStack(spacing: 0) {
                VStack(spacing: 7) {
                    ForEach(SecurityToolsServiceTab.allCases) { tab in
                        V3KeynoteSidebarButton(tab.rawValue, isSelected: selectedTab == tab, height: 36, font: .caption.bold()) {
                            selectedTab = tab
                        }
                    }
                    Spacer()
                }
                .padding(10)
                .frame(width: 215)
                .background(V3KeynoteTheme.sidebarBg)
                .colorScheme(.light)

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        detailView
                    }
                    .padding(26)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(V3KeynoteTheme.skyBlue)
                .colorScheme(.light)
            }
        }
        .sheet(isPresented: $isShowingNanndemoyaWebAuth) {
            VStack(spacing: 0) {
                HStack {
                    Text("NanndemoyaCloud WebKit認証 (\(selectedNanndemoyaDomain.rawValue))").font(.headline)
                    Spacer()
                    Button("閉じる") { isShowingNanndemoyaWebAuth = false }.buttonStyle(.borderedProminent)
                }.padding(10)
                Divider()
                NanndemoyaAuthWebView(url: selectedNanndemoyaDomain.gasAuthScriptURL)
            }
            .frame(minWidth: 860, minHeight: 620)
        }
        .sheet(isPresented: $isShowingLinuxAuthModal) {
            V3LinuxAuthModalView(
                purposeTitle: "SecurityTools — Linux認証システム管理",
                onDismiss: { isShowingLinuxAuthModal = false },
                onAuthenticated: {
                    isShowingLinuxAuthModal = false
                    coordinator.showToast("Linux認証システムにログインしました")
                }
            )
        }
    }

    @ViewBuilder
    private var detailView: some View {
        switch selectedTab {
        case .top:
            Text("SecurityToolsミニソフトへようこそ — 設定したいサービスを選択してください。")
                .font(.title2.bold())
                .foregroundColor(.black)

            Text("クラウドサービス (5種)")
                .font(.headline)
                .foregroundColor(.black)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                ForEach([SecurityToolsServiceTab.nanndemoyaCloud, .google, .googleCloud, .github, .iCloud]) { t in
                    Button(action: { selectedTab = t }) {
                        HStack {
                            Image(systemName: "lock.shield.fill")
                                .foregroundColor(V3KeynoteTheme.primaryBlue)
                            Text(t.rawValue).font(.headline).foregroundColor(.black)
                            Spacer()
                            Image(systemName: "chevron.right").foregroundColor(.gray)
                        }
                        .padding(14).background(Color.white.opacity(0.9)).cornerRadius(10)
                    }.buttonStyle(.plain)
                }
            }

            Text("ローカル認証・公開作品データベース")
                .font(.headline)
                .foregroundColor(.black)
                .padding(.top, 4)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                ForEach([SecurityToolsServiceTab.localAccount, .linuxAuth, .openCommonsReadOnly]) { t in
                    Button(action: { selectedTab = t }) {
                        HStack {
                            Image(systemName: t == .openCommonsReadOnly ? "magnifyingglass.circle.fill" : "person.badge.key.fill")
                                .foregroundColor(V3KeynoteTheme.primaryBlue)
                            Text(t.rawValue).font(.headline).foregroundColor(.black)
                            Spacer()
                            Image(systemName: "chevron.right").foregroundColor(.gray)
                        }
                        .padding(14).background(Color.white.opacity(0.9)).cornerRadius(10)
                    }.buttonStyle(.plain)
                }
            }

            GroupBox("クラウド機能比較表") {
                VStack(alignment: .leading, spacing: 6) {
                    Text("・NanndemoyaCloud: 有料機能・TohoAIStudio定額・独自ストレージ・全機能対応 (組織限定 @nanndemoya.*)")
                    Text("・Googleアカウント: Googleドライブ(15GB)・GoogleAuthPlatform OAuth2対応 (有料機能非対応)")
                    Text("・ローカルアカウント: ローカル完結・Linux認証プログラム併用で2FA/復旧対応")
                    Text("・iCloud / GitHub / GoogleCloud: 外部ストレージ・開発者連携")
                }.font(.caption).foregroundColor(.black).padding(6)
            }

        case .nanndemoyaCloud:
            Text("NanndemoyaCloud 認証・アカウント管理").font(.title2.bold())
            Picker("許可ドメインを選択", selection: $selectedNanndemoyaDomain) {
                ForEach(NanndemoyaDomain.allCases) { Text($0.tierLabel).tag($0) }
            }
            GroupBox("現在の認証状態") {
                VStack(alignment: .leading, spacing: 6) {
                    LabeledContent("ステータス", value: authBridge.lastBridgeStatus)
                    LabeledContent("UserID / Email", value: authBridge.receivedProfile?.email ?? "未認証")
                    Text("※ 組織内限定公開: @nanndemoya.online / .net / .site / .jp / .org のアカウントのみ認証可能です。")
                        .font(.caption2).foregroundColor(.secondary)
                    HStack(spacing: 10) {
                        Button("WebKit認証 (accountHandler) を起動") { isShowingNanndemoyaWebAuth = true }.buttonStyle(.borderedProminent)
                        Button("パスワード編集 (Browzer↗️)") { coordinator.openBrowzer(url: selectedNanndemoyaDomain.cloudPortalURL.absoluteString) }.buttonStyle(.bordered)
                        Button("パスキー編集 (Browzer↗️)") { coordinator.openBrowzer(url: selectedNanndemoyaDomain.cloudTohoStudioURL.absoluteString) }.buttonStyle(.bordered)
                    }
                }.padding(6)
            }

        case .google, .googleCloud, .github, .iCloud:
            let linkedInfo: String = {
                if selectedTab == .google || selectedTab == .googleCloud {
                    return accountManager.connections[.googlePersonal] != nil ? "連携済み" : "未連携"
                }
                if selectedTab == .iCloud {
                    return accountManager.connections[.iCloud] != nil ? "連携済み" : "未連携"
                }
                return "未連携"
            }()
            Text("\(selectedTab.rawValue) 連携設定").font(.title2.bold())
            GroupBox("認証ステータス (UserID / Password / Passkey / Info)") {
                VStack(alignment: .leading, spacing: 8) {
                    LabeledContent("現在の連携状態", value: linkedInfo)
                    Text("アカウント認証・パスワード・パスキー・基本情報の管理はアプリ内ブラウザ (Browzer) 経由で安全に実行されます。").font(.caption)
                    HStack {
                        Button("OAuth / アカウント認証を開始") {
                            let url: String = {
                                switch selectedTab {
                                case .google: return "https://myaccount.google.com/"
                                case .googleCloud: return "https://console.cloud.google.com/"
                                case .github: return "https://github.com/settings/profile"
                                default: return "https://www.icloud.com/"
                                }
                            }()
                            coordinator.openBrowzer(url: url)
                        }.buttonStyle(.borderedProminent)
                    }
                }.padding(6)
            }

        case .localAccount:
            Text("ローカルアカウント設定 (Name / BirthDate / PhoneNumber / Identity / Security)").font(.title2.bold())
            Form {
                Section("基本情報 (Check & Edit)") {
                    TextField("Name / UserID", text: $linuxAuth.account.userID)
                    TextField("氏名", text: $linuxAuth.account.fullName)
                    TextField("生年月日 (yyyy/mm/dd)", text: $linuxAuth.account.birthDate)
                    TextField("電話番号", text: $linuxAuth.account.phoneNumber)
                    TextField("メールアドレス", text: $linuxAuth.account.email)
                    LabeledContent("本人確認 (Identity-Verification)", value: linuxAuth.account.isIdentityVerified ? "確認済み" : "未確認")
                }
                Section("Security (Password / Phone / Mail / Question / LocalPasskey)") {
                    Toggle("起動時にローカルアカウントパスワードを毎回要求", isOn: $linuxAuth.account.requirePasswordOnAppLaunch)
                    TextField("秘密の質問 (Question)", text: $linuxAuth.account.secretQuestion)
                    Toggle("ローカルパスキー (USB等外部機器)", isOn: $linuxAuth.account.hasLocalPasskey)
                }
            }.formStyle(.grouped)
            Button("ローカルアカウント設定を保存") {
                linuxAuth.saveAccount()
                coordinator.showToast("ローカルアカウント情報を保存しました")
            }.buttonStyle(.borderedProminent)

        case .linuxAuth:
            Text("Linux認証システム (Local_Security_Linux)").font(.title2.bold())
            GroupBox("接続・アカウント状態") {
                VStack(alignment: .leading, spacing: 8) {
                    LabeledContent("UserID", value: linuxAuth.account.userID)
                    LabeledContent("ログイン状態", value: linuxAuth.isAuthenticatedSession ? "認証済み" : "未認証")
                    LabeledContent("予備認証方式", value: linuxAuth.account.backupAuthMethod)
                    HStack {
                        Button("Linux認証プログラムを起動") { isShowingLinuxAuthModal = true }.buttonStyle(.borderedProminent)
                        Button("利用方法ガイド") {
                            coordinator.openDocument(relativePath: "Helps/Guide/Accounts/LocalAccounts/Linux認証プログラムの利用方法.md", title: "Linux認証プログラムの利用方法")
                        }.buttonStyle(.bordered)
                    }
                }.padding(6)
            }

        case .openCommonsReadOnly:
            // STRICTLY READ-ONLY Cloud Open Commons Search (NO Download / NO Upload buttons!)
            Text("公開作品データベース（オープンコモンズ検索・クラウド完結・閲覧専用）").font(.title2.bold())
            Text("main.md / guide.md 準拠：この画面は検索・5軸ライセンス条件・親子引用ツリーの閲覧専用です。ダウンロード・アップロード機能は一切搭載していません（入手や出品はストアから行ってください）。")
                .font(.caption.bold()).foregroundColor(Color(red: 0.65, green: 0.25, blue: 0.0))

            HStack {
                TextField("作品名・タグ・コモンズID (ts0000001) でクラウド全文検索…", text: $commonsQuery)
                    .textFieldStyle(.roundedBorder)
                Button("クラウド検索") {
                    commons.searchCloudReadOnly(query: commonsQuery, assetKind: commonsKindFilter.isEmpty ? "all" : commonsKindFilter)
                }.buttonStyle(.borderedProminent)
            }
            Text("ステータス: \(commons.cloudSearchStatusMessage) (承認済総数: \(commons.cloudTotalApprovedCount)件)")
                .font(.caption).foregroundColor(.secondary)

            ForEach(commons.cloudSearchResults) { item in
                GroupBox("\(item.ts_id) — \(item.title)") {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("制作者: \(item.creator_name) | 種別: \(item.kindDisplayLabel)").font(.caption.bold())
                        Text(item.description).font(.caption).foregroundColor(.secondary)
                        Text("5軸ライセンス: 範囲=\(item.license.scopeDisplayLabel) / 引用=\(item.license.citationDisplayLabel) / 表記=\(item.license.credit_rule) / 個人収益=\(item.license.monetization_personal) / 法人収益=\(item.license.monetization_corp)")
                            .font(.caption2).foregroundColor(.blue)
                        if !item.parent_ts_ids.isEmpty {
                            Text("親引用ID: \(item.parent_ts_ids.joined(separator: ", ")) | 子引用数: \(item.children_count)")
                                .font(.caption2).foregroundColor(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(4)
                }
            }
        }
    }
}
