import Foundation
import Network
import CryptoKit
import AppKit

/// OAuth 2.0 認可コード + PKCE（RFC 7636）フロー。
///
/// - Google / Microsoft はアプリ内 WebView での OAuth を禁止しているため、
///   既定のブラウザ（Safari/Chrome 等）で認可画面を開き、
///   `http://127.0.0.1:<ランダムポート>` のループバックでコードを受け取る（RFC 8252）。
/// - GAS や Google Sites を経由しないため、改ざん可能な URL パラメータに頼らない。
public struct OAuthEndpoint {
    public var authorizeURL: URL
    public var tokenURL: URL
    public var clientId: String
    public var clientSecret: String?
    public var scopes: [String]
    public var extraAuthorizeParams: [String: String] = [:]
}

public struct OAuthTokenSet: Codable {
    public var accessToken: String
    public var refreshToken: String?
    public var idToken: String?
    public var expiresAt: Date
    public var scope: String?

    public var isExpired: Bool { Date() >= expiresAt.addingTimeInterval(-60) }
}

public enum OAuthError: LocalizedError {
    case configurationMissing(String)
    case listenerFailed(String)
    case userCancelled
    case stateMismatch
    case authorizationDenied(String)
    case tokenExchangeFailed(String)
    case invalidIdentity(String)

    public var errorDescription: String? {
        switch self {
        case .configurationMissing(let s): return "認証設定が不足しています: \(s)"
        case .listenerFailed(let s): return "ローカル受信ポートを開けませんでした: \(s)"
        case .userCancelled: return "ログインがキャンセルされました。"
        case .stateMismatch: return "認証応答の検証(state)に失敗しました。もう一度お試しください。"
        case .authorizationDenied(let s): return "認可が拒否されました: \(s)"
        case .tokenExchangeFailed(let s): return "トークンの取得に失敗しました: \(s)"
        case .invalidIdentity(let s): return "アカウントを確認できませんでした: \(s)"
        }
    }
}

public enum PKCE {
    public static func randomURLSafe(_ byteCount: Int = 32) -> String {
        var bytes = [UInt8](repeating: 0, count: byteCount)
        _ = SecRandomCopyBytes(kSecRandomDefault, byteCount, &bytes)
        return Data(bytes).base64URLEncodedString()
    }

    public static func challenge(for verifier: String) -> String {
        let digest = SHA256.hash(data: Data(verifier.utf8))
        return Data(digest).base64URLEncodedString()
    }
}

extension Data {
    func base64URLEncodedString() -> String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    init?(base64URLEncoded s: String) {
        var b = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b.count % 4 != 0 { b += "=" }
        self.init(base64Encoded: b)
    }
}

/// 127.0.0.1 上で 1 回だけ HTTP リクエストを受け取る簡易サーバ
final class LoopbackRedirectReceiver {
    private var listener: NWListener?
    private let queue = DispatchQueue(label: "TohoStudio.OAuthLoopback")
    private var continuation: CheckedContinuation<URLComponents, Error>?
    private var finished = false

    /// リスナーを起動し、割り当てられたポート番号を返す
    func start() async throws -> UInt16 {
        let params = NWParameters.tcp
        params.requiredLocalEndpoint = NWEndpoint.hostPort(host: "127.0.0.1", port: .any)
        params.allowLocalEndpointReuse = true
        let listener: NWListener
        do {
            listener = try NWListener(using: params)
        } catch {
            throw OAuthError.listenerFailed(error.localizedDescription)
        }
        self.listener = listener

        return try await withCheckedThrowingContinuation { (cont: CheckedContinuation<UInt16, Error>) in
            var resumed = false
            listener.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    if !resumed, let port = listener.port?.rawValue {
                        resumed = true
                        cont.resume(returning: port)
                    }
                case .failed(let err):
                    if !resumed {
                        resumed = true
                        cont.resume(throwing: OAuthError.listenerFailed(err.localizedDescription))
                    }
                default: break
                }
            }
            listener.newConnectionHandler = { [weak self] conn in
                self?.handle(conn)
            }
            listener.start(queue: queue)
        }
    }

    /// リダイレクトのクエリを待つ（タイムアウト付き）
    func waitForRedirect(timeout: TimeInterval = 300) async throws -> URLComponents {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<URLComponents, Error>) in
            queue.async {
                self.continuation = cont
                self.queue.asyncAfter(deadline: .now() + timeout) { [weak self] in
                    self?.finish(.failure(OAuthError.userCancelled))
                }
            }
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    private func handle(_ conn: NWConnection) {
        conn.start(queue: queue)
        conn.receive(minimumIncompleteLength: 1, maximumLength: 16 * 1024) { [weak self] data, _, _, _ in
            guard let self = self else { return }
            let request = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            let firstLine = request.split(separator: "\r\n").first ?? ""
            let parts = firstLine.split(separator: " ")
            guard parts.count >= 2, let comps = URLComponents(string: "http://127.0.0.1" + parts[1]) else {
                conn.cancel()
                return
            }
            // favicon などの付随リクエストは無視
            let hasResult = comps.queryItems?.contains(where: { $0.name == "code" || $0.name == "error" }) ?? false
            let body = hasResult
                ? "<html><head><meta charset=\"utf-8\"><title>TohoStudio</title></head><body style=\"font-family:-apple-system;text-align:center;padding-top:80px\"><h2>TohoStudio へのログイン処理を受け付けました</h2><p>このタブを閉じてアプリに戻ってください。</p></body></html>"
                : "<html><body></body></html>"
            let response = "HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n\(body)"
            conn.send(content: response.data(using: .utf8), completion: .contentProcessed { _ in conn.cancel() })
            if hasResult {
                self.finish(.success(comps))
            }
        }
    }

    private func finish(_ result: Result<URLComponents, Error>) {
        guard !finished, let cont = continuation else { return }
        finished = true
        continuation = nil
        cont.resume(with: result)
        stop()
    }
}

