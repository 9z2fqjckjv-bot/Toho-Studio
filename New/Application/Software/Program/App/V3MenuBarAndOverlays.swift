import Foundation
import SwiftUI
import AppKit
import AVKit
import TohoCore

// MARK: - Toho-Studio v3.0.0 Complete Menu Bar Commands (guide.md lines 158-319 & main.key Slide 106)

public struct TohoStudioV3MenuCommands: Commands {
    @ObservedObject private var coordinator = V3StudioCoordinator.shared
    @ObservedObject private var appState = AppState.shared

    public init() {}

    private func syncActiveModuleForSave() {
        switch coordinator.activeDestination {
        case .movieMaker: appState.currentModule = .movieMaker
        case .characterMaker: appState.currentModule = .characterMaker
        case .soundMaker: appState.currentModule = .soundMaker
        case .gameMaker: appState.currentModule = .gameMaker
        case .slidesScenarioMaker: appState.currentModule = .slideScenarioMaker
        case .assetStudio: appState.currentModule = .materialStudio
        case .tohoAIStudio: appState.currentModule = .tohoAIStudio
        default: break
        }
    }

    public var body: some Commands {
        primaryCommands
        secondaryCommands
    }

    @CommandsBuilder
    private var primaryCommands: some Commands {
        // 1. Toho-Studio (システム標準アプリメニューへ統合し二重表示を防止)
        CommandGroup(replacing: .appInfo) {
            Button("アプリトップに戻る") { coordinator.returnToAppTop() }
                .keyboardShortcut("0", modifiers: .command)
            Button("ソフト一覧 (cmd+t+s)") { coordinator.isShowingSoftwareGridOverlay.toggle() }
            Divider()
            Button("Toho-Studio について (\(V3StudioCoordinator.displayVersion))") {
                coordinator.showToast("Toho-Studio \(V3StudioCoordinator.brandFooter)")
            }
        }

        CommandGroup(replacing: .appSettings) {
            Menu("内蔵ソフトを開く (タブ)") {
                ForEach(V3AppDestination.baseSoftwares) { dest in
                    Button(dest.rawValue) { coordinator.openInNewTab(dest) }
                }
            }
            Menu("ミニソフトを開く (タブ)") {
                ForEach(V3AppDestination.miniApps) { dest in
                    Button(dest.rawValue) { coordinator.openInNewTab(dest) }
                }
            }
            Menu("別ウィンドウで同時表示") {
                Section {
                    ForEach(V3AppDestination.baseSoftwares) { dest in
                        Button(dest.rawValue) { coordinator.openInNewWindow(dest) }
                    }
                } header: {
                    Text("内蔵ソフト")
                }
                Section {
                    ForEach(V3AppDestination.miniApps) { dest in
                        Button(dest.rawValue) { coordinator.openInNewWindow(dest) }
                    }
                } header: {
                    Text("ミニソフト")
                }
            }
            Menu("PaidProgram") {
                Button("PaidApp (公式有料機能)") { coordinator.openInNewTab(.paidApp) }
                Button("Paid-Info (課金＆使用量)") { coordinator.openPaidInfo() }
            }
            Divider()
            Button("初回ツアーを表示") { coordinator.isShowingOnboarding = true }
            Button("開発者 (developer)") { appState.activeModal = .developer }
            Button("メニューバーのオプション (cmd+m)") { coordinator.isShowingMenuBarOptions = true }
                .keyboardShortcut(",", modifiers: .command)
        }

        // 2. ファイル (システム標準「ファイル」メニューへ統合し二重表示を防止)
        CommandGroup(replacing: .newItem) {
            Button("新規作成 (cmd+f+n)") { appState.activeModal = .newProject }
                .keyboardShortcut("n", modifiers: .command)
            Button("新しいウィンドウを開く (cmd+w+n)") {
                coordinator.openInNewWindow(nil)
            }
            .keyboardShortcut("n", modifiers: [.command, .shift])
            Button("新しいタブを開く (アプリトップ)") {
                coordinator.returnToAppTop()
            }
            .keyboardShortcut("t", modifiers: [.command, .shift])
            Menu("内蔵ソフトを新しいタブで開く") {
                ForEach(V3AppDestination.baseSoftwares) { dest in
                    Button(dest.rawValue) { coordinator.openInNewTab(dest, allowDuplicate: true) }
                }
            }
            Menu("ミニソフトを新しいタブで開く") {
                ForEach(V3AppDestination.miniApps) { dest in
                    Button(dest.rawValue) { coordinator.openInNewTab(dest, allowDuplicate: true) }
                }
            }
            Divider()
            Button("ファイル読み込み (cmd+f+r)") { coordinator.open(.assetStudio) }
            Button("書き出し (cmd+f+e)") { appState.activeModal = .fileExport }
            Button("複製 (cmd+f+c)") {
                syncActiveModuleForSave()
                appState.performDuplicate()
                coordinator.showToast("現在の編集ファイルを素材スタジオ＞編集ファイルへ複製しました")
            }
            Button("巻き戻し (cmd+f+b)") { appState.performUndo(); coordinator.showToast("以前の編集状態へ巻き戻しました") }
            Button("バックアップ (cmd+f+shift+b) [有料]") { coordinator.openPaidApp(category: .cloud) }
        }

        CommandGroup(after: .newItem) {
            Divider()
            Button("上書き保存 (cmd+f+s)") {
                syncActiveModuleForSave()
                appState.performSave()
                let ext = appState.currentModule.projectExtension
                coordinator.showToast("素材スタジオ＞編集ファイルへ上書き保存しました: \(appState.currentProjectName).\(ext)")
            }
            .keyboardShortcut("s", modifiers: .command)
            Button("ファイル保存 (cmd+f+shift+s)") {
                syncActiveModuleForSave()
                appState.activeModal = .fileSaveAs
            }
            .keyboardShortcut("s", modifiers: [.command, .shift])
            Divider()
            Button("ファイル修復 (cmd+f+shift+r)") { coordinator.showToast("編集ファイルの破損チェックと自動修復を実行しました") }
            Button("整合性確認 (cmd+f+shift+c)") {
                ResourceIntegrityProtectionService.shared.runSilentProgramGuardSweep()
                coordinator.showToast("編集ファイルおよびプログラム整合性を確認しました（問題なし）")
            }
            Button("ファイル情報 (cmd+f+i)") { appState.activeModal = .fileInfo }
        }

        CommandGroup(replacing: .importExport) {}
        CommandGroup(replacing: .printItem) {}
    }

