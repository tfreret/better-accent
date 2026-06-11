import Cocoa
import ApplicationServices
import Carbon

struct AppConfig: Codable {
    struct Global: Codable {
        var debug: Bool
        var minHoldBeforeSpaceMs: Int
        var ui: UI
    }

    struct UI: Codable {
        var padding: Double
        var height: Double
        var cornerRadius: Double
        var maxWidth: Double
    }

    var global: Global
    var activeLanguages: [String]
    var languages: [String: [String: [String]]]

    static func defaultConfig() -> AppConfig {
        return AppConfig(
            global: Global(
                debug: false,
                minHoldBeforeSpaceMs: 50,
                ui: UI(padding: 12, height: 52, cornerRadius: 10, maxWidth: 520)
            ),
            activeLanguages: ["en"],
            languages: [
                "en": [
                    "e": ["é", "è", "ê", "ë", "ē", "ė", "ę"]
                ],
                "fr": [
                    "e": ["é", "è", "ê", "ë"],
                    "a": ["à", "â", "æ"],
                    "c": ["ç"],
                    "i": ["î", "ï"],
                    "o": ["ô", "œ"],
                    "u": ["ù", "û", "ü"],
                    "y": ["ÿ"]
                ]
            ]
        )
    }
}

final class ConfigStore {
    static let shared = ConfigStore()

    private let fileURL: URL
    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()
    private let queue = DispatchQueue(label: "BetterAccent.ConfigStore")

    private(set) var config: AppConfig

    private init() {
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        fileURL = ConfigStore.defaultConfigURL()
        config = AppConfig.defaultConfig()
        loadOrCreate()
    }

    func update(_ mutate: (inout AppConfig) -> Void) {
        queue.sync {
            var updated = config
            mutate(&updated)
            config = updated
            save()
        }
    }

    var configFileURL: URL {
        fileURL
    }

    func reload() {
        queue.sync {
            load()
        }
    }

    private func loadOrCreate() {
        if FileManager.default.fileExists(atPath: fileURL.path) {
            load()
        } else {
            save()
        }
    }

    private func load() {
        do {
            let data = try Data(contentsOf: fileURL)
            let decoded = try decoder.decode(AppConfig.self, from: data)
            config = decoded
        } catch {
            config = AppConfig.defaultConfig()
            save()
        }
    }

    private func save() {
        do {
            let data = try encoder.encode(config)
            try data.write(to: fileURL, options: [.atomic])
        } catch {
            // best-effort
        }
    }

    private static func defaultConfigURL() -> URL {
        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let dir = base.appendingPathComponent("BetterAccent", isDirectory: true)
        if !fm.fileExists(atPath: dir.path) {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir.appendingPathComponent("config.json")
    }
}

final class AccentEngine {
    static let shared = AccentEngine()

    private var config: AppConfig { ConfigStore.shared.config }
    private let popupTimeout: TimeInterval = 4.0

    private var activeKeyCode: CGKeyCode?
    private var activeLetterDown = false
    private var activeLetter: String?
    private var activeIsUppercase = false
    private var accentMode = false
    private var popupTimer: Timer?
    private var popupPanel: NSPanel?
    private var popupLabel: NSTextField?
    private var enabled = true
    private var eventTap: CFMachPort?
    private var selectedAccentIndex = 0
    private var suppressNextSpaceUp = false
    private var lastLetterDownTime: Date?
    private var currentAccents: [String] = []

    func setEnabled(_ isEnabled: Bool) {
        enabled = isEnabled
        if !enabled {
            resetState()
            hidePopup()
        }
    }

    func setEventTap(_ tap: CFMachPort) {
        eventTap = tap
    }

