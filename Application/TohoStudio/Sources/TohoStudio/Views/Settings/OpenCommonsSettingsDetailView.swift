import SwiftUI

/// 設定画面専用：クラウド完結・読み取り専用の公開作品オープンデータベース検索ビュー
/// （仕様に基づき、ダウンロード機能およびアップロード機能は一切搭載しない）
public struct OpenCommonsSettingsDetailView: View {
    @ObservedObject private var commons = CommonsDatabaseService.shared
    @State private var queryText: String = ""
    @State private var selectedKind: String = "all"
    @State private var selectedSoftware: String = "all"
    @State private var freeOnly: Bool = false
    @State private var selectedItem: CommonsCatalogItem? = nil

    public init() {}

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header Banner
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "cylinder.split.1x2.fill")
                    .font(.system(size: 24))
                    .foregroundColor(Color(red: 0.12, green: 0.36, blue: 0.62))

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text("公開作品オープンデータベース（クラウド完結・閲覧専用）")
                            .font(.system(size: 16, weight: .bold))
                        Text("DL / UL 非搭載・HMAC端末認証")
                            .font(.system(size: 10, weight: .bold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color(red: 0.12, green: 0.45, blue: 0.30))
                            .foregroundColor(.white)
                            .cornerRadius(4)
                    }
                    Text(commons.cloudSearchStatusMessage)
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)

            // Search & Filter Bar
            HStack(spacing: 10) {
                TextField("ts番号・作品名・タグ・作者名でクラウド検索...", text: $queryText)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { triggerSearch() }

                Picker("種別", selection: $selectedKind) {
                    Text("全種別").tag("all")
                    Text("動画作品").tag("video")
                    Text("効果音 (SE)").tag("se")
                    Text("音楽 (BGM)").tag("bgm")
                    Text("背景・画像").tag("image")
                    Text("立ち絵 (PSD)").tag("character_psd")
                    Text("追加機能").tag("extension")
                    Text("内蔵ソフト").tag("base_app")
                    Text("ミニソフト").tag("mini_app")
                }
                .frame(width: 155)
                .onChange(of: selectedKind) { _ in triggerSearch() }

                Picker("対象ソフト", selection: $selectedSoftware) {
                    Text("全ソフト").tag("all")
                    Text("ムービーメーカー").tag("MovieMaker")
                    Text("サウンドメーカー").tag("SoundMaker")
                    Text("キャラクターメーカー").tag("CharacterMaker")
                    Text("ゲームメーカー").tag("GameMaker")
                    Text("スライド＆シナリオ").tag("SlidesScenarioMaker")
                    Text("ミニソフト").tag("MiniApps")
                }
                .frame(width: 175)
                .onChange(of: selectedSoftware) { _ in triggerSearch() }

                Toggle("無料公開のみ", isOn: $freeOnly)
                    .font(.system(size: 11, weight: .medium))
                    .onChange(of: freeOnly) { _ in triggerSearch() }

                Button(action: triggerSearch) {
                    Label("検索", systemImage: "magnifyingglass")
                        .font(.system(size: 12, weight: .bold))
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 16)

            Divider()

            // Master-Detail Read-Only Cloud Inspector
            HStack(spacing: 0) {
                // Left: Cloud Result List
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(commons.cloudSearchResults) { item in
                            Button(action: {
                                selectedItem = item
                                commons.loadCitationTree(tsID: item.ts_id)
                            }) {
                                HStack(alignment: .top, spacing: 10) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack(spacing: 6) {
                                            Text(item.ts_id)
                                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(Color(red: 0.16, green: 0.22, blue: 0.30))
                                                .foregroundColor(.white)
                                                .cornerRadius(4)
                                            Text(item.kindDisplayLabel)
                                                .font(.system(size: 10, weight: .semibold))
                                                .foregroundColor(Color(red: 0.12, green: 0.36, blue: 0.62))
                                            Spacer()
                                            Text(item.price_jpy == 0 ? "無料公開" : "¥\(item.price_jpy)")
                                                .font(.system(size: 11, weight: .bold))
                                                .foregroundColor(item.price_jpy == 0 ? .green : .orange)
                                        }
                                        Text(item.title)
                                            .font(.system(size: 12, weight: .bold))
                                            .multilineTextAlignment(.leading)
                                        Text("制作: \(item.creator_name) ｜ 対象: \(item.target_software) ｜ 利用実績: \(item.downloads_count)回")
                                            .font(.system(size: 10))
                                            .foregroundColor(.secondary)
                                    }
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 7)
                                        .fill(selectedItem?.ts_id == item.ts_id ? Color(red: 0.85, green: 0.92, blue: 0.99) : Color.white)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7)
                                        .stroke(selectedItem?.ts_id == item.ts_id ? Color.blue : Color.gray.opacity(0.25), lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(12)
                }
                .frame(width: 390)

                Divider()

                // Right: Cloud Metadata, 5-Axis License & Citation Tree Viewer (No DL/UL buttons)
                ScrollView {
                    if let item = selectedItem ?? commons.cloudSearchResults.first {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack {
                                Text(item.ts_id)
                                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color.blue.opacity(0.15))
                                    .cornerRadius(4)
                                Text("v\(item.latest_version)")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                if item.isCodePackage {
                                    Label(
                                        commons.verifyExtensionCodeSignature(item) ? "何でも屋 Ed25519 公式署名済" : "署名未検証",
                                        systemImage: "checkmark.seal.fill"
                                    )
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(.green)
                                }
                                Spacer()
                            }

                            Text(item.title)
                                .font(.system(size: 16, weight: .bold))

                            Text(item.description)
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)

                            if !item.tags.isEmpty {
                                HStack(spacing: 6) {
                                    ForEach(item.tags, id: \.self) { tag in
                                        Text("#\(tag)")
                                            .font(.system(size: 10, weight: .medium))
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 3)
                                            .background(Color.gray.opacity(0.15))
                                            .cornerRadius(4)
                                    }
                                }
                            }

                            GroupBox(label: Label("5軸ライセンス・利用許諾条件（ニコニ・コモンズ互換規格）", systemImage: "doc.badge.gearshape")) {
                                VStack(alignment: .leading, spacing: 6) {
                                    licenseRow("1. 利用許諾範囲", item.license.scopeDisplayLabel)
                                    licenseRow("2. 引用登録（親子登録）", item.license.citationDisplayLabel)
                                    licenseRow("3. クレジット表記", item.license.credit_rule)
                                    licenseRow("4. 個人収益化条件", item.license.monetization_personal.uppercased())
                                    licenseRow("5. 法人営利利用条件", item.license.monetization_corp.uppercased())
                                    if !item.license.custom_rule_text.isEmpty {
                                        Text("独自ルール: \(item.license.custom_rule_text)")
                                            .font(.system(size: 11))
                                            .padding(.top, 4)
                                    }
                                }
                                .padding(6)
                            }

                            GroupBox(label: Label("コンテンツ引用ツリー（親作品・子作品）", systemImage: "point.3.connected.trianglepath.dotted")) {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("引用元の親作品: \(item.parent_ts_ids.isEmpty ? "なし（オリジナル素材/機能）" : item.parent_ts_ids.joined(separator: ", "))")
                                        .font(.system(size: 11, weight: .medium))
                                    Text("この作品を引用した派生子作品数: \(item.children_count) 件")
                                        .font(.system(size: 11))
                                        .foregroundColor(.secondary)

                                    if let tree = commons.activeCitationTree, tree.item.ts_id == item.ts_id {
                                        if !tree.parents.isEmpty {
                                            Divider()
                                            Text("親作品一覧:").font(.system(size: 11, weight: .bold))
                                            ForEach(tree.parents) { p in
                                                Text("↖ [\(p.ts_id)] \(p.title)（\(p.creator_name)）")
                                                    .font(.system(size: 11))
                                            }
                                        }
                                        if !tree.children.isEmpty {
                                            Divider()
                                            Text("派生子作品一覧:").font(.system(size: 11, weight: .bold))
                                            ForEach(tree.children) { c in
                                                Text("↘ [\(c.ts_id)] \(c.title)（\(c.creator_name)）")
                                                    .font(.system(size: 11))
                                            }
                                        }
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(6)
                            }

                            HStack(spacing: 8) {
                                Image(systemName: "lock.shield")
                                    .foregroundColor(.blue)
                                Text("この画面はクラウド完結の閲覧専用検索ビューです。作品のダウンロードや新規作品のアップロード公開はミニソフト「ストア」から行えます。")
                                    .font(.system(size: 11))
                                    .foregroundColor(.secondary)
                            }
                            .padding(10)
                            .background(Color.blue.opacity(0.07))
                            .cornerRadius(6)
                        }
                        .padding(16)
                    } else {
                        Text("検索結果がありません。")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .padding(24)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .onAppear {
            triggerSearch()
        }
    }

    private func triggerSearch() {
        commons.searchCloudReadOnly(
            query: queryText,
            assetKind: selectedKind,
            targetSoftware: selectedSoftware,
            freeOnly: freeOnly
        )
    }

    private func licenseRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 11))
                .foregroundColor(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 11, weight: .bold))
        }
    }
}
