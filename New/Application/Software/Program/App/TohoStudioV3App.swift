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
            RootViewV3(initialDestination: nil)
        }
        .commands {
            TohoStudioV3MenuCommands()
        }

        WindowGroup(
            "Toho-Studio \(V3StudioCoordinator.displayVersion)",
            id: V3WindowID.moduleWorkspace,
            for: V3WindowLaunchRequest.self
        ) { $request in
            RootViewV3(initialDestination: request?.destination)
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
        let workspaceSession = V3WorkspaceSession(initialDestination: nil)
        workspaceSession.openInTab(.movieMaker)
        workspaceSession.openInTab(.soundMaker)
        assert(workspaceSession.tabs.count == 2, "Workspace session must support multiple tabs")
        var popOutCaptured: V3WindowLaunchRequest? = nil
        let prevOpenWindowHandler = V3StudioCoordinator.shared.openWindowHandler
        V3StudioCoordinator.shared.openWindowHandler = { popOutCaptured = $0 }
        V3StudioCoordinator.shared.popOutTab(workspaceSession.selectedTabID, from: workspaceSession)
        V3StudioCoordinator.shared.openWindowHandler = prevOpenWindowHandler
        assert(popOutCaptured?.destination == .soundMaker, "Pop-out must launch independent window request")
        assert(workspaceSession.tabs.count == 1, "Popped-out tab must be removed from source window")
        print("ALL TOHO-STUDIO \(V3StudioCoordinator.displayVersion.uppercased()) SELF-TESTS PASSED!")
    }
}

public final class TohoStudioV3AppDelegate: NSObject, NSApplicationDelegate {
    private static let sharedTabbingIdentifier = NSWindow.TabbingIdentifier("TohoStudioV3Workspace")
    private var windowTabbingObservers: [NSObjectProtocol] = []

    private func applySharedWindowTabbing(to window: NSWindow) {
        guard !(window is NSPanel), window.sheetParent == nil else { return }
        if window.tabbingIdentifier != Self.sharedTabbingIdentifier {
            window.tabbingIdentifier = Self.sharedTabbingIdentifier
        }
        if window.tabbingMode != .preferred {
            window.tabbingMode = .preferred
        }
    }

    public func applicationDidFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = true
        for window in NSApplication.shared.windows {
            applySharedWindowTabbing(to: window)
        }
        let center = NotificationCenter.default
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.didBecomeMainNotification] {
            let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                if let window = note.object as? NSWindow {
                    self?.applySharedWindowTabbing(to: window)
                }
            }
            windowTabbingObservers.append(token)
        }
        if let appIcon = AppLogoView.loadOfficialLogoImage() {
            NSApplication.shared.applicationIconImage = appIcon
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    public func applicationWillTerminate(_ notification: Notification) {
        for token in windowTabbingObservers {
            NotificationCenter.default.removeObserver(token)
        }
        windowTabbingObservers.removeAll()
        // Sync Optional Ad counts & daily telemetry on exit (main.key Slide 112)
        OptionalAdEngine.shared.syncCountsToVirtualLinux()
        ResourceIntegrityProtectionService.shared.recordProgramExecution(
            module: "TohoStudioV3",
            action: "AppTerminate",
            outcome: "GracefulExit"
        )
    }
}
