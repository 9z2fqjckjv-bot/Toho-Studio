import Foundation
import SwiftUI
import AppKit
import TohoCore

// MARK: - Language&Area v3.0.0 (MiniApps/Language&Area.key 59 Slides + main.md 準拠)

public enum LanguageAreaSection: String, CaseIterable, Identifiable {
    case top = "トップ"
    case language = "言語設定"
    case area = "地域設定"
    case reset = "初期化"

    public var id: String { rawValue }
}

public struct LanguageAreaV3View: View {
    @ObservedObject private var coordinator = V3StudioCoordinator.shared
    @ObservedObject private var paths = TohoStudioV3Paths.shared

    @State private var section: LanguageAreaSection = .top
    @State private var languageTab: String = "メディア" // メディア / アプリ / ドキュメント / 校正機能
    @State private var areaTab: String = "国または地域" // 国または地域 / タイムゾーン / 作品設定 / 制約と表現方法 / 幻想郷の地図

    // Proofreading Linux Sync Progress Overlay (Slides 11-17)
    @State private var proofreadingSyncStatus: String? = nil
    @State private var isShowingResetConfirm: Bool = false

    // 22-Step Work Settings Template Wizard (Slides 21-50)
    @State private var isShowingTemplateWizard: Bool = false
    @State private var wizardStep: Int = 1
    @State private var wizardDraft = V3WorkSettingsTemplate(templateName: "新規テンプレート")
    @State private var wizardAIPrompt: String = ""

    // Gensokyo Map custom path
    @State private var customGensokyoMapPath: String = ""

    private let languages = ["日本語", "English", "中文 (簡体)", "中文 (繁体)", "한국어", "Français", "Deutsch"]
    private let countries = ["日本 (Japan)", "United States", "United Kingdom", "Taiwan", "South Korea", "Germany", "France"]
    private let timeZones = ["Asia/Tokyo (JST, UTC+9)", "UTC", "America/Los_Angeles (PST)", "America/New_York (EST)", "Europe/London (GMT)"]

    public init() {}

    private var langVirtualPath: String {
        switch section {
        case .top: return "Language&Area/top.html"
        case .language:
            let slug = languageTab == "メディア" ? "Media" : (languageTab == "アプリ" ? "App" : (languageTab == "ドキュメント" ? "Documents" : "Checker"))
            return "Language&Area/Language/\(slug).html"
        case .area:
            let slug = areaTab == "国または地域" ? "Region" : (areaTab == "タイムゾーン" ? "TimeZone" : (areaTab == "作品設定" ? "WorkSettings" : (areaTab == "制約と表現方法" ? "Regulation" : "Maps")))
            return "Language&Area/Area/\(slug).html"
        case .reset: return "Language&Area/Reset.html"
        }
    }

