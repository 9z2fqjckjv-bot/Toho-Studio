import Foundation
import SwiftUI

/// 接続中のアカウント／ストレージの情報（秘密情報は含まない。トークンはキーチェーン）
public struct CloudConnection: Codable, Identifiable {
    public var id: String { kind.rawValue }
    public var kind: CloudProviderKind
    public var accountId: String
    public var email: String
    public var displayName: String
    public var domain: String?
    public var connectedAt: Date
    /// 独自ストレージ: テナント名・種別（personal / organization）
    public var note: String?
}

/// 保存先の設定
public struct StorageDestination: Codable, Equatable {
    public var kind: CloudProviderKind
    /// ローカルにも常にコピーを残すか（クラウド障害時の保険）
    public var keepLocalCopy: Bool

    public static let localOnly = StorageDestination(kind: .local, keepLocalCopy: true)
}

public struct CloudSyncFailure: Identifiable {
    public let id = UUID()
    public let localFile: URL
    public let remotePath: String
    public let destination: CloudProviderKind
    public let message: String
    public let date: Date
}

/// ログイン・認証とクラウド保存先を一元管理する。
///
/// - ログイン（利用者の身元）: Google(個人) / NanndemoyaCloud / Google Cloud / iCloud / ローカルアカウント
/// - 保存先のみ接続: OneDrive / 独自ストレージクラウド（MacMini 専用HDD）
@MainActor
public final class AccountAuthManager: ObservableObject {
    public static let shared = AccountAuthManager()

    @Published public private(set) var connections: [CloudProviderKind: CloudConnection] = [:]
    @Published public private(set) var primaryLogin: CloudProviderKind? = nil
    @Published public var destinations: [StorageContentKind: StorageDestination] = [:] {
        didSet { persistDestinations() }
    }
    @Published public var config: CloudAuthConfig
    @Published public private(set) var busyProvider: CloudProviderKind? = nil
    @Published public var lastError: String? = nil
    @Published public private(set) var pendingUploads: Int = 0
    @Published public private(set) var lastSyncMessage: String = "未同期"
    @Published public private(set) var failures: [CloudSyncFailure] = []

    private let defaults = UserDefaults.standard
    private let connectionsKey = "TohoStudio.CloudConnections.v1"
    private let primaryKey = "TohoStudio.PrimaryLogin.v1"
    private let destinationsKey = "TohoStudio.CloudStorageDestinations.v1"
    private var driveStorages: [CloudProviderKind: GoogleDriveStorage] = [:]

    private init() {
        config = CloudAuthConfig.load()
        restore()
    }

    // MARK: 永続化

    private func restore() {
        if let data = defaults.data(forKey: connectionsKey),
           let list = try? JSONDecoder().decode([CloudConnection].self, from: data) {
            connections = Dictionary(uniqueKeysWithValues: list.map { ($0.kind, $0) })
        }
        if let raw = defaults.string(forKey: primaryKey), let k = CloudProviderKind(rawValue: raw), connections[k] != nil || k == .local {
            primaryLogin = k
        }
        if let data = defaults.data(forKey: destinationsKey),
           let dict = try? JSONDecoder().decode([String: StorageDestination].self, from: data) {
            var out: [StorageContentKind: StorageDestination] = [:]
            for (k, v) in dict { if let ck = StorageContentKind(rawValue: k) { out[ck] = v } }
            destinations = out
        }
        for c in StorageContentKind.allCases where destinations[c] == nil {
            destinations[c] = .localOnly
        }
        if let p = primaryLogin, let conn = connections[p] {
            applyToAppState(conn)
        }
    }

    private func persistConnections() {
        if let data = try? JSONEncoder().encode(Array(connections.values)) {
            defaults.set(data, forKey: connectionsKey)
        }
        defaults.set(primaryLogin?.rawValue, forKey: primaryKey)
    }

    private func persistDestinations() {
        var dict: [String: StorageDestination] = [:]
        for (k, v) in destinations { dict[k.rawValue] = v }
        if let data = try? JSONEncoder().encode(dict) { defaults.set(data, forKey: destinationsKey) }
    }

    public func saveConfig() {
        config.save()
        driveStorages.removeAll()
    }

