import Foundation

/// クラウド保存先の共通インターフェース
public protocol CloudStorageProvider {
    var kind: CloudProviderKind { get }
    /// `remotePath` は "Cloud-Saving/SoftWare/Movie/作品.tsvm" のような "/" 区切りの相対パス
    func upload(localFile: URL, remotePath: String) async throws
    func download(remotePath: String, to localFile: URL) async throws
    func list(folder: String) async throws -> [CloudFileEntry]
    func delete(remotePath: String) async throws
    func quota() async throws -> CloudQuota?
}

public struct CloudFileEntry: Identifiable, Codable {
    public var id: String { path }
    public var name: String
    public var path: String
    public var isFolder: Bool
    public var size: Int64
    public var modifiedAt: Date?
}

public struct CloudQuota: Codable {
    public var usedBytes: Int64
    public var totalBytes: Int64?
}

public enum CloudStorageError: LocalizedError {
    case notConnected(CloudProviderKind)
    case notConfigured(String)
    case http(Int, String)
    case notFound(String)
    case unavailable(String)

    public var errorDescription: String? {
        switch self {
        case .notConnected(let k): return "\(k.displayName) に接続されていません。設定画面からログイン／接続してください。"
        case .notConfigured(let s): return "保存先の設定が不足しています: \(s)"
        case .http(let code, let msg): return "通信エラー (HTTP \(code)): \(msg)"
        case .notFound(let p): return "ファイルが見つかりません: \(p)"
        case .unavailable(let s): return s
        }
    }
}

enum PathSanitizer {
    /// ".." や空要素を除去し、安全な相対パスにする
    static func clean(_ path: String) -> String {
        path.split(separator: "/")
            .map(String.init)
            .filter { !$0.isEmpty && $0 != "." && $0 != ".." }
            .joined(separator: "/")
    }

    static func components(_ path: String) -> [String] {
        clean(path).split(separator: "/").map(String.init)
    }
}

/// HTTP ヘルパ
enum HTTP {
    static func send(_ req: URLRequest, body: Data? = nil) async throws -> (Data, HTTPURLResponse) {
        let (data, resp): (Data, URLResponse)
        if let body = body {
            (data, resp) = try await URLSession.shared.upload(for: req, from: body)
        } else {
            (data, resp) = try await URLSession.shared.data(for: req)
        }
        guard let http = resp as? HTTPURLResponse else { throw CloudStorageError.http(0, "不正な応答") }
        return (data, http)
    }

    static func expectOK(_ data: Data, _ resp: HTTPURLResponse, allow: Set<Int> = []) throws {
        if (200..<300).contains(resp.statusCode) || allow.contains(resp.statusCode) { return }
        let msg = String(data: data.prefix(500), encoding: .utf8) ?? ""
        throw CloudStorageError.http(resp.statusCode, msg)
    }

    static func json(_ data: Data) -> [String: Any] {
        (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }
}

private let iso8601: ISO8601DateFormatter = {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return f
}()

private func parseDate(_ s: Any?) -> Date? {
    guard let s = s as? String else { return nil }
    return iso8601.date(from: s) ?? ISO8601DateFormatter().date(from: s)
}

// MARK: - ローカル（このMac）

public struct LocalFolderStorage: CloudStorageProvider {
    public let kind: CloudProviderKind
    public let root: URL

    public init(kind: CloudProviderKind = .local, root: URL) {
        self.kind = kind
        self.root = root
    }

    private func url(_ remote: String) -> URL {
        PathSanitizer.components(remote).reduce(root) { $0.appendingPathComponent($1) }
    }

    public func upload(localFile: URL, remotePath: String) async throws {
        let dest = url(remotePath)
        let fm = FileManager.default
        try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
        if dest.standardizedFileURL == localFile.standardizedFileURL { return }
        if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
        try fm.copyItem(at: localFile, to: dest)
    }

    public func download(remotePath: String, to localFile: URL) async throws {
        let src = url(remotePath)
        guard FileManager.default.fileExists(atPath: src.path) else { throw CloudStorageError.notFound(remotePath) }
        if FileManager.default.fileExists(atPath: localFile.path) { try FileManager.default.removeItem(at: localFile) }
        try FileManager.default.copyItem(at: src, to: localFile)
    }

