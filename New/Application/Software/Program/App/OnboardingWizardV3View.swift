import Foundation
import SwiftUI
import AppKit
import TohoCore

// MARK: - Toho-Studio v3.0.0 First-Install & Onboarding Wizard (main.key Slides 1-103 準拠)

public enum V3OnboardingPhase: Int, CaseIterable {
    case certification = 0
    case accountChoice = 1
    case nanndemoyaDomainAuth = 2
    case localAccountSetup = 3
    case featureTour = 4
    case aquesTalkSetup = 5
    case policyConsent = 6
    case finalVerification = 7
}

public struct OnboardingWizardV3View: View {
    @ObservedObject private var coordinator = V3StudioCoordinator.shared
    @ObservedObject private var authBridge = NanndemoyaWebKitBridge.shared
    @ObservedObject private var linuxAuth = LinuxAuthService.shared
    @ObservedObject private var licenseManager = AquesTalkLicenseManager.shared

    @State private var phase: V3OnboardingPhase = .certification
    @State private var selectedDomain: NanndemoyaDomain = .net
    @State private var isShowingAuthWebView: Bool = false
    @State private var authWebViewURL: URL = NanndemoyaDomain.net.gasAuthPrimaryURL
    @State private var authWebViewTitle: String = "NanndemoyaCloud 認証"
    @State private var agreedToDeviceCheckV3: Bool = false

    // Local Account & Backup Auth (Slides 16-42)
    @State private var localLastName: String = ""
    @State private var localFirstName: String = ""
    @State private var localName: String = ""
    @State private var localCompanyName: String = ""
    @State private var localCompanyRole: String = ""
    @State private var localPostalCode: String = ""
    @State private var localEmail: String = ""
    @State private var localPhone: String = ""
    @State private var localBirth: String = ""
    @State private var emailCodeInput: String = ""
    @State private var smsCodeInput: String = ""
    @State private var backupAuthChoice: String = "スキップ"
    @State private var localSignupSubstep: Int = 0 // 0=form, 1=submitted/verify
    @State private var isShowingLinuxAuthSheet: Bool = false

    // Feature Tour Index (Slides 45-72)
    @State private var tourIndex: Int = 0
    private let tourSlides: [(title: String, subtitle: String, body: String, icon: String)] = [
        ("ムービーメーカー", "横長(16:9)・縦長(9:16)・正方形(1:1) 対応", "タイムライン編集、倍速/逆再生、内蔵＆外部カメラ新規撮影、拡張子プラン書き出し、任意広告＆独自機能レイアウトを完備。", "film.stack"),
        ("キャラクターメーカー", "PSDTool準拠・立ち絵改変・背景・テロップ", "PSDパーツ切り出し、ゼロからペイント、フォルダ一括PSD化、Pixel/透明度編集、スライドへの直接エクスポートに対応。", "person.crop.artframe"),
        ("サウンドメーカー", "AquesTalk1/2/10・AI楽譜・内蔵楽器収録", "キャラクターテンプレート管理、辞書学習、時間式/単語式SE、BGM自動挿入、AI楽譜生成、内蔵ピアノ/ギター/琴/三線/三味線収録。", "waveform.circle.fill"),
        ("ゲームメーカー", "Google Blockly＆スライド統合ゲーム制作", "横長4テンプレート＆縦長4×4タブ、Web/Swift/Pythonコードモード、Unity/Unreal/Godot書き出し、Steam/Epic/Roblox公開。", "gamecontroller.fill"),
        ("スライド＆シナリオメーカー", ".key / .gslides / .pptx / .md / .csv 認識", "11種類のレイアウト、キャラクターDB照合、アニメーション＆トランジション抽出、全内蔵ソフトへの一括同期。", "doc.richtext.fill"),
        ("素材スタジオ＆10種のミニソフト", "全編集ファイル・素材・ストア・AIを一元管理", "TohoAIStudio・ストア・CloudAlignment・Storage&PerformanceSaver・Language&Area・AquesTalk・SecurityTools・Browzer・PolicyChecker・Rreseter。", "folder.badge.gearshape")
    ]

