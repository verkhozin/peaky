import Foundation
import Combine
import AppKit
import SwiftUI

struct HighlightColorPreset: Identifiable, Equatable {
    let id: String
    let name: String
    let r: Double
    let g: Double
    let b: Double

    var color: Color { Color(red: r, green: g, blue: b) }
    var nsColor: NSColor { NSColor(deviceRed: r, green: g, blue: b, alpha: 1) }

    static let presets: [HighlightColorPreset] = [
        .init(id: "blue",   name: "Blue",   r: 0.000, g: 0.478, b: 1.000),
        .init(id: "cyan",   name: "Cyan",   r: 0.196, g: 0.749, b: 0.953),
        .init(id: "mint",   name: "Mint",   r: 0.000, g: 0.780, b: 0.745),
        .init(id: "green",  name: "Green",  r: 0.298, g: 0.851, b: 0.392),
        .init(id: "orange", name: "Orange", r: 1.000, g: 0.584, b: 0.000),
        .init(id: "red",    name: "Red",    r: 1.000, g: 0.270, b: 0.227),
        .init(id: "pink",   name: "Pink",   r: 1.000, g: 0.345, b: 0.667),
        .init(id: "purple", name: "Purple", r: 0.749, g: 0.353, b: 0.949)
    ]

    static let defaultPreset = presets[0]
}

enum HighlightStyle: String, CaseIterable, Identifiable {
    case outline
    case glow
    var id: String { rawValue }
    var label: String {
        switch self {
        case .outline: return "Outline"
        case .glow:    return "Glow"
        }
    }
}

enum PrivacyMaskStyle: String, CaseIterable, Identifiable {
    case blur
    case blackout
    var id: String { rawValue }
    var label: String {
        switch self {
        case .blur:     return "Blur"
        case .blackout: return "Blackout"
        }
    }
}

enum WarpHotkey: String, CaseIterable, Identifiable {
    case off
    case f13
    case f14
    case f15
    case cmdBackslash
    case cmdOptG

    var id: String { rawValue }
    var label: String {
        switch self {
        case .off:           return "Off"
        case .f13:           return "F13"
        case .f14:           return "F14"
        case .f15:           return "F15"
        case .cmdBackslash:  return "⌘ \\"
        case .cmdOptG:       return "⌘ ⌥ G"
        }
    }

    /// Match against an NSEvent's keyCode + cleaned modifier flags
    /// (.deviceIndependentFlagsMask already applied).
    func matches(keyCode: UInt16, modifiers: NSEvent.ModifierFlags) -> Bool {
        switch self {
        case .off:
            return false
        case .f13:
            return modifiers.isEmpty && keyCode == 0x69
        case .f14:
            return modifiers.isEmpty && keyCode == 0x6B
        case .f15:
            return modifiers.isEmpty && keyCode == 0x71
        case .cmdBackslash:
            return modifiers == .command && keyCode == 0x2A
        case .cmdOptG:
            return modifiers == [.command, .option] && keyCode == 0x05
        }
    }
}