    public func isConnected(_ kind: CloudProviderKind) -> Bool {
        kind == .local ? true : connections[kind] != nil
    }

    // MARK: OAuth エンドポイント

    private func googleClient() throws -> GoogleInstalledClient {
        guard let c = GoogleInstalledClient.load(path: config.google.clientSecretJSONPath) else {
            throw OAuthError.configurationMissing("Google OAuth クライアント JSON（デスクトップ アプリ）のパスを設定してください。")
        }
        return c
    }

    private func endpoint(for kind: CloudProviderKind) throws -> OAuthEndpoint {
        switch kind {
        case .googlePersonal, .nanndemoyaCloud, .googleCloud:
            let c = try googleClient()
            var scopes = ["openid", "email", "profile"]
            var extra = ["access_type": "offline", "prompt": "consent select_account"]
            switch kind {
            case .googlePersonal:
                scopes.append("https://www.googleapis.com/auth/drive.file")
            case .nanndemoyaCloud:
                scopes.append("https://www.googleapis.com/auth/drive.file")
                // 組織（Workspace）アカウントのみをアカウント選択画面に表示
                extra["hd"] = config.nanndemoya.allowedDomains.count == 1 ? config.nanndemoya.allowedDomains[0] : "*"
            default:
                scopes.append("https://www.googleapis.com/auth/devstorage.read_write")
            }
            return OAuthEndpoint(
                authorizeURL: URL(string: c.installed.auth_uri ?? "https://accounts.google.com/o/oauth2/v2/auth")!,
                tokenURL: URL(string: c.installed.token_uri ?? "https://oauth2.googleapis.com/token")!,
                clientId: c.installed.client_id,
                clientSecret: c.installed.client_secret,
                scopes: scopes,
                extraAuthorizeParams: extra
            )
        case .oneDrive:
            guard !config.microsoft.clientId.isEmpty else {
                throw OAuthError.configurationMissing("Microsoft Entra ID アプリ登録のクライアントIDを設定してください。")
            }
            let tenant = config.microsoft.tenant.isEmpty ? "common" : config.microsoft.tenant
            return OAuthEndpoint(
                authorizeURL: URL(string: "https://login.microsoftonline.com/\(tenant)/oauth2/v2.0/authorize")!,
                tokenURL: URL(string: "https://login.microsoftonline.com/\(tenant)/oauth2/v2.0/token")!,
                clientId: config.microsoft.clientId,
                clientSecret: nil,
                scopes: ["openid", "profile", "email", "offline_access", "User.Read", "Files.ReadWrite.AppFolder"],
                extraAuthorizeParams: ["prompt": "select_account"]
            )
        default:
            throw OAuthError.configurationMissing("\(kind.displayName) は OAuth を使用しません")
        }
    }

    private func tokenAccount(_ kind: CloudProviderKind) -> String { "token.\(kind.rawValue)" }

    /// 有効なアクセストークンを返す（期限切れなら自動更新）
    public func accessToken(for kind: CloudProviderKind) async throws -> String {
        guard var tokens = KeychainStore.load(OAuthTokenSet.self, account: tokenAccount(kind)) else {
            throw CloudStorageError.notConnected(kind)
        }
        if tokens.isExpired {
            guard let refresh = tokens.refreshToken else { throw CloudStorageError.notConnected(kind) }
            if kind == .selfHosted {
                tokens = try await selfHostedRefresh(refreshToken: refresh)
            } else {
                tokens = try await OAuth2Client.refresh(try endpoint(for: kind), refreshToken: refresh)
            }
            KeychainStore.save(tokens, account: tokenAccount(kind))
        }
        return tokens.accessToken
    }

    // MARK: ログイン／接続

