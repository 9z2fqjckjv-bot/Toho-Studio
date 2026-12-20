import Foundation

// MARK: - AssetStudio 外部フォルダ一括取り込みサービス

/// 同名のファイル・フォルダがすでに素材スタジオ内に存在する場合の挙動
public enum AssetStudioImportConflictPolicy: String, CaseIterable, Identifiable, Sendable {
    case rename = "自動リネーム"
    case overwrite = "上書き"
    case skip = "スキップ"

    public var id: String { rawValue }
}

/// フォルダ／ファイル取り込みの実行オプション
public struct AssetStudioImportOptions: Sendable {
    public var conflictPolicy: AssetStudioImportConflictPolicy
    public var skipHiddenFiles: Bool
    public var preserveFolderHierarchy: Bool

    public init(
        conflictPolicy: AssetStudioImportConflictPolicy = .rename,
        skipHiddenFiles: Bool = true,
        preserveFolderHierarchy: Bool = true
    ) {
        self.conflictPolicy = conflictPolicy
        self.skipHiddenFiles = skipHiddenFiles
        self.preserveFolderHierarchy = preserveFolderHierarchy
    }
}

/// 取り込み処理の結果サマリ
public struct AssetStudioImportResult: Equatable, Sendable {
    public let importedFilesCount: Int
    public let importedFoldersCount: Int
    public let skippedCount: Int
    public let failedItems: [String]
    public let importedRootNames: [String]
    public let importedFilePaths: [String]
    public let totalBytes: Int64

    public init(
        importedFilesCount: Int,
        importedFoldersCount: Int,
        skippedCount: Int,
        failedItems: [String],
        importedRootNames: [String],
        importedFilePaths: [String],
        totalBytes: Int64
    ) {
        self.importedFilesCount = importedFilesCount
        self.importedFoldersCount = importedFoldersCount
        self.skippedCount = skippedCount
        self.failedItems = failedItems
        self.importedRootNames = importedRootNames
        self.importedFilePaths = importedFilePaths
        self.totalBytes = totalBytes
    }

    public var summaryMessage: String {
        var parts: [String] = []
        if importedFoldersCount > 0 {
            parts.append("\(importedFoldersCount) フォルダ")
        }
        parts.append("\(importedFilesCount) ファイル")
        var msg = "\(parts.joined(separator: "・"))を素材スタジオへ取り込みました"
        if skippedCount > 0 {
            msg += "（スキップ: \(skippedCount) 件）"
        }
        if !failedItems.isEmpty {
            msg += "（失敗: \(failedItems.count) 件）"
        }
        return msg
    }
}