    public func list(folder: String) async throws -> [CloudFileEntry] {
        let dir = url(folder)
        let keys: [URLResourceKey] = [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey]
        let items = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])) ?? []
        return items.map { u in
            let v = try? u.resourceValues(forKeys: Set(keys))
            let base = PathSanitizer.clean(folder)
            return CloudFileEntry(
                name: u.lastPathComponent,
                path: base.isEmpty ? u.lastPathComponent : "\(base)/\(u.lastPathComponent)",
                isFolder: v?.isDirectory ?? false,
                size: Int64(v?.fileSize ?? 0),
                modifiedAt: v?.contentModificationDate
            )
        }
    }

    public func delete(remotePath: String) async throws {
        try FileManager.default.removeItem(at: url(remotePath))
    }

    public func quota() async throws -> CloudQuota? {
        let values = try? root.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey])
        guard let total = values?.volumeTotalCapacity else { return nil }
        let avail = values?.volumeAvailableCapacityForImportantUsage ?? 0
        return CloudQuota(usedBytes: Int64(total) - avail, totalBytes: Int64(total))
    }
}

// MARK: - iCloud Drive

public enum ICloudDrive {
    /// iCloud Drive のローカル同期フォルダ（サンドボックス外アプリでも利用可能）
    public static var rootURL: URL {
        URL(fileURLWithPath: NSHomeDirectory())
            .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs/Toho-Studio", isDirectory: true)
    }

    public static var isAvailable: Bool {
        let cloudDocs = rootURL.deletingLastPathComponent()
        return FileManager.default.fileExists(atPath: cloudDocs.path)
    }

    public static func makeStorage() throws -> LocalFolderStorage {
        guard isAvailable else {
            throw CloudStorageError.unavailable("このMacで iCloud Drive が有効になっていません。システム設定 > Apple ID > iCloud > iCloud Drive をオンにしてください。")
        }
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        return LocalFolderStorage(kind: .iCloud, root: rootURL)
    }
}

// MARK: - Google ドライブ（個人 Google / NanndemoyaCloud 共通）

public final class GoogleDriveStorage: CloudStorageProvider {
    public let kind: CloudProviderKind
    private let tokenProvider: () async throws -> String
    private let rootFolderName = "Toho-Studio"
    private var folderCache: [String: String] = [:]

    public init(kind: CloudProviderKind, tokenProvider: @escaping () async throws -> String) {
        self.kind = kind
        self.tokenProvider = tokenProvider
    }

    private func authed(_ url: URL, method: String = "GET") async throws -> URLRequest {
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue("Bearer \(try await tokenProvider())", forHTTPHeaderField: "Authorization")
        return req
    }

