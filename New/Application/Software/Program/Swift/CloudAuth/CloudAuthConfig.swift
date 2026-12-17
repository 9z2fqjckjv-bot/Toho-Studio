import Foundation
import Security

/// クラウド連携の接続設定。
///
/// 秘密情報（クライアントシークレット等）はソースコードに埋め込まず、
/// `~/Library/Application Support/TohoStudio/cloud_auth_config.json` から読み込む。
/// ファイルが無い場合は初回起動時にテンプレートを書き出す。
public struct CloudAuthConfig: Codable {
    public struct Google: Codable {
        /// Google Cloud Console で作成した「デスクトップ アプリ」OAuth クライアントの JSON パス
        public var clientSecretJSONPath: String
    }
    public struct Nanndemoya: Codable {
        /// ログインを許可する Google Workspace ドメイン（`hd` クレーム）
        public var allowedDomains: [String]
    }
    public struct GoogleCloud: Codable {
        public var projectId: String
        public var bucketName: String
        /// バケット内のルートプレフィックス
        public var rootPrefix: String
    }
    public struct Microsoft: Codable {
        /// Microsoft Entra ID のアプリ登録（パブリック クライアント / モバイルとデスクトップ）のクライアントID
        public var clientId: String
        /// "common"（個人+組織）, "consumers", "organizations", または テナントID
        public var tenant: String
    }
    public struct SelfHosted: Codable {
        /// 独自ストレージサーバのベースURL（例: https://storage.nanndemoya.net ）
        public var serverURL: String
        /// テナントID（個人または組織）
        public var tenantId: String
    }

    public var google: Google
    public var nanndemoya: Nanndemoya
    public var googleCloud: GoogleCloud
    public var microsoft: Microsoft
    public var selfHosted: SelfHosted

    public static let `default` = CloudAuthConfig(
        google: Google(clientSecretJSONPath: ""),
        nanndemoya: Nanndemoya(allowedDomains: [
            "nanndemoya.online", "nanndemoya.net", "nanndemoya.site", "nanndemoya.jp", "nanndemoya.org"
        ]),
        googleCloud: GoogleCloud(projectId: "", bucketName: "", rootPrefix: "Toho-Studio"),
        microsoft: Microsoft(clientId: "", tenant: "common"),
        selfHosted: SelfHosted(serverURL: "", tenantId: "")
    )

    public static var configDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("TohoStudio", isDirectory: true)
    }

    public static var configFileURL: URL {
        configDirectory.appendingPathComponent("cloud_auth_config.json")
    }

    public static func load() -> CloudAuthConfig {
        let fm = FileManager.default
        if let data = try? Data(contentsOf: configFileURL),
           let cfg = try? JSONDecoder().decode(CloudAuthConfig.self, from: data) {
            return cfg
        }
        var cfg = CloudAuthConfig.default
        let defaultSecretPath = TohoStudioPaths.shared.googleClientSecretPath
        if fm.fileExists(atPath: defaultSecretPath) {
            cfg.google.clientSecretJSONPath = defaultSecretPath
        }
        cfg.save()
        return cfg
    }

    public func save() {
        let fm = FileManager.default
        try? fm.createDirectory(at: Self.configDirectory, withIntermediateDirectories: true)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(self) {
            try? data.write(to: Self.configFileURL, options: .atomic)
            // 設定ファイルは本人のみ読み書き可能にする
            try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: Self.configFileURL.path)
        }
    }
}

/// Google「デスクトップ アプリ」OAuth クライアント JSON
public struct GoogleInstalledClient: Codable {
    public struct Installed: Codable {
        public let client_id: String
        public let client_secret: String?
        public let auth_uri: String?
        public let token_uri: String?
    }
    public let installed: Installed

    public static func load(path: String) -> GoogleInstalledClient? {
        guard !path.isEmpty, let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else { return nil }
        return try? JSONDecoder().decode(GoogleInstalledClient.self, from: data)
    }
}

/// 認証トークン類を macOS キーチェーンへ保存する（平文ファイルには保存しない）
public enum KeychainStore {
    private static let service = "jp.nanndemoya.TohoStudio.CloudAuth"

    @discardableResult
    public static func save<T: Encodable>(_ value: T, account: String) -> Bool {
        guard let data = try? JSONEncoder().encode(value) else { return false }
        delete(account: account)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecValueData as String: data
        ]
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }

    public static func load<T: Decodable>(_ type: T.Type, account: String) -> T? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    public static func delete(account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}