/// 外部のファイルやフォルダを階層構造ごと `AssetStudio/Asset` へ安全に取り込むサービス
public enum AssetStudioFolderImportService {
    /// 指定されたURL群（ファイル・フォルダ混在可）を `destinationRoot` へ取り込む
    public static func importItems(
        urls: [URL],
        into destinationRoot: String,
        options: AssetStudioImportOptions = AssetStudioImportOptions(),
        fileManager: FileManager = .default
    ) -> AssetStudioImportResult {
        var importedFiles = 0
        var importedFolders = 0
        var skipped = 0
        var failed: [String] = []
        var rootNames: [String] = []
        var importedPaths: [String] = []
        var totalBytes: Int64 = 0

        let standardizedDestRoot = URL(fileURLWithPath: destinationRoot).standardizedFileURL.path
        do {
            try fileManager.createDirectory(atPath: standardizedDestRoot, withIntermediateDirectories: true)
        } catch {
            return AssetStudioImportResult(
                importedFilesCount: 0,
                importedFoldersCount: 0,
                skippedCount: 0,
                failedItems: ["保存先フォルダを作成できませんでした: \(error.localizedDescription)"],
                importedRootNames: [],
                importedFilePaths: [],
                totalBytes: 0
            )
        }

        for rawURL in urls {
            let didAccessSecurityScoped = rawURL.startAccessingSecurityScopedResource()
            defer {
                if didAccessSecurityScoped {
                    rawURL.stopAccessingSecurityScopedResource()
                }
            }

            let sourceURL = rawURL.standardizedFileURL
            let sourcePath = sourceURL.path
            var isDir: ObjCBool = false

            guard fileManager.fileExists(atPath: sourcePath, isDirectory: &isDir) else {
                failed.append("存在しません: \(sourceURL.lastPathComponent)")
                continue
            }

            // 自己再帰コピーの防止（保存先自身、または保存先を内包する親フォルダの取り込みを拒否）
            if isDir.boolValue && isSameOrAncestor(path: sourcePath, of: standardizedDestRoot) {
                failed.append("保存先を含むフォルダは取り込めません: \(sourceURL.lastPathComponent)")
                continue
            }

            if isDir.boolValue {
                if options.preserveFolderHierarchy {
                    guard let targetFolderPath = resolveDestinationPath(
                        forName: sourceURL.lastPathComponent,
                        in: standardizedDestRoot,
                        isDirectory: true,
                        policy: options.conflictPolicy,
                        fileManager: fileManager
                    ) else {
                        skipped += 1
                        continue
                    }

                    let targetFolderName = (targetFolderPath as NSString).lastPathComponent
                    if options.conflictPolicy == .overwrite && fileManager.fileExists(atPath: targetFolderPath) {
                        try? fileManager.removeItem(atPath: targetFolderPath)
                    }

                    do {
                        try fileManager.createDirectory(atPath: targetFolderPath, withIntermediateDirectories: true)
                        importedFolders += 1
                        if !rootNames.contains(targetFolderName) {
                            rootNames.append(targetFolderName)
                        }
                        copyDirectoryContents(
                            from: sourcePath,
                            to: targetFolderPath,
                            options: options,
                            fileManager: fileManager,
                            importedFiles: &importedFiles,
                            skipped: &skipped,
                            failed: &failed,
                            importedPaths: &importedPaths,
                            totalBytes: &totalBytes
                        )
                    } catch {
                        failed.append("\(sourceURL.lastPathComponent): \(error.localizedDescription)")
                    }
                } else {
                    // フラット取り込み（フォルダ構造を解除し、配下の全ファイルを保存先直下へコピー）
                    importedFolders += 1
                    copyDirectoryFlattened(
                        from: sourcePath,
                        to: standardizedDestRoot,
                        options: options,
                        fileManager: fileManager,
                        importedFiles: &importedFiles,
                        skipped: &skipped,
                        failed: &failed,
                        importedPaths: &importedPaths,
                        totalBytes: &totalBytes
                    )
                }
            } else {
                if options.skipHiddenFiles && isHiddenComponent(sourceURL.lastPathComponent) {
                    skipped += 1
                    continue
                }
                copySingleFile(
                    from: sourcePath,
                    intoDir: standardizedDestRoot,
                    conflictPolicy: options.conflictPolicy,
                    fileManager: fileManager,
                    importedFiles: &importedFiles,
                    skipped: &skipped,
                    failed: &failed,
                    importedPaths: &importedPaths,
                    totalBytes: &totalBytes
                )
            }
        }

        return AssetStudioImportResult(
            importedFilesCount: importedFiles,
            importedFoldersCount: importedFolders,
            skippedCount: skipped,
            failedItems: failed,
            importedRootNames: rootNames,
            importedFilePaths: importedPaths,
            totalBytes: totalBytes
        )
    }

