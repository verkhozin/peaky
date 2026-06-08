import AppKit
import CoreGraphics

/// Per-window cursor warp. Listens for global mouse clicks and remembers
/// where in each window the user last clicked, as a relative position.
/// On hotkey, finds the window under the current gaze and warps the
/// cursor to that remembered point — or the window's centre if there is
/// no record yet. Survives app restart via on-disk persistence.
final class WarpManager {
    private struct ClickTarget: Codable {
        let relX: Double
        let relY: Double
    }

    private struct Entry: Codable {
        let bundleID: String
        let title: String
        let target: ClickTarget
    }

    private struct Store: Codable {
        var entries: [Entry]
    }

    private struct Key: Hashable {
        let bundleID: String
        let title: String
    }

    private var memory: [Key: ClickTarget] = [:]
    private let lock = NSLock()
    private let storeURL: URL

    private var clickMonitor: Any?
    private var hotkeyGlobalMonitor: Any?
    private var hotkeyLocalMonitor: Any?

    private var pendingFlush: DispatchWorkItem?

    init() {
        let support = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = support.appendingPathComponent("Peaky", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        storeURL = dir.appendingPathComponent("warp-targets.json")
        load()
        installMonitors()
    }

    deinit {
        if let m = clickMonitor { NSEvent.removeMonitor(m) }
        if let m = hotkeyGlobalMonitor { NSEvent.removeMonitor(m) }
        if let m = hotkeyLocalMonitor { NSEvent.removeMonitor(m) }
    }

    // MARK: - Monitors

    private func installMonitors() {
        clickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            self?.recordClick(at: NSEvent.mouseLocation)
        }

        hotkeyGlobalMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: .keyDown
        ) { [weak self] event in
            self?.handleKey(event)
        }
        hotkeyLocalMonitor = NSEvent.addLocalMonitorForEvents(
            matching: .keyDown
        ) { [weak self] event in
            self?.handleKey(event)
            return event
        }
    }

    private func handleKey(_ event: NSEvent) {
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard AppSettings.shared.warpHotkey.matches(keyCode: event.keyCode, modifiers: mods) else {
            return
        }
        warpToFocusedWindow()
    }

    // MARK: - Recording

    private func recordClick(at screenPoint: CGPoint) {
        let cgPoint = ScreenCoords.toCG(screenPoint)
        guard let target = WindowFinder.topmostWindow(at: cgPoint),
              let bundleID = target.bundleID,
              target.bounds.width > 0, target.bounds.height > 0
        else { return }

        let relX = (cgPoint.x - target.bounds.minX) / target.bounds.width
        let relY = (cgPoint.y - target.bounds.minY) / target.bounds.height
        let key = Key(bundleID: bundleID, title: target.title ?? "")

        lock.lock()
        memory[key] = ClickTarget(relX: Double(relX), relY: Double(relY))
        lock.unlock()

        scheduleFlush()
    }

    // MARK: - Warping

    func warpToFocusedWindow() {
        guard let gaze = GazeProvider.shared.currentGaze() else {
            NSLog("Warp: no gaze (no face) — ignored")
            return
        }
        let gazeCG = ScreenCoords.toCG(gaze)
        guard let target = WindowFinder.topmostWindow(at: gazeCG),
              let bundleID = target.bundleID
        else {
            NSLog("Warp: no window under gaze")
            return
        }

        let key = Key(bundleID: bundleID, title: target.title ?? "")
        lock.lock()
        let memorised = memory[key]
        lock.unlock()

        let warpCG: CGPoint
        if let m = memorised {
            warpCG = CGPoint(
                x: target.bounds.minX + CGFloat(m.relX) * target.bounds.width,
                y: target.bounds.minY + CGFloat(m.relY) * target.bounds.height
            )
            NSLog("Warp: %@ → memorised (%.0f, %.0f)", bundleID, warpCG.x, warpCG.y)
        } else {
            warpCG = CGPoint(x: target.bounds.midX, y: target.bounds.midY)
            NSLog("Warp: %@ → centre (%.0f, %.0f)", bundleID, warpCG.x, warpCG.y)
        }

        CGWarpMouseCursorPosition(warpCG)
        // CGWarp suppresses mouse-delta events for ~250 ms by default;
        // re-associate immediately so the cursor responds the moment the
        // user touches the trackpad.
        CGAssociateMouseAndMouseCursorPosition(1)
    }

    // MARK: - Persistence

    private func scheduleFlush() {
        pendingFlush?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.flush() }
        pendingFlush = work
        DispatchQueue.global(qos: .background).asyncAfter(
            deadline: .now() + 1.0,
            execute: work
        )
    }

    private func flush() {
        lock.lock()
        let entries = memory.map { (key, value) in
            Entry(bundleID: key.bundleID, title: key.title, target: value)
        }
        lock.unlock()
        do {
            let data = try JSONEncoder().encode(Store(entries: entries))
            try data.write(to: storeURL, options: .atomic)
        } catch {
            NSLog("WarpManager: flush failed: %@", "\(error)")
        }
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: storeURL.path) else { return }
        do {
            let data = try Data(contentsOf: storeURL)
            let store = try JSONDecoder().decode(Store.self, from: data)
            var map: [Key: ClickTarget] = [:]
            for entry in store.entries {
                map[Key(bundleID: entry.bundleID, title: entry.title)] = entry.target
            }
            memory = map
            NSLog("WarpManager: loaded %d targets", map.count)
        } catch {
            NSLog("WarpManager: load failed: %@", "\(error)")
        }
    }
}
