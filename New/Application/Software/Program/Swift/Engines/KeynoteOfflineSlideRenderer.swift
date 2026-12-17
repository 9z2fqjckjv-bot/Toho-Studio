import Foundation
import AppKit
import CoreGraphics
import CryptoKit

/// Keynoteアプリがインストールされていない環境でも、Direct Native IWA 解析で抽出した
/// 背景・立ち絵・オブジェクト座標・テロップ・タイトル情報から高解像度スライド画像（JPEG）を
/// macOS ネイティブ CoreGraphics / AppKit のみでオフライン合成レンダリングするエンジン。
public enum KeynoteOfflineSlideRenderer {

    /// slideImagePath が未設定または実体が存在しないスライドに対して、オフライン合成画像を生成してキャッシュへ保存する。
    public static func renderMissingSlideImages(
        slides: [SlideItem],
        sourceFilePath: String,
        projectName: String
    ) -> (slides: [SlideItem], renderedCount: Int) {
        let fm = FileManager.default
        let missingIndices = slides.indices.filter { idx in
            guard let p = slides[idx].slideImagePath, !p.isEmpty else { return true }
            return !fm.fileExists(atPath: p)
        }
        guard !missingIndices.isEmpty else {
            return (slides, 0)
        }

        let cacheBase = AppState.writableCacheBaseDirectory()
        let slidesCacheRoot = (cacheBase as NSString).appendingPathComponent("keynote_slides")
        try? fm.createDirectory(atPath: slidesCacheRoot, withIntermediateDirectories: true)

        let cleanBase = SlideRecognitionService.cleanProjectBaseName(
            from: projectName.isEmpty ? sourceFilePath : projectName
        )
        let safeSlug = sanitizeSlug(cleanBase.isEmpty ? "KeynoteSlide" : cleanBase)
        let hashStr = computeSourceHash(sourceFilePath: sourceFilePath, slideCount: slides.count)
        let outputDir = (slidesCacheRoot as NSString).appendingPathComponent("\(safeSlug)_offline_\(hashStr)")
        try? fm.createDirectory(atPath: outputDir, withIntermediateDirectories: true)

        var updatedSlides = slides
        let resultsLock = NSLock()
        var renderedMap: [Int: String] = [:]

        // 並列度を適度に抑えつつ高速レンダリング（CoreGraphics / NSBitmapImageRep は各スレッド独立で安全）
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = min(4, max(1, ProcessInfo.processInfo.activeProcessorCount))

        for arrayIdx in missingIndices {
            let slide = slides[arrayIdx]
            let sIdx = slide.slideIndex > 0 ? slide.slideIndex : (arrayIdx + 1)
            let fileName = String(format: "%@_offline.%03d.jpeg", safeSlug, sIdx)
            let outPath = (outputDir as NSString).appendingPathComponent(fileName)

            if fm.fileExists(atPath: outPath),
               let attrs = try? fm.attributesOfItem(atPath: outPath),
               let fsize = attrs[.size] as? Int64, fsize > 1024 {
                resultsLock.lock()
                renderedMap[arrayIdx] = outPath
                resultsLock.unlock()
                continue
            }

            queue.addOperation {
                autoreleasepool {
                    if renderSingleSlide(slide: slide, outputPath: outPath) {
                        resultsLock.lock()
                        renderedMap[arrayIdx] = outPath
                        resultsLock.unlock()
                    }
                }
            }
        }

        queue.waitUntilAllOperationsAreFinished()

        for (arrayIdx, outPath) in renderedMap {
            updatedSlides[arrayIdx].slideImagePath = outPath
        }

        return (updatedSlides, renderedMap.count)
    }

    // MARK: - Single Slide Offline Compositor

    private static func renderSingleSlide(slide: SlideItem, outputPath: String) -> Bool {
        let pixelW = max(640, min(3840, Int(slide.slideWidth > 100 ? slide.slideWidth : 1920.0)))
        let pixelH = max(360, min(3840, Int(slide.slideHeight > 100 ? slide.slideHeight : 1080.0)))
        let canvasW = CGFloat(pixelW)
        let canvasH = CGFloat(pixelH)

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelW,
            pixelsHigh: pixelH,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            return false
        }
        rep.size = NSSize(width: canvasW, height: canvasH)

