import AppKit
import ServiceManagement
import UniformTypeIdentifiers

enum Tab: String { case buttons, functions, general, diagnostics, about }

final class Model: ObservableObject {
    @Published var config: Config { didSet { 
        guard config != oldValue else { return }
        save()
        tap.update(config)
        device.apply(config)
        if config.has(.dock) != oldValue.has(.dock) { showInDock() }
    } }
    @Published var enabled = true { didSet { tap.setEnabled(enabled); refresh() } }
    @Published var tab = Tab.buttons
    @Published var editingApp: String?      // nil means every app
    @Published var loginItem = SMAppService.mainApp.status == .enabled
    @Published private(set) var status = Status()
    @Published private(set) var lastPressed: Int?
    @Published private(set) var log: [LogEntry] = []
    @Published private(set) var counts: [Int: Int] = [:]
    @Published private(set) var bounces = 0
    @Published private(set) var shortcuts: [String] = []

    struct Status: Equatable {
        var trusted = false, receiving = false, canIdentify = false, timeouts = 0
        var mouse: MouseDevice.Info?
        var pointer = 0.0, scroll = 0.0
    }

    struct LogEntry: Identifiable {
        let id: Int
        let text: String
    }

    let device = MouseDevice()
    private let tap: EventTap
    private var timer: Timer?
    private static let key = "config"
    private static let oldBundleID = "local.verticalmouse"   // this app's name before 3.0
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"