    public var body: some View {
        ZStack {
            VStack(spacing: 0) {
                V3MiniAppTopBar(virtualPath: langVirtualPath)

                ZStack {
                    V3KeynoteTheme.skyBlue.ignoresSafeArea()
                    VStack(spacing: 0) {
                        if section != .top {
                            HStack {
                                V3KeynoteButton("トップ画面に戻る", color: V3KeynoteTheme.paleBlue, width: 160, height: 32, font: .caption.bold()) {
                                    section = .top
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 20)
                            .padding(.top, 12)
                        }
                        switch section {
                        case .top: topMenuView
                        case .language: languageSettingsView.colorScheme(.light)
                        case .area: areaSettingsView.colorScheme(.light)
                        case .reset: resetSettingsView.colorScheme(.light)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            if let syncMsg = proofreadingSyncStatus {
                Color.black.opacity(0.6).ignoresSafeArea()
                VStack(spacing: 16) {
                    ProgressView().scaleEffect(1.3)
                    Text(syncMsg).font(.headline).foregroundColor(.white)
                    Text("データの破損を防ぐため、この画面を開いたままにしてください。").font(.caption).foregroundColor(.white.opacity(0.8))
                }
                .padding(32)
                .background(Color(NSColor.windowBackgroundColor).opacity(0.92))
                .cornerRadius(14)
            }
        }
        .sheet(isPresented: $isShowingTemplateWizard) { templateWizardSheet }
    }

    private var topMenuView: some View {
        VStack(spacing: 24) {
            Spacer()
            Text("設定したい項目をお選びください。")
                .font(.system(size: 40, weight: .bold))
                .foregroundColor(.black)
            Text("現在: \(coordinator.languageSettings.appMost) / \(coordinator.languageSettings.countryOrArea)")
                .font(.callout.bold())
                .foregroundColor(.black.opacity(0.75))
            HStack(spacing: 18) {
                V3KeynoteButton("言語設定", color: V3KeynoteTheme.primaryBlue, width: 175, height: 52, font: .title3.bold()) {
                    section = .language
                }
                V3KeynoteButton("地域設定", color: V3KeynoteTheme.primaryBlue, width: 175, height: 52, font: .title3.bold()) {
                    section = .area
                }
                V3KeynoteButton("初期化", color: V3KeynoteTheme.primaryBlue, width: 175, height: 52, font: .title3.bold()) {
                    section = .reset
                }
                V3KeynoteButton("◀️アプリトップ", color: V3KeynoteTheme.primaryBlue, width: 175, height: 52, font: .title3.bold()) {
                    coordinator.returnToAppTop()
                }
            }
            Spacer()
        }.padding(24)
    }

    // MARK: - Slides 5-17: 言語設定 + 校正機能 Linux差分同期

    private var languageSettingsView: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("言語カテゴリ", selection: $languageTab) {
                ForEach(["メディア", "アプリ", "ドキュメント", "校正機能"], id: \.self) { Text($0) }
            }.pickerStyle(.segmented).frame(maxWidth: 460)

            Form {
                if languageTab == "メディア" {
                    Picker("第一言語 (Most)", selection: $coordinator.languageSettings.mediaMost) {
                        ForEach(languages, id: \.self) { Text($0) }
                    }
                    Picker("第二言語 (Sub)", selection: $coordinator.languageSettings.mediaSub) {
                        ForEach(languages, id: \.self) { Text($0) }
                    }
                } else if languageTab == "アプリ" {
                    Picker("第一言語 (Most)", selection: $coordinator.languageSettings.appMost) {
                        ForEach(languages, id: \.self) { Text($0) }
                    }
                    Picker("第二言語 (Sub)", selection: $coordinator.languageSettings.appSub) {
                        ForEach(languages, id: \.self) { Text($0) }
                    }
                } else if languageTab == "ドキュメント" {
                    Picker("第一言語 (Most)", selection: $coordinator.languageSettings.documentsMost) {
                        ForEach(languages, id: \.self) { Text($0) }
                    }
                    Picker("第二言語 (Sub)", selection: $coordinator.languageSettings.documentsSub) {
                        ForEach(languages, id: \.self) { Text($0) }
                    }
                } else {
                    Toggle("校正機能 (Switch)", isOn: $coordinator.languageSettings.checkerEnabled)
                    Toggle("TohoAIStudio 校正連携", isOn: $coordinator.languageSettings.checkerTohoAIStudioLink)
                    Picker("校正 第一言語 (Most)", selection: $coordinator.languageSettings.checkerMost) {
                        ForEach(languages, id: \.self) { Text($0) }
                    }
                    Picker("校正 第二言語 (Sub)", selection: $coordinator.languageSettings.checkerSub) {
                        ForEach(languages, id: \.self) { Text($0) }
                    }
                    Button("適用してTohoStudioを再起動 (仮想Linux校正ディレクトリ差分同期)") {
                        runProofreadingLinuxSync()
                    }.buttonStyle(.borderedProminent)
                }
            }.formStyle(.grouped)
            Spacer()
        }
        .padding(24)
    }

    private func runProofreadingLinuxSync() {
        let steps = coordinator.languageSettings.checkerEnabled
            ? [
                "校正機能設定を確認中です。最新の設定を保存中です…",
                "校正機能を読込中です。サーバーからディレクトリを取得中です…",
                "ディレクトリを保存中です…",
                "校正機能設定の変更履歴を確認中です（差分パッチ適用）…",
                "校正機能をアプリケーションに反映中です…",
                "アプリケーションを再起動しています…"
            ]
            : [
                "校正機能オフ設定を保存中です…",
                "アプリケーションを再起動しています…"
            ]
        func next(_ i: Int) {
            if i == 1 {
                let script = (TohoStudioV3Paths.shared.softwareDir as NSString).appendingPathComponent("MiniApps/Language&Area/Program/Python/proofreading_sync.py")
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
                proc.arguments = ["-B", script, "--sync"]
                var env = ProcessInfo.processInfo.environment
                env["PYTHONDONTWRITEBYTECODE"] = "1"
                proc.environment = env
                try? proc.run()
            }
            if i >= steps.count {
                proofreadingSyncStatus = nil
                coordinator.persistV3Settings()
                coordinator.returnToAppTop()
                coordinator.showToast("校正機能設定を反映しました")
                return
            }
            proofreadingSyncStatus = steps[i]
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { next(i + 1) }
        }
        next(0)
    }

    // MARK: - Slides 18-52: 地域設定

    private var areaSettingsView: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("地域カテゴリ", selection: $areaTab) {
                ForEach(["国または地域", "タイムゾーン", "作品設定", "制約と表現方法", "幻想郷の地図"], id: \.self) { Text($0) }
            }.pickerStyle(.segmented)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if areaTab == "国または地域" {
                        Picker("現在の国または地域", selection: $coordinator.languageSettings.countryOrArea) {
                            ForEach(countries, id: \.self) { Text($0) }
                        }
                    } else if areaTab == "タイムゾーン" {
                        Picker("タイムゾーン", selection: $coordinator.languageSettings.timeZone) {
                            ForEach(timeZones, id: \.self) { Text($0) }
                        }
                        Toggle("24時間表記を使用する（オフ時はAM/PM表記）", isOn: $coordinator.languageSettings.use24HourFormat)
                    } else if areaTab == "作品設定" {
                        HStack {
                            Button("テンプレートを新しく作成 (22ステップ / AI作成)") {
                                wizardStep = 1
                                wizardDraft = V3WorkSettingsTemplate(templateName: "新規テンプレート #\(coordinator.workTemplates.count + 1)")
                                isShowingTemplateWizard = true
                            }.buttonStyle(.borderedProminent)
                            Button("テンプレートを素材スタジオから追加") { coordinator.open(.assetStudio) }.buttonStyle(.bordered)
                        }
                        ForEach(coordinator.workTemplates) { tpl in
                            GroupBox(tpl.templateName) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("舞台: \(tpl.stageSetting) / 世界観: \(tpl.worldviewType) / 制作者: \(tpl.creatorName)").font(.caption)
                                    Text("動画タグ: \(tpl.videoDefaultTags) | 公開範囲: \(tpl.defaultVisibility)").font(.caption2).foregroundColor(.secondary)
                                    Text("立ち絵出典: \(tpl.creditPortraitAuthor) | 背景出典: \(tpl.creditBackgroundSources)").font(.caption2).foregroundColor(.secondary)
                                }.frame(maxWidth: .infinity, alignment: .leading).padding(4)
                            }
                        }
                    } else if areaTab == "制約と表現方法" {
                        Text("地域の法令・ガイドラインに沿った表現制約と表現方法 (全17項目)").font(.headline)
                        Form {
                            Section("制約フィルター (13項目)") {
                                Toggle("1. 性的表現の許可 (sexual-expression)", isOn: $coordinator.expressionRegulations.sexualExpression)
                                Toggle("2. 暴力的表現の許可 (violent-expressions)", isOn: $coordinator.expressionRegulations.violentExpressions)
                                Toggle("3. 血液表現の許可 (blood-expression)", isOn: $coordinator.expressionRegulations.bloodExpression)
                                Toggle("4. 視聴注意リマインダー表示 (reminder)", isOn: $coordinator.expressionRegulations.reminder)
                                Toggle("5. 異体字・旧字体表記の許可 (variant-character)", isOn: $coordinator.expressionRegulations.variantCharacter)
                                Toggle("6. 伏せ字・マスク文字自動変換 (censored-text)", isOn: $coordinator.expressionRegulations.censoredMaskedText)
                                Toggle("7. 二次創作定型表現フィルター (tropes)", isOn: $coordinator.expressionRegulations.tropes)
                                Toggle("8. ヘイトスピーチ・差別表現制限", isOn: $coordinator.expressionRegulations.hateSpeechFilter)
                                Toggle("9. 自傷・危険行為表現制限", isOn: $coordinator.expressionRegulations.selfHarmFilter)
                                Toggle("10. 飲酒・喫煙・薬物表現制限", isOn: $coordinator.expressionRegulations.drugAlcoholFilter)
                                Toggle("11. ギャンブル表現制限", isOn: $coordinator.expressionRegulations.gamblingFilter)
                                Toggle("12. 政治・宗教的過激表現制限", isOn: $coordinator.expressionRegulations.politicalReligiousFilter)
                                Toggle("13. 著作権・引用厳格チェック", isOn: $coordinator.expressionRegulations.copyrightStrictFilter)
                            }
                            Section("表現方法 (4項目)") {
                                Toggle("14. 単語変換（言い換え）", isOn: $coordinator.expressionRegulations.wordConversionEnabled)
                                Toggle("15. 伏せ字（○/＊置換）", isOn: $coordinator.expressionRegulations.maskedCharactersEnabled)
                                Toggle("16. 規制音（ピー音自動挿入）", isOn: $coordinator.expressionRegulations.bleepSoundEnabled)
                                Toggle("17. 注意喚起テロップ自動挿入", isOn: $coordinator.expressionRegulations.warningTelopEnabled)
                            }
                        }.formStyle(.grouped)
                        Button("制約と表現方法の設定を保存") {
                            coordinator.persistV3Settings()
                            coordinator.showToast("制約と表現方法（17項目）を保存しました")
                        }.buttonStyle(.borderedProminent)
                    } else {
                        let effectiveMapPath = !customGensokyoMapPath.isEmpty
                            ? customGensokyoMapPath
                            : (!coordinator.languageSettings.customGensokyoMapPath.isEmpty ? coordinator.languageSettings.customGensokyoMapPath : TohoStudioV3Paths.shared.gensokyoMapImagePath)
                        HStack {
                            Text("幻想郷の地図 (Area/Maps.html)").font(.headline)
                            Spacer()
                            Button("変更する (Finderから画像を差し替え)") {
                                let p = NSOpenPanel()
                                p.canChooseFiles = true
                                if p.runModal() == .OK, let u = p.url {
                                    customGensokyoMapPath = u.path
                                    coordinator.languageSettings.customGensokyoMapPath = u.path
                                    coordinator.persistV3Settings()
                                }
                            }.buttonStyle(.borderedProminent)
                        }
                        if let img = NSImage(contentsOfFile: effectiveMapPath) {
                            Image(nsImage: img).resizable().aspectRatio(contentMode: .fit).frame(maxHeight: 420).cornerRadius(10)
                        } else {
                            Text("地図画像パス: \(effectiveMapPath)").font(.caption).foregroundColor(.secondary)
                        }
                    }
                }
                .padding(8)
            }
        }
        .padding(24)
    }

    // MARK: - 22-Step Work Settings Template Wizard (Slides 21-50)

    private var templateWizardSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("作品設定テンプレート作成ウィザード (Step \(wizardStep) / 22)").font(.title3.bold())
                Spacer()
                Button("閉じる") { isShowingTemplateWizard = false }.buttonStyle(.bordered)
            }
            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if wizardStep == 1 {
                        Text("テンプレートの作成方法を選択").font(.headline)
                        TextField("プロンプトからAI作成する場合の要望（例: 紅魔館コメディ動画向け）", text: $wizardAIPrompt).textFieldStyle(.roundedBorder)
                        HStack {
                            Button("プロンプトからAI作成") {
                                wizardDraft.templateName = wizardAIPrompt.isEmpty ? "AI生成東方テンプレート" : "AI: \(wizardAIPrompt.prefix(18))"
                                wizardStep = 21
                            }.buttonStyle(.borderedProminent)
                            Button("質問に答えて作成 (Step 2へ)") { wizardStep = 2 }.buttonStyle(.borderedProminent)
                        }
                    } else {
                        Form {
                            Section("基本設定 (Step 2-4)") {
                                Picker("作品の舞台", selection: $wizardDraft.stageSetting) {
                                    Text("現代社会").tag("現代社会"); Text("幻想郷").tag("幻想郷"); Text("手動入力").tag("手動入力")
                                }
                                Picker("世界観", selection: $wizardDraft.worldviewType) {
                                    Text("原作設定 (東方Project原作)").tag("原作設定")
                                    Text("独自キャラクター (立ち絵改変中心)").tag("独自キャラクター")
                                    Text("独自設定").tag("独自設定")
                                }
                                TextField("制作者名 (例: zuyasi)", text: $wizardDraft.creatorName)
                            }
                            Section("動画投稿用テンプレート (Step 5-13)") {
                                Toggle("動画投稿用テンプレートを設定", isOn: $wizardDraft.enableVideoTemplate)
                                if wizardDraft.enableVideoTemplate {
                                    TextField("デフォルトタイトル (例: 交換夫婦)", text: $wizardDraft.videoDefaultTitle)
                                    TextField("デフォルト概要", text: $wizardDraft.videoDefaultDescription)
                                    TextField("デフォルトタグ (読点区切り)", text: $wizardDraft.videoDefaultTags)
                                    TextField("デフォルトハッシュタグ (#)", text: $wizardDraft.videoDefaultHashtags)
                                    Picker("カテゴリー", selection: $wizardDraft.videoCategory) {
                                        ForEach(["エンターテイメント（ゆっくり茶番劇）", "ゲーム実況（ゆっくり実況）", "ゆっくり解説", "2ch（ニュース速報やまとめなど）", "ポーランドボール", "手動入力"], id: \.self) { Text($0) }
                                    }
                                    TextField("シリーズ名 / 再生リスト名", text: $wizardDraft.seriesName)
                                    TextField("ゲームタイトル (スキップ可)", text: $wizardDraft.gameTitle)
                                    Picker("デフォルト公開範囲", selection: $wizardDraft.defaultVisibility) {
                                        ForEach(["非公開", "限定公開", "公開", "投稿"], id: \.self) { Text($0) }
                                    }
                                }
                            }
                            Section("SNS & 出典テンプレート (Step 14-21)") {
                                Toggle("SNSテンプレートを設定", isOn: $wizardDraft.enableSNSTemplate)
                                if wizardDraft.enableSNSTemplate {
                                    TextField("本文 (無料Xは全角140字以内)", text: $wizardDraft.snsBody)
                                    TextField("URL (例: https://youtube.com/@zuyasi)", text: $wizardDraft.snsURL)
                                }
                                Toggle("出典テンプレートを設定", isOn: $wizardDraft.enableCreditTemplate)
                                if wizardDraft.enableCreditTemplate {
                                    TextField("制作者名", text: $wizardDraft.creditCreatorName)
                                    TextField("立ち絵の作成者名 (例: はるか)", text: $wizardDraft.creditPortraitAuthor)
                                    TextField("背景画像などの出典 (例: ニコニココモンズ、Gemini)", text: $wizardDraft.creditBackgroundSources)
                                }
                                TextField("テンプレート名 (Step 21)", text: $wizardDraft.templateName)
                            }
                        }.formStyle(.grouped)
                    }
                }
            }

            HStack {
                Spacer()
                Button("テンプレートを登録 (Step 22)") {
                    coordinator.workTemplates.append(wizardDraft)
                    coordinator.selectedWorkTemplateId = wizardDraft.id
                    coordinator.persistV3Settings()
                    isShowingTemplateWizard = false
                    coordinator.showToast("作品設定テンプレート「\(wizardDraft.templateName)」を登録しました")
                }.buttonStyle(.borderedProminent)
            }
        }
        .padding(22)
        .frame(minWidth: 640, minHeight: 580)
    }

    private var resetSettingsView: some View {
        VStack(spacing: 16) {
            Spacer()
            Text("言語と地域設定の初期化").font(.title2.bold())
            Text("仮想Mac OSの言語・地域設定を再読み込みし、TohoStudioを再起動します。").foregroundColor(.secondary)
            Button("初期化を実行してOS設定を再読み込み", role: .destructive) {
                isShowingResetConfirm = true
            }.buttonStyle(.borderedProminent)
            .alert("言語と地域設定を初期化しますか？", isPresented: $isShowingResetConfirm) {
                Button("キャンセル", role: .cancel) {}
                Button("初期化を実行", role: .destructive) {
                    var fresh = V3LanguageSettings()
                    if let pref = Locale.preferredLanguages.first {
                        fresh.appPrimary = pref.hasPrefix("ja") ? "日本語" : "English"
                        fresh.mediaPrimary = fresh.appPrimary
                    }
                    fresh.timeZoneIdentifier = TimeZone.current.identifier
                    coordinator.languageSettings = fresh
                    coordinator.expressionRegulations = V3ExpressionRegulations()
                    coordinator.persistV3Settings()
                    coordinator.returnToAppTop()
                    coordinator.showToast("OSの言語・地域設定 (\(fresh.timeZoneIdentifier)) を再読み込みして初期化しました")
                }
            } message: {
                Text("カスタム言語設定・表現規制設定がOSのデフォルトに戻ります。")
            }
            Spacer()
        }.padding(24)
    }
}
