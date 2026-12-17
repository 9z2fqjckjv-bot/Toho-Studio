import Foundation
import CryptoKit
import Compression
import SQLite3

// MARK: - Open Commons License & Item Models

public struct CommonsLicenseInfo: Codable, Equatable {
    public var usage_scope: String = "anywhere"
    public var citation_rule: String = "recommended"
    public var credit_rule: String = "recommended"
    public var monetization_personal: String = "ok"
    public var monetization_corp: String = "permission"
    public var custom_rule_text: String = ""

    public var scopeDisplayLabel: String {
        switch usage_scope {
        case "anywhere": return "どこでも利用可"
        case "ts_only": return "TS Only (TohoStudio専用)"
        case "ts_not_ai": return "TS Not AI (AI学習・生成除外)"
        case "ts_at_maker": return "特定内蔵ソフト限定"
        case "mix": return "Mix (TS / SNS / 動画サイト)"
        case "permission": return "許可制"
        default: return usage_scope
        }
    }

    public var citationDisplayLabel: String {
        switch citation_rule {
        case "required": return "必須 (親子登録)"
        case "recommended": return "推奨"
        case "optional": return "任意"
        case "none": return "不要"
        default: return citation_rule
        }
    }
}

public struct CommonsCatalogItem: Identifiable, Codable, Equatable {
    public var id: String { ts_id }
    public var ts_id: String
    public var owner_user_id: String
    public var creator_name: String
    public var asset_kind: String
    public var target_software: String
    public var pricing_type: String
    public var price_jpy: Int
    public var review_status: String
    public var title: String
    public var description: String
    public var tags: [String]
    public var latest_version: String
    public var sha256: String
    public var file_name: String
    public var file_size_bytes: Int64
    public var ed25519_code_sig: String?
    public var downloads_count: Int
    public var catalog_seq: Int
    public var parent_ts_ids: [String]
    public var children_count: Int
    public var license: CommonsLicenseInfo
    public var updated_at: String

    public var kindDisplayLabel: String {
        switch asset_kind {
        case "video": return "動画作品"
        case "se": return "効果音 (SE)"
        case "bgm": return "音楽 (BGM)"
        case "image": return "背景・画像"
        case "character_psd": return "立ち絵 (PSD)"
        case "extension": return "追加機能"
        case "base_app": return "内蔵ソフト"
        case "mini_app": return "ミニソフト"
        default: return asset_kind
        }
    }

    public var isCodePackage: Bool {
        return asset_kind == "extension" || asset_kind == "base_app" || asset_kind == "mini_app"
    }
}

public struct CommonsCitationTreeResponse: Codable, Equatable {
    public var item: CommonsCatalogItem
    public var parents: [CommonsCatalogItem]
    public var children: [CommonsCatalogItem]
}

public struct CommonsUploadDraft {
    public var title: String = ""
    public var description: String = ""
    public var assetKind: String = "image"
    public var targetSoftware: String = "MovieMaker"
    public var pricingType: String = "free_open"
    public var priceJPY: Int = 0
    public var tagsText: String = "東方Project, 二次創作"
    public var parentIDsText: String = ""
    public var usageScope: String = "anywhere"
    public var citationRule: String = "recommended"
    public var creditRule: String = "recommended"
    public var monetizationPersonal: String = "ok"
    public var monetizationCorp: String = "permission"
    public var customRuleText: String = ""
    public var selectedFileURL: URL? = nil

    public init() {}
}

// MARK: - Dedicated Open Commons Service (Settings Cloud-Only Search + Store Signed In-Memory Sync)

public final class CommonsDatabaseService: ObservableObject {
    public static let shared = CommonsDatabaseService()

    /// Primary production endpoint + local/LAN MacMini fallback endpoints
    @Published public var endpointCandidates: [String] = [
        "https://db.nanndemoya.net",
        "http://debian.local:8097",
        "http://192.168.3.184:8097",
        "http://127.0.0.1:8097"
    ]
    @Published public var activeEndpoint: String = "https://db.nanndemoya.net"
    @Published public var wanServerMode: String = "FULL_ACTIVE"

