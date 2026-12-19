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

    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                AppLogoView(size: 28, cornerRadius: 6)
                Text("Storage&PerformanceSaver v3.0.0").font(.title3.bold())
                Spacer()
                if section != .top {
                    Button("トップ画面に戻る") { section = .top }.buttonStyle(.bordered)
                }
                Button("◀️アプリトップ") { coordinator.returnToAppTop() }.buttonStyle(.borderedProminent)
            }
            .padding(12)
            .background(Color(NSColor.controlBackgroundColor))

            Divider()

            switch section {
            case .top:
                VStack(spacing: 24) {
                    Spacer()
                    Text("設定したい項目をお選びください。").font(.largeTitle.bold())
                    HStack(spacing: 20) {
                        Button(action: { section = .storage }) {
                            VStack(spacing: 12) {
                                Image(systemName: "externaldrive.fill").font(.system(size: 48)).foregroundColor(.blue)
                                Text("ストレージ").font(.title2.bold())
                                Text("容量詳細・キャッシュ＆不要データ一括削減").font(.caption).foregroundColor(.secondary)
                            }
                            .frame(width: 260, height: 180)
                            .background(Color(NSColor.controlBackgroundColor))
                            .cornerRadius(14)
                        }.buttonStyle(.plain)

                        Button(action: { section = .performance }) {
                            VStack(spacing: 12) {
                                Image(systemName: "gauge.with.dots.needle.67percent").font(.system(size: 48)).foregroundColor(.green)
                                Text("パフォーマンス").font(.title2.bold())
                                Text("メモリステータス・フレームレート設定").font(.caption).foregroundColor(.secondary)
                            }
                            .frame(width: 260, height: 180)
                            .background(Color(NSColor.controlBackgroundColor))
                            .cornerRadius(14)
                        }.buttonStyle(.plain)
                    }
                    Spacer()
                }
                .padding(24)

            case .storage:
                VStack(alignment: .leading, spacing: 16) {
                    Picker("ストレージ", selection: $storageTab) {
                        Text("容量詳細 (Storage/Info.html)").tag("容量詳細")
                        Text("削減オプション (Storage/Delete.html)").tag("削減オプション")
                    }.pickerStyle(.segmented).frame(maxWidth: 460)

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

            case .performance:
                let unlockedAdvancedFPS = entitlements.canUsePerformanceAutoOrCustomFrameRate()
                VStack(alignment: .leading, spacing: 16) {
                    Picker("パフォーマンス", selection: $perfTab) {
                        Text("メモリステータス (Performance/Info.html)").tag("メモリステータス")
                        Text("フレームレート (Performance/Frame-Rate.html)").tag("フレームレート")
                    }.pickerStyle(.segmented).frame(maxWidth: 480)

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
            }
        }
    }
}
