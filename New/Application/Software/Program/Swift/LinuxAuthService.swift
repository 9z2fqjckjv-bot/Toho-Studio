import Foundation
import SwiftUI
import CryptoKit

// MARK: - Linux認証プログラム (Local_Security_Linux)
// main.md / guide.md / main.key Slides 22-42 & 116-126 / SoundMaker.key Slides 44-53 / Paid/*.key Slides 5-10 準拠

public struct LinuxLocalAccountRecord: Codable, Equatable {
    public var userID: String
    public var email: String
    public var fullName: String
    public var phoneNumber: String
    public var birthDate: String
    public var companyName: String
    public var companyRole: String
    public var postalCode: String
    public var passwordHashHex: String
    public var useSamePasswordForLocalApp: Bool
    public var requirePasswordOnAppLaunch: Bool
    public var recoveryMethods: [String] // ["PasscodeEmail", "PasscodeSMS", "BirthDate", "SecretQuestion", "LocalPasskey"]
    public var secretQuestion: String
    public var secretAnswerHashHex: String
    public var hasLocalPasskey: Bool
    public var isIdentityVerified: Bool
    public var isLinuxAccountProvisioned: Bool
    public var isEmailVerified: Bool
    public var backupAuthMethod: String // "未設定", "通話認証", "SMS認証", "Linux認証"

    public init(
        userID: String = "ts_user_local",
        email: String = "",
        fullName: String = "",
        phoneNumber: String = "",
        birthDate: String = "",
        companyName: String = "",
        companyRole: String = "",
        postalCode: String = "",
        passwordHashHex: String = "",
        useSamePasswordForLocalApp: Bool = true,
        requirePasswordOnAppLaunch: Bool = false,
        recoveryMethods: [String] = ["PasscodeEmail"],
        secretQuestion: String = "",
        secretAnswerHashHex: String = "",
        hasLocalPasskey: Bool = false,
        isIdentityVerified: Bool = false,
        isLinuxAccountProvisioned: Bool = false,
        isEmailVerified: Bool = false,
        backupAuthMethod: String = "未設定"
    ) {
        self.userID = userID
        self.email = email
        self.fullName = fullName
        self.phoneNumber = phoneNumber
        self.birthDate = birthDate
        self.companyName = companyName
        self.companyRole = companyRole
        self.postalCode = postalCode
        self.passwordHashHex = passwordHashHex
        self.useSamePasswordForLocalApp = useSamePasswordForLocalApp
        self.requirePasswordOnAppLaunch = requirePasswordOnAppLaunch
        self.recoveryMethods = recoveryMethods
        self.secretQuestion = secretQuestion
        self.secretAnswerHashHex = secretAnswerHashHex
        self.hasLocalPasskey = hasLocalPasskey
        self.isIdentityVerified = isIdentityVerified
        self.isLinuxAccountProvisioned = isLinuxAccountProvisioned
        self.isEmailVerified = isEmailVerified
        self.backupAuthMethod = backupAuthMethod
    }
}

public enum LinuxAuthFlowStep: String {
    case connecting = "Linux認証プログラムに接続しています…"
    case loadingInfo = "情報を読み込んでいます…"
    case loadingLogin = "ログイン画面を読み込んでます…"
    case loginForm = "ログインを実行する"
    case verifying = "認証中です…"
    case authenticated = "認証できました…次のプロセスを読み込み中です…"
}

public final class LinuxAuthService: ObservableObject {
    public static let shared = LinuxAuthService()

    public let developerNotificationEmail = "makishi.shizuya.01@nanndemoya.net"
    public let localAccountSignupFormURL = "https://docs.google.com/forms/d/e/1FAIpQLScU5N-PXxwk0MLJhzPcy32LjM1KCdZc1ym3LDEJx-yjMr91Xw/viewform?usp=header"
    public let callAuthPhoneNumber = "07090758210"

