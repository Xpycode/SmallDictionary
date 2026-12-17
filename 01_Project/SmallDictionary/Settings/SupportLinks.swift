import AppKit
import Foundation
import Observation
import os

enum SupportDestination: Sendable, CaseIterable {
    case feedback
    case tip
    case releaseNotes
}

enum SupportLinks {
    static let host = "apps.lucesumbrarum.com"
    static let appSlug = "smalldictionary"
    static let maxVersionFieldLength = 20

    static func url(for destination: SupportDestination, version: String, build: String) -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        switch destination {
        case .feedback:
            components.path = "/feedback.html"
            var field = "\(version) (\(build))"
            if field.count > maxVersionFieldLength { field = version }
            components.queryItems = [
                URLQueryItem(name: "app", value: appSlug),
                URLQueryItem(name: "v", value: field),
            ]
        case .tip:
            components.path = "/donate.html"
            components.queryItems = [URLQueryItem(name: "app", value: appSlug)]
        case .releaseNotes:
            components.path = "/\(appSlug)/changelog.html"
        }
        guard let url = components.url else {
            preconditionFailure("Support link components must form a valid URL")
        }
        return url
    }
}

@MainActor
protocol URLOpening {
    func open(_ url: URL) -> Bool
}

@MainActor
struct WorkspaceURLOpener: URLOpening {
    nonisolated init() {}

    func open(_ url: URL) -> Bool {
        NSWorkspace.shared.open(url)
    }
}

struct SupportLinkFailure: Equatable, Sendable {
    let destination: SupportDestination
    let url: URL
}

@MainActor
@Observable
final class SupportActions {
    private(set) var failure: SupportLinkFailure?

    @ObservationIgnored private let opener: any URLOpening
    @ObservationIgnored private let version: String
    @ObservationIgnored private let build: String
    @ObservationIgnored private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "com.lucesumbrarum.SmallDictionary",
        category: "support"
    )

    var failedURL: URL? { failure?.url }

    init(opener: any URLOpening, version: String, build: String) {
        self.opener = opener
        self.version = version
        self.build = build
    }

    convenience init(opener: any URLOpening = WorkspaceURLOpener()) {
        let info = Bundle.main.infoDictionary
        self.init(
            opener: opener,
            version: info?["CFBundleShortVersionString"] as? String ?? "",
            build: info?["CFBundleVersion"] as? String ?? ""
        )
    }

    func open(_ destination: SupportDestination) {
        let url = SupportLinks.url(for: destination, version: version, build: build)
        if opener.open(url) {
            failure = nil
        } else {
            logger.error("Browser could not open support destination \(String(describing: destination), privacy: .public)")
            failure = SupportLinkFailure(destination: destination, url: url)
        }
    }

    func clearFailure() {
        failure = nil
    }
}
