import SwiftUI
import AppKit

/// リソースのダウンロード時および初回導入時に保存先パスを指定するためのポップアップダイアログ
public struct ResourcePathPickerSheet: View {
    @ObservedObject var paths = TohoStudioPaths.shared
    @ObservedObject var appState = AppState.shared
    @Environment(\.dismiss) private var dismiss

    @State private var inputPath: String = TohoStudioPaths.shared.basePath
    @State private var consolidateExistingFiles: Bool = true
    @State private var statusMessage: String = ""
    @State private var isProcessing: Bool = false

    public init() {}

    public var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Image(systemName: "externaldrive.badge.plus")
                    .font(.system(size: 32))
                    .foregroundColor(.accentColor)
                VStack(alignment: .leading, spacing: 3) {
                    Text("リソース・プログラムの保存先パスを指定")
                        .font(.title3)
                        .bold()
                    Text("プログラム・プロジェクト・素材・キャッシュ・生成データを1か所へ統一して格納します。")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("保存先ベースフォルダ（推奨: /Volumes/Data/TohoStudio）")
                    .font(.subheadline)
                    .bold()

                HStack(spacing: 8) {
                    TextField("/Volumes/Data/TohoStudio", text: $inputPath)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.body, design: .monospaced))

                    Button("フォルダを選択...") {
                        if let selected = TohoStudioPaths.presentFolderOpenPanel(initialPath: inputPath) {
                            inputPath = selected
                        }
                    }
                    .buttonStyle(.bordered)
                }

                HStack(spacing: 10) {
                    Button("標準パス (/Volumes/Data/TohoStudio) に設定") {
                        inputPath = TohoStudioPaths.defaultBasePath
                    }
                    .buttonStyle(.link)
                    .font(.caption)

                    Spacer()

                    let normalized = TohoStudioPaths.normalizePath(inputPath)
                    let volumeCheck = isPathAccessible(normalized)
                    Label(
                        volumeCheck ? "書き込み可能" : "ドライブ未接続または作成時に権限が必要",
                        systemImage: volumeCheck ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
                    )
                    .font(.caption)
                    .foregroundColor(volumeCheck ? .green : .orange)
                }
            }

            GroupBox(label: Text("統一格納されるディレクトリ構成")) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("• \(TohoStudioPaths.normalizePath(inputPath))/Application/  （アプリ・ソース・AquesTalk・TohoAIStudio）")
                    Text("• \(TohoStudioPaths.normalizePath(inputPath))/Application/Resource/  （全ソフトのプロジェクト・バックアップ・生成音声・AI出力）")
                    Text("• \(TohoStudioPaths.normalizePath(inputPath))/.cache/  （Keynote抽出素材・オフラインスライド原画キャッシュ）")
                    Text("• \(TohoStudioPaths.normalizePath(inputPath))/Documents/  （仕様書・素材・参考資料）")
                }
                .font(.system(.caption2, design: .monospaced))
                .foregroundColor(.secondary)
                .padding(4)
            }

            Toggle("散らばっている既存データ（音声・キャッシュ・AI出力等）もこの保存先へ集約する", isOn: $consolidateExistingFiles)
                .toggleStyle(.checkbox)
                .font(.caption)

            if !statusMessage.isEmpty {
                Text(statusMessage)
                    .font(.caption)
                    .foregroundColor(.accentColor)
            }

            Spacer()

            HStack {
                Button("あとで設定") {
                    paths.isShowingResourcePathPicker = false
                    dismiss()
                }
                .buttonStyle(.bordered)

                Spacer()

                Button(action: applyAndContinue) {
                    if isProcessing {
                        ProgressView()
                            .controlSize(.small)
                            .padding(.horizontal, 8)
                    } else {
                        Label("この保存先に決定して適用", systemImage: "checkmark.circle.fill")
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isProcessing || inputPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(22)
        .frame(width: 640, height: 420)
        .onAppear {
            inputPath = paths.basePath
        }
    }

    private func isPathAccessible(_ path: String) -> Bool {
        let fm = FileManager.default
        if fm.fileExists(atPath: path) {
            return fm.isWritableFile(atPath: path)
        }
        let parent = (path as NSString).deletingLastPathComponent
        if fm.fileExists(atPath: parent) {
            return fm.isWritableFile(atPath: parent)
        }
        return false
    }

    private func applyAndContinue() {
        isProcessing = true
        let target = TohoStudioPaths.normalizePath(inputPath)
        paths.updateBasePath(target, markConfigured: true)

        DispatchQueue.global(qos: .userInitiated).async {
            var detail = "リソース保存先を \(target) に設定しました。"
            if consolidateExistingFiles {
                let result = paths.consolidateScatteredFiles()
                detail = result.details
            }

            DispatchQueue.main.async {
                statusMessage = detail
                appState.log("リソース保存先設定: \(target) (\(detail))")
                let callback = paths.pendingResourcePickerCompletion
                paths.pendingResourcePickerCompletion = nil
                isProcessing = false
                paths.isShowingResourcePathPicker = false
                callback?(target)
                dismiss()
            }
        }
    }
}
