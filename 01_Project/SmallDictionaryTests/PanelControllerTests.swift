import XCTest
import AppKit
@testable import SmallDictionaryTestSupport

/// Wave-2 tests for `LookupPanelController`'s summon/dismiss lifecycle.
///
/// These run inside the xctest process, where `NSApp`/`NSPanel` are usable but
/// no application is running: the assertions rely on controller state and
/// `NSApp.windows`, never on key-window or activation status (the test process
/// is not frontmost, so the window server may refuse key status).
///
/// Global click-away monitors are process-global and invisible to XCTest, so
/// every test asserts the `installedClickAwayMonitors` counter returns to its
/// baseline — no monitor may outlive a controller.
@MainActor
final class PanelControllerTests: XCTestCase {

    // MARK: - Summon

    func testSummonMakesPanelVisible() {
        let controller = LookupPanelController()
        defer { controller.dismiss() }   // never leave a monitor behind
        let baseline = LookupPanelController.installedClickAwayMonitors

        XCTAssertFalse(controller.isVisible, "Panel must start hidden.")

        controller.summon()

        XCTAssertTrue(controller.isVisible, "summon() must make the panel visible.")
        XCTAssertEqual(
            LookupPanelController.installedClickAwayMonitors,
            baseline + 1,
            "A visible panel must hold exactly one global monitor."
        )

        // The panel is a real on-screen window in this process, and it is the
        // only LookupPanel instance — content is installed once at init.
        let panels = NSApp.windows.filter { $0 is LookupPanel }
        XCTAssertEqual(panels.count, 1, "summon() must not create extra panels.")
        XCTAssertTrue(panels[0].isVisible, "The owned LookupPanel must be on screen.")

        // Positioning contract: inside the visible frame of some screen, upper
        // region of it, at the fixed 480 × 320 size.
        let frame = panels[0].frame
        XCTAssertEqual(frame.width, 480, accuracy: 0.5)
        XCTAssertEqual(frame.height, 320, accuracy: 0.5)
        let screen = NSScreen.screens.first { $0.visibleFrame.intersects(frame) }
        XCTAssertNotNil(screen, "Panel must land on a screen.")
        if let screen {
            let vf = screen.visibleFrame
            XCTAssertTrue(vf.contains(frame), "Panel must be fully inside the visible frame.")
            // Top edge in the upper half of the screen (top-third anchor is 0.20).
            XCTAssertGreaterThan(frame.maxY, vf.midY, "Panel must open in the upper region of the screen.")
        }
    }

    func testSummonWhileVisibleDoesNotDuplicatePanelOrMonitor() {
        let controller = LookupPanelController()
        defer { controller.dismiss() }   // never leave a monitor behind
        let baseline = LookupPanelController.installedClickAwayMonitors

        controller.summon()
        let panelCountAfterFirst = NSApp.windows.filter { $0 is LookupPanel }.count
        let monitorsAfterFirst = LookupPanelController.installedClickAwayMonitors
        XCTAssertTrue(controller.isClickAwayMonitorInstalled, "A visible panel must have its click-away monitor.")

        controller.summon()

        XCTAssertEqual(
            NSApp.windows.filter { $0 is LookupPanel }.count,
            panelCountAfterFirst,
            "A second summon() must not create a second panel."
        )
        XCTAssertEqual(
            LookupPanelController.installedClickAwayMonitors,
            monitorsAfterFirst,
            "A second summon() must not install a second global monitor."
        )
        XCTAssertEqual(monitorsAfterFirst, baseline + 1, "Sanity: the first summon installed one monitor.")
    }

    // MARK: - Dismiss

    func testDismissHidesPanelAndFiresOnDismissExactlyOnce() {
        let controller = LookupPanelController()
        let baseline = LookupPanelController.installedClickAwayMonitors

        var dismissCount = 0
        controller.onDismiss = { dismissCount += 1 }

        controller.summon()
        controller.dismiss()

        XCTAssertFalse(controller.isVisible, "dismiss() must hide the panel.")
        XCTAssertEqual(dismissCount, 1, "dismiss() must fire onDismiss exactly once.")
        XCTAssertFalse(controller.isClickAwayMonitorInstalled, "dismiss() must remove the click-away monitor.")
        XCTAssertEqual(
            LookupPanelController.installedClickAwayMonitors,
            baseline,
            "dismiss() must restore the monitor baseline."
        )
    }

    func testDoubleDismissIsSafeAndFiresOnlyOnce() {
        let controller = LookupPanelController()
        let baseline = LookupPanelController.installedClickAwayMonitors

        var dismissCount = 0
        controller.onDismiss = { dismissCount += 1 }

        controller.summon()
        controller.dismiss()
        controller.dismiss()

        XCTAssertFalse(controller.isVisible, "Panel stays hidden after the second dismiss().")
        XCTAssertEqual(dismissCount, 1, "A redundant dismiss() must not fire onDismiss again.")
        XCTAssertEqual(
            LookupPanelController.installedClickAwayMonitors,
            baseline,
            "A redundant dismiss() must not disturb the monitor count."
        )
    }

    // MARK: - Toggle

    func testToggleAlternatesVisibility() {
        let controller = LookupPanelController()
        let baseline = LookupPanelController.installedClickAwayMonitors

        controller.toggle()
        XCTAssertTrue(controller.isVisible)
        XCTAssertEqual(LookupPanelController.installedClickAwayMonitors, baseline + 1)

        controller.toggle()
        XCTAssertFalse(controller.isVisible)
        XCTAssertEqual(LookupPanelController.installedClickAwayMonitors, baseline)
    }

    // MARK: - Monitor lifetime

    func testDeinitRemovesGlobalMonitor() {
        let baseline = LookupPanelController.installedClickAwayMonitors

        // NOTE: no second strong local — any extra reference would keep the
        // controller alive and void the whole test.
        var controller: LookupPanelController? = LookupPanelController()
        controller?.summon()
        XCTAssertEqual(
            LookupPanelController.installedClickAwayMonitors,
            baseline + 1,
            "A visible panel must hold exactly one global monitor."
        )

        // Release the controller while its panel is still up — deinit must
        // tear the global monitor down. The teardown hops to the main actor
        // from nonisolated deinit, so spin the run loop to drain that task.
        weak var weakController = controller
        controller = nil
        XCTAssertNil(weakController, "No external reference may keep the controller alive.")
        RunLoop.main.run(until: Date().addingTimeInterval(0.25))

        XCTAssertEqual(
            LookupPanelController.installedClickAwayMonitors,
            baseline,
            "deinit must remove the still-installed global monitor."
        )

        // AppKit retains on-screen windows, so the now-orphaned panel lingers
        // in NSApp.windows even though its controller is gone. Order it out so
        // its last reference drops and later tests start from a clean slate.
        for case let panel as LookupPanel in NSApp.windows where panel.isVisible {
            panel.orderOut(nil)
        }
    }
}