        // Keynote と同じ左上原点 (flipped: true) の描画コンテキストを構築
        guard let nsCtx = NSGraphicsContext(bitmapImageRep: rep) else {
            return false
        }
        let flippedCtx = NSGraphicsContext(cgContext: nsCtx.cgContext, flipped: true)

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = flippedCtx
        let cg = flippedCtx.cgContext
        cg.saveGState()
        // 左上原点座標系へ変換
        cg.translateBy(x: 0, y: canvasH)
        cg.scaleBy(x: 1.0, y: -1.0)
        cg.interpolationQuality = .high

        let fullRect = CGRect(x: 0, y: 0, width: canvasW, height: canvasH)

        // 1. 背景レイヤー
        drawBackgroundLayer(slide: slide, in: fullRect, cg: cg)

        // 2. オブジェクトレイヤー（小道具・枠・吹き出し・画像）
        for obj in slide.objects {
            let objRect = CGRect(
                x: CGFloat(obj.x),
                y: CGFloat(obj.y),
                width: max(CGFloat(obj.width), 16.0),
                height: max(CGFloat(obj.height), 16.0)
            )
            if let img = loadImage(path: obj.imagePath, fallbackName: obj.name, subfolder: nil) {
                drawImageAspectFit(img, in: objRect)
            }
        }

        // 3. キャラクター立ち絵レイヤー
        if let charImg = loadImage(path: slide.characterImagePath, fallbackName: slide.characterName, subfolder: "キャラクター") {
            let cx = CGFloat(slide.characterX ?? (Double(canvasW) * 0.58))
            let cy = CGFloat(slide.characterY ?? (Double(canvasH) * 0.06))
            let cw = max(CGFloat(slide.characterWidth ?? (Double(canvasW) * 0.36)), 40.0)
            let ch = max(CGFloat(slide.characterHeight ?? (Double(canvasH) * 0.88)), 40.0)
            let charRect = CGRect(x: cx, y: cy, width: cw, height: ch)

            cg.saveGState()
            cg.setShadow(offset: CGSize(width: 4, height: -4), blur: 12, color: NSColor.black.withAlphaComponent(0.35).cgColor)
            drawImageAspectFit(charImg, in: charRect)
            cg.restoreGState()
        }

        // 4. タイトル / 中扉 / テロップ テキストレイヤー
        if slide.slideType == "title" || slide.slideType == "sectionHeader" {
            drawTitleOrSectionOverlay(slide: slide, in: fullRect)
        } else {
            drawTelopOverlay(slide: slide, in: fullRect)
        }

        cg.restoreGState()
        NSGraphicsContext.restoreGraphicsState()

        guard let jpegData = rep.representation(
            using: .jpeg,
            properties: [.compressionFactor: NSNumber(value: 0.90)]
        ) else {
            return false
        }