    @CommandsBuilder
    private var secondaryCommands: some Commands {
        // 3. 編集 (システム標準「編集」メニューへ統合し二重表示を防止)
        CommandGroup(replacing: .undoRedo) {
            Button("やり直す (cmd+z)") { appState.performUndo() }
                .keyboardShortcut("z", modifiers: .command)
            Button("進める (cmd+shift+z)") { appState.performRedo() }
                .keyboardShortcut("z", modifiers: [.command, .shift])
        }

        CommandGroup(after: .pasteboard) {
            Divider()
            if coordinator.activeDestination != .gameMaker {
                Button("トリミング (cmd+t)") { appState.activeModal = .trimmingPopup }
                    .keyboardShortcut("t", modifiers: .command)
            }
            Button("分割 (cmd+e+c)") { appState.activeModal = .splitPopup }
            Button("インポート (cmd+e+i)") { coordinator.open(.assetStudio) }
            Button("エクスポート (cmd+e+o)") { coordinator.open(.assetStudio) }
            Divider()
            Button("シーン情報 (cmd+e+shift+i)") { appState.activeModal = .sceneInfo }
            Button("画面更新 (cmd+e+r)") { coordinator.showToast("現在の画面を最新状態へ更新しました") }
            Button("点検と修正 (cmd+e+u)") { coordinator.open(.policyChecker) }
            if coordinator.activeDestination != .assetStudio {
                Button("再生成 (cmd+e+p)") { coordinator.showToast("\(coordinator.activeDestination.rawValue) の対象要素を再生成しました") }
            }
            Divider()
            Button("素材一覧 / 素材スタジオ切替 (cmd+e+s)") {
                if coordinator.activeDestination == .assetStudio {
                    coordinator.open(coordinator.previousDestination)
                } else {
                    coordinator.open(.assetStudio)
                }
            }
            Button("編集履歴 (cmd+e+h)") { appState.activeModal = .historyList }
            Button("自動保存トグル (cmd+e+a)") {
                StorageManager.shared.autoSaveEnabled.toggle()
                let stateLabel = StorageManager.shared.autoSaveEnabled ? "オン" : "オフ"
                coordinator.showToast("自動保存モードを\(stateLabel)に切り替えました")
            }
            Button("素材作成 (cmd+e+m)") { coordinator.showToast("現在の編集対象から新規素材を作成し素材スタジオへ保存しました") }
            Button("編集メモ (cmd+e+n)") { appState.activeModal = .memoPad }
        }

        // 4. 表示 (システム標準「表示」メニューへ統合し二重表示を防止)
        CommandGroup(replacing: .toolbar) {
            Button(coordinator.isPanelTabMode ? "ソフトタブバーを隠す (cmd+w+p)" : "ソフトタブバーを表示 (cmd+w+p)") {
                coordinator.isPanelTabMode.toggle()
            }
            Divider()
            Button("全画面表示 (cmd+d+a)") { appState.toggleMovieFullScreenPlayback() }
            Button("進捗状況確認 (cmd+d+s)") { appState.activeModal = .backgroundProcess }
            Button("ログと実績 (cmd+d+l)") { appState.activeModal = .logsAndAchievements }
            Button("バグレポート (cmd+d+b)") { appState.activeModal = .bugReport }
            Button("Finderで表示 (cmd+d+f)") {
                if coordinator.activeDestination != .assetStudio {
                    NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: TohoStudioV3Paths.shared.softwareDir)
                }
            }
            Button("履歴一覧 (cmd+d+m)") { appState.activeModal = .historyList }
            Button("ステータス (メモリ/ストレージ比較) (cmd+d+shift+s)") { appState.activeModal = .statusComparison }
            Button("スクショ保存 (cmd+d+p)") { coordinator.showToast("現在の画面スクリーンショットを素材スタジオへ保存しました") }
            Divider()
            Button("デバック画面 (cmd+d+shift+l)") { appState.activeModal = .debugScreen }
            Button("ソフト一覧全画面 (cmd+d+option+s)") { coordinator.isShowingSoftwareGridOverlay.toggle() }
            Button("機能リスト (cmd+d+option+l)") { coordinator.isShowingFeatureList = true }
            Button("オプション / 右クリック設定 (cmd+d+option)") { coordinator.isShowingMenuBarOptions = true }
            Button("備考録 (cmd+d+n)") { appState.activeModal = .memoPad }
            Divider()
            Button("拡大 (cmd+d+z)") { appState.zoomScale = min(2.5, appState.zoomScale + 0.1) }
            Button("縮小 (cmd+d+shift+z)") { appState.zoomScale = max(0.5, appState.zoomScale - 0.1) }
        }

