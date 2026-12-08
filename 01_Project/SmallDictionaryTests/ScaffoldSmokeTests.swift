import XCTest

/// Wave 1 scaffold smoke test: proves the unit-test bundle builds, links against
/// the SmallDictionaryTestSupport framework and `xcodebuild test` executes.
/// Superseded by real wave 2/3 test suites.
final class ScaffoldSmokeTests: XCTestCase {
    func testScaffoldLinksAndRuns() {
        XCTAssertTrue(true, "Build-system smoke: test bundle linked and executed.")
    }
}
