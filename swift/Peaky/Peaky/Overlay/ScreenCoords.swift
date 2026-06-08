import AppKit

enum ScreenCoords {
    static var primaryHeight: CGFloat {
        NSScreen.main?.frame.height ?? NSScreen.screens.first?.frame.height ?? 0
    }

    static func toCG(_ p: CGPoint) -> CGPoint {
        CGPoint(x: p.x, y: primaryHeight - p.y)
    }

    static func fromCG(_ rect: CGRect) -> CGRect {
        CGRect(
            x: rect.origin.x,
            y: primaryHeight - rect.maxY,
            width: rect.width,
            height: rect.height
        )
    }
}