    func handle(eventType: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if !enabled {
            return Unmanaged.passUnretained(event)
        }

        if eventType == .tapDisabledByTimeout || eventType == .tapDisabledByUserInput {
            if let eventTap {
                CGEvent.tapEnable(tap: eventTap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        guard eventType == .keyDown || eventType == .keyUp else {
            return Unmanaged.passUnretained(event)
        }

        let keyCode = CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode))
        let characters = eventCharacters(event)

        if config.global.debug, shouldLogEvent(keyCode: keyCode, eventType: eventType, characters: characters) {
            logEvent(keyCode: keyCode, eventType: eventType, characters: characters)
        }

        if accentMode {
            if eventType == .keyDown {
                if keyCode == activeKeyCode, event.getIntegerValueField(.keyboardEventAutorepeat) == 1 {
                    return nil
                }

                if keyCode == 53 {
                    cancelAccent(insertBase: false)
                    return nil
                }

                if keyCode == 49 {
                    if event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
                        selectedAccentIndex = nextAccentIndex()
                        updatePopupText()
                    }
                    return nil
                }

                if keyCode == activeKeyCode {
                    return nil
                }

                cancelAccent(insertBase: false)
                return Unmanaged.passUnretained(event)
            }

            if eventType == .keyUp, keyCode == 49 {
                return nil
            }
        }

        if eventType == .keyDown {
            if isTargetLetter(characters) {
                activeKeyCode = keyCode
                activeLetterDown = true
                activeLetter = characters
                lastLetterDownTime = Date()
                currentAccents = accentsForActiveLetter()
                if let characters {
                    activeIsUppercase = characters == characters.uppercased() && characters != characters.lowercased()
                } else {
                    activeIsUppercase = false
                }
                return Unmanaged.passUnretained(event)
            }

            if keyCode == 49, activeLetterDown {
                if event.getIntegerValueField(.keyboardEventAutorepeat) == 1 {
                    return nil
                }
                if !meetsMinHold() {
                    return Unmanaged.passUnretained(event)
                }
                if let activeKeyCode, !CGEventSource.keyState(.combinedSessionState, key: activeKeyCode) {
                    resetState()
                    return Unmanaged.passUnretained(event)
                }
                if currentAccents.isEmpty {
                    resetState()
                    return Unmanaged.passUnretained(event)
                }
                selectedAccentIndex = 0
                showPopup()
                accentMode = true
                suppressNextSpaceUp = true
                return nil
            }

            if activeLetterDown {
                resetState()
                return Unmanaged.passUnretained(event)
            }
        }

        if eventType == .keyUp {
            if keyCode == 49, suppressNextSpaceUp {
                suppressNextSpaceUp = false
                return nil
            }
            if activeLetterDown, keyCode == activeKeyCode {
                if accentMode {
                    deletePreviousCharacter()
                    insertText(accentForIndex(selectedAccentIndex))
                    finishAccent()
                } else {
                    resetState()
                    return Unmanaged.passUnretained(event)
                }
                return nil
            }
        }

        return Unmanaged.passUnretained(event)
    }

    private func isTargetLetter(_ characters: String?) -> Bool {
        guard let characters else { return false }
        let letter = characters.lowercased()
        return accentsForLetter(letter).isEmpty == false
    }

    private func numberIndex(for char: String) -> Int? {
        guard let digit = Int(char) else { return nil }
        if digit == 0 { return nil }
        return digit - 1
    }

    private func showPopup() {
        hidePopup()

        if config.global.debug {
            log("popup.open")
        }

        let height = CGFloat(config.global.ui.height)
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 360, height: height),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .transient]

        let padding = CGFloat(config.global.ui.padding)

        let label = NSTextField(labelWithString: popupText())
        label.textColor = .white
        label.font = NSFont.systemFont(ofSize: 18, weight: .medium)
        label.alignment = .center
        label.sizeToFit()

        let labelW = label.frame.width
        let labelH = label.frame.height
        let panelW = min(labelW + padding * 2, CGFloat(config.global.ui.maxWidth))
        let cvFrame = NSRect(x: 0, y: 0, width: panelW, height: height)

