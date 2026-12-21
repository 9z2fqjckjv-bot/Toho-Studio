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
    case applying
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

    @State private var step: CloudAlignmentStep = .checkingAuth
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
    @State private var checkoutErrorMessage: String? = nil

    // TimeMachine state (Slides 37-43)
    @State private var timeMachineMode: String = "保存先を毎回指定する"
    @State private var isShowingDisableConfirmAlert: Bool = false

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

    private var stepVirtualPath: String {
        switch step {
        case .checkingAuth: return "CloudAlignment/Start/Step1.html"
        case .selectService: return "CloudAlignment/Start/Step2.html"
        case .applyPolicy: return "CloudAlignment/Start/Step4.html"
        case .paidUpsell: return "CloudAlignment/Start/Step5.html"
        case .applying: return "CloudAlignment/Start/Step6.html"
        case .complete: return "CloudAlignment/Start/Finish.html"
        case .migrationSelectDest, .migrationSelectData, .migrationRunning, .migrationDone:
            return "CloudAlignment/Migration.html"
        case .originalChooseNewOrExisting, .originalPurpose, .originalDriveType, .originalCatalog, .originalBackupDisk, .originalConfirmCheckout, .originalComplete:
            return "CloudAlignment/OriginalStorage.html"
        case .timeMachineChoose, .timeMachineComplete:
            return "CloudAlignment/TimeMachine.html"
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            V3MiniAppTopBar(virtualPath: stepVirtualPath)

            ZStack {
                V3KeynoteTheme.skyBlue.ignoresSafeArea()
                if isCloudAlignmentDisabledForever {
                    VStack(spacing: 14) {
                        Image(systemName: "icloud.slash.fill").font(.system(size: 48)).foregroundColor(.black)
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
                                    .foregroundColor(.black)
                                Spacer()
                                V3KeynoteButton("SecurityTools↗️", color: Color.white.opacity(0.9), textColor: .black, width: 150, height: 32, font: .caption.bold()) {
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
            .colorScheme(.light)
        }
        .alert("CloudAlignmentを永久に無効化しますか？", isPresented: $isShowingDisableConfirmAlert) {
            Button("キャンセル", role: .cancel) {}
            Button("永久に無効化する", role: .destructive) {
                isCloudAlignmentDisabledForever = true
                UserDefaults.standard.set(true, forKey: "TohoStudio_V3_CloudAlignmentDisabled")
            }
        } message: {
            Text("一度無効化すると再有効化できません。本当によろしいですか？")
        }
    }

    @ViewBuilder
    private var selectServiceView: some View {
        Text("Step 2/3: 連携するアカウントまたはストレージを選択").font(.title3.bold()).foregroundColor(.black)
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            ForEach(["Google", "iCloud", "OneDrive", "NanndemoyaCloud", "GoogleCloud (CloudStorage)"], id: \.self) { svc in
                serviceCard(svc)
            }
        }
        Divider()
        HStack(spacing: 12) {
            V3KeynoteButton("独自ストレージ (Original SSD/HDD)", color: V3KeynoteTheme.primaryBlue, textColor: .black, height: 36, font: .caption.bold()) {
                step = .originalChooseNewOrExisting
            }
            V3KeynoteButton("TimeMachine に接続", color: Color.white.opacity(0.92), textColor: .black, height: 36, font: .caption.bold()) {
                step = .timeMachineChoose
            }
            V3KeynoteButton("クラウドデータ移行を実施", color: Color.white.opacity(0.92), textColor: .black, height: 36, font: .caption.bold()) {
                step = .migrationSelectDest
            }
        }
    }

    private func serviceCard(_ svc: String) -> some View {
        let isLinked = (svc == "NanndemoyaCloud" && NanndemoyaWebKitBridge.shared.receivedProfile != nil)
            || ((svc == "Google" || svc == "GoogleCloud (CloudStorage)") && authManager.connections[.googlePersonal] != nil)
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
                    Text(isLinked ? "連携済み" : "未連携 (SecurityToolsで認証)").font(.caption2).foregroundColor(isLinked ? Color(red: 0.0, green: 0.45, blue: 0.12) : .secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
            }
            .padding(14)
            .background(Color(NSColor.controlBackgroundColor))
            .cornerRadius(10)
            .opacity(isLinked ? 1.0 : 0.55)
        }
        .buttonStyle(.plain)
        .disabled(!isLinked)
    }

    @ViewBuilder
    private var stepBody: some View {
        switch step {
        case .checkingAuth:
            VStack(alignment: .leading, spacing: 16) {
                Text("Step 1: 認証済みクラウドアカウントの確認").font(.title3.bold()).foregroundColor(.black)
                Text("現在接続されているクラウドアカウントを確認しました。次のステップで保存先クラウドまたは独自ストレージを選択します。")
                    .font(.callout)
                    .foregroundColor(.black.opacity(0.8))
                let linkedCount = [
                    NanndemoyaWebKitBridge.shared.receivedProfile != nil,
                    authManager.connections[.googlePersonal] != nil,
                    authManager.connections[.iCloud] != nil,
                    authManager.connections[.oneDrive] != nil
                ].filter { $0 }.count
                Text("検出された認証済みアカウント: \(linkedCount) 件")
                    .font(.headline)
                    .foregroundColor(.black)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.85))
                    .cornerRadius(8)
                HStack(spacing: 12) {
                    V3KeynoteButton("次へ（Step 2: クラウド選択）", color: V3KeynoteTheme.primaryBlue, textColor: .black, width: 240, height: 42) {
                        step = .selectService
                    }
                    V3KeynoteButton("SecurityToolsで先に認証する", color: Color.white.opacity(0.92), textColor: .black, width: 220, height: 42, font: .subheadline.bold()) {
                        coordinator.open(.securityTools)
                    }
                }
            }
        case .selectService:
            selectServiceView

        case .applyPolicy:
            Text("Step 4: 選択中: \(selectedCloudService) — 適用方法を選択").font(.title3.bold()).foregroundColor(.black)
            ForEach(["自動で適用する", "今回のみ適用する", "手動で選択する"], id: \.self) { opt in
                Button(action: {
                    applyPolicy = opt
                    step = .paidUpsell
                }) {
                    HStack {
                        Image(systemName: applyPolicy == opt ? "checkmark.circle.fill" : "circle")
                            .foregroundColor(V3KeynoteTheme.primaryBlue)
                        Text(opt).font(.headline).foregroundColor(.black)
                        Spacer()
                    }.padding(12).background(Color.white.opacity(0.9)).cornerRadius(8)
                }.buttonStyle(.plain)
            }
            HStack(spacing: 12) {
                V3KeynoteButton("戻る", color: Color.white.opacity(0.92), textColor: .black, width: 120, height: 36, font: .subheadline.bold()) {
                    step = .selectService
                }
                V3KeynoteButton("この機能を無効化する（再有効化不可）", color: V3KeynoteTheme.orangeAction, textColor: .black, width: 280, height: 36, font: .caption.bold()) {
                    isShowingDisableConfirmAlert = true
                }
            }

        case .paidUpsell:
            VStack(alignment: .leading, spacing: 16) {
                Text("Step 5: 有料機能（自動バックアップ＆複数端末同期）のご案内").font(.title3.bold()).foregroundColor(.black)
                Text("この機能はいかがですか？ PaidApp のクラウド拡張プランで自動バックアップと複数端末同期を充実させませんか？")
                    .foregroundColor(.black.opacity(0.85))
                HStack(spacing: 14) {
                    V3KeynoteButton("PaidAppを開く↗️", color: V3KeynoteTheme.primaryBlue, textColor: .black, width: 180, height: 40) {
                        coordinator.openPaidApp(category: .cloud)
                    }
                    V3KeynoteButton("いいえ、結構です（Step 6へ進む）", color: Color.white.opacity(0.92), textColor: .black, width: 260, height: 40, font: .subheadline.bold()) {
                        step = .applying
                    }
                }
            }

        case .applying:
            VStack(alignment: .leading, spacing: 16) {
                Text("Step 6: クラウド連携設定を反映中…").font(.title3.bold()).foregroundColor(.black)
                Text("保存先: \(selectedCloudService) / 適用ルール: \(applyPolicy)")
                    .foregroundColor(.black.opacity(0.85))
                ProgressView()
                    .progressViewStyle(.linear)
                V3KeynoteButton("反映を完了する (Finish)", color: V3KeynoteTheme.primaryBlue, textColor: .black, width: 220, height: 40) {
                    step = .complete
                }
            }

        case .complete:
            VStack(alignment: .leading, spacing: 14) {
                Label("Finish: クラウド保存の設定は終わりました！", systemImage: "checkmark.seal.fill").font(.title2.bold()).foregroundColor(.green)
                Text("保存先: \(selectedCloudService)（適用ルール: \(applyPolicy)）。素材スタジオから保存したファイルを見れます。").foregroundColor(.black)
                HStack(spacing: 12) {
                    V3KeynoteButton("素材スタジオを開く↗️", color: V3KeynoteTheme.primaryBlue, textColor: .black, width: 180, height: 38, font: .subheadline.bold()) {
                        coordinator.open(.assetStudio)
                    }
                    V3KeynoteButton("データ移行を実施", color: Color.white.opacity(0.92), textColor: .black, width: 160, height: 38, font: .subheadline.bold()) {
                        step = .migrationSelectDest
                    }
                    V3KeynoteButton("最初に戻る", color: Color.white.opacity(0.92), textColor: .black, width: 130, height: 38, font: .subheadline.bold()) {
                        step = .checkingAuth
                    }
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
            Button("戻る") { step = .originalChooseNewOrExisting }.buttonStyle(.bordered)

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
            Button("戻る") { step = .originalPurpose }.buttonStyle(.bordered)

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
            Button("戻る") { step = .originalDriveType }.buttonStyle(.bordered)

        case .originalBackupDisk:
            Text("バックアップ用ディスクを購入しますか？").font(.title2.bold())
            HStack(spacing: 12) {
                Button("戻る") { step = .originalCatalog }.buttonStyle(.bordered)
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
            if let err = checkoutErrorMessage {
                Text(err)
                    .font(.callout.bold())
                    .foregroundColor(.red)
                    .padding(10)
                    .background(Color.white.opacity(0.9))
                    .cornerRadius(6)
            }
            HStack {
                Button("◀️Step2からやり直す") {
                    checkoutErrorMessage = nil
                    step = .selectService
                }.buttonStyle(.bordered)
                Spacer()
                Button("購入処理に進む➡️") {
                    if entitlements.basePackBalanceJPY >= price {
                        entitlements.basePackBalanceJPY -= price
                        checkoutErrorMessage = nil
                        step = .originalComplete
                    } else {
                        checkoutErrorMessage = "ベースパック残高が不足しています (必要: ¥\(price.formatted()) / 現在残高: ¥\(entitlements.basePackBalanceJPY.formatted()))"
                        coordinator.showToast(checkoutErrorMessage!)
                    }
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
                Button("戻る") { step = .selectService }.buttonStyle(.bordered)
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
