import AppKit
import SwiftUI

/// Owns the menu-bar icon and the popover that hosts the SwiftUI control
/// panel. Click the icon to toggle the popover.
final class StatusBarController: NSObject {
    private let statusItem: NSStatusItem
    private let popover: NSPopover

    init(onRecalibrate: @escaping () -> Void) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        popover = NSPopover()
        popover.behavior = .transient
        popover.contentSize = NSSize(width: 320, height: 460)
        popover.contentViewController = NSHostingController(rootView: ControlPanelView(
            settings: AppSettings.shared,
            onRecalibrate: onRecalibrate
        ))

        super.init()

        if let button = statusItem.button {
            // Always set a visible fallback so the item has non-zero width
            // even when the SF Symbol image fails to load.
            if let symbol = NSImage(
                systemSymbolName: "eye.fill",
                accessibilityDescription: "Peaky"
            ) {
                button.image = symbol
            } else {
                button.title = "👁"
            }
            button.action = #selector(togglePopover(_:))
            button.target = self
            NSLog("StatusBarController: status item ready (image=%@)",
                  button.image == nil ? "nil" : "ok")
        } else {
            NSLog("StatusBarController: no status item button — menu bar full?")
        }
    }

    @objc private func togglePopover(_ sender: Any?) {
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        guard let button = statusItem.button else { return }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }
}