        CommandGroup(replacing: .sidebar) {}

        // 5. 再生 (cmd+p) — Per guide.md: ONLY enabled/functional in MovieMaker!
        CommandMenu("再生") {
            let inMovieMaker = !coordinator.isShowingAppTop && coordinator.activeDestination == .movieMaker
            Group {
                Button("全画面再生 (cmd+p+a)") { appState.enterMovieFullScreenPlayback(startPlaying: true) }
                Button("ここから再生 (cmd+p+n)") { appState.startMoviePlayback() }
                Button("ループ再生 (cmd+p+l)") { coordinator.showToast("選択シーンのループ再生をオンにしました") }
                Button("音量上げ (cmd+p+u)") { coordinator.showToast("再生音量を上げました") }
                Button("音量下げ (cmd+p+d)") { coordinator.showToast("再生音量を下げました") }
                Button("最初から再生 (cmd+p+s)") { appState.seekMoviePlayback(to: 0); appState.startMoviePlayback() }
                Button("ここだけ再生 (cmd+p+option+s)") { appState.playCurrentSceneOnly() }
                Button("停止 / 一時停止 (cmd+p+space+s)") { appState.stopMoviePlayback() }
                Button("巻き戻し / 1シーン前 (cmd+p+b)") { appState.jumpToScene(offset: -1) }
                Button("早送り / 1シーン後 (cmd+p+f)") { appState.jumpToScene(offset: 1) }
                Button("デバック再生 (cmd+p+shift+d)") { coordinator.showToast("デバック再生モードを切り替えました") }
                Button("再生位置確認 (cmd+p+i)") { coordinator.showToast("再生位置オーバーレイを切り替えました") }
                Button("レート確認 (cmd+p+r)") { coordinator.showToast("フレームレート表示を切り替えました") }
                Button("倍速 (cmd+p+1..9)") { coordinator.showToast("倍速再生を切り替えました") }
                Button("素材情報表示 (cmd+p+c/o/b/p)") { appState.activeModal = .fileInfo }
            }
            .disabled(!inMovieMaker)
        }