    /// OAuth 系プロバイダ（Google 個人 / NanndemoyaCloud / Google Cloud / OneDrive）
    public func connectOAuth(_ kind: CloudProviderKind) async {
        busyProvider = kind
        lastError = nil
        defer { busyProvider = nil }
        do {
            let tokens = try await OAuth2Client.authorize(try endpoint(for: kind))
            guard let idt = tokens.idToken, let claims = IDTokenClaims(jwt: idt) else {
                throw OAuthError.invalidIdentity("ID トークンがありません")
            }
            let conn = try validateIdentity(kind: kind, claims: claims)
            KeychainStore.save(tokens, account: tokenAccount(kind))
            register(conn)
            if [.googlePersonal, .nanndemoyaCloud, .googleCloud].contains(kind) {
                Task.detached {
                    await CloudVirtualLinuxService.shared.authenticateWithGateway(googleIDToken: idt)
                    await CommonsDatabaseService.shared.authenticateWithCommons(googleIDToken: idt)
                }
            }
        } catch {
            fail(kind, error)
        }
    }

    private func validateIdentity(kind: CloudProviderKind, claims: IDTokenClaims) throws -> CloudConnection {
        guard let sub = claims.subject, let email = claims.email else {
            throw OAuthError.invalidIdentity("アカウントIDまたはメールアドレスを取得できません")
        }
        let allowed = Set(config.nanndemoya.allowedDomains.map { $0.lowercased() })
        let hd = claims.hostedDomain?.lowercased()
        switch kind {
        case .googlePersonal, .googleCloud:
            guard claims.emailVerified else { throw OAuthError.invalidIdentity("メールアドレスが未確認のGoogleアカウントです") }
            if let hd = hd, allowed.contains(hd) {
                throw OAuthError.invalidIdentity("@\(hd) は NanndemoyaCloud のアカウントです。「NanndemoyaCloud」からログインしてください。")
            }
        case .nanndemoyaCloud:
            // URL パラメータではなく、Google が発行した ID トークンの hd クレームで判定（完全一致）
            guard let hd = hd, allowed.contains(hd), email.lowercased().hasSuffix("@" + hd) else {
                throw OAuthError.invalidIdentity("NanndemoyaCloud（\(config.nanndemoya.allowedDomains.joined(separator: ", "))）の組織アカウントではありません: \(email)")
            }
        default:
            break
        }
        return CloudConnection(kind: kind, accountId: sub, email: email, displayName: claims.name ?? email,
                               domain: hd, connectedAt: Date(), note: nil)
    }

    /// iCloud: Sign in with Apple + iCloud Drive
    public func connectICloud() async {
        busyProvider = .iCloud
        lastError = nil
        defer { busyProvider = nil }
        do {
            _ = try ICloudDrive.makeStorage()
            let cred = try await AppleSignInCoordinator().signIn()
            let name = [cred.fullName?.familyName, cred.fullName?.givenName].compactMap { $0 }.joined(separator: " ")
            // email / 氏名は初回承認時のみ返されるため、既存接続の値を引き継ぐ
            let prev = connections[.iCloud]
            let conn = CloudConnection(kind: .iCloud, accountId: cred.user,
                                       email: cred.email ?? prev?.email ?? "Apple ID",
                                       displayName: name.isEmpty ? (prev?.displayName ?? "Apple ID ユーザー") : name,
                                       domain: nil, connectedAt: Date(), note: nil)
            register(conn)
        } catch {
            fail(.iCloud, error)
        }
    }

    /// iCloud Drive を保存先としてだけ使う（Sign in with Apple 未設定の環境向け）
    public func connectICloudDriveStorageOnly() {
        do {
            _ = try ICloudDrive.makeStorage()
            let conn = CloudConnection(kind: .iCloud, accountId: "icloud-drive", email: "iCloud Drive（このMac）",
                                       displayName: "iCloud Drive", domain: nil, connectedAt: Date(), note: "storage-only")
            connections[.iCloud] = conn
            persistConnections()
            AppState.shared.addSystemLog(level: "INFO", message: "iCloud Drive を保存先として接続しました。")
        } catch {
            fail(.iCloud, error)
        }
    }

    public func createLocalAccount(username: String, displayName: String, password: String) {
        do {
            let rec = try LocalAccountStore.create(username: username, displayName: displayName, password: password)
            AppState.shared.addSystemLog(level: "INFO", message: "ローカルアカウント [\(rec.username)] を作成しました。")
            signInLocal(username: username, password: password)
        } catch {
            fail(.local, error)
        }
    }