/// Single source of truth for which features are active. The status-bar
/// popover binds toggles to these properties; monitors and the highlight
/// loop read them on every tick to skip themselves when disabled.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    @Published var trackingEnabled: Bool { didSet { persist() } }
    @Published var highlightEnabled: Bool { didSet { persist() } }
    @Published var lookAwayEnabled: Bool { didSet { persist() } }
    @Published var privacyEnabled: Bool { didSet { persist() } }
    @Published var presenceEnabled: Bool { didSet { persist() } }
    @Published var showDebugDot: Bool { didSet { persist() } }
    @Published var calibrationScore: Double? { didSet { persist() } }

    @Published var highlightStrength: Double { didSet { persist() } }
    @Published var highlightStyleRaw: String { didSet { persist() } }
    @Published var dwellTime: Double { didSet { persist() } }
    @Published var onlyHighlightWhenFocused: Bool { didSet { persist() } }
    @Published var warpHotkeyRaw: String { didSet { persist() } }

    @Published var lookAwayLeaveDelay: Double { didSet { persist() } }
    @Published var lookAwayReturnDelay: Double { didSet { persist() } }

    @Published var privacyMaskStyleRaw: String { didSet { persist() } }
    @Published var privacyMaskIntensity: Double { didSet { persist() } }
    @Published var privacyMaskFadeDuration: Double { didSet { persist() } }
    @Published var privacyDetectDelay: Double { didSet { persist() } }
    @Published var privacyClearDelay: Double { didSet { persist() } }
    @Published var privacyShowWarning: Bool { didSet { persist() } }

    @Published var presenceAbsenceDelay: Double { didSet { persist() } }
    @Published var presenceWiltDepth: Double { didSet { persist() } }
    @Published var presenceWiltDuration: Double { didSet { persist() } }

    @Published var calibrationLastDate: Date? { didSet { persist() } }

    /// Runtime state — drives the in-progress UI in CalibrationPane.
    /// Not persisted: calibration is always idle on launch.
    @Published var calibrationActive: Bool = false
    @Published var calibrationCurrentStep: Int = 0
    let calibrationTotalSteps: Int = 9

    @Published var selectedCameraUniqueID: String? { didSet { persist() } }

    @Published var highlightColorR: Double { didSet { persist() } }
    @Published var highlightColorG: Double { didSet { persist() } }
    @Published var highlightColorB: Double { didSet { persist() } }

    var highlightColor: Color {
        get { Color(red: highlightColorR, green: highlightColorG, blue: highlightColorB) }
        set {
            let ns = NSColor(newValue).usingColorSpace(.deviceRGB) ?? .systemBlue
            highlightColorR = Double(ns.redComponent)
            highlightColorG = Double(ns.greenComponent)
            highlightColorB = Double(ns.blueComponent)
        }
    }

    var highlightNSColor: NSColor {
        NSColor(deviceRed: highlightColorR,
                green: highlightColorG,
                blue: highlightColorB,
                alpha: 1)
    }

    var warpHotkey: WarpHotkey {
        get { WarpHotkey(rawValue: warpHotkeyRaw) ?? .off }
        set { warpHotkeyRaw = newValue.rawValue }
    }

    var highlightStyle: HighlightStyle {
        get { HighlightStyle(rawValue: highlightStyleRaw) ?? .outline }
        set { highlightStyleRaw = newValue.rawValue }
    }

    var privacyMaskStyle: PrivacyMaskStyle {
        get { PrivacyMaskStyle(rawValue: privacyMaskStyleRaw) ?? .blur }
        set { privacyMaskStyleRaw = newValue.rawValue }
    }

    private let defaults = UserDefaults.standard
    private let prefix = "peaky."

    private init() {
        let d = UserDefaults.standard
        let p = "peaky."

        // Bump this whenever the default policy changes — older installs
        // have all the toggles persisted as true; we wipe them once so the
        // new "everything off by default" policy actually takes effect.
        let currentDefaultsVersion = 2
        let storedVersion = d.object(forKey: p + "defaultsVersion") as? Int ?? 0
        if storedVersion < currentDefaultsVersion {
            for key in [
                "trackingEnabled", "highlightEnabled", "lookAwayEnabled",
                "privacyEnabled", "presenceEnabled", "showDebugDot",
                "highlightStrength", "highlightStyleRaw", "dwellTime",
                "onlyHighlightWhenFocused", "warpHotkeyRaw",
                "highlightColorR", "highlightColorG", "highlightColorB"
            ] {
                d.removeObject(forKey: p + key)
            }
            d.set(currentDefaultsVersion, forKey: p + "defaultsVersion")
        }

        trackingEnabled = d.object(forKey: p + "trackingEnabled") as? Bool ?? false
        highlightEnabled = d.object(forKey: p + "highlightEnabled") as? Bool ?? false
        lookAwayEnabled = d.object(forKey: p + "lookAwayEnabled") as? Bool ?? false
        privacyEnabled = d.object(forKey: p + "privacyEnabled") as? Bool ?? false
        presenceEnabled = d.object(forKey: p + "presenceEnabled") as? Bool ?? false
        showDebugDot = d.object(forKey: p + "showDebugDot") as? Bool ?? false
        calibrationScore = d.object(forKey: p + "calibrationScore") as? Double
        highlightStrength = d.object(forKey: p + "highlightStrength") as? Double ?? 0.6
        highlightStyleRaw = d.object(forKey: p + "highlightStyleRaw") as? String ?? HighlightStyle.outline.rawValue
        dwellTime = d.object(forKey: p + "dwellTime") as? Double ?? 0.30
        onlyHighlightWhenFocused = d.object(forKey: p + "onlyHighlightWhenFocused") as? Bool ?? false
        warpHotkeyRaw = d.object(forKey: p + "warpHotkeyRaw") as? String ?? WarpHotkey.off.rawValue
        highlightColorR = d.object(forKey: p + "highlightColorR") as? Double ?? HighlightColorPreset.defaultPreset.r
        highlightColorG = d.object(forKey: p + "highlightColorG") as? Double ?? HighlightColorPreset.defaultPreset.g
        highlightColorB = d.object(forKey: p + "highlightColorB") as? Double ?? HighlightColorPreset.defaultPreset.b
        lookAwayLeaveDelay = d.object(forKey: p + "lookAwayLeaveDelay") as? Double ?? 1.5
        lookAwayReturnDelay = d.object(forKey: p + "lookAwayReturnDelay") as? Double ?? 0.4
        privacyMaskStyleRaw = d.object(forKey: p + "privacyMaskStyleRaw") as? String ?? PrivacyMaskStyle.blur.rawValue
        privacyMaskIntensity = d.object(forKey: p + "privacyMaskIntensity") as? Double ?? 0.6
        privacyMaskFadeDuration = d.object(forKey: p + "privacyMaskFadeDuration") as? Double ?? 0.28
        privacyDetectDelay = d.object(forKey: p + "privacyDetectDelay") as? Double ?? 0.4
        privacyClearDelay = d.object(forKey: p + "privacyClearDelay") as? Double ?? 0.8
        privacyShowWarning = d.object(forKey: p + "privacyShowWarning") as? Bool ?? true
        presenceAbsenceDelay = d.object(forKey: p + "presenceAbsenceDelay") as? Double ?? 3.5
        presenceWiltDepth = d.object(forKey: p + "presenceWiltDepth") as? Double ?? 0.62
        presenceWiltDuration = d.object(forKey: p + "presenceWiltDuration") as? Double ?? 1.6
        calibrationLastDate = d.object(forKey: p + "calibrationLastDate") as? Date
        selectedCameraUniqueID = d.object(forKey: p + "selectedCameraUniqueID") as? String
    }

    private func persist() {
        defaults.set(trackingEnabled, forKey: prefix + "trackingEnabled")
        defaults.set(highlightEnabled, forKey: prefix + "highlightEnabled")
        defaults.set(lookAwayEnabled, forKey: prefix + "lookAwayEnabled")
        defaults.set(privacyEnabled, forKey: prefix + "privacyEnabled")
        defaults.set(presenceEnabled, forKey: prefix + "presenceEnabled")
        defaults.set(showDebugDot, forKey: prefix + "showDebugDot")
        defaults.set(highlightStrength, forKey: prefix + "highlightStrength")
        defaults.set(highlightStyleRaw, forKey: prefix + "highlightStyleRaw")
        defaults.set(dwellTime, forKey: prefix + "dwellTime")
        defaults.set(onlyHighlightWhenFocused, forKey: prefix + "onlyHighlightWhenFocused")
        defaults.set(warpHotkeyRaw, forKey: prefix + "warpHotkeyRaw")
        defaults.set(highlightColorR, forKey: prefix + "highlightColorR")
        defaults.set(highlightColorG, forKey: prefix + "highlightColorG")
        defaults.set(highlightColorB, forKey: prefix + "highlightColorB")
        defaults.set(lookAwayLeaveDelay, forKey: prefix + "lookAwayLeaveDelay")
        defaults.set(lookAwayReturnDelay, forKey: prefix + "lookAwayReturnDelay")
        defaults.set(privacyMaskStyleRaw, forKey: prefix + "privacyMaskStyleRaw")
        defaults.set(privacyMaskIntensity, forKey: prefix + "privacyMaskIntensity")
        defaults.set(privacyMaskFadeDuration, forKey: prefix + "privacyMaskFadeDuration")
        defaults.set(privacyDetectDelay, forKey: prefix + "privacyDetectDelay")
        defaults.set(privacyClearDelay, forKey: prefix + "privacyClearDelay")
        defaults.set(privacyShowWarning, forKey: prefix + "privacyShowWarning")
        defaults.set(presenceAbsenceDelay, forKey: prefix + "presenceAbsenceDelay")
        defaults.set(presenceWiltDepth, forKey: prefix + "presenceWiltDepth")
        defaults.set(presenceWiltDuration, forKey: prefix + "presenceWiltDuration")
        if let date = calibrationLastDate {
            defaults.set(date, forKey: prefix + "calibrationLastDate")
        } else {
            defaults.removeObject(forKey: prefix + "calibrationLastDate")
        }
        if let id = selectedCameraUniqueID {
            defaults.set(id, forKey: prefix + "selectedCameraUniqueID")
        } else {
            defaults.removeObject(forKey: prefix + "selectedCameraUniqueID")
        }
        if let score = calibrationScore {
            defaults.set(score, forKey: prefix + "calibrationScore")
        } else {
            defaults.removeObject(forKey: prefix + "calibrationScore")
        }
    }
}
