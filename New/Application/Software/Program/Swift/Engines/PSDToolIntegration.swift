import Foundation
import SwiftUI
import AppKit
import WebKit
import UniformTypeIdentifiers

// MARK: - PSDTool プリセット情報
public struct PSDToolPreset: Identifiable, Hashable {
    public var id: String { path }
    public let name: String
    public let characterName: String
    public let detail: String
    public let path: String
}

// MARK: - PSDTool 統合サービス
public class PSDToolService: NSObject, ObservableObject {
    public static let shared = PSDToolService()

    public enum PSDToolSourceMode: String, CaseIterable {
        case tohoStudio = "東方キャラ立絵スタジオ (内蔵)"
        case local = "ローカル保存版"
        case web = "Web版 (公式)"
    }

    @Published public var availablePresets: [PSDToolPreset] = []
    @Published public var currentPsdName: String = ""
    @Published public var currentPSDFilePath: String = ""
    @Published public var pendingPSDFilePath: String? = nil
    @Published public var isStudioModeRequested: Bool = false
    @Published public var isLoadingPSD: Bool = false
    @Published public var isHTMLReady: Bool = false
    @Published public var htmlLoadError: String? = nil
    @Published public var statusMessage: String = "東方キャラ立絵スタジオ (内蔵エンジン) 準備完了"
    @Published public var isAutoTrimEnabled: Bool = true
    @Published public var isFlippedX: Bool = false
    @Published public var isFlippedY: Bool = false
    @Published public var sourceMode: PSDToolSourceMode = .tohoStudio
    @Published public var customHTMLPath: String? = nil
    @Published public var currentURLString: String = "http://127.0.0.1:8088"

    // WebKit 参照
    public weak var webView: WKWebView?

    public override init() {
        super.init()
        scanPresets()
    }

    public static func resolveRepoRoot() -> String {
        for candidate in TohoStudioPaths.shared.allCandidateRoots() {
            if FileManager.default.fileExists(atPath: candidate) {
                return candidate
            }
        }
        var dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        for _ in 0..<8 {
            let gitMarker = dir.appendingPathComponent(".git")
            let newMarker = dir.appendingPathComponent("New/Application")
            if FileManager.default.fileExists(atPath: gitMarker.path) || FileManager.default.fileExists(atPath: newMarker.path) {
                return dir.path
            }
            dir = dir.deletingLastPathComponent()
        }
        return TohoStudioPaths.shared.basePath
    }

    // MARK: - リポジトリ内の PSD ファイル探索
    public func scanPresets() {
        let repo = Self.resolveRepoRoot()
        let relativePresets: [(String, String, String, String)] = [
            ("古明地こいし (通常立ち絵)", "古明地こいし", "表情・サードアイ・服装差分完備", "キャラクター/地霊殿/古明地こいし/古明地こいし/こいし.psd"),
            ("博麗霊夢 (バトルっぽい)", "博麗霊夢", "お札・御幣・表情差分", "キャラクター/主人公たち/博麗霊夢/博麗霊夢（バトルっぽい）/霊夢.psd"),
            ("博麗霊夢 (水着)", "博麗霊夢", "夏仕様・各種差分", "キャラクター/主人公たち/博麗霊夢/博麗霊夢(水着)/霊夢水着.psd"),
            ("霧雨魔理沙 (バトルっぽい)", "霧雨魔理沙", "ミニ八卦炉・表情・箒", "キャラクター/主人公たち/霧雨魔理沙/霧雨魔理沙（バトルっぽい）/魔理沙.psd"),
            ("霧雨魔理沙 (獣王園)", "霧雨魔理沙", "獣王園衣装差分", "キャラクター/主人公たち/霧雨魔理沙/霧雨魔理沙(獣王園)/魔理沙獣王園.psd"),
            ("河城にとり (通常立ち絵)", "河城にとり", "エンジニア服・リュック・表情差分", "キャラクター/河童/河城にとり/河城にとり/にとり.psd"),
            ("河城にとり (バトルっぽい)", "河城にとり", "メカ・工具・戦闘ポーズ", "キャラクター/河童/河城にとり/河城にとり(バトルっぽい)/にとり.psd"),
            ("河城みとり (通常立ち絵)", "河城みとり", "みとり差分", "キャラクター/河童/河城みとり/みとり.psd"),
            ("八意永琳 (通常立ち絵)", "八意永琳", "弓矢・薬瓶・表情差分", "キャラクター/永遠亭/八意永琳/八意永琳/永琳.psd"),
            ("八意永琳 (バトルっぽい)", "八意永琳", "戦闘ポーズ・エフェクト", "キャラクター/永遠亭/八意永琳/八意永琳(バトルっぽい)/永琳.psd"),
            ("上白沢慧音 (通常立ち絵)", "上白沢慧音", "教科書・表情差分", "キャラクター/永遠亭/上白沢慧音/上白沢慧音/慧音.psd"),
            ("上白沢慧音 (ハクタクver)", "上白沢慧音", "白沢化・満月・角差分", "キャラクター/永遠亭/上白沢慧音/上白沢慧音(バトルっぽい)/慧音（ワーハクタク） .psd"),
            ("藤原妹紅 (通常立ち絵)", "藤原妹紅", "炎・ポケット手・表情差分", "キャラクター/永遠亭/藤原妹紅/藤原妹紅/妹紅.psd"),
            ("藤原妹紅 (バトルっぽい)", "藤原妹紅", "不死鳥・戦闘エフェクト", "キャラクター/永遠亭/藤原妹紅/藤原妹紅(バトルっぽい)/妹紅.psd"),
            ("冴月麟 (通常立ち絵)", "冴月麟", "二胡・幻の東方キャラ差分", "キャラクター/冴月麟/冴月麟/冴月麟.psd"),
            ("SinGyoku (女ver)", "SinGyoku", "陰陽玉・神玉", "キャラクター/主人公たち/SinGyoku/SinGyoku/シンギョク（女）.psd")
        ]

        var baseRoots = TohoStudioPaths.shared.allVideoAssetDirectories()
        baseRoots.append("\(repo)/New/Application/Documents/参考資料/動画用")
        baseRoots.append("\(repo)/Documents/動画用")

        var found: [PSDToolPreset] = []
        for p in relativePresets {
            for base in baseRoots {
                let fullPath = "\(base)/\(p.3)"
                let norm = fullPath.precomposedStringWithCanonicalMapping
                let decomp = fullPath.decomposedStringWithCanonicalMapping
                let target = FileManager.default.fileExists(atPath: fullPath) ? fullPath : (FileManager.default.fileExists(atPath: norm) ? norm : (FileManager.default.fileExists(atPath: decomp) ? decomp : nil))
                if let valid = target {
                    found.append(PSDToolPreset(name: p.0, characterName: p.1, detail: p.2, path: valid))
                    break
                }
            }
        }
        self.availablePresets = found
    }

