import Foundation
import SwiftUI
import AppKit
import TohoCore

// MARK: - AquesTalk MiniApp v3.0.0 (MiniApps/AquesTalk.key 21 Slides + main.md lines 922-979 準拠)

public enum AquesTalkV3Section: String, CaseIterable, Identifiable {
    case top = "トップ"
    case checkStatus = "ライセンス認証"
    case configureKeys = "ライセンス設定"
    case purchaseCatalog = "AquesTalk Powered By Nanndemoya（ライセンス購入）"

    public var id: String { rawValue }
}

public struct AquesTalkV3View: View {
    @ObservedObject private var coordinator = V3StudioCoordinator.shared
    @ObservedObject private var licenseManager = AquesTalkLicenseManager.shared
    @ObservedObject private var bridge = AquesTalkBridge.shared

    @State private var section: AquesTalkV3Section = .top
    @State private var selectedTab: String = "AquesTalk1"
    @State private var inputUsageID: String = ""
    @State private var inputUsageKey: String = ""
    @State private var inputDevKey: String = ""
    @State private var authFeedback: String = ""
    @State private var inputLibraryPath: String = ""
    @State private var libraryPathFeedback: String = ""
    @State private var libraryPathFeedbackIsError: Bool = false
    @State private var isRevealingKeys: Bool = false

    private let productTabs = ["AquesTalk1", "AquesTalk2", "AquesTalk10", "AqKanji2Koe", "AquesTalkPi", "AquesTalkESP32", "Standard"]
    private let nanndemoyaShopURL = "https://www.nanndemoya.net/cloud/cloudshop/aquestalk/"
    private let shippingFeeSheetURL = "https://docs.google.com/spreadsheets/d/1sncprgwwVq7z-WHssUUkdtkQBD8EG-Rvr28sAo-zleE/edit?gid=1179912652#gid=1179912652&range=A1:F13"

    public init() {}

