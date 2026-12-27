import Foundation
import AppKit

/// Toho-Studio v3.0.0 統一リソースパス解決エンジン
/// `New/Application` 配下の `Software/` と `Documents/` の厳密な棲み分けを管理する。
public final class TohoStudioV3Paths: ObservableObject {
    public static let shared = TohoStudioV3Paths()

    public static let defaultBasePath = (NSHomeDirectory() as NSString).appendingPathComponent("TohoStudio")
    public static let basePathDefaultsKey = "TohoStudioV3_ApplicationRoot"

    /// `/Volumes/Data` が未マウント・書き込み不可な環境でも確実に書き込めるフォールバックルート
    public static var fallbackApplicationRoot: String {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?.path
            ?? (NSHomeDirectory() as NSString).appendingPathComponent("Library/Application Support")
        return ((appSupport as NSString).appendingPathComponent("TohoStudio") as NSString)
            .appendingPathComponent("New/Application")
    }

    /// 指定パス（未作成なら存在する最寄りの親ディレクトリ）に書き込み権限があるか判定する
    public static func isPathWritable(_ path: String, fileManager: FileManager = .default) -> Bool {
        var current = URL(fileURLWithPath: path).standardizedFileURL.path
        while true {
            if fileManager.fileExists(atPath: current) {
                return fileManager.isWritableFile(atPath: current)
            }
            let parent = (current as NSString).deletingLastPathComponent
            if parent.isEmpty || parent == current {
                return false
            }
            current = parent
        }
    }

    /// `Application` フォルダのルートパス（例: `/.../New/Application`）
    @Published public var applicationRoot: String

