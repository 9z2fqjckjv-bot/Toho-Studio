import Foundation
import AppKit

/// ムービーメーカーのタイムライン（各シーン・音声・画像・テロップ）から、実動画（MP4 / ProRes MOV）およびプロジェクトファイルを書き出すエクスポーター
public enum MovieExporter {
    public enum ExportError: LocalizedError {
        case ffmpegNotFound
        case noScenes
        case ffmpegFailed(String)
        case writeFailed(String)
        case cancelled

        public var errorDescription: String? {
            switch self {
            case .ffmpegNotFound:
                return "ffmpeg が見つかりませんでした。Homebrew 等で ffmpeg をインストールしてください (/opt/homebrew/bin/ffmpeg)。"
            case .noScenes:
                return "書き出し対象のシーンがありません。"
            case .ffmpegFailed(let msg):
                return "動画の生成に失敗しました:\n\(msg)"
            case .writeFailed(let msg):
                return "ファイルの保存に失敗しました:\n\(msg)"
            case .cancelled:
                return "書き出しがキャンセルされました。"
            }
        }
    }

    public struct ExportOptions {
        public var format: String // "MP4 (H.264)", "MOV (ProRes)", "YMMP", "GVID", etc.
        public var width: Int = 1920
        public var height: Int = 1080
        public var fps: Int = 30
        public var videoBitrate: String = "8M"
        public var audioBitrate: String = "192k"
        public var includeBurnedSubtitles: Bool = true
        public var exportSrtFile: Bool = false

        public init(
            format: String,
            width: Int = 1920,
            height: Int = 1080,
            fps: Int = 30,
            videoBitrate: String = "8M",
            audioBitrate: String = "192k",
            includeBurnedSubtitles: Bool = true,
            exportSrtFile: Bool = false
        ) {
            self.format = format
            self.width = width
            self.height = height
            self.fps = fps
            self.videoBitrate = videoBitrate
            self.audioBitrate = audioBitrate
            self.includeBurnedSubtitles = includeBurnedSubtitles
            self.exportSrtFile = exportSrtFile
        }
    }

    // キャンセル制御用フラグ
    private static var isCancelled = false
    private static var currentProcess: Process?

    public static func cancelExport() {
        isCancelled = true
        currentProcess?.terminate()
        currentProcess = nil
    }

    /// ffmpeg の実行パスを検索
    public static func resolveFFmpegPath() -> String? {
        let candidates = [
            "/opt/homebrew/bin/ffmpeg",
            "/usr/local/bin/ffmpeg",
            "/opt/local/bin/ffmpeg",
            "/usr/bin/ffmpeg"
        ]
        let fm = FileManager.default
        for path in candidates {
            if fm.isExecutableFile(atPath: path) {
                return path
            }
        }
        let which = Process()
        which.executableURL = URL(fileURLWithPath: "/usr/bin/which")
        which.arguments = ["ffmpeg"]
        let pipe = Pipe()
        which.standardOutput = pipe
        which.standardError = FileHandle.nullDevice
        do {
            try which.run()
            which.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            if let path = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !path.isEmpty, fm.isExecutableFile(atPath: path) {
                return path
            }
        } catch {}
        return nil
    }

    /// 動画またはプロジェクトの書き出しを実行
    public static func export(
        scenes: [MovieScene],
        outputURL: URL,
        options: ExportOptions,
        progress: @escaping (Double, String) -> Void
    ) async throws {
        isCancelled = false
        currentProcess = nil

        guard !scenes.isEmpty else {
            throw ExportError.noScenes
        }

        let isVideo = options.format.contains("MP4") || options.format.contains("MOV") || options.format.contains("ProRes") || options.format.contains("H.264")

        if isVideo {
            try await exportVideo(scenes: scenes, outputURL: outputURL, options: options, progress: progress)
        } else if options.format.contains("YMMP") {
            try exportYMMP(scenes: scenes, outputURL: outputURL)
            progress(1.0, "YMMPプロジェクトの書き出しが完了しました")
        } else {
            // GVID / FCPBUNDLE / PRPROJ / JSON 形式
            try exportProjectJSON(scenes: scenes, outputURL: outputURL, formatName: options.format)
            progress(1.0, "\(options.format) プロジェクトの書き出しが完了しました")
        }
    }

