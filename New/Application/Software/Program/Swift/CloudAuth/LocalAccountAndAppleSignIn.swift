import Foundation
import CommonCrypto
import AuthenticationServices
import AppKit

// MARK: - ローカルアカウント（クラウド連携しない利用者向け）

/// このMac内だけで完結するローカルアカウント。
/// パスワードは PBKDF2-HMAC-SHA256（31万回）でハッシュ化して保存し、平文は保持しない。
public struct LocalAccountRecord: Codable, Identifiable {
    public var id: String { username }
    public var username: String
    public var displayName: String
    public var salt: String
    public var passwordHash: String
    public var iterations: UInt32
    public var createdAt: Date
}

public enum LocalAccountError: LocalizedError {
    case invalidUsername
    case weakPassword
    case alreadyExists
    case notFound
    case wrongPassword

    public var errorDescription: String? {
        switch self {
        case .invalidUsername: return "ユーザー名は半角英数字・記号(-_.)の3〜32文字で入力してください。"
        case .weakPassword: return "パスワードは8〜64文字で、英字・数字・記号を含めてください。"
        case .alreadyExists: return "同じユーザー名のローカルアカウントが既に存在します。"
        case .notFound: return "ローカルアカウントが見つかりません。"
        case .wrongPassword: return "ユーザー名またはパスワードが正しくありません。"
        }
    }
}

public enum LocalAccountStore {
    private static var fileURL: URL { CloudAuthConfig.configDirectory.appendingPathComponent("local_accounts.json") }
    private static let defaultIterations: UInt32 = 310_000

    public static func all() -> [LocalAccountRecord] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        return (try? JSONDecoder().decode([LocalAccountRecord].self, from: data)) ?? []
    }

    private static func persist(_ list: [LocalAccountRecord]) throws {
        try FileManager.default.createDirectory(at: CloudAuthConfig.configDirectory, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(list)
        try data.write(to: fileURL, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
    }

    static func validate(username: String) -> Bool {
        username.range(of: "^[A-Za-z0-9._-]{3,32}$", options: .regularExpression) != nil
    }

    static func validate(password: String) -> Bool {
        guard (8...64).contains(password.count) else { return false }
        let hasLetter = password.range(of: "[A-Za-z]", options: .regularExpression) != nil
        let hasDigit = password.range(of: "[0-9]", options: .regularExpression) != nil
        let hasSymbol = password.range(of: "[^A-Za-z0-9]", options: .regularExpression) != nil
        return hasLetter && hasDigit && hasSymbol
    }

    static func derive(password: String, salt: Data, iterations: UInt32) -> Data {
        var out = Data(count: 32)
        let pw = Array(password.utf8)
        _ = out.withUnsafeMutableBytes { outPtr in
            salt.withUnsafeBytes { saltPtr in
                CCKeyDerivationPBKDF(
                    CCPBKDFAlgorithm(kCCPBKDF2),
                    pw.map { Int8(bitPattern: $0) }, pw.count,
                    saltPtr.bindMemory(to: UInt8.self).baseAddress, salt.count,
                    CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), iterations,
                    outPtr.bindMemory(to: UInt8.self).baseAddress, 32
                )
            }
        }
        return out
    }

    @discardableResult
    public static func create(username: String, displayName: String, password: String) throws -> LocalAccountRecord {
        guard validate(username: username) else { throw LocalAccountError.invalidUsername }
        guard validate(password: password) else { throw LocalAccountError.weakPassword }
        var list = all()
        guard !list.contains(where: { $0.username.lowercased() == username.lowercased() }) else { throw LocalAccountError.alreadyExists }
        var saltBytes = [UInt8](repeating: 0, count: 16)
        _ = SecRandomCopyBytes(kSecRandomDefault, 16, &saltBytes)
        let salt = Data(saltBytes)
        let rec = LocalAccountRecord(
            username: username,
            displayName: displayName.isEmpty ? username : displayName,
            salt: salt.base64EncodedString(),
            passwordHash: derive(password: password, salt: salt, iterations: defaultIterations).base64EncodedString(),
            iterations: defaultIterations,
            createdAt: Date()
        )
        list.append(rec)
        try persist(list)
        return rec
    }

    public static func verify(username: String, password: String) throws -> LocalAccountRecord {
        guard let rec = all().first(where: { $0.username.lowercased() == username.lowercased() }),
              let salt = Data(base64Encoded: rec.salt),
              let expected = Data(base64Encoded: rec.passwordHash) else {
            throw LocalAccountError.wrongPassword
        }
        let actual = derive(password: password, salt: salt, iterations: rec.iterations)
        // 定数時間比較
        guard actual.count == expected.count,
              zip(actual, expected).reduce(0, { $0 | ($1.0 ^ $1.1) }) == 0 else {
            throw LocalAccountError.wrongPassword
        }
        return rec
    }

    public static func delete(username: String) throws {
        var list = all()
        list.removeAll { $0.username.lowercased() == username.lowercased() }
        try persist(list)
    }
}

// MARK: - Sign in with Apple（iCloud ログイン）

/// Sign in with Apple によるログイン。
///
/// 注意: 署名済み .app に `com.apple.developer.applesignin` エンタイトルメントと
/// Apple Developer Team の設定が必要。未設定の場合は ASAuthorizationError(1000) で失敗する。
final class AppleSignInCoordinator: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    private var continuation: CheckedContinuation<ASAuthorizationAppleIDCredential, Error>?
    private var controller: ASAuthorizationController?

    @MainActor
    func signIn() async throws -> ASAuthorizationAppleIDCredential {
        try await withCheckedThrowingContinuation { cont in
            self.continuation = cont
            let request = ASAuthorizationAppleIDProvider().createRequest()
            request.requestedScopes = [.fullName, .email]
            let c = ASAuthorizationController(authorizationRequests: [request])
            c.delegate = self
            c.presentationContextProvider = self
            self.controller = c
            c.performRequests()
        }
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        NSApp.keyWindow ?? NSApp.windows.first ?? NSWindow()
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        if let cred = authorization.credential as? ASAuthorizationAppleIDCredential {
            continuation?.resume(returning: cred)
        } else {
            continuation?.resume(throwing: OAuthError.invalidIdentity("Apple ID 資格情報を取得できませんでした"))
        }
        continuation = nil
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        let ns = error as NSError
        if ns.domain == ASAuthorizationError.errorDomain, ns.code == ASAuthorizationError.canceled.rawValue {
            continuation?.resume(throwing: OAuthError.userCancelled)
        } else if ns.domain == ASAuthorizationError.errorDomain, ns.code == ASAuthorizationError.unknown.rawValue {
            continuation?.resume(throwing: OAuthError.configurationMissing("Sign in with Apple のエンタイトルメントが未設定です（署名済みビルドで有効化してください）。"))
        } else {
            continuation?.resume(throwing: error)
        }
        continuation = nil
    }
}
