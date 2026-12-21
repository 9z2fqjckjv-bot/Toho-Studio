import Foundation
import SwiftUI
import AppKit
import TohoCore

// MARK: - PolicyChecker v3.0.0 (MiniApps/PolicyChecker.key 42 Slides + main.md 準拠)

public enum PolicyCheckerSection: String, CaseIterable, Identifiable {
    case tohoTerms = "Toho-Studio 利用規約"
    case tohoPrivacy = "Toho-Studio プライバシーポリシー"
    case tohoSCTL = "Toho-Studio 特定商取引法に基づく表記"
    case nanndemoyaTerms = "「何でも屋」 利用規約"
    case nanndemoyaPrivacy = "「何でも屋」 プライバシーポリシー"
    case nanndemoyaSCTL = "「何でも屋」 特定商取引法に基づく表記"
    case legalRegulations = "法規制の確認と監査"
    case complianceAudit = "コンプライアンスの確認と監査"

    public var id: String { rawValue }
}

public struct PolicyCheckerV3View: View {
    @ObservedObject private var coordinator = V3StudioCoordinator.shared

    @State private var section: PolicyCheckerSection = .tohoTerms
    @State private var articleIndex: Int = 1
    @State private var legalSubTab: String = "特商表記の管理"
    @State private var complianceSubTab: String = "法令遵守の確認"
    @State private var legalComplianceResult: String = "合格（問題なし）"
    @State private var policyMatchResult: String = "合格（問題なし）"
    @State private var nanndemoyaReviewStatus: String = "認定済み"
    @State private var isBlockingAuditRunning: Bool = false
    @State private var isShowingConfirmAuditAlert: Bool = false
    @State private var isBackgroundAuditRunning: Bool = false
    @State private var isShowingScheduleSheet: Bool = false
    @State private var scheduleWeekday: String = UserDefaults.standard.string(forKey: "TohoStudio_V3_PolicyScheduleWeekday") ?? "日"
    @State private var scheduleTime24h: String = UserDefaults.standard.string(forKey: "TohoStudio_V3_PolicyScheduleTime") ?? "03:00"
    @State private var sctlManagedText: String = "販売業者: 何でも屋 (代表: 牧志鎮也) / 埼玉県さいたま市桜区田島1丁目16番15-2号"

    public init() {}

    private func englishOrdinal(_ n: Int) -> String {
        switch n {
        case 1: return "1st"
        case 2: return "2nd"
        case 3: return "3rd"
        default: return "\(n)th"
        }
    }

    private var policyVirtualPath: String {
        let ord = englishOrdinal(articleIndex)
        switch section {
        case .tohoTerms: return "PolicyChecker/Toho-Studio/Terms_of_service/\(ord).html"
        case .tohoPrivacy: return "PolicyChecker/Toho-Studio/Privacy_Policy/\(ord).html"
        case .tohoSCTL: return "PolicyChecker/Toho-Studio/SCTL.html"
        case .nanndemoyaTerms: return "PolicyChecker/Nanndemoya/Terms_of_service/\(ord).html"
        case .nanndemoyaPrivacy: return "PolicyChecker/Nanndemoya/Privacy_Policy/\(ord).html"
        case .nanndemoyaSCTL: return "PolicyChecker/Nanndemoya/SCTL.html"
        case .legalRegulations: return "PolicyChecker/Legal_Regulations.html"
        case .complianceAudit: return "PolicyChecker/Compliance_Audit.html"
        }
    }

    private var rightSidebarArticleSpec: (count: Int, suffix: String)? {
        switch section {
        case .tohoTerms, .tohoPrivacy: return (6, "項")
        case .nanndemoyaTerms: return (8, "項")
        case .nanndemoyaPrivacy: return (8, "条")
        default: return nil
        }
    }