    public func signInLocal(username: String, password: String) {
        do {
            let rec = try LocalAccountStore.verify(username: username, password: password)
            let conn = CloudConnection(kind: .local, accountId: "local:\(rec.username)", email: "\(rec.username)@local",
                                       displayName: rec.displayName, domain: nil, connectedAt: Date(), note: nil)
            register(conn)
        } catch {
            fail(.local, error)
        }
    }

    // MARK: 独自ストレージクラウド

    private func selfHostedBaseURL() throws -> URL {
        let s = config.selfHosted.serverURL.trimmingCharacters(in: .whitespaces)
        guard let url = URL(string: s.hasSuffix("/") ? s : s + "/"), let scheme = url.scheme else {
            throw CloudStorageError.notConfigured("独自ストレージサーバのURLを設定してください。")
        }
        // 通信内容（パスワード・作品データ）保護のため、ループバック以外は HTTPS 必須
        let isLoopback = ["127.0.0.1", "localhost", "::1"].contains(url.host ?? "")
        guard scheme == "https" || (scheme == "http" && isLoopback) else {
            throw CloudStorageError.notConfigured("独自ストレージサーバには https:// のURLを指定してください。")
        }
        return url
    }

    private func parseSelfHostedTokens(_ data: Data) throws -> (OAuthTokenSet, [String: Any]) {
        let j = HTTP.json(data)
        guard let access = j["access_token"] as? String else { throw OAuthError.tokenExchangeFailed("アクセストークンがありません") }
        let exp = (j["expires_in"] as? Double) ?? 3600
        return (OAuthTokenSet(accessToken: access, refreshToken: j["refresh_token"] as? String, idToken: nil,
                              expiresAt: Date().addingTimeInterval(exp), scope: nil), j)
    }

    private func selfHostedRefresh(refreshToken: String) async throws -> OAuthTokenSet {
        var req = URLRequest(url: URL(string: "api/v1/auth/refresh", relativeTo: try selfHostedBaseURL())!.absoluteURL)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let (data, resp) = try await HTTP.send(req, body: try JSONSerialization.data(withJSONObject: ["refresh_token": refreshToken]))
        try HTTP.expectOK(data, resp)
        return try parseSelfHostedTokens(data).0
    }

    private func finishSelfHosted(data: Data) throws {
        let (tokens, j) = try parseSelfHostedTokens(data)
        let user = j["user"] as? [String: Any] ?? [:]
        let tenant = j["tenant"] as? [String: Any] ?? [:]
        let username = user["username"] as? String ?? "user"
        let tenantName = tenant["name"] as? String ?? config.selfHosted.tenantId
        let tenantType = (tenant["type"] as? String) == "organization" ? "組織" : "個人"
        KeychainStore.save(tokens, account: tokenAccount(.selfHosted))
        let conn = CloudConnection(kind: .selfHosted, accountId: "\(config.selfHosted.tenantId):\(username)",
                                   email: user["email"] as? String ?? username,
                                   displayName: user["display_name"] as? String ?? username,
                                   domain: nil, connectedAt: Date(), note: "\(tenantName)（\(tenantType)）")
        connections[.selfHosted] = conn
        persistConnections()
        AppState.shared.addSystemLog(level: "INFO", message: "独自ストレージクラウド [\(conn.note ?? "")] に接続しました。")
    }

    /// サーバーに登録されたアカウント（ローカルアカウント利用者向け）で接続
    public func connectSelfHosted(username: String, password: String) async {
        busyProvider = .selfHosted
        lastError = nil
        defer { busyProvider = nil }
        do {
            var req = URLRequest(url: URL(string: "api/v1/auth/login", relativeTo: try selfHostedBaseURL())!.absoluteURL)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue("TohoStudio-macOS", forHTTPHeaderField: "X-Toho-Client")
            let body = try JSONSerialization.data(withJSONObject: [
                "tenant_id": config.selfHosted.tenantId, "username": username, "password": password
            ])
            let (data, resp) = try await HTTP.send(req, body: body)
            try HTTP.expectOK(data, resp)
            try finishSelfHosted(data: data)
        } catch {
            fail(.selfHosted, error)
        }
    }

