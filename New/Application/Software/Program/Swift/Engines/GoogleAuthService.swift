import Foundation
import SwiftUI
import AppKit

public struct GoogleClientConfig: Codable {
    public struct Installed: Codable {
        public let client_id: String
        public let project_id: String
        public let auth_uri: String
        public let token_uri: String
        public let auth_provider_x509_cert_url: String
        public let client_secret: String
        public let redirect_uris: [String]
    }
    public let installed: Installed
}

public struct GoogleUserProfile: Codable {
    public var email: String
    public var name: String
    public var pictureURL: String?
    public var driveQuotaTotalBytes: Int64
    public var driveQuotaUsedBytes: Int64
}

/// 旧 `GoogleAuthService` との互換ラッパー。実処理は `AccountAuthManager`（OAuth 2.0 + PKCE）に委譲する。
public final class GoogleAuthService: ObservableObject {
    public static let shared = GoogleAuthService()

    public var secretConfigPath: String {
        TohoStudioPaths.shared.googleClientSecretPath
    }
    @Published public var clientConfig: GoogleClientConfig? = nil
    @Published public var isAuthenticated: Bool = false
    @Published public var userProfile: GoogleUserProfile? = nil
    @Published public var accessToken: String? = nil
    @Published public var isAuthenticating: Bool = false

    private init() {
        loadConfig()
    }

    public func loadConfig() {
        let path = CloudAuthConfig.load().google.clientSecretJSONPath
        guard !path.isEmpty,
              let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
              let config = try? JSONDecoder().decode(GoogleClientConfig.self, from: data) else {
            return
        }
        self.clientConfig = config
    }

    /// 既定ブラウザ＋PKCE ループバックで個人向け Google アカウントにログインする
    public func startLoginInAppBrowser() {
        isAuthenticating = true
        Task { @MainActor in
            await AccountAuthManager.shared.connectOAuth(.googlePersonal)
            self.isAuthenticating = false
        }
    }

    /// `AccountAuthManager` からログイン状態を同期する
    public func markSignedIn(email: String, name: String) {
        DispatchQueue.main.async {
            self.isAuthenticated = true
            self.isAuthenticating = false
            self.userProfile = GoogleUserProfile(
                email: email,
                name: name,
                pictureURL: nil,
                driveQuotaTotalBytes: 0,
                driveQuotaUsedBytes: 0
            )
        }
    }

    public func markSignedOut() {
        DispatchQueue.main.async {
            self.isAuthenticated = false
            self.isAuthenticating = false
            self.userProfile = nil
            self.accessToken = nil
        }
    }

    /// サインアウト
    public func signOut() {
        Task { @MainActor in
            AccountAuthManager.shared.disconnect(.googlePersonal)
        }
    }
}