    // MARK: - ソース元の PSDTool.html 探索
    public static func findSourcePSDToolHTML() -> URL? {
        // 0. ユーザーの Downloads / Desktop / Documents フォルダにある再保存ファイルを最優先探索
        let userDirs = [
            FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first?.path,
            FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first?.path,
            FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?.path
        ].compactMap { $0 }

        for dir in userDirs {
            for filename in ["PSDTool.html", "psdtool.html", "PSDTool.htm", "psdtool.htm"] {
                let candidate = "\(dir)/\(filename)"
                if FileManager.default.fileExists(atPath: candidate) {
                    return URL(fileURLWithPath: candidate)
                }
            }
        }

        // 1. ソースコードの配置場所から親階層を辿って探索 (開発環境 / SPM実行時)
        var sourceDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        for _ in 0..<8 {
            let candidate = sourceDir.appendingPathComponent("Documents/PSDTool.html")
            if FileManager.default.fileExists(atPath: candidate.path) {
                return candidate
            }
            let candidateApp = sourceDir.appendingPathComponent("Application/Documents/PSDTool.html")
            if FileManager.default.fileExists(atPath: candidateApp.path) {
                return candidateApp
            }
            sourceDir = sourceDir.deletingLastPathComponent()
        }

        // 2. 統一配置先および候補ルート
        for root in TohoStudioPaths.shared.allCandidateRoots() {
            for rel in ["Documents/PSDTool.html", "Application/Documents/PSDTool.html"] {
                let path = (root as NSString).appendingPathComponent(rel)
                if FileManager.default.fileExists(atPath: path) {
                    return URL(fileURLWithPath: path)
                }
            }
        }

        // 3. アプリケーションバンドル内
        if let resourcePath = Bundle.main.resourcePath {
            let bundleCandidates = [
                "\(resourcePath)/Documents/PSDTool.html",
                "\(resourcePath)/PSDTool.html",
                "\(resourcePath)/Resource/Documents/PSDTool.html"
            ]
            for path in bundleCandidates {
                if FileManager.default.fileExists(atPath: path) {
                    return URL(fileURLWithPath: path)
                }
            }
        }

        // 4. カレントワーキングディレクトリ周辺
        let cwd = FileManager.default.currentDirectoryPath
        let cwdCandidates = [
            "\(cwd)/Documents/PSDTool.html",
            "\(cwd)/Application/Documents/PSDTool.html",
            "\(cwd)/../Documents/PSDTool.html"
        ]
        for path in cwdCandidates {
            if FileManager.default.fileExists(atPath: path) {
                return URL(fileURLWithPath: path)
            }
        }

        return nil
    }

