import Cocoa

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private var eventTap: EventTap?
    private var engine: AccentEngine?
    private let overlay = OverlayController()
    private var onboardingWindow: OnboardingWindowController?
    private var settingsWindow: SettingsWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        log.notice("launching, pid=\(ProcessInfo.processInfo.processIdentifier)")
        #endif
        setupStatusItem()
        setupEngine()

        let missingPermissions = !PermissionsChecker.hasAccessibility || !PermissionsChecker.hasInputMonitoring
        if !Preferences.shared.hasCompletedOnboarding || missingPermissions {
            showOnboarding()
        }

        requestPermissionsOnceThenPoll()
    }

    /// CGEventTap needs BOTH Accessibility (to consume/modify events) and the separate
    /// Input Monitoring permission (to receive raw key events at all) — tapCreate can
    /// succeed (non-nil) while Input Monitoring is missing, and the callback simply never
    /// fires. Both must be checked independently.
    ///
    /// The *prompting* variants of these checks must only be called once: if the OS hasn't
    /// yet re-read a permission the user just granted in System Settings (it often only
    /// picks it up on next launch), calling the prompting APIs again just re-shows the
    /// system dialog — repeatedly, if done on a timer. So we prompt once here, then fall
    /// back to silent, non-prompting polling. (The onboarding window has its own buttons
    /// that call these directly, so this is really just the "didn't open onboarding" path.)
    private func requestPermissionsOnceThenPoll() {
        let hasAccessibility = PermissionsChecker.hasAccessibility
        let hasInputMonitoring = PermissionsChecker.hasInputMonitoring
        #if DEBUG
        log.notice("initial permissions: accessibility=\(hasAccessibility) inputMonitoring=\(hasInputMonitoring)")
        #endif

        if hasAccessibility && hasInputMonitoring {
            startEventTap()
            return
        }

        // Firing both system consent prompts back-to-back is unreliable — macOS only
        // surfaces one and silently drops the other. Space them out.
        if !hasInputMonitoring {
            PermissionsChecker.requestInputMonitoring()
        }
        if !hasAccessibility {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                PermissionsChecker.requestAccessibility()
            }
        }

        pollPermissionsSilently()
    }

    private func pollPermissionsSilently() {
        if PermissionsChecker.hasAccessibility && PermissionsChecker.hasInputMonitoring {
            #if DEBUG
            log.notice("permissions granted, starting tap")
            #endif
            startEventTap()
            return
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            self?.pollPermissionsSilently()
        }
    }

    private func setupEngine() {
        let engine = AccentEngine()
        engine.overlay = overlay
        self.engine = engine
    }

    private func startEventTap() {
        guard eventTap == nil, let engine else { return }
        let tap = EventTap { [weak engine] event, type in
            guard let engine else { return false }
            guard !event.isBetterAccentSynthesized else { return false }
            switch type {
            case .keyDown: return engine.handleKeyDown(event)
            case .keyUp: return engine.handleKeyUp(event)
            default: return false
            }
        }
        if tap.start() {
            #if DEBUG
            log.notice("event tap started")
            #endif
            eventTap = tap
            updateStatusItemState()
        } else {
            log.error("event tap failed to start (CGEvent.tapCreate returned nil)")
        }
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "textformat", accessibilityDescription: "BetterAccent")

        let menu = NSMenu()
        let toggleItem = NSMenuItem(title: "Enabled", action: #selector(toggleEnabled), keyEquivalent: "")
        toggleItem.target = self
        toggleItem.state = .on
        menu.addItem(toggleItem)
        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let onboardingItem = NSMenuItem(title: "Setup Guide…", action: #selector(openOnboarding), keyEquivalent: "")
        onboardingItem.target = self
        menu.addItem(onboardingItem)

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit BetterAccent", action: #selector(quit), keyEquivalent: "q"))
        item.menu = menu
        statusItem = item
    }

    private func updateStatusItemState() {
        guard let menu = statusItem?.menu, let toggleItem = menu.item(withTitle: "Enabled") else { return }
        toggleItem.state = (engine?.isEnabled ?? true) ? .on : .off
    }

    @objc private func toggleEnabled() {
        guard let engine else { return }
        engine.isEnabled.toggle()
        if !engine.isEnabled { engine.reset() }
        updateStatusItemState()
    }

    private func showOnboarding() {
        NSApp.setActivationPolicy(.regular) // briefly show a Dock icon so the window can come to front
        let controller = OnboardingWindowController { [weak self] in
            self?.onboardingWindow?.close()
        }
        onboardingWindow = controller
        if let window = controller.window {
            observeClose(of: window) { [weak self] in self?.onboardingWindow = nil }
        }
        NSApp.activate(ignoringOtherApps: true)
        controller.showWindow(nil)
        controller.window?.center() // re-center now that the hosted SwiftUI content has its final size
    }

    @objc private func openOnboarding() {
        showOnboarding()
    }

    @objc private func openSettings() {
        if settingsWindow == nil {
            settingsWindow = SettingsWindowController()
            if let window = settingsWindow?.window {
                observeClose(of: window) { [weak self] in self?.settingsWindow = nil }
            }
        }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.showWindow(nil)
        settingsWindow?.window?.center()
    }

    /// However a window closes (its own close button or programmatically), forget its
    /// controller and drop back to accessory mode once no other tracked window is left open.
    private func observeClose(of window: NSWindow, clearReference: @escaping () -> Void) {
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
            clearReference()
            if self?.onboardingWindow == nil && self?.settingsWindow == nil {
                NSApp.setActivationPolicy(.accessory)
            }
        }
    }

    @objc private func quit() {
        NSApplication.shared.terminate(nil)
    }
}
