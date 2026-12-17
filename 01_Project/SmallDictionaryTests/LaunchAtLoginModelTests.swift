import ServiceManagement
import XCTest
import os
@testable import SmallDictionaryTestSupport

@MainActor
final class LaunchAtLoginModelTests: XCTestCase {
    func testRefreshTracksExternalChangesWithoutWriting() async {
        let status = OSAllocatedUnfairLock(initialState: SMAppService.Status.notRegistered)
        let service = LaunchAtLogin(backend: .init(
            status: { status.withLock { $0 } },
            setEnabled: { _ in XCTFail("Refreshing must never change login items") },
            isWritableVolume: { _ in true }
        ), bundleURL: URL(fileURLWithPath: "/Applications/æsh.app"))
        let model = LaunchAtLoginModel()
        XCTAssertFalse(model.canChange)
        model.refresh(using: service)
        await model.task?.value
        XCTAssertEqual(model.status?.isChecked, false)
        XCTAssertTrue(model.canChange)

        status.withLock { $0 = .requiresApproval }
        model.refresh(using: service)
        await model.task?.value
        XCTAssertEqual(model.status?.isChecked, true)
        XCTAssertNotNil(model.status?.message)
        XCTAssertTrue(model.canChange)
    }

    func testRefreshAndRepeatClickCannotReplaceFailedChange() async {
        let requests = OSAllocatedUnfairLock(initialState: [Bool]())
        let service = LaunchAtLogin(backend: .init(
            status: { .notRegistered },
            setEnabled: { enabled in requests.withLock { $0.append(enabled) } },
            isWritableVolume: { _ in true }
        ), bundleURL: URL(fileURLWithPath: "/Applications/æsh.app"))
        let model = LaunchAtLoginModel()
        model.refresh(using: service)
        await model.task?.value

        model.refresh(using: service)
        let oldRead = model.task
        model.setEnabled(true, using: service)
        XCTAssertFalse(model.canChange)
        model.refresh(using: service)
        model.setEnabled(true, using: service)
        await model.task?.value
        await oldRead?.value

        XCTAssertEqual(requests.withLock { $0 }, [true])
        XCTAssertEqual(model.status?.isChecked, false)
        XCTAssertNotNil(model.status?.message)
        XCTAssertTrue(model.canChange)
    }
}
