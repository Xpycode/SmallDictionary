import XCTest
@testable import SmallDictionaryTestSupport

@MainActor
private final class RecordingOpener: URLOpening {
    var result = true
    private(set) var opened: [URL] = []

    func open(_ url: URL) -> Bool {
        opened.append(url)
        return result
    }
}

@MainActor
final class SupportLinksTests: XCTestCase {
    private func components(_ destination: SupportDestination, version: String = "1.1", build: String = "7") -> URLComponents {
        let url = SupportLinks.url(for: destination, version: version, build: build)
        return URLComponents(url: url, resolvingAgainstBaseURL: false)!
    }

    func testFeedbackURLHasExactHostPathAndFields() {
        let parts = components(.feedback)
        XCTAssertEqual(parts.scheme, "https")
        XCTAssertEqual(parts.host, "apps.lucesumbrarum.com")
        XCTAssertEqual(parts.path, "/feedback.html")
        XCTAssertEqual(parts.queryItems, [
            URLQueryItem(name: "app", value: "smalldictionary"),
            URLQueryItem(name: "v", value: "1.1 (7)"),
        ])
    }

    func testVersionIsPercentEncoded() {
        let url = SupportLinks.url(for: .feedback, version: "1.1", build: "7")
        XCTAssertTrue(url.absoluteString.contains("v=1.1%20(7)"), url.absoluteString)
    }

    func testLongVersionDropsBuild() {
        let parts = components(.feedback, version: "1.1.0-beta.12", build: "20261217")
        XCTAssertEqual(parts.queryItems?.last, URLQueryItem(name: "v", value: "1.1.0-beta.12"))
    }

    func testTipURLHasOnlySlug() {
        let parts = components(.tip)
        XCTAssertEqual(parts.host, "apps.lucesumbrarum.com")
        XCTAssertEqual(parts.path, "/donate.html")
        XCTAssertEqual(parts.queryItems, [URLQueryItem(name: "app", value: "smalldictionary")])
    }

    func testReleaseNotesURL() {
        let parts = components(.releaseNotes)
        XCTAssertEqual(parts.host, "apps.lucesumbrarum.com")
        XCTAssertEqual(parts.path, "/smalldictionary/changelog.html")
        XCTAssertNil(parts.queryItems)
    }

    func testOnlyAllowListedQueryItems() {
        for destination in SupportDestination.allCases {
            let names = (components(destination).queryItems ?? []).map(\.name)
            XCTAssertTrue(Set(names).isSubset(of: ["app", "v"]), "\(destination)")
            if destination != .feedback {
                XCTAssertFalse(names.contains("v"), "\(destination)")
            }
        }
    }

    func testOpenerFailureSetsRecovery() {
        let opener = RecordingOpener()
        opener.result = false
        let actions = SupportActions(opener: opener, version: "1.1", build: "7")
        actions.open(.tip)
        let expected = SupportLinks.url(for: .tip, version: "1.1", build: "7")
        XCTAssertEqual(actions.failure, SupportLinkFailure(destination: .tip, url: expected))
        XCTAssertEqual(actions.failedURL, expected)

        opener.result = true
        actions.open(.releaseNotes)
        XCTAssertNil(actions.failure)
    }

    func testNothingOpensOnInit() {
        let opener = RecordingOpener()
        let actions = SupportActions(opener: opener, version: "1.1", build: "7")
        XCTAssertTrue(opener.opened.isEmpty)
        XCTAssertNil(actions.failure)
    }
}