    // MARK: - PSDTool.html の URL 取得 (WebContent サンドボックス回避のためローカルキャッシュへステージング)
    public static func getPSDToolHTMLURL() -> URL? {
        guard let sourceURL = findSourcePSDToolHTML() else {
            return nil
        }

        // macOS WebKit の WebContent サンドボックスは /Volumes/* (外付けSSD) への sandbox extension 発行を拒否 (code=-3001) するため、
        // 必ず内蔵ストレージの Caches または /tmp にステージングして提供する
        let cacheBaseDir: URL
        if let cachesURL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first {
            cacheBaseDir = cachesURL.appendingPathComponent("TohoStudio/PSDTool")
        } else {
            cacheBaseDir = URL(fileURLWithPath: "/tmp/TohoStudio/PSDTool")
        }

        let sourceDir = sourceURL.deletingLastPathComponent()
        let destHtmlURL = cacheBaseDir.appendingPathComponent("PSDTool.html")
        let destFilesURL = cacheBaseDir.appendingPathComponent("PSDTool_files")
        let sourceFilesURL = sourceDir.appendingPathComponent("PSDTool_files")

        do {
            try FileManager.default.createDirectory(at: cacheBaseDir, withIntermediateDirectories: true)

            // HTML のコピー/同期
            var needsCopyHtml = !FileManager.default.fileExists(atPath: destHtmlURL.path)
            if !needsCopyHtml {
                let srcMod = (try? FileManager.default.attributesOfItem(atPath: sourceURL.path)[.modificationDate] as? Date) ?? Date.distantPast
                let dstMod = (try? FileManager.default.attributesOfItem(atPath: destHtmlURL.path)[.modificationDate] as? Date) ?? Date.distantPast
                if srcMod > dstMod {
                    needsCopyHtml = true
                }
            }
            if needsCopyHtml {
                try? FileManager.default.removeItem(at: destHtmlURL)
                try FileManager.default.copyItem(at: sourceURL, to: destHtmlURL)
            }

            // PSDTool_files のコピー/同期
            if FileManager.default.fileExists(atPath: sourceFilesURL.path) {
                var needsCopyFiles = !FileManager.default.fileExists(atPath: destFilesURL.path)
                if !needsCopyFiles {
                    let srcMod = (try? FileManager.default.attributesOfItem(atPath: sourceFilesURL.path)[.modificationDate] as? Date) ?? Date.distantPast
                    let dstMod = (try? FileManager.default.attributesOfItem(atPath: destFilesURL.path)[.modificationDate] as? Date) ?? Date.distantPast
                    if srcMod > dstMod {
                        needsCopyFiles = true
                    }
                }
                if needsCopyFiles {
                    try? FileManager.default.removeItem(at: destFilesURL)
                    try FileManager.default.copyItem(at: sourceFilesURL, to: destFilesURL)
                }
            }

            return destHtmlURL
        } catch {
            print("TohoStudio: Failed to stage PSDTool to local cache: \(error)")
            return sourceURL
        }
    }

    // MARK: - 内蔵の東方キャラ立絵スタジオ (web_psd) のステージングURL取得
    public static func getWebPSDHTMLURL() -> URL? {
        let repo = resolveRepoRoot()
        let swDir = TohoStudioV3Paths.shared.softwareDir
        let candidates = [
            TohoCoreResources.path(forResource: "index", ofType: "html", inDirectory: "Resources/web_psd"),
            "\(swDir)/CharacterMaker/Programs/Python/web_psd/index.html",
            "\(repo)/New/Application/Software/CharacterMaker/Programs/Python/web_psd/index.html",
            "\(repo)/New/Application/Software/Program/Swift/Resources/web_psd/index.html",
            "\(repo)/Application/Resource/CharacterStudio/web_psd/index.html",
            "\(repo)/Resource/CharacterStudio/web_psd/index.html",
            "\(repo)/Application/TohoStudio/Sources/TohoStudio/Resources/web_psd/index.html",
            Bundle.main.resourcePath.map { "\($0)/Resource/CharacterStudio/web_psd/index.html" },
            Bundle.main.resourcePath.map { "\($0)/web_psd/index.html" },
            Bundle.main.resourcePath.map { "\($0)/Contents/Resources/web_psd/index.html" }
        ].compactMap { $0 }

        guard let sourcePath = candidates.first(where: { FileManager.default.fileExists(atPath: $0) }) else {
            return nil
        }
        let sourceURL = URL(fileURLWithPath: sourcePath)
        let sourceDir = sourceURL.deletingLastPathComponent()

        let cacheBaseDir: URL
        if let cachesURL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first {
            cacheBaseDir = cachesURL.appendingPathComponent("TohoStudio/WebPSD")
        } else {
            cacheBaseDir = URL(fileURLWithPath: "/tmp/TohoStudio/WebPSD")
        }
        let destHtmlURL = cacheBaseDir.appendingPathComponent("index.html")

        do {
            try FileManager.default.createDirectory(at: cacheBaseDir, withIntermediateDirectories: true)
            // ディレクトリまるごと同期 (更新日時の新しいファイルを確実に上書き反映)
            let subitems = (try? FileManager.default.contentsOfDirectory(atPath: sourceDir.path)) ?? []
            for item in subitems {
                let s = sourceDir.appendingPathComponent(item)
                let d = cacheBaseDir.appendingPathComponent(item)
                var needsCopy = !FileManager.default.fileExists(atPath: d.path)
                if !needsCopy {
                    let srcMod = (try? FileManager.default.attributesOfItem(atPath: s.path)[.modificationDate] as? Date) ?? Date.distantPast
                    let dstMod = (try? FileManager.default.attributesOfItem(atPath: d.path)[.modificationDate] as? Date) ?? Date.distantPast
                    if srcMod > dstMod {
                        needsCopy = true
                    }
                }
                if needsCopy {
                    try? FileManager.default.removeItem(at: d)
                    try? FileManager.default.copyItem(at: s, to: d)
                }
            }
            return destHtmlURL
        } catch {
            return sourceURL
        }
    }