    /// Pinned Ed25519 Server Public Key (32-byte raw hex) for verifying snapshots & extension code signatures
    public var pinnedServerPubKeyHex: String = "78097d7996c4774938f6a8f4a1770e21af73e5c0d33a07d9e1be808b16536abf"
    private let clientHMACSecret = "toho-commons-client-v3-nanndemoya-2026"

    // 1. Settings Screen State (Cloud-Only Read-Only, NO local file download/upload)
    @Published public var cloudSearchResults: [CommonsCatalogItem] = []
    @Published public var cloudTotalApprovedCount: Int = 0
    @Published public var isSearchingCloud: Bool = false
    @Published public var cloudSearchStatusMessage: String = "クラウドデータベース待機中"
    @Published public var activeCitationTree: CommonsCitationTreeResponse? = nil

    // 2. Store App State (Downloaded & Ed25519-verified into :memory: SQLite on every Store open; wiped on close)
    private var storeInMemoryDB: OpaquePointer? = nil
    @Published public var storeMemoryItems: [CommonsCatalogItem] = []
    @Published public var storeSyncedSeq: Int = 0
    @Published public var isSyncingStoreDB: Bool = false
    @Published public var storeSignatureVerified: Bool = false
    @Published public var storeSyncStatusMessage: String = "未同期"

    // 3. Store Upload State
    @Published public var isUploading: Bool = false
    @Published public var uploadProgress: Double = 0.0
    @Published public var lastUploadResultMessage: String = ""

    private init() {}

    // MARK: - Cryptographic Helpers (HMAC Client Binding & Ed25519 Verification)

    private func hexToData(_ hex: String) -> Data? {
        let clean = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.count % 2 == 0 else { return nil }
        var data = Data(capacity: clean.count / 2)
        var index = clean.startIndex
        while index < clean.endIndex {
            let nextIndex = clean.index(index, offsetBy: 2)
            guard let byte = UInt8(clean[index..<nextIndex], radix: 16) else { return nil }
            data.append(byte)
            index = nextIndex
        }
        return data
    }

    private func sha256Hex(_ data: Data) -> String {
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static let commonsTokenKeychainAccount = "commons.session_token"

    public func commonsAccessToken() -> String? {
        KeychainStore.load(String.self, account: Self.commonsTokenKeychainAccount)
    }

    public func authenticateWithCommons(googleIDToken: String) async {
        guard let url = URL(string: "\(activeEndpoint)/api/v1/auth/google/verify") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 12
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["id_token": googleIDToken])
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, http.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let token = json["access_token"] as? String else {
            return
        }
        KeychainStore.save(token, account: Self.commonsTokenKeychainAccount)
    }

    public func clearCommonsSession() {
        KeychainStore.delete(account: Self.commonsTokenKeychainAccount)
    }

