import XCTest
@testable import TohoCore
@testable import PaidAppExtensionModule

final class TohoStudioV3Tests: XCTestCase {
    func testOfficialAppRosterCounts() {
        XCTAssertEqual(V3AppDestination.baseSoftwares.count, 6)
        XCTAssertEqual(V3AppDestination.miniApps.count, 10)
    }

    func testNanndemoyaDomainValidation() {
        XCTAssertTrue(NanndemoyaDomain.isAllowedEmail("owner@nanndemoya.net"))
        XCTAssertTrue(NanndemoyaDomain.isAllowedEmail("user@nanndemoya.online"))
        XCTAssertTrue(NanndemoyaDomain.isAllowedEmail("user@nanndemoya.site"))
        XCTAssertTrue(NanndemoyaDomain.isAllowedEmail("user@nanndemoya.jp"))
        XCTAssertTrue(NanndemoyaDomain.isAllowedEmail("user@nanndemoya.org"))
        XCTAssertFalse(NanndemoyaDomain.isAllowedEmail("user@example.com"))
    }

    func testPaidPricingTablesMatchGuideSpec() {
        XCTAssertEqual(PaidEntitlementEngine.adsFreePriceJPY(product: .processing, unit: .time, quantity: 1), 100)
        XCTAssertEqual(PaidEntitlementEngine.adsFreePriceJPY(product: .bundle3, unit: .year, quantity: 12), 7_250_000)
        XCTAssertEqual(PaidEntitlementEngine.cloudPriceJPY(product: .backup, unit: .month, quantity: 1), 4000)
        XCTAssertEqual(PaidEntitlementEngine.cloudPriceJPY(product: .both, unit: .month, quantity: 1), 8000)
        XCTAssertEqual(SuperBundleTier.allCases.count, 8)
        XCTAssertEqual(SuperBundleTier.ultimateAll.priceJPY, 118000)
        XCTAssertEqual(V3AppDestination.miniApps.last, .aquesTalk)
    }

    func testTrialAdCumulativeDurationFormula() {
        XCTAssertEqual(PaidEntitlementEngine.aiTrialAdSeconds(planId: "free", promptIndex: 1), 10)
        XCTAssertEqual(PaidEntitlementEngine.aiTrialAdSeconds(planId: "free", promptIndex: 10), 40)
        XCTAssertEqual(PaidEntitlementEngine.aiTrialAdSeconds(planId: "free", promptIndex: 100), 90)
        XCTAssertEqual(PaidEntitlementEngine.aiTrialAdSeconds(planId: "free", promptIndex: 1000), 190)
    }

    func testAppExtensionRegistrySpecs() {
        XCTAssertEqual(AppExtensionRegistry.allSpecs.count, 12)
        XCTAssertEqual(AppExtensionTargetSoftware.slidesScenarioMaker.bundlePriceJPY, 2000)
        XCTAssertEqual(AppExtensionTargetSoftware.movieMaker.bundlePriceJPY, 2500)
    }

    func testAssetStudioFolderImportPreservesHierarchyAndSkipsHidden() throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("TohoStudioFolderImportTest_\(UUID().uuidString)")
        defer { try? fm.removeItem(at: tempRoot) }

        let srcFolder = tempRoot.appendingPathComponent("ExternalPack")
        let nestedDir = srcFolder.appendingPathComponent("Reimu/Sprites")
        let destRoot = tempRoot.appendingPathComponent("AssetStudio/Asset")

        try fm.createDirectory(at: nestedDir, withIntermediateDirectories: true)
        try Data("png-data".utf8).write(to: nestedDir.appendingPathComponent("reimu_smile.png"))
        try Data("bgm-data".utf8).write(to: srcFolder.appendingPathComponent("theme.mp3"))
        try Data("hidden".utf8).write(to: srcFolder.appendingPathComponent(".DS_Store"))

        let result = AssetStudioFolderImportService.importItems(
            urls: [srcFolder],
            into: destRoot.path,
            options: AssetStudioImportOptions(conflictPolicy: .rename, skipHiddenFiles: true, preserveFolderHierarchy: true)
        )

        XCTAssertEqual(result.importedFoldersCount, 1)
        XCTAssertEqual(result.importedFilesCount, 2)
        XCTAssertEqual(result.skippedCount, 1)
        XCTAssertTrue(result.failedItems.isEmpty)
        XCTAssertEqual(result.importedRootNames, ["ExternalPack"])
        XCTAssertTrue(fm.fileExists(atPath: destRoot.appendingPathComponent("ExternalPack/theme.mp3").path))
        XCTAssertTrue(fm.fileExists(atPath: destRoot.appendingPathComponent("ExternalPack/Reimu/Sprites/reimu_smile.png").path))
        XCTAssertFalse(fm.fileExists(atPath: destRoot.appendingPathComponent("ExternalPack/.DS_Store").path))

