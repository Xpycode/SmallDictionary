import XCTest

final class NetworkGuardTests: XCTestCase {
    // Plan 2 (Sparkle updater) will add its single allowed file here (path relative to SmallDictionary/).
    private static let allowedFiles: Set<String> = []

    private static let plainTokens = ["URLSession", "NSURLConnection", "CFNetwork"]
    private static let importPattern = #"^\s*(@\w+\s+)*import\s+Network(\s|$)"#

    /// Returns one "file:line: token" entry per offending line and token.
    static func violations(in text: String, file: String) throws -> [String] {
        let importRegex = try NSRegularExpression(pattern: importPattern)
        var found: [String] = []
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        for (index, line) in lines.enumerated() {
            let lineText = String(line)
            for token in plainTokens where lineText.contains(token) {
                found.append("\(file):\(index + 1): \(token)")
            }
            let range = NSRange(lineText.startIndex..., in: lineText)
            if importRegex.firstMatch(in: lineText, range: range) != nil {
                found.append("\(file):\(index + 1): import Network")
            }
        }
        return found
    }

    func testAppSourcesContainNoNetworkAPIs() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("SmallDictionary")
        let enumerator = try XCTUnwrap(FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: nil))
        let rootPath = root.standardizedFileURL.path + "/"
        var scanned: [String] = []
        var failures: [String] = []
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            let path = url.standardizedFileURL.path
            let relative = path.hasPrefix(rootPath) ? String(path.dropFirst(rootPath.count)) : path
            scanned.append(relative)
            if Self.allowedFiles.contains(relative) { continue }
            let text = try String(contentsOf: url, encoding: .utf8)
            failures += try Self.violations(in: text, file: relative)
        }
        XCTAssertGreaterThan(scanned.count, 20, "Too few Swift files scanned; source folder lookup is wrong")
        XCTAssertTrue(scanned.contains("Settings/SupportLinks.swift"), "Known file missing from scan")
        XCTAssertTrue(failures.isEmpty, "Network API use found:\n" + failures.joined(separator: "\n"))
    }

    func testMatcherDetectsEachForbiddenToken() throws {
        let sample = """
        let a = URLSession.shared
        // NSURLConnection
        import Network
        @preconcurrency import Network
        let c: CFNetworkErrors
        import NetworkExtension
        """
        let found = try Self.violations(in: sample, file: "Fake.swift")
        XCTAssertEqual(found, [
            "Fake.swift:1: URLSession",
            "Fake.swift:2: NSURLConnection",
            "Fake.swift:3: import Network",
            "Fake.swift:4: import Network",
            "Fake.swift:5: CFNetwork",
        ])
        XCTAssertTrue(try Self.violations(in: "import Foundation\nlet x = 1", file: "Ok.swift").isEmpty)
    }
}