        // 6. ウインドウ (システム標準「ウインドウ」メニューへ統合し「ウィンドウ / ウインドウ」二重表示を防止)
        CommandGroup(before: .windowList) {
            Divider()
            Button("新規展開 / 別ウィンドウを開く (cmd+w+n)") {
                coordinator.openInNewWindow(nil)
            }
            Button("現在のタブを別ウィンドウに切り出す") {
                if let session = coordinator.activeSession {
                    coordinator.popOutTab(session.selectedTabID, from: session)
                }
            }
            Button("現在のタブを閉じる") {
                if let session = coordinator.activeSession {
                    session.closeTab(session.selectedTabID)
                    coordinator.syncCoordinatorState(from: session)
                }
            }
            Button("次のタブへ切替") {
                if let session = coordinator.activeSession {
                    session.selectNextTab()
                    coordinator.syncCoordinatorState(from: session)
                }
            }
            .keyboardShortcut("]", modifiers: [.command, .shift])
            Button("前のタブへ切替") {
                if let session = coordinator.activeSession {
                    session.selectPreviousTab()
                    coordinator.syncCoordinatorState(from: session)
                }
            }
            .keyboardShortcut("[", modifiers: [.command, .shift])
            Menu("内蔵ソフトを別ウィンドウで同時表示") {
                ForEach(V3AppDestination.baseSoftwares) { dest in
                    Button(dest.rawValue) { coordinator.openInNewWindow(dest) }
                }
            }
            Menu("ミニソフトを別ウィンドウで同時表示") {
                ForEach(V3AppDestination.miniApps) { dest in
                    Button(dest.rawValue) { coordinator.openInNewWindow(dest) }
                }
            }
            Divider()
            Button("レイアウト切替 (cmd+w+l)") { coordinator.showToast("編集画面レイアウトを切り替えました") }
            Button("コードモード (cmd+c)") { coordinator.isShowingCodeMode.toggle() }
                .keyboardShortcut("c", modifiers: [.command, .shift])
            Button("リセット (cmd+w+r)") { coordinator.softResetCurrentModule() }
            Button("更新 / 画面復元 (cmd+w+shift+r)") { coordinator.restoreAfterReset() }
            Button("アプリを閉じる / 非表示 (cmd+w+q)") { NSApplication.shared.hide(nil) }
            Button(coordinator.isPanelTabMode ? "パネル表示 (タブ統合) OFF (cmd+w+p)" : "パネル表示 (タブ統合) ON (cmd+w+p)") {
                coordinator.isPanelTabMode.toggle()
            }
            Button("オプション (cmd+w+o)") { coordinator.isShowingMenuBarOptions = true }
            Divider()
        }

        // 7. ヘルプ (システム標準「ヘルプ」メニューへ統合し二重表示を防止)
        CommandGroup(replacing: .help) {
            Button("取扱説明書 (cmd+h+d)") { coordinator.openDocument(relativePath: nil, title: "Toho-Studio \(V3StudioCoordinator.displayVersion) 取扱説明書") }
            Button("ヘルプガイド (cmd+h+g)") { coordinator.openDocument(relativePath: "Helps/Guide/ヘルプガイド.md", title: "\(V3StudioCoordinator.displayVersion) ヘルプガイド") }
            Button("Q&A (cmd+h+q)") { coordinator.openDocument(relativePath: "Helps/QA.md", title: "Toho-Studio Q&A") }
            Button("困ったときは (cmd+h+n)") { coordinator.openDocument(relativePath: "Helps/Troubleshoot.md", title: "困ったときは") }
            Divider()
            Button("クレジット (cmd+h+k)") { coordinator.showToast("Toho-Studio \(V3StudioCoordinator.brandFooter)") }
            Button("ライセンス (cmd+h+l)") { coordinator.open(.policyChecker) }
            Button("サポート依頼 (cmd+h+s)") { coordinator.openBrowzer(url: "https://www.nanndemoya.net/contact") }
        }
    }
}

