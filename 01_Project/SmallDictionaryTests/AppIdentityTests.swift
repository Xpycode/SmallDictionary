import XCTest
@testable import SmallDictionaryTestSupport

final class AppIdentityTests: XCTestCase {
    func testVersionIncludesBuildWhenAvailable() {
        XCTAssertEqual(AppIdentity.versionLabel(version: "1.1.0", build: "1100"), "Version 1.1.0 (build 1100)")
        XCTAssertEqual(AppIdentity.versionLabel(version: "1.0", build: nil), "Version 1.0")
        XCTAssertEqual(AppIdentity.versionLabel(version: nil, build: "7"), "Build 7")
    }
}