    // MARK: - アプリケーション内ブラウザでの PSDTool / 立絵スタジオ ロード
    public func loadPSDToolPage() {
        guard let webView = self.webView else { return }
        self.htmlLoadError = nil
        self.isHTMLReady = false

        switch sourceMode {
        case .tohoStudio:
            self.statusMessage = "🌸 東方キャラ立絵スタジオ 接続中..."
            CharacterStudioServerManager.shared.startServerIfNeeded()
            let serverURL = URL(string: "http://127.0.0.1:8088/?embed=canvas")!
            self.currentURLString = serverURL.absoluteString
            
            // ローカルサーバーへ接続を試みる（SwiftUIネイティブパネル統合のため canvas-only モード）
            let req = URLRequest(url: serverURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 3.0)
            webView.load(req)

        case .web:
            self.statusMessage = "PSDTool (Web版) 読み込み中..."
            self.currentURLString = "https://oov.github.io/psdtool/"
            if let url = URL(string: "https://oov.github.io/psdtool/") {
                webView.load(URLRequest(url: url))
            }

        case .local:
            self.statusMessage = "PSDTool (ローカル保存版) 読み込み中..."
            if let customPath = customHTMLPath, FileManager.default.fileExists(atPath: customPath) {
                let fileURL = URL(fileURLWithPath: customPath)
                let accessDir = fileURL.deletingLastPathComponent()
                self.currentURLString = fileURL.absoluteString
                webView.loadFileURL(fileURL, allowingReadAccessTo: accessDir)
            } else if let htmlURL = Self.getPSDToolHTMLURL() {
                let accessDir = htmlURL.deletingLastPathComponent()
                self.currentURLString = htmlURL.absoluteString
                webView.loadFileURL(htmlURL, allowingReadAccessTo: accessDir)
            } else {
                self.htmlLoadError = "ローカルの PSDTool.html が見つかりません。「保存したHTMLを開く」からファイルを選択してください。"
                self.statusMessage = "PSDTool.html 未検出"
            }
        }
    }

    // MARK: - PSDTool の再読み込み
    public func reloadPSDTool() {
        loadPSDToolPage()
    }

    // MARK: - ユーザーが再保存した外部 HTML ファイルを選択して開く
    public func openCustomHTMLFileDialog() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canCreateDirectories = false
        panel.canChooseFiles = true
        panel.allowedContentTypes = [UTType.html]
        panel.title = "再保存した PSDTool.html を選択"