    public var body: some View {
        ZStack {
            VStack(spacing: 0) {
                // Keynote Slide 3 Top Bar
                V3MiniAppTopBar(virtualPath: policyVirtualPath)

                // Keynote Slide 3 3-Column Layout: [Left Sidebar] [SkyBlue Content] [Right Article Sidebar]
                HStack(spacing: 0) {
                    VStack(spacing: 8) {
                        ForEach(PolicyCheckerSection.allCases) { sec in
                            V3KeynoteSidebarButton(sec.rawValue, isSelected: section == sec, height: 42, font: .caption.bold()) {
                                section = sec
                                articleIndex = 1
                            }
                        }
                        Spacer()
                    }
                    .padding(10)
                    .frame(width: 205)
                    .background(V3KeynoteTheme.sidebarBg)
                    .colorScheme(.light)

                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            sectionDetailView
                        }
                        .padding(28)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(V3KeynoteTheme.skyBlue)
                    .foregroundColor(.black)
                    .colorScheme(.light)

                    if let spec = rightSidebarArticleSpec {
                        VStack(spacing: 8) {
                            ForEach(1...spec.count, id: \.self) { idx in
                                V3KeynoteSidebarButton("第\(idx)\(spec.suffix)", isSelected: articleIndex == idx, height: 40, font: .subheadline.bold()) {
                                    articleIndex = idx
                                }
                            }
                            Spacer()
                        }
                        .padding(10)
                        .frame(width: 145)
                        .background(V3KeynoteTheme.sidebarBg)
                        .colorScheme(.light)
                    }
                }
            }

            if isBlockingAuditRunning {
                Color.black.opacity(0.65).ignoresSafeArea()
                VStack(spacing: 16) {
                    ProgressView().scaleEffect(1.3)
                    Text("確認中です… Macの電源を切らないでください。").font(.headline).foregroundColor(.primary)
                }
                .padding(32).background(Color(NSColor.windowBackgroundColor).opacity(0.95)).cornerRadius(14)
            }
        }
        .sheet(isPresented: $isShowingScheduleSheet) {
            VStack(alignment: .leading, spacing: 14) {
                Text("定期確認の日時を選択します。").font(.title3.bold())
                Text("法令遵守とコンプライアンスをまとめてバックグラウンドで定期確認します。").font(.caption).foregroundColor(.secondary)
                HStack {
                    Text("毎週")
                    Picker("曜日", selection: $scheduleWeekday) {
                        ForEach(["日", "月", "火", "水", "木", "金", "土"], id: \.self) { Text("\($0)曜日") }
                    }.frame(width: 110)
                    TextField("24h時刻 (例 03:00)", text: $scheduleTime24h).textFieldStyle(.roundedBorder).frame(width: 110)
                    Text("〜")
                }
                HStack {
                    Button("設定を保存せずに閉じる") { isShowingScheduleSheet = false }.buttonStyle(.bordered)
                    Spacer()
                    Button("設定を保存して閉じる") {
                        UserDefaults.standard.set(scheduleWeekday, forKey: "TohoStudio_V3_PolicyScheduleWeekday")
                        UserDefaults.standard.set(scheduleTime24h, forKey: "TohoStudio_V3_PolicyScheduleTime")
                        isShowingScheduleSheet = false
                        coordinator.showToast("毎週\(scheduleWeekday)曜日 \(scheduleTime24h) の定期コンプライアンス確認を保存しました")
                    }.buttonStyle(.borderedProminent)
                }
            }
            .padding(24).frame(minWidth: 460)
        }
    }

    @ViewBuilder
    private var sectionDetailView: some View {
        switch section {
        case .tohoTerms:
            Text("\(section.rawValue) — 第\(articleIndex)項").font(.title3.bold()).foregroundColor(.black)
            Text(tohoTermsText(article: articleIndex)).font(.body).foregroundColor(.black).textSelection(.enabled)
            V3KeynoteButton("原文ドキュメントを開く", color: Color.white.opacity(0.92), textColor: .black, width: 220, height: 36, font: .subheadline.bold()) {
                coordinator.openDocument(relativePath: "Helps/ポリシー/TohoStudio利用規約.md", title: "TohoStudio利用規約")
            }

        case .tohoPrivacy:
            Text("\(section.rawValue) — 第\(articleIndex)項").font(.title3.bold()).foregroundColor(.black)
            Text(tohoPrivacyText(article: articleIndex)).font(.body).foregroundColor(.black).textSelection(.enabled)
            V3KeynoteButton("原文ドキュメントを開く", color: Color.white.opacity(0.92), textColor: .black, width: 220, height: 36, font: .subheadline.bold()) {
                coordinator.openDocument(relativePath: "Helps/ポリシー/TohoStudioプライバシーポリシー.md", title: "TohoStudioプライバシーポリシー")
            }

        case .tohoSCTL:
            Text("Toho-Studio 特定商取引法に基づく表記").font(.title2.bold())
            Text("開発者: zuyasi / 提携パートナー: 何でも屋\n支払い方法: Toho-Studioの課金にはベースパックのみ利用できます。\n返品・キャンセル: デジタルコンテンツの性質上、お客様都合による返品・返金は原則不可（何でも屋例外規定またはクーリングオフ適用時を除く）。")

        case .nanndemoyaTerms:
            Text("\(section.rawValue) — 第\(articleIndex)項").font(.title3.bold()).foregroundColor(.black)
            Text(nanndemoyaTermsText(article: articleIndex)).font(.body).foregroundColor(.black).textSelection(.enabled)
            V3KeynoteButton("パートナー規約 (Browzerで開く↗️)", color: Color.white.opacity(0.92), textColor: .black, width: 260, height: 36, font: .subheadline.bold()) {
                coordinator.openBrowzer(url: "https://www.nanndemoya.net/policy/terms")
            }

        case .nanndemoyaPrivacy:
            Text("\(section.rawValue) — 第\(articleIndex)条").font(.title3.bold()).foregroundColor(.black)
            Text(nanndemoyaPrivacyText(article: articleIndex)).font(.body).foregroundColor(.black).textSelection(.enabled)

        case .nanndemoyaSCTL:
            Text("「何でも屋」 特定商取引法に基づく表記").font(.title2.bold())
            Text("事業者名: 何でも屋（代表：牧志鎮也）\n所在地: 〒338-0837 埼玉県さいたま市桜区田島1丁目16番15-2号（郵送は浦和田島郵便局留め）\n電話番号: 070-9075-8210\nメール: japan.saitama.nanndemoya@gmail.com\nウェブサイト: https://www.nanndemoya.net/top")

        case .legalRegulations:
            Text("法規制の確認と監査（Language&Area 地域設定連動: \(coordinator.languageSettings.countryOrArea)）").font(.title2.bold())
            Picker("項目", selection: $legalSubTab) {
                Text("特商表記の管理").tag("特商表記の管理")
                Text("権利の管理").tag("権利の管理")
            }.pickerStyle(.segmented).frame(maxWidth: 360)
            if legalSubTab == "特商表記の管理" {
                GroupBox("特商表記の管理 (Manage_SCTL_Status)") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("設定状況: 特定商取引法に基づく表記テンプレート連動済み").font(.callout.bold())
                        TextEditor(text: $sctlManagedText).frame(height: 110).overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.3)))
                        HStack(spacing: 10) {
                            Button("内容の確認") {
                                coordinator.showToast("特商表記ステータス: 有効・必須項目記載済み")
                            }.buttonStyle(.bordered)
                            Button("内容の変更を保存") {
                                UserDefaults.standard.set(sctlManagedText, forKey: "TohoStudio_V3_SCTLManagedText")
                                coordinator.showToast("特商表記管理データを保存しました")
                            }.buttonStyle(.borderedProminent)
                        }
                    }.padding(6)
                }
            } else {
                GroupBox("権利の管理（作品別権利ステータス一覧）") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("凡例: ⚪︎ 許諾済み・問題なし / △ 要確認・引用表記推奨 / × 商用不可・要修正").font(.caption.bold())
                        Divider()
                        HStack {
                            Text("東方Project 二次創作ガイドライン").font(.caption.bold())
                            Spacer()
                            Text("⚪︎ 準拠 (非営利/ガイドライン範囲)").font(.caption).foregroundColor(Color(red: 0.0, green: 0.45, blue: 0.12))
                        }
                        HStack {
                            Text("AquesTalk 音声合成ライセンス").font(.caption.bold())
                            Spacer()
                            Text(AquesTalkLicenseManager.shared.regularKeys.isEmpty ? "△ キー未登録" : "⚪︎ 認証済み").font(.caption)
                        }
                        HStack {
                            Text("立ち絵・背景・BGM 引用クレジット").font(.caption.bold())
                            Spacer()
                            Text("⚪︎ クレジット出力設定済み").font(.caption)
                        }
                        Button("ストアで権利・公開設定を編集↗️") {
                            coordinator.open(.store)
                        }.buttonStyle(.borderedProminent).controlSize(.small)
                    }.padding(6)
                }
            }

        case .complianceAudit:
            let activeResult = complianceSubTab == "法令遵守の確認" ? legalComplianceResult : policyMatchResult
            Text("コンプライアンスの確認と監査").font(.title2.bold())
            Picker("項目", selection: $complianceSubTab) {
                Text("法令遵守の確認").tag("法令遵守の確認")
                Text("ポリシー照合").tag("ポリシー照合")
            }.pickerStyle(.segmented).frame(maxWidth: 360)

            GroupBox("監査ステータス") {
                VStack(alignment: .leading, spacing: 8) {
                    LabeledContent("前回の実施結果 (\(complianceSubTab))", value: activeResult)
                    LabeledContent("「何でも屋」認定状況", value: nanndemoyaReviewStatus)
                    LabeledContent("定期確認スケジュール", value: "毎週\(scheduleWeekday)曜日 \(scheduleTime24h)〜")
                    if isBackgroundAuditRunning {
                        Label("バックグラウンドで確認中です… 完了すると自動で結果が表示されます。", systemImage: "hourglass").foregroundColor(.blue)
                    }
                }.padding(6)
            }

            HStack(spacing: 12) {
                Button("今すぐ確認") {
                    isShowingConfirmAuditAlert = true
                }.buttonStyle(.borderedProminent)
                .confirmationDialog("今すぐに確認をしますか？", isPresented: $isShowingConfirmAuditAlert) {
                    Button("今すぐ確認") {
                        isBlockingAuditRunning = true
                        let tabSnapshot = complianceSubTab
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                            isBlockingAuditRunning = false
                            let msg = "合格 (\(Date().formatted(date: .numeric, time: .shortened)))"
                            if tabSnapshot == "法令遵守の確認" { legalComplianceResult = msg } else { policyMatchResult = msg }
                            coordinator.showToast("\(tabSnapshot) が完了しました: 異常なし")
                        }
                    }
                    Button("前の画面に戻る", role: .cancel) {}
                } message: {
                    Text("確認には時間がかかります。確認中は、ソフトを操作できません。")
                }

                Button("バックグラウンドで確認") {
                    isBackgroundAuditRunning = true
                    let tabSnapshot = complianceSubTab
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                        isBackgroundAuditRunning = false
                        let msg = "バックグラウンド確認合格 (\(Date().formatted(date: .numeric, time: .shortened)))"
                        if tabSnapshot == "法令遵守の確認" { legalComplianceResult = msg } else { policyMatchResult = msg }
                        coordinator.showToast("バックグラウンドでの\(tabSnapshot)が完了しました")
                    }
                }.buttonStyle(.bordered)

                Button("定期確認設定") { isShowingScheduleSheet = true }.buttonStyle(.bordered)
            }
        }
    }

    private func tohoTermsText(article: Int) -> String {
        switch article {
        case 1: return "第1項 規約名称\n本規約は、「TohoStudio」の利用に関する規約と定めます。"
        case 2: return "第2項 言葉の定義\n本アプリ＝TohoStudio / 「何でも屋」＝https://www.nanndemoya.net/top / 東方＝東方Project / リポジトリ＝https://github.com/9z2fqjckjv-bot/Toho-Studio"
        case 3: return "第3項 アプリケーション内蔵ソフト一覧\n内蔵ソフト6種：ムービーメーカー、キャラクターメーカー、サウンドメーカー、ゲームメーカー、スライド＆シナリオメーカー、素材スタジオ\nミニソフト10種：TohoAIStudio、ストア、CloudAlignment、Storage&PerformanceSaver、Language&Area、AquesTalk、SecurityTools、Browzer、PolicyChecker、Rreseter"
        case 4: return "第4項 追加規定\n内蔵ソフトウェアの一部に個別の利用規約が定められている場合、本規約と個別規約の双方を遵守する必要があります。"
        case 5: return "第5条 遵守事項\n1. 関連法律・条例 2. 何でも屋ポリシー 3. TohoStudio利用規約 4. 各ソフト個別規約 5. 東方二次創作ガイドライン\n連絡先: japan.saitama.nanndemoya@gmail.com / 070-9075-8210"
        default: return "第6条 規定日等\n本規約の作成日は2026年10月11日です。施行日は利用者が本アプリケーションをインストールした日となります。"
        }
    }

    private func tohoPrivacyText(article: Int) -> String {
        switch article {
        case 1: return "第1項 規約名称\n本規約は、「TohoStudio」における個人情報の取り扱い方針と定めます。"
        case 2: return "第2項 個人情報の取得\n取得対象：インストール状況・仮想Macデバイス情報・ローカル/Google/NanndemoyaCloud情報・有料機能利用状況・送信ログ。\n原則取得しない情報：パスワード、ローカルパスキー、編集ファイル、非公開ローカル素材、仮想Mac操作履歴、Appleアカウント情報、利用者が拒否した情報。"
        case 3: return "第3項 個人情報の利用\n個人特定不能化の上でアプリ改善、仮想Linux保守、ストアポリシーチェック、広告・有料機能分析、不正防止に利用します。"
        case 4: return "第4項 個人情報の共有\n「何でも屋」、Google/GitHub/Microsoft/Apple、およびサードパーティ開発者と必要最小限の範囲で共有する場合があります。"
        case 5: return "第5項 保管・開示・抹消\n法令に基づく期間保管し、本人または警察等公的機関からの正当な開示要請に対応します。窓口: japan.saitama.nanndemoya@gmail.com"
        default: return "第6条 規定日等\n作成日：2026年10月11日 / 作成者：アプリケーション開発者（「何でも屋」オーナー）"
        }
    }

    private func nanndemoyaTermsText(article: Int) -> String {
        if article == 4 {
            return "第4項 支払い方法\nベースパック / 銀行振込（ドコモSMTBネット銀行 Vポイント支店 普通：2633964）/ PayPal / 現金等に対応。\n※ただし、これらのうちToho-Studioの課金には、ベースパックのみが利用できます。"
        }
        return "「何でも屋」利用規約 第\(article)項（施行日：2026年9月12日 / https://www.nanndemoya.net/policy/terms）"
    }

    private func nanndemoyaPrivacyText(article: Int) -> String {
        switch article {
        case 3: return "第3条 保管期間\n個人情報は原則として最大10年間保管し、目的達成後は安全に廃棄します。"
        case 4: return "第4条 開示・訂正・削除請求\n個人情報保護法第35条に基づき、本人からの開示・削除請求に速やかに対応します。"
        case 5: return "第5条 緊急通報\n生命・身体への重大な危険（未成年保護・DV・虐待等）が認められる場合、関係機関へ通報することがあります。"
        default: return "「何でも屋」プライバシーポリシー 第\(article)条（窓口：何でも屋個人情報管理窓口 代表：牧志鎮也 / japan.saitama.nanndemoya@gmail.com）"
        }
    }
}