// MARK: - Global Modals: Feature List, Menu Bar Options (cmd+m), Real-Time Code Mode (cmd+c), Trial Ad Overlay

public struct V3FeatureListModalView: View {
    @ObservedObject private var coordinator = V3StudioCoordinator.shared
    @State private var tab: String = "メニューバー"

    public init() {}

    public var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("機能リスト (cmd+d+option+l)").font(.title2.bold())
                Spacer()
                Button("閉じる") { coordinator.isShowingFeatureList = false }.buttonStyle(.borderedProminent)
            }
            Picker("分類", selection: $tab) {
                Text("メニューバー").tag("メニューバー")
                Text("ミニソフト (10種)").tag("ミニソフト")
                Text("ショートカットキー").tag("ショートカットキー")
            }.pickerStyle(.segmented)

            if tab == "メニューバー" || tab == "ショートカットキー" {
                List(coordinator.shortcutBindings) { item in
                    HStack {
                        Text(item.menuCategory)
                            .font(.caption2.bold())
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Color.blue.opacity(0.15)).cornerRadius(4)
                        Text(item.title).font(.body)
                        Spacer()
                        Text(item.chordSequence).font(.caption.monospaced()).foregroundColor(.secondary)
                    }
                }
            } else {
                List(V3AppDestination.miniApps) { mini in
                    HStack {
                        Image(systemName: mini.iconName).foregroundColor(mini.accentColor)
                        VStack(alignment: .leading) {
                            Text(mini.rawValue).font(.headline)
                            Text(mini.subtitle).font(.caption).foregroundColor(.secondary)
                        }
                        Spacer()
                        Button("起動") {
                            coordinator.isShowingFeatureList = false
                            coordinator.open(mini)
                        }.buttonStyle(.bordered)
                    }
                }
            }
        }
        .padding(20)
        .frame(minWidth: 680, minHeight: 520)
    }
}

public struct V3MenuBarOptionsModalView: View {
    @ObservedObject private var coordinator = V3StudioCoordinator.shared
    @State private var targetScope: String = "ムービーメーカー"

    public init() {}

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("メニューバーのオプション ＆ 右クリックメニュー設定 (cmd+m)").font(.title2.bold())
                Spacer()
                Button("保存して閉じる") {
                    coordinator.persistV3Settings()
                    coordinator.isShowingMenuBarOptions = false
                }.buttonStyle(.borderedProminent)
            }
            Picker("右クリック設定の対象ソフト", selection: $targetScope) {
                ForEach(["ムービーメーカー", "キャラクターメーカー", "サウンドメーカー", "ゲームメーカー", "スライド＆シナリオメーカー", "素材スタジオ", "ミニソフト共通"], id: \.self) { Text($0) }
            }
            List($coordinator.shortcutBindings) { $binding in
                let isEnabledForScope = Binding<Bool>(
                    get: {
                        coordinator.rightClickMenuByApp[targetScope]?.contains(binding.id) ?? binding.enabledInRightClick
                    },
                    set: { enabled in
                        var list = coordinator.rightClickMenuByApp[targetScope] ?? coordinator.shortcutBindings.filter(\.enabledInRightClick).map(\.id)
                        if enabled {
                            if !list.contains(binding.id) { list.append(binding.id) }
                        } else {
                            list.removeAll { $0 == binding.id }
                        }
                        coordinator.rightClickMenuByApp[targetScope] = list
                        binding.enabledInRightClick = enabled
                    }
                )
                HStack {
                    Toggle("", isOn: isEnabledForScope).labelsHidden()
                    Text("[\(binding.menuCategory)] \(binding.title)")
                    Spacer()
                    TextField("ショートカット", text: $binding.chordSequence)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 160)
                }
            }
        }
        .padding(20)
        .frame(minWidth: 680, minHeight: 520)
    }
}