    private func escapeQ(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "'", with: "\\'")
    }

    private func findChild(name: String, parent: String, folder: Bool) async throws -> String? {
        var q = "name = '\(escapeQ(name))' and '\(parent)' in parents and trashed = false"
        q += folder ? " and mimeType = 'application/vnd.google-apps.folder'" : " and mimeType != 'application/vnd.google-apps.folder'"
        var comps = URLComponents(string: "https://www.googleapis.com/drive/v3/files")!
        comps.queryItems = [
            URLQueryItem(name: "q", value: q),
            URLQueryItem(name: "fields", value: "files(id,name)"),
            URLQueryItem(name: "spaces", value: "drive")
        ]
        let (data, resp) = try await HTTP.send(try await authed(comps.url!))
        try HTTP.expectOK(data, resp)
        return ((HTTP.json(data)["files"] as? [[String: Any]])?.first?["id"]) as? String
    }

    private func createFolder(name: String, parent: String) async throws -> String {
        var req = try await authed(URL(string: "https://www.googleapis.com/drive/v3/files?fields=id")!, method: "POST")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body = try JSONSerialization.data(withJSONObject: [
            "name": name, "mimeType": "application/vnd.google-apps.folder", "parents": [parent]
        ])
        let (data, resp) = try await HTTP.send(req, body: body)
        try HTTP.expectOK(data, resp)
        guard let id = HTTP.json(data)["id"] as? String else { throw CloudStorageError.http(resp.statusCode, "フォルダIDがありません") }
        return id
    }

    /// "マイドライブ/Toho-Studio/<components...>" のフォルダIDを（必要なら作成して）返す
    private func folderId(for components: [String], create: Bool) async throws -> String? {
        let key = components.joined(separator: "/")
        if let cached = folderCache[key] { return cached }
        var parent = "root"
        var path: [String] = []
        for name in [rootFolderName] + components {
            path.append(name)
            let k = path.joined(separator: "/")
            if let c = folderCache[k] { parent = c; continue }
            if let found = try await findChild(name: name, parent: parent, folder: true) {
                parent = found
            } else if create {
                parent = try await createFolder(name: name, parent: parent)
            } else {
                return nil
            }
            folderCache[k] = parent
        }
        return parent
    }

    public func upload(localFile: URL, remotePath: String) async throws {
        var comps = PathSanitizer.components(remotePath)
        guard let fileName = comps.popLast() else { throw CloudStorageError.notConfigured("ファイル名がありません") }
        guard let parent = try await folderId(for: comps, create: true) else { return }
        let existing = try await findChild(name: fileName, parent: parent, folder: false)
        let size = (try? FileManager.default.attributesOfItem(atPath: localFile.path)[.size] as? Int64) ?? 0

        // レジューム可能アップロード（大きな動画ファイルにも対応）
        let initURL = existing != nil
            ? URL(string: "https://www.googleapis.com/upload/drive/v3/files/\(existing!)?uploadType=resumable")!
            : URL(string: "https://www.googleapis.com/upload/drive/v3/files?uploadType=resumable")!
        var initReq = try await authed(initURL, method: existing != nil ? "PATCH" : "POST")
        initReq.setValue("application/json; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        initReq.setValue(String(size), forHTTPHeaderField: "X-Upload-Content-Length")
        let meta: [String: Any] = existing != nil ? ["name": fileName] : ["name": fileName, "parents": [parent]]
        let (d1, r1) = try await HTTP.send(initReq, body: try JSONSerialization.data(withJSONObject: meta))
        try HTTP.expectOK(d1, r1)
        guard let sessionURL = (r1.value(forHTTPHeaderField: "Location")).flatMap(URL.init(string:)) else {
            throw CloudStorageError.http(r1.statusCode, "アップロードセッションを開始できません")
        }
        var put = URLRequest(url: sessionURL)
        put.httpMethod = "PUT"
        put.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        let (d2, r2) = try await URLSession.shared.upload(for: put, fromFile: localFile)
        guard let h2 = r2 as? HTTPURLResponse else { throw CloudStorageError.http(0, "不正な応答") }
        try HTTP.expectOK(d2, h2)
    }

    private func fileId(for remotePath: String) async throws -> String? {
        var comps = PathSanitizer.components(remotePath)
        guard let name = comps.popLast(), let parent = try await folderId(for: comps, create: false) else { return nil }
        return try await findChild(name: name, parent: parent, folder: false)
    }

    public func download(remotePath: String, to localFile: URL) async throws {
        guard let id = try await fileId(for: remotePath) else { throw CloudStorageError.notFound(remotePath) }
        let req = try await authed(URL(string: "https://www.googleapis.com/drive/v3/files/\(id)?alt=media")!)
        let (tmp, resp) = try await URLSession.shared.download(for: req)
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw CloudStorageError.http((resp as? HTTPURLResponse)?.statusCode ?? 0, "ダウンロード失敗")
        }
        if FileManager.default.fileExists(atPath: localFile.path) { try FileManager.default.removeItem(at: localFile) }
        try FileManager.default.moveItem(at: tmp, to: localFile)
    }

    public func list(folder: String) async throws -> [CloudFileEntry] {
        let comps = PathSanitizer.components(folder)
        guard let parent = try await folderId(for: comps, create: false) else { return [] }
        var urlc = URLComponents(string: "https://www.googleapis.com/drive/v3/files")!
        urlc.queryItems = [
            URLQueryItem(name: "q", value: "'\(parent)' in parents and trashed = false"),
            URLQueryItem(name: "fields", value: "files(id,name,mimeType,size,modifiedTime)"),
            URLQueryItem(name: "pageSize", value: "1000")
        ]
        let (data, resp) = try await HTTP.send(try await authed(urlc.url!))
        try HTTP.expectOK(data, resp)
        let base = comps.joined(separator: "/")
        return ((HTTP.json(data)["files"] as? [[String: Any]]) ?? []).map { f in
            let name = f["name"] as? String ?? ""
            return CloudFileEntry(
                name: name,
                path: base.isEmpty ? name : "\(base)/\(name)",
                isFolder: (f["mimeType"] as? String) == "application/vnd.google-apps.folder",
                size: Int64((f["size"] as? String) ?? "0") ?? 0,
                modifiedAt: parseDate(f["modifiedTime"])
            )
        }
    }

    public func delete(remotePath: String) async throws {
        guard let id = try await fileId(for: remotePath) else { return }
        // 完全削除ではなくゴミ箱へ移動（誤操作からの復元を可能にする）
        var req = try await authed(URL(string: "https://www.googleapis.com/drive/v3/files/\(id)")!, method: "PATCH")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let (data, resp) = try await HTTP.send(req, body: try JSONSerialization.data(withJSONObject: ["trashed": true]))
        try HTTP.expectOK(data, resp)
    }

    public func quota() async throws -> CloudQuota? {
        let (data, resp) = try await HTTP.send(try await authed(URL(string: "https://www.googleapis.com/drive/v3/about?fields=storageQuota")!))
        try HTTP.expectOK(data, resp)
        let q = HTTP.json(data)["storageQuota"] as? [String: Any] ?? [:]
        return CloudQuota(
            usedBytes: Int64((q["usage"] as? String) ?? "0") ?? 0,
            totalBytes: (q["limit"] as? String).flatMap { Int64($0) }
        )
    }
}

