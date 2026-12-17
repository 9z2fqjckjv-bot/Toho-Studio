import Foundation
import AppKit

/// Toho-Studio 全体のプログラム・リソース・キャッシュ・生成データの保存先を一元管理するサービス。
/// 従来の `/Volumes/ZSSD/...` 固定パスを完全廃止し、デフォルトを `/Volumes/Data/TohoStudio` に統一するとともに、
/// リソースダウンロード時／初回起動時のポップアップから任意の保存先パスを指定・永続化できます。
public final class TohoStudioPaths: ObservableObject {
    public static let shared = TohoStudioPaths()

    public static let defaultBasePath = "/Volumes/Data/TohoStudio"
    public static let basePathDefaultsKey = "TohoStudio_CustomBasePath"
    public static let hasConfiguredDefaultsKey = "TohoStudio_HasConfiguredBasePath"

    @Published public var basePath: String
    @Published public var hasConfiguredBasePath: Bool
    @Published public var isShowingResourcePathPicker: Bool = false
    public var pendingResourcePickerCompletion: ((String) -> Void)?

    private init() {
        let envPath = ProcessInfo.processInfo.environment["TOHOSTUDIO_BASE_PATH"]?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let savedPath = UserDefaults.standard.string(forKey: Self.basePathDefaultsKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if let env = envPath, !env.isEmpty {
            self.basePath = Self.normalizePath(env)
            self.hasConfiguredBasePath = true
        } else if let saved = savedPath, !saved.isEmpty {
            self.basePath = Self.normalizePath(saved)
            self.hasConfiguredBasePath = UserDefaults.standard.bool(forKey: Self.hasConfiguredDefaultsKey)
        } else {
            self.basePath = Self.defaultBasePath
            self.hasConfiguredBasePath = false
        }
    }

    public static func normalizePath(_ raw: String) -> String {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.count > 1 && trimmed.hasSuffix("/") {
            trimmed.removeLast()
        }
        return trimmed.isEmpty ? defaultBasePath : trimmed
    }

    /// 保存先ベースパスを更新し、UserDefaults へ永続化して必要ディレクトリを整備
    public func updateBasePath(_ newPath: String, markConfigured: Bool = true) {
        let normalized = Self.normalizePath(newPath)
        self.basePath = normalized
        UserDefaults.standard.set(normalized, forKey: Self.basePathDefaultsKey)
        if markConfigured {
            self.hasConfiguredBasePath = true
            UserDefaults.standard.set(true, forKey: Self.hasConfiguredDefaultsKey)
        }
        ensureStandardDirectoriesExist()
    }

    /// リソースダウンロード時や設定変更時に保存先指定ポップアップを表示
    public func requestResourceDownloadPath(completion: ((String) -> Void)? = nil) {
        DispatchQueue.main.async {
            self.pendingResourcePickerCompletion = completion
            self.isShowingResourcePathPicker = true
        }
    }

    /// macOS ネイティブのフォルダ選択ダイアログ (NSOpenPanel) を開く
    public static func presentFolderOpenPanel(
        title: String = "Toho-Studio リソース保存先フォルダを選択",
        message: String = "プログラムとリソースファイルをまとめて格納する保存先フォルダを選択してください（標準: /Volumes/Data/TohoStudio）",
        initialPath: String? = nil
    ) -> String? {
        let panel = NSOpenPanel()
        panel.title = title
        panel.message = message
        panel.prompt = "このフォルダを選択"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false

        let fm = FileManager.default
        let startPath = initialPath ?? shared.basePath
        if fm.fileExists(atPath: startPath) {
            panel.directoryURL = URL(fileURLWithPath: startPath, isDirectory: true)
        } else {
            let parent = (startPath as NSString).deletingLastPathComponent
            if fm.fileExists(atPath: parent) {
                panel.directoryURL = URL(fileURLWithPath: parent, isDirectory: true)
            } else if fm.fileExists(atPath: "/Volumes/Data") {
                panel.directoryURL = URL(fileURLWithPath: "/Volumes/Data", isDirectory: true)
            } else if fm.fileExists(atPath: "/Volumes") {
                panel.directoryURL = URL(fileURLWithPath: "/Volumes", isDirectory: true)
            }
        }

        if panel.runModal() == .OK, let url = panel.url {
            return normalizePath(url.path)
        }
        return nil
    }

    // MARK: - Unified Directory Hierarchy under <basePath> (Default: /Volumes/Data/TohoStudio)

    public var applicationDir: String {
        (basePath as NSString).appendingPathComponent("Application")
    }

    public var resourceDir: String {
        (applicationDir as NSString).appendingPathComponent("Resource")
    }

    public var aquesTalkDir: String {
        (applicationDir as NSString).appendingPathComponent("AquesTalk")
    }

    public var tohoAIStudioDir: String {
        (applicationDir as NSString).appendingPathComponent("TohoAIStudio")
    }

    public var appDocumentsDir: String {
        (applicationDir as NSString).appendingPathComponent("Documents")
    }

    public var documentsDir: String {
        (basePath as NSString).appendingPathComponent("Documents")
    }

    public var newApplicationDir: String {
        let fm = FileManager.default
        let directSoftware = (basePath as NSString).appendingPathComponent("Software")
        if fm.fileExists(atPath: directSoftware) {
            return basePath
        }
        return (basePath as NSString).appendingPathComponent("New/Application")
    }

    // MARK: - Toho-Studio v3.0.0 Modular Software & Documents Hierarchy

    public var v3SoftwareDir: String {
        (newApplicationDir as NSString).appendingPathComponent("Software")
    }

    public var v3CommonProgramDir: String {
        (v3SoftwareDir as NSString).appendingPathComponent("Program")
    }

    public var v3DocumentsDir: String {
        (newApplicationDir as NSString).appendingPathComponent("Documents")
    }

    public var v3HelpsDir: String {
        (v3DocumentsDir as NSString).appendingPathComponent("Helps")
    }

    public var v3MaikingBookDir: String {
        (v3DocumentsDir as NSString).appendingPathComponent("MaikingBook")
    }

    public var v3ManualPath: String {
        (v3DocumentsDir as NSString).appendingPathComponent("取扱説明書.md")
    }

    public var v3NotesPath: String {
        (v3DocumentsDir as NSString).appendingPathComponent("Notes.md")
    }

    public var v3OfficialLogoPath: String {
        (v3DocumentsDir as NSString).appendingPathComponent("アプリケーションロゴ.png")
    }

    public var v3MovieMakerProjectDir: String {
        (v3SoftwareDir as NSString).appendingPathComponent("MovieMaker/Project")
    }

    public var v3SoundMakerProjectDir: String {
        (v3SoftwareDir as NSString).appendingPathComponent("SoundMaker/Project")
    }

    public var v3CharacterMakerProjectDir: String {
        (v3SoftwareDir as NSString).appendingPathComponent("CharacterMaker/Project")
    }

    public var v3GameMakerProjectDir: String {
        (v3SoftwareDir as NSString).appendingPathComponent("GameMaker/Project")
    }

    public var v3SlidesScenarioProjectDir: String {
        (v3SoftwareDir as NSString).appendingPathComponent("Slides&ScenarioMaker/Project")
    }

    public var v3AssetStudioAssetDir: String {
        (v3SoftwareDir as NSString).appendingPathComponent("AssetStudio/Asset")
    }

    public var v3AssetStudioExportDir: String {
        (v3SoftwareDir as NSString).appendingPathComponent("AssetStudio/AppsExport")
    }

    public var v3PaidProgramDir: String {
        (v3SoftwareDir as NSString).appendingPathComponent("PaidProgram")
    }

    public var v3MiniAppsDir: String {
        (v3SoftwareDir as NSString).appendingPathComponent("MiniApps")
    }

    public var v3GensokyoMapImagePath: String {
        let fm = FileManager.default
        let candidates = [
            (v3MiniAppsDir as NSString).appendingPathComponent("Language&Area/Area/Regulation_of_expression/Gensokyo-maps/image.png"),
            (v3DocumentsDir as NSString).appendingPathComponent("幻想郷マップ.jpeg"),
            gensokyoMapPath
        ]
        for c in candidates where fm.fileExists(atPath: c) {
            return c
        }
        return candidates[0]
    }

    /// Resolves any Help/Policy markdown file regardless of NFC/NFD normalization or SetUp/account alias
    public func resolveHelpDocument(relativePath: String) -> String? {
        let fm = FileManager.default
        let normalizedRel = relativePath
            .replacingOccurrences(of: "Application/Documents/", with: "")
            .replacingOccurrences(of: "Helps/Guide/SetUp/account/", with: "Helps/Guide/SetUp/")
        let variants = [
            normalizedRel,
            normalizedRel.precomposedStringWithCanonicalMapping,
            normalizedRel.decomposedStringWithCanonicalMapping
        ]
        for root in [v3DocumentsDir, appDocumentsDir, documentsDir] {
            for rel in variants {
                let full = (root as NSString).appendingPathComponent(rel)
                if fm.fileExists(atPath: full) {
                    return full
                }
            }
        }
        return nil
    }

    /// All v3.0.0 Program/Programs roots monitored by the silent auto-revert guard
    public func allV3ProgramDirectories() -> [String] {
        let rels = [
            "Program",
            "MovieMaker/Programs",
            "SoundMaker/Programs",
            "CharacterMaker/Programs",
            "GameMaker/Programs",
            "Slides&ScenarioMaker/Programs",
            "AssetStudio/Programs",
            "PaidProgram/Program",
            "PaidProgram/App_Extension/Programs",
            "MiniApps/TohoAIStudio/Programs",
            "MiniApps/Store/Program",
            "MiniApps/CloudAlignment/Program",
            "MiniApps/Storage&PerformanceSaver/Program",
            "MiniApps/Language&Area/Program",
            "MiniApps/AquesTalk/Program",
            "MiniApps/SecurityTools/Program",
            "MiniApps/Browzer/Program",
            "MiniApps/PolicyChecker/Program",
            "MiniApps/Rreseter/Program"
        ]
        return rels.map { (v3SoftwareDir as NSString).appendingPathComponent($0) }
    }

    public var cacheDir: String {
        (basePath as NSString).appendingPathComponent(".cache")
    }

    public var keynoteExtractedCacheDir: String {
        (writableCacheBaseDirectory() as NSString).appendingPathComponent("keynote_extracted")
    }

    public var keynoteSlidesCacheDir: String {
        (writableCacheBaseDirectory() as NSString).appendingPathComponent("keynote_slides")
    }

    public var keynoteAnimationsCacheDir: String {
        (writableCacheBaseDirectory() as NSString).appendingPathComponent("keynote_animations")
    }

    public var characterPartsCacheDir: String {
        (writableCacheBaseDirectory() as NSString).appendingPathComponent("character_parts")
    }

    public var backupsDir: String {
        (writableResourceDirectory() as NSString).appendingPathComponent("Backups")
    }

    public var slideScenarioDir: String {
        (writableResourceDirectory() as NSString).appendingPathComponent("Slide&ScenarioMarker")
    }

    public var movieMakerDir: String {
        (writableResourceDirectory() as NSString).appendingPathComponent("MovieMarker")
    }

    public var soundMakerDir: String {
        (writableResourceDirectory() as NSString).appendingPathComponent("SoundMarker")
    }

    public var gameMakerDir: String {
        (writableResourceDirectory() as NSString).appendingPathComponent("GameMarker")
    }

    public var materialStudioDir: String {
        (writableResourceDirectory() as NSString).appendingPathComponent("MaterialStudio")
    }

    public var materialImageDir: String {
        (materialStudioDir as NSString).appendingPathComponent("Image")
    }

    public var materialMovieDir: String {
        (materialStudioDir as NSString).appendingPathComponent("Movie")
    }

    public var storeDownloadsDir: String {
        (materialStudioDir as NSString).appendingPathComponent("StoreDownloads")
    }

    public var generatedAudioDir: String {
        (writableResourceDirectory() as NSString).appendingPathComponent("GeneratedAudio")
    }

    public var aiImagesDir: String {
        (writableResourceDirectory() as NSString).appendingPathComponent("TohoAIStudio/Images")
    }

    public var aiVideosDir: String {
        (writableResourceDirectory() as NSString).appendingPathComponent("TohoAIStudio/Videos")
    }

    public var aiAudioDir: String {
        (writableResourceDirectory() as NSString).appendingPathComponent("TohoAIStudio/Audio")
    }

    public var paidDir: String {
        (resourceDir as NSString).appendingPathComponent("Other/Info/Settings/Paid")
    }

    public var unavailableFeatureImagePath: String {
        let fm = FileManager.default
        let candidates = [
            (applicationDir as NSString).appendingPathComponent("機能停止中画面.jpg"),
            (Self.appNeighborRootDir as NSString).appendingPathComponent("Application/機能停止中画面.jpg"),
            Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/機能停止中画面.jpg").path
        ]
        for c in candidates where fm.fileExists(atPath: c) {
            return c
        }
        return (applicationDir as NSString).appendingPathComponent("機能停止中画面.jpg")
    }

    public var officialLogoPath: String {
        (newApplicationDir as NSString).appendingPathComponent("Documents/アプリケーションロゴ.png")
    }

    public var resourceLogoPath: String {
        (resourceDir as NSString).appendingPathComponent("logo.png")
    }

    public var googleClientSecretPath: String {
        (applicationDir as NSString).appendingPathComponent("client_secret_2_350116167508-9vgdh4q57udsvu194vdamds13gnsn9q3.apps.googleusercontent.com.json")
    }

    public var nanndemoyaPricingPDFPath: String {
        (documentsDir as NSString).appendingPathComponent("仕様書関連/NanndemoyaCloud利用料金表.pdf")
    }

    public var gensokyoMapPath: String {
        (documentsDir as NSString).appendingPathComponent("幻想郷マップ.jpeg")
    }

    public static var appNeighborRootDir: String {
        Bundle.main.bundleURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .path
    }

    // MARK: - Dynamic Writable & Search Path Resolution (Zero ZSSD Hardcoding)

    public func allCandidateRoots() -> [String] {
        let candidates = [
            basePath,
            Self.defaultBasePath,
            Self.appNeighborRootDir
        ]
        var seen = Set<String>()
        var result: [String] = []
        for c in candidates where !c.isEmpty && !seen.contains(c) {
            seen.insert(c)
            result.append(c)
        }
        return result
    }

    public func writableResourceDirectory() -> String {
        let fm = FileManager.default
        let candidates = [
            resourceDir,
            (Self.defaultBasePath as NSString).appendingPathComponent("Application/Resource"),
            (Self.appNeighborRootDir as NSString).appendingPathComponent("Application/Resource"),
            (NSHomeDirectory() as NSString).appendingPathComponent("Documents/TohoStudio/Application/Resource")
        ]
        for path in candidates {
            if canWriteOrCreateDirectory(at: path, fm: fm) {
                return path
            }
        }
        let fallback = (NSTemporaryDirectory() as NSString).appendingPathComponent("TohoStudio/Application/Resource")
        try? fm.createDirectory(atPath: fallback, withIntermediateDirectories: true)
        return fallback
    }

    public func allCacheBaseDirectories() -> [String] {
        var candidates: [String] = []
        for root in allCandidateRoots() {
            candidates.append((root as NSString).appendingPathComponent(".cache"))
        }
        candidates.append((NSHomeDirectory() as NSString).appendingPathComponent("Library/Caches/TohoStudio"))
        candidates.append("/tmp/TohoStudio_cache")

        var seen = Set<String>()
        var result: [String] = []
        for c in candidates where !c.isEmpty && !seen.contains(c) {
            seen.insert(c)
            result.append(c)
        }
        return result
    }

    public func writableCacheBaseDirectory() -> String {
        let fm = FileManager.default
        for c in allCacheBaseDirectories() {
            if canWriteOrCreateDirectory(at: c, fm: fm) {
                return c
            }
        }
        let fallback = (NSTemporaryDirectory() as NSString).appendingPathComponent("TohoStudio_cache")
        try? fm.createDirectory(atPath: fallback, withIntermediateDirectories: true)
        return fallback
    }

    public func allVideoAssetDirectories() -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for root in allCandidateRoots() {
            for rel in ["Documents/動画用", "New/Application/Documents/参考資料/動画用", "動画用"] {
                let p = (root as NSString).appendingPathComponent(rel)
                if !seen.contains(p) {
                    seen.insert(p)
                    result.append(p)
                }
            }
        }
        return result
    }

