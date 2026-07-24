import Cocoa
import IOKit.hid

/// Everything that needs to be true system-side for BetterAccent to work, and the
/// actions to fix each one. Shared by the onboarding window and the menu bar's own
/// startup check so there's one place that knows what "working" means.
enum PermissionsChecker {
    static var hasAccessibility: Bool {
        AXIsProcessTrusted()
    }

    static var hasInputMonitoring: Bool {
        IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted
    }

    /// NSUserDefaults searches NSGlobalDomain when a key isn't set in the app's own
    /// domain, so this reads the real system-wide value without shelling out.
    static var pressAndHoldEnabled: Bool {
        UserDefaults.standard.bool(forKey: "ApplePressAndHoldEnabled")
    }

    static func requestAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        _ = AXIsProcessTrustedWithOptions(options as CFDictionary)
    }

    static func requestInputMonitoring() {
        IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
    }

    static func openAccessibilitySettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    static func openInputMonitoringSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!)
    }

    static func openKeyboardSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.keyboard")!)
    }

    /// Writing to NSGlobalDomain requires the `defaults` CLI — UserDefaults.set() only
    /// ever writes to this app's own domain, not the global one.
    static func disablePressAndHold() {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
        task.arguments = ["write", "-g", "ApplePressAndHoldEnabled", "-bool", "false"]
        try? task.run()
    }
}
