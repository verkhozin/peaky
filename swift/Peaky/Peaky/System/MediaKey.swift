import AppKit

enum MediaKey {
    static let play: Int32 = 16
}

/// Posts a media-key event recognised by every Mac media app (Music,
/// Spotify, browser-hosted YouTube, VLC, etc.). Internally this is the
/// NX_KEYTYPE_PLAY system-defined event used by the Touch Bar / F-row keys.
func postMediaKey(_ keyCode: Int32) {
    func send(down: Bool) {
        let stateBit: Int = down ? 0xA : 0xB
        let flagsRaw = UInt(stateBit) << 8
        let data1 = (Int(keyCode) << 16) | (stateBit << 8)

        guard let event = NSEvent.otherEvent(
            with: .systemDefined,
            location: .zero,
            modifierFlags: NSEvent.ModifierFlags(rawValue: flagsRaw),
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            subtype: 8, // NX_SUBTYPE_AUX_CONTROL_BUTTONS
            data1: data1,
            data2: -1
        ) else { return }

        event.cgEvent?.post(tap: .cghidEventTap)
    }
    send(down: true)
    send(down: false)
}