// MARK: - Google Cloud Storage

public final class GoogleCloudStorageBucket: CloudStorageProvider {
    public let kind: CloudProviderKind = .googleCloud
    private let bucket: String
    private let prefix: String
    private let tokenProvider: () async throws -> String

    public init(bucket: String, prefix: String, tokenProvider: @escaping () async throws -> String) {
        self.bucket = bucket
        self.prefix = PathSanitizer.clean(prefix)
        self.tokenProvider = tokenProvider
    }

    private func objectName(_ remote: String) -> String {
        [prefix, PathSanitizer.clean(remote)].filter { !$0.isEmpty }.joined(separator: "/")
    }

    private func enc(_ s: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s
    }

    private func authed(_ url: URL, method: String = "GET") async throws -> URLRequest {
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue("Bearer \(try await tokenProvider())", forHTTPHeaderField: "Authorization")
        return req
    }

    public func upload(localFile: URL, remotePath: String) async throws {
        let url = URL(string: "https://storage.googleapis.com/upload/storage/v1/b/\(enc(bucket))/o?uploadType=media&name=\(enc(objectName(remotePath)))")!
        var req = try await authed(url, method: "POST")
        req.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        let (data, resp) = try await URLSession.shared.upload(for: req, fromFile: localFile)
        guard let http = resp as? HTTPURLResponse else { throw CloudStorageError.http(0, "不正な応答") }
        try HTTP.expectOK(data, http)
    }

    public func download(remotePath: String, to localFile: URL) async throws {
        let url = URL(string: "https://storage.googleapis.com/storage/v1/b/\(enc(bucket))/o/\(enc(objectName(remotePath)))?alt=media")!
        let (tmp, resp) = try await URLSession.shared.download(for: try await authed(url))
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw CloudStorageError.notFound(remotePath)
        }
        if FileManager.default.fileExists(atPath: localFile.path) { try FileManager.default.removeItem(at: localFile) }
        try FileManager.default.moveItem(at: tmp, to: localFile)
    }

    public func list(folder: String) async throws -> [CloudFileEntry] {
        let p = objectName(folder)
        let pfx = p.isEmpty ? "" : p + "/"
        var c = URLComponents(string: "https://storage.googleapis.com/storage/v1/b/\(enc(bucket))/o")!
        c.queryItems = [URLQueryItem(name: "prefix", value: pfx), URLQueryItem(name: "delimiter", value: "/")]
        let (data, resp) = try await HTTP.send(try await authed(c.url!))
        try HTTP.expectOK(data, resp)
        let json = HTTP.json(data)
        let base = PathSanitizer.clean(folder)
        var out: [CloudFileEntry] = ((json["prefixes"] as? [String]) ?? []).map { full in
            let name = String(full.dropFirst(pfx.count).dropLast())
            return CloudFileEntry(name: name, path: base.isEmpty ? name : "\(base)/\(name)", isFolder: true, size: 0, modifiedAt: nil)
        }
        out += ((json["items"] as? [[String: Any]]) ?? []).compactMap { o in
            guard let full = o["name"] as? String, full != pfx else { return nil }
            let name = String(full.dropFirst(pfx.count))
            return CloudFileEntry(name: name, path: base.isEmpty ? name : "\(base)/\(name)", isFolder: false,
                                  size: Int64((o["size"] as? String) ?? "0") ?? 0, modifiedAt: parseDate(o["updated"]))
        }
        return out
    }

    public func delete(remotePath: String) async throws {
        let url = URL(string: "https://storage.googleapis.com/storage/v1/b/\(enc(bucket))/o/\(enc(objectName(remotePath)))")!
        let (data, resp) = try await HTTP.send(try await authed(url, method: "DELETE"))
        try HTTP.expectOK(data, resp, allow: [404])
    }

    public func quota() async throws -> CloudQuota? { nil }
}