    /// `rootDir` 直下に存在する取り込み済みフォルダ名の一覧を返す（隠しフォルダ除外・ソート済み）
    public static func listTopLevelFolders(
        in rootDir: String,
        fileManager: FileManager = .default
    ) -> [String] {
        guard let items = try? fileManager.contentsOfDirectory(atPath: rootDir) else {
            return []
        }
        var folders: [String] = []
        for item in items {
            if isHiddenComponent(item) { continue }
            let full = (rootDir as NSString).appendingPathComponent(item)
            var isDir: ObjCBool = false
            if fileManager.fileExists(atPath: full, isDirectory: &isDir), isDir.boolValue {
                folders.append(item)
            }
        }
        return folders.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// 重複回避用のユニークパスを解決する（スキップ時は `nil`）
    public static func resolveDestinationPath(
        forName name: String,
        in directory: String,
        isDirectory: Bool,
        policy: AssetStudioImportConflictPolicy,
        fileManager: FileManager = .default
    ) -> String? {
        let initial = (directory as NSString).appendingPathComponent(name)
        guard fileManager.fileExists(atPath: initial) else {
            return initial
        }

        switch policy {
        case .skip:
            return nil
        case .overwrite:
            return initial
        case .rename:
            let nsName = name as NSString
            let ext = isDirectory ? "" : nsName.pathExtension
            let base = isDirectory ? name : nsName.deletingPathExtension
            var counter = 2
            while true {
                let candidateName: String
                if !ext.isEmpty {
                    candidateName = "\(base) (\(counter)).\(ext)"
                } else {
                    candidateName = "\(base) (\(counter))"
                }
                let candidatePath = (directory as NSString).appendingPathComponent(candidateName)
                if !fileManager.fileExists(atPath: candidatePath) {
                    return candidatePath
                }
                counter += 1
            }
        }
    }

    // MARK: - Private Helpers

    private static func isSameOrAncestor(path candidate: String, of target: String) -> Bool {
        let cleanCandidate = candidate.hasSuffix("/") && candidate.count > 1 ? String(candidate.dropLast()) : candidate
        let cleanTarget = target.hasSuffix("/") && target.count > 1 ? String(target.dropLast()) : target
        if cleanCandidate == cleanTarget { return true }
        let prefix = cleanCandidate == "/" ? "/" : cleanCandidate + "/"
        return cleanTarget.hasPrefix(prefix)
    }

    private static func isHiddenComponent(_ name: String) -> Bool {
        name.hasPrefix(".") || name == "__MACOSX" || name == "__pycache__"
    }

    private static func copyDirectoryContents(
        from sourceDir: String,
        to destDir: String,
        options: AssetStudioImportOptions,
        fileManager: FileManager,
        importedFiles: inout Int,
        skipped: inout Int,
        failed: inout [String],
        importedPaths: inout [String],
        totalBytes: inout Int64
    ) {
        guard let children = try? fileManager.contentsOfDirectory(atPath: sourceDir) else {
            failed.append("フォルダを読み取れません: \((sourceDir as NSString).lastPathComponent)")
            return
        }

        for child in children.sorted() {
            if options.skipHiddenFiles && isHiddenComponent(child) {
                skipped += 1
                continue
            }

            let srcChild = (sourceDir as NSString).appendingPathComponent(child)
            let dstChild = (destDir as NSString).appendingPathComponent(child)
            var isDir: ObjCBool = false
            guard fileManager.fileExists(atPath: srcChild, isDirectory: &isDir) else { continue }

            if isDir.boolValue {
                do {
                    try fileManager.createDirectory(atPath: dstChild, withIntermediateDirectories: true)
                    copyDirectoryContents(
                        from: srcChild,
                        to: dstChild,
                        options: options,
                        fileManager: fileManager,
                        importedFiles: &importedFiles,
                        skipped: &skipped,
                        failed: &failed,
                        importedPaths: &importedPaths,
                        totalBytes: &totalBytes
                    )
                } catch {
                    failed.append("\(child): \(error.localizedDescription)")
                }
            } else {
                copySingleFile(
                    from: srcChild,
                    intoDir: destDir,
                    conflictPolicy: options.conflictPolicy,
                    fileManager: fileManager,
                    importedFiles: &importedFiles,
                    skipped: &skipped,
                    failed: &failed,
                    importedPaths: &importedPaths,
                    totalBytes: &totalBytes
                )
            }
        }
    }

    private static func copyDirectoryFlattened(
        from sourceDir: String,
        to destDir: String,
        options: AssetStudioImportOptions,
        fileManager: FileManager,
        importedFiles: inout Int,
        skipped: inout Int,
        failed: inout [String],
        importedPaths: inout [String],
        totalBytes: inout Int64
    ) {
        guard let children = try? fileManager.contentsOfDirectory(atPath: sourceDir) else {
            failed.append("フォルダを読み取れません: \((sourceDir as NSString).lastPathComponent)")
            return
        }

        for child in children.sorted() {
            if options.skipHiddenFiles && isHiddenComponent(child) {
                skipped += 1
                continue
            }

            let srcChild = (sourceDir as NSString).appendingPathComponent(child)
            var isDir: ObjCBool = false
            guard fileManager.fileExists(atPath: srcChild, isDirectory: &isDir) else { continue }

            if isDir.boolValue {
                copyDirectoryFlattened(
                    from: srcChild,
                    to: destDir,
                    options: options,
                    fileManager: fileManager,
                    importedFiles: &importedFiles,
                    skipped: &skipped,
                    failed: &failed,
                    importedPaths: &importedPaths,
                    totalBytes: &totalBytes
                )
            } else {
                copySingleFile(
                    from: srcChild,
                    intoDir: destDir,
                    conflictPolicy: options.conflictPolicy,
                    fileManager: fileManager,
                    importedFiles: &importedFiles,
                    skipped: &skipped,
                    failed: &failed,
                    importedPaths: &importedPaths,
                    totalBytes: &totalBytes
                )
            }
        }
    }

    private static func copySingleFile(
        from sourcePath: String,
        intoDir destDir: String,
        conflictPolicy: AssetStudioImportConflictPolicy,
        fileManager: FileManager,
        importedFiles: inout Int,
        skipped: inout Int,
        failed: inout [String],
        importedPaths: inout [String],
        totalBytes: inout Int64
    ) {
        let fileName = (sourcePath as NSString).lastPathComponent
        guard let targetPath = resolveDestinationPath(
            forName: fileName,
            in: destDir,
            isDirectory: false,
            policy: conflictPolicy,
            fileManager: fileManager
        ) else {
            skipped += 1
            return
        }

        do {
            if conflictPolicy == .overwrite && fileManager.fileExists(atPath: targetPath) {
                try fileManager.removeItem(atPath: targetPath)
            }
            try fileManager.copyItem(atPath: sourcePath, toPath: targetPath)
            importedFiles += 1
            importedPaths.append(targetPath)
            if let attrs = try? fileManager.attributesOfItem(atPath: targetPath),
               let size = (attrs[.size] as? NSNumber)?.int64Value {
                totalBytes += size
            }
        } catch {
            failed.append("\(fileName): \(error.localizedDescription)")
        }
    }
}
