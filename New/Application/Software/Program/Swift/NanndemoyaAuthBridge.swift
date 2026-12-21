import Foundation
import SwiftUI
import WebKit

// MARK: - TohoStudio認証システム (MaikingBook/TohoStudio認証システム/TohoStudio認証システム.md 準拠)

public enum NanndemoyaDomain: String, CaseIterable, Identifiable, Codable {
    case online = "nanndemoya.online"
    case net = "nanndemoya.net"
    case site = "nanndemoya.site"
    case jp = "nanndemoya.jp"
    case org = "nanndemoya.org"

    public var id: String { rawValue }

    public var planTierLabel: String {
        switch self {
        case .online: return "nanndemoya.online (Lite)"
        case .net: return "nanndemoya.net (Normal)"
        case .site: return "nanndemoya.site (Plus)"
        case .jp: return "nanndemoya.jp (SuperPlus)"
        case .org: return "nanndemoya.org (SuperPremium)"
        }
    }

    public var cloudPortalURL: URL {
        URL(string: "https://www.nanndemoya.net/cloud")!
    }

    public var cloudTohoStudioURL: URL {
        URL(string: "https://www.nanndemoya.net/cloud/tohostudio")!
    }

    public var welcomeSiteURL: URL {
        URL(string: "https://sites.google.com/\(rawValue)/cloudinsite/welcome")!
    }

    public var gasAuthPrimaryURL: URL {
        URL(string: "https://script.google.com/a/macros/\(rawValue)/s/AKfycbxXKfzSaLMEia3zeMiAoWHlj7BjiuLmvBJSmhmcsgsoiOHKbMqnkFdLUNQrDUx1TTk/exec")!
    }

    public var gasAuthSecondaryURL: URL {
        URL(string: "https://script.google.com/a/macros/\(rawValue)/s/AKfycbwnGmAyPMcF5iUJS28tmgwrF0U2Yi0tRBovIs1gYOrs5T41WPYlI4uE5VvdrFpO37tz/exec")!
    }

    public var tierLabel: String { planTierLabel }

    public var gasAuthScriptURL: URL { gasAuthPrimaryURL }

    public static func isAllowedDomain(email: String) -> Bool {
        let lower = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return allCases.contains { lower.hasSuffix("@\($0.rawValue)") }
    }

    public static func isAllowedEmail(_ email: String) -> Bool {
        isAllowedDomain(email: email)
    }
}

public struct NanndemoyaAuthenticatedProfile: Codable, Equatable {
    public var accountType: String
    public var email: String
    public var name: String
    public var phone: String
    public var birthday: String
    public var domain: String
    public var authenticatedAt: Date

    public init(
        accountType: String = "NanndemoyaCloud",
        email: String,
        name: String,
        phone: String = "",
        birthday: String = "",
        domain: String,
        authenticatedAt: Date = Date()
    ) {
        self.accountType = accountType
        self.email = email
        self.name = name
        self.phone = phone
        self.birthday = birthday
        self.domain = domain
        self.authenticatedAt = authenticatedAt
    }
}

/// WKScriptMessageHandler implementing `window.webkit.messageHandlers.accountHandler`
/// exactly as specified in MaikingBook/TohoStudio認証システム/TohoStudio認証システム.md
public final class NanndemoyaWebKitBridge: NSObject, WKScriptMessageHandler, ObservableObject {
    public static let shared = NanndemoyaWebKitBridge()

    @Published public var receivedProfile: NanndemoyaAuthenticatedProfile? = nil
    @Published public var lastBridgeStatus: String = "認証待機中"
    public var onProfileReceived: ((NanndemoyaAuthenticatedProfile) -> Void)? = nil

    private override init() {
        super.init()
        loadCachedProfile()
    }

    public func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "accountHandler",
              let dict = message.body as? [String: Any] else { return }

