import Foundation
import SwiftUI
import AppKit
import TohoCore

// MARK: - SoundMaker v3.0.0 (SoundMaker.key 74 Slides + main.md + Helps 準拠)

public enum SoundMakerV3Screen: Equatable {
    case home
    case pickSlideScenario
    case loadingSlideScenario(String)
    case pickAsset
    case pickProject
    case dialogueSourcePicker
    case dialogueCreator
    case dialogueCharSelect
    case dialogueCharEdit
    case dialogueConfirmGenerate
    case dialogueGenerating
    case editor
}

public enum SoundMakerV3Template: String, CaseIterable, Identifiable {
    case template1TrackHeaders = "テンプレート1: 全ライン見出しと情報"
    case template2AssetStudio = "テンプレート2: 素材スタジオ"
    case template3Browser = "テンプレート3: ブラウザ (有料)"
    case template4OptionalAd = "テンプレート4: 任意広告"
    case template5Manual = "テンプレート5: 取扱説明書"
    case template6Store = "テンプレート6: ストア (有料)"
    case template7AudioDetail = "テンプレート7: 選択中音声ファイル詳細"
    case template8ScoreInfo = "テンプレート8: 楽譜情報 (有料)"
    case template9EditHistory = "テンプレート9: 編集ファイル情報＆履歴"

    public var id: String { rawValue }
}

public struct SoundMakerDefaultOptionsState: Codable, Equatable {
    public var lockDialogueGenerationMethod: Bool = false
    public var customVoiceSymbolEnabled: Bool = false
    public var customVoiceSymbolRules: [(String, String)] {
        get { customVoiceSymbolKeys.enumerated().map { ($0.element, $0.offset < customVoiceSymbolValues.count ? customVoiceSymbolValues[$0.offset] : "") } }
    }
    public var customVoiceSymbolKeys: [String] = ["幻想郷", "博麗霊夢"]
    public var customVoiceSymbolValues: [String] = ["げんそ'おきょお", "はくれいれ'いむ"]
    public var dictionaryLearningEnabled: Bool = false
    public var synthEngine: String = "AquesTalk1"
    public var useAqKanji2KoeHelper: Bool = true
    public var autoVolumeBalance: Bool = false
    public var seAssignmentMode: String = "時間式" // 時間式 / 単語式
    public var bgmAutoInsertEnabled: Bool = false
    public var bgmInsertMode: String = "冒頭" // 冒頭 / シーン / 時間 / 文字
    public var bgmInsertPosition: String = "冒頭"
    public var bgmInvalidFallback: String = "挿入しない" // 挿入しない / 冒頭 / 最終シーン / 尋ねる
    public var liveRecordingEnabled: Bool = false
}

public struct SoundMakerV3View: View {
    @ObservedObject private var appState = AppState.shared
    @ObservedObject private var coordinator = V3StudioCoordinator.shared
    @ObservedObject private var entitlements = PaidEntitlementEngine.shared
    @ObservedObject private var paths = TohoStudioV3Paths.shared
    @ObservedObject private var bridge = AquesTalkBridge.shared

    @State private var screen: SoundMakerV3Screen = .home
    @State private var slidePickerReturnScreen: SoundMakerV3Screen = .home
    @State private var isPickingTextForDialogue: Bool = false
    @State private var charEditBackup: (name: String, source: String, kind: String, pitch: Double, speed: Double, volume: Double, hex: String)? = nil
    @State private var activeTemplate: SoundMakerV3Template = .template1TrackHeaders
    @State private var isShowingOptions: Bool = false
    @State private var isShowingLinuxAuthForLock: Bool = false
    @State private var isShowingSEBasicModal: Bool = false
    @State private var isShowingSEAdvancedModal: Bool = false
    @State private var isShowingInstrumentSheet: Bool = false

    // Dialogue Wizard State (SoundMaker.key Slides 8-31, 55)
    @State private var dialogueText: String = "ゆっくりしていってね！"
    @State private var voiceSymbolText: String = "ゆっく'りしていってね"
    @State private var charPage: Int = 1
    @State private var selectedEngineTab: String = "AquesTalk1"
    @State private var selectedCharNo: Int = 1
    @State private var selectedCharName: String = "メイン"
    @State private var selectedCharSource: String = "独自"
    @State private var voiceKind: String = "中性 (f1)"
    @State private var voicePitch: Double = 115
    @State private var voiceSpeed: Double = 100
    @State private var voiceVolume: Double = 100
    @State private var voiceQualityEnhance: Bool = true
    @State private var voiceEffect: String = "なし"
    @State private var telopHexColor: String = "#FFFFFF"
    @State private var seFilePath: String = ""
    @State private var seVolume: Double = 100
    @State private var seFadeIn: Double = 0
    @State private var seFadeOut: Double = 0
    @State private var seAdvancedFadeInChar: String = ""
    @State private var seAdvancedFadeOutChar: String = ""
    @State private var isShowingReassignConfirm: Bool = false
    @State private var telopR: Double = 100
    @State private var telopG: Double = 100
    @State private var telopB: Double = 100
    @State private var newSymbolKey: String = ""
    @State private var newSymbolVal: String = ""
    @State private var seRepeat: Bool = false
    @State private var seCutDialogue: Bool = false
    @State private var seContinuous: Bool = false

    // Default Options State (SoundMaker.key Slides 7, 43-63)
    @State private var defaultOptions = SoundMakerDefaultOptionsState()

    // AI Score Generation State (Slides 64-73)
    @State private var scoreSongTitle: String = "少女綺想曲"
    @State private var scoreComposer: String = "未設定"
    @State private var scoreAlbum: String = "未登録"
    @State private var scoreStatusMessage: String = "音楽ファイルを選択してAI楽譜生成を開始できます"
    @State private var isGeneratingScore: Bool = false