        if panel.runModal() == .OK, let url = panel.url {
            self.customHTMLPath = url.path
            self.sourceMode = .local
            self.loadPSDToolPage()
        }
    }

    // MARK: - 外部 PSD ファイル選択ダイアログ
    public func openLocalPSDFileDialog() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canCreateDirectories = false
        panel.canChooseFiles = true
        var types: [UTType] = []
        if let psdType = UTType(filenameExtension: "psd") { types.append(psdType) }
        if let psbType = UTType(filenameExtension: "psb") { types.append(psbType) }
        if let zipType = UTType(filenameExtension: "zip") { types.append(zipType) }
        if let pfvType = UTType(filenameExtension: "pfv") { types.append(pfvType) }
        panel.allowedContentTypes = types
        panel.title = "PSD / PSB / ZIP / PFV ファイルを選択"

        if panel.runModal() == .OK, let url = panel.url {
            loadPSD(filePath: url.path)
        }
    }

    // MARK: - 指定した PSD ファイルを東方キャラ立絵スタジオに読み込ませる
    public func loadPSD(filePath: String) {
        let trimmed = filePath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            self.statusMessage = "ファイルパスが無効です: \(filePath)"
            return
        }
        let url: URL
        if trimmed.hasPrefix("file://"), let fileURL = URL(string: trimmed) {
            url = fileURL
        } else {
            url = URL(fileURLWithPath: trimmed)
        }

        let resolvedPath = url.path
        let filename = url.lastPathComponent
        self.sourceMode = .tohoStudio
        self.currentPSDFilePath = resolvedPath
        self.currentPsdName = filename
        self.isStudioModeRequested = true
        DispatchQueue.main.async {
            AppState.shared.currentCharacter.psdFilePath = resolvedPath
        }

        // WebView 未初期化または HTML 読み込み前の場合は保留キューへ保持し、didFinish 後に自動読み込みする
        if self.webView == nil || !self.isHTMLReady {
            self.pendingPSDFilePath = resolvedPath
            self.isLoadingPSD = false
            self.statusMessage = "立絵スタジオ起動待機中: \(filename)..."
            return
        }

        self.pendingPSDFilePath = nil
        self.isLoadingPSD = true
        self.statusMessage = "PSD読み込み中: \(filename)..."

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            do {
                let data = try Data(contentsOf: url)
                let base64 = data.base64EncodedString()

                DispatchQueue.main.async {
                    self.executeJavaScriptLoadPSD(base64: base64, filename: filename)
                }
            } catch {
                DispatchQueue.main.async {
                    self.isLoadingPSD = false
                    self.statusMessage = "PSDファイル読み込みエラー: \(error.localizedDescription)"
                }
            }
        }
    }

    private func executeJavaScriptLoadPSD(base64: String, filename: String) {
        guard let webView = self.webView else {
            self.isLoadingPSD = false
            self.statusMessage = "WebView が未初期化です"
            return
        }

        let escapedFilename = filename
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let js = """
        (function() {
            if (typeof window.tohoStudioLoadPSDFromNative === 'function') {
                window.tohoStudioLoadPSDFromNative("\(base64)", "\(escapedFilename)");
                return "native";
            } else if (typeof window.tohoStudioLoadPSD === 'function') {
                window.tohoStudioLoadPSD("\(base64)", "\(escapedFilename)");
                return "legacy";
            }
            return "missing";
        })();
        """

        webView.evaluateJavaScript(js) { [weak self] result, error in
            guard let self = self else { return }
            self.isLoadingPSD = false
            if let error = error {
                self.statusMessage = "PSD展開エラー: \(error.localizedDescription)"
            } else if let mode = result as? String, mode == "missing" {
                self.statusMessage = "立絵スタジオ API 未準備のため再読込待機中: \(filename)"
                self.pendingPSDFilePath = self.currentPSDFilePath
            } else {
                let baseName = URL(fileURLWithPath: filename).deletingPathExtension().lastPathComponent
                if !baseName.isEmpty {
                    AppState.shared.currentCharacter.name = baseName
                }
                AppState.shared.currentProjectName = filename
                self.statusMessage = "PSD展開完了: \(filename)"
            }
        }
    }

    // MARK: - PSDTool からの立ち絵エクスポート要求
    public func requestExport(target: String = "characterMaker") {
        guard let webView = self.webView else { return }
        let js = "window.tohoStudioExportComposite && window.tohoStudioExportComposite('\(target)');"
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    // MARK: - 自動トリミング切り替え
    public func toggleAutoTrim() {
        guard let webView = self.webView else { return }
        let js = """
        (function() {
            var el = document.getElementById('option-auto-trim');
            if (el) {
                el.checked = !el.checked;
                el.dispatchEvent(new Event('change', { bubbles: true }));
            }
        })();
        """
        webView.evaluateJavaScript(js, completionHandler: nil)
        isAutoTrimEnabled.toggle()
    }

    // MARK: - 左右反転切り替え
    public func toggleFlipX() {
        guard let webView = self.webView else { return }
        let js = """
        (function() {
            var el = document.getElementById('flip-x');
            if (el) {
                el.checked = !el.checked;
                el.dispatchEvent(new Event('change', { bubbles: true }));
            }
        })();
        """
        webView.evaluateJavaScript(js, completionHandler: nil)
        isFlippedX.toggle()
    }

    // MARK: - キャンバス背景・アクションの SwiftUI → WebKit ブリッジ
    public func setCanvasBackground(_ bg: String) {
        guard let webView = self.webView else { return }
        let js = """
        (function() {
            var btn = document.querySelector('.bg-btn[data-bg="\(bg)"]');
            if (btn) btn.click();
        })();
        """
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    public func triggerStudioButton(id: String) {
        guard let webView = self.webView else { return }
        let js = """
        (function() {
            var el = document.getElementById('\(id)');
            if (el) el.click();
        })();
        """
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    // MARK: - WebKit メッセージ受信ハンドラー
    public func handleMessage(body: Any) {
        guard let dict = body as? [String: Any],
              let action = dict["action"] as? String else { return }

        switch action {
        case "openLocalPSD":
            DispatchQueue.main.async { [weak self] in
                self?.openLocalPSDFileDialog()
            }

        case "characterChanged", "characterLoaded":
            let charName = dict["characterName"] as? String ?? ""
            let fileName = dict["fileName"] as? String ?? ""
            let displayName = dict["displayName"] as? String ?? charName
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                if !fileName.isEmpty {
                    self.currentPsdName = fileName
                } else if !charName.isEmpty {
                    self.currentPsdName = "\(charName).psd"
                }
                if !charName.isEmpty {
                    AppState.shared.currentCharacter.name = charName
                }
                if !displayName.isEmpty {
                    self.statusMessage = "読み込み完了: \(displayName)"
                }
            }

        case "applyToProject":
            guard let dataUrl = dict["dataUrl"] as? String else { return }
            let charName = dict["characterName"] as? String ?? "東方キャラ"
            let exportFilename = dict["exportFilename"] as? String
            let fileName = dict["fileName"] as? String
            handleExportedComposite(
                dataUrl: dataUrl,
                target: "characterMaker",
                characterName: charName,
                exportFilename: exportFilename,
                fileName: fileName
            )
            DispatchQueue.main.async {
                AppState.shared.currentCharacter.name = charName
                self.statusMessage = "「\(charName)」の立ち絵をTohoStudioプロジェクトに適用しました"
            }

        case "didExportImage":
            let filename = dict["filename"] as? String ?? "立ち絵.png"
            DispatchQueue.main.async {
                self.statusMessage = "素材フォルダへ保存完了: \(filename)"
            }

        case "exportComposite":
            guard let dataUrl = dict["dataUrl"] as? String,
                  let target = dict["target"] as? String else { return }
            let charName = dict["characterName"] as? String
            let exportFilename = dict["exportFilename"] as? String
            let fileName = dict["fileName"] as? String
            handleExportedComposite(
                dataUrl: dataUrl,
                target: target,
                characterName: charName,
                exportFilename: exportFilename,
                fileName: fileName
            )

        case "status":
            if let msg = dict["message"] as? String {
                self.statusMessage = msg
            }

        default:
            break
        }
    }

    // MARK: - エクスポート画像処理
    private func handleExportedComposite(
        dataUrl: String,
        target: String,
        characterName: String? = nil,
        exportFilename: String? = nil,
        fileName: String? = nil
    ) {
        guard let commaIndex = dataUrl.firstIndex(of: ",") else { return }
        let base64String = String(dataUrl[dataUrl.index(after: commaIndex)...])
        guard let imageData = Data(base64Encoded: base64String),
              NSImage(data: imageData) != nil else {
            self.statusMessage = "画像デコードに失敗しました"
            return
        }

        // キャラ名 / ファイル名 / レイヤー表示名の決定
        let effectiveCharName = (characterName?.isEmpty == false ? characterName : nil)
            ?? (!self.currentPsdName.isEmpty ? self.currentPsdName.replacingOccurrences(of: ".psd", with: "").replacingOccurrences(of: ".psb", with: "") : nil)
            ?? AppState.shared.currentCharacter.name

        let rawBaseName = (exportFilename?.isEmpty == false ? exportFilename : nil)
            ?? (fileName?.isEmpty == false ? fileName?.replacingOccurrences(of: ".psd", with: "").replacingOccurrences(of: ".psb", with: "") : nil)
            ?? effectiveCharName

        let cleanBaseName = rawBaseName
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
            .replacingOccurrences(of: " ", with: "_")

        let partDisplayName = (exportFilename?.isEmpty == false ? exportFilename : nil)
            ?? (fileName?.isEmpty == false ? fileName?.replacingOccurrences(of: ".psd", with: "").replacingOccurrences(of: ".psb", with: "") : nil)
            ?? effectiveCharName

        // currentPsdName も最新化
        if let fn = fileName, !fn.isEmpty {
            self.currentPsdName = fn
        } else if !cleanBaseName.isEmpty {
            self.currentPsdName = "\(cleanBaseName).psd"
        }

        // 保存用ディレクトリ (キャッシュ or プロジェクト)
        let outputDir = "/tmp/TohoStudio/PSDToolExports"
        try? FileManager.default.createDirectory(atPath: outputDir, withIntermediateDirectories: true)
        let savedFilename = "psd_\(cleanBaseName)_\(Int(Date().timeIntervalSince1970)).png"
        let savedPath = "\(outputDir)/\(savedFilename)"
        try? imageData.write(to: URL(fileURLWithPath: savedPath))

        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            let appState = AppState.shared

            switch target {
            case "characterMaker":
                appState.saveUndoSnapshot()

                // キャラクター名の更新
                if !effectiveCharName.isEmpty {
                    appState.currentCharacter.name = effectiveCharName
                }

                // 1. キャラクターメーカーのベース立ち絵として適用
                appState.currentCharacter.baseImagePath = savedPath

                // 2. レイヤーパーツの更新または追加
                let layerName = "PSD立ち絵 (\(partDisplayName))"
                let newPart = CharacterPart(
                    name: layerName,
                    assetPath: savedPath
                )

                if let existingIndex = appState.currentCharacter.parts.firstIndex(where: { $0.name.hasPrefix("PSD立ち絵") }) {
                    var updated = appState.currentCharacter.parts[existingIndex]
                    updated.name = layerName
                    updated.assetPath = savedPath
                    appState.currentCharacter.parts[existingIndex] = updated
                } else if appState.currentCharacter.parts.isEmpty {
                    appState.currentCharacter.parts = [newPart]
                } else {
                    appState.currentCharacter.parts.append(newPart)
                }

                self.statusMessage = "立ち絵をキャラクターメーカーに適用しました (『\(layerName)』を反映)"

            case "timeline":
                // 2. タイムラインに立ち絵シーンとして配置
                let scene = MovieScene(
                    title: "立ち絵シーン: \(partDisplayName)",
                    duration: 5.0,
                    slideTitle: "PSD立ち絵演出",
                    backgroundName: "透過背景",
                    characterName: effectiveCharName,
                    telop: "",
                    characterImagePath: savedPath
                )
                appState.movieScenes.append(scene)
                self.statusMessage = "タイムラインに立ち絵シーンを追加しました: \(partDisplayName)"

            case "materialStudio":
                // 3. 素材スタジオに登録
                let item = MaterialItem(
                    id: UUID(),
                    title: "PSD立ち絵: \(partDisplayName)",
                    type: "画像",
                    category: "キャラクター",
                    filePath: savedPath,
                    fileSize: Int64(imageData.count),
                    createdAt: Date(),
                    isCloudSynced: false,
                    rightsStatus: "二次創作ガイドライン準拠"
                )
                appState.materials.append(item)
                self.statusMessage = "素材スタジオに登録しました: \(item.title)"

            default:
                break
            }
        }
    }
}

