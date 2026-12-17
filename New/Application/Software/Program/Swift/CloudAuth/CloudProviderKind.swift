import Foundation

/// TohoStudio が対応するクラウド／アカウント基盤の種類。
///
/// 対応表（新規メモ.md 準拠）:
/// | 種別               | データ保存          | アカウント認証 | 有料機能 | 開発者認定 | 公開と販売 |
/// |--------------------|---------------------|----------------|----------|------------|------------|
/// | Google（個人）     | 対応                | 対応           | 非対応   | 非対応     | 非対応     |
/// | NanndemoyaCloud    | 対応                | 対応           | 対応     | 対応       | 対応       |
/// | Microsoft OneDrive | 対応                | 非対応(保存のみ)| 要問合せ | 要問合せ   | 要問合せ   |
/// | iCloud             | 対応                | 対応           | 非対応   | 非対応     | 非対応     |
/// | GoogleCloud        | CloudStorage専用    | 対応           | 要問合せ | 対応       | 要問合せ   |
/// | 独自サーバストレージ| 対応                | 非対応(保存用) | 非対応   | 要問合せ   | 対応       |
/// | ローカル           | 対応（このMac）     | 対応（端末内） | 非対応   | 非対応     | 非対応     |
public enum CloudProviderKind: String, CaseIterable, Identifiable, Codable {
    case local = "local"
    case googlePersonal = "google"
    case nanndemoyaCloud = "nanndemoya"
    case googleCloud = "gcp"
    case oneDrive = "onedrive"
    case iCloud = "icloud"
    case selfHosted = "selfhosted"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .local: return "ローカル（このMac）"
        case .googlePersonal: return "Googleアカウント（個人）"
        case .nanndemoyaCloud: return "NanndemoyaCloud"
        case .googleCloud: return "Google Cloud（Cloud Storage）"
        case .oneDrive: return "Microsoft OneDrive"
        case .iCloud: return "iCloud"
        case .selfHosted: return "独自ストレージクラウド（専用HDD）"
        }
    }

    public var iconName: String {
        switch self {
        case .local: return "internaldrive"
        case .googlePersonal: return "g.circle"
        case .nanndemoyaCloud: return "cloud.fill"
        case .googleCloud: return "server.rack"
        case .oneDrive: return "externaldrive.connected.to.line.below"
        case .iCloud: return "icloud"
        case .selfHosted: return "externaldrive.badge.person.crop"
        }
    }

    /// 既存コード互換の `AppState.currentAccountType` 文字列
    public var legacyAccountType: String {
        switch self {
        case .local: return "Local"
        case .googlePersonal: return "Google"
        case .nanndemoyaCloud: return "NanndemoyaCloud"
        case .googleCloud: return "GoogleCloud"
        case .oneDrive: return "OneDrive"
        case .iCloud: return "iCloud"
        case .selfHosted: return "SelfHosted"
        }
    }

    public var capabilities: CloudCapabilities {
        switch self {
        case .local:
            return CloudCapabilities(dataStorage: .supported, accountAuth: .supported, paidSubscription: .unsupported, developerCertification: .unsupported, publishing: .unsupported)
        case .googlePersonal:
            return CloudCapabilities(dataStorage: .supported, accountAuth: .supported, paidSubscription: .unsupported, developerCertification: .unsupported, publishing: .unsupported)
        case .nanndemoyaCloud:
            return CloudCapabilities(dataStorage: .supported, accountAuth: .supported, paidSubscription: .supported, developerCertification: .supported, publishing: .supported)
        case .googleCloud:
            return CloudCapabilities(dataStorage: .limited("Cloud Storage 専用"), accountAuth: .supported, paidSubscription: .inquiry, developerCertification: .supported, publishing: .inquiry)
        case .oneDrive:
            return CloudCapabilities(dataStorage: .supported, accountAuth: .unsupported, paidSubscription: .unsupported, developerCertification: .inquiry, publishing: .inquiry)
        case .iCloud:
            return CloudCapabilities(dataStorage: .supported, accountAuth: .supported, paidSubscription: .unsupported, developerCertification: .unsupported, publishing: .unsupported)
        case .selfHosted:
            return CloudCapabilities(dataStorage: .supported, accountAuth: .unsupported, paidSubscription: .unsupported, developerCertification: .inquiry, publishing: .supported)
        }
    }

    /// TohoStudio のログイン（利用者の身元）として使える種別
    public static var loginProviders: [CloudProviderKind] {
        allCases.filter { $0.capabilities.accountAuth.isAvailable }
    }

    /// 編集ファイル・書き出し作品の保存先として使える種別
    public static var storageProviders: [CloudProviderKind] {
        allCases.filter { $0.capabilities.dataStorage.isAvailable }
    }

    public var shortDescription: String {
        switch self {
        case .local:
            return "クラウド連携をせず、このMacのローカルアカウントで利用します。"
        case .googlePersonal:
            return "個人向けGoogleアカウント（@gmail.com 等）でログインし、Googleドライブに保存します。"
        case .nanndemoyaCloud:
            return "@nanndemoya.* の組織アカウントでログインします。有料機能・開発者認定・ストア公開が利用できます。"
        case .googleCloud:
            return "個人向けGoogleアカウントの補完として、Google Cloud の Cloud Storage バケットに保存します。"
        case .oneDrive:
            return "Microsoftアカウント／Microsoft 365 組織アカウントの OneDrive（アプリ専用フォルダ）に保存します。ログインには使用しません。"
        case .iCloud:
            return "Sign in with Apple でログインし、iCloud Drive の Toho-Studio フォルダに保存します。"
        case .selfHosted:
            return "MacMini(2018) に増設した専用HDD/SSD上の独自ストレージに保存します（個人1名／1組織単位）。ローカルアカウント利用者向け。"
        }
    }
}

public enum CapabilityLevel: Equatable, Codable {
    case supported
    case unsupported
    case inquiry
    case limited(String)

    public var isAvailable: Bool {
        switch self {
        case .supported, .limited: return true
        case .unsupported, .inquiry: return false
        }
    }

    public var label: String {
        switch self {
        case .supported: return "対応"
        case .unsupported: return "非対応"
        case .inquiry: return "要問い合わせ"
        case .limited(let note): return note
        }
    }
}

public struct CloudCapabilities: Equatable {
    public let dataStorage: CapabilityLevel
    public let accountAuth: CapabilityLevel
    public let paidSubscription: CapabilityLevel
    public let developerCertification: CapabilityLevel
    public let publishing: CapabilityLevel
}

/// 保存対象の種類
public enum StorageContentKind: String, CaseIterable, Identifiable, Codable {
    case editFiles = "edit"
    case exportedWorks = "export"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .editFiles: return "編集ファイル・素材"
        case .exportedWorks: return "書き出した作品"
        }
    }

    /// クラウド上のルート直下に作るフォルダ名
    public var remoteFolderName: String {
        switch self {
        case .editFiles: return "Cloud-Saving/SoftWare"
        case .exportedWorks: return "Exports"
        }
    }
}
