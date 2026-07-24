import Cocoa
import SwiftUI

final class SettingsWindowController: NSWindowController {
    convenience init() {
        let hosting = NSHostingController(rootView: SettingsView())
        let window = NSWindow(contentViewController: hosting)
        window.title = "BetterAccent Settings"
        window.styleMask = [.titled, .closable]
        window.center()
        self.init(window: window)
    }
}