    // MARK: - 実動画エクスポート (ffmpeg)
    private static func exportVideo(
        scenes: [MovieScene],
        outputURL: URL,
        options: ExportOptions,
        progress: @escaping (Double, String) -> Void
    ) async throws {
        guard let ffmpeg = resolveFFmpegPath() else {
            throw ExportError.ffmpegNotFound
        }

        let isProRes = options.format.contains("ProRes") || options.format.contains("MOV")
        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory.appendingPathComponent("TohoStudio_Export_\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        var exportSucceeded = false
        defer {
            if exportSucceeded {
                try? fm.removeItem(at: tempDir)
            } else {
                print("TohoStudio: エクスポートが未完了または中断されたため、一時フォルダを保持します: \(tempDir.path)")
            }
        }

        var segmentURLs: [URL] = []
        let totalScenes = scenes.count

        for (index, scene) in scenes.enumerated() {
            if isCancelled { throw ExportError.cancelled }

            let currentProgress = Double(index) / Double(totalScenes)
            let statusText = "シーン \(index + 1) / \(totalScenes) をレンダリング中... (\(Int(currentProgress * 100))%)"
            await MainActor.run {
                progress(currentProgress, statusText)
            }

            let ext = isProRes ? "mov" : "mp4"
            let segURL = tempDir.appendingPathComponent(String(format: "seg_%04d.\(ext)", index))

            try encodeSceneSegment(
                ffmpeg: ffmpeg,
                scene: scene,
                index: index,
                options: options,
                isProRes: isProRes,
                outputURL: segURL
            )

            segmentURLs.append(segURL)
        }

        if isCancelled { throw ExportError.cancelled }

        await MainActor.run {
            progress(0.95, "全シーンを1本の動画に結合中...")
        }

        // Concat リストを作成
        let concatListURL = tempDir.appendingPathComponent("concat_list.txt")
        var listContent = ""
        for url in segmentURLs {
            let escaped = url.path.replacingOccurrences(of: "'", with: "'\\''")
            listContent += "file '\(escaped)'\n"
        }
        try listContent.write(to: concatListURL, atomically: true, encoding: .utf8)

        // 出力先ディレクトリを確保し、既存ファイルを削除
        try fm.createDirectory(at: outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if fm.fileExists(atPath: outputURL.path) {
            try fm.removeItem(at: outputURL)
        }

        var concatArgs: [String] = [
            "-nostdin",
            "-y",
            "-loglevel", "warning",
            "-f", "concat",
            "-safe", "0",
            "-i", concatListURL.path,
            "-c", "copy"
        ]
        if !isProRes {
            concatArgs += ["-movflags", "+faststart"]
        }
        concatArgs.append(outputURL.path)

        let concatLog = try runProcess(executable: ffmpeg, arguments: concatArgs)
        guard fm.fileExists(atPath: outputURL.path) else {
            throw ExportError.ffmpegFailed("結合処理に失敗しました:\n\(concatLog)")
        }

        // サウンドメーカーにクリップ（SE, BGM, Voice）が存在する場合、
        // タイムライン全体の完全一致ミックスダウン音声でマスタートラックを置換合成
        let soundClips = AppState.shared.soundClips
        let audioTracks = AppState.shared.audioTracks
        if !soundClips.isEmpty {
            let tempMasterWav = tempDir.appendingPathComponent("master_timeline.wav")
            let masterExportOpts = SoundMakerExporter.ExportOptions(
                format: "WAV (非圧縮・最高音質)",
                scope: .masterMix,
                sampleRate: 44100,
                bitDepth: 16,
                audioBitrate: options.audioBitrate,
                normalize: true,
                includeEffects: true
            )
            do {
                let (leftSamples, rightSamples) = try await SoundMakerExporter.renderMixdown(
                    clips: soundClips,
                    tracks: audioTracks,
                    scenes: scenes,
                    options: masterExportOpts
                ) { _, _ in }

                try SoundMakerExporter.writeWavFile(
                    left: leftSamples,
                    right: rightSamples,
                    sampleRate: 44100,
                    bitDepth: 16,
                    outputURL: tempMasterWav
                )

                if fm.fileExists(atPath: tempMasterWav.path) {
                    let ext = isProRes ? "mov" : "mp4"
                    let tempRemuxURL = tempDir.appendingPathComponent("remuxed_master.\(ext)")
                    var remuxArgs: [String] = [
                        "-nostdin", "-y", "-loglevel", "warning",
                        "-i", outputURL.path,
                        "-i", tempMasterWav.path,
                        "-c:v", "copy"
                    ]
                    if isProRes {
                        remuxArgs += ["-c:a", "pcm_s16le"]
                    } else {
                        remuxArgs += ["-c:a", "aac", "-b:a", options.audioBitrate]
                    }
                    remuxArgs += [
                        "-map", "0:v:0",
                        "-map", "1:a:0",
                        "-shortest"
                    ]
                    if !isProRes {
                        remuxArgs += ["-movflags", "+faststart"]
                    }
                    remuxArgs.append(tempRemuxURL.path)
                    _ = try runProcess(executable: ffmpeg, arguments: remuxArgs)
                    if fm.fileExists(atPath: tempRemuxURL.path) {
                        try fm.removeItem(at: outputURL)
                        try fm.moveItem(at: tempRemuxURL, to: outputURL)
                    }
                }
            } catch {
                print("TohoStudio: マスターオーディオ置換スキップ（シーン個別合成音声を維持）: \(error)")
            }
        }

        // YouTube / ニコニコ動画向け SRT 字幕ファイルの出力
        if options.exportSrtFile {
            let srtURL = outputURL.deletingPathExtension().appendingPathExtension("srt")
            try? exportSrt(scenes: scenes, outputURL: srtURL)
        }

        exportSucceeded = true
        await MainActor.run {
            progress(1.0, "書き出し完了！")
        }
    }

    // MARK: - シーンごとの個別エンコード
    private static func encodeSceneSegment(
        ffmpeg: String,
        scene: MovieScene,
        index: Int,
        options: ExportOptions,
        isProRes: Bool,
        outputURL: URL
    ) throws {
        let fm = FileManager.default
        let duration = max(0.5, scene.duration)
        let w = options.width
        let h = options.height
        let fps = options.fps

        var args: [String] = ["-nostdin", "-y", "-loglevel", "warning"]
        var inputIndex = 0

        // 1. 映像ソースの決定 (Keynote動画 > スライド画像 > 背景+立ち絵 > 背景のみ > 単色黒)
        let resolvedVideoPath: String? = {
            if let p = scene.videoPath, fm.fileExists(atPath: p) { return p }
            return nil
        }()

        let resolvedSlideImagePath: String? = {
            if let p = scene.slideImagePath, fm.fileExists(atPath: p) { return p }
            return resolveSlideImageFallback(sceneIndex: index + 1)
        }()

        let resolvedBgPath: String? = {
            if let p = scene.backgroundImagePath, fm.fileExists(atPath: p) { return p }
            return resolveImageFallback(name: scene.backgroundName, subfolder: "背景")
        }()

        let resolvedCharPath: String? = {
            if let p = scene.characterImagePath, fm.fileExists(atPath: p) { return p }
            return resolveImageFallback(name: scene.characterName, subfolder: "立ち絵")
        }()

        var filterComplex = ""
        let videoOutLabel = "vout"
        let baseVideoLabel = "basev"

        let matchedSlideForScene = AppState.shared.slides.first(where: { $0.slideIndex == index + 1 })
        let sceneAnimsForExport = MovieExporter.exportAnimations(for: scene, sceneIndex: index)
        let sceneBuildOrdersForExport = matchedSlideForScene?.buildOrder ?? []
        let preferNativeSlideAnim: Bool = {
            guard resolvedSlideImagePath != nil, !sceneAnimsForExport.isEmpty else { return false }
            let allNative = sceneAnimsForExport.allSatisfy { a in
                let e = a.effect.lowercased()
                return e.contains("アイリス") || e.contains("iris") || e.contains("フェード") || e.contains("fade")
                    || e.contains("ディゾルブ") || e.contains("バウンス") || e.contains("回転")
                    || e.contains("ズーム") || e.contains("スライド") || e.contains("ポップ")
                    || e.contains("振動") || e.contains("点滅") || e.contains("パルス")
            }
            guard allNative else { return false }
            guard let vPath = resolvedVideoPath else { return true }
            if sceneAnimsForExport.allSatisfy({ MovieAnimationEngine.normalizedKind($0.animationKind, effect: $0.effect) == "out" }) {
                return true
            }
            let vDur = MovieMediaCache.shared.videoDuration(at: vPath)
            let effDur = MovieScene.effectiveAnimationDuration(animations: sceneAnimsForExport, buildOrder: sceneBuildOrdersForExport)
            return vDur > effDur * 1.4
        }()

        if !preferNativeSlideAnim, let vPath = resolvedVideoPath {
            // Keynote記録アニメーション動画
            args += ["-i", vPath]
            let vStream = inputIndex
            inputIndex += 1
            // 解像度合わせと尺制限
            // アニメーション動画がシーン尺より短い場合は最終フレームを保持（途中で黒画面にならないよう tpad で延長）
            filterComplex += "[\(vStream):v]scale=\(w):\(h):force_original_aspect_ratio=decrease,pad=\(w):\(h):(ow-iw)/2:(oh-ih)/2,setsar=1,fps=\(fps),tpad=stop_mode=clone:stop_duration=\(String(format: "%.3f", duration))[\(baseVideoLabel)]"
        } else if let sPath = resolvedSlideImagePath {
            // スライド画像
            args += ["-loop", "1", "-framerate", "\(fps)", "-t", String(format: "%.3f", duration), "-i", sPath]
            let sStream = inputIndex
            inputIndex += 1
            let anims = sceneAnimsForExport
            if let animFilter = MovieExporter.buildSlideAnimationFilter(animations: anims, buildOrder: sceneBuildOrdersForExport, width: w, height: h, duration: duration) {
                // スライドアニメーション（フェード/バウンス/スライドイン/回転/振動）を黒背景上で時間式により合成
                args += ["-f", "lavfi", "-t", String(format: "%.3f", duration), "-i", "color=c=black:s=\(w)x\(h):r=\(fps)"]
                let blackStream = inputIndex
                inputIndex += 1
                filterComplex += "[\(sStream):v]scale=\(w):\(h):force_original_aspect_ratio=decrease,pad=\(w):\(h):(ow-iw)/2:(oh-ih)/2:color=black@0,setsar=1,format=rgba\(animFilter.layerChain)[slideanim];"
                filterComplex += "[\(blackStream):v][slideanim]overlay=x='\(animFilter.xExpr)':y='\(animFilter.yExpr)':eval=frame:format=auto,format=yuv420p[\(baseVideoLabel)]"
            } else {
                filterComplex += "[\(sStream):v]scale=\(w):\(h):force_original_aspect_ratio=decrease,pad=\(w):\(h):(ow-iw)/2:(oh-ih)/2,setsar=1[\(baseVideoLabel)]"
            }
        } else if let bgPath = resolvedBgPath {
            args += ["-loop", "1", "-framerate", "\(fps)", "-t", String(format: "%.3f", duration), "-i", bgPath]
            let bgStream = inputIndex
            inputIndex += 1

            if let charPath = resolvedCharPath {
                // 背景 + キャラクター立ち絵
                args += ["-loop", "1", "-framerate", "\(fps)", "-t", String(format: "%.3f", duration), "-i", charPath]
                let charStream = inputIndex
                inputIndex += 1
                let charHeight = Int(Double(h) * 0.88)
                filterComplex += "[\(bgStream):v]scale=\(w):\(h):force_original_aspect_ratio=increase,crop=\(w):\(h),setsar=1[bg];"
                filterComplex += "[\(charStream):v]scale=-1:\(charHeight)[char];"
                filterComplex += "[bg][char]overlay=(W-w)/2:H-h[\(baseVideoLabel)]"
            } else {
                // 背景のみ
                filterComplex += "[\(bgStream):v]scale=\(w):\(h):force_original_aspect_ratio=increase,crop=\(w):\(h),setsar=1[\(baseVideoLabel)]"
            }
        } else {
            // 単色黒
            args += [
                "-f", "lavfi",
                "-t", String(format: "%.3f", duration),
                "-i", "color=c=black:s=\(w)x\(h):r=\(fps)"
            ]
            let colorStream = inputIndex
            inputIndex += 1
            filterComplex += "[\(colorStream):v]null[\(baseVideoLabel)]"
        }

        // テロップ (字幕) の重畳 (CoreGraphicsで透過PNGを生成しoverlay合成)
        // スライド画像や動画素材が存在する場合、スライド自体に文字がレイアウトされているため二重焼き込みを防止
        let telopText = (scene.telop.isEmpty ? scene.slideTitle : scene.telop).trimmingCharacters(in: .whitespacesAndNewlines)
        let telopPNGURL = outputURL.deletingLastPathComponent().appendingPathComponent(String(format: "telop_%04d.png", index))
        let shouldBurn = options.includeBurnedSubtitles && scene.shouldRenderTelopOverlay
        let hasTelop = shouldBurn && generateTelopImage(
            speaker: scene.characterName,
            text: telopText,
            width: w,
            height: h,
            outputURL: telopPNGURL
        )

        // シーントランジション（書き出しではシーン冒頭のフェードとして反映）
        let transitionFilter = MovieExporter.buildTransitionFilter(scene: scene, sceneIndex: index)

        if hasTelop {
            args += ["-loop", "1", "-framerate", "\(fps)", "-t", String(format: "%.3f", duration), "-i", telopPNGURL.path]
            let telopStream = inputIndex
            inputIndex += 1
            filterComplex += ";[\(baseVideoLabel)][\(telopStream):v]overlay=0:0\(transitionFilter)[\(videoOutLabel)]"
        } else {
            filterComplex += ";[\(baseVideoLabel)]null\(transitionFilter)[\(videoOutLabel)]"
        }

        // 2. 音声ソースの決定 (Voice, Voice2, BGM, SE)
        var audioInputs: [String] = []
        if let v = scene.voiceAudioPath, fm.fileExists(atPath: v) { audioInputs.append(v) }
        if let v2 = scene.voice2AudioPath, fm.fileExists(atPath: v2) { audioInputs.append(v2) }
        if let b = scene.bgmAudioPath, fm.fileExists(atPath: b) { audioInputs.append(b) }
        if let s = scene.seAudioPath, fm.fileExists(atPath: s) { audioInputs.append(s) }

        let audioOutLabel = "aout"
        if audioInputs.isEmpty {
            // 音声なし: anullsrc で無音ストリームを供給
            args += [
                "-f", "lavfi",
                "-t", String(format: "%.3f", duration),
                "-i", "anullsrc=channel_layout=stereo:sample_rate=44100"
            ]
            let anullStream = inputIndex
            inputIndex += 1
            filterComplex += ";[\(anullStream):a]atrim=0:\(String(format: "%.3f", duration)),apad[\(audioOutLabel)]"
        } else if audioInputs.count == 1 {
            let aPath = audioInputs[0]
            args += ["-i", aPath]
            let aStream = inputIndex
            inputIndex += 1
            var filter = "[\(aStream):a]"
            if aPath == scene.voiceAudioPath {
                if let offset = scene.voiceStartTimeOffset, offset > 0.001 {
                    let delayMs = Int(offset * 1000)
                    filter += "adelay=\(delayMs)|\(delayMs),"
                }
            } else if aPath == scene.voice2AudioPath {
                if let offset = scene.voice2StartTimeOffset, offset > 0.001 {
                    let delayMs = Int(offset * 1000)
                    filter += "adelay=\(delayMs)|\(delayMs),"
                }
            } else if aPath == scene.seAudioPath {
                if let offset = scene.seStartTimeOffset {
                    if offset > 0.001 {
                        let delayMs = Int(offset * 1000)
                        filter += "adelay=\(delayMs)|\(delayMs),"
                    } else if offset < -0.001 {
                        let skipSec = abs(offset)
                        filter += "atrim=start=\(String(format: "%.3f", skipSec)),asetpts=PTS-STARTPTS,"
                    }
                }
                if let vol = scene.seVolume, abs(vol - 1.0) > 0.01 {
                    filter += "volume=\(String(format: "%.2f", max(0.0, min(2.0, vol)))),"
                }
            } else if aPath == scene.bgmAudioPath {
                if let offset = scene.bgmStartTimeOffset {
                    if offset > 0.001 {
                        let delayMs = Int(offset * 1000)
                        filter += "adelay=\(delayMs)|\(delayMs),"
                    } else if offset < -0.001 {
                        let skipSec = abs(offset)
                        filter += "atrim=start=\(String(format: "%.3f", skipSec)),asetpts=PTS-STARTPTS,"
                    }
                }
                if let vol = scene.bgmVolume, abs(vol - 1.0) > 0.01 {
                    filter += "volume=\(String(format: "%.2f", max(0.0, min(2.0, vol)))),"
                }
            }
            filter += "atrim=0:\(String(format: "%.3f", duration)),apad[\(audioOutLabel)]"
            filterComplex += ";\(filter)"
        } else {
            // 複数音声を amix で合成
            var amixLabels = ""
            for aPath in audioInputs {
                args += ["-i", aPath]
                let sIdx = inputIndex
                inputIndex += 1
                var filter = "[\(sIdx):a]"
                if aPath == scene.voiceAudioPath {
                    if let offset = scene.voiceStartTimeOffset, offset > 0.001 {
                        let delayMs = Int(offset * 1000)
                        filter += "adelay=\(delayMs)|\(delayMs),"
                    }
                } else if aPath == scene.voice2AudioPath {
                    if let offset = scene.voice2StartTimeOffset, offset > 0.001 {
                        let delayMs = Int(offset * 1000)
                        filter += "adelay=\(delayMs)|\(delayMs),"
                    }
                } else if aPath == scene.seAudioPath {
                    if let offset = scene.seStartTimeOffset {
                        if offset > 0.001 {
                            let delayMs = Int(offset * 1000)
                            filter += "adelay=\(delayMs)|\(delayMs),"
                        } else if offset < -0.001 {
                            let skipSec = abs(offset)
                            filter += "atrim=start=\(String(format: "%.3f", skipSec)),asetpts=PTS-STARTPTS,"
                        }
                    }
                    if let vol = scene.seVolume, abs(vol - 1.0) > 0.01 {
                        filter += "volume=\(String(format: "%.2f", max(0.0, min(2.0, vol)))),"
                    }
                } else if aPath == scene.bgmAudioPath {
                    if let offset = scene.bgmStartTimeOffset {
                        if offset > 0.001 {
                            let delayMs = Int(offset * 1000)
                            filter += "adelay=\(delayMs)|\(delayMs),"
                        } else if offset < -0.001 {
                            let skipSec = abs(offset)
                            filter += "atrim=start=\(String(format: "%.3f", skipSec)),asetpts=PTS-STARTPTS,"
                        }
                    }
                    if let vol = scene.bgmVolume, abs(vol - 1.0) > 0.01 {
                        filter += "volume=\(String(format: "%.2f", max(0.0, min(2.0, vol)))),"
                    }
                }
                filter += "atrim=0:\(String(format: "%.3f", duration)),apad[a\(sIdx)]"
                filterComplex += ";\(filter)"
                amixLabels += "[a\(sIdx)]"
            }
            filterComplex += ";\(amixLabels)amix=inputs=\(audioInputs.count):duration=longest:dropout_transition=0[\(audioOutLabel)]"
        }

        // 出力引数の組み立て
        args += [
            "-t", String(format: "%.3f", duration),
            "-filter_complex", filterComplex,
            "-map", "[\(videoOutLabel)]",
            "-map", "[\(audioOutLabel)]"
        ]

        if isProRes {
            args += [
                "-c:v", "prores_ks",
                "-profile:v", "3", // ProRes 422 HQ
                "-pix_fmt", "yuv422p10le",
                "-c:a", "pcm_s16le",
                "-ar", "44100",
                "-ac", "2",
                outputURL.path
            ]
        } else {
            args += [
                "-c:v", "libx264",
                "-preset", "veryfast",
                "-crf", "20",
                "-pix_fmt", "yuv420p",
                "-c:a", "aac",
                "-b:a", options.audioBitrate,
                "-ar", "44100",
                "-ac", "2",
                outputURL.path
            ]
        }

        let log = try runProcess(executable: ffmpeg, arguments: args)
        guard fm.fileExists(atPath: outputURL.path) else {
            throw ExportError.ffmpegFailed("シーン \(index + 1) のエンコードに失敗しました:\n\(log)")
        }
    }

    // MARK: - スライドアニメーション / トランジションの FFmpeg フィルター生成

    /// 書き出し対象シーンのアニメーション一覧（シーン保持 → スライド → animationName の順に解決）
    public static func exportAnimations(for scene: MovieScene, sceneIndex: Int) -> [SlideAnimationItem] {
        let slide = AppState.shared.slides.first(where: { $0.slideIndex == sceneIndex + 1 })
        return MovieAnimationEngine.resolvedAnimations(scene: scene, slide: slide)
    }

    public struct SlideAnimationFilter {
        public var layerChain: String   // ",fade=...,rotate=..." 形式（先頭カンマ付き）
        public var xExpr: String
        public var yExpr: String
    }

    private static func f3(_ v: Double) -> String { String(format: "%.3f", v) }

    /// スライド画像に適用するアニメーションの FFmpeg フィルター式を構築（アニメーションなしの場合は nil）
    public static func buildSlideAnimationFilter(animations: [SlideAnimationItem], buildOrder: [BuildOrderItem] = [], width: Int, height: Int, duration: Double) -> SlideAnimationFilter? {
        guard !animations.isEmpty else { return nil }
        var chain = ""
        var xTerms: [String] = []
        var yTerms: [String] = []
        var rotTerms: [String] = []

        for entry in MovieAnimationEngine.schedule(animations, buildOrder: buildOrder, sceneDuration: duration) {
            let a = entry.item
            let st = entry.start
            let d = entry.duration
            guard st < duration else { continue }
            let kind = MovieAnimationEngine.normalizedKind(a.animationKind, effect: a.effect)
            let e = a.effect
            let p = "((t-\(f3(st)))/\(f3(d)))"
            let inRange = "between(t,\(f3(st)),\(f3(st + d)))"

            if e.contains("アイリス") || e.lowercased().contains("iris") {
                if kind == "in" {
                    chain += ",vignette=angle='if(lt(t,\(f3(st))),PI/2,if(lt(t,\(f3(st + d))),PI/2*(1-\(p)),0))':eval=frame"
                    chain += ",fade=t=in:st=\(f3(st)):d=\(f3(min(0.3, d * 0.3))):alpha=1"
                } else {
                    chain += ",vignette=angle='if(lt(t,\(f3(st))),0,if(lt(t,\(f3(st + d))),PI/2*\(p),PI/2))':eval=frame"
                    chain += ",fade=t=out:st=\(f3(st + d * 0.7)):d=\(f3(max(0.05, d * 0.3))):alpha=1"
                }
            } else if e.contains("バウンス") || e.lowercased().contains("bounce") || e.contains("跳") {
                let count = Double(max(1, a.bounceCount ?? 3))
                let decay = (a.decay ?? true) ? "(1-\(p))" : "1"
                yTerms.append("if(\(inRange),-abs(sin(\(p)*PI*\(f3(count))))*\(f3(0.08 * Double(height)))*\(decay),0)")
                if kind == "in" { chain += ",fade=t=in:st=\(f3(st)):d=\(f3(max(0.05, d * 0.25))):alpha=1" }
            } else if e.contains("回転") || e.lowercased().contains("rotat") || e.contains("スピン") {
                let angle = (a.rotationAngle ?? 360.0) * Double(max(1, a.rotationCount ?? 1))
                let dir: Double = (a.rotationDirection?.contains("反") == true) ? -1 : 1
                let rad = angle * .pi / 180.0 * dir
                rotTerms.append("if(lt(t,\(f3(st))),0,if(lt(t,\(f3(st + d))),\(f3(rad))*\(p),\(f3(rad))))")
                if kind == "in" { chain += ",fade=t=in:st=\(f3(st)):d=\(f3(d)):alpha=1" }
                if kind == "out" { chain += ",fade=t=out:st=\(f3(st)):d=\(f3(d)):alpha=1" }
            } else if e.contains("スライド") || e.contains("ムーブ") || e.contains("移動") || e.contains("プッシュ") || e.contains("フライ") || e.lowercased().contains("slide") || e.lowercased().contains("fly") {
                let fromRight = e.contains("右")
                let fromTop = e.contains("上")
                let fromBottom = e.contains("下")
                let ease = "(1-pow(1-\(p),3))"
                let span = (fromTop || fromBottom) ? Double(height) : Double(width)
                let sign: Double = (fromRight || fromBottom) ? 1 : -1
                let expr: String
                if kind == "out" {
                    expr = "if(lt(t,\(f3(st))),0,if(lt(t,\(f3(st + d))),\(f3(sign * span))*\(ease),\(f3(sign * span))))"
                } else {
                    expr = "if(lt(t,\(f3(st))),\(f3(sign * span)),if(lt(t,\(f3(st + d))),\(f3(sign * span))*(1-\(ease)),0))"
                }
                if fromTop || fromBottom { yTerms.append(expr) } else { xTerms.append(expr) }
            } else if e.contains("振動") || e.contains("シェイク") || e.contains("揺") || e.lowercased().contains("shake") {
                xTerms.append("if(\(inRange),sin(\(p)*PI*14)*\(f3(0.02 * Double(width)))*(1-\(p)),0)")
            } else if e.contains("点滅") || e.lowercased().contains("blink") {
                // 点滅は短いフェードの繰り返しで近似
                let n = 4
                for i in 0..<n {
                    let s0 = st + d * Double(i) / Double(n)
                    chain += ",fade=t=out:st=\(f3(s0)):d=\(f3(d / Double(n) / 2)):alpha=1,fade=t=in:st=\(f3(s0 + d / Double(n) / 2)):d=\(f3(d / Double(n) / 2)):alpha=1"
                }
            } else if kind == "out" || e.contains("フェードアウト") {
                chain += ",fade=t=out:st=\(f3(st)):d=\(f3(d)):alpha=1"
            } else if kind == "in" {
                // フェードイン / ディゾルブ / ズーム / ポップ等の「イン」系はフェードで反映
                chain += ",fade=t=in:st=\(f3(st)):d=\(f3(d)):alpha=1"
            }
        }

        if !rotTerms.isEmpty {
            chain += ",rotate=a='\(rotTerms.joined(separator: "+"))':c=none:ow=iw:oh=ih"
        }
        let xExpr = xTerms.isEmpty ? "0" : xTerms.joined(separator: "+")
        let yExpr = yTerms.isEmpty ? "0" : yTerms.joined(separator: "+")
        if chain.isEmpty && xTerms.isEmpty && yTerms.isEmpty { return nil }
        return SlideAnimationFilter(layerChain: chain, xExpr: xExpr, yExpr: yExpr)
    }

    /// シーン冒頭のトランジションフィルター（先頭カンマ付き、なしの場合は空文字）
    public static func buildTransitionFilter(scene: MovieScene, sceneIndex: Int) -> String {
        guard sceneIndex > 0 else { return "" }
        let kind = MovieAnimationEngine.transitionKind(name: scene.transitionName)
        guard kind != .none else { return "" }
        let d = MovieAnimationEngine.transitionDuration(scene: scene)
        switch kind {
        case .fadeWhite:
            return ",fade=t=in:st=0:d=\(f3(d)):color=white"
        default:
            return ",fade=t=in:st=0:d=\(f3(d))"
        }
    }

    // MARK: - プロセス実行補助
    @discardableResult
    private static func runProcess(executable: String, arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = pipe
        process.standardError = pipe
        currentProcess = process

        do {
            try process.run()
        } catch {
            currentProcess = nil
            throw ExportError.ffmpegFailed("プロセス起動エラー: \(error.localizedDescription)")
        }

        // デッドロック防止:
        // 子プロセスの標準出力/標準エラーがパイプバッファ上限（macOSでは64KB）を超えた場合、
        // waitUntilExit() を先に呼ぶとプロセスが書き込み待ちでブロックし、親プロセスとデッドロックします。
        // 必ず waitUntilExit() の前に pipe から EOF までデータを吸い上げます。
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        currentProcess = nil
        let output = String(data: data, encoding: .utf8) ?? ""

        if process.terminationStatus != 0 && !isCancelled {
            throw ExportError.ffmpegFailed(truncate(output))
        }
        return output
    }

    private static func truncate(_ s: String, maxLen: Int = 1200) -> String {
        if s.count <= maxLen { return s }
        return String(s.suffix(maxLen))
    }

    private static func resolveSlideImageFallback(sceneIndex: Int) -> String? {
        let fm = FileManager.default
        let idx3 = String(format: "%03d", sceneIndex)
        let idxPatterns = [".\(idx3).jpeg", ".\(idx3).jpg", ".\(sceneIndex).jpeg", ".\(sceneIndex).jpg", "_\(idx3).jpeg"]

        for cacheBase in TohoStudioPaths.shared.allCacheBaseDirectories() {
            let slidesCacheBase = (cacheBase as NSString).appendingPathComponent("keynote_slides")
            guard fm.fileExists(atPath: slidesCacheBase) else { continue }
            if let enumerator = fm.enumerator(atPath: slidesCacheBase) {
                for case let file as String in enumerator {
                    for pattern in idxPatterns {
                        if file.contains(pattern) {
                            let fullPath = (slidesCacheBase as NSString).appendingPathComponent(file)
                            if fm.fileExists(atPath: fullPath) {
                                return fullPath
                            }
                        }
                    }
                }
            }
        }
        return nil
    }

    private static func resolveImageFallback(name: String, subfolder: String) -> String? {
        guard !name.isEmpty else { return nil }
        let cleanName = name.replacingOccurrences(of: ".png", with: "")
            .replacingOccurrences(of: ".jpg", with: "")
            .replacingOccurrences(of: ".jpeg", with: "")
        var searchDirs: [String] = []
        for assetDir in TohoStudioPaths.shared.allVideoAssetDirectories() {
            searchDirs.append((assetDir as NSString).appendingPathComponent(subfolder))
            searchDirs.append(assetDir)
        }
        for cacheBase in TohoStudioPaths.shared.allCacheBaseDirectories() {
            searchDirs.append((cacheBase as NSString).appendingPathComponent("keynote_extracted"))
            searchDirs.append((cacheBase as NSString).appendingPathComponent("keynote_slides"))
            searchDirs.append((cacheBase as NSString).appendingPathComponent("character_parts"))
        }
        let fm = FileManager.default
        for dir in searchDirs where fm.fileExists(atPath: dir) {
            if let files = try? fm.contentsOfDirectory(atPath: dir) {
                for file in files where file.contains(cleanName) {
                    return (dir as NSString).appendingPathComponent(file)
                }
            }
        }
        return nil
    }

    // MARK: - YMMP (ゆっくりMovieMaker4) プロジェクトエクスポート
    private static func exportYMMP(scenes: [MovieScene], outputURL: URL) throws {
        var items: [[String: Any]] = []
        var currentFrame = 0
        let fps = 30

        for (idx, sc) in scenes.enumerated() {
            let frames = max(1, Int(sc.duration * Double(fps)))
            var item: [String: Any] = [
                "Index": idx + 1,
                "Frame": currentFrame,
                "Length": frames,
                "DurationSeconds": sc.duration,
                "Title": sc.title,
                "Telop": sc.telop,
                "CharacterName": sc.characterName,
                "BackgroundName": sc.backgroundName
            ]
            if let vp = sc.videoPath { item["VideoPath"] = vp }
            if let sp = sc.slideImagePath { item["SlideImagePath"] = sp }
            if let bp = sc.backgroundImagePath { item["BackgroundImagePath"] = bp }
            if let cp = sc.characterImagePath { item["CharacterImagePath"] = cp }
            if let va = sc.voiceAudioPath { item["VoiceAudioPath"] = va }
            if let va2 = sc.voice2AudioPath { item["Voice2AudioPath"] = va2 }
            if let bgm = sc.bgmAudioPath { item["BgmAudioPath"] = bgm }
            if let se = sc.seAudioPath { item["SeAudioPath"] = se }

            items.append(item)
            currentFrame += frames
        }

        let ymmpPayload: [String: Any] = [
            "AppName": "Toho-Studio",
            "Version": "2.9.5",
            "ExportDate": ISO8601DateFormatter().string(from: Date()),
            "FPS": fps,
            "TotalFrames": currentFrame,
            "TotalDurationSeconds": Double(currentFrame) / Double(fps),
            "Scenes": items
        ]

        let data = try JSONSerialization.data(withJSONObject: ymmpPayload, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: outputURL, options: .atomic)
    }

    // MARK: - 汎用プロジェクト JSON エクスポート
    private static func exportProjectJSON(scenes: [MovieScene], outputURL: URL, formatName: String) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        struct ProjectExportContainer: Codable {
            let appName: String
            let version: String
            let format: String
            let exportTimestamp: Date
            let totalScenes: Int
            let totalDuration: Double
            let scenes: [MovieScene]
        }

        let container = ProjectExportContainer(
            appName: "TohoStudio",
            version: "2.9.5",
            format: formatName,
            exportTimestamp: Date(),
            totalScenes: scenes.count,
            totalDuration: scenes.reduce(0.0) { $0 + $1.duration },
            scenes: scenes
        )

        let data = try encoder.encode(container)
        try data.write(to: outputURL, options: .atomic)
    }

    // MARK: - CoreGraphics によるテロップ透過画像生成 (drawtext非依存)
    private static func generateTelopImage(
        speaker: String,
        text: String,
        width: Int,
        height: Int,
        outputURL: URL
    ) -> Bool {
        let cleanText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanText.isEmpty || !speaker.isEmpty else { return false }

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: width * 4,
            bitsPerPixel: 32
        ) else { return false }

        NSGraphicsContext.saveGraphicsState()
        guard let context = NSGraphicsContext(bitmapImageRep: rep) else {
            NSGraphicsContext.restoreGraphicsState()
            return false
        }
        NSGraphicsContext.current = context

        let displayText: String
        if !speaker.isEmpty && !cleanText.contains(speaker) {
            displayText = "【\(speaker)】 \(cleanText)"
        } else {
            displayText = cleanText
        }

        let fontSize = max(18.0, CGFloat(height) * 0.04)
        let font = NSFont.boldSystemFont(ofSize: fontSize)

        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .center
        paragraphStyle.lineBreakMode = .byWordWrapping

        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.8)
        shadow.shadowOffset = NSSize(width: 2, height: -2)
        shadow.shadowBlurRadius = 3

        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.white,
            .paragraphStyle: paragraphStyle,
            .shadow: shadow
        ]

        let attrString = NSAttributedString(string: displayText, attributes: attrs)
        let maxTextWidth = CGFloat(width) * 0.85
        let boundingRect = attrString.boundingRect(
            with: NSSize(width: maxTextWidth, height: CGFloat(height) * 0.3),
            options: [.usesLineFragmentOrigin, .usesFontLeading]
        )

        let padX: CGFloat = 24
        let padY: CGFloat = 12
        let boxWidth = min(CGFloat(width) - 40, ceil(boundingRect.width) + padX * 2)
        let boxHeight = ceil(boundingRect.height) + padY * 2
        let boxX = (CGFloat(width) - boxWidth) / 2.0
        let boxY: CGFloat = CGFloat(height) * 0.06 // 下から6%の位置

        // 背景ボックス (半透明黒角丸)
        let boxPath = NSBezierPath(
            roundedRect: NSRect(x: boxX, y: boxY, width: boxWidth, height: boxHeight),
            xRadius: 10,
            yRadius: 10
        )
        NSColor(calibratedWhite: 0.05, alpha: 0.78).setFill()
        boxPath.fill()

        // 枠線
        NSColor(calibratedWhite: 1.0, alpha: 0.15).setStroke()
        boxPath.lineWidth = 1.5
        boxPath.stroke()

        // テキスト描画 (上下中央揃え)
        let textDrawRect = NSRect(
            x: boxX + padX,
            y: boxY + (boxHeight - boundingRect.height) / 2.0,
            width: boxWidth - padX * 2,
            height: boundingRect.height
        )
        attrString.draw(in: textDrawRect)

        NSGraphicsContext.restoreGraphicsState()

        guard let pngData = rep.representation(using: .png, properties: [:]) else { return false }
        do {
            try pngData.write(to: outputURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    // MARK: - YouTube / ニコニコ動画用 SRT 字幕エクスポート
    public static func formatSrtTime(_ seconds: Double) -> String {
        let totalMs = Int(max(0, seconds) * 1000)
        let ms = totalMs % 1000
        let totalSec = totalMs / 1000
        let sec = totalSec % 60
        let min = (totalSec / 60) % 60
        let hour = totalSec / 3600
        return String(format: "%02d:%02d:%02d,%03d", hour, min, sec, ms)
    }

    public static func exportSrt(scenes: [MovieScene], outputURL: URL) throws {
        var srtContent = ""
        var currentTime: Double = 0.0
        var srtIndex = 1

        for scene in scenes {
            let dur = max(0.5, scene.duration)
            let rawText = (scene.telop.isEmpty ? scene.slideTitle : scene.telop).trimmingCharacters(in: .whitespacesAndNewlines)
            if !rawText.isEmpty {
                let startTimeStr = formatSrtTime(currentTime)
                let endTimeStr = formatSrtTime(currentTime + dur)
                let textToDisplay = (!scene.characterName.isEmpty && !rawText.contains(scene.characterName)) ? "\(scene.characterName): \(rawText)" : rawText

                srtContent += "\(srtIndex)\n"
                srtContent += "\(startTimeStr) --> \(endTimeStr)\n"
                srtContent += "\(textToDisplay)\n\n"
                srtIndex += 1
            }
            currentTime += dur
        }

        try srtContent.write(to: outputURL, atomically: true, encoding: .utf8)
    }
}