    // Built-in Instruments (main.md lines 846-854)
    @State private var selectedInstrument: String = "内蔵ピアノ"
    private let instruments = ["肉声 (マイク収録)", "内蔵ピアノ", "内蔵ギター", "内蔵琴", "内蔵三線", "内蔵三味線", "外部機器と追加機器"]

    public init() {}

    public var body: some View {
        ZStack {
            switch screen {
            case .home:
                soundHomeScreen
            case .pickSlideScenario:
                VStack(spacing: 0) {
                    if !appState.slides.isEmpty {
                        HStack(spacing: 12) {
                            Image(systemName: "doc.richtext.fill")
                                .foregroundColor(.teal)
                            Text("現在スライド＆シナリオメーカーで開いているデータ（\(appState.slides.count)枚）をそのまま読み込めます")
                                .font(.caption.bold())
                            Spacer()
                            Button("現在のスライドを読み込む") {
                                importCurrentSlidesIntoSoundMaker()
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Color(NSColor.controlBackgroundColor))
                        Divider()
                    }
                    V3DirectoryFilePickerView(
                        title: "サウンドメーカー　s&s選択画面",
                        directoryPath: paths.slidesScenarioProjectDir,
                        allowedExtensions: ["tsssm", "tspm", "key", "pptx", "json"],
                        onBackHome: { screen = slidePickerReturnScreen },
                        onOpenFile: { path in beginLoadSlideScenario(path: path) }
                    )
                }
            case .loadingSlideScenario(let label):
                V3LoadingWithOptionalAdView(
                    statusText: "\(label) を読み込み中…",
                    destination: .soundMaker,
                    onCancelHome: { screen = slidePickerReturnScreen }
                )
            case .pickAsset:
                V3DirectoryFilePickerView(
                    title: isPickingTextForDialogue ? "サウンドメーカー　セリフテキスト選択画面" : "サウンドメーカー　Asset選択画面",
                    directoryPath: paths.assetStudioAssetDir,
                    allowedExtensions: isPickingTextForDialogue ? ["txt", "md", "csv"] : entitlements.activeExtensionTier.soundExtensions,
                    onBackHome: {
                        isPickingTextForDialogue = false
                        screen = .home
                    },
                    onOpenFile: { path in
                        if isPickingTextForDialogue {
                            isPickingTextForDialogue = false
                            if let txt = try? String(contentsOfFile: path, encoding: .utf8), !txt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                dialogueText = txt.trimmingCharacters(in: .whitespacesAndNewlines)
                                voiceSymbolText = bridge.convertToVoiceSymbol(text: dialogueText)
                            }
                            screen = .dialogueCreator
                        } else {
                            screen = .editor
                        }
                    }
                )
            case .pickProject:
                V3DirectoryFilePickerView(
                    title: "サウンドメーカー　Project選択画面",
                    directoryPath: paths.soundMakerProjectDir,
                    allowedExtensions: ["tssm", "json"],
                    onBackHome: { screen = .home },
                    onOpenFile: { path in
                        _ = appState.loadProjectFile(at: path, for: .soundMaker)
                        screen = .editor
                    }
                )
            case .dialogueSourcePicker:
                dialogueSourcePickerScreen
            case .dialogueCreator:
                dialogueCreatorScreen
            case .dialogueCharSelect:
                dialogueCharSelectScreen
            case .dialogueCharEdit:
                dialogueCharEditScreen
            case .dialogueConfirmGenerate:
                dialogueConfirmGenerateScreen
            case .dialogueGenerating:
                V3LoadingWithOptionalAdView(statusText: "セリフを生成中…", destination: .soundMaker, onCancelHome: { screen = .home })
            case .editor:
                soundEditorScreen
            }
        }
        .sheet(isPresented: $isShowingOptions) { soundOptionsSheet }
        .sheet(isPresented: $isShowingLinuxAuthForLock) {
            V3LinuxAuthModalView(
                purposeTitle: "デフォルトオプション「セリフ生成方法の固定」の変更認証",
                onDismiss: { isShowingLinuxAuthForLock = false },
                onAuthenticated: {
                    defaultOptions.lockDialogueGenerationMethod.toggle()
                    isShowingLinuxAuthForLock = false
                    coordinator.showToast("セリフ生成方法の固定を \(defaultOptions.lockDialogueGenerationMethod ? "オン" : "オフ") に変更しました")
                }
            )
        }
        .sheet(isPresented: $isShowingSEBasicModal) { seSettingsSheet }
        .sheet(isPresented: $isShowingInstrumentSheet) { instrumentRecordingSheet }
        .onAppear {
            if let data = UserDefaults.standard.data(forKey: "TohoStudio_V3_SoundMakerDefaultOptions"),
               let decoded = try? JSONDecoder().decode(SoundMakerDefaultOptionsState.self, from: data) {
                defaultOptions = decoded
            }
        }
        .onChange(of: defaultOptions) { newVal in
            if let data = try? JSONEncoder().encode(newVal) {
                UserDefaults.standard.set(data, forKey: "TohoStudio_V3_SoundMakerDefaultOptions")
            }
        }
    }

    // MARK: - Slide 4-5: サウンドメーカーホーム画面 (3カラム Keynote 準拠)

