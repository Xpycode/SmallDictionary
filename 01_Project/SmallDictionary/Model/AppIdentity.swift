import Foundation

enum AppIdentity {
    static let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "æsh"

    static func versionLabel(version: String?, build: String?) -> String {
        switch (version, build) {
        case let (version?, build?): "Version \(version) (build \(build))"
        case let (version?, nil): "Version \(version)"
        case let (nil, build?): "Build \(build)"
        case (nil, nil): "Version unavailable"
        }
    }
}
