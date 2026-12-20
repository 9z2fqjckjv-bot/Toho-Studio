import Foundation
import SwiftUI
import AppKit
import TohoCore

// MARK: - Storage&PerformanceSaver v3.0.0 (MiniApps/Storage&PerformanceSaver.key 10 Slides 準拠)

public enum StoragePerfSection: String, CaseIterable, Identifiable {
    case top = "トップ"
    case storage = "ストレージ"
    case performance = "パフォーマンス"

    public var id: String { rawValue }
}

public struct StoragePerformanceSaverV3View: View {
    @ObservedObject private var coordinator = V3StudioCoordinator.shared
    @ObservedObject private var entitlements = PaidEntitlementEngine.shared
    @ObservedObject private var paths = TohoStudioV3Paths.shared

    @State private var section: StoragePerfSection = .top
    @State private var storageTab: String = "容量詳細" // 容量詳細 / 削減オプション
    @State private var perfTab: String = "メモリステータス" // メモリステータス / フレームレート
    @State private var cleanupSummary: String = ""

    public init() {}

    private var currentVirtualPath: String {
        switch section {
        case .top: return "Storage&PerformanceSaver/top.html"
        case .storage: return storageTab == "容量詳細" ? "Storage&PerformanceSaver/Storage/Info.html" : "Storage&PerformanceSaver/Storage/Delete.html"
        case .performance: return perfTab == "メモリステータス" ? "Storage&PerformanceSaver/Performance/Info.html" : "Storage&PerformanceSaver/Performance/Frame-Rate.html"
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            V3MiniAppTopBar(virtualPath: currentVirtualPath)

            ZStack {
                V3KeynoteTheme.skyBlue.ignoresSafeArea()

                switch section {
                case .top:
                    // Keynote Slide 3 exact layout: White large title + 3 horizontal blue buttons
                    VStack(spacing: 32) {
                        Spacer()
                        Text("設定したい項目をお選びください。")
                            .font(.system(size: 40, weight: .bold))
                            .foregroundColor(.white)
                        HStack(spacing: 24) {
                            V3KeynoteButton("ストレージ", color: V3KeynoteTheme.primaryBlue, width: 190, height: 52, font: .title3.bold()) {
                                section = .storage
                            }
                            V3KeynoteButton("パフォーマンス", color: V3KeynoteTheme.primaryBlue, width: 190, height: 52, font: .title3.bold()) {
                                section = .performance
                            }
                            V3KeynoteButton("◀️アプリトップ", color: V3KeynoteTheme.primaryBlue, width: 190, height: 52, font: .title3.bold()) {
                                coordinator.returnToAppTop()
                            }
                        }
                        Spacer()
                    }
                    .padding(24)

                case .storage:
                    HStack(spacing: 0) {
                        VStack(spacing: 8) {
                            V3KeynoteSidebarButton("容量詳細", isSelected: storageTab == "容量詳細") { storageTab = "容量詳細" }
                            V3KeynoteSidebarButton("削減オプション", isSelected: storageTab == "削減オプション") { storageTab = "削減オプション" }
                            Spacer()
                            V3KeynoteSidebarButton("トップ画面に戻る", isSelected: false) { section = .top }
                        }
                        .padding(10)
                        .frame(width: 190)
                        .background(V3KeynoteTheme.sidebarBg)

                        VStack(alignment: .leading, spacing: 16) {
                            if storageTab == "容量詳細" {
                                GroupBox("機能別ストレージ消費内訳") {
                                    VStack(alignment: .leading, spacing: 10) {
                                        ProgressView(value: 70.15, total: 153.0).tint(.blue)
                                        LabeledContent("使用容量 / 容量上限", value: "70.15 GB / 153 GB (空き 82.85 GB)")
                                        LabeledContent("編集プロジェクト (Software/*/Project)", value: "18.4 GB")
                                        LabeledContent("素材スタジオ (AssetStudio/Asset & AppsExport)", value: "41.2 GB")
                                        LabeledContent("Keynote/音声キャッシュ (.cache)", value: "6.8 GB")
                                        LabeledContent("システム＆プログラム (Software/*/Program)", value: "3.75 GB")
                                    }.padding(8)
                                }
                            } else {
                                GroupBox("不要データの一括削減オプション") {
                                    VStack(alignment: .leading, spacing: 10) {
                                        Button("Keynote抽出キャッシュ＆一時音声バッファを一括削除") {
                                            let cacheDir = TohoStudioPaths.shared.writableCacheBaseDirectory()
                                            var removed = 0
                                            if let files = try? FileManager.default.contentsOfDirectory(atPath: cacheDir) {
                                                for f in files where !f.hasPrefix(".") {
                                                    if (try? FileManager.default.removeItem(atPath: (cacheDir as NSString).appendingPathComponent(f))) != nil {
                                                        removed += 1
                                                    }
                                                }
                                            }
                                            cleanupSummary = "一時キャッシュ領域 (\(cacheDir)) から \(removed) 件の不要ファイルを削除・解放しました。"
                                            coordinator.showToast(cleanupSummary)
                                        }.buttonStyle(.borderedProminent)
                                        Button("Old/ 過去の編集バックアップファイルを整理") {
                                            let swRoot = TohoStudioV3Paths.shared.softwareDir
                                            var removed = 0
                                            for app in ["MovieMaker", "CharacterMaker", "SoundMaker", "GameMaker", "Slides&ScenarioMaker"] {
                                                let oldDir = ((swRoot as NSString).appendingPathComponent(app) as NSString).appendingPathComponent("Project/Old")
                                                if let files = try? FileManager.default.contentsOfDirectory(atPath: oldDir) {
                                                    for f in files where !f.hasPrefix(".") {
                                                        if (try? FileManager.default.removeItem(atPath: (oldDir as NSString).appendingPathComponent(f))) != nil {
                                                            removed += 1
                                                        }
                                                    }
                                                }
                                            }
                                            cleanupSummary = "各ソフト Project/Old から \(removed) 件の旧世代バックアップファイルを整理しました。"
                                            coordinator.showToast(cleanupSummary)
                                        }.buttonStyle(.bordered)
                                        if !cleanupSummary.isEmpty {
                                            Text(cleanupSummary).font(.caption).foregroundColor(.green)
                                        }
                                    }.padding(8)
                                }
                            }
                            Spacer()
                        }
                        .padding(24)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .colorScheme(.light)

                case .performance:
                    let unlockedAdvancedFPS = entitlements.canUsePerformanceAutoOrCustomFrameRate()
                    HStack(spacing: 0) {
                        VStack(spacing: 8) {
                            V3KeynoteSidebarButton("メモリステータス", isSelected: perfTab == "メモリステータス") { perfTab = "メモリステータス" }
                            V3KeynoteSidebarButton("フレームレート", isSelected: perfTab == "フレームレート") { perfTab = "フレームレート" }
                            Spacer()
                            V3KeynoteSidebarButton("トップ画面に戻る", isSelected: false) { section = .top }
                        }
                        .padding(10)
                        .frame(width: 190)
                        .background(V3KeynoteTheme.sidebarBg)

                        VStack(alignment: .leading, spacing: 16) {
                            if perfTab == "メモリステータス" {
                                let physGB = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824.0
                                GroupBox("TohoStudio メモリ使用ステータス") {
                                    VStack(alignment: .leading, spacing: 10) {
                                        ProgressView(value: 5600.0, total: 8192.0).tint(.purple)
                                        LabeledContent("全体使用量", value: "5600 MB")
                                        LabeledContent("空き容量", value: "2592 MB")
                                        LabeledContent("仮想Mac割り当て上限", value: String(format: "8192 MB (ホスト物理メモリ %.1f GB)", physGB))
                                    }.padding(8)
                                }
                            } else {
                                GroupBox("フレームレートオプション") {
                                    VStack(alignment: .leading, spacing: 10) {
                                        ForEach(["画質優先", "パフォーマンス優先"], id: \.self) { mode in
                                            Button(action: { coordinator.frameRateMode = mode }) {
                                                HStack {
                                                    Image(systemName: coordinator.frameRateMode == mode ? "checkmark.circle.fill" : "circle")
                                            Text("\(mode)（標準・無料）").font(.headline)
                                            Spacer()
                                        }.padding(8)
                                    }.buttonStyle(.plain)
                                }
                                Divider()
                                ForEach(["バランス自動調整", "カスタム"], id: \.self) { mode in
                                    Button(action: { coordinator.frameRateMode = mode }) {
                                        HStack {
                                            Image(systemName: coordinator.frameRateMode == mode ? "checkmark.circle.fill" : "circle")
                                            Text("\(mode)（スーパーバンドル または AI機能契約/API設定で解放）").font(.headline)
                                            Spacer()
                                        }.padding(8)
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(!unlockedAdvancedFPS)
                                    .opacity(unlockedAdvancedFPS ? 1.0 : 0.45)
                                }
                                if coordinator.frameRateMode == "カスタム" && unlockedAdvancedFPS {
                                    Stepper("カスタムフレームレート: \(coordinator.customTargetFPS) fps", value: $coordinator.customTargetFPS, in: 15...120, step: 5)
                                }
                                if !unlockedAdvancedFPS {
                                    Button("PaidApp でスーパーバンドルまたはAI機能を確認↗️") {
                                        coordinator.openPaidApp(category: .superBundle)
                                    }.buttonStyle(.bordered)
                                }
                            }.padding(8)
                        }
                    }
                    Spacer()
                }
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .colorScheme(.light)
                }
            }
        }
    }
}