        // Importing the same folder again with .rename should create "ExternalPack (2)"
        let second = AssetStudioFolderImportService.importItems(
            urls: [srcFolder],
            into: destRoot.path,
            options: AssetStudioImportOptions(conflictPolicy: .rename, skipHiddenFiles: true, preserveFolderHierarchy: true)
        )
        XCTAssertEqual(second.importedRootNames, ["ExternalPack (2)"])
        XCTAssertEqual(AssetStudioFolderImportService.listTopLevelFolders(in: destRoot.path), ["ExternalPack", "ExternalPack (2)"])
    }

    func testAssetStudioFolderImportBlocksSelfOrAncestorCopyAndSupportsFlatMode() throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("TohoStudioFolderImportGuard_\(UUID().uuidString)")
        defer { try? fm.removeItem(at: tempRoot) }

        let destRoot = tempRoot.appendingPathComponent("AssetStudio/Asset")
        try fm.createDirectory(at: destRoot, withIntermediateDirectories: true)

        // Ancestor directory must be rejected to prevent infinite recursion
        let guardResult = AssetStudioFolderImportService.importItems(urls: [tempRoot], into: destRoot.path)
        XCTAssertEqual(guardResult.importedFilesCount, 0)
        XCTAssertEqual(guardResult.failedItems.count, 1)

        // Flattened mode copies nested files directly into destRoot
        let srcFolder = tempRoot.appendingPathComponent("FlatSource")
        let sub = srcFolder.appendingPathComponent("Nested")
        try fm.createDirectory(at: sub, withIntermediateDirectories: true)
        try Data("hello".utf8).write(to: sub.appendingPathComponent("note.txt"))

        let flatResult = AssetStudioFolderImportService.importItems(
            urls: [srcFolder],
            into: destRoot.path,
            options: AssetStudioImportOptions(conflictPolicy: .overwrite, skipHiddenFiles: true, preserveFolderHierarchy: false)
        )
        XCTAssertEqual(flatResult.importedFilesCount, 1)
        XCTAssertTrue(fm.fileExists(atPath: destRoot.appendingPathComponent("note.txt").path))
    }

    func testWritablePathDetectionAndFallback() {
        let fm = FileManager.default
        let writableTemp = fm.temporaryDirectory.appendingPathComponent("TohoStudioWritableCheck_\(UUID().uuidString)/Nested/Asset").path
        XCTAssertTrue(TohoStudioV3Paths.isPathWritable(writableTemp))
        XCTAssertTrue(TohoStudioV3Paths.isPathWritable(TohoStudioV3Paths.fallbackApplicationRoot))

        // Unmounted /Volumes path should not be considered writable on standard non-root macOS environments
        if !fm.fileExists(atPath: "/Volumes/NonExistentTohoTestVolume") && !fm.isWritableFile(atPath: "/Volumes") {
            XCTAssertFalse(TohoStudioV3Paths.isPathWritable("/Volumes/NonExistentTohoTestVolume/TohoStudio/New/Application/Software/AssetStudio/Asset"))
        }
    }

    func testKeynoteExtractorScriptResolution() {
        let scriptPath = SlideRecognitionService.shared.resolveExtractorScriptPath()
        XCTAssertTrue(scriptPath.hasSuffix("keynote_extractor.py"))
        XCTAssertTrue(
            FileManager.default.fileExists(atPath: scriptPath),
            "keynote_extractor.py must be bundled and resolvable at \(scriptPath)"
        )
    }

    func testTohoCoreResourcesSafeResolution() {
        let logoPath = TohoCoreResources.path(forResource: "app_logo", ofType: "png", inDirectory: "Resources")
        XCTAssertNotNil(logoPath, "app_logo.png must be resolvable via TohoCoreResources without Bundle.module")
        if let logoPath {
            XCTAssertTrue(FileManager.default.fileExists(atPath: logoPath))
        }
        let extractorPath = TohoCoreResources.path(forResource: "keynote_extractor", ofType: "py", inDirectory: "Resources")
        XCTAssertNotNil(extractorPath, "keynote_extractor.py must be resolvable via TohoCoreResources without Bundle.module")
        if let extractorPath {
            XCTAssertTrue(FileManager.default.fileExists(atPath: extractorPath))
        }
    }

    func testMainMdEditFileExtensionsAndSaveToAssetStudioProjectDir() throws {
        XCTAssertEqual(SoftwareModule.movieMaker.projectExtension, "tsmm")
        XCTAssertEqual(SoftwareModule.soundMaker.projectExtension, "tssm")
        XCTAssertEqual(SoftwareModule.characterMaker.projectExtension, "tscm")
        XCTAssertEqual(SoftwareModule.gameMaker.projectExtension, "tsgm")
        XCTAssertEqual(SoftwareModule.slideScenarioMaker.projectExtension, "tsssm")

        XCTAssertEqual(SlideRecognitionService.cleanProjectBaseName(from: "第1話.tsmm"), "第1話")
        XCTAssertEqual(SlideRecognitionService.cleanProjectBaseName(from: "シナリオ.tsssm"), "シナリオ")

        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("TohoStudioSaveTest_\(UUID().uuidString)")
        defer { try? fm.removeItem(at: tempRoot) }

        let prevRoot = TohoStudioV3Paths.shared.applicationRoot
        defer { TohoStudioV3Paths.shared.updateApplicationRoot(prevRoot) }
        TohoStudioV3Paths.shared.updateApplicationRoot(tempRoot.path)

        let saved1 = StorageManager.shared.saveProjectFile(
            module: .movieMaker,
            fileName: "テスト動画.tsmm",
            data: Data("v1".utf8)
        )
        XCTAssertTrue(saved1)
        let expectedPath = (TohoStudioV3Paths.shared.movieMakerProjectDir as NSString).appendingPathComponent("テスト動画.tsmm")
        XCTAssertTrue(fm.fileExists(atPath: expectedPath))

        // Overwriting archives the previous version in Project/Old per MaikingBook/main.md
        let saved2 = StorageManager.shared.saveProjectFile(
            module: .movieMaker,
            fileName: "テスト動画.tsmm",
            data: Data("v2".utf8)
        )
        XCTAssertTrue(saved2)
        let oldDir = TohoStudioV3Paths.shared.baseAppOldProjectDir("MovieMaker")
        let oldFiles = (try? fm.contentsOfDirectory(atPath: oldDir)) ?? []
        XCTAssertFalse(oldFiles.isEmpty, "Previous edit file must be archived into Project/Old")

        // Export path resolves to AssetStudio/AppsExport/<App>
        let exportURL = StorageManager.shared.uniqueExportFileURL(module: .soundMaker, baseName: "BGMテスト", ext: "wav")
        XCTAssertTrue(exportURL.path.contains("AssetStudio/AppsExport/SoundMaker"))
    }

    func testWorkspaceSessionMultiTabAndPopOutWindowFlow() {
        let session = V3WorkspaceSession(initialDestination: nil)
        XCTAssertEqual(session.tabs.count, 1)
        XCTAssertTrue(session.isShowingAppTop)

        // Opening first software replaces empty App Top tab
        session.openInTab(.movieMaker)
        XCTAssertEqual(session.tabs.count, 1)
        XCTAssertEqual(session.activeDestination, .movieMaker)
        XCTAssertTrue(session.windowTitle.contains("ムービーメーカー"))

        // Opening second software creates a dedicated tab so both stay open
        session.openInTab(.soundMaker)
        XCTAssertEqual(session.tabs.count, 2)
        XCTAssertEqual(session.activeDestination, .soundMaker)

        // Opening an already-open software focuses existing tab unless forceNewTab is true
        session.openInTab(.movieMaker)
        XCTAssertEqual(session.tabs.count, 2)
        XCTAssertEqual(session.activeDestination, .movieMaker)

        session.openInTab(.tohoAIStudio, forceNewTab: true)
        XCTAssertEqual(session.tabs.count, 3)
        XCTAssertEqual(session.activeDestination, .tohoAIStudio)

        // Pop-out dispatches independent window request and removes popped tab from source session
        let coordinator = V3StudioCoordinator.shared
        let prevHandler = coordinator.openWindowHandler
        defer { coordinator.openWindowHandler = prevHandler }
        var launchedRequests: [V3WindowLaunchRequest] = []
        coordinator.openWindowHandler = { req in
            launchedRequests.append(req)
        }
        coordinator.popOutTab(session.selectedTabID, from: session)
        XCTAssertEqual(launchedRequests.count, 1)
        XCTAssertEqual(launchedRequests.first?.destination, .tohoAIStudio)
        XCTAssertEqual(session.tabs.count, 2)

        // Closing all tabs returns gracefully to App Top tab
        session.closeTab(session.selectedTabID)
        session.closeTab(session.selectedTabID)
        XCTAssertEqual(session.tabs.count, 1)
        XCTAssertTrue(session.isShowingAppTop)
    }
}