    /// Google / NanndemoyaCloud でログイン済みの場合、その ID トークンをサーバーで署名検証して接続（組織向け）
    public func connectSelfHostedWithGoogle(using kind: CloudProviderKind) async {
        busyProvider = .selfHosted
        lastError = nil
        defer { busyProvider = nil }
        do {
            guard var tokens = KeychainStore.load(OAuthTokenSet.self, account: tokenAccount(kind)) else {
                throw CloudStorageError.notConnected(kind)
            }
            if tokens.isExpired || tokens.idToken == nil, let r = tokens.refreshToken {
                tokens = try await OAuth2Client.refresh(try endpoint(for: kind), refreshToken: r)
                KeychainStore.save(tokens, account: tokenAccount(kind))
            }
            guard let idt = tokens.idToken else { throw OAuthError.invalidIdentity("ID トークンを取得できません。再ログインしてください。") }
            var req = URLRequest(url: URL(string: "api/v1/auth/google", relativeTo: try selfHostedBaseURL())!.absoluteURL)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue("TohoStudio-macOS", forHTTPHeaderField: "X-Toho-Client")
            let (data, resp) = try await HTTP.send(req, body: try JSONSerialization.data(withJSONObject: [
                "tenant_id": config.selfHosted.tenantId, "id_token": idt
            ]))
            try HTTP.expectOK(data, resp)
            try finishSelfHosted(data: data)
        } catch {
            fail(.selfHosted, error)
        }
    }

    // MARK: 切断

    public func disconnect(_ kind: CloudProviderKind) {
        let tokenAcc = tokenAccount(kind)
        if kind == .selfHosted, let tokens = KeychainStore.load(OAuthTokenSet.self, account: tokenAcc),
           let base = try? selfHostedBaseURL() {
            var req = URLRequest(url: URL(string: "api/v1/auth/logout", relativeTo: base)!.absoluteURL)
            req.httpMethod = "POST"
            req.setValue("Bearer \(tokens.accessToken)", forHTTPHeaderField: "Authorization")
            URLSession.shared.dataTask(with: req).resume()
        }
        KeychainStore.delete(account: tokenAcc)
        connections[kind] = nil
        driveStorages[kind] = nil
        for (c, d) in destinations where d.kind == kind { destinations[c] = .localOnly }
        if primaryLogin == kind {
            primaryLogin = nil
            let app = AppState.shared
            app.isLoggedIn = false
            app.currentAccountType = "Local"
            CloudVirtualLinuxService.shared.clearGatewaySession()
            CommonsDatabaseService.shared.clearCommonsSession()
            if kind == .nanndemoyaCloud { NanndemoyaCloudService.shared.isAuthenticated = false }
            if [.googlePersonal, .googleCloud].contains(kind) { GoogleAuthService.shared.markSignedOut() }
        }
        persistConnections()
        AppState.shared.addSystemLog(level: "INFO", message: "\(kind.displayName) との連携を解除しました（保存済みデータは削除されません）。")
    }

    // MARK: 内部

    private func register(_ conn: CloudConnection) {
        connections[conn.kind] = conn
        if conn.kind.capabilities.accountAuth.isAvailable {
            primaryLogin = conn.kind
            applyToAppState(conn)
        }
        persistConnections()
        AppState.shared.addSystemLog(level: "INFO", message: "\(conn.kind.displayName) [\(conn.email)] でログイン／接続しました。")
    }

    private func applyToAppState(_ conn: CloudConnection) {
        let app = AppState.shared
        app.currentAccountType = conn.kind.legacyAccountType
        app.userEmail = conn.email
        app.userName = conn.displayName
        app.isLoggedIn = true
        switch conn.kind {
        case .nanndemoyaCloud:
            let svc = NanndemoyaCloudService.shared
            svc.isAuthenticated = true
            if var acc = svc.currentAccount {
                acc.email = conn.email
                acc.domainName = conn.domain ?? acc.domainName
                svc.currentAccount = acc
            }
        case .googlePersonal, .googleCloud:
            GoogleAuthService.shared.markSignedIn(email: conn.email, name: conn.displayName)
        default:
            break
        }
    }