    public func allSlideReferenceDirectories() -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for root in allCandidateRoots() {
            for rel in [
                "New/Application/Documents/参考資料/Slides",
                "Documents/Slides",
                "Application/Resource/Slide&ScenarioMarker",
                "Documents/仕様書関連"
            ] {
                let p = (root as NSString).appendingPathComponent(rel)
                if !seen.contains(p) {
                    seen.insert(p)
                    result.append(p)
                }
            }
        }
        return result
    }

    public func ensureStandardDirectoriesExist() {
        let fm = FileManager.default
        let dirs = [
            writableResourceDirectory(),
            backupsDir,
            slideScenarioDir,
            movieMakerDir,
            soundMakerDir,
            gameMakerDir,
            materialStudioDir,
            materialImageDir,
            materialMovieDir,
            storeDownloadsDir,
            generatedAudioDir,
            aiImagesDir,
            aiVideosDir,
            aiAudioDir,
            writableCacheBaseDirectory(),
            keynoteExtractedCacheDir,
            keynoteSlidesCacheDir,
            keynoteAnimationsCacheDir,
            characterPartsCacheDir
        ]
        for dir in dirs {
            try? fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
        }
    }

    /// 従来の分散フォルダ（Library/Application Support, Library/Caches, Documents 等）に散らばっているデータを
    /// 現在の統一保存先（デフォルト: /Volumes/Data/TohoStudio）配下へ安全に集約コピーする
    public func consolidateScatteredFiles() -> (copiedCount: Int, details: String) {
        let fm = FileManager.default
        ensureStandardDirectoriesExist()

        let home = NSHomeDirectory()
        let migrations: [(source: String, dest: String)] = [
            ((home as NSString).appendingPathComponent("Library/Application Support/TohoStudio/GeneratedAudio"), generatedAudioDir),
            ((home as NSString).appendingPathComponent("Library/Caches/TohoStudio/keynote_slides"), keynoteSlidesCacheDir),
            ((home as NSString).appendingPathComponent("Library/Caches/TohoStudio/keynote_extracted"), keynoteExtractedCacheDir),
            ((home as NSString).appendingPathComponent("Library/Caches/TohoStudio/keynote_animations"), keynoteAnimationsCacheDir),
            ((home as NSString).appendingPathComponent("Documents/Toho-Studio/Resource"), writableResourceDirectory()),
            ((NSTemporaryDirectory() as NSString).appendingPathComponent("TohoAI_Images"), aiImagesDir),
            ((NSTemporaryDirectory() as NSString).appendingPathComponent("TohoAI_Videos"), aiVideosDir),
            ((NSTemporaryDirectory() as NSString).appendingPathComponent("TohoAI_Audio"), aiAudioDir)
        ]

        var copiedCount = 0
        for item in migrations {
            let srcNorm = Self.normalizePath(item.source)
            let dstNorm = Self.normalizePath(item.dest)
            guard srcNorm != dstNorm, fm.fileExists(atPath: srcNorm) else { continue }
            guard let enumerator = fm.enumerator(atPath: srcNorm) else { continue }

            for case let rel as String in enumerator {
                if rel.hasPrefix(".") || rel.contains(".DS_Store") { continue }
                let srcFull = (srcNorm as NSString).appendingPathComponent(rel)
                let dstFull = (dstNorm as NSString).appendingPathComponent(rel)

                var isDir: ObjCBool = false
                guard fm.fileExists(atPath: srcFull, isDirectory: &isDir), !isDir.boolValue else { continue }

                if !fm.fileExists(atPath: dstFull) {
                    try? fm.createDirectory(atPath: (dstFull as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
                    if (try? fm.copyItem(atPath: srcFull, toPath: dstFull)) != nil {
                        copiedCount += 1
                    }
                }
            }
        }

        let summary = copiedCount > 0
            ? "\(copiedCount) 件の既存ファイルを \(basePath) 配下へ集約しました。"
            : "すべてのファイルはすでに \(basePath) へ統一されています。"
        return (copiedCount, summary)
    }

    private func canWriteOrCreateDirectory(at path: String, fm: FileManager) -> Bool {
        if path.hasPrefix("/Volumes/") {
            let parts = path.split(separator: "/")
            if parts.count >= 2 {
                let volumeMount = "/Volumes/\(parts[1])"
                if !fm.fileExists(atPath: volumeMount) {
                    return false
                }
            }
        }
        do {
            try fm.createDirectory(atPath: path, withIntermediateDirectories: true)
            let probe = (path as NSString).appendingPathComponent(".write_probe_\(ProcessInfo.processInfo.processIdentifier)")
            try Data("1".utf8).write(to: URL(fileURLWithPath: probe))
            try? fm.removeItem(atPath: probe)
            return true
        } catch {
            return false
        }
    }
}
