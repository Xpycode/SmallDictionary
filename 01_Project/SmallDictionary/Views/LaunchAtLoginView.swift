import AppKit
import SwiftUI

struct LaunchAtLoginView: View {
    let service: LaunchAtLogin
    @State private var model = LaunchAtLoginModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            LoginCheckbox(
                isChecked: model.status?.isChecked == true,
                canChange: model.canChange
            ) { enabled in
                model.setEnabled(enabled, using: service)
            }
            .fixedSize()

            if let message = model.status?.message {
                Text(verbatim: message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 20)
            }
        }
        .onAppear { model.refresh(using: service) }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.refresh(using: service)
        }
    }
}

@MainActor
@Observable
final class LaunchAtLoginModel {
    private(set) var status: LaunchAtLogin.State?
    private var isChanging = false
    @ObservationIgnored private(set) var task: Task<Void, Never>?

    var canChange: Bool { status?.canChange == true && !isChanging }

    func refresh(using service: LaunchAtLogin) {
        // A change already reads back the system status, including any approval or failure message.
        guard !isChanging else { return }
        task?.cancel()
        task = Task {
            let current = await service.state()
            guard !Task.isCancelled else { return }
            status = current
        }
    }

    func setEnabled(_ enabled: Bool, using service: LaunchAtLogin) {
        guard canChange else { return }
        task?.cancel()
        isChanging = true
        task = Task {
            status = await service.setEnabled(enabled)
            isChanging = false
        }
    }
}

private struct LoginCheckbox: NSViewRepresentable {
    let isChecked: Bool
    let canChange: Bool
    let onChange: (Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSButton {
        NSButton(checkboxWithTitle: "Launch at Login", target: context.coordinator,
                 action: #selector(Coordinator.toggled(_:)))
    }

    func updateNSView(_ button: NSButton, context: Context) {
        button.state = isChecked ? .on : .off
        button.isEnabled = canChange
        context.coordinator.onChange = onChange
    }

    @MainActor
    final class Coordinator: NSObject {
        var onChange: ((Bool) -> Void)?

        @objc func toggled(_ button: NSButton) {
            let enabled = button.state == .on
            // AppKit flips the check before sending the action. Wait for macOS to confirm it.
            button.state = enabled ? .off : .on
            onChange?(enabled)
        }
    }
}