    private var aquesTalkVirtualPath: String {
        switch section {
        case .top: return "AquesTalk/top.html"
        case .checkStatus: return "AquesTalk/License_Check/\(selectedTab).html"
        case .configureKeys: return "AquesTalk/License_Setting/\(selectedTab).html"
        case .purchaseCatalog: return "AquesTalk/Purchase.html"
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            V3MiniAppTopBar(virtualPath: aquesTalkVirtualPath)

            ZStack {
                V3KeynoteTheme.skyBlue.ignoresSafeArea()
                VStack(spacing: 0) {
                    if section != .top {
                        HStack {
                            V3KeynoteButton("◀️トップに戻る", color: V3KeynoteTheme.paleBlue, width: 150, height: 32, font: .caption.bold()) {
                                section = .top
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 12)
                    }
                    switch section {
                    case .top:
                        aquesTalkTopView
                    case .checkStatus:
                        aquesTalkStatusView.colorScheme(.light)
                    case .configureKeys:
                        aquesTalkSettingView.colorScheme(.light)
                    case .purchaseCatalog:
                        aquesTalkPurchaseCatalogView.colorScheme(.light)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var aquesTalkTopView: some View {
        VStack(spacing: 24) {
            Spacer()
            Text("AquesTalkミニソフトへようこそ")
                .font(.system(size: 40, weight: .bold))
                .foregroundColor(.black)
            Text("設定したい項目を選択してください。")
                .font(.system(size: 26, weight: .medium))
                .foregroundColor(.black.opacity(0.85))

            // Responsive grid preventing 802pt horizontal overflow
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 175), spacing: 16)], spacing: 16) {
                V3KeynoteButton("ライセンス認証", color: V3KeynoteTheme.primaryBlue, height: 52, font: .headline) {
                    section = .checkStatus
                }
                V3KeynoteButton("ライセンス設定", color: V3KeynoteTheme.primaryBlue, height: 52, font: .headline) {
                    syncInputsForSelectedTab()
                    syncLibraryPathInput()
                    section = .configureKeys
                }
                V3KeynoteButton("ライセンス購入・価格表", color: V3KeynoteTheme.primaryBlue, height: 52, font: .headline) {
                    section = .purchaseCatalog
                }
                V3KeynoteButton("◀️アプリトップ", color: V3KeynoteTheme.primaryBlue, height: 52, font: .headline) {
                    coordinator.returnToAppTop()
                }
            }
            .frame(maxWidth: 780)
            .padding(.top, 10)

            Button("ライセンスキーの種類と詳細ヘルプを開く") {
                coordinator.openDocument(relativePath: "Helps/記事/AquesTalk/AquesTalkのライセンスキーの種類と詳細.md", title: "AquesTalkのライセンスキーの種類と詳細")
            }
            .buttonStyle(.plain)
            .foregroundColor(.black)
            .underline()
            .font(.callout.bold())
            Spacer()
        }.padding(24)
    }

    private var aquesTalkStatusView: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("製品", selection: $selectedTab) {
                ForEach(productTabs, id: \.self) { Text($0) }
            }.pickerStyle(.segmented)

            let target = targetEnum(for: selectedTab)
            let regKey = licenseManager.regularKeys[target] ?? ""
            let devKey = licenseManager.devKeys[target] ?? ""
            let normalLabel = selectedTab == "Standard" ? "商用向け使用ライセンス" : "使用ライセンス (Normal)"
            GroupBox("\(selectedTab) ライセンス認証状況") {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Toggle("ライセンスキーを表示", isOn: $isRevealingKeys).font(.caption)
                        Spacer()
                        Button("再認証チェック") {
                            licenseManager.syncWithBridge()
                            coordinator.showToast("\(selectedTab) のライセンス認証状況を再確認しました")
                        }.buttonStyle(.bordered).controlSize(.small)
                    }
                    Divider()
                    LabeledContent(normalLabel, value: regKey.isEmpty ? "未設定 (キーなし)" : (isRevealingKeys ? regKey : "設定済み・認証有効 (••••••)"))
                    if !["AquesTalkPi", "AquesTalkESP32", "Standard"].contains(selectedTab) {
                        LabeledContent("開発ライセンス (Development)", value: devKey.isEmpty ? "未設定" : (isRevealingKeys ? devKey : "設定済み・認証有効 (••••••)"))
                    }
                    LabeledContent("ライブラリ参照パス", value: bridge.resolvedLibraryPath.isEmpty ? "未設定" : bridge.resolvedLibraryPath)
                    LabeledContent("ネイティブ dylib 読み込み状態", value: bridge.isAquesTalkAvailable ? "利用可能" : "未検出/フォールバック")
                    LabeledContent("AqKanji2Koe 状態", value: bridge.isAqKanjiAvailable ? "利用可能" : "未検出")
                }.padding(8)
            }
            Spacer()
        }.padding(24)
    }

    private var aquesTalkSettingView: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("製品", selection: $selectedTab) {
                ForEach(productTabs, id: \.self) { Text($0) }
            }
            .pickerStyle(.segmented)
            .onChange(of: selectedTab) { _ in syncInputsForSelectedTab() }

            Form {
                Section("\(selectedTab) ライセンスキーの設定と即時認証") {
                    TextField("ライセンスIDを入力", text: $inputUsageID)
                    TextField(selectedTab == "Standard" ? "商用向け使用ライセンスキーを入力" : "使用ライセンスキーを入力", text: $inputUsageKey)
                    if !["AquesTalkPi", "AquesTalkESP32", "Standard"].contains(selectedTab) {
                        TextField("開発ライセンスキーを入力", text: $inputDevKey)
                    }
                }

                Section("AquesTalk ライブラリ保存先パス設定") {
                    TextField("AquesTalk フォルダのパス（未入力時は自動検出）", text: $inputLibraryPath)
                        .textFieldStyle(.roundedBorder)

                    HStack(spacing: 10) {
                        Button("フォルダを選択...") {
                            let initialDir = !inputLibraryPath.isEmpty
                                ? inputLibraryPath
                                : (!bridge.resolvedLibraryPath.isEmpty ? bridge.resolvedLibraryPath : TohoStudioPaths.shared.aquesTalkDir)
                            if let chosen = TohoStudioPaths.presentFolderOpenPanel(
                                title: "AquesTalk ライブラリ保存先フォルダを選択",
                                message: "AquesTalk1 および AquesTalk2KanjiKoe（または AqKanji2Koe）を含むフォルダを選択してください",
                                initialPath: initialDir
                            ) {
                                inputLibraryPath = chosen
                                applyLibraryPath(chosen)
                            }
                        }
                        .buttonStyle(.bordered)

                        Button("パスを適用・再読込") {
                            applyLibraryPath(inputLibraryPath)
                        }
                        .buttonStyle(.borderedProminent)

                        Button("デフォルトに戻す") {
                            bridge.resetCustomLibraryPath()
                            licenseManager.syncWithBridge()
                            inputLibraryPath = ""
                            libraryPathFeedbackIsError = !bridge.isAquesTalkAvailable
                            libraryPathFeedback = bridge.isAquesTalkAvailable
                                ? "デフォルトの自動検出に戻し、ライブラリを読み込みました（\(bridge.resolvedLibraryPath)）。"
                                : "デフォルトの自動検出に戻しましたが、ライブラリが未検出です（\(bridge.resolvedLibraryPath)）。"
                            coordinator.showToast(libraryPathFeedback)
                        }
                        .buttonStyle(.bordered)
                        .disabled(bridge.customLibraryPath.isEmpty && inputLibraryPath.isEmpty)
                    }

                    LabeledContent("現在の参照先") {
                        Text(bridge.resolvedLibraryPath.isEmpty ? "未設定" : bridge.resolvedLibraryPath)
                            .font(.caption.monospaced())
                            .foregroundColor(.secondary)
                            .textSelection(.enabled)
                    }
                    LabeledContent("読み込み状態") {
                        HStack(spacing: 12) {
                            Label(
                                bridge.isAquesTalkAvailable ? "AquesTalk1 利用可能" : "AquesTalk1 未検出",
                                systemImage: bridge.isAquesTalkAvailable ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
                            )
                            .foregroundColor(bridge.isAquesTalkAvailable ? .green : .orange)
                            Label(
                                bridge.isAqKanjiAvailable ? "AqKanji2Koe 利用可能" : "AqKanji2Koe 未検出",
                                systemImage: bridge.isAqKanjiAvailable ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
                            )
                            .foregroundColor(bridge.isAqKanjiAvailable ? .green : .orange)
                        }
                        .font(.caption.bold())
                    }

                    Text("※ 指定フォルダ直下に AquesTalk1/lib/libAquesTalk1-*.dylib および AquesTalk2KanjiKoe（または AqKanji2Koe）/lib/libAqKanji2Koe.dylib, aq_dic を配置してください。")
                        .font(.caption2)
                        .foregroundColor(.secondary)

                    if !libraryPathFeedback.isEmpty {
                        Text(libraryPathFeedback)
                            .font(.caption)
                            .foregroundColor(libraryPathFeedbackIsError ? .orange : .green)
                    }
                }
            }.formStyle(.grouped)

            if !authFeedback.isEmpty {
                Text(authFeedback).font(.callout).foregroundColor(.green)
            }

            HStack {
                Button("認証して保存") {
                    let target = targetEnum(for: selectedTab)
                    if !inputUsageID.isEmpty {
                        UserDefaults.standard.set(inputUsageID, forKey: "AquesTalk_UsageID_\(selectedTab)")
                    }
                    if !inputUsageKey.isEmpty {
                        licenseManager.setRegularKey(inputUsageKey, for: target)
                    }
                    if !inputDevKey.isEmpty {
                        licenseManager.setDevKey(inputDevKey, for: target)
                    }
                    authFeedback = "\(selectedTab) のライセンスキーを認証し、アプリケーションへ紐付け保存しました。"
                    coordinator.showToast(authFeedback)
                }.buttonStyle(.borderedProminent)
                Spacer()
                Button("ショップで購入↗️") {
                    coordinator.openBrowzer(url: nanndemoyaShopURL)
                }.buttonStyle(.bordered)
            }
            Spacer()
        }
        .padding(24)
        .onAppear {
            syncInputsForSelectedTab()
            syncLibraryPathInput()
        }
    }

    private var aquesTalkPurchaseCatalogView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("AquesTalk Powered By Nanndemoya（ライセンス＆関連製品購入）").font(.title2.bold())
                    Spacer()
                    Button("公式クラウドショップをBrowzerで開く↗️") {
                        coordinator.openBrowzer(url: nanndemoyaShopURL)
                    }.buttonStyle(.borderedProminent)
                }
                Text("※お支払い方法はベースパックのみです。公共交通機関でのお届け配送料が別途発生します。").font(.caption).foregroundColor(.orange)

                GroupBox("ライセンス価格表") {
                    VStack(alignment: .leading, spacing: 6) {
                        priceRow("AquesTalk1", "使用ライセンス: 7,000円 / 開発ライセンス: 3,000円", soldOut: false)
                        priceRow("AquesTalk2", "使用ライセンス: 7,000円 / 開発ライセンス: 3,000円", soldOut: false)
                        priceRow("AquesTalk10", "使用ライセンス: 7,000円 / 開発ライセンス: 3,000円", soldOut: false)
                        priceRow("AqKanji2Koe (AquesTalk2KanjiKoe)", "使用ライセンス: 5,000円 / 開発ライセンス: 3,000円", soldOut: false)
                        priceRow("AquesTalkPi", "使用ライセンス: 7,000円", soldOut: false)
                        priceRow("AquesTalkESP32", "使用ライセンス: 3,000円", soldOut: false)
                        priceRow("Standard（商用向け使用ライセンス）", "7,000円", soldOut: false)
                    }.padding(6)
                }

                GroupBox("AquesTalk関連製品（一律 2,000円 / 取り消し線は売り切れ中）") {
                    VStack(alignment: .leading, spacing: 6) {
                        priceRow("音声合成モジュール ATMC071 (1F1 / 1F2 / 1F3 / 1F1RE限定復刻版)", "一律 2,000円", soldOut: false)
                        priceRow("ATP3012F6-PU", "2,000円", soldOut: false)
                        priceRow("ATP3011F4-PU", "2,000円", soldOut: false)
                        priceRow("ATP3012R5-PU", "売り切れ中", soldOut: true)
                        priceRow("ATP3011F1-PU", "2,000円", soldOut: false)
                        priceRow("ATP3011M6-PU", "2,000円", soldOut: false)
                        priceRow("ATP3011R4-PU", "売り切れ中", soldOut: true)
                    }.padding(6)
                }

                Button("公共交通機関 配送料金表を開く↗️") {
                    coordinator.openBrowzer(url: shippingFeeSheetURL)
                }.buttonStyle(.link)
            }
            .padding(24)
        }
    }

    private func priceRow(_ name: String, _ price: String, soldOut: Bool) -> some View {
        HStack {
            Text(name).strikethrough(soldOut).foregroundColor(soldOut ? .secondary : .primary)
            Spacer()
            Text(price).strikethrough(soldOut).foregroundColor(soldOut ? .red : .blue).font(.callout.bold())
        }
    }

    private func targetEnum(for tab: String) -> AquesTalkTargetLibrary {
        switch tab {
        case "AquesTalk1": return .aquesTalk1
        case "AquesTalk2": return .aquesTalk2
        case "AquesTalk10": return .aquesTalk10
        case "AqKanji2Koe": return .aquesTalk2KanjiKoe
        case "AquesTalkPi": return .aquesTalkPi
        case "AquesTalkESP32": return .aquesTalkESP32
        default: return .commercialUse
        }
    }

    private func syncInputsForSelectedTab() {
        let target = targetEnum(for: selectedTab)
        inputUsageID = UserDefaults.standard.string(forKey: "AquesTalk_UsageID_\(selectedTab)") ?? ""
        inputUsageKey = licenseManager.regularKeys[target] ?? ""
        inputDevKey = licenseManager.devKeys[target] ?? ""
    }

    private func syncLibraryPathInput() {
        inputLibraryPath = bridge.customLibraryPath
    }

    private func applyLibraryPath(_ rawPath: String) {
        let normalized = AquesTalkBridge.normalizeLibraryPath(rawPath)
        inputLibraryPath = normalized
        bridge.updateCustomLibraryPath(normalized)
        licenseManager.syncWithBridge()

        if bridge.isAquesTalkAvailable && bridge.isAqKanjiAvailable {
            libraryPathFeedbackIsError = false
            libraryPathFeedback = "AquesTalk1・AqKanji2Koe の読み込みに成功しました（\(bridge.resolvedLibraryPath)）。"
        } else if bridge.isAquesTalkAvailable {
            libraryPathFeedbackIsError = true
            libraryPathFeedback = "AquesTalk1 は読み込みましたが、AqKanji2Koe が未検出です（\(bridge.resolvedLibraryPath)）。"
        } else {
            libraryPathFeedbackIsError = true
            libraryPathFeedback = "指定パスで AquesTalk1 ライブラリを検出できませんでした（\(bridge.resolvedLibraryPath)）。フォルダ構成を確認してください。"
        }
        coordinator.showToast(libraryPathFeedback)
    }
}
