import Foundation
import SwiftUI
import AppKit
import TohoCore

// MARK: - CloudAlignment v3.0.0 (MiniApps/CloudAlignment.key 44 Slides 準拠)

public enum CloudAlignmentStep: Equatable {
    case checkingAuth
    case selectService
    case applyPolicy
    case paidUpsell
    case complete
    case migrationSelectDest
    case migrationSelectData
    case migrationRunning
    case migrationDone
    case originalChooseNewOrExisting
    case originalPurpose
    case originalDriveType
    case originalCatalog
    case originalBackupDisk
    case originalConfirmCheckout
    case originalComplete
    case timeMachineChoose
    case timeMachineComplete
}

public struct HardwareStorageProduct: Identifiable {
    public let id: String
    public let driveType: String // SSD / HDD
    public let model: String
    public let capacityLabel: String
    public let regularPriceJPY: Int
    public let touhouPriceJPY: Int
}

public struct CloudAlignmentV3View: View {
    @ObservedObject private var coordinator = V3StudioCoordinator.shared
    @ObservedObject private var entitlements = PaidEntitlementEngine.shared
    @ObservedObject private var authManager = AccountAuthManager.shared

    @State private var step: CloudAlignmentStep = .selectService
    @State private var selectedCloudService: String = "NanndemoyaCloud"
    @State private var applyPolicy: String = "自動で適用する"
    @State private var isCloudAlignmentDisabledForever: Bool = UserDefaults.standard.bool(forKey: "TohoStudio_V3_CloudAlignmentDisabled")

    // Migration state
    @State private var migrationProgress: Double = 0.0
    @State private var migrationCurrentFile: String = "待機中"

    // Dedicated Hardware Storage (独自ストレージ Slides 23-36)
    @State private var isTouhouPurpose: Bool = true
    @State private var driveType: String = "SolidStateDrive"
    @State private var selectedProductId: String = "ssd_1tb"
    @State private var includeBackupDisk: Bool = false

    // TimeMachine state (Slides 37-43)
    @State private var timeMachineMode: String = "保存先を毎回指定する"

    private let ssdCatalog: [HardwareStorageProduct] = [
        HardwareStorageProduct(id: "ssd_500gb", driveType: "SSD", model: "SanDisk SSD SDSSDE61", capacityLabel: "500GB", regularPriceJPY: 35000, touhouPriceJPY: 22000),
        HardwareStorageProduct(id: "ssd_1tb", driveType: "SSD", model: "SanDisk SSD SDSSDE61", capacityLabel: "1TB", regularPriceJPY: 55000, touhouPriceJPY: 37000),
        HardwareStorageProduct(id: "ssd_2tb", driveType: "SSD", model: "SanDisk SSD SDSSDE61", capacityLabel: "2TB", regularPriceJPY: 85000, touhouPriceJPY: 65000),
        HardwareStorageProduct(id: "ssd_4tb", driveType: "SSD", model: "SanDisk SSD SDSSDE61", capacityLabel: "4TB", regularPriceJPY: 165000, touhouPriceJPY: 146000),
        HardwareStorageProduct(id: "ssd_8tb", driveType: "SSD", model: "SanDisk SSD SDSSDE61", capacityLabel: "8TB", regularPriceJPY: 245000, touhouPriceJPY: 234000)
    ]

    private let hddCatalog: [HardwareStorageProduct] = [
        HardwareStorageProduct(id: "hdd_2tb", driveType: "HDD", model: "BUFFALO HD-AD8U3", capacityLabel: "2TB", regularPriceJPY: 40000, touhouPriceJPY: 26000),
        HardwareStorageProduct(id: "hdd_4tb", driveType: "HDD", model: "BUFFALO HD-AD8U3", capacityLabel: "4TB", regularPriceJPY: 50000, touhouPriceJPY: 36000),
        HardwareStorageProduct(id: "hdd_6tb", driveType: "HDD", model: "BUFFALO HD-AD8U3", capacityLabel: "6TB", regularPriceJPY: 55000, touhouPriceJPY: 41000),
        HardwareStorageProduct(id: "hdd_8tb", driveType: "HDD", model: "BUFFALO HD-AD8U3", capacityLabel: "8TB", regularPriceJPY: 65000, touhouPriceJPY: 54000),
        HardwareStorageProduct(id: "hdd_16tb", driveType: "HDD", model: "BUFFALO HD-AD8U3", capacityLabel: "16TB", regularPriceJPY: 110000, touhouPriceJPY: 97000),
        HardwareStorageProduct(id: "hdd_20tb", driveType: "HDD", model: "BUFFALO HD-AD8U3", capacityLabel: "20TB", regularPriceJPY: 115000, touhouPriceJPY: 100000),
        HardwareStorageProduct(id: "hdd_24tb", driveType: "HDD", model: "BUFFALO HD-AD8U3", capacityLabel: "24TB", regularPriceJPY: 140000, touhouPriceJPY: 130000)
    ]

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            V3MiniAppTopBar(virtualPath: "CloudAIignment/Start/Step1.html")

