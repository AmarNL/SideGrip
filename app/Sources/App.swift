import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let model = Model()
    private var status: NSStatusItem!
    private var window: NSWindow?
    private let pause = NSMenuItem(title: "Pause", action: #selector(togglePause), keyEquivalent: "")

    func applicationDidFinishLaunching(_ note: Notification) {
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName: "computermouse", accessibilityDescription: "SideGrip")
        let menu = NSMenu()
        menu.delegate = self
        menu.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",").target = self
        menu.addItem(withTitle: "Diagnostics…", action: #selector(showDiagnostics), keyEquivalent: "").target = self
        menu.addItem(withTitle: "About SideGrip", action: #selector(showAbout), keyEquivalent: "").target = self
        menu.addItem(.separator())
        pause.target = self
        menu.addItem(pause)
        menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        status.menu = menu
        NSApp.mainMenu = mainMenu()
        if model.config.has(.dock) { model.showInDock() }
        // Stay quiet when opened at login with everything already set up.
        if !model.status.trusted || !model.loginItem { showSettings() }
    }

    /// Gives the settings window its usual shortcuts, such as paste and close.
    private func mainMenu() -> NSMenu {
        let main = NSMenu()
        func add(_ title: String, _ items: [(String, Selector, String)]) {
            let menu = NSMenu(title: title)
            for (name, action, key) in items { menu.addItem(withTitle: name, action: action, keyEquivalent: key) }
            let item = NSMenuItem()
            item.submenu = menu
            main.addItem(item)
        }
        add("SideGrip", [("Quit SideGrip", #selector(NSApplication.terminate(_:)), "q")])
        add("Edit", [("Undo", Selector(("undo:")), "z"), ("Cut", #selector(NSText.cut(_:)), "x"), ("Copy", #selector(NSText.copy(_:)), "c"),
                     ("Paste", #selector(NSText.paste(_:)), "v"), ("Select All", #selector(NSText.selectAll(_:)), "a")])
        add("Window", [("Close", #selector(NSWindow.performClose(_:)), "w"), ("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m")])
        return main
    }

    func menuNeedsUpdate(_ menu: NSMenu) { pause.title = model.enabled ? "Pause" : "Resume" }
    @objc private func togglePause() { model.enabled.toggle() }

    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool { showSettings(); return true }
    func applicationWillTerminate(_ note: Notification) { model.enabled = false; model.device.restore() }

    @objc private func showDiagnostics() { model.tab = .diagnostics; showSettings() }
    @objc private func showAbout() { model.tab = .about; showSettings() }

    @objc private func showSettings() {
        if window == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(model: model)))
            w.title = "SideGrip Settings"
            w.styleMask = [.titled, .closable, .miniaturizable]
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

@main
enum Main {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}
