// Focus Clock — a frameless 3D clock / focus timer widget that lives on the macOS desktop.
// Build: ./build.sh   (needs Xcode Command Line Tools: xcode-select --install)
import Cocoa
import WebKit
import UserNotifications
import Carbon.HIToolbox

final class WidgetWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    // Clicking a control takes the keyboard, so typed timer values always reach the page.
    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown, !(contentView?.hitTest(event.locationInWindow) is DragOverlay) {
            NSApp.activate(ignoringOtherApps: true)
            makeKey()
        }
        super.sendEvent(event)
    }
}

final class ClickThroughWebView: WKWebView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Transparent layer over the page: drag anywhere that is not a control to move the widget,
/// drag the bottom-right corner to resize it. Controls (hitRects, sent by the page) get their clicks.
final class DragOverlay: NSView {
    var hitRects: [NSRect] = []   // page coords, top-left origin
    weak var web: WKWebView?
    var onResizeEnd: ((CGFloat) -> Void)?
    var contextMenu: (() -> NSMenu?)?
    var aspect: CGFloat = 416.0 / 480.0
    private var lastSent: TimeInterval = 0
    var minW: CGFloat = 300, maxW: CGFloat = 1200
    private var resizing = false
    private var startFrame = NSRect.zero
    private var startMouse = NSPoint.zero
    private let grip: CGFloat = 28
    private func inGrip(_ p: NSPoint) -> Bool { p.x > bounds.width - grip && p.y < grip }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? {
        let p = convert(point, from: superview)
        guard bounds.contains(p) else { return nil }
        if inGrip(p) { return self }
        let pagePoint = NSPoint(x: p.x, y: bounds.height - p.y)
        if hitRects.contains(where: { $0.insetBy(dx: -2, dy: -2).contains(pagePoint) }) { return nil }
        return self
    }
    override func menu(for event: NSEvent) -> NSMenu? { contextMenu?() }
    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) { rightMouseDown(with: event); return }
        // Give the page the keyboard, so its shortcuts (H, space, R) and Cmd+Q work after clicking the clock.
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKey()
        if let web = web { window?.makeFirstResponder(web) }
        let p = convert(event.locationInWindow, from: nil)
        if inGrip(p), let w = window { resizing = true; startFrame = w.frame; startMouse = NSEvent.mouseLocation }
        else { window?.performDrag(with: event) }
    }
    override func mouseDragged(with event: NSEvent) {
        guard resizing, let w = window else { return }
        let m = NSEvent.mouseLocation
        let dx = m.x - startMouse.x, dy = startMouse.y - m.y
        let newW = min(maxW, max(minW, startFrame.width + max(dx, dy / aspect)))
        let newH = (newW * aspect).rounded()
        w.setFrame(NSRect(x: startFrame.minX, y: startFrame.maxY - newH, width: newW.rounded(), height: newH), display: true)
    }
    override func mouseUp(with event: NSEvent) {
        if resizing, let w = window { resizing = false; onResizeEnd?(w.frame.width) }
    }
    // The page only sees the pointer while the widget is the active window, so report it from here.
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { reportPointer() }
    override func mouseExited(with event: NSEvent) { reportPointer() }
    override func mouseMoved(with event: NSEvent) {
        if ProcessInfo.processInfo.systemUptime - lastSent > 0.15 { reportPointer() }
    }
    func reportPointer() {
        guard let w = window else { return }
        lastSent = ProcessInfo.processInfo.systemUptime
        let p = convert(w.mouseLocationOutsideOfEventStream, from: nil)
        web?.evaluateJavaScript("window.orbPointer && window.orbPointer(\(bounds.contains(p)), \(p.x), \(bounds.height - p.y))", completionHandler: nil)
    }
    override func scrollWheel(with event: NSEvent) { web?.scrollWheel(with: event) }
    override func resetCursorRects() {
        addCursorRect(NSRect(x: bounds.width - grip, y: 0, width: grip, height: grip), cursor: .crosshair)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, WKScriptMessageHandler, UNUserNotificationCenterDelegate {
    var window: WidgetWindow!
    var web: ClickThroughWebView!
    var overlay: DragOverlay!
    var statusItem: NSStatusItem!
    var timers: [String: Timer] = [:]
    var activity: NSObjectProtocol?
    var raiseWork: DispatchWorkItem?
    var hotKey: EventHotKeyRef?

    let defaults = UserDefaults.standard
    let baseW: CGFloat = 480, fullH: CGFloat = 416, compactH: CGFloat = 274
    let sizes: [(String, CGFloat)] = [("Small", 0.75), ("Medium", 1.0), ("Large", 1.3), ("Extra Large", 1.6)]
    let themes = ["white", "red", "amber", "green", "blue"]
    let hasBundle = Bundle.main.bundleIdentifier != nil

    /// Controls hidden: the window is only as tall as the clock.
    var compact: Bool {
        get { defaults.bool(forKey: "compact") }
        set { defaults.set(newValue, forKey: "compact") }
    }
    var baseH: CGFloat { compact ? compactH : fullH }
    /// Where the widget was before it had to move up to fit the controls on screen.
    var lifted: (shown: NSRect, originalTop: CGFloat)?

    var floating: Bool {
        get { defaults.bool(forKey: "floating") }
        set { defaults.set(newValue, forKey: "floating") }
    }
    var scale: CGFloat {
        get { let v = defaults.double(forKey: "scale"); return v == 0 ? 1.0 : CGFloat(v) }
        set { defaults.set(Double(newValue), forKey: "scale") }
    }
    var loginPlist: URL {
        URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/LaunchAgents/com.focusorb.widget.plist")
    }
    var loginEnabled: Bool { FileManager.default.fileExists(atPath: loginPlist.path) }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        // Keep timers precise even when the widget is hidden behind other windows.
        activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiatedAllowingIdleSystemSleep],
                                                         reason: "Focus Clock timers")

        let rect = NSRect(x: 0, y: 0, width: baseW * scale, height: baseH * scale)
        window = WidgetWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        applyLevel()

        let config = WKWebViewConfiguration()
        let content = WKUserContentController()
        content.add(self, name: "orb")
        let saved = defaults.string(forKey: "state") ?? "null"
        content.addUserScript(WKUserScript(source: "window.__ORB_SAVED = \(saved);",
                                           injectionTime: .atDocumentStart, forMainFrameOnly: true))
        config.userContentController = content
        if #available(macOS 14.0, *) { config.preferences.inactiveSchedulingPolicy = .none }

        web = ClickThroughWebView(frame: rect, configuration: config)
        web.setValue(false, forKey: "drawsBackground")
        if #available(macOS 12.0, *) { web.underPageBackgroundColor = .clear }
        web.autoresizingMask = [.width, .height]

        let container = NSView(frame: rect)
        container.autoresizesSubviews = true
        container.addSubview(web)
        overlay = DragOverlay(frame: rect)
        overlay.autoresizingMask = [.width, .height]
        overlay.web = web
        overlay.aspect = baseH / baseW
        overlay.onResizeEnd = { [weak self] w in
            guard let self = self else { return }
            self.scale = w / self.baseW
            self.rebuildMenu()
        }
        overlay.contextMenu = { [weak self] in self?.statusItem?.menu }
        container.addSubview(overlay)
        window.contentView = container

        if let url = Bundle.main.url(forResource: "widget", withExtension: "html") {
            web.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }

        if !window.setFrameUsingName("FocusOrbWidget") { placeTopRight() }
        window.setFrameAutosaveName("FocusOrbWidget")
        applySize()
        ensureOnScreen()
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let mods = event.modifierFlags.intersection([.command, .option, .control, .shift])
            if mods == .command, event.charactersIgnoringModifiers?.lowercased() == "q" { NSApp.terminate(nil); return nil }
            return event
        }
        // Opening the app shows it above other windows for a few seconds, so it is easy to spot.
        raiseBriefly()
        // macOS sends keys to the active app only. Without this, Cmd+Q right after opening went to another app.
        // Opened at login it stays in the background.
        if !CommandLine.arguments.contains("--background") { takeKeyboard() }
        buildMainMenu()
        registerQuitHotKey()

        if hasBundle {
            let center = UNUserNotificationCenter.current()
            center.delegate = self
            center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
        }
        buildStatusItem()
    }

    // MARK: window

    func applyLevel() {
        window.level = floating
            ? .floating
            : NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
    }

    /// macOS can ignore the request while the app is still launching, so ask again for a moment until it is granted.
    func takeKeyboard(tries: Int = 8) {
        NSApp.activate(ignoringOtherApps: true)
        if #available(macOS 14.0, *) { NSApp.activate() }
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(web)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard tries > 1, !NSApp.isActive else { return }
            self?.takeKeyboard(tries: tries - 1)
        }
    }

    /// Never shown (the app has no menu bar of its own), but it makes Cmd+Q a standard shortcut.
    func buildMainMenu() {
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quit Focus Clock", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let holder = NSMenuItem()
        holder.submenu = appMenu
        let main = NSMenu()
        main.addItem(holder)
        NSApp.mainMenu = main
    }

    /// Ctrl+Option+Cmd+Q quits the widget from any app.
    func registerQuitHotKey() {
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return noErr
        }, 1, &pressed, nil, nil)
        let status = RegisterEventHotKey(UInt32(kVK_ANSI_Q), UInt32(controlKey | optionKey | cmdKey),
                                         EventHotKeyID(signature: OSType(0x46434C4B), id: 1), GetApplicationEventTarget(), 0, &hotKey)
        if status != noErr { NSLog("Focus Clock: could not register Ctrl+Option+Cmd+Q (%d)", status) }
    }

    /// Opening the app again while it is running brings the widget forward.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        ensureOnScreen()
        raiseBriefly()
        takeKeyboard()
        return true
    }

    /// If too little of the widget is on any screen to grab it (say, a display was unplugged), bring it back.
    func ensureOnScreen() {
        let f = window.frame
        let reachable = NSScreen.screens.contains { let r = $0.visibleFrame.intersection(f); return r.width >= 80 && r.height >= 60 }
        if !reachable { placeTopRight() }
    }

    func placeTopRight() {
        guard let vf = NSScreen.main?.visibleFrame else { return }
        let w = baseW * scale, h = baseH * scale
        window.setFrame(NSRect(x: vf.maxX - w - 30, y: vf.maxY - h - 20, width: w, height: h), display: true)
    }

    func applySize() {
        var f = window.frame
        let top = f.maxY
        f.size = NSSize(width: baseW * scale, height: baseH * scale)
        f.origin.y = top - f.height
        window.setFrame(f, display: true)
    }

    /// Grow or shrink the window when the page shows or hides its controls. The top edge stays put,
    /// unless the controls would fall off the bottom of the screen; then it moves up, and back down on hide.
    func setCompact(_ on: Bool) {
        guard on != compact else { return }
        let before = window.frame
        compact = on
        overlay.aspect = baseH / baseW
        var top = before.maxY
        if on, let l = lifted, l.shown == before { top = l.originalTop }
        lifted = nil
        let h = (before.width * baseH / baseW).rounded()
        var f = NSRect(x: before.minX, y: top - h, width: before.width, height: h)
        if !on, let vf = (window.screen ?? NSScreen.main)?.visibleFrame, f.minY < vf.minY {
            f.origin.y = min(vf.minY, max(before.maxY, vf.maxY) - h)
            lifted = (f, top)
        }
        window.setFrame(f, display: true)
        overlay.reportPointer()
        rebuildMenu()
    }

    /// When a timer finishes, lift the widget above other windows for a few seconds.
    func raiseBriefly() {
        raiseWork?.cancel()
        window.level = .floating
        window.orderFrontRegardless()
        let work = DispatchWorkItem { [weak self] in self?.applyLevel() }
        raiseWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 12, execute: work)
    }

    // MARK: menu bar

    func buildStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            if #available(macOS 11.0, *), let img = NSImage(systemSymbolName: "timer", accessibilityDescription: "Focus Clock") {
                button.image = img
            } else {
                button.title = "◎"
            }
        }
        rebuildMenu()
    }

    func menuItem(_ title: String, _ action: Selector, _ key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    func rebuildMenu() {
        let menu = NSMenu()
        menu.addItem(menuItem("Show Widget", #selector(showWidget)))
        menu.addItem(menuItem(compact ? "Show Controls" : "Hide Controls", #selector(toggleControls)))
        menu.addItem(.separator())

        let float = menuItem("Keep Above Other Windows", #selector(toggleFloating))
        float.state = floating ? .on : .off
        menu.addItem(float)

        let sizeItem = NSMenuItem(title: "Size", action: nil, keyEquivalent: "")
        let sizeMenu = NSMenu()
        for (i, (name, s)) in sizes.enumerated() {
            let it = menuItem(name, #selector(pickSize(_:)))
            it.tag = i
            it.state = abs(s - scale) < 0.02 ? .on : .off
            sizeMenu.addItem(it)
        }
        sizeItem.submenu = sizeMenu
        menu.addItem(sizeItem)

        let themeItem = NSMenuItem(title: "Colors", action: nil, keyEquivalent: "")
        let themeMenu = NSMenu()
        for (i, name) in themes.enumerated() {
            let it = menuItem(name.capitalized, #selector(pickTheme(_:)))
            it.tag = i
            themeMenu.addItem(it)
        }
        themeItem.submenu = themeMenu
        menu.addItem(themeItem)

        menu.addItem(menuItem("Move to Top Right", #selector(resetPosition)))
        let login = menuItem("Open at Login", #selector(toggleLogin))
        login.state = loginEnabled ? .on : .off
        menu.addItem(login)
        menu.addItem(.separator())
        menu.addItem(menuItem("Quit Focus Clock", #selector(quit), "q"))
        let anywhere = NSMenuItem(title: "From any app: \u{2303}\u{2325}\u{2318}Q", action: nil, keyEquivalent: "")
        anywhere.isEnabled = false
        menu.addItem(anywhere)
        statusItem.menu = menu
    }

    @objc func showWidget() { ensureOnScreen(); raiseBriefly() }
    @objc func toggleControls() {
        web.evaluateJavaScript("window.orbSetControls && window.orbSetControls(\(compact))", completionHandler: nil)
    }
    @objc func toggleFloating() { floating.toggle(); applyLevel(); rebuildMenu() }
    @objc func pickSize(_ sender: NSMenuItem) { scale = sizes[sender.tag].1; applySize(); rebuildMenu() }
    @objc func pickTheme(_ sender: NSMenuItem) {
        web.evaluateJavaScript("window.orbSetTheme && window.orbSetTheme('\(themes[sender.tag])')", completionHandler: nil)
    }
    @objc func resetPosition() { placeTopRight() }
    @objc func toggleLogin() { setLogin(!loginEnabled); rebuildMenu() }
    @objc func quit() { NSApp.terminate(nil) }

    func setLogin(_ on: Bool) {
        if on {
            try? FileManager.default.createDirectory(at: loginPlist.deletingLastPathComponent(), withIntermediateDirectories: true)
            let plist: NSDictionary = [
                "Label": "com.focusorb.widget",
                "ProgramArguments": ["/usr/bin/open", "-g", "-a", Bundle.main.bundlePath, "--args", "--background"],
                "RunAtLoad": true
            ]
            _ = plist.write(to: loginPlist, atomically: true)
        } else {
            try? FileManager.default.removeItem(at: loginPlist)
        }
    }

    // MARK: messages from the widget page

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let type = body["type"] as? String else { return }
        switch type {
        case "save":
            if let state = body["state"] as? String { defaults.set(state, forKey: "state") }
        case "schedule":
            guard let id = body["id"] as? String, let at = body["at"] as? Double else { return }
            schedule(id: id, at: at, text: body["text"] as? String ?? "Time's up!")
        case "quit":
            NSApp.terminate(nil)
        case "compact":
            if let on = body["on"] as? Bool { setCompact(on) }
        case "hits":
            if let arr = body["rects"] as? [[Double]] {
                overlay.hitRects = arr.compactMap { r in r.count == 4 ? NSRect(x: r[0], y: r[1], width: r[2], height: r[3]) : nil }
            }
        case "cancel":
            if let id = body["id"] as? String { cancel(id: id) }
        default:
            break
        }
    }

    func schedule(id: String, at: Double, text: String) {
        cancel(id: id)
        let delay = max(0.1, at / 1000 - Date().timeIntervalSince1970)
        let timer = Timer(timeInterval: delay, repeats: false) { [weak self] _ in self?.fire(id: id) }
        RunLoop.main.add(timer, forMode: .common)
        timers[id] = timer
        guard hasBundle else { return }
        let content = UNMutableNotificationContent()
        content.title = "Focus Clock"
        content.body = text
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "orb-" + id, content: content, trigger: trigger))
    }

    func cancel(id: String) {
        timers[id]?.invalidate()
        timers[id] = nil
        if hasBundle { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["orb-" + id]) }
    }

    func fire(id: String) {
        timers[id] = nil
        for i in 0..<3 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.9) {
                (NSSound(named: "Glass")?.copy() as? NSSound)?.play()
            }
        }
        raiseBriefly()
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        if #available(macOS 11.0, *) { completionHandler([.banner, .sound]) } else { completionHandler([.alert, .sound]) }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
