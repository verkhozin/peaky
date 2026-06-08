import AppKit
import SwiftUI

/// Hosts the main settings window. The status-bar icon brings it back into
/// focus; closing it just hides it so the menu-bar item stays the entry
/// point.
final class OnboardingWindow {
    private let window: NSWindow

    init(
        onCalibrate: @escaping () -> Void,
        onCancelCalibration: @escaping () -> Void
    ) {
        let hosting = NSHostingController(
            rootView: SettingsView(
                settings: AppSettings.shared,
                onCalibrate: onCalibrate,
                onCancelCalibration: onCancelCalibration
            )
        )

        let fixedSize = NSSize(width: 1180, height: 808)
        window = NSWindow(
            contentRect: NSRect(origin: .zero, size: fixedSize),
            styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.contentViewController = hosting
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.title = "Peaky"
        window.minSize = fixedSize
        window.maxSize = fixedSize
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = true
        window.center()

        // Suppress the default suggestion to maintain a constant window
        // titlebar height behaviour — looks cleaner with the transparent
        // titlebar.
        if let titlebar = window.standardWindowButton(.closeButton)?.superview?.superview {
            titlebar.wantsLayer = true
        }
    }

    func show() {
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func close() {
        window.orderOut(nil)
    }
}