        let email = (dict["email"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let name = (dict["name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let phone = (dict["phone"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let birthday = (dict["birthday"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let accountType = (dict["accountType"] as? String ?? "NanndemoyaCloud").trimmingCharacters(in: .whitespacesAndNewlines)
        let domain = email.split(separator: "@").last.map(String.init) ?? ""

        if accountType == "NanndemoyaCloud" && !NanndemoyaDomain.isAllowedDomain(email: email) {
            DispatchQueue.main.async {
                self.lastBridgeStatus = "認証拒否: 許可されていないドメイン (\(email))"
            }
            return
        }

        let profile = NanndemoyaAuthenticatedProfile(
            accountType: accountType,
            email: email,
            name: name,
            phone: phone,
            birthday: birthday,
            domain: domain
        )

        DispatchQueue.main.async {
            self.receivedProfile = profile
            self.lastBridgeStatus = "認証情報を受信しました (\(email))"
            self.persistCachedProfile(profile)
            self.applyToAppServices(profile)
            self.onProfileReceived?(profile)
        }
    }

    public func applyManualOrSimulatedAuth(email: String, name: String, phone: String, birthday: String, domain: NanndemoyaDomain) {
        let profile = NanndemoyaAuthenticatedProfile(
            email: email,
            name: name,
            phone: phone,
            birthday: birthday,
            domain: domain.rawValue
        )
        receivedProfile = profile
        lastBridgeStatus = "NanndemoyaCloud 認証済み (\(email))"
        persistCachedProfile(profile)
        applyToAppServices(profile)
        onProfileReceived?(profile)
    }

    public func acceptProfile(_ profile: NanndemoyaAuthenticatedProfile) {
        receivedProfile = profile
        lastBridgeStatus = "\(profile.accountType) 認証済み (\(profile.email))"
        persistCachedProfile(profile)
        applyToAppServices(profile)
        onProfileReceived?(profile)
    }

    public func signOut() {
        receivedProfile = nil
        lastBridgeStatus = "未認証"
        UserDefaults.standard.removeObject(forKey: "TohoStudio_V3_NanndemoyaProfile")
        NanndemoyaCloudService.shared.isAuthenticated = false
        NanndemoyaCloudService.shared.currentAccount = nil
    }

    public func clearCachedProfile() {
        signOut()
    }

    private func applyToAppServices(_ profile: NanndemoyaAuthenticatedProfile) {
        let isAllowed = NanndemoyaDomain.isAllowedDomain(email: profile.email)
        let totalGB: Int = isAllowed ? 100 : 15
        let usedGB: Double = {
            let rootURL = URL(fileURLWithPath: TohoStudioV3Paths.shared.softwareDir)
            if let values = try? rootURL.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityKey]),
               let total = values.volumeTotalCapacity, let avail = values.volumeAvailableCapacity {
                return max(0.0, Double(total - avail) / 1_073_741_824.0)
            }
            return 0.0
        }()
        let account = NanndemoyaCloudAccount(
            accountId: profile.email,
            email: profile.email,
            domainType: isAllowed ? "nanndemoyaドメイン" : "独自ドメイン",
            domainName: profile.domain,
            planName: NanndemoyaDomain(rawValue: profile.domain)?.planTierLabel ?? profile.accountType,
            driveQuotaTotalGB: totalGB,
            driveQuotaUsedGB: min(usedGB, Double(totalGB)),
            basePackPaymentActive: PaidEntitlementEngine.shared.basePackBalanceJPY > 0,
            supportPremiumActive: PaidEntitlementEngine.shared.activeSuperBundle != nil,
            registeredDevices: NanndemoyaCloudService.shared.registeredDevices
        )
        NanndemoyaCloudService.shared.currentAccount = account
        NanndemoyaCloudService.shared.isAuthenticated = true
        NanndemoyaCloudService.shared.registerCurrentDevice { _ in }
        AppState.shared.addSystemLog(level: "INFO", message: "[TohoStudio認証システム] NanndemoyaCloud アカウントを反映しました: \(profile.name) <\(profile.email)>")
    }

    private func persistCachedProfile(_ profile: NanndemoyaAuthenticatedProfile) {
        if let data = try? JSONEncoder().encode(profile) {
            UserDefaults.standard.set(data, forKey: "TohoStudio_V3_NanndemoyaProfile")
        }
    }

    private func loadCachedProfile() {
        if let data = UserDefaults.standard.data(forKey: "TohoStudio_V3_NanndemoyaProfile"),
           let decoded = try? JSONDecoder().decode(NanndemoyaAuthenticatedProfile.self, from: data) {
            self.receivedProfile = decoded
            self.lastBridgeStatus = "認証済み (\(decoded.email))"
            applyToAppServices(decoded)
        }
    }
}

/// macOS SwiftUI WKWebView wrapper wired directly to `accountHandler`
public struct NanndemoyaAuthWebView: NSViewRepresentable {
    public let url: URL
    public let bridge: NanndemoyaWebKitBridge

    public init(url: URL, bridge: NanndemoyaWebKitBridge = .shared) {
        self.url = url
        self.bridge = bridge
    }

    public final class Coordinator {
        var lastLoadedURL: URL? = nil
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    public func makeNSView(context: Context) -> WKWebView {
        let contentController = WKUserContentController()
        contentController.removeScriptMessageHandler(forName: "accountHandler")
        contentController.add(bridge, name: "accountHandler")

        let config = WKWebViewConfiguration()
        config.userContentController = contentController
        config.preferences.javaScriptCanOpenWindowsAutomatically = true

        let webView = WKWebView(frame: .zero, configuration: config)
        context.coordinator.lastLoadedURL = url
        webView.load(URLRequest(url: url))
        return webView
    }

    public func updateNSView(_ nsView: WKWebView, context: Context) {
        if context.coordinator.lastLoadedURL != url {
            context.coordinator.lastLoadedURL = url
            nsView.load(URLRequest(url: url))
        }
    }
}