// MARK: - Microsoft OneDrive（アプリ専用フォルダ）

public final class OneDriveStorage: CloudStorageProvider {
    public let kind: CloudProviderKind = .oneDrive
    private let tokenProvider: () async throws -> String
    private let graph = "https://graph.microsoft.com/v1.0"
    private let simpleUploadLimit: Int64 = 4 * 1024 * 1024
    private let chunkSize = 10 * 320 * 1024 // 320KiB の倍数

    public init(tokenProvider: @escaping () async throws -> String) {
        self.tokenProvider = tokenProvider
    }

    private func itemPath(_ remote: String) -> String {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: ":?#")
        let clean = PathSanitizer.components(remote).map { $0.addingPercentEncoding(withAllowedCharacters: allowed) ?? $0 }.joined(separator: "/")
        return clean.isEmpty ? "\(graph)/me/drive/special/approot" : "\(graph)/me/drive/special/approot:/\(clean):"
    }

    private func authed(_ url: URL, method: String = "GET") async throws -> URLRequest {
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue("Bearer \(try await tokenProvider())", forHTTPHeaderField: "Authorization")
        return req
    }

    public func upload(localFile: URL, remotePath: String) async throws {
        let size = (try FileManager.default.attributesOfItem(atPath: localFile.path)[.size] as? Int64) ?? 0
        if size <= simpleUploadLimit {
            var req = try await authed(URL(string: itemPath(remotePath) + "/content")!, method: "PUT")
            req.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
            let (data, resp) = try await URLSession.shared.upload(for: req, fromFile: localFile)
            guard let http = resp as? HTTPURLResponse else { throw CloudStorageError.http(0, "不正な応答") }
            try HTTP.expectOK(data, http)
            return
        }
        // 大きいファイルはアップロードセッション
        var sreq = try await authed(URL(string: itemPath(remotePath) + "/createUploadSession")!, method: "POST")
        sreq.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let (sd, sr) = try await HTTP.send(sreq, body: try JSONSerialization.data(withJSONObject: ["item": ["@microsoft.graph.conflictBehavior": "replace"]]))
        try HTTP.expectOK(sd, sr)
        guard let uploadURL = (HTTP.json(sd)["uploadUrl"] as? String).flatMap(URL.init(string:)) else {
            throw CloudStorageError.http(sr.statusCode, "アップロードセッションURLがありません")
        }
        let handle = try FileHandle(forReadingFrom: localFile)
        defer { try? handle.close() }
        var offset: Int64 = 0
        while offset < size {
            let chunk = try handle.read(upToCount: chunkSize) ?? Data()
            if chunk.isEmpty { break }
            var put = URLRequest(url: uploadURL) // セッションURLには Authorization を付けない
            put.httpMethod = "PUT"
            put.setValue(String(chunk.count), forHTTPHeaderField: "Content-Length")
            put.setValue("bytes \(offset)-\(offset + Int64(chunk.count) - 1)/\(size)", forHTTPHeaderField: "Content-Range")
            let (d, r) = try await HTTP.send(put, body: chunk)
            try HTTP.expectOK(d, r)
            offset += Int64(chunk.count)
        }
    }

    public func download(remotePath: String, to localFile: URL) async throws {
        let (tmp, resp) = try await URLSession.shared.download(for: try await authed(URL(string: itemPath(remotePath) + "/content")!))
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw CloudStorageError.notFound(remotePath)
        }
        if FileManager.default.fileExists(atPath: localFile.path) { try FileManager.default.removeItem(at: localFile) }
        try FileManager.default.moveItem(at: tmp, to: localFile)
    }

    public func list(folder: String) async throws -> [CloudFileEntry] {
        let (data, resp) = try await HTTP.send(try await authed(URL(string: itemPath(folder) + "/children?$top=999")!))
        if resp.statusCode == 404 { return [] }
        try HTTP.expectOK(data, resp)
        let base = PathSanitizer.clean(folder)
        return ((HTTP.json(data)["value"] as? [[String: Any]]) ?? []).map { i in
            let name = i["name"] as? String ?? ""
            return CloudFileEntry(name: name, path: base.isEmpty ? name : "\(base)/\(name)",
                                  isFolder: i["folder"] != nil, size: (i["size"] as? NSNumber)?.int64Value ?? 0,
                                  modifiedAt: parseDate(i["lastModifiedDateTime"]))
        }
    }

    public func delete(remotePath: String) async throws {
        let (data, resp) = try await HTTP.send(try await authed(URL(string: itemPath(remotePath))!, method: "DELETE"))
        try HTTP.expectOK(data, resp, allow: [404])
    }

    public func quota() async throws -> CloudQuota? {
        let (data, resp) = try await HTTP.send(try await authed(URL(string: "\(graph)/me/drive?$select=quota")!))
        try HTTP.expectOK(data, resp)
        let q = HTTP.json(data)["quota"] as? [String: Any] ?? [:]
        return CloudQuota(usedBytes: (q["used"] as? NSNumber)?.int64Value ?? 0, totalBytes: (q["total"] as? NSNumber)?.int64Value)
    }
}

