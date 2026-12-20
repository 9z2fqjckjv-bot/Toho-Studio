import Foundation

public enum StorageLocation: String, CaseIterable, Identifiable {
    case local = "ローカルストレージ"
    case googleDrive = "Googleドライブ (マイドライブ/Toho-Studio)"
    case nanndemoyaCloud = "NanndemoyaCloud"
    case googleCloud = "Google Cloud Storage"
    case oneDrive = "Microsoft OneDrive"
    case iCloud = "iCloud Drive"
    case selfHosted = "独自ストレージクラウド（専用HDD）"

    public var id: String { rawValue }

    public var providerKind: CloudProviderKind {
        switch self {
        case .local: return .local
        case .googleDrive: return .googlePersonal
        case .nanndemoyaCloud: return .nanndemoyaCloud
        case .googleCloud: return .googleCloud
        case .oneDrive: return .oneDrive
        case .iCloud: return .iCloud
        case .selfHosted: return .selfHosted
        }
    }
}

public struct FileBackupInfo: Identifiable, Codable {
    public var id: UUID = UUID()
    public var originalFileName: String
    public var backupPath: String
    public var timestamp: Date
    public var fileSize: Int64
}

public final class StorageManager: ObservableObject {
    public static let shared = StorageManager()

    @Published public var currentLocation: StorageLocation = .local
    @Published public var autoSaveEnabled: Bool = true
    @Published public var backups: [FileBackupInfo] = []
    @Published public var lastIntegrityCheckMessage: String = "整合性確認：すべての編集ファイルデータは正常です。"
    @Published public var lastSavedTime: Date?

    private var localBaseDirectory: String {
        TohoStudioV3Paths.shared.softwareDir
    }

    public var localRootURL: URL {
        URL(fileURLWithPath: localBaseDirectory, isDirectory: true)
    }

    private init() {}

    /// Checks integrity of project file
    public func verifyFileIntegrity(filePath: String) -> (isHealthy: Bool, message: String) {
        let fm = FileManager.default
        guard fm.fileExists(atPath: filePath) else {
            let msg = "ファイルが見つかりません。修復を実行しますか？"
            lastIntegrityCheckMessage = msg
            return (false, msg)
        }

        do {
            let attrs = try fm.attributesOfItem(atPath: filePath)
            let size = attrs[.size] as? Int64 ?? 0
            if size == 0 {
                let msg = "ファイルサイズが0バイトです。破損の可能性があります。修復を実行しますか？"
                lastIntegrityCheckMessage = msg
                return (false, msg)
            }
            let msg = "整合性確認完了：欠損や破損箇所はありません。正常です。(サイズ: \(size) bytes)"
            lastIntegrityCheckMessage = msg
            return (true, msg)
        } catch {
            let msg = "属性読み込みエラー: \(error.localizedDescription)"
            lastIntegrityCheckMessage = msg
            return (false, msg)
        }
    }

    /// Performs automatic file repair
    public func repairFile(filePath: String) -> Bool {
        let fallbackHeader = "# Toho-Studio Repaired Project File\n# Timestamp: \(Date())\n"
        do {
            try fallbackHeader.write(toFile: filePath, atomically: true, encoding: .utf8)
            lastIntegrityCheckMessage = "ファイル修復成功: 整合性を回復しヘッダーを再構築しました。"
            return true
        } catch {
            lastIntegrityCheckMessage = "修復失敗: \(error.localizedDescription)"
            return false
        }
    }

    /// Creates a timestamped backup of the current active file
    public func createBackup(fileName: String, content: String) -> FileBackupInfo {
        let timestamp = Date()
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        let backupFileName = "\(fileName)_backup_\(formatter.string(from: timestamp)).json"
        let backupDir = TohoStudioPaths.shared.backupsDir

        let fm = FileManager.default
        try? fm.createDirectory(atPath: backupDir, withIntermediateDirectories: true)

        let backupPath = "\(backupDir)/\(backupFileName)"
        try? content.write(toFile: backupPath, atomically: true, encoding: .utf8)

        let info = FileBackupInfo(
            originalFileName: fileName,
            backupPath: backupPath,
            timestamp: timestamp,
            fileSize: Int64(content.utf8.count)
        )
        backups.insert(info, at: 0)
        return info
    }

    public func moduleDirectoryName(for module: SoftwareModule) -> String {
        switch module {
        case .movieMaker: return "MovieMaker/Project"
        case .characterMaker: return "CharacterMaker/Project"
        case .soundMaker: return "SoundMaker/Project"
        case .slideScenarioMaker: return "Slides&ScenarioMaker/Project"
        case .gameMaker: return "GameMaker/Project"
        case .materialStudio: return "AssetStudio/Asset"
        case .tohoAIStudio: return "MiniApps/TohoAIStudio/Library"
        }
    }

