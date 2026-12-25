import ServiceManagement
import XCTest
import os
@testable import SmallDictionaryTestSupport

/// All registration and status calls stay in memory, including the denial paths.
@MainActor
final class LaunchAtLoginTests: XCTestCase {
    private final class Fake: Sendable {
        private let status: OSAllocatedUnfairLock<SMAppService.Status>
        private let requests = OSAllocatedUnfairLock(initialState: [Bool]())

        init(_ initial: SMAppService.Status) {
            status = OSAllocatedUnfairLock(initialState: initial)
        }

        var changes: [Bool] { requests.withLock { $0 } }

        func update(_ value: SMAppService.Status) {
            status.withLock { $0 = value }
        }

        func service(
            path: String = "/tmp/Build/Products/Debug/æsh.app",
            writable: Bool = true,
            afterChange: SMAppService.Status? = nil,
            fails: Bool = false
        ) -> LaunchAtLogin {
            let backend = LaunchAtLogin.Backend(
                status: { self.status.withLock { $0 } },
                setEnabled: { enabled in
                    self.requests.withLock { $0.append(enabled) }
                    self.update(afterChange ?? (enabled ? .enabled : .notRegistered))
                    if fails {
                        throw NSError(domain: "test", code: 1, userInfo: [
                            NSLocalizedDescriptionKey: "private details"
                        ])
                    }
                },
                isWritableVolume: { _ in writable }
            )
            return LaunchAtLogin(backend: backend, bundleURL: URL(fileURLWithPath: path))
        }
    }

    func testReadsExternalChangesWithoutRegistering() async {
        let fake = Fake(.notRegistered)
        let service = fake.service()
        let off = await service.state()
        XCTAssertEqual(off, .init(isChecked: false, canChange: true, message: nil))
        fake.update(.enabled)
        let on = await service.state()
        XCTAssertEqual(on, .init(isChecked: true, canChange: true, message: nil))
        XCTAssertTrue(fake.changes.isEmpty)
    }

    func testMissingRecordAllowsOnlyExplicitRegistration() async {
        let fake = Fake(.notFound)
        let service = fake.service(path: "/Applications/æsh.app")
        let initial = await service.state()
        XCTAssertEqual(initial, .init(isChecked: false, canChange: true, message: nil))
        _ = await service.setEnabled(false)
        XCTAssertTrue(fake.changes.isEmpty)
        let enabled = await service.setEnabled(true)
        XCTAssertEqual(enabled, .init(isChecked: true, canChange: true, message: nil))
        _ = await service.setEnabled(true)
        XCTAssertEqual(fake.changes, [true])
    }

    func testMissingRecordAfterAttemptNeverClaimsSuccessOrRetriesAutomatically() async {
        for fails in [false, true] {
            let fake = Fake(.notFound)
            let service = fake.service(path: "/Applications/æsh.app", afterChange: .notFound, fails: fails)
            let result = await service.setEnabled(true)
            XCTAssertFalse(result.isChecked)
            XCTAssertTrue(result.canChange)
            XCTAssertTrue(result.message?.contains("System Settings") == true)
            _ = await service.state()
            XCTAssertEqual(fake.changes, [true])
        }
    }

    func testMissingRecordStillRespectsLocationAndApproval() async {
        let fake = Fake(.notFound)
        let blocked = await fake.service(writable: false).setEnabled(true)
        XCTAssertFalse(blocked.canChange)
        XCTAssertTrue(fake.changes.isEmpty)
        let service = fake.service(path: "/Applications/æsh.app", afterChange: .requiresApproval, fails: true)
        let pending = await service.setEnabled(true)
        XCTAssertTrue(pending.isChecked)
        XCTAssertTrue(pending.message?.contains("System Settings") == true)
        XCTAssertEqual(fake.changes, [true])
    }

    func testExplicitChangesAreIdempotent() async {
        let fake = Fake(.notRegistered)
        let service = fake.service()
        let on = await service.setEnabled(true)
        _ = await service.setEnabled(true)
        let off = await service.setEnabled(false)
        _ = await service.setEnabled(false)
        XCTAssertTrue(on.isChecked)
        XCTAssertFalse(off.isChecked)
        XCTAssertEqual(fake.changes, [true, false])
    }

    func testPendingApprovalCanBeRemovedWithoutRegisteringAgain() async {
        let fake = Fake(.requiresApproval)
        let service = fake.service()
        let pending = await service.setEnabled(true)
        XCTAssertTrue(pending.isChecked)
        XCTAssertTrue(pending.canChange)
        XCTAssertTrue(pending.message?.contains("System Settings") == true)
        let off = await service.setEnabled(false)
        XCTAssertFalse(off.isChecked)
        XCTAssertNil(off.message)
        XCTAssertEqual(fake.changes, [false])
    }

    func testApprovalRequiredAfterRegistrationEvenWhenDenied() async {
        for fails in [false, true] {
            let fake = Fake(.notRegistered)
            let service = fake.service(afterChange: .requiresApproval, fails: fails)
            let pending = await service.setEnabled(true)
            XCTAssertTrue(pending.isChecked)
            XCTAssertTrue(pending.message?.contains("System Settings") == true)
            XCTAssertFalse(pending.message?.contains("private details") == true)
            XCTAssertEqual(fake.changes, [true])
        }
    }

    func testFailedChangesKeepActualStateAndOfferRecovery() async {
        for enabled in [false, true] {
            let unchanged: SMAppService.Status = enabled ? .notRegistered : .enabled
            let fake = Fake(unchanged)
            let service = fake.service(afterChange: unchanged, fails: true)
            let result = await service.setEnabled(enabled)
            XCTAssertEqual(result.isChecked, !enabled)
            XCTAssertTrue(result.canChange)
            XCTAssertNotNil(result.message)
            XCTAssertFalse(result.message?.contains("private details") == true)
            XCTAssertEqual(fake.changes, [enabled])
        }
    }

    func testUnavailableLocationsCannotChangeRegistration() async {
        let translocated = "/private/var/folders/x/AppTranslocation/y/d/æsh.app"
        for (path, writable) in [("/Volumes/Installer/æsh.app", false), (translocated, true)] {
            let fake = Fake(.notRegistered)
            let service = fake.service(path: path, writable: writable)
            let result = await service.setEnabled(true)
            XCTAssertFalse(result.canChange)
            XCTAssertTrue(result.message?.contains("Applications") == true)
            XCTAssertTrue(fake.changes.isEmpty)
        }
    }
}