            ZStack {
                V3KeynoteTheme.skyBlue.ignoresSafeArea()
                if isCloudAlignmentDisabledForever {
                    VStack(spacing: 14) {
                        Image(systemName: "icloud.slash.fill").font(.system(size: 48)).foregroundColor(.white)
                        Text("CloudAlignment は無効化されています（一度無効化すると再有効化できません）。").font(.headline).foregroundColor(.black)
                        V3KeynoteButton("アプリトップに戻る", color: V3KeynoteTheme.primaryBlue, width: 200, height: 42) {
                            coordinator.returnToAppTop()
                        }
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            HStack {
                                Text("CloudAlignment（無料クラウド連携）")
                                    .font(.title2.bold())
                                    .foregroundColor(.white)
                                Spacer()
                                V3KeynoteButton("SecurityTools↗️", color: V3KeynoteTheme.paleBlue, width: 150, height: 32, font: .caption.bold()) {
                                    coordinator.open(.securityTools)
                                }
                            }
                            stepBody
                        }
                        .padding(26)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private var selectServiceView: some View {
        Text("以下のいずれかのアカウントまたはストレージを選択").font(.title2.bold())
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            ForEach(["Google", "iCloud", "OneDrive", "NanndemoyaCloud", "GoogleCloud (CloudStorage)"], id: \.self) { svc in
                serviceCard(svc)
            }
        }
        Divider()
        HStack(spacing: 12) {
            Button("独自ストレージ (Original SSD/HDD)") { step = .originalChooseNewOrExisting }.buttonStyle(.borderedProminent)
            Button("TimeMachine に接続") { step = .timeMachineChoose }.buttonStyle(.bordered)
            Button("クラウドデータ移行を実施") { step = .migrationSelectDest }.buttonStyle(.bordered)
        }
    }

    private func serviceCard(_ svc: String) -> some View {
        let isLinked = (svc == "NanndemoyaCloud" && NanndemoyaWebKitBridge.shared.receivedProfile != nil)
            || (svc == "Google" && authManager.connections[.googlePersonal] != nil)
            || (svc == "iCloud" && authManager.connections[.iCloud] != nil)
            || (svc == "OneDrive" && authManager.connections[.oneDrive] != nil)
        return Button(action: {
            selectedCloudService = svc
            step = .applyPolicy
        }) {
            HStack {
                Image(systemName: "icloud.fill").foregroundColor(isLinked ? .blue : .secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(svc).font(.headline)
                    Text(isLinked ? "連携済み" : "未連携 (SecurityToolsで認証)").font(.caption2).foregroundColor(isLinked ? .green : .secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
            }
            .padding(14)
            .background(Color(NSColor.controlBackgroundColor))
            .cornerRadius(10)
            .opacity(isLinked ? 1.0 : 0.6)
        }.buttonStyle(.plain)
    }

    @ViewBuilder
    private var stepBody: some View {
        switch step {
        case .checkingAuth:
            ProgressView("既存の認証済みアカウントの有無を確認中です…")
        case .selectService:
            selectServiceView

        case .applyPolicy:
            Text("選択中: \(selectedCloudService) — この設定を常時適用しますか？").font(.title2.bold())
            ForEach(["自動で適用する", "今回のみ適用する", "手動で選択する"], id: \.self) { opt in
                Button(action: {
                    applyPolicy = opt
                    step = .paidUpsell
                }) {
                    HStack {
                        Image(systemName: applyPolicy == opt ? "checkmark.circle.fill" : "circle")
                        Text(opt).font(.headline)
                        Spacer()
                    }.padding(12).background(Color(NSColor.controlBackgroundColor)).cornerRadius(8)
                }.buttonStyle(.plain)
            }
            Button("この機能を無効化する（※一度無効化すると二度と有効化はできません）", role: .destructive) {
                isCloudAlignmentDisabledForever = true
                UserDefaults.standard.set(true, forKey: "TohoStudio_V3_CloudAlignmentDisabled")
            }.buttonStyle(.bordered)
            Button("戻る") { step = .selectService }.buttonStyle(.bordered)

        case .paidUpsell:
            VStack(spacing: 16) {
                Text("この機能はいかがですか？ 有料機能（自動バックアップ＆複数端末同期）で充実させませんか？").font(.title3.bold())
                HStack(spacing: 14) {
                    Button("PaidAppを開く↗️") { coordinator.openPaidApp(category: .cloud) }.buttonStyle(.borderedProminent)
                    Button("いいえ、結構です。（設定を反映して完了）") { step = .complete }.buttonStyle(.bordered)
                }
            }

        case .complete:
            VStack(alignment: .leading, spacing: 14) {
                Label("クラウド保存の設定は終わりました！", systemImage: "checkmark.seal.fill").font(.title2.bold()).foregroundColor(.green)
                Text("保存先: \(selectedCloudService)（適用ルール: \(applyPolicy)）。素材スタジオから保存したファイルを見れます。")
                HStack(spacing: 12) {
                    Button("素材スタジオを開く↗️") { coordinator.open(.assetStudio) }.buttonStyle(.borderedProminent)
                    Button("データ移行を実施") { step = .migrationSelectDest }.buttonStyle(.bordered)
                    Button("最初に戻る") { step = .selectService }.buttonStyle(.bordered)
                }
            }

        case .migrationSelectDest:
            Text("クラウドアカウントデータを移行する — 移行先のクラウドアカウントを選択").font(.title2.bold())
            Button("NanndemoyaCloud へ移行する") { step = .migrationSelectData }.buttonStyle(.borderedProminent)
            Button("その他の移行先についてはこちらから申請してください…↗️") {
                coordinator.openBrowzer(url: "https://forms.gle/FE2N1ABZh6mDWWp29")
            }.buttonStyle(.link)
            Button("戻る") { step = .selectService }.buttonStyle(.bordered)

        case .migrationSelectData:
            Text("移行するデータを確認してください。").font(.title2.bold())
            HStack(spacing: 12) {
                Button("移行データを個別選択") { startMigration(allData: false) }.buttonStyle(.bordered)
                Button("全てのデータを移行（確認なしで即時開始）") { startMigration(allData: true) }.buttonStyle(.borderedProminent)
            }

        case .migrationRunning:
            VStack(alignment: .leading, spacing: 12) {
                Text("クラウドアカウントデータを移行中…（キーボードやマウスの操作はしないでください。）").font(.headline)
                ProgressView(value: migrationProgress)
                Text("\(migrationCurrentFile) を移行中… \(Int(migrationProgress * 100))%").font(.caption.monospaced())
            }

        case .migrationDone:
            Label("移行処理が完了しました。移行したデータは素材スタジオで見れます。", systemImage: "checkmark.circle.fill")
                .font(.title3.bold()).foregroundColor(.green)
            Button("素材スタジオを開く↗️") { coordinator.open(.assetStudio) }.buttonStyle(.borderedProminent)

        case .originalChooseNewOrExisting:
            Text("独自ストレージに接続（MacMini 増設HDD / 専用SSD）").font(.title2.bold())
            HStack(spacing: 14) {
                Button("ストレージの新規購入") { step = .originalPurpose }.buttonStyle(.borderedProminent)
                Button("既存のストレージに接続 (StorageServer:8099)") {
                    coordinator.showToast("既存独自ストレージサーバー (https://storage.nanndemoya.net) へ接続しました")
                    step = .complete
                }.buttonStyle(.bordered)
                Button("戻る") { step = .selectService }.buttonStyle(.bordered)
            }

        case .originalPurpose:
            Text("用途を選択してください。").font(.title2.bold())
            Button("東方Project二次創作用（原価率100%＋送料 / 利益0円）") {
                isTouhouPurpose = true; step = .originalDriveType
            }.buttonStyle(.borderedProminent)
            Button("その他の用途と目的（通常価格）") {
                isTouhouPurpose = false; step = .originalDriveType
            }.buttonStyle(.bordered)

        case .originalDriveType:
            Text("ドライブ種別を選択してください。").font(.title2.bold())
            HStack(spacing: 14) {
                Button("SolidStateDrive (SanDisk SSD / パフォーマンス重視)") {
                    driveType = "SolidStateDrive"; selectedProductId = "ssd_1tb"; step = .originalCatalog
                }.buttonStyle(.borderedProminent)
                Button("HardDiskDrive (BUFFALO HDD / 大容量重視)") {
                    driveType = "HardDiskDrive"; selectedProductId = "hdd_8tb"; step = .originalCatalog
                }.buttonStyle(.borderedProminent)
            }

        case .originalCatalog:
            let list = driveType == "SolidStateDrive" ? ssdCatalog : hddCatalog
            Text("\(driveType) 容量選択 (\(isTouhouPurpose ? "東方二次創作原価価格" : "通常価格"))").font(.title2.bold())
            ForEach(list) { prod in
                let price = isTouhouPurpose ? prod.touhouPriceJPY : prod.regularPriceJPY
                Button(action: { selectedProductId = prod.id; step = .originalBackupDisk }) {
                    HStack {
                        Text("\(prod.capacityLabel) — \(prod.model)").font(.headline)
                        Spacer()
                        Text("¥\(price.formatted())").font(.headline.monospacedDigit()).foregroundColor(.blue)
                    }
                    .padding(10).background(Color(NSColor.controlBackgroundColor)).cornerRadius(8)
                }.buttonStyle(.plain)
            }

        case .originalBackupDisk:
            Text("バックアップ用ディスクを購入しますか？").font(.title2.bold())
            HStack(spacing: 12) {
                Button("はい、購入し接続します") { includeBackupDisk = true; step = .originalConfirmCheckout }.buttonStyle(.borderedProminent)
                Button("いいえ、不要です") { includeBackupDisk = false; step = .originalConfirmCheckout }.buttonStyle(.bordered)
            }

        case .originalConfirmCheckout:
            let allProds = ssdCatalog + hddCatalog
            let prod = allProds.first(where: { $0.id == selectedProductId }) ?? ssdCatalog[0]
            let price = (isTouhouPurpose ? prod.touhouPriceJPY : prod.regularPriceJPY) * (includeBackupDisk ? 2 : 1)
            Text("購入前に内容を確認してください。").font(.title2.bold())
            GroupBox("注文内容") {
                VStack(alignment: .leading, spacing: 6) {
                    Text("製品: \(prod.model) (\(prod.capacityLabel))")
                    Text("用途: \(isTouhouPurpose ? "東方Project二次創作用 (原価率100%)" : "その他用途")")
                    Text("バックアップディスク追加: \(includeBackupDisk ? "あり (2台)" : "なし")")
                    Text("ベースパック請求金額: ¥\(price.formatted())").font(.headline).foregroundColor(.purple)
                }.padding(6)
            }
            HStack {
                Button("◀️Step2からやり直す") { step = .originalPurpose }.buttonStyle(.bordered)
                Spacer()
                Button("購入処理に進む➡️") {
                    if entitlements.basePackBalanceJPY >= price {
                        entitlements.basePackBalanceJPY -= price
                    }
                    step = .originalComplete
                }.buttonStyle(.borderedProminent)
            }

        case .originalComplete:
            Label("購入処理が完了しました。ストレージ設定反映までお待ちください。", systemImage: "checkmark.seal.fill")
                .font(.title3.bold()).foregroundColor(.green)
            Button("アプリトップに戻る") { coordinator.returnToAppTop() }.buttonStyle(.borderedProminent)

        case .timeMachineChoose:
            Text("TimeMachine に接続 — 保存方法を選択してください。").font(.title2.bold())
            Picker("保存方法", selection: $timeMachineMode) {
                Text("保存先を毎回指定する（推奨）").tag("保存先を毎回指定する")
                Text("仮想Macのシステムにまとめて保存（※書き込み専用・読み戻し不可）").tag("仮想Macのシステムにまとめて保存")
            }.pickerStyle(.radioGroup)
            HStack {
                Button("バックアップ設定（有料機能）↗️") { coordinator.openPaidApp(category: .cloud) }.buttonStyle(.bordered)
                Spacer()
                Button("TimeMachine保存をテストして完了") { step = .timeMachineComplete }.buttonStyle(.borderedProminent)
            }

        case .timeMachineComplete:
            Label("TimeMachine設定が完了しました。各ソフトの保存先でTimeMachineを指定してください。", systemImage: "checkmark.circle.fill")
                .font(.headline).foregroundColor(.green)
            Button("アプリトップに戻る") { coordinator.returnToAppTop() }.buttonStyle(.borderedProminent)
        }
    }

    private func startMigration(allData: Bool) {
        step = .migrationRunning
        migrationProgress = 0.1
        migrationCurrentFile = allData ? "全プロジェクト＆素材アーカイブ" : "選択データパック"
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            migrationProgress = 0.65
            migrationCurrentFile = "AssetStudio/Asset 同期完了確認中"
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                migrationProgress = 1.0
                step = .migrationDone
            }
        }
    }
}
