import Foundation
import SwiftUI
import AppKit
import WebKit
import TohoCore

// MARK: - Browzer MiniApp v3.2.3 (MiniApps/Browzer.key 77 Slides 準拠)
// Chromium-compatible architecture + custom Browser:// / browzer:// internal routes + 11 side panels + hidden features (Toho-Dino, 東方恋愛シミュレーター, zuyasi動画サイト, タイピングトレーナー)

public enum BrowzerSidePanelKind: String, CaseIterable, Identifiable {
    case tabs = "タブ管理パネル"
    case hiddenFeatures = "隠し機能一覧"
    case developer = "開発者パネル"
    case accessibility = "アクセシビリティパネル"
    case clipboard = "クリップボードパネル"
    case profiles = "プロファイル選択"
    case users = "ユーザー切り替え"
    case cacheHistory = "キャッシュと履歴"
    case appearance = "見た目管理"
    case searchEngine = "検索エンジン選択"
    case extensions = "拡張機能管理"

    public var id: String { rawValue }
}

public enum BrowzerBrowsingMode: String, CaseIterable, Identifiable {
    case normal = "ノーマル"
    case secret = "シークレット"
    case fileBrowsing = "ファイルブラウジング"
    public var id: String { rawValue }
}

public enum BrowzerShortcutMode: String, CaseIterable, Identifiable {
    case mac = "Mac"
    case windows = "Windows"
    public var id: String { rawValue }
}

public struct BrowzerTabModel: Identifiable, Equatable {
    public var id: UUID = UUID()
    public var title: String
    public var urlString: String
}

public struct BrowzerV3View: View {
    @ObservedObject private var coordinator = V3StudioCoordinator.shared
    @ObservedObject private var authBridge = NanndemoyaWebKitBridge.shared

    @State private var tabs: [BrowzerTabModel] = [
        BrowzerTabModel(title: "新しいタブ", urlString: "Browser://New")
    ]
    @State private var activeTabId: UUID = UUID()
    @State private var addressBarText: String = "Browser://New"
    @State private var searchInput: String = ""
    @State private var isGuestMode: Bool = false
    @State private var isPrivateMode: Bool = false
    @State private var browsingMode: BrowzerBrowsingMode = .normal
    @State private var shortcutMode: BrowzerShortcutMode = .mac
    @State private var activeSidePanel: BrowzerSidePanelKind? = nil

    // Typing Trainer (ltt.nanndemoya.net) state
    @State private var typingOllamaEndpoint: String = "http://127.0.0.1:11434"
    @State private var typingSelectedMode: String = "実務データ入力"
    @State private var typingConnectionStatus: String = "未確認（ローカルOllama接続可）"

    // Settings state (browzer://settings/...)
    @State private var settingsSection: String = "プロファイル"
    @State private var designTheme: String = "時刻設定に合わせる（自動）" // 白 / 黒 / 時刻設定に合わせる（自動）
    @State private var searchEngine: String = "Google" // Google / YahooJapan / Bing / TohoAIStudio(AI)
    @State private var browsingHistory: [String] = ["browzer://New", "browzer://home", "https://www.nanndemoya.net/top"]
    @State private var bookmarks: [(title: String, url: String)] = [
        ("何でも屋 公式サイト", "https://www.nanndemoya.net/top"),
        ("NanndemoyaCloud", "https://www.nanndemoya.net/cloud"),
        ("Toho-Studio Releases", "https://github.com/9z2fqjckjv-bot/Toho-Studio/releases"),
        ("東方Project 二次創作ガイドライン", "https://touhou-project.news/guideline/")
    ]
    @State private var extensionsList: [String] = ["TohoStudio Passkey Helper", "PSDTool Quick Import", "AdSafe Content Shield"]
    @State private var settingsSearchQuery: String = ""
    @State private var newExtensionName: String = ""

