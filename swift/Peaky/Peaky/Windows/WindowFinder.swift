import AppKit
import CoreGraphics

struct TargetWindow {
    let bounds: CGRect
    let pid: pid_t
    let title: String?
    let bundleID: String?
}

enum WindowFinder {
    static func topmostWindow(at point: CGPoint) -> TargetWindow? {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let raw = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return nil
        }

        let myPid = ProcessInfo.processInfo.processIdentifier

        for entry in raw {
            guard let layer = entry[kCGWindowLayer as String] as? Int, layer == 0 else { continue }
            guard let pid = entry[kCGWindowOwnerPID as String] as? pid_t, pid != myPid else { continue }
            guard let bounds = entry[kCGWindowBounds as String] as? [String: CGFloat] else { continue }

            let rect = CGRect(
                x: bounds["X"] ?? 0,
                y: bounds["Y"] ?? 0,
                width: bounds["Width"] ?? 0,
                height: bounds["Height"] ?? 0
            )

            if rect.contains(point) {
                return TargetWindow(
                    bounds: rect,
                    pid: pid,
                    title: entry[kCGWindowName as String] as? String,
                    bundleID: NSRunningApplication(processIdentifier: pid)?.bundleIdentifier
                )
            }
        }
        return nil
    }
}