    init() {
        if UserDefaults.standard.data(forKey: Self.key) == nil,
           let old = UserDefaults(suiteName: Self.oldBundleID)?.data(forKey: Self.key) {
            UserDefaults.standard.set(old, forKey: Self.key)
        }
        let start = UserDefaults.standard.data(forKey: Self.key).flatMap(Config.load) ?? .defaults
        config = start
        tap = EventTap(config: start)
        tap.onPress = { [weak self] in self?.record($0) }
        tap.onSlow = { [weak self] on in guard let self else { return }; self.device.setSlow(on, self.config) }
        tap.onNextSpeed = { [weak self] in self?.config.pointerLevel = Config.nextSpeed(self?.config.pointerLevel ?? 5) }
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.refresh() }

        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }; self.device.apply(self.config)
        }
        center.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            self?.tap.setFrontmost(app?.bundleIdentifier)
        }
        tap.setFrontmost(NSWorkspace.shared.frontmostApplication?.bundleIdentifier)
    }

    /// Notices a newly plugged-in mouse and a newly granted permission.
    func refresh() {
        var now = Status()
        now.trusted = AXIsProcessTrusted()
        now.mouse = device.info
        if now.mouse != nil && status.mouse == nil {
            // Until something is saved, keep the speed the mouse already has.
            if UserDefaults.standard.data(forKey: Self.key) == nil, let speed = device.currentSpeeds() {
                var adopted = config
                adopted.pointerLevel = Config.nearestLevel(speed.pointer)
                adopted.scrollLevel = Config.nearestLevel(speed.scroll)
                config = adopted
            }
            device.apply(config)
        }
        if now.trusted && !tap.isRunning && tap.start() && !enabled { tap.setEnabled(false) }
        now.receiving = tap.isReceiving
        now.canIdentify = tap.canIdentifyMouse
        now.timeouts = tap.timeouts
        if let speed = device.currentSpeeds() { (now.pointer, now.scroll) = speed }
        if now != status { status = now }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(config) { UserDefaults.standard.set(data, forKey: Self.key) }
    }

    // MARK: Permission

    /// macOS ties the permission to one exact build, so after an update the old one looks switched on
    /// but no longer works. Clearing this app's own entry first makes "Allow" work every time.
    func requestAccess() {
        for id in [Bundle.main.bundleIdentifier, Self.oldBundleID].compactMap({ $0 }) {
            let reset = Process()
            reset.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
            reset.arguments = ["reset", "Accessibility", id]
            try? reset.run()
            reset.waitUntilExit()
        }
        AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
    }

    func setLoginItem(_ on: Bool) {
        do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
        catch { NSAlert(error: error).runModal() }
        loginItem = SMAppService.mainApp.status == .enabled
    }

    // MARK: Buttons for one app

    var buttons: Buttons {
        get { editingApp.flatMap { config.apps[$0] } ?? config.buttons }
        set { if let app = editingApp { config.apps[app] = newValue } else { config.buttons = newValue } }
    }

    static func appName(_ id: String) -> String {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
            .map { FileManager.default.displayName(atPath: $0.path) } ?? id
    }

    private func chooseApp() -> String? {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.prompt = "Add"
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        return Bundle(url: url)?.bundleIdentifier
    }

    func addPausedApp() {
        if let id = chooseApp(), !config.pausedApps.contains(id) { config.pausedApps.append(id) }
    }

    func addApp() {
        guard let id = chooseApp() else { return }
        if config.apps[id] == nil { config.apps[id] = config.buttons }
        editingApp = id
    }

    func removeApp() {
        guard let app = editingApp else { return }
        editingApp = nil
        config.apps[app] = nil
    }

    /// Resets only the buttons being shown. Speed, wheel and other apps keep their settings.
    func resetButtons() {
        let alert = NSAlert()
        if let app = editingApp {
            alert.messageText = "Reset the buttons for \(Self.appName(app))?"
            alert.informativeText = "They will match the buttons for all apps."
        } else {
            alert.messageText = "Reset all buttons to their defaults?"
            alert.informativeText = "Speed and wheel settings, and buttons set for individual apps, won't change."
        }
        alert.addButton(withTitle: "Reset")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        buttons = editingApp == nil ? Config.defaults.buttons : config.buttons
    }

    // MARK: Functions

    func setFeature(_ feature: Feature, _ on: Bool) {
        if on { config.features.insert(feature) } else { config.features.remove(feature) }
        if feature == .appButtons && !on { editingApp = nil }
    }

    func turnAllOff() {
        editingApp = nil
        config.features = []
        config.heldWheel = .normal
    }

    func showInDock() {
        NSApp.setActivationPolicy(config.has(.dock) ? .regular : .accessory)
        NSApp.activate(ignoringOtherApps: true)   // macOS hides the window when the Dock icon goes
    }

    func loadShortcuts() {
        DispatchQueue.global().async {
            let p = Process(), pipe = Pipe()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            p.arguments = ["list"]
            p.standardOutput = pipe
            guard (try? p.run()) != nil else { return }
            let text = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            let names = text.split(separator: "\n").map(String.init).sorted()
            DispatchQueue.main.async { self.shortcuts = names }
        }
    }

    // MARK: Settings files

    func exportSettings() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "SideGrip Settings.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do { try encoder.encode(config).write(to: url) } catch { NSAlert(error: error).runModal() }
    }

    func importSettings() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if let loaded = (try? Data(contentsOf: url)).flatMap(Config.load) {
            editingApp = nil
            config = loaded
        } else {
            let alert = NSAlert()
            alert.messageText = "That file isn't a SideGrip settings file."
            alert.runModal()
        }
    }

    func restoreDefaults() {
        let alert = NSAlert()
        alert.messageText = "Restore the default settings?"
        alert.informativeText = "This also removes the buttons you set for individual apps."
        alert.addButton(withTitle: "Restore")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        editingApp = nil
        config = .defaults
    }

    // MARK: Diagnostics

    static func buttonName(_ number: Int) -> String {
        ButtonProcessor.label(forButton: number).map { "Button \($0)" } ?? "Extra button (macOS number \(number))"
    }

    private var nextEntry = 0

    private func record(_ press: EventTap.Press) {
        lastPressed = ButtonProcessor.label(forButton: press.number)
        counts[press.number, default: 0] += 1
        if press.bounce { bounces += 1 }
        let time = Date().formatted(date: .omitted, time: .standard)
        let text = "\(time)  \(Self.buttonName(press.number)): \(press.action)\(press.bounce ? "  (accidental repeat)" : "")"
        log.insert(LogEntry(id: nextEntry, text: text), at: 0)
        nextEntry += 1
        if log.count > 100 { log.removeLast() }
    }

    func clearLog() { log = []; counts = [:]; bounces = 0 }

    var report: String {
        var size = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        var model = [CChar](repeating: 0, count: size)
        sysctlbyname("hw.model", &model, &size, nil, 0)
        let s = status
        func yes(_ b: Bool) -> String { b ? "yes" : "NO" }
        var lines = [
            "SideGrip \(Self.version)",
            "macOS \(ProcessInfo.processInfo.operatingSystemVersionString), \(String(cString: model))",
            "Accessibility allowed: \(yes(s.trusted))",
            "Receiving mouse events: \(yes(s.receiving))",
            "Can tell mice apart: \(yes(s.canIdentify))",
            "Times macOS paused the app: \(s.timeouts)",
            s.mouse.map { "Mouse: \($0.product), \($0.transport), model \($0.productID), firmware \($0.firmware)" } ?? "Mouse: not connected",
            "Pointer speed \(s.pointer), wheel speed \(s.scroll)",
            "Accidental repeats: \(bounces)",
            "Functions on: \(config.features.isEmpty ? "none" : config.features.map(\.rawValue).sorted().joined(separator: ", "))",
        ]
        lines += counts.sorted { $0.key < $1.key }.map { "\(Self.buttonName($0.key)): \($0.value) presses" }
        return (lines + [""] + log.map(\.text)).joined(separator: "\n")
    }

    func copyReport() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(report, forType: .string)
    }
}