// MARK: - PSDTool NSViewRepresentable (WebKit)
public struct PSDToolWebView: NSViewRepresentable {
    @ObservedObject var service = PSDToolService.shared

    public init() {}

    public func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    public func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        let prefs = WKWebpagePreferences()
        prefs.allowsContentJavaScript = true
        config.defaultWebpagePreferences = prefs
        config.preferences.setValue(true, forKey: "allowFileAccessFromFileURLs")
        config.setValue(true, forKey: "allowUniversalAccessFromFileURLs")

        // 連携用スクリプトを注入
        let bridgeScriptSource = """
        // --- TohoStudio ↔ PSDTool Bridge ---
        window.tohoStudioLoadPSD = function(base64Data, filename) {
            try {
                var binaryString = atob(base64Data);
                var len = binaryString.length;
                var bytes = new Uint8Array(len);
                for (var i = 0; i < len; i++) {
                    bytes[i] = binaryString.charCodeAt(i);
                }
                var blob = new Blob([bytes], { type: 'image/x-photoshop' });
                var file = new File([blob], filename, { type: 'image/x-photoshop' });

                var dt = new DataTransfer();
                dt.items.add(file);
                var input = document.querySelector('#dropzone input[type=file]');
                if (input) {
                    input.files = dt.files;
                    input.dispatchEvent(new Event('change', { bubbles: true }));
                    console.log('TohoStudio: PSD loaded successfully via change event:', filename);
                } else {
                    console.error('TohoStudio: #dropzone input not found');
                }
            } catch(e) {
                console.error('TohoStudio: error loading PSD:', e);
            }
        };

        window.tohoStudioExportComposite = function(target) {
            try {
                var canvas = document.getElementById('preview') || document.getElementById('previewCanvas');
                if (canvas) {
                    var dataUrl = canvas.toDataURL('image/png');
                    var exportInput = document.getElementById('exportFilenameInput');
                    var exportFilename = exportInput ? exportInput.value.trim() : '';
                    if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.tohoStudio) {
                        window.webkit.messageHandlers.tohoStudio.postMessage({
                            action: 'exportComposite',
                            target: target || 'characterMaker',
                            dataUrl: dataUrl,
                            exportFilename: exportFilename,
                            width: canvas.width,
                            height: canvas.height
                        });
                    }
                } else {
                    console.warn('TohoStudio: preview canvas not ready');
                }
            } catch(e) {
                console.error('TohoStudio exportComposite error:', e);
            }
        };

        function tohoStudioInjectButtons() {
            var header = document.querySelector('.psdtool-header') || document.querySelector('#misc-ui');
            if (header && !document.getElementById('tohostudio-bridge-btn-group')) {
                var group = document.createElement('span');
                group.id = 'tohostudio-bridge-btn-group';
                group.style.marginLeft = '12px';
                group.style.display = 'inline-block';
                group.innerHTML = `
                    <button class="btn btn-sm btn-success" onclick="window.tohoStudioExportComposite('characterMaker')" style="margin-right:4px; font-weight:bold;">
                        ⭐ キャラクターメーカーに適用
                    </button>
                    <button class="btn btn-sm btn-info" onclick="window.tohoStudioExportComposite('timeline')" style="margin-right:4px;">
                        🎬 タイムラインに配置
                    </button>
                    <button class="btn btn-sm btn-warning" onclick="window.tohoStudioExportComposite('materialStudio')">
                        📦 素材スタジオに追加
                    </button>
                `;
                header.appendChild(group);
            }
        }
        setInterval(tohoStudioInjectButtons, 1200);
        """