        do {
            try jpegData.write(to: URL(fileURLWithPath: outputPath), options: .atomic)
            return true
        } catch {
            return false
        }
    }

    // MARK: - Layer Drawing Helpers

    private static func drawBackgroundLayer(slide: SlideItem, in rect: CGRect, cg: CGContext) {
        if slide.backgroundName != "単色背景",
           let bgImg = loadImage(path: slide.backgroundImagePath, fallbackName: slide.backgroundName, subfolder: "背景") {
            drawImageAspectFill(bgImg, in: rect)
            return
        }

        // 背景画像がない場合は Keynote 標準の黒／ダークネイビー背景を描画
        let topColor: NSColor
        let bottomColor: NSColor
        if slide.slideType == "sectionHeader" {
            topColor = NSColor(calibratedRed: 0.06, green: 0.11, blue: 0.24, alpha: 1.0)
            bottomColor = NSColor(calibratedRed: 0.02, green: 0.04, blue: 0.12, alpha: 1.0)
        } else if slide.slideType == "title" {
            topColor = NSColor(calibratedRed: 0.08, green: 0.08, blue: 0.14, alpha: 1.0)
            bottomColor = NSColor(calibratedRed: 0.02, green: 0.02, blue: 0.05, alpha: 1.0)
        } else {
            topColor = NSColor(calibratedRed: 0.05, green: 0.06, blue: 0.09, alpha: 1.0)
            bottomColor = NSColor(calibratedRed: 0.01, green: 0.02, blue: 0.03, alpha: 1.0)
        }

        if let gradient = NSGradient(starting: topColor, ending: bottomColor) {
            gradient.draw(in: rect, angle: 90.0)
        } else {
            cg.setFillColor(NSColor.black.cgColor)
            cg.fill(rect)
        }
    }

    private static func drawTitleOrSectionOverlay(slide: SlideItem, in rect: CGRect) {
        let heading = slide.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let subText = (slide.displayTelop.isEmpty ? slide.telop : slide.displayTelop)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !heading.isEmpty || !subText.isEmpty else { return }

        let mainText = heading.isEmpty ? subText : heading
        let showSub = !heading.isEmpty && !subText.isEmpty && subText != heading
        let fontSize = max(36.0, min(86.0, rect.height * 0.068))
        let font = japaneseFont(size: fontSize, bold: true)

        let para = NSMutableParagraphStyle()
        para.alignment = .center
        para.lineBreakMode = .byWordWrapping
        para.lineSpacing = fontSize * 0.16

        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.85)
        shadow.shadowOffset = NSSize(width: 0, height: -4)
        shadow.shadowBlurRadius = 14

        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.white,
            .paragraphStyle: para,
            .shadow: shadow,
            .strokeColor: NSColor.black.withAlphaComponent(0.65),
            .strokeWidth: NSNumber(value: -2.5)
        ]

        let subFontSize = max(24.0, min(46.0, rect.height * 0.036))
        let subAttrs: [NSAttributedString.Key: Any] = [
            .font: japaneseFont(size: subFontSize, bold: false),
            .foregroundColor: NSColor(calibratedWhite: 0.94, alpha: 0.96),
            .paragraphStyle: para,
            .shadow: shadow
        ]

        let textBoxW = rect.width * 0.84
        let mainBounding = (mainText as NSString).boundingRect(
            with: NSSize(width: textBoxW, height: rect.height * 0.42),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: attrs
        )
        let subBounding = showSub ? (subText as NSString).boundingRect(
            with: NSSize(width: textBoxW, height: rect.height * 0.28),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: subAttrs
        ) : .zero

        let spacing: CGFloat = showSub ? 28.0 : 0.0
        let totalTextH = mainBounding.height + spacing + subBounding.height
        let bandH = min(rect.height * 0.78, totalTextH + 96.0)
        let bandRect = CGRect(
            x: rect.width * 0.05,
            y: (rect.height - bandH) * 0.5,
            width: rect.width * 0.90,
            height: bandH
        )
        let bgPath = NSBezierPath(roundedRect: bandRect, xRadius: 20, yRadius: 20)
        NSColor.black.withAlphaComponent(0.58).setFill()
        bgPath.fill()
        NSColor.white.withAlphaComponent(0.20).setStroke()
        bgPath.lineWidth = 2.0
        bgPath.stroke()

        let startY = bandRect.midY - totalTextH * 0.5
        let mainDrawRect = CGRect(
            x: (rect.width - textBoxW) * 0.5,
            y: startY,
            width: textBoxW,
            height: mainBounding.height + 12.0
        )
        (mainText as NSString).draw(with: mainDrawRect, options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attrs)

        if showSub {
            let subDrawRect = CGRect(
                x: (rect.width - textBoxW) * 0.5,
                y: startY + mainBounding.height + spacing,
                width: textBoxW,
                height: subBounding.height + 12.0
            )
            (subText as NSString).draw(with: subDrawRect, options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: subAttrs)
        }
    }

    private static func drawTelopOverlay(slide: SlideItem, in rect: CGRect) {
        let displayText = (slide.displayTelop.isEmpty ? slide.telop : slide.displayTelop)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !displayText.isEmpty else { return }

        let defaultH = rect.height * 0.21
        let defaultY = rect.height - defaultH - (rect.height * 0.03)
        let boxX = CGFloat(slide.telopX ?? Double(rect.width * 0.03))
        let boxW = CGFloat(slide.telopWidth ?? Double(rect.width * 0.94))
        let boxH = max(CGFloat(slide.telopHeight ?? Double(defaultH)), rect.height * 0.16)
        let boxY = min(rect.height - boxH - 12.0, CGFloat(slide.telopY ?? Double(defaultY)))

        let clampedX = max(16.0, min(rect.width - 120.0, boxX))
        let clampedW = min(rect.width - clampedX - 16.0, max(rect.width * 0.5, boxW))
        let telopRect = CGRect(x: clampedX, y: max(16.0, boxY), width: clampedW, height: boxH)

        // テロップ背景帯
        let boxPath = NSBezierPath(roundedRect: telopRect, xRadius: 16, yRadius: 16)
        NSColor.black.withAlphaComponent(0.76).setFill()
        boxPath.fill()
        NSColor.white.withAlphaComponent(0.28).setStroke()
        boxPath.lineWidth = 2.5
        boxPath.stroke()

        let padX: CGFloat = max(24.0, rect.width * 0.022)
        let padY: CGFloat = max(16.0, rect.height * 0.018)
        var textTopY = telopRect.minY + padY

        // 話者名ラベル
        let speaker = slide.characterName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !speaker.isEmpty && speaker != "ナレーション" {
            let spkFontSize = max(22.0, min(42.0, rect.height * 0.034))
            let spkAttrs: [NSAttributedString.Key: Any] = [
                .font: japaneseFont(size: spkFontSize, bold: true),
                .foregroundColor: NSColor(calibratedRed: 1.0, green: 0.88, blue: 0.28, alpha: 1.0)
            ]
            let spkLabel = "【\(speaker)】"
            let spkRect = CGRect(
                x: telopRect.minX + padX,
                y: textTopY,
                width: telopRect.width - padX * 2.0,
                height: spkFontSize + 10.0
            )
            (spkLabel as NSString).draw(in: spkRect, withAttributes: spkAttrs)
            textTopY += spkFontSize + 12.0
        }

        // セリフ本文
        let bodyFontSize = max(26.0, min(52.0, rect.height * 0.042))
        let para = NSMutableParagraphStyle()
        para.alignment = .left
        para.lineBreakMode = .byWordWrapping
        para.lineSpacing = bodyFontSize * 0.16

        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.9)
        shadow.shadowOffset = NSSize(width: 0, height: -2)
        shadow.shadowBlurRadius = 6

        let bodyAttrs: [NSAttributedString.Key: Any] = [
            .font: japaneseFont(size: bodyFontSize, bold: true),
            .foregroundColor: NSColor.white,
            .paragraphStyle: para,
            .shadow: shadow
        ]

        let bodyRect = CGRect(
            x: telopRect.minX + padX,
            y: textTopY,
            width: telopRect.width - padX * 2.0,
            height: max(40.0, telopRect.maxY - textTopY - padY)
        )
        (displayText as NSString).draw(
            with: bodyRect,
            options: [.usesLineFragmentOrigin, .usesFontLeading, .truncatesLastVisibleLine],
            attributes: bodyAttrs
        )
    }

    // MARK: - Utilities

    private static func japaneseFont(size: CGFloat, bold: Bool) -> NSFont {
        let names = bold
            ? ["HiraginoSans-W6", "HiraKakuProN-W6", "HiraginoSans-W7"]
            : ["HiraginoSans-W4", "HiraKakuProN-W3"]
        for name in names {
            if let f = NSFont(name: name, size: size) {
                return f
            }
        }
        return bold ? NSFont.boldSystemFont(ofSize: size) : NSFont.systemFont(ofSize: size)
    }

    private static func drawImageAspectFill(_ image: NSImage, in targetRect: CGRect) {
        let imgSize = image.size
        guard imgSize.width > 0, imgSize.height > 0 else { return }
        let scale = max(targetRect.width / imgSize.width, targetRect.height / imgSize.height)
        let drawW = imgSize.width * scale
        let drawH = imgSize.height * scale
        let drawRect = CGRect(
            x: targetRect.midX - drawW * 0.5,
            y: targetRect.midY - drawH * 0.5,
            width: drawW,
            height: drawH
        )
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: targetRect).addClip()
        image.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0, respectFlipped: true, hints: [.interpolation: NSNumber(value: NSImageInterpolation.high.rawValue)])
        NSGraphicsContext.restoreGraphicsState()
    }

    private static func drawImageAspectFit(_ image: NSImage, in targetRect: CGRect) {
        let imgSize = image.size
        guard imgSize.width > 0, imgSize.height > 0 else { return }
        let scale = min(targetRect.width / imgSize.width, targetRect.height / imgSize.height)
        let drawW = imgSize.width * scale
        let drawH = imgSize.height * scale
        let drawRect = CGRect(
            x: targetRect.midX - drawW * 0.5,
            y: targetRect.midY - drawH * 0.5,
            width: drawW,
            height: drawH
        )
        image.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0, respectFlipped: true, hints: [.interpolation: NSNumber(value: NSImageInterpolation.high.rawValue)])
    }

    private static func loadImage(path: String?, fallbackName: String?, subfolder: String?) -> NSImage? {
        let fm = FileManager.default
        if let direct = path, !direct.isEmpty, fm.fileExists(atPath: direct) {
            if let img = NSImage(contentsOfFile: direct) {
                return img
            }
        }
        guard let name = fallbackName, !name.isEmpty, name != "単色背景", name != "ナレーション" else {
            return nil
        }

        let cleanName = name
            .replacingOccurrences(of: ".png", with: "")
            .replacingOccurrences(of: ".jpg", with: "")
            .replacingOccurrences(of: ".jpeg", with: "")

        for cacheBase in AppState.allCacheBaseDirectories() {
            let extractedDir = (cacheBase as NSString).appendingPathComponent("keynote_extracted")
            if fm.fileExists(atPath: extractedDir), let enumerator = fm.enumerator(atPath: extractedDir) {
                for case let file as String in enumerator {
                    if file.contains(name) || (!cleanName.isEmpty && file.contains(cleanName)) {
                        let fullPath = (extractedDir as NSString).appendingPathComponent(file)
                        if let img = NSImage(contentsOfFile: fullPath) {
                            return img
                        }
                    }
                }
            }
        }

        for assetBase in AppState.allVideoAssetDirectories() {
            let searchDir = subfolder != nil ? (assetBase as NSString).appendingPathComponent(subfolder!) : assetBase
            if fm.fileExists(atPath: searchDir), let enumerator = fm.enumerator(atPath: searchDir) {
                for case let file as String in enumerator {
                    if file.contains(name) || (!cleanName.isEmpty && file.contains(cleanName)) {
                        let fullPath = (searchDir as NSString).appendingPathComponent(file)
                        if let img = NSImage(contentsOfFile: fullPath) {
                            return img
                        }
                    }
                }
            }
        }

        return nil
    }

    private static func sanitizeSlug(_ raw: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_-()（）"))
        var out = ""
        for scalar in raw.unicodeScalars {
            if allowed.contains(scalar) || scalar.value >= 0x3000 {
                out.unicodeScalars.append(scalar)
            } else {
                out.append("_")
            }
        }
        return out.isEmpty ? "KeynoteSlide" : out
    }

    private static func computeSourceHash(sourceFilePath: String, slideCount: Int) -> String {
        let fm = FileManager.default
        let attrs = try? fm.attributesOfItem(atPath: sourceFilePath)
        let mtime = (attrs?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0.0
        let size = (attrs?[.size] as? Int64) ?? 0
        let seed = "offline_v2:\(sourceFilePath):\(mtime):\(size):\(slideCount)"
        let digest = SHA256.hash(data: Data(seed.utf8))
        return digest.prefix(5).map { String(format: "%02x", $0) }.joined()
    }
}