// MARK: - 独自ストレージクラウド（MacMini 専用HDD）

public final class SelfHostedStorage: CloudStorageProvider {
    public let kind: CloudProviderKind = .selfHosted
    private let baseURL: URL
    private let tokenProvider: () async throws -> String

    public init(baseURL: URL, tokenProvider: @escaping () async throws -> String) {
        self.baseURL = baseURL
        self.tokenProvider = tokenProvider
    }

    private func fileURL(_ remote: String) -> URL {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "?#")
        let p = PathSanitizer.components(remote).map { $0.addingPercentEncoding(withAllowedCharacters: allowed) ?? $0 }.joined(separator: "/")
        return URL(string: "api/v1/files/\(p)", relativeTo: baseURL)!.absoluteURL
    }

    private func authed(_ url: URL, method: String = "GET") async throws -> URLRequest {
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue("Bearer \(try await tokenProvider())", forHTTPHeaderField: "Authorization")
        req.setValue("TohoStudio-macOS", forHTTPHeaderField: "X-Toho-Client")
        return req
    }

    public func upload(localFile: URL, remotePath: String) async throws {
        var req = try await authed(fileURL(remotePath), method: "PUT")
        req.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        let (data, resp) = try await URLSession.shared.upload(for: req, fromFile: localFile)
        guard let http = resp as? HTTPURLResponse else { throw CloudStorageError.http(0, "不正な応答") }
        try HTTP.expectOK(data, http)
    }

    public func download(remotePath: String, to localFile: URL) async throws {
        let (tmp, resp) = try await URLSession.shared.download(for: try await authed(fileURL(remotePath)))
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw CloudStorageError.notFound(remotePath)
        }
        if FileManager.default.fileExists(atPath: localFile.path) { try FileManager.default.removeItem(at: localFile) }
        try FileManager.default.moveItem(at: tmp, to: localFile)
    }

    public func list(folder: String) async throws -> [CloudFileEntry] {
        var c = URLComponents(url: URL(string: "api/v1/list", relativeTo: baseURL)!.absoluteURL, resolvingAgainstBaseURL: false)!
        c.queryItems = [URLQueryItem(name: "path", value: PathSanitizer.clean(folder))]
        let (data, resp) = try await HTTP.send(try await authed(c.url!))
        try HTTP.expectOK(data, resp)
        return ((HTTP.json(data)["entries"] as? [[String: Any]]) ?? []).map { e in
            CloudFileEntry(name: e["name"] as? String ?? "", path: e["path"] as? String ?? "",
                           isFolder: e["is_folder"] as? Bool ?? false, size: (e["size"] as? NSNumber)?.int64Value ?? 0,
                           modifiedAt: (e["modified_at"] as? Double).map { Date(timeIntervalSince1970: $0) })
        }
    }

    public func delete(remotePath: String) async throws {
        let (data, resp) = try await HTTP.send(try await authed(fileURL(remotePath), method: "DELETE"))
        try HTTP.expectOK(data, resp, allow: [404])
    }

    public func quota() async throws -> CloudQuota? {
        let (data, resp) = try await HTTP.send(try await authed(URL(string: "api/v1/quota", relativeTo: baseURL)!.absoluteURL))
        try HTTP.expectOK(data, resp)
        let j = HTTP.json(data)
        return CloudQuota(usedBytes: (j["used_bytes"] as? NSNumber)?.int64Value ?? 0, totalBytes: (j["quota_bytes"] as? NSNumber)?.int64Value)
    }
}
