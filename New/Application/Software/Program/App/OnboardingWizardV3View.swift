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

    // AquesTalk Initial Setup (Slides 74-83)
    @State private var aqTarget: AquesTalkTargetLibrary = .aquesTalk1
    @State private var aqUsageID: String = ""
    @State private var aqUsageKey: String = ""
    @State private var aqDevID: String = ""
    @State private var aqDevKey: String = ""
    @State private var aqPiKey: String = ""
    @State private var aqEsp32Key: String = ""
    @State private var aqStorageTarget: String = "クラウドにキーを保存して続行"
    @State private var aqAuthWarning: String? = nil

    // Policy & Consent (Slides 84-100)
    @State private var policyTab: String = "利用規約"
    @State private var termsPage: Int = 1
    @State private var privacyPage: Int = 1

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
                    Text("NanndemoyaCloud 認証 (\(selectedDomain.rawValue))").font(.headline)
                    Spacer()
                    Button("認証完了として閉じる") {
                        if let received = authBridge.receivedProfile {
                            if !NanndemoyaDomain.isAllowedEmail(received.email) && received.accountType == "NanndemoyaCloud" {
                                coordinator.showToast("許可された @nanndemoya.* ドメインのアカウントでログインしてください")
                                return
                            }
                        } else {
                            authBridge.acceptProfile(NanndemoyaAuthenticatedProfile(
                                accountType: "NanndemoyaCloud",
                                email: "user@\(selectedDomain.rawValue)",
                                name: "TohoStudioユーザー",
                                domain: selectedDomain.rawValue
                            ))
                        }
                        isShowingAuthWebView = false
                        phase = .featureTour
                    }.buttonStyle(.borderedProminent)
                }.padding(10)
                Divider()
                NanndemoyaAuthWebView(url: selectedDomain.gasAuthPrimaryURL)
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
                    .foregroundColor(.white)
                Text("まず手始めに、以下のいずれかをお選びください。")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundColor(.white)

                VStack(spacing: 16) {
                    V3KeynoteButton("NanndemoyaCloud", color: V3KeynoteTheme.primaryBlue, width: 280, height: 50, font: .title3.bold()) {
                        phase = .nanndemoyaDomainAuth
                    }
                    V3KeynoteButton("Googleアカウント", color: V3KeynoteTheme.primaryBlue, width: 280, height: 50, font: .title3.bold()) {
                        authBridge.acceptProfile(NanndemoyaAuthenticatedProfile(accountType: "Google", email: "creator@gmail.com", name: "Googleユーザー", domain: "gmail.com"))
                        phase = .featureTour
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
                        isShowingAuthWebView = true
                    }.buttonStyle(.borderedProminent)
                    Button("独自ドメイン (GoogleAuthPlatform)") {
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
                                TextField("SMS認証コード (6桁) を入力", text: $smsCodeInput).textFieldStyle(.roundedBorder)
                            } else if backupAuthChoice == "Linux認証" {
                                Text("Linux認証プログラム (Local_Security_Linux) を起動してパスワード・パスキー・秘密の質問を設定します。").font(.callout)
                            } else {
                                Text("予備認証をスキップして次へ進めます。").font(.callout).foregroundColor(.secondary)
                            }
                        }.padding(8)
                    }
                    HStack {
                        Button("入力画面に戻る") { localSignupSubstep = 0 }.buttonStyle(.bordered)
                        Spacer()
                        Button("認証を完了して次へ") {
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
                        Button("AquesTalkとポリシー画面をスキップ") {
                            coordinator.agreedToTermsV3 = true
                            coordinator.agreedToPrivacyV3 = true
                            coordinator.hasCompletedV3Setup = true
                            coordinator.isShowingOnboarding = false
                            coordinator.returnToAppTop()
                        }.buttonStyle(.bordered)
                        Button("取扱説明書を開く") {
                            coordinator.openDocument(relativePath: nil, title: "Toho-Studio \(V3StudioCoordinator.displayVersion) 取扱説明書")
                        }.buttonStyle(.link)
                    }
                }
            }
            .frame(maxWidth: .infinity)

        case .aquesTalkSetup:
            VStack(alignment: .leading, spacing: 14) {
                Text("AquesTalkの初回設定").font(.title2.bold())
                Picker("対象ライブラリ", selection: $aqTarget) {
                    ForEach(AquesTalkTargetLibrary.voiceLibraries) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented)
                Form {
                    if aqTarget == .commercialUse {
                        TextField("商用向け使用ライセンスIDを入力", text: $aqUsageID)
                    }
                    TextField("使用ライセンスキーを入力", text: $aqUsageKey)
                    TextField("開発ライセンスIDを入力", text: $aqDevID)
                    TextField("開発ライセンスキーを入力", text: $aqDevKey)
                    if aqTarget == .aquesTalkPi {
                        TextField("AquesTalkPi ライセンスID/キーを入力", text: $aqPiKey)
                    } else if aqTarget == .aquesTalkESP32 {
                        TextField("AquesTalkESP32 ライセンスID/キーを入力", text: $aqEsp32Key)
                    }
                    Picker("キー保存先の指定", selection: $aqStorageTarget) {
                        ForEach(["クラウドにキーを保存して続行", "仮想Linuxにキーを保存して続行", "素材スタジオにキーを保存して続行", "キャッシュのみに保存して続行"], id: \.self) { Text($0) }
                    }
                }.formStyle(.grouped)

                GroupBox("リアルタイム認証ステータス確認") {
                    VStack(alignment: .leading, spacing: 4) {
                        let usageStatus = aqUsageKey.isEmpty ? "キーなし" : (aqTarget == .commercialUse && aqUsageID.isEmpty ? "△ IDが異なります" : "○ 認証可能")
                        let devStatus = aqDevKey.isEmpty ? "キーなし" : (aqDevID.isEmpty ? "△ IDが異なります" : "○ 認証可能")
                        HStack {
                            Text("使用ライセンス (\(aqTarget.rawValue)):").font(.caption)
                            Spacer()
                            Text(usageStatus).font(.caption.bold()).foregroundColor(usageStatus.hasPrefix("○") ? .green : .orange)
                        }
                        HStack {
                            Text("開発ライセンス (\(aqTarget.rawValue)):").font(.caption)
                            Spacer()
                            Text(devStatus).font(.caption.bold()).foregroundColor(devStatus.hasPrefix("○") ? .green : .orange)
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
                        if !aqUsageKey.isEmpty { licenseManager.setRegularKey(aqUsageKey, for: aqTarget) }
                        if !aqDevKey.isEmpty { licenseManager.setDevKey(aqDevKey, for: aqTarget) }
                        phase = .policyConsent
                    }.buttonStyle(.borderedProminent)
                }
            }

        case .policyConsent:
            VStack(spacing: 18) {
                Text("TohoStudioを使うための準備が出来ました！")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                Text("あとはポリシーの同意またはスキップのみです！")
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
                        Text("TohoStudio利用規約 (ページ \(termsPage) / 10) — 本規約・東方二次創作ガイドライン・何でも屋ポリシー・内蔵6ソフト＆ミニソフト10種の遵守規定。")
                            .foregroundColor(.black)
                        HStack {
                            Button("前のページ") { termsPage = max(1, termsPage - 1) }.disabled(termsPage <= 1)
                            Button("次のページ") { termsPage = min(10, termsPage + 1) }.disabled(termsPage >= 10)
                            Spacer()
                            Button("ドキュメントを開く") {
                                coordinator.openDocument(relativePath: "Helps/ポリシー/TohoStudio利用規約.md", title: "TohoStudio利用規約")
                            }
                            Button("利用規約をスキップ") {
                                coordinator.agreedToTermsV3 = true
                                policyTab = "プライバシーポリシー"
                            }
                        }.buttonStyle(.bordered).controlSize(.small)
                    } else {
                        Text("TohoStudioプライバシーポリシー (ページ \(privacyPage) / 6) — パスワード・ローカルパスキー・編集ファイル・非公開素材は取得しません。")
                            .foregroundColor(.black)
                        HStack {
                            Button("前のページ") { privacyPage = max(1, privacyPage - 1) }.disabled(privacyPage <= 1)
                            Button("次のページ") { privacyPage = min(6, privacyPage + 1) }.disabled(privacyPage >= 6)
                            Spacer()
                            Button("ドキュメントを開く") {
                                coordinator.openDocument(relativePath: "Helps/ポリシー/TohoStudioプライバシーポリシー.md", title: "TohoStudioプライバシーポリシー")
                            }
                            Button("プライバシーポリシーをスキップ") {
                                coordinator.agreedToPrivacyV3 = true
                            }
                        }.buttonStyle(.bordered).controlSize(.small)
                    }
                }
                .padding(14)
                .background(Color.white.opacity(0.72))
                .cornerRadius(8)
                .frame(maxWidth: 660)

                // Keynote Slide 115 exact pink consent checkboxes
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
                }
                .frame(maxWidth: 420)
                .padding(.vertical, 8)

                // Keynote Slide 115 bottom row: Orange Quit (left) & Blue Proceed (right)
                HStack {
                    V3KeynoteButton("アプリケーションを終了", color: V3KeynoteTheme.orangeAction, width: 210, height: 46) {
                        NSApplication.shared.terminate(nil)
                    }
                    Spacer()
                    V3KeynoteButton(
                        "全て選択して次へ",
                        color: (coordinator.agreedToTermsV3 && coordinator.agreedToPrivacyV3) ? V3KeynoteTheme.primaryBlue : V3KeynoteTheme.primaryBlue.opacity(0.45),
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
                    .disabled(!(coordinator.agreedToTermsV3 && coordinator.agreedToPrivacyV3))
                }
                .frame(maxWidth: 680)
                .padding(.top, 10)
            }

        case .finalVerification:
            VStack(spacing: 16) {
                ProgressView().scaleEffect(1.4)
                Text("有料機能ライセンス確認・データ整合性検証・仮想Mac新規登録通知を送信中…").font(.headline)
                Text("宛先: makishi.shizuya.01@nanndemoya.net — Macの電源を切らず待機してください。").font(.caption).foregroundColor(.secondary)
            }.frame(maxWidth: .infinity).padding(40)
        }
    }

    private func accountOptionCard(_ title: String, _ desc: String, _ icon: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 10) {
                Image(systemName: icon).font(.system(size: 38)).foregroundColor(color)
                Text(title).font(.headline).foregroundColor(.primary)
                Text(desc).font(.caption).foregroundColor(.secondary).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, minHeight: 150)
            .padding(12)
            .background(Color(NSColor.controlBackgroundColor))
            .cornerRadius(12)
        }.buttonStyle(.plain)
    }
}
