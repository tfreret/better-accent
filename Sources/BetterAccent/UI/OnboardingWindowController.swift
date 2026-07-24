import Cocoa
import SwiftUI

final class OnboardingWindowController: NSWindowController {
    convenience init(onDone: @escaping () -> Void) {
        let view = OnboardingView(onDone: onDone)
        let hosting = NSHostingController(rootView: view)
        let window = NSWindow(contentViewController: hosting)
        window.title = "Welcome to BetterAccent"
        window.styleMask = [.titled, .closable]
        window.center()
        self.init(window: window)
    }
}