    @Published public var account: LinuxLocalAccountRecord = LinuxLocalAccountRecord()
    public var accountRecord: LinuxLocalAccountRecord {
        get { account }
        set { account = newValue }
    }
    @Published public var currentStep: LinuxAuthFlowStep = .connecting
    @Published public var lastError: String? = nil
    @Published public var isAuthenticatedSession: Bool = false
    @Published public var lastStatusMessage: String = "未ログイン"
    @Published public var lastRegistrationSentAt: Date? = nil
    @Published public var pendingRecoveryPasscode: String = ""
    @Published public var deletionRequestSent: Bool = false
    @Published public var daemonSessionToken: String = ""
    @Published public var daemonHealthStatus: String = "未確認"

    public var daemonBaseURL: URL {
        let raw = ProcessInfo.processInfo.environment["TOHOSTUDIO_LINUX_AUTH_URL"] ?? "http://127.0.0.1:8791"
        return URL(string: raw) ?? URL(string: "http://127.0.0.1:8791")!
    }

    public var daemonWebUIURL: URL { daemonBaseURL }

    public func startAuthenticationSequence() {
        lastError = nil
        currentStep = .connecting
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            self.currentStep = .loadingInfo
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                self.currentStep = .loadingLogin
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    self.currentStep = .loginForm
                }
            }
        }
    }

    public func performLogin(userID: String, password: String, onSuccess: @escaping () -> Void) {
        lastError = nil
        currentStep = .verifying
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            if self.authenticate(userID: userID, password: password) {
                self.currentStep = .authenticated
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    onSuccess()
                }
            } else {
                self.lastError = self.lastStatusMessage
                self.currentStep = .loginForm
            }
        }
    }

    public func verifyRecoveryBirthdate(_ input: String) -> Bool {
        verifyBirthDate(input)
    }

    public func verifyRecoverySecretAnswer(_ answer: String) -> Bool {
        verifySecretAnswer(answer)
    }

    private let defaultsKey = "TohoStudio_v3_LinuxAuthAccount"

    private init() {
        loadAccount()
    }

    public static func hashSecret(_ raw: String) -> String {
        let digest = SHA256.hash(data: Data(("tohostudio-v3-salt::" + raw).utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    public func isValidPassword(_ password: String) -> Bool {
        guard password.count >= 8 && password.count <= 64 else { return false }
        let scalars = password.unicodeScalars
        guard scalars.allSatisfy({ $0.value >= 0x21 && $0.value <= 0x7E }) else { return false }
        let hasLetter = scalars.contains { ($0.value >= 0x41 && $0.value <= 0x5A) || ($0.value >= 0x61 && $0.value <= 0x7A) }
        let hasDigit = scalars.contains { $0.value >= 0x30 && $0.value <= 0x39 }
        let hasSymbol = scalars.contains { !((($0.value >= 0x41 && $0.value <= 0x5A) || ($0.value >= 0x61 && $0.value <= 0x7A) || ($0.value >= 0x30 && $0.value <= 0x39))) }
        return hasLetter && hasDigit && hasSymbol
    }

    public func registerInitialPassword(userID: String, password: String, sameForLocalApp: Bool, requireOnLaunch: Bool) {
        account.userID = userID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "ts_user_local" : userID
        account.passwordHashHex = Self.hashSecret(password)
        account.useSamePasswordForLocalApp = sameForLocalApp
        account.requirePasswordOnAppLaunch = requireOnLaunch
        account.isLinuxAccountProvisioned = true
        isAuthenticatedSession = true
        lastStatusMessage = "認証情報を登録しました (UserID: \(account.userID))"
        saveAccount()
        ResourceIntegrityProtectionService.shared.recordProgramExecution(
            module: "Local_Security_Linux",
            action: "RegisterCredentials",
            outcome: "Provisioned UserID=\(account.userID)"
        )
    }

    public func setSecretQuestion(question: String, answer: String) {
        account.secretQuestion = question
        account.secretAnswerHashHex = Self.hashSecret(answer.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
        if !account.recoveryMethods.contains("SecretQuestion") {
            account.recoveryMethods.append("SecretQuestion")
        }
        saveAccount()
    }

    public func authenticate(userID: String, password: String) -> Bool {
        let trimmedUser = userID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedUser.isEmpty, !password.isEmpty else {
            lastStatusMessage = "UserIDとPasswordを入力してください"
            return false
        }
        // First-time local setup allows initializing password if none saved yet
        if account.passwordHashHex.isEmpty {
            registerInitialPassword(userID: trimmedUser, password: password, sameForLocalApp: true, requireOnLaunch: false)
            return true
        }
        let matches = (trimmedUser == account.userID) && (Self.hashSecret(password) == account.passwordHashHex)
        if matches {
            isAuthenticatedSession = true
            lastStatusMessage = "認証できました (UserID: \(account.userID))"
            ResourceIntegrityProtectionService.shared.recordProgramExecution(
                module: "Local_Security_Linux",
                action: "LoginSuccess",
                outcome: "UserID=\(account.userID)"
            )
            return true
        }
        lastStatusMessage = "UserIDまたはPasswordが異なります"
        ResourceIntegrityProtectionService.shared.recordProgramExecution(
            module: "Local_Security_Linux",
            action: "LoginFailure",
            outcome: "UserID=\(trimmedUser)"
        )
        return false
    }

    public func generateVerificationCode20() -> String {
        let chars = Array("ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789")
        let code = String((0..<20).map { _ in chars.randomElement()! })
        pendingRecoveryPasscode = code
        return code
    }

    public func verifyRecoveryPasscode(_ input: String) -> Bool {
        let cleaned = input.trimmingCharacters(in: .whitespacesAndNewlines)
        return !pendingRecoveryPasscode.isEmpty && cleaned == pendingRecoveryPasscode
    }

    public func verifyBirthDate(_ input: String) -> Bool {
        let registered = account.birthDate.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !registered.isEmpty else { return false }
        return input.trimmingCharacters(in: .whitespacesAndNewlines) == registered
    }

    public func verifySecretAnswer(_ answer: String) -> Bool {
        guard !account.secretAnswerHashHex.isEmpty else { return false }
        let normalized = answer.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty else { return false }
        return Self.hashSecret(normalized) == account.secretAnswerHashHex
    }

    /// Sends virtual Mac device MAC/IP and new registration notification payload (main.md Step 16)
    public func sendDeviceRegistrationTelemetry() {
        let uuid = ResourceIntegrityProtectionService.getMachineHardwareUUID()
        let hostName = Host.current().localizedName ?? "TohoStudio-VM"
        let ipAddr = Host.current().addresses.first(where: { $0.contains(".") && !$0.hasPrefix("127.") }) ?? "127.0.0.1"
        let macAddr = Self.readPrimaryMACAddress()
        let payload: [String: String] = [
            "event": "new_app_registration",
            "version": V3StudioCoordinator.versionString,
            "notify_email": developerNotificationEmail,
            "device_uuid": uuid,
            "host_name": hostName,
            "ip_address": ipAddr,
            "mac_address": macAddr,
            "user_id": account.userID,
            "account_email": NanndemoyaWebKitBridge.shared.receivedProfile?.email ?? account.email,
            "timestamp": ISO8601DateFormatter().string(from: Date())
        ]
        let outPath = (TohoStudioPaths.shared.writableCacheBaseDirectory() as NSString)
            .appendingPathComponent("device_registration_notice.json")
        if let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted]) {
            try? data.write(to: URL(fileURLWithPath: outPath))
        }
        lastRegistrationSentAt = Date()
        ResourceIntegrityProtectionService.shared.recordProgramExecution(
            module: "Local_Security_Linux",
            action: "DeviceRegistrationNotice",
            outcome: "Queued notice to \(developerNotificationEmail) for \(hostName) (\(ipAddr) / \(macAddr))"
        )
    }

    private static func readPrimaryMACAddress() -> String {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/sbin/ifconfig")
        proc.arguments = ["en0"]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = Pipe()
        do {
            try proc.run()
            proc.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            if let text = String(data: data, encoding: .utf8) {
                for line in text.components(separatedBy: .newlines) {
                    let trimmed = line.trimmingCharacters(in: .whitespaces)
                    if trimmed.hasPrefix("ether ") {
                        return String(trimmed.dropFirst(6)).trimmingCharacters(in: .whitespaces)
                    }
                }
            }
        } catch {}
        return "00:00:00:00:00:00"
    }

    /// Submits deletion request to virtual Linux (Rreseter Slide 6)
    public func submitAuthSystemDeletionRequest() {
        deletionRequestSent = true
        lastStatusMessage = "認証システムの削除要請を送信しました (宛先: \(developerNotificationEmail))"
        syncDeletionRequestWithDaemon(reason: "user_requested_via_rreseter")
        ResourceIntegrityProtectionService.shared.recordProgramExecution(
            module: "Local_Security_Linux",
            action: "DeletionRequest",
            outcome: "UserID=\(account.userID)"
        )
    }

    // MARK: - Live Local_Security_Linux Daemon HTTP Bridge (127.0.0.1:8791)

    public func checkDaemonHealth(completion: ((Bool, String) -> Void)? = nil) {
        let url = daemonBaseURL.appendingPathComponent("health")
        var req = URLRequest(url: url, timeoutInterval: 2.5)
        req.httpMethod = "GET"
        URLSession.shared.dataTask(with: req) { [weak self] data, response, error in
            let ok = (response as? HTTPURLResponse)?.statusCode == 200 && error == nil
            var text = ok ? "Local_Security_Linux: 待機正常" : "Local_Security_Linux: 未接続（ローカルモード）"
            if ok, let data = data,
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let statusText = obj["status_text"] as? String {
                text = statusText
            }
            DispatchQueue.main.async {
                self?.daemonHealthStatus = text
                completion?(ok, text)
            }
        }.resume()
    }

    public func syncLoginWithDaemon(userID: String, password: String) {
        postDaemonJSON(path: "/v3/auth/login", payload: ["user_id": userID, "password": password]) { [weak self] obj in
            if let token = obj?["session_token"] as? String {
                DispatchQueue.main.async {
                    self?.daemonSessionToken = token
                    self?.daemonHealthStatus = "Local_Security_Linux: 認証済み (\(userID))"
                }
            }
        }
    }

    public func syncLogoutWithDaemon() {
        let tok = daemonSessionToken
        daemonSessionToken = ""
        guard !tok.isEmpty else { return }
        postDaemonJSON(path: "/v3/auth/logout", payload: ["session_token": tok], completion: nil)
    }

    public func syncProtectedOption(appName: String, optionKey: String, newValue: String) {
        postDaemonJSON(
            path: "/v3/options/set",
            payload: ["user_id": account.userID, "app_name": appName, "option_key": optionKey, "new_value": newValue],
            completion: nil
        )
    }

    public func syncDeletionRequestWithDaemon(reason: String) {
        postDaemonJSON(
            path: "/v3/account/delete-request",
            payload: ["user_id": account.userID, "reason": reason],
            completion: nil
        )
    }

    private func postDaemonJSON(path: String, payload: [String: Any], completion: (([String: Any]?) -> Void)?) {
        let clean = path.hasPrefix("/") ? String(path.dropFirst()) : path
        let url = daemonBaseURL.appendingPathComponent(clean)
        var req = URLRequest(url: url, timeoutInterval: 3.0)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !daemonSessionToken.isEmpty {
            req.setValue("Bearer \(daemonSessionToken)", forHTTPHeaderField: "Authorization")
        }
        req.httpBody = try? JSONSerialization.data(withJSONObject: payload)
        URLSession.shared.dataTask(with: req) { data, _, _ in
            let obj = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            completion?(obj)
        }.resume()
    }

    public func wipeLocalAuthState() {
        account = LinuxLocalAccountRecord()
        isAuthenticatedSession = false
        deletionRequestSent = false
        UserDefaults.standard.removeObject(forKey: defaultsKey)
    }

    public func saveAccount() {
        if let data = try? JSONEncoder().encode(account) {
            UserDefaults.standard.set(data, forKey: defaultsKey)
        }
    }

    private func loadAccount() {
        if let data = UserDefaults.standard.data(forKey: defaultsKey),
           let decoded = try? JSONDecoder().decode(LinuxLocalAccountRecord.self, from: data) {
            self.account = decoded
        }
    }
}