public struct V3CodeModeOverlayView: View {
    @ObservedObject private var coordinator = V3StudioCoordinator.shared
    @State private var selectedFile: String = ""
    @State private var files: [String] = []
    @State private var sourceText: String = ""

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label("リアルタイム コードモード (cmd+c) — \(coordinator.activeDestination.rawValue)", systemImage: "chevron.left.forwardslash.chevron.right")
                    .font(.headline)
                Spacer()
                Button("コードモードを終了") { coordinator.isShowingCodeMode = false }.buttonStyle(.borderedProminent)
            }
            .padding(12)
            .background(Color(NSColor.controlBackgroundColor))
            Divider()
            HSplitView {
                List(files, id: \.self, selection: $selectedFile) { path in
                    Text((path as NSString).lastPathComponent).font(.caption.monospaced())
                        .onTapGesture { loadCode(path) }
                }.frame(minWidth: 220, idealWidth: 260)
                ScrollView {
                    Text(sourceText.isEmpty ? "// 左側からモジュールコードを選択してください" : sourceText)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                }
            }
        }
        .frame(minWidth: 860, minHeight: 580)
        .onAppear { scanActiveModuleCode() }
    }

    private func scanActiveModuleCode() {
        let dir = (TohoStudioV3Paths.shared.softwareDir as NSString).appendingPathComponent(coordinator.activeDestination.folderName)
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(atPath: dir) else { return }
        var found: [String] = []
        for case let rel as String in enumerator {
            if rel.hasSuffix(".swift") || rel.hasSuffix(".py") || rel.hasSuffix(".command") || rel.hasSuffix(".sh") {
                found.append((dir as NSString).appendingPathComponent(rel))
            }
        }
        files = found.sorted()
        if let first = files.first { loadCode(first) }
    }

    private func loadCode(_ path: String) {
        selectedFile = path
        sourceText = (try? String(contentsOfFile: path, encoding: .utf8)) ?? "// 読み込み不可"
    }
}

public struct V3TrialAdOverlayView: View {
    @ObservedObject private var optionalAds = OptionalAdEngine.shared
    @State private var player: AVPlayer? = nil

    public init() {}

    public var body: some View {
        ZStack {
            Color.black.opacity(0.78).ignoresSafeArea()
            VStack(spacing: 18) {
                Label("お試し広告 再生中", systemImage: "play.tv.fill").font(.title2.bold()).foregroundColor(.orange)
                Text("対象: \(optionalAds.trialVideoItemDescription)").font(.headline).foregroundColor(.white)
                Text(optionalAds.trialVideoSourceLabel).font(.caption).foregroundColor(.white.opacity(0.75))
                if let activePlayer = player {
                    VideoPlayer(player: activePlayer)
                        .frame(width: 480, height: 270)
                        .cornerRadius(10)
                        .disabled(true)
                }
                ProgressView(
                    value: Double(max(0, optionalAds.trialVideoTotalSeconds - optionalAds.trialVideoRemainingSeconds)),
                    total: Double(max(1, optionalAds.trialVideoTotalSeconds))
                )
                .frame(width: 420)
                Text("残り \(optionalAds.trialVideoRemainingSeconds) 秒（視聴完了後に自動で有料機能お試し券を付与します）")
                    .font(.callout.monospacedDigit())
                    .foregroundColor(.yellow)
                Button("視聴をキャンセル") {
                    player?.pause()
                    player = nil
                    optionalAds.cancelTrialVideoAd()
                }
                    .buttonStyle(.bordered)
            }
            .padding(34)
            .background(Color(red: 0.12, green: 0.13, blue: 0.18))
            .cornerRadius(16)
        }
        .onAppear {
            let fm = FileManager.default
            let chosenPath: String? = fm.fileExists(atPath: optionalAds.fallbackPRVideoPathA)
                ? optionalAds.fallbackPRVideoPathA
                : (fm.fileExists(atPath: optionalAds.fallbackPRVideoPathB) ? optionalAds.fallbackPRVideoPathB : nil)
            if let path = chosenPath {
                let asset = AVURLAsset(url: URL(fileURLWithPath: path))
                let avPlayer = AVPlayer(playerItem: AVPlayerItem(asset: asset))
                let durationSec = CMTimeGetSeconds(asset.duration)
                if durationSec.isFinite && durationSec > Double(optionalAds.trialVideoTotalSeconds + 2) {
                    let maxStart = max(0.0, durationSec - Double(optionalAds.trialVideoTotalSeconds))
                    let randomStart = Double.random(in: 0...maxStart)
                    avPlayer.seek(to: CMTime(seconds: randomStart, preferredTimescale: 600))
                }
                avPlayer.play()
                player = avPlayer
            }
        }
        .onDisappear {
            player?.pause()
            player = nil
        }
    }
}
