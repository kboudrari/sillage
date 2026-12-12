import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow?
    private var model: Model?
    private var statusItem: NSStatusItem?
    private let popover = NSPopover()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let model = Model()
        self.model = model
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 920, height: 580),
                              styleMask: [.titled, .closable, .resizable, .miniaturizable],
                              backing: .buffered, defer: false)
        window.title = "Sillage"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.contentMinSize = NSSize(width: 796, height: 470)
        window.contentView = NSHostingView(rootView: Panel(model: model))
        window.isReleasedWhenClosed = false
        window.center()
        window.setFrameAutosaveName("Sillage.Routing")
        self.window = window
        let menu = NSMenu()
        let item = menu.addItem(withTitle: "Sillage", action: nil, keyEquivalent: "")
        let actions = NSMenu()
        actions.addItem(withTitle: "Show Sillage", action: #selector(show), keyEquivalent: "0").target = self
        actions.addItem(withTitle: "Quit Sillage", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.submenu = actions
        NSApp.mainMenu = menu
        let itemInBar = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = itemInBar.button {
            button.image = NSImage(systemSymbolName: "slider.horizontal.3", accessibilityDescription: "Sillage quick mixer")
            button.toolTip = "Sillage quick mixer"
            button.target = self
            button.action = #selector(toggleQuickMixer)
        }
        statusItem = itemInBar
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(rootView: QuickMixer(model: model) { [weak self] in
            self?.popover.performClose(nil)
            self?.show()
        })
        show()
    }

    @objc private func toggleQuickMixer() {
        guard let button = statusItem?.button else { return }
        if popover.isShown { popover.performClose(nil) }
        else { popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY) }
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
