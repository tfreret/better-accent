import SwiftUI

struct OnboardingView: View {
    var onDone: () -> Void

    @State private var hasAccessibility = PermissionsChecker.hasAccessibility
    @State private var hasInputMonitoring = PermissionsChecker.hasInputMonitoring
    @State private var pressAndHoldEnabled = PermissionsChecker.pressAndHoldEnabled

    private let pollTimer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Welcome to BetterAccent")
                    .font(.title2).bold()
                Text("Hold a letter (e, a, i, o, u, c, y), tap Space for a popup of accent options, tap Space again to cycle, release to commit. Three things need to be set up first.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            StatusRow(
                title: "Accessibility",
                detail: "Lets BetterAccent intercept and adjust keystrokes.",
                isDone: hasAccessibility,
                actionTitle: "Open Settings"
            ) {
                PermissionsChecker.requestAccessibility()
                PermissionsChecker.openAccessibilitySettings()
            }

            StatusRow(
                title: "Input Monitoring",
                detail: "A separate permission macOS requires to actually receive key events.",
                isDone: hasInputMonitoring,
                actionTitle: "Open Settings"
            ) {
                PermissionsChecker.requestInputMonitoring()
                PermissionsChecker.openInputMonitoringSettings()
            }

            StatusRow(
                title: "Press-and-Hold accent menu",
                detail: "macOS's own hold-for-accent popup should be off, or it can pop up on its own while you're holding a letter.",
                isDone: !pressAndHoldEnabled,
                actionTitle: "Disable it"
            ) {
                PermissionsChecker.disablePressAndHold()
                pressAndHoldEnabled = PermissionsChecker.pressAndHoldEnabled
            }

            HStack {
                Spacer()
                Button("Get Started") {
                    Preferences.shared.hasCompletedOnboarding = true
                    onDone()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 460)
        .onReceive(pollTimer) { _ in
            hasAccessibility = PermissionsChecker.hasAccessibility
            hasInputMonitoring = PermissionsChecker.hasInputMonitoring
            pressAndHoldEnabled = PermissionsChecker.pressAndHoldEnabled
        }
    }
}

private struct StatusRow: View {
    let title: String
    let detail: String
    let isDone: Bool
    let actionTitle: String
    let action: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(isDone ? .green : .secondary)
                .font(.title3)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if !isDone {
                Button(actionTitle, action: action)
            }
        }
    }
}