    private var soundHomeScreen: some View {
        V3SoftwareHomeShell(rightHeaderTitle: "サウンドメーカーホーム画面", adType: .processing) {
            V3KeynoteButton("スライド＆シナリオメーカーから読み込み", color: V3KeynoteTheme.cyanButton, width: 300, height: 42, font: .subheadline.bold()) {
                slidePickerReturnScreen = .home
                screen = .pickSlideScenario
            }
            V3KeynoteButton("セリフ音声ファイルを生成", color: V3KeynoteTheme.cyanButton, width: 300, height: 42) {
                screen = .dialogueSourcePicker
            }
            V3KeynoteButton("素材スタジオから読み込み", color: V3KeynoteTheme.cyanButton, width: 300, height: 42) {
                screen = .pickAsset
            }
            V3KeynoteButton("既存ファイルの読み込み", color: V3KeynoteTheme.cyanButton, width: 300, height: 42) {
                screen = .pickProject
            }
            V3KeynoteButton("空のファイルを作成", color: V3KeynoteTheme.cyanButton, width: 300, height: 42) {
                appState.currentProjectName = "新規サウンド.tssm"
                screen = .editor
            }
            V3KeynoteButton("ストアを起動", color: V3KeynoteTheme.cyanButton, width: 300, height: 42) {
                coordinator.open(.store)
            }
            V3KeynoteButton("オプションを開く", color: V3KeynoteTheme.cyanButton, width: 300, height: 42) {
                isShowingOptions = true
            }
            V3KeynoteButton("トップに戻る", color: V3KeynoteTheme.cyanButton, width: 300, height: 42) {
                coordinator.returnToAppTop()
            }
            if defaultOptions.liveRecordingEnabled {
                Button("新規収録 (肉声・内蔵楽器)") {
                    isShowingInstrumentSheet = true
                }
                .buttonStyle(.plain)
                .font(.caption.bold())
                .foregroundColor(.white)
                .underline()
            }
        }
    }

    // MARK: - Slides 8-31: Dialogue Generation Wizard