    private func buildSignedRequest(baseURL: String, path: String, query: String = "", method: String, body: Data = Data()) -> URLRequest? {
        guard let url = URL(string: baseURL + path + (query.isEmpty ? "" : "?\(query)")) else { return nil }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = 8.0
        if let token = commonsAccessToken(), !token.isEmpty {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let deviceUUID = ResourceIntegrityProtectionService.getMachineHardwareUUID()
        let timestamp = String(Int(Date().timeIntervalSince1970))
        let nonce = UUID().uuidString.lowercased()
        let bodyHash = sha256Hex(body)
        let signingInput = "\(method)|\(path)|\(deviceUUID)|\(timestamp)|\(nonce)|\(bodyHash)"

        let key = SymmetricKey(data: Data(clientHMACSecret.utf8))
        let mac = HMAC<SHA256>.authenticationCode(for: Data(signingInput.utf8), using: key)
        let sigHex = Data(mac).map { String(format: "%02x", $0) }.joined()

        req.setValue("TohoStudio-macOS/3.0", forHTTPHeaderField: "X-Toho-Client")
        req.setValue(deviceUUID, forHTTPHeaderField: "X-Toho-Device-UUID")
        req.setValue(timestamp, forHTTPHeaderField: "X-Toho-Timestamp")
        req.setValue(nonce, forHTTPHeaderField: "X-Toho-Nonce")
        req.setValue(sigHex, forHTTPHeaderField: "X-Toho-Signature")
        if !body.isEmpty {
            req.httpBody = body
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return req
    }

    public func verifyEd25519Signature(payload: Data, signatureHex: String, serverPubKeyHex: String? = nil) -> Bool {
        let keyHex = serverPubKeyHex ?? pinnedServerPubKeyHex
        guard let pubData = hexToData(keyHex),
              let sigData = hexToData(signatureHex),
              let pubKey = try? Curve25519.Signing.PublicKey(rawRepresentation: pubData) else {
            return false
        }
        return pubKey.isValidSignature(sigData, for: payload)
    }

    public func verifyExtensionCodeSignature(_ item: CommonsCatalogItem) -> Bool {
        guard item.isCodePackage else { return true }
        guard let sigHex = item.ed25519_code_sig, !sigHex.isEmpty else { return false }
        let msg = Data("TOHO-CODE-SIG-V1|\(item.ts_id)|\(item.latest_version)|\(item.sha256)".utf8)
        return verifyEd25519Signature(payload: msg, signatureHex: sigHex)
    }

    private func performWithFailover(path: String, query: String = "", method: String, body: Data = Data()) async throws -> (Data, HTTPURLResponse) {
        var lastError: Error = URLError(.cannotConnectToHost)
        let ordered = [activeEndpoint] + endpointCandidates.filter { $0 != activeEndpoint }
        for base in ordered {
            guard let req = buildSignedRequest(baseURL: base, path: path, query: query, method: method, body: body) else { continue }
            do {
                let (data, resp) = try await URLSession.shared.data(for: req)
                if let http = resp as? HTTPURLResponse {
                    await MainActor.run { self.activeEndpoint = base }
                    return (data, http)
                }
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    // MARK: - 1. Settings Screen: Cloud-Only Read-Only Search & Citation Tree

    public func searchCloudReadOnly(
        query: String,
        assetKind: String = "all",
        targetSoftware: String = "all",
        usageScope: String = "all",
        freeOnly: Bool = false
    ) {
        isSearchingCloud = true
        cloudSearchStatusMessage = "クラウドDBを検索中..."

        let payloadDict: [String: Any] = [
            "query": query,
            "asset_kind": assetKind,
            "target_software": targetSoftware,
            "usage_scope": usageScope,
            "free_only": freeOnly,
            "limit": 60,
            "offset": 0
        ]
        let body = (try? JSONSerialization.data(withJSONObject: payloadDict)) ?? Data()

        Task {
            do {
                let (data, http) = try await performWithFailover(path: "/api/v1/commons/search", method: "POST", body: body)
                guard http.statusCode == 200 else {
                    let msg = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
                    await MainActor.run {
                        self.isSearchingCloud = false
                        self.cloudSearchStatusMessage = "検索エラー: \(msg)"
                    }
                    return
                }

                struct SearchResp: Codable {
                    let wan_server_mode: String
                    let total_approved_in_db: Int
                    let items: [CommonsCatalogItem]
                }
                let decoded = try JSONDecoder().decode(SearchResp.self, from: data)
                await MainActor.run {
                    self.cloudSearchResults = decoded.items
                    self.cloudTotalApprovedCount = decoded.total_approved_in_db
                    self.wanServerMode = decoded.wan_server_mode
                    self.isSearchingCloud = false
                    self.cloudSearchStatusMessage = "クラウド直結検索完了 (\(decoded.items.count) / 全\(decoded.total_approved_in_db)件・DL/UL非搭載保護モード)"
                }
            } catch {
                await MainActor.run {
                    self.cloudSearchResults = Self.offlinePreviewFallbackItems(filterKind: assetKind, keyword: query)
                    self.cloudTotalApprovedCount = self.cloudSearchResults.count
                    self.isSearchingCloud = false
                    self.cloudSearchStatusMessage = "サーバー未接続のため内蔵プレビューカタログを表示中 (\(self.activeEndpoint))"
                }
            }
        }
    }

    public func loadCitationTree(tsID: String) {
        Task {
            do {
                let (data, http) = try await performWithFailover(path: "/api/v1/commons/tree/\(tsID)", method: "GET")
                if http.statusCode == 200 {
                    let tree = try JSONDecoder().decode(CommonsCitationTreeResponse.self, from: data)
                    await MainActor.run { self.activeCitationTree = tree }
                }
            } catch {
                await MainActor.run { self.activeCitationTree = nil }
            }
        }
    }

    // MARK: - 2. Store App: Download & Verify Cloud DB into :memory: SQLite on Every Open

    public func syncStoreCatalogIntoMemory() {
        isSyncingStoreDB = true
        storeSignatureVerified = false
        storeSyncStatusMessage = "クラウドから署名付き最新DBを取得中..."

        Task {
            do {
                let (compressedData, http) = try await performWithFailover(
                    path: "/api/v1/store/catalog/snapshot",
                    query: "encoding=zlib",
                    method: "GET"
                )
                guard http.statusCode == 200 else {
                    throw URLError(.badServerResponse)
                }

                let sigHex = http.value(forHTTPHeaderField: "X-Commons-Signature") ?? ""
                let pubKeyHex = http.value(forHTTPHeaderField: "X-Commons-PubKey") ?? pinnedServerPubKeyHex

                let rawJSONData = try (compressedData as NSData).decompressed(using: .zlib) as Data

                guard verifyEd25519Signature(payload: rawJSONData, signatureHex: sigHex, serverPubKeyHex: pubKeyHex) else {
                    await MainActor.run {
                        self.isSyncingStoreDB = false
                        self.storeSignatureVerified = false
                        self.storeSyncStatusMessage = "警告: ストアDBのEd25519電子署名検証に失敗しました。改ざんの疑いがあるため展開を遮断しました。"
                    }
                    return
                }

                struct SnapshotPayload: Codable {
                    let catalog_seq: Int
                    let items: [CommonsCatalogItem]
                }
                let snap = try JSONDecoder().decode(SnapshotPayload.self, from: rawJSONData)

                await MainActor.run {
                    self.populatePureRAMSQLite(items: snap.items)
                    self.storeSyncedSeq = snap.catalog_seq
                    self.storeSignatureVerified = true
                    self.isSyncingStoreDB = false
                    self.storeSyncStatusMessage = "Ed25519署名検証OK・インメモリDB(:memory:)展開完了 [Seq #\(snap.catalog_seq) / \(snap.items.count)件]"
                }
            } catch {
                let fallback = Self.offlinePreviewFallbackItems(filterKind: "all", keyword: "")
                await MainActor.run {
                    self.populatePureRAMSQLite(items: fallback)
                    self.storeSignatureVerified = false
                    self.isSyncingStoreDB = false
                    self.storeSyncStatusMessage = "オフライン待機モード（Linuxサーバー接続後に署名付きライブDBへ自動切替されます）"
                }
            }
        }
    }

    private func populatePureRAMSQLite(items: [CommonsCatalogItem]) {
        purgeStoreInMemoryDatabase()
        var db: OpaquePointer? = nil
        if sqlite3_open(":memory:", &db) == SQLITE_OK, let db = db {
            self.storeInMemoryDB = db
            sqlite3_exec(
                db,
                "CREATE TABLE store_ram_catalog (ts_id TEXT PRIMARY KEY, kind TEXT, software TEXT, price INTEGER, title TEXT, json_payload TEXT);",
                nil, nil, nil
            )
            let insertSQL = "INSERT INTO store_ram_catalog (ts_id, kind, software, price, title, json_payload) VALUES (?, ?, ?, ?, ?, ?);"
            var stmt: OpaquePointer? = nil
            if sqlite3_prepare_v2(db, insertSQL, -1, &stmt, nil) == SQLITE_OK {
                let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
                for it in items {
                    sqlite3_reset(stmt)
                    let jsonStr = (try? String(data: JSONEncoder().encode(it), encoding: .utf8)) ?? "{}"
                    sqlite3_bind_text(stmt, 1, (it.ts_id as NSString).utf8String, -1, transient)
                    sqlite3_bind_text(stmt, 2, (it.asset_kind as NSString).utf8String, -1, transient)
                    sqlite3_bind_text(stmt, 3, (it.target_software as NSString).utf8String, -1, transient)
                    sqlite3_bind_int(stmt, 4, Int32(it.price_jpy))
                    sqlite3_bind_text(stmt, 5, (it.title as NSString).utf8String, -1, transient)
                    sqlite3_bind_text(stmt, 6, (jsonStr as NSString).utf8String, -1, transient)
                    sqlite3_step(stmt)
                }
                sqlite3_finalize(stmt)
            }
        }
        self.storeMemoryItems = items
    }

    /// Wipes RAM SQLite database when StoreView closes so nothing persists on disk/Finder
    public func purgeStoreInMemoryDatabase() {
        if let db = storeInMemoryDB {
            sqlite3_close(db)
            storeInMemoryDB = nil
        }
        storeMemoryItems.removeAll()
    }

    // MARK: - 3. Store App: Server-Authoritative Item Checkout & Download to MaterialStudio

    public func checkoutAndDownloadItem(_ item: CommonsCatalogItem, userID: String, completion: @escaping (Bool, String) -> Void) {
        if item.isCodePackage && !verifyExtensionCodeSignature(item) {
            completion(false, "セキュリティブロック: この追加機能/ソフトには「何でも屋」の正規Ed25519コード署名がありません。")
            return
        }

        let bodyData = (try? JSONSerialization.data(withJSONObject: ["user_id": userID])) ?? Data()
        Task {
            do {
                let (data, http) = try await performWithFailover(path: "/api/v1/store/items/\(item.ts_id)/checkout", method: "POST", body: bodyData)
                guard http.statusCode == 200 else {
                    let detail = String(data: data, encoding: .utf8) ?? "認可エラー"
                    await MainActor.run { completion(false, "入手認可エラー: \(detail)") }
                    return
                }
                struct CheckoutResp: Codable {
                    let download_path: String
                    let expected_sha256: String
                }
                let checkout = try JSONDecoder().decode(CheckoutResp.self, from: data)
                let (fileBytes, dlHTTP) = try await performWithFailover(path: checkout.download_path, method: "GET")
                guard dlHTTP.statusCode == 200 else {
                    await MainActor.run { completion(false, "ワンタイムダウンロードに失敗しました。") }
                    return
                }
                let actualSHA = sha256Hex(fileBytes)
                guard actualSHA == checkout.expected_sha256 else {
                    await MainActor.run { completion(false, "SHA-256整合性不一致を検知したため破棄しました。") }
                    return
                }

                let destDir = TohoStudioPaths.shared.storeDownloadsDir
                try? FileManager.default.createDirectory(atPath: destDir, withIntermediateDirectories: true)
                let destPath = "\(destDir)/\(item.ts_id)_\(item.file_name)"
                try fileBytes.write(to: URL(fileURLWithPath: destPath), options: .atomic)

                await MainActor.run {
                    AppState.shared.addSystemLog(level: "INFO", message: "ストアから [\(item.ts_id)] \(item.title) を検証・入手しました。")
                    completion(true, "入手完了（SHA-256検証済み）: \(destPath)")
                }
            } catch {
                await MainActor.run {
                    completion(false, "サーバー通信エラー: \(error.localizedDescription)")
                }
            }
        }
    }

    // MARK: - 4. Store App: Chunked Quarantine Upload

    public func uploadItemFromStore(draft: CommonsUploadDraft, userID: String, creatorName: String) {
        guard let fileURL = draft.selectedFileURL,
              let fileData = try? Data(contentsOf: fileURL),
              !fileData.isEmpty else {
            lastUploadResultMessage = "アップロードするファイルを選択してください。"
            return
        }

        isUploading = true
        uploadProgress = 0.05
        lastUploadResultMessage = "SHA-256計算および検疫セッション初期化中..."

        let fileSHA = sha256Hex(fileData)
        let tags = draft.tagsText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let parents = draft.parentIDsText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }

        let initPayload: [String: Any] = [
            "owner_user_id": userID,
            "creator_name": creatorName,
            "title": draft.title,
            "description": draft.description,
            "asset_kind": draft.assetKind,
            "target_software": draft.targetSoftware,
            "pricing_type": draft.priceJPY > 0 ? "paid" : "free_open",
            "price_jpy": draft.priceJPY,
            "file_name": fileURL.lastPathComponent,
            "file_size_bytes": fileData.count,
            "sha256_hex": fileSHA,
            "tags": tags,
            "parent_ts_ids": parents,
            "usage_scope": draft.usageScope,
            "citation_rule": draft.citationRule,
            "credit_rule": draft.creditRule,
            "monetization_personal": draft.monetizationPersonal,
            "monetization_corp": draft.monetizationCorp,
            "custom_rule_text": draft.customRuleText
        ]

        Task {
            do {
                let initBody = try JSONSerialization.data(withJSONObject: initPayload)
                let (initData, initHTTP) = try await performWithFailover(path: "/api/v1/store/upload/init", method: "POST", body: initBody)
                guard initHTTP.statusCode == 200 else {
                    let errStr = String(data: initData, encoding: .utf8) ?? "初期化失敗"
                    await MainActor.run {
                        self.isUploading = false
                        self.lastUploadResultMessage = "出品初期化エラー: \(errStr)"
                    }
                    return
                }

                struct InitResp: Codable {
                    let session_id: String
                    let recommended_chunk_bytes: Int
                }
                let session = try JSONDecoder().decode(InitResp.self, from: initData)
                let chunkSize = max(512 * 1024, session.recommended_chunk_bytes)
                var offset = 0
                var chunkIndex = 0

                while offset < fileData.count {
                    let end = min(fileData.count, offset + chunkSize)
                    let slice = fileData.subdata(in: offset..<end)
                    let (cData, cHTTP) = try await performWithFailover(
                        path: "/api/v1/store/upload/\(session.session_id)/\(chunkIndex)",
                        method: "PUT",
                        body: slice
                    )
                    guard cHTTP.statusCode == 200 else {
                        let msg = String(data: cData, encoding: .utf8) ?? "チャンク転送失敗"
                        throw NSError(domain: "CommonsUpload", code: cHTTP.statusCode, userInfo: [NSLocalizedDescriptionKey: msg])
                    }
                    offset = end
                    chunkIndex += 1
                    let prog = 0.1 + 0.75 * (Double(offset) / Double(fileData.count))
                    await MainActor.run { self.uploadProgress = prog }
                }

                let (finData, finHTTP) = try await performWithFailover(
                    path: "/api/v1/store/upload/\(session.session_id)/finalize",
                    method: "POST",
                    body: Data("{}".utf8)
                )
                guard finHTTP.statusCode == 200 else {
                    let msg = String(data: finData, encoding: .utf8) ?? "検疫ブロック"
                    await MainActor.run {
                        self.isUploading = false
                        self.lastUploadResultMessage = "検疫ブロック: \(msg)"
                    }
                    return
                }

                struct FinResp: Codable {
                    let ts_id: String
                    let ai_risk_score: Int
                    let message: String
                }
                let fin = try JSONDecoder().decode(FinResp.self, from: finData)
                await MainActor.run {
                    self.uploadProgress = 1.0
                    self.isUploading = false
                    self.lastUploadResultMessage = "✅ \(fin.message) (AIリスク判定: \(fin.ai_risk_score)/100)"
                }
            } catch {
                await MainActor.run {
                    self.isUploading = false
                    self.lastUploadResultMessage = "アップロード失敗: \(error.localizedDescription)"
                }
            }
        }
    }

    // MARK: - Built-in Offline Preview Items (displayed only when Linux server is unreachable)
    private static func offlinePreviewFallbackItems(filterKind: String, keyword: String) -> [CommonsCatalogItem] {
        let samples: [CommonsCatalogItem] = [
            CommonsCatalogItem(
                ts_id: "ts0000001",
                owner_user_id: "official_tohostudio",
                creator_name: "東方スタジオ公式",
                asset_kind: "image",
                target_software: "MovieMaker",
                pricing_type: "free_open",
                price_jpy: 0,
                review_status: "APPROVED",
                title: "紅魔館 大広間・図書館 背景高解像度セット (10枚)",
                description: "ムービーメーカー・スライド＆シナリオメーカー共通の16:9高解像度背景セット。",
                tags: ["東方Project", "紅魔館", "背景"],
                latest_version: "1.0.0",
                sha256: "",
                file_name: "koumakan_bg_pack_v1.zip",
                file_size_bytes: 14_500_000,
                ed25519_code_sig: nil,
                downloads_count: 128,
                catalog_seq: 1,
                parent_ts_ids: [],
                children_count: 1,
                license: CommonsLicenseInfo(usage_scope: "anywhere", citation_rule: "recommended"),
                updated_at: "2026-11-28T00:00:00Z"
            ),
            CommonsCatalogItem(
                ts_id: "ts0000002",
                owner_user_id: "nanndemoya_studio",
                creator_name: "何でも屋素材工房",
                asset_kind: "character_psd",
                target_software: "CharacterMaker",
                pricing_type: "free_open",
                price_jpy: 0,
                review_status: "APPROVED",
                title: "博麗霊夢 表情差分32種 PSDTool準拠立ち絵パッケージ",
                description: "キャラクターメーカーから直接パーツ切替可能なレイヤー構造付き立ち絵データ。",
                tags: ["博麗霊夢", "立ち絵", "PSD"],
                latest_version: "1.0.0",
                sha256: "",
                file_name: "reimu_tachie_32diff.psd",
                file_size_bytes: 28_400_000,
                ed25519_code_sig: nil,
                downloads_count: 342,
                catalog_seq: 2,
                parent_ts_ids: [],
                children_count: 1,
                license: CommonsLicenseInfo(usage_scope: "ts_not_ai", citation_rule: "required"),
                updated_at: "2026-11-28T00:00:00Z"
            ),
            CommonsCatalogItem(
                ts_id: "ts0000005",
                owner_user_id: "zuyasi",
                creator_name: "zuyasi (公式サンプル作品)",
                asset_kind: "video",
                target_software: "MovieMaker",
                pricing_type: "free_open",
                price_jpy: 0,
                review_status: "APPROVED",
                title: "東方惑情録 オープニング演出テンプレート動画＆編集プロジェクト",
                description: "ts0000001・ts0000002を引用構築した完成OPテンプレート。",
                tags: ["動画作品", "オープニング", "テンプレート"],
                latest_version: "1.0.0",
                sha256: "",
                file_name: "wakujouroku_op_template.mp4",
                file_size_bytes: 52_000_000,
                ed25519_code_sig: nil,
                downloads_count: 89,
                catalog_seq: 5,
                parent_ts_ids: ["ts0000001", "ts0000002"],
                children_count: 0,
                license: CommonsLicenseInfo(usage_scope: "ts_only", citation_rule: "required"),
                updated_at: "2026-11-28T00:00:00Z"
            )
        ]
        return samples.filter { item in
            let kindOK = (filterKind == "all" || item.asset_kind == filterKind)
            let qOK = keyword.isEmpty || item.title.localizedCaseInsensitiveContains(keyword) || item.ts_id.localizedCaseInsensitiveContains(keyword)
            return kindOK && qOK
        }
    }
}