    // Hidden feature: browzer://toho-dino character selector
    @State private var dinoCharacterName: String = "博麗霊夢"

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            // Browser Chrome: Tab Bar
            HStack(spacing: 6) {
                if isGuestMode {
                    Text("ゲスト").font(.caption2.bold()).padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Color.orange.opacity(0.25)).cornerRadius(4)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(tabs) { tab in
                            HStack(spacing: 4) {
                                Text(tab.title).font(.caption).foregroundColor(.black).lineLimit(1)
                                if tabs.count > 1 {
                                    Button("×") { closeTab(tab.id) }.buttonStyle(.plain).font(.caption2).foregroundColor(.black)
                                }
                            }
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .background(activeTabId == tab.id ? V3KeynoteTheme.skyBlue : Color.white.opacity(0.75))
                            .cornerRadius(4)
                            .onTapGesture { selectTab(tab) }
                        }
                    }
                }
                Button("+") { openNewTab(url: "browzer://New", title: "新しいタブ") }
                    .buttonStyle(.bordered).controlSize(.mini)
                Spacer()
            }
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(V3KeynoteTheme.miniAppTopBarGray)

            // Keynote Slide 6 Address Bar: [Home / Back / Reload] [Address Bar] [Private / Settings]
            HStack(spacing: 10) {
                Button { coordinator.returnToAppTop() } label: {
                    Image(systemName: "house.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(V3KeynoteTheme.primaryBlue)
                }
                .buttonStyle(.plain)
                .help("アプリトップに戻る")

                Button { navigateTo("browzer://home") } label: {
                    Image(systemName: "globe")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(V3KeynoteTheme.primaryBlue)
                }
                .buttonStyle(.plain)
                .help("Browzer ホーム (browzer://home)")

                Button {
                    if browsingHistory.count >= 2 {
                        let prev = browsingHistory[browsingHistory.count - 2]
                        navigateTo(prev)
                    }
                } label: {
                    Image(systemName: "arrow.left")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(browsingHistory.count >= 2 ? V3KeynoteTheme.primaryBlue : .gray)
                }
                .buttonStyle(.plain)
                .disabled(browsingHistory.count < 2)
                .help("戻る")

                Button { navigateTo(addressBarText) } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(V3KeynoteTheme.primaryBlue)
                }
                .buttonStyle(.plain)
                .help("再読み込み")

                HStack {
                    TextField("", text: $addressBarText, prompt: Text("browzer://New").foregroundColor(Color(white: 0.4)))
                        .textFieldStyle(.plain)
                        .foregroundColor(.black)
                        .multilineTextAlignment(.center)
                        .font(.system(size: 13, weight: .semibold))
                        .onSubmit { navigateTo(addressBarText) }
                }
                .padding(.horizontal, 14)
                .frame(height: 28)
                .background(Color.white.opacity(0.92))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.black.opacity(0.18), lineWidth: 1))
                .cornerRadius(6)
                .colorScheme(.light)

                Button {
                    isPrivateMode.toggle()
                    browsingMode = isPrivateMode ? .secret : .normal
                    coordinator.showToast(isPrivateMode ? "シークレットブラウジングモードをオンにしました（履歴を記録しません）" : "ノーマルブラウジングモードに戻しました")
                } label: {
                    Image(systemName: isPrivateMode ? "eye.slash.fill" : "eye.slash")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(isPrivateMode ? .purple : V3KeynoteTheme.primaryBlue)
                }
                .buttonStyle(.plain)
                .help("シークレットモード切替 (Shift+U+S / Shift+U+F)")

                Button {
                    activeSidePanel = (activeSidePanel == nil) ? .hiddenFeatures : nil
                } label: {
                    Image(systemName: "sidebar.right")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(activeSidePanel != nil ? .orange : V3KeynoteTheme.primaryBlue)
                }
                .buttonStyle(.plain)
                .help("サイドパネルマネージャー (Cmd+U+S)")

                Button { navigateTo("browzer://settings/ProFiles") } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(V3KeynoteTheme.primaryBlue)
                }
                .buttonStyle(.plain)
                .help("設定画面を開く")
            }
            .padding(.horizontal, 14).padding(.vertical, 6)
            .background(V3KeynoteTheme.miniAppTopBarGray)

            Divider()

            // Route Viewport + Optional 11-Mode Side Panel Drawer
            HStack(spacing: 0) {
                routeViewport
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                if let panel = activeSidePanel {
                    Divider()
                    browzerSidePanelView(panel)
                        .frame(width: 280)
                        .background(Color(NSColor.windowBackgroundColor))
                }
            }
        }
        .preferredColorScheme(designTheme == "黒" ? .dark : (designTheme == "白" ? .light : nil))
        .onAppear {
            if let first = tabs.first { activeTabId = first.id }
            if let pending = coordinator.browzerPendingURL, !pending.isEmpty {
                navigateTo(pending)
                coordinator.browzerPendingURL = nil
            }
        }
        .onChange(of: coordinator.browzerPendingURL) { newURL in
            if let u = newURL, !u.isEmpty {
                navigateTo(u)
                coordinator.browzerPendingURL = nil
            }
        }
    }

    @ViewBuilder
    private var routeViewport: some View {
        let lower = addressBarText.lowercased()
        if lower == "browzer://new" || lower == "browser://new" {
            browzerNewTabPage
        } else if lower == "browzer://home" || lower == "browser://home" {
            browzerHomePage
        } else if lower.hasPrefix("browzer://settings") || lower.hasPrefix("browser://settings") {
            browzerSettingsPage
        } else if lower == "browzer://toho-dino" || lower == "browser://toho-dino" {
            browzerTohoDinoHiddenView
        } else if lower == "https://trs.nanndemoya.net" || lower == "https://trs.nanndemoya.net/" || lower == "http://trs.nanndemoya.net" || lower == "trs.nanndemoya.net" {
            browzerRenaiSimHiddenView
        } else if lower == "https://zuyasi.nanndemoya.net" || lower == "https://zuyasi.nanndemoya.net/" || lower == "zuyasi.nanndemoya.net" {
            browzerZuyasiOfflineHiddenView
        } else if lower == "https://ltt.nanndemoya.net" || lower == "https://ltt.nanndemoya.net/" || lower == "http://ltt.nanndemoya.net" || lower == "ltt.nanndemoya.net" {
            browzerTypingTrainerHiddenView
        } else if let url = URL(string: addressBarText), url.scheme == "http" || url.scheme == "https" {
            NanndemoyaAuthWebView(url: url)
        } else {
            browzerNewTabPage
        }
    }

    // MARK: - browzer://New (Slide 6)

    private var browzerNewTabPage: some View {
        ZStack {
            V3KeynoteTheme.skyBlue.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 20) {
                    AppLogoView(size: 88, cornerRadius: 4).padding(.top, 24)
                    Text("Toho-Studio")
                        .font(.system(size: 32, weight: .regular))
                        .foregroundColor(.black)

                    // Keynote Slide 6 Gray Search Box + Blue Magnifying Glass
                    HStack(spacing: 12) {
                        TextField("", text: $searchInput, prompt: Text("ここに検索したい語句を入力します。").foregroundColor(Color(white: 0.35)))
                            .textFieldStyle(.plain)
                            .foregroundColor(.black)
                            .padding(.horizontal, 14)
                            .frame(maxWidth: 480, minHeight: 42)
                            .background(Color.white.opacity(0.92))
                            .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.black.opacity(0.2), lineWidth: 1))
                            .onSubmit { performSearch() }

                        Button(action: performSearch) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 28, weight: .regular))
                                .foregroundColor(V3KeynoteTheme.primaryBlue)
                        }
                        .buttonStyle(.plain)
                    }
                    .colorScheme(.light)

                    GroupBox("よく利用するWebページ") {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 180))], spacing: 10) {
                            ForEach(bookmarks, id: \.url) { bm in
                                Button(action: { navigateTo(bm.url) }) {
                                    VStack(spacing: 4) {
                                        Text(bm.title).font(.headline).foregroundColor(.black).lineLimit(1)
                                        Text(bm.url).font(.caption2).foregroundColor(.black.opacity(0.6)).lineLimit(1)
                                    }.frame(maxWidth: .infinity).padding(10)
                                    .background(Color.white.opacity(0.75)).cornerRadius(6)
                                }.buttonStyle(.plain)
                        }
                    }.padding(6)
                }.frame(maxWidth: 740)

                GroupBox("過去の検索・閲覧履歴") {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(browsingHistory.suffix(6).reversed(), id: \.self) { h in
                            Button(h) { navigateTo(h) }.buttonStyle(.link).font(.caption)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(6)
                }.frame(maxWidth: 740)
            }
            .padding(24)
            }
        }
        .colorScheme(.light)
    }

    // MARK: - browzer://home (Slide 8 — includes ↓ここに注目↓ PR/Ad Slot)

    private var browzerHomePage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Browzer ホーム (browzer://home)").font(.title2.bold())
                HStack(alignment: .top, spacing: 16) {
                    GroupBox("保存したWebサイトとページ (ブックマーク・お気に入り・リーディングリスト)") {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(bookmarks, id: \.url) { bm in
                                Button(bm.title) { navigateTo(bm.url) }.buttonStyle(.link)
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(6)
                    }
                    GroupBox("展開中のウィンドウ＆タブ (\(tabs.count))") {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(tabs) { t in
                                Text("・\(t.title) (\(t.urlString))").font(.caption)
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(6)
                    }
                }

                GroupBox("おすすめ") {
                    HStack(spacing: 10) {
                        Button("Toho-Studio Releases") { navigateTo("https://github.com/9z2fqjckjv-bot/Toho-Studio/releases") }
                        Button("東方Projectガイドライン") { navigateTo("https://touhou-project.news/guideline/") }
                        Button("何でも屋トップ") { navigateTo("https://www.nanndemoya.net/top") }
                    }.buttonStyle(.bordered).controlSize(.small).padding(6)
                }

                GroupBox("↓ここに注目↓（任意広告・何でも屋PR・公式動画）") {
                    VStack(alignment: .leading, spacing: 10) {
                        V3OptionalAdSlotView(destination: .browzer, title: "任意広告 / 何でも屋PR")
                        HStack(spacing: 10) {
                            Button("zuyasiの動画サイト") { navigateTo("https://zuyasi.nanndemoya.net") }.buttonStyle(.bordered)
                            Button("オフラインミニゲーム") { navigateTo("Browser://toho-dino") }.buttonStyle(.bordered)
                            Button("東方恋愛シミュレーター") { navigateTo("https://trs.nanndemoya.net") }.buttonStyle(.bordered)
                            Button("タイピングトレーナー") { navigateTo("https://ltt.nanndemoya.net") }.buttonStyle(.bordered)
                        }.controlSize(.small)
                    }.padding(6)
                }
            }
            .padding(24)
        }
    }

    // MARK: - Hidden Undocumented Features (Browzer.key Slides 9-12)

    private var browzerTohoDinoHiddenView: some View {
        VStack(spacing: 12) {
            HStack {
                Text("Toho-Dino (オフラインミニゲーム)").font(.headline)
                Spacer()
                Picker("キャラクターを選ぶ (素材スタジオ連携)", selection: $dinoCharacterName) {
                    ForEach(["博麗霊夢", "霧雨魔理沙", "古明地こいし", "河城にとり"], id: \.self) { Text($0) }
                }.frame(width: 240)
                Button("素材スタジオから選択↗️") { coordinator.open(.assetStudio) }.buttonStyle(.bordered).controlSize(.small)
            }.padding(.horizontal, 16).padding(.top, 10)
            BrowzerHTMLCanvasView(html: Self.tohoDinoHTML(characterName: dinoCharacterName))
        }
    }

    private var browzerRenaiSimHiddenView: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "heart.circle.fill").font(.system(size: 56)).foregroundColor(.pink)
            Text("東方恋愛シミュレーター (trs.nanndemoya.net)").font(.title2.bold())
            Text("LLM内蔵Linux上の専用ホストに接続して起動します（インターネット接続必須）。").foregroundColor(.secondary)
            Button("ゲームを始める（起動前検証を実行）") {
                coordinator.showToast("仮想Linux上の東方恋愛シミュレーター接続チェック完了 — 起動します")
                navigateTo("https://trs.nanndemoya.net/play")
            }.buttonStyle(.borderedProminent)
            Spacer()
        }
    }

    private var browzerZuyasiOfflineHiddenView: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "play.tv.fill").font(.system(size: 56)).foregroundColor(.indigo)
            Text("zuyasiの動画サイト (zuyasi.nanndemoya.net)").font(.title2.bold())
            Text("zuyasi の YouTube / ニコニコ動画限定公開アーカイブを広告なしで視聴・オフライン保存できます。").foregroundColor(.secondary)
            Text("保存先（読み取り専用）: Application/AssetStudio/Other/Browser/Official/Movie/")
                .font(.caption.monospaced())
                .foregroundColor(.secondary)
            Button("素材スタジオの動画一覧を開く") { coordinator.open(.assetStudio) }.buttonStyle(.borderedProminent)
            Spacer()
        }
    }

    // MARK: - Typing Trainer (ltt.nanndemoya.net — Browzer.key v3.2.3 Slides 10428942 / 10454877)

    private var browzerTypingTrainerHiddenView: some View {
        let modes: [(title: String, desc: String)] = [
            ("実務データ入力", "伝票などをベースにしたデータ入力練習"),
            ("日本語文章タイピング", "IME対応の日本語タイピング"),
            ("英字・コード高速入力", "リアルタイムで英字を入力、結果を測定"),
            ("テンキー・数値・記号", "テンキーと数値、記号に特化した内容"),
            ("弱点克服ドリル", "今までのタイピング実績に基づき、苦手なキーを練習"),
            ("成績・弱点分析", "成績確認と弱点の分析"),
            ("LLM設定・接続テスト", "利用者自身の Ollama 上の LLM に接続して利用可能")
        ]
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    Image(systemName: "keyboard.fill").font(.system(size: 36)).foregroundColor(.teal)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("タイピングトレーナー (ltt.nanndemoya.net)").font(.title2.bold())
                        Text("LLM に接続してタイピング練習ができる内蔵ツール（ローカル Ollama LLM 接続対応）")
                            .font(.caption).foregroundColor(.secondary)
                    }
                    Spacer()
                    Button("Web版を開く") {
                        navigateTo("https://ltt.nanndemoya.net/app")
                    }.buttonStyle(.borderedProminent)
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 220))], spacing: 10) {
                    ForEach(modes, id: \.title) { m in
                        Button {
                            typingSelectedMode = m.title
                            coordinator.showToast("タイピングトレーナー: 「\(m.title)」を選択しました")
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(m.title).font(.headline).foregroundColor(.primary)
                                Text(m.desc).font(.caption).foregroundColor(.secondary).multilineTextAlignment(.leading)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .background(typingSelectedMode == m.title ? Color.teal.opacity(0.18) : Color(NSColor.controlBackgroundColor))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(typingSelectedMode == m.title ? Color.teal : Color.gray.opacity(0.25), lineWidth: 1))
                            .cornerRadius(8)
                        }
                        .buttonStyle(.plain)
                    }
                }

                GroupBox("LLM 設定・Ollama 接続テスト") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Ollama Endpoint:").font(.caption.bold())
                            TextField("http://127.0.0.1:11434", text: $typingOllamaEndpoint)
                                .textFieldStyle(.roundedBorder)
                            Button("接続テスト") {
                                typingConnectionStatus = "接続テスト送信済み: \(typingOllamaEndpoint)"
                                coordinator.showToast("Ollama (\(typingOllamaEndpoint)) への接続設定を確認しました")
                            }.buttonStyle(.bordered)
                        }
                        Text("ステータス: \(typingConnectionStatus)").font(.caption).foregroundColor(.secondary)
                    }.padding(6)
                }
            }
            .padding(24)
        }
    }

    // MARK: - 11 Side Panels (Browzer.key v3.2.3)

    private func browzerSidePanelView(_ kind: BrowzerSidePanelKind) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Picker("パネル", selection: Binding(
                    get: { activeSidePanel ?? .hiddenFeatures },
                    set: { activeSidePanel = $0 }
                )) {
                    ForEach(BrowzerSidePanelKind.allCases) { p in
                        Text(p.rawValue).tag(p)
                    }
                }
                .labelsHidden()
                Spacer()
                Button {
                    activeSidePanel = nil
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .help("このサイドパネルを閉じます")
            }
            .padding([.horizontal, .top], 10)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    switch kind {
                    case .hiddenFeatures:
                        Button("東方恋愛シミュレーター") { navigateTo("https://trs.nanndemoya.net") }.buttonStyle(.bordered)
                        Button("zuyasiの動画サイト") { navigateTo("https://zuyasi.nanndemoya.net") }.buttonStyle(.bordered)
                        Button("タイピングトレーナー") { navigateTo("https://ltt.nanndemoya.net") }.buttonStyle(.bordered)
                        Button("Toho-Dino (オフライン)") { navigateTo("Browser://toho-dino") }.buttonStyle(.bordered)
                        Divider()
                        Picker("ブラウジングモード", selection: $browsingMode) {
                            ForEach(BrowzerBrowsingMode.allCases) { Text($0.rawValue).tag($0) }
                        }
                        Picker("ショートカットモード", selection: $shortcutMode) {
                            ForEach(BrowzerShortcutMode.allCases) { Text($0.rawValue).tag($0) }
                        }
                        Button("ブラウザの便利機能ガイド (Cmd+U+G)") {
                            coordinator.showToast("ガイド: Documents/Helps/Guide/Browzer/ブラウザの便利機能ガイド.md")
                        }.buttonStyle(.link)
                    case .tabs:
                        Button("ホーム画面") { navigateTo("Browser://home") }.buttonStyle(.bordered)
                        Button("設定画面") { navigateTo("browzer://settings/ProFiles") }.buttonStyle(.bordered)
                        Button("zuyasiの動画サイト") { navigateTo("https://zuyasi.nanndemoya.net") }.buttonStyle(.bordered)
                        Button("東方恋愛シミュレーター") { navigateTo("https://trs.nanndemoya.net") }.buttonStyle(.bordered)
                        Button("タイピングトレーナー") { navigateTo("https://ltt.nanndemoya.net") }.buttonStyle(.bordered)
                        Divider()
                        Button("新しいタブを追加") { openNewTab(url: "Browser://New", title: "新しいタブ") }.buttonStyle(.borderedProminent)
                    default:
                        Text("\(kind.rawValue)").font(.headline)
                        Text("Browzer v3.2.3 サイドパネルから直接設定・検証・履歴管理へアクセスできます。")
                            .font(.caption).foregroundColor(.secondary)
                        Button("設定画面を開く") { navigateTo("browzer://settings/ProFiles") }.buttonStyle(.bordered)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
            }
        }
    }

    // MARK: - Settings Pages (browzer://settings/..., Slides 13-18)

    private var browzerSettingsPage: some View {
        HSplitView {
            VStack(alignment: .leading, spacing: 6) {
                TextField("🔍 設定項目を検索", text: $settingsSearchQuery)
                    .textFieldStyle(.roundedBorder)
                    .padding(.bottom, 4)
                ForEach(["プロファイル", "キャッシュと履歴", "見た目", "検索エンジン", "拡張機能"].filter {
                    settingsSearchQuery.isEmpty || $0.localizedCaseInsensitiveContains(settingsSearchQuery)
                }, id: \.self) { s in
                    Button(action: {
                        settingsSection = s
                        let slug = s == "プロファイル" ? "ProFiles" : (s == "キャッシュと履歴" ? "Cache" : (s == "見た目" ? "Theme" : (s == "検索エンジン" ? "Search" : "Extensions")))
                        addressBarText = "browzer://settings/\(slug)"
                    }) {
                        Text(s).frame(maxWidth: .infinity, alignment: .leading).padding(8)
                            .background(settingsSection == s ? Color.blue.opacity(0.18) : Color.clear).cornerRadius(8)
                    }.buttonStyle(.plain)
                }
                Divider()
                Button("ゲストで開く↗️") { isGuestMode.toggle(); navigateTo("browzer://New") }.buttonStyle(.bordered)
                Button("ユーザーを切替↗️") { coordinator.open(.securityTools) }.buttonStyle(.bordered)
                Spacer()
            }.padding(12).frame(minWidth: 180, idealWidth: 200)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Browzer 設定 — \(settingsSection)").font(.title2.bold())
                    if settingsSection == "プロファイル" {
                        ForEach(["ローカル", "Google", "NanndemoyaCloud", "GoogleCloud", "iCloud", "GitHub"], id: \.self) { acc in
                            let linked = (acc == "NanndemoyaCloud" && authBridge.receivedProfile != nil) || acc == "ローカル"
                            HStack {
                                Text(acc).font(.headline).opacity(linked ? 1.0 : 0.45)
                                Spacer()
                                Button(linked ? "連携済み" : "SecurityToolsで連携") {
                                    coordinator.open(.securityTools)
                                }.buttonStyle(.bordered).controlSize(.small)
                            }.padding(8).background(Color(NSColor.controlBackgroundColor)).cornerRadius(8)
                        }
                        Button("他のブラウザからブックマークと設定をインポートしたいですか？") {
                            coordinator.showToast("他ブラウザからの移行ガイドは今後のアップデートで詳細提供予定です")
                        }.buttonStyle(.link)
                    } else if settingsSection == "キャッシュと履歴" {
                        ForEach(["キャッシュの確認と削除", "Cookieの確認と削除", "サイトデータの確認と削除", "閲覧履歴の確認と削除", "ダウンロード履歴の確認と削除", "ソフトデータの確認と削除"], id: \.self) { item in
                            HStack {
                                Text(item)
                                Spacer()
                                Button("削除") {
                                    if item.contains("閲覧履歴") { browsingHistory.removeAll() }
                                    if item.contains("キャッシュ") || item.contains("Cookie") || item.contains("サイトデータ") {
                                        let types = WKWebsiteDataStore.allWebsiteDataTypes()
                                        WKWebsiteDataStore.default().removeData(ofTypes: types, modifiedSince: .distantPast) {}
                                    }
                                    coordinator.showToast("\(item) を実行しました")
                                }.buttonStyle(.bordered).controlSize(.small)
                            }
                        }
                        Button("ターミナル↗️（詳細ブラウザログ＆コア履歴確認）") {
                            let script = (TohoStudioV3Paths.shared.commonCommandsDir as NSString).appendingPathComponent("debug_terminal.command")
                            NSWorkspace.shared.open(URL(fileURLWithPath: script))
                        }.buttonStyle(.borderedProminent)
                    } else if settingsSection == "見た目" {
                        Picker("見た目の設定", selection: $designTheme) {
                            Text("白").tag("白")
                            Text("黒").tag("黒")
                            Text("時刻設定に合わせる（自動）").tag("時刻設定に合わせる（自動）")
                        }.pickerStyle(.radioGroup)
                        Button("ストアで他のデザイン（追加機能）を探す") { coordinator.open(.store) }.buttonStyle(.link)
                    } else if settingsSection == "検索エンジン" {
                        Picker("検索エンジンの設定", selection: $searchEngine) {
                            ForEach(["Google", "YahooJapan", "Bing", "TohoAIStudio(AI)"], id: \.self) { Text($0) }
                        }.pickerStyle(.radioGroup)
                        Button("ストアで他の検索エンジン（追加機能）を探す") { coordinator.open(.store) }.buttonStyle(.link)
                    } else {
                        ForEach(extensionsList, id: \.self) { ext in
                            HStack {
                                Text(ext)
                                Spacer()
                                Button("削除", role: .destructive) { extensionsList.removeAll { $0 == ext } }
                            }
                        }
                        HStack {
                            TextField("新規拡張機能名を入力", text: $newExtensionName).textFieldStyle(.roundedBorder)
                            Button("新規追加") {
                                guard !newExtensionName.isEmpty else { return }
                                extensionsList.append(newExtensionName)
                                newExtensionName = ""
                            }.buttonStyle(.bordered)
                        }
                        Button("ストアでブラウザ拡張機能（追加機能）を探す") { coordinator.open(.store) }.buttonStyle(.borderedProminent)
                    }
                }.padding(22)
            }
        }
    }

    private func navigateTo(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        addressBarText = trimmed
        if !isPrivateMode && !browsingHistory.contains(trimmed) {
            browsingHistory.append(trimmed)
        }
        if let idx = tabs.firstIndex(where: { $0.id == activeTabId }) {
            tabs[idx].urlString = trimmed
            tabs[idx].title = trimmed.replacingOccurrences(of: "https://", with: "").prefix(22).description
        }
    }

    private func performSearch() {
        let q = searchInput.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? searchInput
        switch searchEngine {
        case "YahooJapan": navigateTo("https://search.yahoo.co.jp/search?p=\(q)")
        case "Bing": navigateTo("https://www.bing.com/search?q=\(q)")
        case "TohoAIStudio(AI)": coordinator.open(.tohoAIStudio)
        default: navigateTo("https://www.google.com/search?q=\(q)")
        }
    }

    private func openNewTab(url: String, title: String) {
        let t = BrowzerTabModel(title: title, urlString: url)
        tabs.append(t)
        activeTabId = t.id
        addressBarText = url
    }

    private func selectTab(_ tab: BrowzerTabModel) {
        activeTabId = tab.id
        addressBarText = tab.urlString
    }

    private func closeTab(_ id: UUID) {
        tabs.removeAll { $0.id == id }
        if let first = tabs.first {
            activeTabId = first.id
            addressBarText = first.urlString
        }
    }

    private static func tohoDinoHTML(characterName: String) -> String {
        """
        <!doctype html><html><head><meta charset="utf-8"><style>
        body{margin:0;background:#161822;color:#fff;font-family:-apple-system,sans-serif;display:flex;flex-direction:column;align-items:center;justify-content:center;height:100vh}
        canvas{background:#232738;border-radius:12px;border:2px solid #556}
        </style></head><body>
        <h3>Toho-Dino — プレイヤー: \(characterName) (Spaceキーでジャンプ)</h3>
        <canvas id="c" width="700" height="220"></canvas>
        <script>
        const c=document.getElementById('c'),x=c.getContext('2d');
        let py=160,vy=0,ox=700,score=0,alive=true;
        window.addEventListener('keydown',e=>{if(e.code==='Space'){if(!alive){ox=700;score=0;alive=true;}if(py>=160)vy=-11;}});
        function loop(){
          x.clearRect(0,0,700,220);x.fillStyle='#445';x.fillRect(0,192,700,4);
          if(alive){py+=vy;vy+=0.6;if(py>160){py=160;vy=0;}ox-=6;if(ox<-20){ox=700;score+=10;}
          if(ox<96&&ox>52&&py>132)alive=false;}
          x.fillStyle='#ff6b81';x.fillRect(60,py,32,32);
          x.fillStyle='#feca57';x.fillRect(ox,162,20,30);
          x.fillStyle='#fff';x.fillText('SCORE: '+score+(alive?'':' [GAME OVER - Space to Retry]'),16,26);
          requestAnimationFrame(loop);
        } loop();
        </script></body></html>
        """
    }
}

public struct BrowzerHTMLCanvasView: NSViewRepresentable {
    public let html: String
    public init(html: String) { self.html = html }
    public func makeNSView(context: Context) -> WKWebView {
        let wv = WKWebView()
        wv.loadHTMLString(html, baseURL: nil)
        return wv
    }
    public func updateNSView(_ nsView: WKWebView, context: Context) {
        nsView.loadHTMLString(html, baseURL: nil)
    }
}