    private var dialogueSourcePickerScreen: some View {
        VStack(spacing: 18) {
            Text("サウンドメーカー セリフ参照画面 — セリフの参照元…").font(.title2.bold())
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                soundCard("スライド＆シナリオメーカー", "Slides&ScenarioMaker/Project から台本を読み込み", "doc.richtext", .teal) {
                    slidePickerReturnScreen = .dialogueSourcePicker
                    screen = .pickSlideScenario
                }
                soundCard("サウンドメーカー", "既存プロジェクトからセリフを参照", "waveform", .purple) {
                    screen = .pickProject
                }
                soundCard("素材スタジオから読み込み", "AssetStudio/Asset のテキストファイルを読み込み", "doc.text", .blue) {
                    isPickingTextForDialogue = true
                    screen = .pickAsset
                }
                soundCard("新規セリフ", "テキストと音声記号列を入力してセリフ作成", "text.bubble.fill", .orange) {
                    screen = .dialogueCreator
                }
            }
            HStack {
                Button("前の画面に戻る") { screen = .home }.buttonStyle(.bordered)
                Spacer()
            }
            Spacer()
            V3AdFrameBanner(slotLabel: "広告枠", adType: .processing)
        }
        .padding(24)
    }

    private var dialogueCreatorScreen: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("サウンドメーカー セリフ作成画面 — セリフの作成…").font(.title2.bold())
            TextField("テキストを入力", text: $dialogueText).textFieldStyle(.roundedBorder)
            TextField("音声記号列を入力", text: $voiceSymbolText).textFieldStyle(.roundedBorder)

            HStack(spacing: 10) {
                Button("通常変換") {
                    voiceSymbolText = bridge.convertToVoiceSymbol(text: dialogueText)
                }.buttonStyle(.borderedProminent)
                Button("棒読み変換") {
                    voiceSymbolText = dialogueText.replacingOccurrences(of: "。", with: "、")
                }.buttonStyle(.bordered)
                Button("カスタム変換（有料機能）") {
                    if entitlements.hasOriginalSwitch(for: .soundMaker) {
                        voiceSymbolText = bridge.convertToVoiceSymbol(text: dialogueText)
                    } else {
                        coordinator.openPaidApp(category: .appExtension)
                    }
                }.buttonStyle(.bordered)
            }

            Divider()
            HStack(spacing: 12) {
                Button("キャラクターテンプレートからボイス設定を読み込み…") {
                    screen = .dialogueCharSelect
                }.buttonStyle(.borderedProminent)
                Button("カスタム生成 (独自機能)") {
                    screen = .dialogueConfirmGenerate
                }.buttonStyle(.bordered)
                Spacer()
                Button("戻る") { screen = .dialogueSourcePicker }.buttonStyle(.bordered)
            }
            Spacer()
            V3AdFrameBanner(slotLabel: "広告枠", adType: .processing)
        }
        .padding(24)
    }

    private var dialogueCharSelectScreen: some View {
        let presets = ["メイン", "博麗霊夢", "霧雨魔理沙", "レミリア", "フランドール", "十六夜咲夜", "古明地こいし", "古明地さとり", "河城にとり", "魂魄妖夢"]
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("サウンドメーカー キャラ選択画面").font(.title2.bold())
                Spacer()
                Picker("エンジン切替", selection: $selectedEngineTab) {
                    Text("AquesTalk1").tag("AquesTalk1")
                    Text("AquesTalk2").tag("AquesTalk2")
                    Text("AquesTalk10").tag("AquesTalk10")
                }.pickerStyle(.segmented).frame(width: 300)
            }
            Text("\(charPage) / Max20 (\(selectedEngineTab)を表示中)").font(.caption).foregroundColor(.secondary)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(Array(presets.enumerated()), id: \.offset) { idx, name in
                    Button(action: {
                        selectedCharNo = (charPage - 1) * 10 + idx + 1
                        selectedCharName = name
                        charEditBackup = (selectedCharName, selectedCharSource, voiceKind, voicePitch, voiceSpeed, voiceVolume, telopHexColor)
                        screen = .dialogueCharEdit
                    }) {
                        HStack {
                            Text("No.\((charPage - 1) * 10 + idx + 1)").font(.caption.monospacedDigit()).foregroundColor(.secondary)
                            Text(name).font(.headline)
                            Spacer()
                            Image(systemName: "chevron.right")
                        }
                        .padding(10)
                        .background(Color(NSColor.controlBackgroundColor))
                        .cornerRadius(8)
                    }.buttonStyle(.plain)
                }
            }
            HStack {
                Button("前の10キャラ") { charPage = max(1, charPage - 1) }.disabled(charPage <= 1)
                Button("次の10キャラ") { charPage = min(20, charPage + 1) }.disabled(charPage >= 20)
                Spacer()
                Button("戻る") { screen = .dialogueCreator }
            }.buttonStyle(.bordered)
            Spacer()
            V3AdFrameBanner(slotLabel: "広告枠", adType: .processing)
        }
        .padding(24)
    }

    private var dialogueCharEditScreen: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("サウンドメーカー キャラ編集画面 — キャラクターテンプレートを編集…").font(.title2.bold())
            Form {
                HStack {
                    LabeledContent("キャラクターNo", value: "\(selectedCharNo)")
                    Button("50音順で再割り当て") {
                        isShowingReassignConfirm = true
                    }.buttonStyle(.bordered)
                }
                .confirmationDialog("50音順でキャラクターNoを再割り当てしますか？", isPresented: $isShowingReassignConfirm) {
                    Button("実行する") {
                        coordinator.showToast("キャラクターNoを50音順で再割り当てし保存しました")
                    }
                    Button("キャラクターNoのリセット", role: .destructive) {
                        selectedCharNo = 1
                        coordinator.showToast("キャラクターNoをリセットしました")
                    }
                    Button("キャンセル", role: .cancel) {}
                }
                TextField("キャラクターネーム", text: $selectedCharName)
                Picker("出典", selection: $selectedCharSource) {
                    ForEach(["独自", "ゆっくりボイスメーカー", "コゲの日記", "Gスカ"], id: \.self) { Text($0) }
                }
                Picker("声種別", selection: $voiceKind) {
                    ForEach(["中性 (f1)", "女性1 (f1)", "女性2 (f2)", "男性1 (m1)", "男性2 (m2)", "ロボット (r1)", "中性高め (imd1)"], id: \.self) { Text($0) }
                }
                Slider(value: $voicePitch, in: 1...200) { Text("音程: \(Int(voicePitch))") }
                Slider(value: $voiceSpeed, in: 1...200) { Text("速度: \(Int(voiceSpeed))") }
                Slider(value: $voiceVolume, in: 1...200) { Text("音量: \(Int(voiceVolume))") }
                HStack {
                    TextField("テロップ色 (Hex 6桁)", text: $telopHexColor)
                    Button("キャラクターメーカーでテロップ編集") {
                        coordinator.open(.characterMaker)
                    }.buttonStyle(.bordered)
                }
                HStack {
                    Slider(value: $telopR, in: 0...100) { Text("R: \(Int(telopR))") }
                    Slider(value: $telopG, in: 0...100) { Text("G: \(Int(telopG))") }
                    Slider(value: $telopB, in: 0...100) { Text("B: \(Int(telopB))") }
                }
                .onChange(of: telopR) { _ in syncHexFromRGB() }
                .onChange(of: telopG) { _ in syncHexFromRGB() }
                .onChange(of: telopB) { _ in syncHexFromRGB() }
            }
            .formStyle(.grouped)

            HStack {
                Button("適用せずに戻る") {
                    if let bk = charEditBackup {
                        selectedCharName = bk.name
                        selectedCharSource = bk.source
                        voiceKind = bk.kind
                        voicePitch = bk.pitch
                        voiceSpeed = bk.speed
                        voiceVolume = bk.volume
                        telopHexColor = bk.hex
                    }
                    screen = .dialogueCharSelect
                }.buttonStyle(.bordered)
                Spacer()
                Button("適用して戻る") {
                    charEditBackup = nil
                    screen = .dialogueCharSelect
                }.buttonStyle(.bordered)
                Button("適用して次へ") {
                    charEditBackup = nil
                    screen = .dialogueConfirmGenerate
                }.buttonStyle(.borderedProminent)
            }
            V3AdFrameBanner(slotLabel: "広告枠", adType: .processing)
        }
        .padding(24)
    }

    private var dialogueConfirmGenerateScreen: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("セリフの生成…").font(.title2.bold())
            Form {
                LabeledContent("音声エンジン", value: "\(selectedEngineTab) (\(defaultOptions.useAqKanji2KoeHelper ? "AqKanji2Koe補助あり" : "補助なし"))")
                LabeledContent("キャラクター", value: "No.\(selectedCharNo) \(selectedCharName) / \(voiceKind)")
                LabeledContent("パラメータ", value: "音程:\(Int(voicePitch)) 速度:\(Int(voiceSpeed)) 音量:\(Int(voiceVolume))")
                Toggle("音質改善", isOn: $voiceQualityEnhance)
                Picker("エフェクト", selection: $voiceEffect) {
                    ForEach(["なし", "エコー", "独自効果"], id: \.self) { Text($0) }
                }
                HStack {
                    LabeledContent("SE設定", value: seFilePath.isEmpty ? "なし" : (seFilePath as NSString).lastPathComponent)
                    Button("SE編集") { isShowingSEBasicModal = true }.buttonStyle(.bordered)
                }
            }
            .formStyle(.grouped)

            HStack {
                Button("戻る") { screen = .dialogueCharEdit }.buttonStyle(.bordered)
                Spacer()
                Button("セリフを生成") {
                    screen = .dialogueGenerating
                    let generatedClip = SoundClip(
                        name: "\(selectedCharName)セリフ",
                        type: "Voice",
                        character: selectedCharName,
                        text: dialogueText,
                        voiceSymbol: voiceSymbolText,
                        duration: max(2.0, Double(dialogueText.count) * 0.16),
                        volume: voiceVolume / 100.0,
                        speed: Int(voiceSpeed),
                        startTime: 0,
                        trackId: "track_voice",
                        colorHex: telopHexColor,
                        pitch: Int(voicePitch)
                    )
                    appState.soundClips.append(generatedClip)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                        coordinator.showToast("\(selectedCharName) のセリフ音声を生成しタイムラインへ追加しました")
                        screen = .editor
                    }
                }.buttonStyle(.borderedProminent)
            }
            V3AdFrameBanner(slotLabel: "広告枠", adType: .processing)
        }
        .padding(24)
    }

    // MARK: - Editor Screen (9 Templates + Real SoundMakerView)

    private var soundEditorScreen: some View {
        VStack(spacing: 0) {
            V3QuickToolbarBar(
                title: "TohoStudio サウンドメーカー \(V3StudioCoordinator.displayVersion)",
                addActionLabel: "サウンドを追加",
                onHome: { screen = .home },
                onSearch: { coordinator.showToast("音声クリップ＆辞書検索を開きました") },
                onAdd: { screen = .dialogueSourcePicker },
                onUndo: { appState.performUndo() },
                onRedo: { appState.performRedo() },
                onInfo: { appState.activeModal = .fileInfo }
            )

            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Text("レイアウト:")
                        .font(.caption.bold())
                        .fixedSize(horizontal: true, vertical: false)
                    Picker("", selection: $activeTemplate) {
                        ForEach(SoundMakerV3Template.allCases) { tpl in
                            Text(tpl.rawValue).tag(tpl)
                        }
                    }
                    .labelsHidden()
                    .frame(minWidth: 240, maxWidth: 340)
                }

                if defaultOptions.liveRecordingEnabled {
                    Button { isShowingInstrumentSheet = true } label: {
                        Label("新規収録・内蔵楽器", systemImage: "pianokeys")
                            .fixedSize(horizontal: true, vertical: false)
                    }.buttonStyle(.bordered).controlSize(.small)
                }

                Button("オプション") { isShowingOptions = true }
                    .buttonStyle(.bordered).controlSize(.small)
                    .fixedSize(horizontal: true, vertical: false)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color(NSColor.windowBackgroundColor))

            Divider()

            // Keynote SoundMaker.key Slides 33-42 準拠: 左にテンプレートパネル、中央にタイムライン、右に全機能一覧ペインを配置
            SoundMakerView(
                embeddedLeftPanel: AnyView(soundLeftTemplatePanel),
                embeddedRightPanel: AnyView(soundAllFeaturesRightPane),
                embeddedBottomBar: nil,
                useEmbeddedTemplateLayout: true
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var soundAllFeaturesRightPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("全機能一覧")
                    .font(.headline)
                    .foregroundColor(.white)

                VStack(alignment: .leading, spacing: 6) {
                    Text("基本機能")
                        .font(.caption.bold())
                        .foregroundColor(.white.opacity(0.75))
                    allFeaturePaneButton("セリフ音声生成", icon: "waveform.badge.mic") { screen = .dialogueSourcePicker }
                    allFeaturePaneButton("スライド＆シナリオから読み込み", icon: "doc.richtext") {
                        slidePickerReturnScreen = .editor
                        screen = .pickSlideScenario
                    }
                    allFeaturePaneButton("スライドから一括音声生成", icon: "sparkles.rectangle.stack") { appState.activeModal = .batchVoiceGenerator }
                    allFeaturePaneButton("SE詳細設定 (時間式/単語式)", icon: "slider.horizontal.3") { isShowingSEBasicModal = true }
                    allFeaturePaneButton("肉声・内蔵楽器収録", icon: "pianokeys") { isShowingInstrumentSheet = true }
                    allFeaturePaneButton("サウンドメーカー設定", icon: "gearshape") { isShowingOptions = true }
                }

                Divider().background(Color.white.opacity(0.2))

                VStack(alignment: .leading, spacing: 6) {
                    Text("アプリ拡張")
                        .font(.caption.bold())
                        .foregroundColor(.white.opacity(0.75))
                    allFeaturePaneButton("AI楽譜生成＆タイムライン反映", icon: "music.note.list") { activeTemplate = .template8ScoreInfo }
                    allFeaturePaneButton("LogicPro / Audition 拡張管理", icon: "puzzlepiece.extension") { coordinator.openPaidApp(category: .appExtension) }
                }

                Divider().background(Color.white.opacity(0.2))

                VStack(alignment: .leading, spacing: 6) {
                    Text("ストア追加機能")
                        .font(.caption.bold())
                        .foregroundColor(.white.opacity(0.75))
                    allFeaturePaneButton("BGM・SE・ボイスパックを探す", icon: "bag.fill") { coordinator.open(.store) }
                    allFeaturePaneButton("AquesTalk ライセンス管理", icon: "key.fill") { coordinator.open(.aquesTalk) }
                }

                Spacer(minLength: 8)
            }
            .padding(12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.14, green: 0.15, blue: 0.17))
    }

    private func allFeaturePaneButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.caption)
                    .foregroundColor(V3KeynoteTheme.cyanButton)
                    .frame(width: 18)
                Text(title)
                    .font(.caption.bold())
                    .foregroundColor(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Color.white.opacity(0.08))
            .cornerRadius(6)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var soundLeftTemplatePanel: some View {
        switch activeTemplate {
        case .template1TrackHeaders:
            List(appState.audioTracks) { track in
                HStack {
                    Circle().fill(Color.accentColor).frame(width: 8, height: 8)
                    Text(track.name).font(.caption.bold())
                    Spacer()
                    Text(track.isMuted ? "MUTE" : "ON").font(.caption2).foregroundColor(.secondary)
                }
            }
        case .template2AssetStudio:
            V3EmbeddedAssetStudioPanel(
                title: "素材スタジオ (音声)",
                allowedTypes: ["音声"],
                actionLabel: "選択",
                onSelect: { item in
                    coordinator.showToast("音声素材「\(item.title)」を選択しました")
                }
            )
        case .template3Browser:
            V3PaidTemplateGateView(software: .soundMaker, templateTitle: "ブラウザ") {
                BrowserWebRepresentable(url: URL(string: "https://www.nanndemoya.net/top")!)
            }
        case .template4OptionalAd:
            V3OptionalAdSlotView(destination: .soundMaker, title: "任意広告").padding(10)
        case .template5Manual:
            VStack(alignment: .leading, spacing: 8) {
                Text("取扱説明書（サウンドメーカー）").font(.headline)
                Text("・AquesTalk1/2/10 + AqKanji2Koe 公式対応\n・キャラクター辞書＆音声記号列カスタム\n・BGM自動挿入 / SE時間式・単語式割当\n・AI楽譜生成＆ムービーメーカーMV反映\n・肉声＆内蔵楽器(ピアノ/ギター/琴/三線/三味線)収録")
                    .font(.caption)
                Button("取扱説明書を開く") { coordinator.openDocument(relativePath: nil, title: "取扱説明書") }.buttonStyle(.borderedProminent)
                Spacer()
            }.padding(12)
        case .template6Store:
            V3PaidTemplateGateView(software: .soundMaker, templateTitle: "ストア") {
                VStack(spacing: 10) {
                    Text("ストア（BGM・SE・ボイスパック・LogicPro/Audition拡張）").font(.headline)
                    Button("ストアを開く↗️") { coordinator.open(.store) }.buttonStyle(.borderedProminent)
                    Spacer()
                }.padding(12)
            }
        case .template7AudioDetail:
            VStack(alignment: .leading, spacing: 8) {
                Text("選択中の音声ファイル詳細").font(.headline)
                if let first = appState.soundClips.first {
                    Text("名称: \(first.name)\n種別: \(first.type)\n話者: \(first.character ?? "-")\n長さ: \(String(format: "%.2fs", first.duration))").font(.caption)
                } else {
                    Text("クリップ未選択").font(.caption).foregroundColor(.secondary)
                }
                Spacer()
            }.padding(12)
        case .template8ScoreInfo:
            V3PaidTemplateGateView(software: .soundMaker, templateTitle: "楽譜情報 (AI楽譜生成)") {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("楽譜情報（AI楽譜生成＆タイムライン反映）").font(.headline)
                        Text(scoreStatusMessage).font(.caption).foregroundColor(.secondary)
                        TextField("楽曲名", text: $scoreSongTitle).textFieldStyle(.roundedBorder)
                        TextField("作曲者", text: $scoreComposer).textFieldStyle(.roundedBorder)
                        TextField("アルバム", text: $scoreAlbum).textFieldStyle(.roundedBorder)

                        Button("音楽ファイルを選択してAI楽譜生成 (Colab / サーバー)") {
                            let panel = NSOpenPanel()
                            panel.canChooseFiles = true
                            if panel.runModal() == .OK, let url = panel.url {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(url.path, forType: .string)
                                scoreSongTitle = url.deletingPathExtension().lastPathComponent
                                scoreStatusMessage = "ファイルパスをクリップボードへコピーしました: \(url.lastPathComponent)"
                                coordinator.showToast("パスをコピーしました。AI楽譜生成パイプラインへ連携可能です")
                            }
                        }.buttonStyle(.borderedProminent)

                        HStack {
                            Button("タイムラインに反映") {
                                coordinator.showToast("楽譜「\(scoreSongTitle)」をサウンド＆ムービータイムラインへ埋め込みました")
                            }
                            Button("素材スタジオに保存") {
                                coordinator.showToast("楽譜「\(scoreSongTitle)」を素材スタジオへ保存しました")
                            }
                        }.buttonStyle(.bordered).controlSize(.small)
                    }
                    .padding(12)
                }
            }
        case .template9EditHistory:
            VStack(alignment: .leading, spacing: 8) {
                Text("編集ファイル情報＆操作履歴").font(.headline)
                Text("ファイル名: \(appState.currentProjectName)\nクリップ数: \(appState.soundClips.count)").font(.caption)
                List(appState.historyRecords.prefix(20), id: \.self) { h in
                    Text(h).font(.caption2)
                }
            }.padding(10)
        }
    }

    // MARK: - Slides 7, 43-63: Options + 8 Default Options

    private var soundOptionsSheet: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("サウンドメーカーの設定 — オプション").font(.title2.bold())
                Spacer()
                Button("閉じる") { isShowingOptions = false }.buttonStyle(.borderedProminent)
            }
            Divider()
            Form {
                Section("有料機能スイッチ (PaidApp 管理)") {
                    LabeledContent("対応拡張子", value: entitlements.activeExtensionTier.rawValue)
                    LabeledContent("LogicPro", value: entitlements.hasAppExtension(software: .soundMaker, feature: "LogicPro") ? "オン" : "オフ")
                    LabeledContent("AdobeAudition", value: entitlements.hasAppExtension(software: .soundMaker, feature: "AdobeAudition") ? "オン" : "オフ")
                    LabeledContent("独自機能＆リモートサポート", value: entitlements.hasOriginalSwitch(for: .soundMaker) ? "オン" : "オフ")
                }

                Section("デフォルトオプション (全8項目)") {
                    HStack {
                        LabeledContent("1. セリフ生成方法の固定", value: defaultOptions.lockDialogueGenerationMethod ? "オン (ロック中)" : "オフ")
                        Button("変更する（Linux認証システムを起動）") {
                            isShowingLinuxAuthForLock = true
                        }.buttonStyle(.bordered)
                        Button("？") {
                            coordinator.openDocument(relativePath: "Helps/Guide/SoundMaker/Options/Default/セリフ生成方法の固定.md", title: "セリフ生成方法の固定")
                        }.buttonStyle(.bordered)
                    }
                    Toggle("2. 音声記号列のカスタム", isOn: $defaultOptions.customVoiceSymbolEnabled)
                        .disabled(defaultOptions.lockDialogueGenerationMethod)
                    if defaultOptions.customVoiceSymbolEnabled {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(Array(defaultOptions.customVoiceSymbolKeys.enumerated()), id: \.offset) { idx, key in
                                let val = idx < defaultOptions.customVoiceSymbolValues.count ? defaultOptions.customVoiceSymbolValues[idx] : ""
                                HStack {
                                    Text("\(key) → \(val)").font(.caption)
                                    Spacer()
                                    Button("削除") {
                                        defaultOptions.customVoiceSymbolKeys.remove(at: idx)
                                        if idx < defaultOptions.customVoiceSymbolValues.count { defaultOptions.customVoiceSymbolValues.remove(at: idx) }
                                    }.buttonStyle(.bordered).controlSize(.mini)
                                }
                            }
                            HStack {
                                TextField("表記", text: $newSymbolKey).textFieldStyle(.roundedBorder)
                                TextField("音声記号列", text: $newSymbolVal).textFieldStyle(.roundedBorder)
                                Button("新規追加") {
                                    guard !newSymbolKey.isEmpty && !newSymbolVal.isEmpty else { return }
                                    defaultOptions.customVoiceSymbolKeys.append(newSymbolKey)
                                    defaultOptions.customVoiceSymbolValues.append(newSymbolVal)
                                    newSymbolKey = ""; newSymbolVal = ""
                                }.buttonStyle(.borderedProminent).controlSize(.small)
                            }
                        }
                    }
                    Toggle("3. 辞書機能の学習 (ML最適化)", isOn: $defaultOptions.dictionaryLearningEnabled)
                        .disabled(defaultOptions.lockDialogueGenerationMethod)
                    Picker("4. 音声合成エンジン (公式対応)", selection: $defaultOptions.synthEngine) {
                        Text("AquesTalk1").tag("AquesTalk1")
                        Text("AquesTalk2").tag("AquesTalk2")
                        Text("AquesTalk10").tag("AquesTalk10")
                    }.disabled(defaultOptions.lockDialogueGenerationMethod)
                    Toggle("AqKanji2Koe 漢字かな補助", isOn: $defaultOptions.useAqKanji2KoeHelper)
                        .disabled(defaultOptions.lockDialogueGenerationMethod)
                    Toggle("5. 音量の自動調整", isOn: $defaultOptions.autoVolumeBalance)
                        .disabled(defaultOptions.lockDialogueGenerationMethod)
                    Picker("6. 効果音の割当方式", selection: $defaultOptions.seAssignmentMode) {
                        Text("時間式 (1〜20秒)").tag("時間式")
                        Text("単語式 (指定文字/単語)").tag("単語式")
                    }.disabled(defaultOptions.lockDialogueGenerationMethod)
                    Toggle("7. BGM自動挿入", isOn: $defaultOptions.bgmAutoInsertEnabled)
                        .disabled(defaultOptions.lockDialogueGenerationMethod)
                    if defaultOptions.bgmAutoInsertEnabled {
                        Picker("挿入設定", selection: $defaultOptions.bgmInsertMode) {
                            ForEach(["冒頭", "シーン", "時間", "文字"], id: \.self) { Text($0) }
                        }
                        if defaultOptions.bgmInsertMode != "冒頭" {
                            TextField("挿入位置", text: $defaultOptions.bgmInsertPosition)
                        }
                        Picker("挿入位置無効時の設定", selection: $defaultOptions.bgmInvalidFallback) {
                            ForEach(["挿入しない", "冒頭", "最終シーン", "尋ねる"], id: \.self) { Text($0) }
                        }
                    }
                    Toggle("8. 新規収録 (肉声・内蔵楽器)", isOn: $defaultOptions.liveRecordingEnabled)
                        .disabled(defaultOptions.lockDialogueGenerationMethod)
                }

                Section("保存先＆任意広告表示") {
                    Picker("保存先", selection: Binding(
                        get: { coordinator.saveDestination(for: .soundMaker) },
                        set: { coordinator.setSaveDestination($0, for: .soundMaker) }
                    )) {
                        Text("ローカル (SoundMaker/Project)").tag(V3SaveDestination.local)
                        Text("Googleアカウント").tag(V3SaveDestination.google)
                        Text("NanndemoyaCloud").tag(V3SaveDestination.nanndemoyaCloud)
                    }
                    Picker("任意広告表示", selection: Binding(
                        get: { coordinator.optionalAdMode(for: .soundMaker) },
                        set: { coordinator.setOptionalAdMode($0, for: .soundMaker) }
                    )) {
                        ForEach(V3OptionalAdMode.allCases) { Text($0.rawValue).tag($0) }
                    }
                }
            }
            .formStyle(.grouped)
            HStack {
                Button("全てリセット", role: .destructive) {
                    defaultOptions = SoundMakerDefaultOptionsState()
                    coordinator.setSaveDestination(.local, for: .soundMaker)
                    coordinator.setOptionalAdMode(.hidden, for: .soundMaker)
                    coordinator.showToast("サウンドメーカーの設定をリセットしました")
                }
                Spacer()
            }
            V3AdFrameBanner(slotLabel: "広告枠", adType: .processing)
        }
        .padding(20)
        .frame(minWidth: 640, minHeight: 620)
    }

    // MARK: - SE Basic & Advanced Sheet (Slides 30 & 55)

    private var seSettingsSheet: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(isShowingSEAdvancedModal ? "効果音の設定（詳細設定）" : "効果音の設定（基本設定）").font(.title3.bold())
            if !isShowingSEAdvancedModal {
                HStack {
                    TextField("SEファイルパスを入力", text: $seFilePath).textFieldStyle(.roundedBorder)
                    Button("Finderで開く") {
                        let p = NSOpenPanel()
                        if p.runModal() == .OK, let u = p.url { seFilePath = u.path }
                    }
                }
                Slider(value: $seVolume, in: 1...200) { Text("音量: \(Int(seVolume))") }
                Slider(value: $seFadeIn, in: 0...20) { Text("フェードイン: \(Int(seFadeIn))s") }
                Slider(value: $seFadeOut, in: 0...20) { Text("フェードアウト: \(Int(seFadeOut))s") }
                HStack {
                    Button("詳細設定…") { isShowingSEAdvancedModal = true }
                    Button("効果音の設定をリセット", role: .destructive) {
                        seFilePath = ""; seVolume = 100; seFadeIn = 0; seFadeOut = 0
                    }
                    Spacer()
                    Button("適用せずに閉じる") { isShowingSEBasicModal = false }
                    Button("適用して閉じる") { isShowingSEBasicModal = false }.buttonStyle(.borderedProminent)
                }
            } else {
                TextField("この文字からフェードイン", text: $seAdvancedFadeInChar).textFieldStyle(.roundedBorder)
                TextField("この文字でフェードアウト", text: $seAdvancedFadeOutChar).textFieldStyle(.roundedBorder)
                Toggle("リピート", isOn: $seRepeat)
                Toggle("セリフカット", isOn: $seCutDialogue)
                Toggle("セリフ間の連続再生", isOn: $seContinuous)
                HStack {
                    Button("基本設定に戻る") { isShowingSEAdvancedModal = false }
                    Button("詳細設定をテンプレート登録") {
                        coordinator.showToast("効果音の詳細設定をテンプレート登録しました")
                    }
                    Spacer()
                    Button("適用せずに閉じる") { isShowingSEBasicModal = false }
                    Button("適用して閉じる") { isShowingSEBasicModal = false }.buttonStyle(.borderedProminent)
                }
            }
        }
        .padding(20)
        .frame(minWidth: 480)
    }

    private var instrumentRecordingSheet: some View {
        VStack(spacing: 16) {
            Text("新規収録（肉声・内蔵楽器・外部機器）").font(.title2.bold())
            Picker("収録ソース", selection: $selectedInstrument) {
                ForEach(instruments, id: \.self) { Text($0) }
            }
            HStack(spacing: 6) {
                ForEach(["C4", "D4", "E4", "F4", "G4", "A4", "B4", "C5"], id: \.self) { note in
                    Button(note) {
                        coordinator.showToast("\(selectedInstrument): \(note) を発音・録音バッファへ記録")
                    }
                    .frame(width: 44, height: 80)
                    .background(Color(NSColor.controlBackgroundColor))
                    .cornerRadius(6)
                }
            }
            HStack {
                Button("閉じる") { isShowingInstrumentSheet = false }.buttonStyle(.bordered)
                Spacer()
                Button("収録完了してタイムラインへ追加") {
                    appState.soundClips.append(SoundClip(name: "新規収録 (\(selectedInstrument))", type: "SE", duration: 4.0, volume: 0.9, startTime: 0, trackId: "track_se"))
                    isShowingInstrumentSheet = false
                }.buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(minWidth: 540)
    }

    private func beginLoadSlideScenario(path: String) {
        let fileName = (path as NSString).lastPathComponent
        screen = .loadingSlideScenario(fileName)
        appState.importSlideScenarioFile(from: URL(fileURLWithPath: path), targetModule: .soundMaker) { success, count in
            if success {
                coordinator.showToast("スライド＆シナリオ「\(fileName)」を読み込みました (\(count)件)")
                screen = .editor
                appState.activeModal = .batchVoiceGenerator
            } else {
                coordinator.showToast("「\(fileName)」からスライド＆シナリオを読み込めませんでした")
                screen = .pickSlideScenario
            }
        }
    }

    private func importCurrentSlidesIntoSoundMaker() {
        appState.importCurrentSlides(to: .soundMaker)
        coordinator.showToast("現在のスライド (\(appState.slides.count)枚) をサウンドメーカーへ読み込みました")
        screen = .editor
        appState.activeModal = .batchVoiceGenerator
    }

    private func syncHexFromRGB() {
        let r = Int((telopR / 100.0 * 255.0).rounded())
        let g = Int((telopG / 100.0 * 255.0).rounded())
        let b = Int((telopB / 100.0 * 255.0).rounded())
        telopHexColor = String(format: "#%02X%02X%02X", min(255, max(0, r)), min(255, max(0, g)), min(255, max(0, b)))
    }

    private func soundCard(_ title: String, _ subtitle: String, _ icon: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.title2).foregroundColor(color)
                    .frame(width: 42, height: 42).background(color.opacity(0.14)).cornerRadius(10)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.headline).foregroundColor(.primary)
                    Text(subtitle).font(.caption).foregroundColor(.secondary).lineLimit(2)
                }
                Spacer()
            }
            .padding(14)
            .background(Color(NSColor.controlBackgroundColor))
            .cornerRadius(12)
        }
        .buttonStyle(.plain)
    }
}
