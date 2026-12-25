import XCTest
@testable import SmallDictionaryTestSupport

final class MatchRangesTests: XCTestCase {
    func testExactVariantsAndTrimmedInput() {
        XCTAssertEqual(MatchRanges.utf16Range(in: "Straße", query: " strasse\n"),
                       NSRange(location: 0, length: 6))
        for query in ["ueber", "uber", "ÜBER"] {
            XCTAssertEqual(MatchRanges.utf16Range(in: "über", query: query),
                           NSRange(location: 0, length: 4))
        }
    }

    func testMatchTierThenVariantOrder() {
        XCTAssertEqual(MatchRanges.utf16Range(in: "über-ueber", query: "ueber"),
                       NSRange(location: 0, length: 4))
        XCTAssertEqual(MatchRanges.utf16Range(in: "queueing", query: "queue"),
                       NSRange(location: 0, length: 5))
        XCTAssertEqual(MatchRanges.utf16Range(in: "Bauernhaus", query: "ue"),
                       NSRange(location: 2, length: 2))
        XCTAssertEqual(MatchRanges.utf16Range(in: "haha", query: "ha"),
                       NSRange(location: 0, length: 2))
    }

    func testExpansionRequiresBothBoundaries() {
        XCTAssertEqual(MatchRanges.utf16Range(in: "Straße", query: "ss"),
                       NSRange(location: 4, length: 1))
        XCTAssertNil(MatchRanges.utf16Range(in: "Straße", query: "stras"))
        XCTAssertNil(MatchRanges.utf16Range(in: "Straße", query: "se"))
        XCTAssertNil(MatchRanges.utf16Range(in: "Œuvre", query: "o"))
    }

    func testOriginalUTF16OffsetsAndLiteralPunctuation() {
        XCTAssertEqual(MatchRanges.utf16Range(in: "📚Cafe\u{301}!", query: "fé"),
                       NSRange(location: 4, length: 3))
        XCTAssertEqual(MatchRanges.utf16Range(in: "a%_-b", query: "%_-"),
                       NSRange(location: 1, length: 3))
        XCTAssertNil(MatchRanges.utf16Range(in: "abc", query: "%"))
    }

    func testInvisibleCharactersPreserveSourceOffsets() {
        XCTAssertEqual(MatchRanges.utf16Range(in: "\u{FEFF}Zu\u{AD}hause\u{200E}", query: "zuhause"),
                       NSRange(location: 1, length: 8))
        XCTAssertEqual(MatchRanges.utf16Range(in: "nach\u{A0}Hause", query: "nach haus"),
                       NSRange(location: 0, length: 9))
    }

    func testEmptyMissingAndAmbiguousSpansStayPlain() {
        for query in ["", " \t\n", "\u{AD}", "xyz", "ana"] {
            XCTAssertNil(MatchRanges.utf16Range(in: "banana", query: query))
        }
        XCTAssertNil(MatchRanges.utf16Range(in: "", query: "a"))
    }
}
