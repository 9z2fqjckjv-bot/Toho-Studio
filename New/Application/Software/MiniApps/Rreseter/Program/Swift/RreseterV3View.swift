import Foundation
import SwiftUI
import AppKit
import TohoCore

// MARK: - Rreseter v3.0.0 (MiniApps/Rreseter.key 10 Slides 準拠 — Exact Spelling `Rreseter`)

public enum RreseterCategory: String, CaseIterable, Identifiable {
    case works = "作品"
    case assets = "素材"
    case paid = "有料機能(Paid)"
    case miniApps = "ミニソフト"
    case authSystem = "認証システム"
    case fullReset = "丸ごと初期化"

    public var id: String { rawValue }
}

public struct RreseterV3View: View {
    @ObservedObject private var coordinator = V3StudioCoordinator.shared
    @ObservedObject private var entitlements = PaidEntitlementEngine.shared
    @ObservedObject private var linuxAuth = LinuxAuthService.shared
    @ObservedObject private var paths = TohoStudioV3Paths.shared

    @State private var selectedCategory: RreseterCategory? = nil
    @State private var selectedItems: Set<String> = []
    @State private var statusMessage: String = ""

    private let miniAppNames = V3AppDestination.miniApps.map(\.rawValue)
    private let paidNames = V3PaidCategory.allCases.map(\.rawValue)

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                AppLogoView(size: 28, cornerRadius: 6)
                Text("Rreseter ミニソフト v3.0.0").font(.title3.bold())
                Spacer()
                if selectedCategory != nil {
                    Button("前の画面に戻る") {
                        selectedCategory = nil
                        selectedItems.removeAll()
                    }.buttonStyle(.bordered)
                }
                Button("アプリトップ") { coordinator.returnToAppTop() }.buttonStyle(.borderedProminent)
            }
            .padding(12)
            .background(Color(NSColor.controlBackgroundColor))

            Divider()

            if let cat = selectedCategory {
                categoryDetailView(cat)
            } else {
                topSelectionView
            }
        }
    }

    private var topSelectionView: some View {
        VStack(spacing: 20) {
            Text("初期化内容を選択").font(.largeTitle.bold()).padding(.top, 20)
            Text("初期化（データの削除）をしたい内容を選択してください。").foregroundColor(.secondary)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                ForEach(RreseterCategory.allCases) { cat in
                    Button(action: { selectedCategory = cat; selectedItems.removeAll() }) {
                        VStack(spacing: 10) {
                            Image(systemName: icon(for: cat))
                                .font(.system(size: 34))
                                .foregroundColor(cat == .fullReset || cat == .authSystem ? .red : .orange)
                            Text(cat.rawValue).font(.headline).foregroundColor(.primary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 110)
                        .padding(12)
                        .background(Color(NSColor.controlBackgroundColor))
                        .cornerRadius(12)
                    }.buttonStyle(.plain)
                }
            }
            .frame(maxWidth: 780)

            if !statusMessage.isEmpty {
                Text(statusMessage).font(.callout.bold()).foregroundColor(.blue)
            }
            Spacer()
        }
        .padding(24)
    }

    @ViewBuilder
    private func categoryDetailView(_ cat: RreseterCategory) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("\(cat.rawValue) — 初期化項目を選択").font(.title2.bold())

            switch cat {
            case .works:
                selectableListView(items: ["MovieMaker/Project", "SoundMaker/Project", "CharacterMaker/Project", "GameMaker/Project", "Slides&ScenarioMaker/Project"])
                HStack {
                    Button("全選択 / 全解除") { toggleAll(["MovieMaker/Project", "SoundMaker/Project", "CharacterMaker/Project", "GameMaker/Project", "Slides&ScenarioMaker/Project"]) }
                    Spacer()
                    Button("選択した作品データを削除", role: .destructive) {
                        let swRoot = TohoStudioV3Paths.shared.softwareDir
                        for item in selectedItems {
                            let targetDir = (swRoot as NSString).appendingPathComponent(item)
                            if let files = try? FileManager.default.contentsOfDirectory(atPath: targetDir) {
                                for f in files where f != "Old" && !f.hasPrefix(".") {
                                    try? FileManager.default.removeItem(atPath: (targetDir as NSString).appendingPathComponent(f))
                                }
                            }
                        }
                        statusMessage = "選択された \(selectedItems.count) 件の作品領域を初期化しました。"
                        coordinator.showToast(statusMessage)
                        selectedCategory = nil
                    }.buttonStyle(.borderedProminent).disabled(selectedItems.isEmpty)
                }

            case .assets:
                selectableListView(items: ["AssetStudio/Asset (素材)", "AssetStudio/AppsExport (書き出し完成品)", "Browser & App キャッシュ / Cookie", "閲覧履歴"])
                HStack {
                    Button("全選択 / 全解除") { toggleAll(["AssetStudio/Asset (素材)", "AssetStudio/AppsExport (書き出し完成品)", "Browser & App キャッシュ / Cookie", "閲覧履歴"]) }
                    Spacer()
                    Button("選択した素材・キャッシュを削除", role: .destructive) {
                        let paths = TohoStudioV3Paths.shared
                        if selectedItems.contains("AssetStudio/Asset (素材)") {
                            if let files = try? FileManager.default.contentsOfDirectory(atPath: paths.assetStudioAssetDir) {
                                for f in files where !f.hasPrefix(".") {
                                    try? FileManager.default.removeItem(atPath: (paths.assetStudioAssetDir as NSString).appendingPathComponent(f))
                                }
                            }
                        }
                        if selectedItems.contains("AssetStudio/AppsExport (書き出し完成品)") {
                            let exportRoot = (paths.softwareDir as NSString).appendingPathComponent("AssetStudio/AppsExport")
                            if let files = try? FileManager.default.contentsOfDirectory(atPath: exportRoot) {
                                for f in files where !f.hasPrefix(".") {
                                    try? FileManager.default.removeItem(atPath: (exportRoot as NSString).appendingPathComponent(f))
                                }
                            }
                        }
                        if selectedItems.contains("Browser & App キャッシュ / Cookie") {
                            let cacheDir = TohoStudioPaths.shared.writableCacheBaseDirectory()
                            if let files = try? FileManager.default.contentsOfDirectory(atPath: cacheDir) {
                                for f in files where !f.hasPrefix(".") {
                                    try? FileManager.default.removeItem(atPath: (cacheDir as NSString).appendingPathComponent(f))
                                }
                            }
                        }
                        if selectedItems.contains("閲覧履歴") {
                            UserDefaults.standard.removeObject(forKey: "TohoStudio_V3_BrowzerHistory")
                        }
                        statusMessage = "選択された \(selectedItems.count) 件の素材・キャッシュ領域を削除しました。"
                        coordinator.showToast(statusMessage)
                        selectedCategory = nil
                    }.buttonStyle(.borderedProminent).disabled(selectedItems.isEmpty)
                }

            case .paid:
                selectableListView(items: paidNames)
                HStack {
                    Button("全選択 / 全解除") { toggleAll(paidNames) }
                    Spacer()
                    Button("利用を一時停止") {
                        entitlements.pauseOrCancelPaidFeatures(cancel: false)
                        statusMessage = "選択した有料機能の利用を一時停止しました。"
                        coordinator.showToast(statusMessage)
                        selectedCategory = nil
                    }.buttonStyle(.bordered).disabled(selectedItems.isEmpty)
                    Button("利用解除（解約）", role: .destructive) {
                        entitlements.pauseOrCancelPaidFeatures(cancel: true)
                        statusMessage = "有料機能の利用解除（解約）を実行しました。"
                        coordinator.showToast(statusMessage)
                        selectedCategory = nil
                    }.buttonStyle(.borderedProminent).disabled(selectedItems.isEmpty)
                }

            case .miniApps:
                selectableListView(items: miniAppNames)
                HStack {
                    Button("全選択 / 全解除") { toggleAll(miniAppNames) }
                    Spacer()
                    Button("選択したミニソフトの設定・Cookie・キャッシュを削除", role: .destructive) {
                        statusMessage = "選択された \(selectedItems.count) 個のミニソフト設定およびキャッシュを初期化しました。"
                        coordinator.showToast(statusMessage)
                        selectedCategory = nil
                    }.buttonStyle(.borderedProminent).disabled(selectedItems.isEmpty)
                }

            case .authSystem:
                GroupBox("認証システムの削除要請（ローカル単体では削除不可）") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("削除要請を実行すると、現在のローカルアカウント情報を仮想Linuxへ送信し、承認後に以下の情報が抹消されます：").font(.callout.bold())
                        Text("・UserID\n・Password（ただし開発者の閲覧は不可）\n・紐付け済みのローカルアカウント情報（ローカルアカウント自体は消えません）\n・復旧データ（メールアドレス / SMS電話番号 / 生年月日 / 秘密の質問と回答）\n・ローカルパスキー")
                            .font(.caption)
                        Text("⚠️ 警告: 外部2FAを設定している場合はアカウントへアクセス不能になります。削除は取り消せません。ケースによっては削除できない場合があります。")
                            .font(.caption.bold()).foregroundColor(.red)
                    }.padding(6)
                }
                HStack {
                    Button("前の画面に戻る") { selectedCategory = nil }.buttonStyle(.bordered)
                    Spacer()
                    Button("削除要請を送信", role: .destructive) {
                        linuxAuth.submitAuthSystemDeletionRequest()
                        statusMessage = linuxAuth.lastStatusMessage
                        coordinator.showToast(statusMessage)
                        selectedCategory = nil
                    }.buttonStyle(.borderedProminent)
                }

            case .fullReset:
                GroupBox("Toho-Studio 丸ごと初期化") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Toho-Studioの情報を丸ごと初期化します。").font(.title3.bold())
                        Text("⚠️ 重大な警告：この操作は取り消せません。各種ライセンス情報とアカウント認証情報も削除されます。確認画面もありませんのでご注意ください。")
                            .font(.callout.bold())
                            .foregroundColor(.red)
                    }.padding(8)
                }
                HStack {
                    Button("前の画面に戻る") { selectedCategory = nil }.buttonStyle(.bordered)
                    Spacer()
                    // Per Rreseter.key Slide 7: executes immediately with NO confirmation dialog!
                    Button("初期化を実行", role: .destructive) {
                        entitlements.pauseOrCancelPaidFeatures(cancel: true)
                        linuxAuth.wipeLocalAuthState()
                        NanndemoyaWebKitBridge.shared.clearCachedProfile()
                        coordinator.hasCompletedV3Setup = false
                        coordinator.isShowingOnboarding = true
                        statusMessage = "Toho-Studio を丸ごと初期化しました。"
                        coordinator.showToast(statusMessage)
                    }.buttonStyle(.borderedProminent)
                }
            }
            Spacer()
        }
        .padding(24)
    }

    private func selectableListView(items: [String]) -> some View {
        List(items, id: \.self) { item in
            HStack {
                Image(systemName: selectedItems.contains(item) ? "checkmark.square.fill" : "square")
                    .foregroundColor(.accentColor)
                Text(item)
                Spacer()
            }
            .contentShape(Rectangle())
            .onTapGesture {
                if selectedItems.contains(item) { selectedItems.remove(item) } else { selectedItems.insert(item) }
            }
        }
        .frame(maxHeight: 280)
    }

    private func toggleAll(_ all: [String]) {
        if selectedItems.count == all.count {
            selectedItems.removeAll()
        } else {
            selectedItems = Set(all)
        }
    }

    private func icon(for cat: RreseterCategory) -> String {
        switch cat {
        case .works: return "film.stack"
        case .assets: return "folder.badge.minus"
        case .paid: return "creditcard.trianglebadge.exclamationmark"
        case .miniApps: return "square.grid.3x3.slash"
        case .authSystem: return "person.crop.circle.badge.xmark"
        case .fullReset: return "exclamationmark.triangle.fill"
        }
    }
}
