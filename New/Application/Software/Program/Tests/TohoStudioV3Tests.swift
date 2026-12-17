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
        XCTAssertEqual(SuperBundleTier.ultimateAll.priceJPY, 20000)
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
}