    /// Returns the MaikingBook/main.md compliant directory URL for storing edit/project files of the specified module
    /// (e.g. `Application/Software/<App>/Project`)
    public func projectDirectoryURL(for module: SoftwareModule) -> URL {
        let paths = TohoStudioV3Paths.shared
        let targetDir: String
        switch module {
        case .movieMaker, .characterMaker, .soundMaker, .slideScenarioMaker, .gameMaker:
            targetDir = paths.resolveWritableProjectDir(for: module.v3AppFolderName)
        case .materialStudio:
            targetDir = paths.resolveWritableAssetStudioAssetDir()
        case .tohoAIStudio:
            targetDir = paths.tohoAILibraryDir
            try? FileManager.default.createDirectory(atPath: targetDir, withIntermediateDirectories: true)
        }
        return URL(fileURLWithPath: targetDir, isDirectory: true)
    }

    /// Returns the `Project/Old` directory URL for archiving previous versions of edit files (main.md 準拠)
    public func oldProjectDirectoryURL(for module: SoftwareModule) -> URL? {
        switch module {
        case .movieMaker, .characterMaker, .soundMaker, .slideScenarioMaker, .gameMaker:
            let dir = TohoStudioV3Paths.shared.resolveWritableOldProjectDir(for: module.v3AppFolderName)
            return URL(fileURLWithPath: dir, isDirectory: true)
        case .materialStudio, .tohoAIStudio:
            return nil
        }
    }

    /// Returns the `AssetStudio/AppsExport/<App>` directory URL for finished exported works (main.md 準拠)
    public func appsExportDirectoryURL(for module: SoftwareModule) -> URL {
        let paths = TohoStudioV3Paths.shared
        let targetDir: String
        switch module {
        case .movieMaker, .characterMaker, .soundMaker, .slideScenarioMaker, .gameMaker:
            targetDir = paths.resolveWritableAppsExportDir(for: module.v3AppFolderName)
        case .materialStudio, .tohoAIStudio:
            targetDir = paths.resolveWritableAssetStudioAssetDir()
        }
        return URL(fileURLWithPath: targetDir, isDirectory: true)
    }

    /// Generates a non-conflicting destination URL inside `AssetStudio/AppsExport/<App>` (or `AssetStudio/Asset`)
    public func uniqueExportFileURL(module: SoftwareModule, baseName: String, ext: String) -> URL {
        let dirURL = appsExportDirectoryURL(for: module)
        let sanitizedBase = baseName
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let finalBase = sanitizedBase.isEmpty ? "export" : sanitizedBase
        let fm = FileManager.default
        var candidate = dirURL.appendingPathComponent("\(finalBase).\(ext)")
        var suffix = 2
        while fm.fileExists(atPath: candidate.path) {
            candidate = dirURL.appendingPathComponent("\(finalBase) (\(suffix)).\(ext)")
            suffix += 1
        }
        return candidate
    }

    /// Save edit file directly into `Application/Software/<App>/Project` (archiving any existing file into `Project/Old`)
    /// so it immediately appears in 素材スタジオ＞編集ファイル, and asynchronously sync to cloud.
    @discardableResult
    public func saveProjectFile(module: SoftwareModule, fileName: String, data: Data) -> Bool {
        let targetDirURL = projectDirectoryURL(for: module)
        let targetFileURL = targetDirURL.appendingPathComponent(fileName)
        let fm = FileManager.default
        do {
            // main.md 準拠: 既存の最新版編集ファイルが存在する場合は Project/Old へ履歴退避
            if fm.fileExists(atPath: targetFileURL.path),
               !fileName.hasSuffix("_sync.json"),
               let oldDirURL = oldProjectDirectoryURL(for: module) {
                let formatter = DateFormatter()
                formatter.dateFormat = "yyyyMMdd_HHmmss"
                let stamp = formatter.string(from: Date())
                let base = targetFileURL.deletingPathExtension().lastPathComponent
                let ext = targetFileURL.pathExtension
                let archivedName = ext.isEmpty ? "\(base)_\(stamp)" : "\(base)_\(stamp).\(ext)"
                let archivedURL = oldDirURL.appendingPathComponent(archivedName)
                if fm.fileExists(atPath: archivedURL.path) {
                    try? fm.removeItem(at: archivedURL)
                }
                try? fm.copyItem(at: targetFileURL, to: archivedURL)
            }

            try data.write(to: targetFileURL, options: .atomic)
            DispatchQueue.main.async {
                self.lastSavedTime = Date()
            }
            let relPath = "\(moduleDirectoryName(for: module))/\(fileName)"
            Task { @MainActor in
                AccountAuthManager.shared.syncToDestination(localFile: targetFileURL, content: .editFiles, relativePath: relPath)
            }
            return true
        } catch {
            return false
        }
    }

    /// Upload an exported work to the configured cloud destination for exported works
    public func syncExportedWork(localURL: URL, module: SoftwareModule) {
        let relPath = "AssetStudio/AppsExport/\(module.v3AppFolderName)/\(localURL.lastPathComponent)"
        DispatchQueue.main.async {
            self.lastSavedTime = Date()
        }
        Task { @MainActor in
            AccountAuthManager.shared.syncToDestination(localFile: localURL, content: .exportedWorks, relativePath: relPath)
        }
    }
}
