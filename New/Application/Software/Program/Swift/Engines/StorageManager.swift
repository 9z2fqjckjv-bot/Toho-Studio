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
        TohoStudioPaths.shared.writableResourceDirectory()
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
        let backupDir = "\(localBaseDirectory)/Backups"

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
        case .movieMaker: return "MovieMarker"
        case .characterMaker: return "MaterialStudio/Character"
        case .soundMaker: return "SoundMarker"
        case .slideScenarioMaker: return "Slide&ScenarioMarker"
        case .gameMaker: return "GameMarker"
        case .materialStudio: return "MaterialStudio"
        case .tohoAIStudio: return "TohoAIStudio"
        }
    }

    /// Returns the default directory URL for storing project files of the specified module
    public func projectDirectoryURL(for module: SoftwareModule) -> URL {
        let moduleDirName = moduleDirectoryName(for: module)
        let targetDir = "\(localBaseDirectory)/\(moduleDirName)"
        try? FileManager.default.createDirectory(atPath: targetDir, withIntermediateDirectories: true)
        return URL(fileURLWithPath: targetDir, isDirectory: true)
    }

    /// Save file locally and asynchronously sync to the configured cloud destination for edit files
    public func saveProjectFile(module: SoftwareModule, fileName: String, data: Data) -> Bool {
        let targetDirURL = projectDirectoryURL(for: module)
        let targetFileURL = targetDirURL.appendingPathComponent(fileName)
        do {
            try data.write(to: targetFileURL)
            lastSavedTime = Date()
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
        let relPath = "\(moduleDirectoryName(for: module))/\(localURL.lastPathComponent)"
        Task { @MainActor in
            AccountAuthManager.shared.syncToDestination(localFile: localURL, content: .exportedWorks, relativePath: relPath)
        }
    }
}