        let bridgeScript = WKUserScript(source: bridgeScriptSource, injectionTime: .atDocumentEnd, forMainFrameOnly: true)
        config.userContentController.addUserScript(bridgeScript)

        // Ensure embed-canvas-mode is applied on local file:// fallback as well as http://...?embed=canvas
        let embedCanvasScriptSource = """
        (function() {
            try {
                if (document.querySelector('.canvas-viewport')) {
                    document.documentElement.classList.add('embed-canvas-mode');
                    if (document.body) {
                        document.body.classList.add('embed-canvas-mode');
                    }
                }
            } catch (e) {}
        })();
        """
        let embedCanvasScript = WKUserScript(source: embedCanvasScriptSource, injectionTime: .atDocumentEnd, forMainFrameOnly: true)
        config.userContentController.addUserScript(embedCanvasScript)
        config.userContentController.add(context.coordinator, name: "tohoStudio")

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        service.webView = webView

        // HTML/Web のロード
        service.loadPSDToolPage()

        return webView
    }

    public func updateNSView(_ nsView: WKWebView, context: Context) {}

    public class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        var parent: PSDToolWebView

        init(_ parent: PSDToolWebView) {
            self.parent = parent
        }

        // input[type=file] をクリックした時にファイル選択ダイアログを開く
        public func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void) {
            let panel = NSOpenPanel()
            panel.allowsMultipleSelection = parameters.allowsMultipleSelection
            panel.canChooseDirectories = parameters.allowsDirectories
            panel.canChooseFiles = true
            var types: [UTType] = []
            if let psdType = UTType(filenameExtension: "psd") { types.append(psdType) }
            if let psbType = UTType(filenameExtension: "psb") { types.append(psbType) }
            types.append(.zip)
            panel.allowedContentTypes = types
            panel.message = "PSD/PSBファイルを選択してください"
            panel.prompt = "開く"

            if panel.runModal() == .OK {
                completionHandler(panel.urls)
            } else {
                completionHandler(nil)
            }
        }

        public func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            if message.name == "tohoStudio" {
                self.parent.service.handleMessage(body: message.body)
            }
        }

        public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            if self.parent.service.sourceMode == .tohoStudio {
                webView.evaluateJavaScript(
                    "document.documentElement.classList.add('embed-canvas-mode'); if (document.body) { document.body.classList.add('embed-canvas-mode'); }",
                    completionHandler: nil
                )
            }
            DispatchQueue.main.async {
                self.parent.service.isHTMLReady = true
                self.parent.service.htmlLoadError = nil
                self.parent.service.statusMessage = "🌸 東方キャラ立絵スタジオ (内蔵エンジン) 起動完了"
                if let pending = self.parent.service.pendingPSDFilePath, !pending.isEmpty {
                    self.parent.service.pendingPSDFilePath = nil
                    self.parent.service.loadPSD(filePath: pending)
                }
            }
        }

        public func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            DispatchQueue.main.async {
                self.parent.service.isHTMLReady = false
                self.parent.service.htmlLoadError = error.localizedDescription
                self.parent.service.statusMessage = "立絵スタジオ ロードエラー: \(error.localizedDescription)"
            }
        }

        public func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            // tohoStudio モードでローカルサーバーへの接続に失敗した場合、ローカルステージングの HTML へ自動フォールバック
            if self.parent.service.sourceMode == .tohoStudio, let htmlURL = PSDToolService.getWebPSDHTMLURL() {
                let accessDir = htmlURL.deletingLastPathComponent()
                self.parent.service.currentURLString = htmlURL.absoluteString
                self.parent.service.statusMessage = "🌸 東方キャラ立絵スタジオ (オフライン版) ロード中..."
                webView.loadFileURL(htmlURL, allowingReadAccessTo: accessDir)
                return
            }

            DispatchQueue.main.async {
                self.parent.service.isHTMLReady = false
                self.parent.service.htmlLoadError = error.localizedDescription
                self.parent.service.statusMessage = "立絵スタジオ ロードエラー: \(error.localizedDescription)"
            }
        }
    }
}