public enum OAuth2Client {
    /// ブラウザで認可 → ループバックでコード受信 → トークン交換 まで行う
    public static func authorize(_ ep: OAuthEndpoint) async throws -> OAuthTokenSet {
        let receiver = LoopbackRedirectReceiver()
        let port = try await receiver.start()
        let redirectURI = "http://127.0.0.1:\(port)"
        let verifier = PKCE.randomURLSafe(48)
        let state = PKCE.randomURLSafe(24)

        var comps = URLComponents(url: ep.authorizeURL, resolvingAgainstBaseURL: false)!
        var items = [
            URLQueryItem(name: "client_id", value: ep.clientId),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: ep.scopes.joined(separator: " ")),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge", value: PKCE.challenge(for: verifier)),
            URLQueryItem(name: "code_challenge_method", value: "S256")
        ]
        for (k, v) in ep.extraAuthorizeParams { items.append(URLQueryItem(name: k, value: v)) }
        comps.queryItems = items
        guard let url = comps.url else {
            receiver.stop()
            throw OAuthError.configurationMissing("認可URLを生成できません")
        }

        await MainActor.run { _ = NSWorkspace.shared.open(url) }

        let redirect: URLComponents
        do {
            redirect = try await receiver.waitForRedirect()
        } catch {
            receiver.stop()
            throw error
        }
        let q = Dictionary(uniqueKeysWithValues: (redirect.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        if let err = q["error"] {
            throw OAuthError.authorizationDenied(q["error_description"] ?? err)
        }
        guard q["state"] == state else { throw OAuthError.stateMismatch }
        guard let code = q["code"], !code.isEmpty else { throw OAuthError.authorizationDenied("認可コードがありません") }

        var form = [
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": redirectURI,
            "client_id": ep.clientId,
            "code_verifier": verifier
        ]
        if let secret = ep.clientSecret, !secret.isEmpty { form["client_secret"] = secret }
        return try await requestToken(ep.tokenURL, form: form, previousRefresh: nil)
    }

    public static func refresh(_ ep: OAuthEndpoint, refreshToken: String) async throws -> OAuthTokenSet {
        var form = [
            "grant_type": "refresh_token",
            "refresh_token": refreshToken,
            "client_id": ep.clientId
        ]
        if let secret = ep.clientSecret, !secret.isEmpty { form["client_secret"] = secret }
        if ep.tokenURL.host?.contains("microsoftonline") == true {
            form["scope"] = ep.scopes.joined(separator: " ")
        }
        return try await requestToken(ep.tokenURL, form: form, previousRefresh: refreshToken)
    }

    private static func requestToken(_ url: URL, form: [String: String], previousRefresh: String?) async throws -> OAuthTokenSet {
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = formEncode(form).data(using: .utf8)
        let (data, resp) = try await URLSession.shared.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw OAuthError.tokenExchangeFailed("HTTP \(status)")
        }
        guard status == 200, let access = json["access_token"] as? String else {
            let msg = (json["error_description"] as? String) ?? (json["error"] as? String) ?? "HTTP \(status)"
            throw OAuthError.tokenExchangeFailed(msg)
        }
        let expiresIn = (json["expires_in"] as? Double) ?? Double((json["expires_in"] as? String) ?? "3600") ?? 3600
        return OAuthTokenSet(
            accessToken: access,
            refreshToken: (json["refresh_token"] as? String) ?? previousRefresh,
            idToken: json["id_token"] as? String,
            expiresAt: Date().addingTimeInterval(expiresIn),
            scope: json["scope"] as? String
        )
    }

    static func formEncode(_ dict: [String: String]) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return dict.map { k, v in
            "\(k.addingPercentEncoding(withAllowedCharacters: allowed) ?? k)=\(v.addingPercentEncoding(withAllowedCharacters: allowed) ?? v)"
        }.joined(separator: "&")
    }
}

/// ID トークン（JWT）のペイロード。
///
/// トークンエンドポイントから TLS で直接受け取った ID トークンのため、
/// クライアント側では署名検証を省略しペイロードのみ参照する（Google/OIDC 仕様で許容）。
/// サーバー側（独自ストレージサーバ等）に身元を渡す場合は、必ずサーバー側で署名検証を行うこと。
public struct IDTokenClaims {
    public let raw: [String: Any]

    public init?(jwt: String) {
        let parts = jwt.split(separator: ".")
        guard parts.count >= 2,
              let data = Data(base64URLEncoded: String(parts[1])),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        raw = obj
    }

    public var subject: String? { raw["sub"] as? String ?? raw["oid"] as? String }
    public var email: String? { raw["email"] as? String ?? raw["preferred_username"] as? String }
    public var emailVerified: Bool {
        if let b = raw["email_verified"] as? Bool { return b }
        if let s = raw["email_verified"] as? String { return s == "true" }
        return false
    }
    public var name: String? { raw["name"] as? String }
    public var picture: String? { raw["picture"] as? String }
    /// Google Workspace のホストドメイン（個人アカウントでは nil）
    public var hostedDomain: String? { raw["hd"] as? String }
    public var audience: String? {
        if let s = raw["aud"] as? String { return s }
        return (raw["aud"] as? [String])?.first
    }
    public var issuer: String? { raw["iss"] as? String }
}
