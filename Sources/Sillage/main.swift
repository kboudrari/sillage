import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow?
    private var model: Model?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let model = Model()
        self.model = model
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 690, height: 490),
                              styleMask: [.titled, .closable, .resizable, .miniaturizable],
                              backing: .buffered, defer: false)
        window.title = "Sillage"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.contentMinSize = NSSize(width: 600, height: 380)
        window.contentView = NSHostingView(rootView: Panel(model: model))
        window.isReleasedWhenClosed = false
        window.center()
        window.setFrameAutosaveName("Sillage.Routing")
        self.window = window
        let menu = NSMenu()
        let item = menu.addItem(withTitle: "Sillage", action: nil, keyEquivalent: "")
        let actions = NSMenu()
        actions.addItem(withTitle: "Afficher Sillage", action: #selector(show), keyEquivalent: "0").target = self
        actions.addItem(withTitle: "Quitter Sillage", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.submenu = actions
        NSApp.mainMenu = menu
        show()
    }

    @objc private func show() {
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) { model?.router.stop() }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.setActivationPolicy(.regular)
app.delegate = delegate
app.run()