    // AquesTalk Initial Setup (Slides 74-83) — Per-library draft dictionary
    private struct AQKeyDraft {
        var usageID: String = ""
        var usageKey: String = ""
        var devID: String = ""
        var devKey: String = ""
        var piKey: String = ""
        var esp32Key: String = ""
    }
    @State private var aqTarget: AquesTalkTargetLibrary = .aquesTalk1
    @State private var aqDrafts: [AquesTalkTargetLibrary: AQKeyDraft] = [:]
    @State private var aqStorageTarget: String = "クラウドにキーを保存して続行"

    // Policy & Consent (Slides 84-100)
    @State private var policyTab: String = "利用規約"
    @State private var termsPage: Int = 1
    @State private var privacyPage: Int = 1

    private let termsPages: [String] = [
        "第1頁（規約名称）: 本規約は、「TohoStudio」の利用に関する規約と定めます。",
        "第2頁（定義）: 本アプリ＝TohoStudio / 「何でも屋」＝https://www.nanndemoya.net/top / 東方＝東方Project。",
        "第3頁（内蔵ソフト6種）: ムービーメーカー、キャラクターメーカー、サウンドメーカー、ゲームメーカー、スライド＆シナリオメーカー、素材スタジオ。",
        "第4頁（ミニソフト10種）: TohoAIStudio、ストア、CloudAlignment、Storage&PerformanceSaver、Language&Area、SecurityTools、Browzer、PolicyChecker、Rreseter、AquesTalk。",
        "第5頁（アカウントと認証）: NanndemoyaCloud・Google・ローカルアカウント（20文字認証コードおよびLinux認証）を適切に管理してください。",
        "第6頁（有料機能・課金）: Toho-Studio内の有料機能決済はベースパックのみ対応します。",
        "第7頁（禁止事項）: プログラム改ざん、無断再配布、東方Project二次創作ガイドライン違反行為を禁止します。",
        "第8頁（知的財産権）: 制作物の権利は制作者に帰属しますが、各素材・AquesTalkライセンス規約を遵守してください。",
        "第9頁（免責事項）: 不可抗力・外部サービス障害によるデータ損失について開発者は責任を負いかねます。",
        "第10頁（施行日・窓口）: 作成日2026年10月11日。問い合わせ窓口: japan.saitama.nanndemoya@gmail.com / 070-9075-8210。"
    ]

    private let privacyPages: [String] = [
        "第1頁（方針名称）: 本方針は、「TohoStudio」における個人情報の取り扱い方針を定めます。",
        "第2頁（取得する情報）: インストール状況、仮想Macデバイス情報、認証アカウント情報、有料機能利用状況、送信ログ。",
        "第3頁（取得しない情報）: パスワード原文、ローカルパスキー、編集ファイル、非公開ローカル素材、Appleアカウント情報。",
        "第4頁（利用目的）: アプリ改善、仮想Linux保守、ストアポリシーチェック、不正防止・セキュリティ監査。",
        "第5頁（第三者提供・保管）: 法令に基づく場合を除き同意なく提供しません。最大10年間適切に保管します。",
        "第6頁（開示・削除窓口）: 本人からの開示・訂正・削除請求に速やかに対応します。窓口: japan.saitama.nanndemoya@gmail.com。"
    ]

    public init() {}