        let contentView = NSView(frame: cvFrame)
        contentView.wantsLayer = true
        contentView.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.9).cgColor
        contentView.layer?.cornerRadius = CGFloat(config.global.ui.cornerRadius)
        contentView.layer?.masksToBounds = true

        let labelX = max(0, (panelW - labelW) / 2)
        let labelY = max(0, (height - labelH) / 2)
        label.frame = NSRect(x: labelX, y: labelY, width: labelW, height: labelH)
        label.autoresizingMask = [.minXMargin, .maxXMargin, .minYMargin, .maxYMargin]

        contentView.addSubview(label)
        panel.contentView = contentView
        popupLabel = label

        var pf = panel.frame
        pf.size.width = panelW
        pf.size.height = height
        panel.setFrame(pf, display: false)
        positionPopup(panel)
        panel.orderFrontRegardless()

        popupPanel = panel
        popupTimer?.invalidate()
        popupTimer = Timer.scheduledTimer(withTimeInterval: popupTimeout, repeats: false) { [weak self] _ in
            guard let self else { return }
            if self.accentMode {
                self.insertText(self.accentForIndex(self.selectedAccentIndex))
                self.finishAccent()
            } else {
                self.cancelAccent(insertBase: true)
            }
        }
    }

    private func positionPopup(_ panel: NSPanel) {
        guard let screen = NSScreen.main else { return }
        let frame = screen.visibleFrame
        let size = panel.frame.size
        let x = frame.midX - size.width / 2
        let y = frame.maxY - size.height - 8
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }

    private func popupText() -> String {
        let displayAccents = activeIsUppercase ? currentAccents.map { $0.uppercased() } : currentAccents
        let labeled = displayAccents.enumerated().map { index, value in
            if index == selectedAccentIndex {
                return "[\(value)]"
            }
            return value
        }
        return labeled.joined(separator: "  ")
    }

    private func updatePopupText() {
        popupLabel?.stringValue = popupText()
    }

    private func finishAccent() {
        if config.global.debug {
            log("accent.finish index=\(selectedAccentIndex)")
        }
        hidePopup()
        resetState()
    }

    private func cancelAccent(insertBase: Bool) {
        if config.global.debug {
            log("accent.cancel insertBase=\(insertBase)")
        }
        hidePopup()
        if insertBase, let letter = activeLetter {
            insertText(letter)
        }
        resetState()
    }

    private func hidePopup() {
        popupTimer?.invalidate()
        popupTimer = nil
        popupPanel?.orderOut(nil)
        popupPanel = nil
        popupLabel = nil
        accentMode = false
    }

    private func resetState() {
        activeKeyCode = nil
        activeLetterDown = false
        activeLetter = nil
        activeIsUppercase = false
        selectedAccentIndex = 0
        suppressNextSpaceUp = false
        lastLetterDownTime = nil
        currentAccents = []
        if config.global.debug {
            log("state.reset")
        }
    }

    private func accentForIndex(_ index: Int) -> String {
        let accent = currentAccents[index]
        return activeIsUppercase ? accent.uppercased() : accent
    }

    private func nextAccentIndex() -> Int {
        guard !currentAccents.isEmpty else { return 0 }
        return (selectedAccentIndex + 1) % currentAccents.count
    }

    private func meetsMinHold() -> Bool {
        guard let lastLetterDownTime else { return false }
        let delta = Date().timeIntervalSince(lastLetterDownTime)
        return delta * 1000 >= Double(config.global.minHoldBeforeSpaceMs)
    }

    private func accentsForActiveLetter() -> [String] {
        guard let letter = activeLetter?.lowercased() else { return [] }
        return accentsForLetter(letter)
    }

    private func accentsForLetter(_ letter: String) -> [String] {
        let language = resolvedLanguage()
        if let accents = config.languages[language]?[letter], accents.isEmpty == false {
            return accents
        }
        for lang in config.activeLanguages {
            if let accents = config.languages[lang]?[letter], accents.isEmpty == false {
                return accents
            }
        }
        return []
    }

    private func resolvedLanguage() -> String {
        let primaryCode: String? = {
            guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return nil }
            guard let langs = TISGetInputSourceProperty(source, kTISPropertyInputSourceLanguages) else { return nil }
            let langsArray = Unmanaged<CFArray>.fromOpaque(langs).takeUnretainedValue() as NSArray
            guard let first = langsArray.firstObject as? String else { return nil }
            return String(first.split(separator: "-").first ?? first.split(separator: "_").first ?? Substring(first))
        }()

        if let code = primaryCode, config.languages[code] != nil {
            return code
        }

        return config.activeLanguages.first { config.languages[$0] != nil } ?? "en"
    }

    private func insertText(_ text: String) {
        let source = CGEventSource(stateID: .combinedSessionState)
        let keyDown = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true)
        let keyUp = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false)
        let utf16 = Array(text.utf16)
        keyDown?.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: utf16)
        keyUp?.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: utf16)
        keyDown?.post(tap: .cghidEventTap)
        keyUp?.post(tap: .cghidEventTap)
    }

    private func deletePreviousCharacter() {
        let source = CGEventSource(stateID: .combinedSessionState)
        let keyDown = CGEvent(keyboardEventSource: source, virtualKey: 51, keyDown: true)
        let keyUp = CGEvent(keyboardEventSource: source, virtualKey: 51, keyDown: false)
        keyDown?.post(tap: .cghidEventTap)
        keyUp?.post(tap: .cghidEventTap)
    }

    private func eventCharacters(_ event: CGEvent) -> String? {
        var length = 0
        var buffer = [UniChar](repeating: 0, count: 4)
        event.keyboardGetUnicodeString(maxStringLength: 4, actualStringLength: &length, unicodeString: &buffer)
        if length == 0 { return nil }
        return String(utf16CodeUnits: buffer, count: length)
    }

    private func shouldLogEvent(keyCode: CGKeyCode, eventType: CGEventType, characters: String?) -> Bool {
        if accentMode || activeLetterDown {
            return true
        }
        if keyCode == 49 || keyCode == 53 {
            return true
        }
        if let characters, isTargetLetter(characters) {
            return true
        }
        return false
    }

    private func logEvent(keyCode: CGKeyCode, eventType: CGEventType, characters: String?) {
        let charDesc = characters ?? ""
        let state = "active=\(activeLetterDown) accent=\(accentMode) index=\(selectedAccentIndex)"
        log("event type=\(eventType.rawValue) keyCode=\(keyCode) chars=\(charDesc) \(state)")
    }

    private func log(_ message: String) {
        let timestamp = ISO8601DateFormatter().string(from: Date())
        print("[BetterAccent] \(timestamp) \(message)")
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private var eventTap: CFMachPort?
    private var languageMenuItems: [NSMenuItem] = []
    private var minHoldItems: [NSMenuItem] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupStatusItem()
        requestAccessibilityIfNeeded()
        setupEventTap()
    }

    private func setupStatusItem() {
        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "textformat", accessibilityDescription: "BetterAccent")
        }

        let menu = NSMenu()

        let toggleItem = NSMenuItem(title: "Enabled", action: #selector(toggleEnabled), keyEquivalent: "")
        toggleItem.state = .on
        menu.addItem(toggleItem)

        menu.addItem(NSMenuItem.separator())

        let langSubmenu = NSMenu()
        let langItem = NSMenuItem(title: "Languages", action: nil, keyEquivalent: "")
        langItem.submenu = langSubmenu
        menu.addItem(langItem)

        let timingSubmenu = NSMenu()
        timingSubmenu.autoenablesItems = false
        let timingItem = NSMenuItem(title: "Min Hold (ms)", action: nil, keyEquivalent: "")
        timingItem.submenu = timingSubmenu
        menu.addItem(timingItem)

        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Reload Config", action: #selector(reloadConfig), keyEquivalent: "r"))
        menu.addItem(NSMenuItem(title: "Edit Config...", action: #selector(editConfig), keyEquivalent: ""))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(quit), keyEquivalent: "q"))

        statusItem.menu = menu
        self.statusItem = statusItem
        self.languageMenuItems = []
        self.minHoldItems = []

        rebuildLanguageMenu()
        rebuildTimingMenu()
    }

    private func rebuildLanguageMenu() {
        guard let langItem = statusItem?.menu?.item(withTitle: "Languages"),
              let langSubmenu = langItem.submenu else { return }

        langSubmenu.removeAllItems()
        languageMenuItems.removeAll()

        let config = ConfigStore.shared.config
        let sorted = config.languages.keys.sorted()
        for code in sorted {
            let item = NSMenuItem(title: code, action: #selector(toggleLanguage(_:)), keyEquivalent: "")
            item.state = config.activeLanguages.contains(code) ? .on : .off
            langSubmenu.addItem(item)
            languageMenuItems.append(item)
        }
    }

    private func rebuildTimingMenu() {
        guard let timingItem = statusItem?.menu?.item(withTitle: "Min Hold (ms)"),
              let timingSubmenu = timingItem.submenu else { return }

        timingSubmenu.removeAllItems()
        minHoldItems.removeAll()

        let options = [0, 30, 50, 80, 100, 150, 200]
        let current = ConfigStore.shared.config.global.minHoldBeforeSpaceMs

        for ms in options {
            let label = ms == 0 ? "None" : "\(ms) ms"
            let item = NSMenuItem(title: label, action: #selector(setMinHold(_:)), keyEquivalent: "")
            item.representedObject = ms
            item.state = ms == current ? .on : .off
            timingSubmenu.addItem(item)
            minHoldItems.append(item)
        }
    }

    @objc private func toggleEnabled(_ sender: NSMenuItem) {
        let newState = sender.state == .off
        sender.state = newState ? .on : .off
        AccentEngine.shared.setEnabled(newState)
        if let eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: newState)
        }
    }

    @objc private func toggleLanguage(_ sender: NSMenuItem) {
        let code = sender.title
        let newState = sender.state == .off
        sender.state = newState ? .on : .off

        ConfigStore.shared.update { config in
            if newState {
                if !config.activeLanguages.contains(code) {
                    config.activeLanguages.append(code)
                }
            } else {
                config.activeLanguages.removeAll { $0 == code }
            }
        }
    }

    @objc private func setMinHold(_ sender: NSMenuItem) {
        guard let ms = sender.representedObject as? Int else { return }

        for item in minHoldItems {
            item.state = .off
        }
        sender.state = .on

        ConfigStore.shared.update { config in
            config.global.minHoldBeforeSpaceMs = ms
        }
    }

    @objc private func reloadConfig() {
        ConfigStore.shared.reload()
        rebuildLanguageMenu()
        rebuildTimingMenu()
    }

    @objc private func editConfig() {
        let url = ConfigStore.shared.configFileURL
        NSWorkspace.shared.open(url)
    }

    private func requestAccessibilityIfNeeded() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    private func setupEventTap() {
        let mask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue)
        let callback: CGEventTapCallBack = { _, type, event, _ in
            let engine = AccentEngine.shared
            return engine.handle(eventType: type, event: event)
        }

        let eventTap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(mask),
            callback: callback,
            userInfo: nil
        )

        guard let eventTap else { return }
        self.eventTap = eventTap
        AccentEngine.shared.setEventTap(eventTap)

        let runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, eventTap, 0)
        CFRunLoopAddSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: eventTap, enable: true)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