    private func fail(_ kind: CloudProviderKind, _ error: Error) {
        let msg = error.localizedDescription
        lastError = "\(kind.displayName): \(msg)"
        AppState.shared.addSystemLog(level: "ERROR", message: "\(kind.displayName) の認証／接続に失敗: \(msg)")
    }

    // MARK: ストレージ

    public func storage(for kind: CloudProviderKind) throws -> CloudStorageProvider {
        switch kind {
        case .local:
            return LocalFolderStorage(kind: .local, root: StorageManager.shared.localRootURL)
        case .iCloud:
            return try ICloudDrive.makeStorage()
        case .googlePersonal, .nanndemoyaCloud:
            guard isConnected(kind) else { throw CloudStorageError.notConnected(kind) }
            if let s = driveStorages[kind] { return s }
            let s = GoogleDriveStorage(kind: kind) { [weak self] in
                guard let self = self else { throw CloudStorageError.notConnected(kind) }
                return try await self.accessToken(for: kind)
            }
            driveStorages[kind] = s
            return s
        case .googleCloud:
            guard isConnected(kind) else { throw CloudStorageError.notConnected(kind) }
            guard !config.googleCloud.bucketName.isEmpty else { throw CloudStorageError.notConfigured("Cloud Storage のバケット名を設定してください。") }
            return GoogleCloudStorageBucket(bucket: config.googleCloud.bucketName, prefix: config.googleCloud.rootPrefix) { [weak self] in
                guard let self = self else { throw CloudStorageError.notConnected(kind) }
                return try await self.accessToken(for: kind)
            }
        case .oneDrive:
            guard isConnected(kind) else { throw CloudStorageError.notConnected(kind) }
            return OneDriveStorage { [weak self] in
                guard let self = self else { throw CloudStorageError.notConnected(kind) }
                return try await self.accessToken(for: kind)
            }
        case .selfHosted:
            guard isConnected(kind) else { throw CloudStorageError.notConnected(kind) }
            return SelfHostedStorage(baseURL: try selfHostedBaseURL()) { [weak self] in
                guard let self = self else { throw CloudStorageError.notConnected(kind) }
                return try await self.accessToken(for: kind)
            }
        }
    }

    /// ローカルに保存済みのファイルを、設定された保存先へ非同期でアップロードする
    public func syncToDestination(localFile: URL, content: StorageContentKind, relativePath: String) {
        let dest = destinations[content] ?? .localOnly
        guard dest.kind != .local else { return }
        let remotePath = "\(content.remoteFolderName)/\(PathSanitizer.clean(relativePath))"
        pendingUploads += 1
        Task { @MainActor in
            defer { self.pendingUploads -= 1 }
            do {
                let provider = try self.storage(for: dest.kind)
                try await provider.upload(localFile: localFile, remotePath: remotePath)
                self.lastSyncMessage = "\(dest.kind.displayName) に保存: \(localFile.lastPathComponent)"
                AppState.shared.addSystemLog(level: "INFO", message: "☁️ \(self.lastSyncMessage)")
                if !dest.keepLocalCopy, content == .exportedWorks {
                    try? FileManager.default.removeItem(at: localFile)
                }
            } catch {
                let f = CloudSyncFailure(localFile: localFile, remotePath: remotePath, destination: dest.kind,
                                         message: error.localizedDescription, date: Date())
                self.failures.insert(f, at: 0)
                if self.failures.count > 50 { self.failures.removeLast() }
                self.lastSyncMessage = "保存失敗（ローカルには保存済み）: \(localFile.lastPathComponent)"
                AppState.shared.addSystemLog(level: "ERROR", message: "\(dest.kind.displayName) への保存に失敗: \(error.localizedDescription)")
            }
        }
    }

    public func retryFailures() {
        let list = failures
        failures.removeAll()
        for f in list where FileManager.default.fileExists(atPath: f.localFile.path) {
            let content: StorageContentKind = f.remotePath.hasPrefix(StorageContentKind.exportedWorks.remoteFolderName) ? .exportedWorks : .editFiles
            let rel = String(f.remotePath.dropFirst(content.remoteFolderName.count + 1))
            syncToDestination(localFile: f.localFile, content: content, relativePath: rel)
        }
    }
}