    public var body: some View {
        ZStack {
            V3KeynoteTheme.skyBlue.ignoresSafeArea()

            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    AppLogoView(size: 28, cornerRadius: 6)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Toho-Studio \(V3StudioCoordinator.displayVersion) 初回セットアップ").font(.headline).foregroundColor(.black)
                        Text("ステップ \(phase.rawValue + 1) / \(V3OnboardingPhase.allCases.count)").font(.caption).foregroundColor(.black.opacity(0.65))
                    }
                    Spacer()
                    ProgressView(value: Double(phase.rawValue + 1), total: Double(V3OnboardingPhase.allCases.count))
                        .frame(width: 180)
                        .tint(V3KeynoteTheme.primaryBlue)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(V3KeynoteTheme.miniAppTopBarGray)

                Divider()

                ScrollView {
                    VStack(alignment: .center, spacing: 20) {
                        phaseView
                    }
                    .padding(32)
                    .frame(maxWidth: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 820, minHeight: 600)
        .sheet(isPresented: $isShowingAuthWebView) {
            VStack(spacing: 0) {
                HStack {
                    Text(authWebViewTitle).font(.headline)
                    Spacer()
                    Button("キャンセル") {
                        isShowingAuthWebView = false
                    }.buttonStyle(.bordered)
                    Button("認証完了として閉じる") {
                        guard let received = authBridge.receivedProfile, !received.email.isEmpty else {
                            coordinator.showToast("認証が完了していません。画面内でログインを完了してください。")
                            return
                        }
                        if received.accountType == "NanndemoyaCloud" && !NanndemoyaDomain.isAllowedEmail(received.email) {
                            coordinator.showToast("許可された @nanndemoya.* ドメインのアカウントでログインしてください")
                            return
                        }
                        isShowingAuthWebView = false
                        phase = .featureTour
                    }.buttonStyle(.borderedProminent)
                }.padding(10)
                Divider()
                NanndemoyaAuthWebView(url: authWebViewURL)
            }.frame(minWidth: 840, minHeight: 600)
        }
        .sheet(isPresented: $isShowingLinuxAuthSheet) {
            V3LinuxAuthModalView(
                purposeTitle: "初回セットアップ — 予備認証 (Linux認証プログラム)",
                onDismiss: { isShowingLinuxAuthSheet = false },
                onAuthenticated: {
                    isShowingLinuxAuthSheet = false
                    phase = .featureTour
                }
            )
        }
    }

    @ViewBuilder
    private var phaseView: some View {
        switch phase {
        case .certification:
            VStack(alignment: .leading, spacing: 14) {
                Text("リソースの認定状態確認 (Step 10)").font(.title.bold())
                GroupBox("正規配布リソース検証結果") {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("配布元URL確認済み: \(coordinator.resourceCertificationURL)", systemImage: "checkmark.seal.fill").foregroundColor(.green)
                        Text("プログラム改ざん防止ダミーガード: バックグラウンド有効（警告画面なし・自動復元）").font(.caption)
                        Text("プライバシー保護: 仮想Mac環境以外のデバイス情報は取得しません。").font(.caption).foregroundColor(.secondary)
                    }.padding(6)
                }
                HStack {
                    Spacer()
                    Button("アカウント認証へ進む") { phase = .accountChoice }.buttonStyle(.borderedProminent)
                }
            }

        case .accountChoice:
            VStack(spacing: 22) {
                Text("TohoStudioへようこそ")
                    .font(.system(size: 40, weight: .bold))
                    .foregroundColor(.black)
                Text("まず手始めに、以下のいずれかをお選びください。")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundColor(.black.opacity(0.88))

                VStack(spacing: 16) {
                    V3KeynoteButton("NanndemoyaCloud", color: V3KeynoteTheme.primaryBlue, width: 280, height: 50, font: .title3.bold()) {
                        phase = .nanndemoyaDomainAuth
                    }
                    V3KeynoteButton("Googleアカウント", color: V3KeynoteTheme.primaryBlue, width: 280, height: 50, font: .title3.bold()) {
                        authWebViewTitle = "Google アカウント認証 (GoogleAuthPlatform)"
                        authWebViewURL = URL(string: "https://accounts.google.com/o/oauth2/v2/auth") ?? selectedDomain.gasAuthPrimaryURL
                        isShowingAuthWebView = true
                    }
                    V3KeynoteButton("ローカルアカウント", color: V3KeynoteTheme.primaryBlue, width: 280, height: 50, font: .title3.bold()) {
                        phase = .localAccountSetup
                    }
                }
                .padding(.top, 10)

                Button("困った時は…") {
                    coordinator.openDocument(relativePath: "Helps/Guide/SetUp/account/アカウント.md", title: "アカウントについて")
                }
                .buttonStyle(.plain)
                .foregroundColor(.black)
                .underline()
                .font(.callout.bold())
                .padding(.top, 4)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)

        case .nanndemoyaDomainAuth:
            VStack(alignment: .leading, spacing: 16) {
                Text("お使いのアカウントのドメインをお選びください。").font(.title2.bold())
                Picker("許可ドメイン (組織内限定公開 @nanndemoya.*)", selection: $selectedDomain) {
                    ForEach(NanndemoyaDomain.allCases) { Text($0.tierLabel).tag($0) }
                }.pickerStyle(.radioGroup)
                HStack(spacing: 12) {
                    Button("戻る") { phase = .accountChoice }.buttonStyle(.bordered)
                    Button("NanndemoyaCloud 認証画面を開く (accountHandler)") {
                        authWebViewTitle = "NanndemoyaCloud 認証 (\(selectedDomain.rawValue))"
                        authWebViewURL = selectedDomain.gasAuthPrimaryURL
                        isShowingAuthWebView = true
                    }.buttonStyle(.borderedProminent)
                    Button("独自ドメイン (GoogleAuthPlatform)") {
                        authWebViewTitle = "独自ドメイン認証 (GoogleAuthPlatform)"
                        authWebViewURL = URL(string: "https://accounts.google.com/o/oauth2/v2/auth") ?? selectedDomain.gasAuthPrimaryURL
                        isShowingAuthWebView = true
                    }.buttonStyle(.bordered)
                }
            }

        case .localAccountSetup:
            VStack(alignment: .leading, spacing: 14) {
                Text("ローカルアカウント作成＆予備認証設定").font(.title2.bold())
                if localSignupSubstep == 0 {
                    Form {
                        HStack {
                            TextField("苗字", text: $localLastName)
                            TextField("名前", text: $localFirstName)
                        }
                        TextField("氏名 (表示名)", text: $localName)
                        TextField("会社名 (任意)", text: $localCompanyName)
                        TextField("役職 (任意)", text: $localCompanyRole)
                        TextField("郵便番号 (任意)", text: $localPostalCode)
                        TextField("メールアドレス", text: $localEmail)
                        TextField("生年月日 (yyyy/mm/dd)", text: $localBirth)
                        TextField("電話番号", text: $localPhone)
                        TextField("メール認証コード (20文字の英数字)", text: $emailCodeInput)
                        Picker("予備の認証方法", selection: $backupAuthChoice) {
                            Text("通話認証 (07090758210 に発信)").tag("通話認証")
                            Text("SMS認証").tag("SMS認証")
                            Text("Linux認証 (Local_Security_Linux)").tag("Linux認証")
                            Text("スキップ").tag("スキップ")
                        }
                    }.formStyle(.grouped)
                    HStack {
                        Button("戻る") { phase = .accountChoice }.buttonStyle(.bordered)
                        Button("作成所要時間ガイド") {
                            coordinator.openDocument(relativePath: "Helps/Guide/SetUp/account/ローカルアカウントの作成完了までの所要時間.md", title: "ローカルアカウントの作成完了までの所要時間")
                        }.buttonStyle(.link)
                        Spacer()
                        Button("登録して申込完了へ") {
                            let combined = [localLastName, localFirstName].filter { !$0.isEmpty }.joined(separator: " ")
                            linuxAuth.account.fullName = localName.isEmpty ? combined : localName
                            linuxAuth.account.companyName = localCompanyName
                            linuxAuth.account.companyRole = localCompanyRole
                            linuxAuth.account.postalCode = localPostalCode
                            linuxAuth.account.email = localEmail
                            linuxAuth.account.birthDate = localBirth
                            linuxAuth.account.phoneNumber = localPhone
                            linuxAuth.account.backupAuthMethod = backupAuthChoice
                            linuxAuth.saveAccount()
                            localSignupSubstep = 1
                        }.buttonStyle(.borderedProminent)
                    }
                } else {
                    GroupBox("アカウント作成申込が完了しました！") {
                        VStack(alignment: .leading, spacing: 10) {
                            Label("選択された予備認証: \(backupAuthChoice)", systemImage: "checkmark.circle.fill").foregroundColor(.green)
                            if backupAuthChoice == "通話認証" {
                                Text("通話認証: 07090758210 へ発信し、音声ガイダンスに従って認証を完了してください。").font(.callout)
                            } else if backupAuthChoice == "SMS認証" {
                                TextField("SMS認証コード (20文字の英数字) を入力", text: $smsCodeInput).textFieldStyle(.roundedBorder)
                            } else if backupAuthChoice == "Linux認証" {
                                Text("Linux認証プログラム (Local_Security_Linux) を起動してパスワード・パスキー・秘密の質問を設定します。").font(.callout)
                            } else {
                                Text("予備認証をスキップして次へ進めます。").font(.callout).foregroundColor(.secondary)
                            }
                        }.padding(8)
                    }
                    HStack {
                        Button("入力画面に戻る") { localSignupSubstep = 0 }.buttonStyle(.bordered)
                        Button("アプリを終了") { NSApplication.shared.terminate(nil) }.buttonStyle(.bordered)
                        Spacer()
                        Button("認証を完了して次へ") {
                            let isAlnum20: (String) -> Bool = { s in
                                let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
                                return t.count == 20 && t.unicodeScalars.allSatisfy { CharacterSet.alphanumerics.contains($0) }
                            }
                            if !isAlnum20(emailCodeInput) {
                                coordinator.showToast("メール認証コードは20文字の英数字で入力してください")
                                return
                            }
                            if backupAuthChoice == "SMS認証" && !isAlnum20(smsCodeInput) {
                                coordinator.showToast("SMS認証コードは20文字の英数字で入力してください")
                                return
                            }
                            if backupAuthChoice == "Linux認証" {
                                isShowingLinuxAuthSheet = true
                            } else {
                                phase = .featureTour
                            }
                        }.buttonStyle(.borderedProminent)
                    }
                }
            }

        case .featureTour:
            let item = tourSlides[tourIndex]
            VStack(spacing: 18) {
                Text("TohoStudio \(V3StudioCoordinator.displayVersion) の機能をご紹介します… (\(tourIndex + 1) / \(tourSlides.count))").font(.headline).foregroundColor(.secondary)
                Image(systemName: item.icon).font(.system(size: 62)).foregroundColor(.accentColor)
                Text(item.title).font(.largeTitle.bold())
                Text(item.subtitle).font(.title3).foregroundColor(.blue)
                Text(item.body).font(.body).multilineTextAlignment(.center).frame(maxWidth: 580)
                HStack(spacing: 14) {
                    Button("アプリケーションの機能案内をスキップ") { phase = .aquesTalkSetup }.buttonStyle(.bordered)
                    if tourIndex < tourSlides.count - 1 {
                        Button("次へ (Enterキー)") { tourIndex += 1 }.buttonStyle(.borderedProminent).keyboardShortcut(.return, modifiers: [])
                    } else {
                        Button("AquesTalk初回設定へ") { phase = .aquesTalkSetup }.buttonStyle(.borderedProminent)
                        Button("AquesTalkをスキップしてポリシー同意へ") {
                            phase = .policyConsent
                        }.buttonStyle(.bordered)
                        Button("取扱説明書を開く") {
                            coordinator.openDocument(relativePath: nil, title: "Toho-Studio \(V3StudioCoordinator.displayVersion) 取扱説明書")
                        }.buttonStyle(.link)
                    }
                }
            }
            .frame(maxWidth: .infinity)

        case .aquesTalkSetup:
            let usageIDBinding = Binding<String>(
                get: { aqDrafts[aqTarget]?.usageID ?? "" },
                set: { var d = aqDrafts[aqTarget] ?? AQKeyDraft(); d.usageID = $0; aqDrafts[aqTarget] = d }
            )
            let usageKeyBinding = Binding<String>(
                get: { aqDrafts[aqTarget]?.usageKey ?? "" },
                set: { var d = aqDrafts[aqTarget] ?? AQKeyDraft(); d.usageKey = $0; aqDrafts[aqTarget] = d }
            )
            let devIDBinding = Binding<String>(
                get: { aqDrafts[aqTarget]?.devID ?? "" },
                set: { var d = aqDrafts[aqTarget] ?? AQKeyDraft(); d.devID = $0; aqDrafts[aqTarget] = d }
            )
            let devKeyBinding = Binding<String>(
                get: { aqDrafts[aqTarget]?.devKey ?? "" },
                set: { var d = aqDrafts[aqTarget] ?? AQKeyDraft(); d.devKey = $0; aqDrafts[aqTarget] = d }
            )
            let piKeyBinding = Binding<String>(
                get: { aqDrafts[aqTarget]?.piKey ?? "" },
                set: { var d = aqDrafts[aqTarget] ?? AQKeyDraft(); d.piKey = $0; aqDrafts[aqTarget] = d }
            )
            let esp32KeyBinding = Binding<String>(
                get: { aqDrafts[aqTarget]?.esp32Key ?? "" },
                set: { var d = aqDrafts[aqTarget] ?? AQKeyDraft(); d.esp32Key = $0; aqDrafts[aqTarget] = d }
            )
            let currentDraft = aqDrafts[aqTarget] ?? AQKeyDraft()

            VStack(alignment: .leading, spacing: 14) {
                Text("AquesTalkの初回設定").font(.title2.bold()).foregroundColor(.black)
                Picker("対象ライブラリ", selection: $aqTarget) {
                    ForEach(AquesTalkTargetLibrary.voiceLibraries) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented)
                Form {
                    TextField(aqTarget == .commercialUse ? "商用向け使用ライセンスIDを入力" : "使用ライセンスIDを入力", text: usageIDBinding)
                    TextField("使用ライセンスキーを入力", text: usageKeyBinding)
                    TextField("開発ライセンスIDを入力", text: devIDBinding)
                    TextField("開発ライセンスキーを入力", text: devKeyBinding)
                    if aqTarget == .aquesTalkPi {
                        TextField("AquesTalkPi ライセンスID/キーを入力", text: piKeyBinding)
                    } else if aqTarget == .aquesTalkESP32 {
                        TextField("AquesTalkESP32 ライセンスID/キーを入力", text: esp32KeyBinding)
                    }
                    Picker("キー保存先の指定", selection: $aqStorageTarget) {
                        ForEach(["クラウドにキーを保存して続行", "仮想Linuxにキーを保存して続行", "素材スタジオにキーを保存して続行", "キャッシュのみに保存して続行"], id: \.self) { Text($0) }
                    }
                }.formStyle(.grouped)

                GroupBox("リアルタイム認証ステータス確認") {
                    VStack(alignment: .leading, spacing: 4) {
                        let usageStatus = currentDraft.usageKey.isEmpty ? "キーなし" : (currentDraft.usageID.isEmpty ? "△ ID未入力" : "○ 認証可能")
                        let devStatus = currentDraft.devKey.isEmpty ? "キーなし" : (currentDraft.devID.isEmpty ? "△ ID未入力" : "○ 認証可能")
                        HStack {
                            Text("使用ライセンス (\(aqTarget.rawValue)):").font(.caption)
                            Spacer()
                            Text(usageStatus).font(.caption.bold()).foregroundColor(usageStatus.hasPrefix("○") ? Color(red: 0.0, green: 0.45, blue: 0.12) : Color(red: 0.65, green: 0.25, blue: 0.0))
                        }
                        HStack {
                            Text("開発ライセンス (\(aqTarget.rawValue)):").font(.caption)
                            Spacer()
                            Text(devStatus).font(.caption.bold()).foregroundColor(devStatus.hasPrefix("○") ? Color(red: 0.0, green: 0.45, blue: 0.12) : Color(red: 0.65, green: 0.25, blue: 0.0))
                        }
                    }.padding(4)
                }

                HStack {
                    Button("前に戻る") { phase = .featureTour }.buttonStyle(.bordered)
                    Button("ライセンスキーの詳細") {
                        coordinator.openDocument(relativePath: "Helps/記事/AquesTalk/AquesTalkのライセンスキーの種類と詳細.md", title: "AquesTalkのライセンスキーの種類と詳細")
                    }.buttonStyle(.link)
                    Button("ライセンスキーの購入↗️") {
                        coordinator.openBrowzer(url: "https://www.nanndemoya.net/cloud/cloudshop/aquestalk/")
                    }.buttonStyle(.link)
                    Spacer()
                    Button("スキップして続行") { phase = .policyConsent }.buttonStyle(.bordered)
                    Button("認証・保存して続行") {
                        for (lib, draft) in aqDrafts {
                            if !draft.usageKey.isEmpty { licenseManager.setRegularKey(draft.usageKey, for: lib) }
                            if !draft.devKey.isEmpty { licenseManager.setDevKey(draft.devKey, for: lib) }
                            if !draft.piKey.isEmpty { licenseManager.setRegularKey(draft.piKey, for: .aquesTalkPi) }
                            if !draft.esp32Key.isEmpty { licenseManager.setRegularKey(draft.esp32Key, for: .aquesTalkESP32) }
                        }
                        UserDefaults.standard.set(aqStorageTarget, forKey: "TohoStudio_V3_AquesTalkKeyStorageTarget")
                        phase = .policyConsent
                    }.buttonStyle(.borderedProminent)
                }
            }

        case .policyConsent:
            VStack(spacing: 18) {
                Text("TohoStudioを使うための準備が出来ました！")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundColor(.black)
                    .multilineTextAlignment(.center)
                Text("利用規約・プライバシーポリシーおよび端末確認へ同意してください。")
                    .font(.headline)
                    .foregroundColor(.black)

                Picker("表示ドキュメント", selection: $policyTab) {
                    Text("利用規約 (\(termsPage)/10)").tag("利用規約")
                    Text("プライバシーポリシー (\(privacyPage)/6)").tag("プライバシーポリシー")
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 420)

                VStack(alignment: .leading, spacing: 8) {
                    if policyTab == "利用規約" {
                        Text(termsPages[max(0, min(termsPages.count - 1, termsPage - 1))])
                            .foregroundColor(.black)
                        HStack {
                            Button("前のページ") { termsPage = max(1, termsPage - 1) }.disabled(termsPage <= 1)
                            Button("次のページ") { termsPage = min(10, termsPage + 1) }.disabled(termsPage >= 10)
                            Spacer()
                            Button("ドキュメントを開く") {
                                coordinator.openDocument(relativePath: "Helps/ポリシー/TohoStudio利用規約.md", title: "TohoStudio利用規約")
                            }
                            Button("利用規約の閲覧をスキップ（同意は下部チェック必須）") {
                                policyTab = "プライバシーポリシー"
                            }
                        }.buttonStyle(.bordered).controlSize(.small)
                    } else {
                        Text(privacyPages[max(0, min(privacyPages.count - 1, privacyPage - 1))])
                            .foregroundColor(.black)
                        HStack {
                            Button("前のページ") { privacyPage = max(1, privacyPage - 1) }.disabled(privacyPage <= 1)
                            Button("次のページ") { privacyPage = min(6, privacyPage + 1) }.disabled(privacyPage >= 6)
                            Spacer()
                            Button("ドキュメントを開く") {
                                coordinator.openDocument(relativePath: "Helps/ポリシー/TohoStudioプライバシーポリシー.md", title: "TohoStudioプライバシーポリシー")
                            }
                            Button("プライバシーポリシーの閲覧をスキップ（同意は下部チェック必須）") {
                                coordinator.showToast("下部チェックボックスで各規約への同意を確認してください")
                            }
                        }.buttonStyle(.bordered).controlSize(.small)
                    }
                }
                .padding(14)
                .background(Color.white.opacity(0.82))
                .cornerRadius(8)
                .frame(maxWidth: 660)

                // Keynote Slide 115 exact pink consent checkboxes + device check consent (guide.md L642)
                VStack(spacing: 14) {
                    HStack {
                        Text("「TohoStudio」利用規約")
                            .font(.headline)
                            .foregroundColor(.black)
                        Spacer()
                        Button(action: { coordinator.agreedToTermsV3.toggle() }) {
                            ZStack {
                                Rectangle()
                                    .fill(V3KeynoteTheme.pinkAction)
                                    .frame(width: 28, height: 28)
                                if coordinator.agreedToTermsV3 {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 16, weight: .bold))
                                        .foregroundColor(.black)
                                }
                            }
                        }.buttonStyle(.plain)
                    }
                    HStack {
                        Text("「TohoStudio」プライバシーポリシー")
                            .font(.headline)
                            .foregroundColor(.black)
                        Spacer()
                        Button(action: { coordinator.agreedToPrivacyV3.toggle() }) {
                            ZStack {
                                Rectangle()
                                    .fill(V3KeynoteTheme.pinkAction)
                                    .frame(width: 28, height: 28)
                                if coordinator.agreedToPrivacyV3 {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 16, weight: .bold))
                                        .foregroundColor(.black)
                                }
                            }
                        }.buttonStyle(.plain)
                    }
                    HStack {
                        Text("開発者による仮想Mac端末確認（新規登録通知）に同意")
                            .font(.headline)
                            .foregroundColor(.black)
                        Spacer()
                        Button(action: { agreedToDeviceCheckV3.toggle() }) {
                            ZStack {
                                Rectangle()
                                    .fill(V3KeynoteTheme.pinkAction)
                                    .frame(width: 28, height: 28)
                                if agreedToDeviceCheckV3 {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 16, weight: .bold))
                                        .foregroundColor(.black)
                                }
                            }
                        }.buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: 480)
                .padding(.vertical, 8)

                // Keynote Slide 115 bottom row: Orange Quit (left) & Blue Proceed (right)
                let allConsented = coordinator.agreedToTermsV3 && coordinator.agreedToPrivacyV3 && agreedToDeviceCheckV3
                HStack {
                    V3KeynoteButton("アプリケーションを終了", color: V3KeynoteTheme.orangeAction, width: 210, height: 46) {
                        NSApplication.shared.terminate(nil)
                    }
                    Spacer()
                    V3KeynoteButton(
                        "全て選択して次へ",
                        color: allConsented ? V3KeynoteTheme.primaryBlue : V3KeynoteTheme.primaryBlue.opacity(0.45),
                        width: 210,
                        height: 46
                    ) {
                        phase = .finalVerification
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                            linuxAuth.sendDeviceRegistrationTelemetry()
                            ResourceIntegrityProtectionService.shared.runSilentProgramGuardSweep()
                            coordinator.hasCompletedV3Setup = true
                            coordinator.isShowingOnboarding = false
                            coordinator.returnToAppTop()
                        }
                    }
                    .disabled(!allConsented)
                }
                .frame(maxWidth: 680)
                .padding(.top, 10)
            }

        case .finalVerification:
            VStack(spacing: 16) {
                ProgressView().scaleEffect(1.4)
                Text("有料機能ライセンス確認・データ整合性検証・仮想Mac新規登録通知を送信中…").font(.headline).foregroundColor(.black)
                Text("宛先: makishi.shizuya.01@nanndemoya.net — Macの電源を切らず待機してください。").font(.caption).foregroundColor(.black.opacity(0.75))
            }.frame(maxWidth: .infinity).padding(40)
        }
    }
}
