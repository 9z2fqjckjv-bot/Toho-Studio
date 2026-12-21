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
    @State private var pendingCleanupAction: String? = nil
    @State private var isShowingCleanupConfirm: Bool = false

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
                    // Keynote Slide 3 exact layout: High-contrast title + 3 horizontal blue buttons
                    VStack(spacing: 32) {
                        Spacer()
                        Text("設定したい項目をお選びください。")
                            .font(.system(size: 40, weight: .bold))
                            .foregroundColor(.black)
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
                                let disk = Self.measureDiskStatsGB(rootPath: paths.applicationRoot)
                                let projGB = Self.directorySizeGB(at: paths.movieMakerProjectDir)
                                    + Self.directorySizeGB(at: paths.characterMakerProjectDir)
                                    + Self.directorySizeGB(at: paths.soundMakerProjectDir)
                                    + Self.directorySizeGB(at: paths.gameMakerProjectDir)
                                    + Self.directorySizeGB(at: paths.slidesScenarioProjectDir)
                                let assetGB = Self.directorySizeGB(at: paths.assetStudioAssetDir)
                                    + Self.directorySizeGB(at: paths.assetStudioAppsExportDir)
                                let cacheGB = Self.directorySizeGB(at: TohoStudioPaths.shared.writableCacheBaseDirectory())
                                let sysGB = Self.directorySizeGB(at: paths.commonProgramDir)
                                GroupBox("機能別ストレージ消費内訳（実測値）") {
                                    VStack(alignment: .leading, spacing: 10) {
                                        ProgressView(value: min(disk.usedGB, disk.totalGB), total: max(1.0, disk.totalGB)).tint(.blue)
                                        LabeledContent("ボリューム使用容量 / 容量上限", value: String(format: "%.2f GB / %.2f GB (空き %.2f GB)", disk.usedGB, disk.totalGB, disk.freeGB))
                                        LabeledContent("編集プロジェクト (Software/*/Project)", value: String(format: "%.3f GB", projGB))
                                        LabeledContent("素材スタジオ (AssetStudio/Asset & AppsExport)", value: String(format: "%.3f GB", assetGB))
                                        LabeledContent("Keynote/音声キャッシュ (.cache)", value: String(format: "%.3f GB", cacheGB))
                                        LabeledContent("システム＆プログラム (Software/Program)", value: String(format: "%.3f GB", sysGB))
                                    }.padding(8)
                                }
                            } else {
                                let cacheGB = Self.directorySizeGB(at: TohoStudioPaths.shared.writableCacheBaseDirectory())
                                GroupBox("不要データの一括削減オプション") {
                                    VStack(alignment: .leading, spacing: 10) {
                                        Text(String(format: "現在のキャッシュ使用量: %.3f GB", cacheGB))
                                            .font(.caption).foregroundColor(.secondary)
                                        Button("Keynote抽出キャッシュ＆一時音声バッファを一括削除") {
                                            pendingCleanupAction = "cache"
                                            isShowingCleanupConfirm = true
                                        }.buttonStyle(.borderedProminent)
                                        Button("Old/ 過去の編集バックアップファイルを整理") {
                                            pendingCleanupAction = "old"
                                            isShowingCleanupConfirm = true
                                        }.buttonStyle(.bordered)
                                        if !cleanupSummary.isEmpty {
                                            Text(cleanupSummary).font(.caption).foregroundColor(Color(red: 0.0, green: 0.45, blue: 0.12))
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
                                let physMB = Double(ProcessInfo.processInfo.physicalMemory) / 1_048_576.0
                                let usedMB = Self.measureResidentMemoryMB()
                                let freeMB = max(0, physMB - usedMB)
                                GroupBox("TohoStudio メモリ使用ステータス（実測値）") {
                                    VStack(alignment: .leading, spacing: 10) {
                                        ProgressView(value: min(usedMB, physMB), total: max(1.0, physMB)).tint(.purple)
                                        LabeledContent("アプリ常駐メモリ使用量", value: String(format: "%.1f MB", usedMB))
                                        LabeledContent("利用可能目安", value: String(format: "%.0f MB", freeMB))
                                        LabeledContent("物理メモリ上限", value: String(format: "%.0f MB (%.1f GB)", physMB, physMB / 1024.0))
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
        .alert("データ削除の確認", isPresented: $isShowingCleanupConfirm) {
            Button("キャンセル", role: .cancel) { pendingCleanupAction = nil }
            Button("削除を実行", role: .destructive) {
                executePendingCleanup()
            }
        } message: {
            Text(pendingCleanupAction == "cache"
                 ? "Keynote抽出キャッシュおよび一時音声バッファを削除します。よろしいですか？"
                 : "各内蔵ソフトの Project/Old 内にある旧世代バックアップファイルを削除します。よろしいですか？")
        }
    }

    private func executePendingCleanup() {
        defer { pendingCleanupAction = nil }
        if pendingCleanupAction == "cache" {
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
        } else if pendingCleanupAction == "old" {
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
        }
    }

    private static func measureResidentMemoryMB() -> Double {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size) / 4
        let kerr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: 1) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }
        return kerr == KERN_SUCCESS ? Double(info.resident_size) / 1_048_576.0 : 0.0
    }

    private static func measureDiskStatsGB(rootPath: String) -> (usedGB: Double, totalGB: Double, freeGB: Double) {
        let url = URL(fileURLWithPath: rootPath)
        if let vals = try? url.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityKey]),
           let total = vals.volumeTotalCapacity, let avail = vals.volumeAvailableCapacity {
            let totalGB = Double(total) / 1_073_741_824.0
            let freeGB = Double(avail) / 1_073_741_824.0
            return (max(0, totalGB - freeGB), totalGB, freeGB)
        }
        return (0, 1, 1)
    }

    private static func directorySizeGB(at path: String) -> Double {
        let fm = FileManager.default
        guard fm.fileExists(atPath: path), let enumerator = fm.enumerator(atPath: path) else { return 0 }
        var totalBytes: Int64 = 0
        for case let rel as String in enumerator {
            let full = (path as NSString).appendingPathComponent(rel)
            if let attrs = try? fm.attributesOfItem(atPath: full), let sz = attrs[.size] as? Int64 {
                totalBytes += sz
            }
        }
        return Double(totalBytes) / 1_073_741_824.0
    }
}
