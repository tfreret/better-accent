import Cocoa
import SwiftUI

/// A borderless, non-activating panel so it never steals keyboard focus from
/// whatever the user is typing into.
final class OverlayController: AccentEngineOverlay {
    private var panel: NSPanel?
    private var candidates: [Character] = []

    func showOverlay(candidates: [Character], selectedIndex: Int) {
        self.candidates = candidates
        let panel = self.panel ?? makePanel()
        self.panel = panel
        render(selectedIndex: selectedIndex)
        panel.orderFrontRegardless()
    }

    func updateOverlay(selectedIndex: Int) {
        render(selectedIndex: selectedIndex)
    }

    func hideOverlay() {
        panel?.orderOut(nil)
    }

    private func render(selectedIndex: Int) {
        guard let panel else { return }
        let view = OverlayView(candidates: candidates, selectedIndex: selectedIndex)
        let hosting = NSHostingView(rootView: view)
        let size = hosting.fittingSize
        hosting.frame = NSRect(origin: .zero, size: size)
        panel.contentView = hosting
        panel.setContentSize(size)
        if let screen = NSScreen.main {
            position(panel, on: screen)
        }
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 100, height: 52),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        // The panel itself is a plain square window; its own drop shadow doesn't follow the
        // rounded SwiftUI content inside, producing a visible mismatched double-edge. The
        // content already draws its own shadow (see OverlayView), so disable this one.
        panel.hasShadow = false
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        return panel
    }

    private func position(_ panel: NSPanel, on screen: NSScreen? = NSScreen.main) {
        guard let screen else { return }
        let screenFrame = screen.visibleFrame
        let size = panel.frame.size
        let topMargin: CGFloat = 80
        let origin = NSPoint(
            x: screenFrame.midX - size.width / 2,
            y: screenFrame.maxY - topMargin - size.height
        )
        panel.setFrameOrigin(origin)
    }
}