// MARK: - PSDTool 統合ホストビュー (エラー検知・自動復旧付き)
public struct PSDToolHostView: View {
    @ObservedObject var psdService = PSDToolService.shared

    public init() {}

    public var body: some View {
        ZStack {
            PSDToolWebView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            if let errorMsg = psdService.htmlLoadError {
                VStack(spacing: 16) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 40))
                        .foregroundColor(.orange)

                    Text("東方キャラ立絵スタジオの読み込みに失敗しました")
                        .font(.headline)

                    Text(errorMsg)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)

                    HStack(spacing: 12) {
                        Button(action: {
                            psdService.sourceMode = .tohoStudio
                            psdService.loadPSDToolPage()
                        }) {
                            Label("立絵スタジオ(内蔵)で起動", systemImage: "sparkles")
                        }
                        .buttonStyle(.borderedProminent)

                        Button(action: {
                            psdService.sourceMode = .web
                            psdService.loadPSDToolPage()
                        }) {
                            Label("Web版(公式)で開く", systemImage: "globe")
                        }
                        .buttonStyle(.bordered)

                        Button(action: { psdService.openCustomHTMLFileDialog() }) {
                            Label("保存したHTMLを選択...", systemImage: "doc.badge.plus")
                        }
                        .buttonStyle(.bordered)

                        Button(action: { psdService.reloadPSDTool() }) {
                            Label("再読み込み", systemImage: "arrow.clockwise")
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding(24)
                .background(Color(NSColor.windowBackgroundColor).opacity(0.95))
                .cornerRadius(12)
                .shadow(radius: 8)
                .padding(32)
            }
        }
    }
}