    private init() {
        let fm = FileManager.default
        if let env = ProcessInfo.processInfo.environment["TOHOSTUDIO_APP_ROOT"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !env.isEmpty {
            self.applicationRoot = Self.normalize(env)
            return
        }
        if let baseEnv = ProcessInfo.processInfo.environment["TOHOSTUDIO_BASE_PATH"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !baseEnv.isEmpty {
            let newApp = (Self.normalize(baseEnv) as NSString).appendingPathComponent("New/Application")
            if fm.fileExists(atPath: newApp) {
                self.applicationRoot = newApp
                return
            }
            let directApp = (Self.normalize(baseEnv) as NSString).appendingPathComponent("Application")
            if fm.fileExists(atPath: directApp) {
                self.applicationRoot = directApp
                return
            }
        }
        if let saved = UserDefaults.standard.string(forKey: Self.basePathDefaultsKey),
           !saved.isEmpty,
           Self.isPathWritable(saved, fileManager: fm) {
            self.applicationRoot = Self.normalize(saved)
            return
        }
        if let customBase = UserDefaults.standard.string(forKey: TohoStudioPaths.basePathDefaultsKey),
           !customBase.isEmpty {
            let normCustom = Self.normalize(customBase)
            let directSoft = (normCustom as NSString).appendingPathComponent("Software")
            let candidateRoot = fm.fileExists(atPath: directSoft)
                ? normCustom
                : (normCustom as NSString).appendingPathComponent("New/Application")
            if Self.isPathWritable(candidateRoot, fileManager: fm) {
                self.applicationRoot = candidateRoot
                return
            }
        }

        // 実行バンドルまたはソースツリーから自動検出（書き込み可能な場合のみ採用）
        var candidate = Bundle.main.bundleURL.deletingLastPathComponent()
        for _ in 0..<8 {
            let soft = candidate.appendingPathComponent("Software").path
            let docs = candidate.appendingPathComponent("Documents").path
            if fm.fileExists(atPath: soft) && fm.fileExists(atPath: docs) && Self.isPathWritable(soft, fileManager: fm) {
                self.applicationRoot = candidate.path
                return
            }
            candidate = candidate.deletingLastPathComponent()
        }

        var sourceDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        for _ in 0..<8 {
            let soft = sourceDir.appendingPathComponent("Software").path
            let docs = sourceDir.appendingPathComponent("Documents").path
            if fm.fileExists(atPath: soft) && fm.fileExists(atPath: docs) && Self.isPathWritable(soft, fileManager: fm) {
                self.applicationRoot = sourceDir.path
                return
            }
            sourceDir = sourceDir.deletingLastPathComponent()
        }

        let defaultRoot = (Self.defaultBasePath as NSString).appendingPathComponent("New/Application")
        if Self.isPathWritable(defaultRoot, fileManager: fm) {
            self.applicationRoot = defaultRoot
        } else {
            self.applicationRoot = Self.fallbackApplicationRoot
        }
    }

    public static func normalize(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.count > 1 && s.hasSuffix("/") { s.removeLast() }
        return s.isEmpty ? defaultBasePath : s
    }

    public func updateApplicationRoot(_ path: String) {
        let normalized = Self.normalize(path)
        applicationRoot = normalized
        UserDefaults.standard.set(normalized, forKey: Self.basePathDefaultsKey)
        ensureStandardDirectoriesExist()
    }

    /// 素材スタジオの保存先 (`AssetStudio/Asset`) が書き込み可能であることを保証し、
    /// アクセス権エラーになる場合は自動的に書き込み可能なフォールバック先へ切り替えて返す。
    public func resolveWritableAssetStudioAssetDir(fileManager: FileManager = .default) -> String {
        resolveWritableSubdirectory(relativeToSoftware: "AssetStudio/Asset", fileManager: fileManager)
    }

    /// 各内蔵ソフトの編集ファイル保存先 (`Software/<App>/Project`) を書き込み可能な状態で返す (main.md 準拠)
    public func resolveWritableProjectDir(for appFolder: String, fileManager: FileManager = .default) -> String {
        resolveWritableSubdirectory(relativeToSoftware: "\(appFolder)/Project", fileManager: fileManager)
    }

    /// 各内蔵ソフトの過去編集ファイル保管先 (`Software/<App>/Project/Old`) を書き込み可能な状態で返す (main.md 準拠)
    public func resolveWritableOldProjectDir(for appFolder: String, fileManager: FileManager = .default) -> String {
        resolveWritableSubdirectory(relativeToSoftware: "\(appFolder)/Project/Old", fileManager: fileManager)
    }

    /// 各内蔵ソフトの書き出し作品保存先 (`Software/AssetStudio/AppsExport/<App>`) を書き込み可能な状態で返す (main.md 準拠)
    public func resolveWritableAppsExportDir(for appFolder: String, fileManager: FileManager = .default) -> String {
        resolveWritableSubdirectory(relativeToSoftware: "AssetStudio/AppsExport/\(appFolder)", fileManager: fileManager)
    }

    private func resolveWritableSubdirectory(relativeToSoftware: String, fileManager: FileManager = .default) -> String {
        let primary = (softwareDir as NSString).appendingPathComponent(relativeToSoftware)
        do {
            try fileManager.createDirectory(atPath: primary, withIntermediateDirectories: true)
            if fileManager.isWritableFile(atPath: primary) {
                return primary
            }
        } catch {
            // 書き込み権限がないためフォールバックへ移行
        }

        let fallbackRoot = Self.fallbackApplicationRoot
        let fallbackDir = ((fallbackRoot as NSString)
            .appendingPathComponent("Software") as NSString)
            .appendingPathComponent(relativeToSoftware)
        try? fileManager.createDirectory(atPath: fallbackDir, withIntermediateDirectories: true)
        DispatchQueue.main.async {
            if self.applicationRoot != fallbackRoot {
                self.updateApplicationRoot(fallbackRoot)
            }
        }
        return fallbackDir
    }

    // MARK: - Top-level Divisions (Software vs Documents)
    public var softwareDir: String { (applicationRoot as NSString).appendingPathComponent("Software") }
    public var documentsDir: String { (applicationRoot as NSString).appendingPathComponent("Documents") }

    // MARK: - Common Program
    public var commonProgramDir: String { (softwareDir as NSString).appendingPathComponent("Program") }
    public var commonPythonDir: String { (commonProgramDir as NSString).appendingPathComponent("Python") }
    public var commonCommandsDir: String { (commonProgramDir as NSString).appendingPathComponent("Command") }
    public var commonGCloudDir: String { (commonProgramDir as NSString).appendingPathComponent("Gcloud") }
    public var commonAppleScriptDir: String { (commonProgramDir as NSString).appendingPathComponent("AppleScript") }

    // MARK: - 6 Base Apps
    public func baseAppDir(_ folderName: String) -> String {
        (softwareDir as NSString).appendingPathComponent(folderName)
    }
    public func baseAppProgramsDir(_ folderName: String) -> String {
        (baseAppDir(folderName) as NSString).appendingPathComponent("Programs")
    }
    public func baseAppProjectDir(_ folderName: String) -> String {
        (baseAppDir(folderName) as NSString).appendingPathComponent("Project")
    }
    public func baseAppOldProjectDir(_ folderName: String) -> String {
        (baseAppProjectDir(folderName) as NSString).appendingPathComponent("Old")
    }

    public var movieMakerProjectDir: String { baseAppProjectDir("MovieMaker") }
    public var characterMakerProjectDir: String { baseAppProjectDir("CharacterMaker") }
    public var soundMakerProjectDir: String { baseAppProjectDir("SoundMaker") }
    public var gameMakerProjectDir: String { baseAppProjectDir("GameMaker") }
    public var slidesScenarioProjectDir: String { baseAppProjectDir("Slides&ScenarioMaker") }

    public var assetStudioDir: String { baseAppDir("AssetStudio") }
    public var assetStudioAssetDir: String { (assetStudioDir as NSString).appendingPathComponent("Asset") }
    public var assetStudioAppsExportDir: String { (assetStudioDir as NSString).appendingPathComponent("AppsExport") }
    public func appsExportDir(for appFolder: String) -> String {
        (assetStudioAppsExportDir as NSString).appendingPathComponent(appFolder)
    }

    // MARK: - PaidProgram
    public var paidProgramDir: String { (softwareDir as NSString).appendingPathComponent("PaidProgram") }
    public var paidProgramCodeDir: String { (paidProgramDir as NSString).appendingPathComponent("Program") }
    public var appExtensionDir: String { (paidProgramDir as NSString).appendingPathComponent("App_Extension") }

    // MARK: - MiniApps
    public var miniAppsDir: String { (softwareDir as NSString).appendingPathComponent("MiniApps") }
    public func miniAppDir(_ folderName: String) -> String {
        (miniAppsDir as NSString).appendingPathComponent(folderName)
    }

    public var tohoAIStudioDir: String { miniAppDir("TohoAIStudio") }
    public var tohoAIChatsDir: String { (tohoAIStudioDir as NSString).appendingPathComponent("Chats") }
    public var tohoAIMemoryDir: String { (tohoAIStudioDir as NSString).appendingPathComponent("Memory") }
    public var tohoAILibraryDir: String { (tohoAIStudioDir as NSString).appendingPathComponent("Library") }
    public var tohoAIProtocolDir: String { (tohoAIStudioDir as NSString).appendingPathComponent("Protocol") }

    public var storeAssetDir: String { (miniAppDir("Store") as NSString).appendingPathComponent("Asset") }
    public var storePurchasedDir: String { (storeAssetDir as NSString).appendingPathComponent("Purchased") }
    public var storeSellingDir: String { (storeAssetDir as NSString).appendingPathComponent("Selling") }

    public var gensokyoMapImagePath: String {
        let primary = (miniAppDir("Language&Area") as NSString).appendingPathComponent("Area/Regulation_of_expression/Gensokyo-maps/image.png")
        if FileManager.default.fileExists(atPath: primary) { return primary }
        return (documentsDir as NSString).appendingPathComponent("幻想郷マップ.jpeg")
    }

    // MARK: - Documents
    public var manualPath: String { (documentsDir as NSString).appendingPathComponent("取扱説明書.md") }
    public var notesPath: String { (documentsDir as NSString).appendingPathComponent("Notes.md") }
    public var helpsDir: String { (documentsDir as NSString).appendingPathComponent("Helps") }
    public var makingBookDir: String { (documentsDir as NSString).appendingPathComponent("MaikingBook") }
    public var referenceMaterialsDir: String { (documentsDir as NSString).appendingPathComponent("参考資料") }
    public var officialLogoPath: String {
        let docLogo = (documentsDir as NSString).appendingPathComponent("アプリケーションロゴ.png")
        if FileManager.default.fileExists(atPath: docLogo) { return docLogo }
        if let bundleLogo = TohoCoreResources.path(forResource: "app_logo", ofType: "png", inDirectory: "Resources") {
            return bundleLogo
        }
        return (commonProgramDir as NSString).appendingPathComponent("Swift/Resources/app_logo.png")
    }

    public var aquesTalkLibraryDir: String {
        let fm = FileManager.default
        let candidates = [
            (referenceMaterialsDir as NSString).appendingPathComponent("AquesTalkライブラリ"),
            ((applicationRoot as NSString).deletingLastPathComponent as NSString).appendingPathComponent("../Application/AquesTalk"),
            (Self.defaultBasePath as NSString).appendingPathComponent("Application/AquesTalk")
        ]
        for c in candidates {
            let std = (c as NSString).standardizingPath
            if fm.fileExists(atPath: std) { return std }
        }
        return (referenceMaterialsDir as NSString).appendingPathComponent("AquesTalkライブラリ")
    }

    /// ヘルプドキュメントのパスを NFD/NFC・旧サブフォルダ名差異を吸収して解決する
    public func resolveHelpDocument(relativePath: String) -> String? {
        let fm = FileManager.default
        let clean = relativePath
            .replacingOccurrences(of: "Application/Documents/", with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))

        let variants: [String] = [
            clean,
            clean.replacingOccurrences(of: "Guide/SetUp/account/", with: "Guide/SetUp/"),
            clean.precomposedStringWithCanonicalMapping,
            clean.decomposedStringWithCanonicalMapping,
            clean.replacingOccurrences(of: "Guide/SetUp/account/", with: "Guide/SetUp/").precomposedStringWithCanonicalMapping,
            clean.replacingOccurrences(of: "Guide/SetUp/account/", with: "Guide/SetUp/").decomposedStringWithCanonicalMapping
        ]
        for v in variants {
            let full = (documentsDir as NSString).appendingPathComponent(v)
            if fm.fileExists(atPath: full) { return full }
        }
        // ファイル名ベースフォールバック検索
        let targetName = (clean as NSString).lastPathComponent.precomposedStringWithCanonicalMapping
        if let enumerator = fm.enumerator(atPath: helpsDir) {
            while let rel = enumerator.nextObject() as? String {
                if (rel as NSString).lastPathComponent.precomposedStringWithCanonicalMapping == targetName {
                    return (helpsDir as NSString).appendingPathComponent(rel)
                }
            }
        }
        return nil
    }

    public var allProgramRoots: [String] {
        [
            commonProgramDir,
            baseAppProgramsDir("MovieMaker"),
            baseAppProgramsDir("CharacterMaker"),
            baseAppProgramsDir("SoundMaker"),
            baseAppProgramsDir("GameMaker"),
            baseAppProgramsDir("Slides&ScenarioMaker"),
            baseAppProgramsDir("AssetStudio"),
            paidProgramCodeDir,
            (appExtensionDir as NSString).appendingPathComponent("Programs"),
            (miniAppDir("TohoAIStudio") as NSString).appendingPathComponent("Programs"),
            (miniAppDir("Store") as NSString).appendingPathComponent("Program"),
            (miniAppDir("CloudAlignment") as NSString).appendingPathComponent("Program"),
            (miniAppDir("Storage&PerformanceSaver") as NSString).appendingPathComponent("Program"),
            (miniAppDir("Language&Area") as NSString).appendingPathComponent("Program"),
            (miniAppDir("AquesTalk") as NSString).appendingPathComponent("Program"),
            (miniAppDir("SecurityTools") as NSString).appendingPathComponent("Program"),
            (miniAppDir("Browzer") as NSString).appendingPathComponent("Program"),
            (miniAppDir("PolicyChecker") as NSString).appendingPathComponent("Program"),
            (miniAppDir("Rreseter") as NSString).appendingPathComponent("Program"),
            (miniAppDir("Update") as NSString).appendingPathComponent("Program")
        ]
    }

    public func ensureStandardDirectoriesExist() {
        let fm = FileManager.default
        let dirs = [
            movieMakerProjectDir, baseAppOldProjectDir("MovieMaker"),
            characterMakerProjectDir, baseAppOldProjectDir("CharacterMaker"),
            soundMakerProjectDir, baseAppOldProjectDir("SoundMaker"),
            gameMakerProjectDir, baseAppOldProjectDir("GameMaker"),
            slidesScenarioProjectDir, baseAppOldProjectDir("Slides&ScenarioMaker"),
            assetStudioAssetDir,
            appsExportDir(for: "MovieMaker"),
            appsExportDir(for: "CharacterMaker"),
            appsExportDir(for: "SoundMaker"),
            appsExportDir(for: "GameMaker"),
            appsExportDir(for: "Slides&ScenarioMaker"),
            tohoAIChatsDir, tohoAIMemoryDir, tohoAILibraryDir,
            storePurchasedDir, storeSellingDir
        ]
        for d in dirs {
            try? fm.createDirectory(atPath: d, withIntermediateDirectories: true)
        }
    }
}
