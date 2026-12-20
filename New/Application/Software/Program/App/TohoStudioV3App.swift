import Foundation
import SwiftUI
import AppKit
import TohoCore

@main
public struct TohoStudioV3App: App {
    @NSApplicationDelegateAdaptor(TohoStudioV3AppDelegate.self) var appDelegate

    public init() {
        NSApplication.shared.setActivationPolicy(.regular)

        if CommandLine.arguments.contains("--test-v3-all") {
            Self.runV3SelfTests()
            exit(0)
        }
    }

    public var body: some Scene {
        WindowGroup("Toho-Studio \(V3StudioCoordinator.displayVersion)") {
            RootViewV3()
        }
        .commands {
            TohoStudioV3MenuCommands()
        }
    }

    public static func runV3SelfTests() {
        print("=== Toho-Studio \(V3StudioCoordinator.displayVersion) Self-Tests ===")
        assert(V3AppDestination.baseSoftwares.count == 6, "Must have exactly 6 base software modules")
        assert(V3AppDestination.miniApps.count == 10, "Must have exactly 10 MiniApps")
        assert(PaidEntitlementEngine.adsFreePriceJPY(product: .bundle3, unit: .month, quantity: 1) == 100000)
        assert(PaidEntitlementEngine.cloudPriceJPY(product: .both, unit: .month, quantity: 1) == 8000)
        assert(PaidEntitlementEngine.aiTrialAdSeconds(planId: "free", promptIndex: 1) == 10)
        assert(PaidEntitlementEngine.aiTrialAdSeconds(planId: "free", promptIndex: 10) == 40)
        assert(PaidEntitlementEngine.aiTrialAdSeconds(planId: "free", promptIndex: 100) == 90)
        assert(NanndemoyaDomain.isAllowedEmail("makishi.shizuya.01@nanndemoya.net"))
        assert(!NanndemoyaDomain.isAllowedEmail("external@gmail.com"))
        print("ALL TOHO-STUDIO \(V3StudioCoordinator.displayVersion.uppercased()) SELF-TESTS PASSED!")
    }
}

public final class TohoStudioV3AppDelegate: NSObject, NSApplicationDelegate {
    public func applicationDidFinishLaunching(_ notification: Notification) {
        if let appIcon = AppLogoView.loadOfficialLogoImage() {
            NSApplication.shared.applicationIconImage = appIcon
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    public func applicationWillTerminate(_ notification: Notification) {
        // Sync Optional Ad counts & daily telemetry on exit (main.key Slide 112)
        OptionalAdEngine.shared.syncCountsToVirtualLinux()
        ResourceIntegrityProtectionService.shared.recordProgramExecution(
            module: "TohoStudioV3",
            action: "AppTerminate",
            outcome: "GracefulExit"
        )
    }
}
