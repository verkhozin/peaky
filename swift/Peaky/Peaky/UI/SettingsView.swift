import SwiftUI

private enum Layout {
    static let windowWidth:  CGFloat = 1180
    static let windowHeight: CGFloat = 808
    static let sidebarWidth: CGFloat = 240
    static let detailHPad:   CGFloat = 32
    static let detailVPad:   CGFloat = 28
    /// Height of the transparent title bar overlay; we ignore safe area
    /// so backgrounds/divider go edge-to-edge, then add this back to
    /// content paddings to keep clearance from the traffic lights.
    static let titleBarInset: CGFloat = 28

    static var detailContentWidth: CGFloat {
        windowWidth - sidebarWidth - 1 - detailHPad * 2
    }

    static let settingsCardWidth: CGFloat = 348
    static let cardsRowSpacing:   CGFloat = 20
    static var previewCardWidth: CGFloat {
        detailContentWidth - settingsCardWidth - cardsRowSpacing
    }
    static let cardsRowHeight: CGFloat = 412
    /// Privacy cards carry one extra control (blur fade), so they run a touch
    /// taller than the shared row height.
    static let privacyCardHeight: CGFloat = 470
    static let howItWorksHeight: CGFloat = 132
}

enum SidebarItem: String, CaseIterable, Identifiable {
    case home
    case windowHighlight
    case lookAwayPause
    case privacyPeek
    case presenceWilt
    case calibration
    case livePreview
    case heatmap

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home:            return "Home"
        case .windowHighlight: return "Window Highlight"
        case .lookAwayPause:   return "Look-away Pause"
        case .privacyPeek:     return "Privacy Peek"
        case .presenceWilt:    return "Presence Wilt"
        case .calibration:     return "Calibration"
        case .livePreview:     return "Live Preview"
        case .heatmap:         return "Heatmap"
        }
    }

    var subtitle: String {
        switch self {
        case .home:            return "Live tracking and overview"
        case .windowHighlight: return "See where you're looking"
        case .lookAwayPause:   return "Pause when you look away"
        case .privacyPeek:     return "Protect what you're looking at"
        case .presenceWilt:    return "Dim when you're not present"
        case .calibration:     return "Improve tracking accuracy"
        case .livePreview:     return "See tracking in real time"
        case .heatmap:         return "Where your eyes spent the day"
        }
    }

    var icon: String {
        switch self {
        case .home:            return "house.fill"
        case .windowHighlight: return "macwindow"
        case .lookAwayPause:   return "pause.circle"
        case .privacyPeek:     return "eye.slash"
        case .presenceWilt:    return "person.crop.circle.dashed"
        case .calibration:     return "scope"
        case .livePreview:     return "rectangle.on.rectangle"
        case .heatmap:         return "flame.fill"
        }
    }
}

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    let onCalibrate: () -> Void
    let onCancelCalibration: () -> Void
    @State private var selection: SidebarItem = .home

    init(
        settings: AppSettings,
        onCalibrate: @escaping () -> Void = {},
        onCancelCalibration: @escaping () -> Void = {}
    ) {
        self.settings = settings
        self.onCalibrate = onCalibrate
        self.onCancelCalibration = onCancelCalibration
    }

    var body: some View {
        HStack(spacing: 0) {
            SidebarView(settings: settings, selection: $selection)
                .frame(width: Layout.sidebarWidth)

            Rectangle()
                .fill(Color.white.opacity(0.06))
                .frame(width: 1)

            DetailPane(
                settings: settings,
                selection: $selection,
                onCalibrate: onCalibrate,
                onCancelCalibration: onCancelCalibration
            )
                .frame(width: Layout.windowWidth - Layout.sidebarWidth - 1)
        }
        .frame(width: Layout.windowWidth, height: Layout.windowHeight)
        .background(WindowChrome())
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
    }
}

// MARK: - Window chrome

private struct WindowChrome: View {
    var body: some View {
        ZStack {
            Color.black.opacity(0.55)
            LinearGradient(
                colors: [Color.white.opacity(0.04), Color.white.opacity(0.0)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .background(.ultraThinMaterial)
        .ignoresSafeArea()
    }
}

// MARK: - Sidebar

private struct SidebarView: View {
    @ObservedObject var settings: AppSettings
    @Binding var selection: SidebarItem

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            brandCard
                .padding(.horizontal, 14)
                .padding(.top, Layout.titleBarInset + 18)
                .padding(.bottom, 14)

            VStack(spacing: 4) {
                ForEach(SidebarItem.allCases) { item in
                    SidebarRow(
                        item: item,
                        isSelected: item == selection,
                        action: { selection = item }
                    )
                }
            }
            .padding(.horizontal, 10)

            Spacer(minLength: 0)

            CameraPickerCard()
                .padding(14)
        }
    }

    private var brandCard: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white.opacity(0.06))
                    .frame(width: 44, height: 44)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
                    )
                Image(systemName: "eye.fill")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.white)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Eye Tracking")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                Text("Control how your gaze\ninteracts with your Mac.")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineSpacing(1)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }

    private var masterToggle: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text("Eye Tracking")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white)
                Text(settings.trackingEnabled ? "On" : "Off")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
            }
            Spacer()
            Toggle("", isOn: $settings.trackingEnabled)
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.white.opacity(0.06), lineWidth: 1)
        )
    }
}

private struct SidebarRow: View {
    let item: SidebarItem
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.white.opacity(isSelected ? 0.10 : 0.05))
                        .frame(width: 30, height: 30)
                    Image(systemName: item.icon)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(isSelected ? 0.95 : 0.7))
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.title)
                        .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(.white.opacity(isSelected ? 1.0 : 0.85))
                    Text(item.subtitle)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.white.opacity(0.45))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(rowBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(rowBorder, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }

    private var rowBackground: Color {
        if isSelected { return Color.white.opacity(0.06) }
        if isHovered  { return Color.white.opacity(0.03) }
        return .clear
    }

    private var rowBorder: Color {
        isSelected ? Color.white.opacity(0.08) : .clear
    }
}

// MARK: - Detail pane

private struct DetailPane: View {
    @ObservedObject var settings: AppSettings
    @Binding var selection: SidebarItem
    let onCalibrate: () -> Void
    let onCancelCalibration: () -> Void

    var body: some View {
        Group {
            switch selection {
            case .home:
                HomePane(settings: settings, selection: $selection)
            case .windowHighlight:
                WindowHighlightPane(settings: settings)
            case .lookAwayPause:
                LookAwayPane(settings: settings)
            case .privacyPeek:
                PrivacyPeekPane(settings: settings)
            case .presenceWilt:
                PresenceWiltPane(settings: settings)
            case .calibration:
                CalibrationPane(
                    settings: settings,
                    onCalibrate: onCalibrate,
                    onCancelCalibration: onCancelCalibration
                )
            case .livePreview:
                LivePreviewPane(settings: settings)
            case .heatmap:
                HeatmapPane()
            }
        }
        .background(Color.black.opacity(0.25))
    }

}

// MARK: - Window Highlight detail pane

private struct WindowHighlightPane: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            header

            HStack(alignment: .top, spacing: Layout.cardsRowSpacing) {
                HighlightSettingsCard(settings: settings)
                    .frame(width: Layout.settingsCardWidth, height: Layout.cardsRowHeight)
                HighlightPreviewCard(settings: settings)
                    .frame(width: Layout.previewCardWidth, height: Layout.cardsRowHeight)
            }

            HowItWorksCard(tint: settings.highlightColor)
                .frame(width: Layout.detailContentWidth, height: Layout.howItWorksHeight)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, Layout.detailHPad)
        .padding(.top, Layout.detailVPad + Layout.titleBarInset)
        .padding(.bottom, Layout.detailVPad)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Window Highlight")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(.white)
                Text("Automatically highlights the window you're looking at.\nHelps you focus and stay in flow.")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Toggle("", isOn: $settings.highlightEnabled)
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.large)
                .padding(.top, 4)
        }
    }
}

// MARK: - Home pane (main screen)

private struct HomePane: View {
    @ObservedObject var settings: AppSettings
    @Binding var selection: SidebarItem

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            header
            heroCard
            featuresSection
            Spacer(minLength: 0)
            privacyBanner
        }
        .padding(.horizontal, Layout.detailHPad)
        .padding(.top, Layout.detailVPad + Layout.titleBarInset)
        .padding(.bottom, Layout.detailVPad)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Eye Tracking")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(.white)
                Text("See where you're looking — fully on-device, fully private.")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Toggle("", isOn: $settings.trackingEnabled)
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.large)
                .padding(.top, 4)
        }
    }

    private var heroCard: some View {
        HStack(alignment: .top, spacing: 22) {
            HeroFacePreview(active: settings.trackingEnabled)
                .frame(maxWidth: .infinity)
                .frame(height: 320)

            HowItWorksPanel()
                .frame(width: 220, height: 320, alignment: .topLeading)
        }
        .padding(20)
        .background(GlassCardBackground())
    }

    private var featuresSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("All Features")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))

            HStack(spacing: 12) {
                FeatureGridCard(
                    title: "Window Highlight",
                    description: "Subtly outline the window you're looking at.",
                    icon: "macwindow",
                    accent: Color(red: 0.30, green: 0.55, blue: 0.95),
                    action: { selection = .windowHighlight }
                )
                FeatureGridCard(
                    title: "Look-away Pause",
                    description: "Pauses videos and audio when you look away.",
                    icon: "pause.circle.fill",
                    accent: Color(red: 0.65, green: 0.45, blue: 0.95),
                    action: { selection = .lookAwayPause }
                )
                FeatureGridCard(
                    title: "Privacy Peek",
                    description: "Quickly mask your screen when someone is near.",
                    icon: "eye.slash.fill",
                    accent: Color(red: 0.30, green: 0.75, blue: 0.55),
                    action: { selection = .privacyPeek }
                )
                FeatureGridCard(
                    title: "Presence Wilt",
                    description: "Dim or hide content when you're not present.",
                    icon: "person.crop.circle.dashed",
                    accent: Color(red: 0.30, green: 0.65, blue: 0.95),
                    action: { selection = .presenceWilt }
                )
                FeatureGridCard(
                    title: "Calibration",
                    description: "Calibrate your eye tracker for best accuracy.",
                    icon: "scope",
                    accent: Color(red: 0.45, green: 0.55, blue: 0.95),
                    action: { selection = .calibration }
                )
            }
        }
    }

    private var privacyBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 16))
                .foregroundStyle(.white.opacity(0.65))
            VStack(alignment: .leading, spacing: 2) {
                Text("Your privacy is our priority.")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
                Text("All eye tracking data is processed on-device and never leaves your Mac.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.white.opacity(0.5))
            }
            Spacer()
            Button("Learn About Privacy…") {}
                .controlSize(.small)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(GlassCardBackground())
    }
}

// MARK: - Hero face preview

private struct HeroFacePreview: View {
    let active: Bool

    var body: some View {
        ZStack {
            if active {
                LivePreviewView()
            } else {
                offState
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.white.opacity(0.07), lineWidth: 1)
        )
    }

    private var offState: some View {
        ZStack {
            Color(white: 0.06)
            VStack(spacing: 10) {
                Image(systemName: "video.slash.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(.white.opacity(0.35))
                VStack(spacing: 3) {
                    Text("Camera off")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.7))
                    Text("Turn on Eye Tracking to start.")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.4))
                }
            }
        }
    }
}

// MARK: - How it works

private struct HowItWorksPanel: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text("How it works")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                Text("Your Mac uses the front camera to read your gaze in real time.")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 14) {
                HowItWorksRow(
                    icon: "scope",
                    title: "Real-time gaze",
                    description: "Highlights follow your eyes as you look around."
                )
                HowItWorksRow(
                    icon: "wand.and.rays",
                    title: "Smart filtering",
                    description: "Blinks and saccades are absorbed."
                )
                HowItWorksRow(
                    icon: "lock.fill",
                    title: "Fully private",
                    description: "All processing on-device, never uploaded."
                )
            }

            Spacer(minLength: 0)
        }
    }
}

private struct HowItWorksRow: View {
    let icon: String
    let title: String
    let description: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(0.85))
                .frame(width: 22, height: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.9))
                Text(description)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineSpacing(1)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - Feature grid card

private struct FeatureGridCard: View {
    let title: String
    let description: String
    let icon: String
    let accent: Color
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            illustration
                .frame(height: 96)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.white)
                Text(description)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(2)
                    .frame(height: 28, alignment: .top)
                    .fixedSize(horizontal: false, vertical: true)

                Button("Learn More…", action: action)
                    .controlSize(.small)
                    .padding(.top, 4)
            }
            .padding(12)
        }
        .background(GlassCardBackground())
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.white.opacity(hovering ? 0.12 : 0.07), lineWidth: 1)
        )
        .frame(maxWidth: .infinity)
        .onHover { hovering = $0 }
    }

    private var illustration: some View {
        ZStack {
            LinearGradient(
                colors: [
                    accent.opacity(0.32),
                    accent.opacity(0.08)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Image(systemName: icon)
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(.white.opacity(0.85))
        }
    }
}

// MARK: - Settings card

private struct HighlightSettingsCard: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            sliderBlock(
                title: "Highlight strength",
                value: $settings.highlightStrength,
                range: 0...1,
                leftLabel: "Subtle",
                rightLabel: "Strong",
                valueLabel: "\(Int((settings.highlightStrength * 100).rounded()))%"
            )

            VStack(alignment: .leading, spacing: 8) {
                Text("Highlight style")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
                HighlightStylePicker(selection: Binding(
                    get: { settings.highlightStyle },
                    set: { settings.highlightStyle = $0 }
                ))
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Highlight color")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
                HighlightColorPicker(settings: settings)
            }

            sliderBlock(
                title: "Dwell time",
                value: $settings.dwellTime,
                range: 0.05...1.0,
                leftLabel: "Short",
                rightLabel: "Long",
                valueLabel: "\(Int((settings.dwellTime * 1000).rounded())) ms"
            )

            Divider().overlay(Color.white.opacity(0.06))

            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Skip background windows")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))
                    Text("Highlight only the focused app's window. If your\ngaze drifts onto a window behind, it stays untouched.")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.white.opacity(0.45))
                        .lineSpacing(1)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Toggle("", isOn: $settings.onlyHighlightWhenFocused)
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .controlSize(.small)
            }

            Spacer(minLength: 0)
        }
        .padding(18)
        .background(GlassCardBackground())
    }

    private func sliderBlock(
        title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        leftLabel: String,
        rightLabel: String,
        valueLabel: String? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
                Spacer(minLength: 0)
                if let valueLabel {
                    Text(valueLabel)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                        .monospacedDigit()
                }
            }
            Slider(value: value, in: range)
                .tint(Color.accentColor)
            HStack {
                Text(leftLabel)
                Spacer()
                Text(rightLabel)
            }
            .font(.system(size: 10.5))
            .foregroundStyle(.white.opacity(0.4))
        }
    }
}

private struct HighlightStylePicker: View {
    @Binding var selection: HighlightStyle

    var body: some View {
        HStack(spacing: 0) {
            ForEach(HighlightStyle.allCases) { style in
                segment(for: style)
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.black.opacity(0.25))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(Color.white.opacity(0.06), lineWidth: 1)
        )
    }

    private func segment(for style: HighlightStyle) -> some View {
        let isSelected = selection == style
        let bg: Color = isSelected ? Color.white.opacity(0.10) : .clear
        let fg: Color = .white.opacity(isSelected ? 1.0 : 0.6)
        return Button(action: { selection = style }) {
            Text(style.label)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(fg)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous).fill(bg)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct HighlightColorPicker: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        HStack(spacing: 6) {
            ForEach(HighlightColorPreset.presets) { preset in
                ColorSwatch(
                    color: preset.color,
                    isSelected: matchesCurrent(preset),
                    action: { apply(preset) }
                )
            }
            CustomColorButton(settings: settings)
        }
    }

    private func matchesCurrent(_ preset: HighlightColorPreset) -> Bool {
        let eps = 0.005
        return abs(preset.r - settings.highlightColorR) < eps
            && abs(preset.g - settings.highlightColorG) < eps
            && abs(preset.b - settings.highlightColorB) < eps
    }

    private func apply(_ preset: HighlightColorPreset) {
        settings.highlightColorR = preset.r
        settings.highlightColorG = preset.g
        settings.highlightColorB = preset.b
    }
}

private struct ColorSwatch: View {
    let color: Color
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(color)
                    .frame(width: 22, height: 22)
                if isSelected {
                    Circle()
                        .strokeBorder(Color.white, lineWidth: 2)
                        .frame(width: 26, height: 26)
                }
            }
            .frame(width: 26, height: 26)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
    }
}

/// Round trigger that opens the system color panel via SwiftUI's
/// ColorPicker. We hide the default rectangular swatch by stacking a
/// nearly-transparent ColorPicker on top of a circular button with a
/// paintbrush icon — clicks fall through to the picker.
private struct CustomColorButton: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.white.opacity(0.07))
                .frame(width: 22, height: 22)
            Circle()
                .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
                .frame(width: 22, height: 22)
            Image(systemName: "paintbrush.fill")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))

            ColorPicker(
                "",
                selection: Binding(
                    get: { settings.highlightColor },
                    set: { settings.highlightColor = $0 }
                ),
                supportsOpacity: false
            )
            .labelsHidden()
            .frame(width: 26, height: 26)
            .opacity(0.012)
            .allowsHitTesting(true)
        }
        .frame(width: 26, height: 26)
        .contentShape(Circle())
    }
}

// MARK: - Preview card

private struct HighlightPreviewCard: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        ZStack {
            wallpaperBackdrop

            EmptyWindowMock()
                .frame(width: 420, height: 250)
                .modifier(HighlightEffect(
                    style: settings.highlightStyle,
                    strength: settings.highlightStrength,
                    tint: settings.highlightColor
                ))

            VStack {
                Spacer()
                MiniDock()
                    .padding(.bottom, 12)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.07), lineWidth: 1)
        )
    }

    private var wallpaperBackdrop: some View {
        LinearGradient(
            colors: [
                Color(red: 0.08, green: 0.10, blue: 0.18),
                Color(red: 0.18, green: 0.10, blue: 0.22),
                Color(red: 0.08, green: 0.06, blue: 0.14)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

private struct HighlightEffect: ViewModifier {
    let style: HighlightStyle
    let strength: Double
    let tint: Color

    func body(content: Content) -> some View {
        switch style {
        case .outline:
            // Crisp solid border, no halo. Strength scales line weight
            // and opacity: subtle = hairline, strong = bold ring.
            content
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(
                            tint.opacity(0.65 + 0.35 * strength),
                            lineWidth: 1.0 + 4.0 * strength
                        )
                )
        case .glow:
            // Soft halo, no hard edge. Two stacked shadows give a real
            // bloom feel that scales with strength; no border at all.
            content
                .shadow(
                    color: tint.opacity(0.30 + 0.45 * strength),
                    radius: 12 + 28 * strength
                )
                .shadow(
                    color: tint.opacity(0.20 + 0.30 * strength),
                    radius: 4 + 10 * strength
                )
        }
    }
}

private struct EmptyWindowMock: View {
    var body: some View {
        VStack(spacing: 0) {
            titleBar
            Divider().overlay(Color.white.opacity(0.06))
            content
        }
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(white: 0.10))
        )
    }

    private var titleBar: some View {
        HStack(spacing: 5) {
            Circle().fill(Color(red: 1.0, green: 0.37, blue: 0.34)).frame(width: 10, height: 10)
            Circle().fill(Color(red: 1.0, green: 0.74, blue: 0.18)).frame(width: 10, height: 10)
            Circle().fill(Color(red: 0.27, green: 0.79, blue: 0.27)).frame(width: 10, height: 10)
            Spacer()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    /// Generic skeleton placeholders — suggest "this is a real window with
    /// content" without committing to any particular app.
    private var content: some View {
        VStack(alignment: .leading, spacing: 9) {
            skeleton(width: 200, height: 11, opacity: 0.22)

            VStack(alignment: .leading, spacing: 6) {
                skeleton(width: 360, height: 7, opacity: 0.10)
                skeleton(width: 320, height: 7, opacity: 0.10)
                skeleton(width: 290, height: 7, opacity: 0.10)
                skeleton(width: 180, height: 7, opacity: 0.10)
            }
            .padding(.top, 2)

            Spacer().frame(height: 6)

            skeleton(width: 130, height: 9, opacity: 0.18)

            VStack(alignment: .leading, spacing: 6) {
                skeleton(width: 340, height: 7, opacity: 0.10)
                skeleton(width: 260, height: 7, opacity: 0.10)
                skeleton(width: 220, height: 7, opacity: 0.10)
            }
            .padding(.top, 2)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func skeleton(width: CGFloat, height: CGFloat, opacity: Double) -> some View {
        RoundedRectangle(cornerRadius: height / 2, style: .continuous)
            .fill(Color.white.opacity(opacity))
            .frame(width: width, height: height)
    }
}

private struct MiniDock: View {
    private let icons: [(String, Color)] = [
        ("folder.fill", .blue),
        ("safari.fill", .cyan),
        ("message.fill", .green),
        ("envelope.fill", .blue),
        ("map.fill", .green),
        ("photo.fill", .pink),
        ("calendar", .red),
        ("note.text", .yellow),
        ("doc.text.fill", .gray),
        ("cube.box.fill", .orange),
        ("tv.fill", .gray),
        ("music.note", .red),
        ("apple.logo", .blue),
        ("gearshape.fill", .gray),
        ("trash.fill", .gray)
    ]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<icons.count, id: \.self) { i in
                let (sym, color) = icons[i]
                Image(systemName: sym)
                    .font(.system(size: 11))
                    .foregroundStyle(color)
                    .frame(width: 20, height: 20)
                    .background(
                        RoundedRectangle(cornerRadius: 5)
                            .fill(Color.white.opacity(0.06))
                    )
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.white.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
        )
    }
}

// MARK: - How it works

private struct HowItWorksCard: View {
    let tint: Color

    var body: some View {
        HStack(alignment: .center, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text("How it works")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                Text("Your Mac detects where you're looking and subtly highlights the window under your gaze. The highlight follows you as your focus shifts.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: 280, alignment: .leading)

            Spacer(minLength: 0)

            HStack(spacing: 10) {
                StepThumb(highlighted: false, caption: "You look at a window", tint: tint)
                StepArrow()
                StepThumb(highlighted: true,  caption: "It gets highlighted",  tint: tint)
                StepArrow()
                StepThumb(highlighted: false, caption: "Focus follows your gaze", tint: tint)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(GlassCardBackground())
    }
}

private struct StepArrow: View {
    var body: some View {
        Image(systemName: "arrow.right")
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(.white.opacity(0.3))
    }
}

private struct StepThumb: View {
    let highlighted: Bool
    let caption: String
    let tint: Color

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(LinearGradient(
                        colors: [
                            Color(red: 0.10, green: 0.12, blue: 0.20),
                            Color(red: 0.18, green: 0.10, blue: 0.22)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ))
                    .frame(width: 96, height: 60)
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
                    )

                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color(white: 0.18))
                    .frame(width: 70, height: 40)
                    .overlay(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .strokeBorder(highlighted ? tint : .clear, lineWidth: 1.5)
                    )
                    .shadow(
                        color: highlighted ? tint.opacity(0.6) : .clear,
                        radius: highlighted ? 6 : 0
                    )
            }

            Text(caption)
                .font(.system(size: 9.5))
                .foregroundStyle(.white.opacity(0.55))
                .multilineTextAlignment(.center)
                .frame(width: 96)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Shared chrome

private struct GlassCardBackground: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(Color.white.opacity(0.04))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.07), lineWidth: 1)
            )
    }
}

// MARK: - Camera picker (sidebar bottom)

private final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(title: String, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(invoke), keyEquivalent: "")
        target = self
    }

    required init(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    @objc private func invoke() { handler() }
}

private struct CameraPickerCard: View {
    @ObservedObject var settings = AppSettings.shared
    @State private var cameras: [CameraOption] = []
    @State private var streaming: Bool = false
    @State private var isHovered: Bool = false

    /// Inner padding used by both rows so dot, icon and labels share columns.
    private let rowInset: CGFloat = 10
    /// Width of the leading visual column (status dot / camera icon). Both
    /// rows reserve the same width so the labels next to them line up.
    private let leadingColumnWidth: CGFloat = 16
    private let columnSpacing: CGFloat = 8

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: columnSpacing) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 7, height: 7)
                    .frame(width: leadingColumnWidth, alignment: .center)
                Text("Camera")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.9))
                Spacer()
            }

            HStack(spacing: columnSpacing) {
                Image(systemName: continuityIcon)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.65))
                    .frame(width: leadingColumnWidth, alignment: .center)
                Text(currentLabel)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.45))
            }
        }
        .padding(.horizontal, rowInset)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(isHovered ? 0.085 : 0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.white.opacity(isHovered ? 0.13 : 0.06), lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onTapGesture { presentMenu() }
        .onHover { hovering in
            isHovered = hovering
            if hovering {
                NSCursor.pointingHand.push()
            } else {
                NSCursor.pop()
            }
        }
        .animation(.easeOut(duration: 0.12), value: isHovered)
        .onAppear { reload() }
        .task {
            while !Task.isCancelled {
                streaming = GazeProvider.shared.visionSource?.isCameraStreaming() ?? false
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
        }
    }

    private func presentMenu() {
        reload()

        let menu = NSMenu()
        menu.autoenablesItems = false
        let selectedID = settings.selectedCameraUniqueID ?? cameras.first?.id

        if cameras.isEmpty {
            let empty = NSMenuItem(title: "No cameras detected", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
        } else {
            for cam in cameras {
                let item = ClosureMenuItem(title: cam.name) { [settings] in
                    settings.selectedCameraUniqueID = cam.id
                }
                item.state = (cam.id == selectedID) ? .on : .off
                menu.addItem(item)
            }
        }

        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem(title: "Refresh") { reload() })

        guard let event = NSApp.currentEvent,
              let view = event.window?.contentView else { return }
        NSMenu.popUpContextMenu(menu, with: event, for: view)
    }

    private var statusColor: Color {
        let online = streaming && !cameras.isEmpty
        return online
            ? Color(red: 0.27, green: 0.79, blue: 0.27)   // online — green
            : Color(red: 1.00, green: 0.30, blue: 0.30)   // offline — red
    }

    private var currentLabel: String {
        if let id = settings.selectedCameraUniqueID,
           let cam = cameras.first(where: { $0.id == id }) {
            return cam.name
        }
        return cameras.first?.name ?? "No camera"
    }

    private var continuityIcon: String {
        if let id = settings.selectedCameraUniqueID,
           let cam = cameras.first(where: { $0.id == id }),
           cam.isContinuity {
            return "iphone"
        }
        return "video.fill"
    }

    private func reload() {
        cameras = CameraCapture.availableCameras()
    }
}

// MARK: - Look-away pause pane

private struct LookAwayPane: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            header
            heroCard
            timingCard
            Spacer(minLength: 0)
            privacyBanner
        }
        .padding(.horizontal, Layout.detailHPad)
        .padding(.top, Layout.detailVPad + Layout.titleBarInset)
        .padding(.bottom, Layout.detailVPad)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Look-away Pause")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(.white)
                Text("Auto-pauses videos and audio the moment you turn away.\nResumes the second you're back.")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Toggle("", isOn: $settings.lookAwayEnabled)
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.large)
                .padding(.top, 4)
        }
    }

    private var heroCard: some View {
        HStack(alignment: .top, spacing: 22) {
            PausedPlayerMock()
                .frame(maxWidth: .infinity)
                .frame(height: 280)
            LookAwayHowItWorks()
                .frame(width: 220, height: 280, alignment: .topLeading)
        }
        .padding(20)
        .background(GlassCardBackground())
    }

    private var timingCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Timing")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))

            sliderRow(
                title: "Pause delay",
                value: $settings.lookAwayLeaveDelay,
                range: 0.5...5.0,
                leftLabel: "Quick",
                rightLabel: "Patient",
                valueLabel: String(format: "%.1f s", settings.lookAwayLeaveDelay)
            )

            sliderRow(
                title: "Resume delay",
                value: $settings.lookAwayReturnDelay,
                range: 0.1...1.5,
                leftLabel: "Instant",
                rightLabel: "Settle",
                valueLabel: "\(Int((settings.lookAwayReturnDelay * 1000).rounded())) ms"
            )
        }
        .padding(20)
        .background(GlassCardBackground())
    }

    private var privacyBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 16))
                .foregroundStyle(.white.opacity(0.65))
            VStack(alignment: .leading, spacing: 2) {
                Text("Your privacy is our priority.")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
                Text("Look-away pause works locally — only media keys are sent, nothing leaves your Mac.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.white.opacity(0.5))
            }
            Spacer()
            Button("Learn About Privacy…") {}
                .controlSize(.small)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(GlassCardBackground())
    }

    private func sliderRow(
        title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        leftLabel: String,
        rightLabel: String,
        valueLabel: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
                Spacer(minLength: 0)
                Text(valueLabel)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.6))
                    .monospacedDigit()
            }
            Slider(value: value, in: range)
                .tint(Color.accentColor)
            HStack {
                Text(leftLabel)
                Spacer()
                Text(rightLabel)
            }
            .font(.system(size: 10.5))
            .foregroundStyle(.white.opacity(0.4))
        }
    }
}

private struct LookAwayHowItWorks: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text("How it works")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                Text("We watch your eyes. When they close or your face leaves the frame, the system media key fires.")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 14) {
                HowItWorksRow(
                    icon: "eye.fill",
                    title: "Eye-aware",
                    description: "Detects closed eyes and absent face."
                )
                HowItWorksRow(
                    icon: "wand.and.rays",
                    title: "Smart timing",
                    description: "Absorbs natural blinks and saccades."
                )
                HowItWorksRow(
                    icon: "speaker.wave.2.fill",
                    title: "Universal",
                    description: "Works with any media app via system play/pause."
                )
            }

            Spacer(minLength: 0)
        }
    }
}

private struct PausedPlayerMock: View {
    var body: some View {
        ZStack {
            backdrop
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 14) {
                    artwork
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Slow Motion")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                        Text("Tame Impala — Currents")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    Spacer()
                    pausedBadge
                }
                progress
                controls
            }
            .padding(20)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.white.opacity(0.07), lineWidth: 1)
        )
    }

    private var backdrop: some View {
        LinearGradient(
            colors: [
                Color(red: 0.10, green: 0.10, blue: 0.18),
                Color(red: 0.20, green: 0.10, blue: 0.22)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var artwork: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(LinearGradient(
                colors: [
                    Color(red: 0.95, green: 0.55, blue: 0.40),
                    Color(red: 0.80, green: 0.30, blue: 0.55)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ))
            .frame(width: 60, height: 60)
    }

    private var pausedBadge: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(Color(red: 1.0, green: 0.74, blue: 0.18))
                .frame(width: 7, height: 7)
            Text("Auto-paused")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.8))
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(Capsule().fill(Color.white.opacity(0.08)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
    }

    private var progress: some View {
        VStack(alignment: .leading, spacing: 5) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.12))
                    Capsule()
                        .fill(Color.white.opacity(0.85))
                        .frame(width: geo.size.width * 0.62)
                }
            }
            .frame(height: 4)
            HStack {
                Text("2:14")
                    .font(.system(size: 9.5))
                    .foregroundStyle(.white.opacity(0.5))
                Spacer()
                Text("3:48")
                    .font(.system(size: 9.5))
                    .foregroundStyle(.white.opacity(0.5))
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 28) {
            Spacer()
            Image(systemName: "backward.fill")
                .font(.system(size: 14))
                .foregroundStyle(.white.opacity(0.65))
            ZStack {
                Circle()
                    .fill(Color.white)
                    .frame(width: 44, height: 44)
                Image(systemName: "play.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.black)
            }
            Image(systemName: "forward.fill")
                .font(.system(size: 14))
                .foregroundStyle(.white.opacity(0.65))
            Spacer()
        }
    }
}

// MARK: - Privacy Peek detail pane

private struct PrivacyPeekPane: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            header

            HStack(alignment: .top, spacing: Layout.cardsRowSpacing) {
                PrivacySettingsCard(settings: settings)
                    .frame(width: Layout.settingsCardWidth, height: Layout.privacyCardHeight)
                PrivacyPreviewCard(settings: settings)
                    .frame(width: Layout.previewCardWidth, height: Layout.privacyCardHeight)
            }

            PrivacyHowItWorksCard()
                .frame(width: Layout.detailContentWidth, height: Layout.howItWorksHeight)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, Layout.detailHPad)
        .padding(.top, Layout.detailVPad + Layout.titleBarInset)
        .padding(.bottom, Layout.detailVPad)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Privacy Peek")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(.white)
                Text("Hides your screen the moment another face appears behind you.\nWorks only on your Mac — no faces ever leave it.")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Toggle("", isOn: $settings.privacyEnabled)
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.large)
                .padding(.top, 4)
        }
    }
}

// MARK: - Privacy settings card

private struct PrivacySettingsCard: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Mask style")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
                PrivacyMaskStylePicker(selection: Binding(
                    get: { settings.privacyMaskStyle },
                    set: { settings.privacyMaskStyle = $0 }
                ))
            }

            sliderBlock(
                title: "Mask intensity",
                value: $settings.privacyMaskIntensity,
                range: 0...1,
                leftLabel: "Subtle",
                rightLabel: "Opaque",
                valueLabel: "\(Int((settings.privacyMaskIntensity * 100).rounded()))%"
            )

            // Compact control — how long the mask takes to fade in/out.
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text("Blur fade")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                    Spacer(minLength: 0)
                    Text(settings.privacyMaskFadeDuration < 0.02
                        ? "Off"
                        : String(format: "%.2f s", settings.privacyMaskFadeDuration))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                        .monospacedDigit()
                }
                Slider(value: $settings.privacyMaskFadeDuration, in: 0...0.8)
                    .tint(Color.accentColor)
            }

            sliderBlock(
                title: "Detection delay",
                value: $settings.privacyDetectDelay,
                range: 0.1...2.0,
                leftLabel: "Quick",
                rightLabel: "Patient",
                valueLabel: String(format: "%.1f s", settings.privacyDetectDelay)
            )

            sliderBlock(
                title: "Resume delay",
                value: $settings.privacyClearDelay,
                range: 0.2...2.0,
                leftLabel: "Instant",
                rightLabel: "Settle",
                valueLabel: String(format: "%.1f s", settings.privacyClearDelay)
            )

            Divider().overlay(Color.white.opacity(0.06))

            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Show warning text")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))
                    Text("Display a centered notice over the mask so the\nperson behind you knows you noticed.")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.white.opacity(0.45))
                        .lineSpacing(1)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Toggle("", isOn: $settings.privacyShowWarning)
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .controlSize(.small)
            }

            Spacer(minLength: 0)
        }
        .padding(18)
        .background(GlassCardBackground())
    }

    private func sliderBlock(
        title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        leftLabel: String,
        rightLabel: String,
        valueLabel: String? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
                Spacer(minLength: 0)
                if let valueLabel {
                    Text(valueLabel)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                        .monospacedDigit()
                }
            }
            Slider(value: value, in: range)
                .tint(Color.accentColor)
            HStack {
                Text(leftLabel)
                Spacer()
                Text(rightLabel)
            }
            .font(.system(size: 10.5))
            .foregroundStyle(.white.opacity(0.4))
        }
    }
}

private struct PrivacyMaskStylePicker: View {
    @Binding var selection: PrivacyMaskStyle

    var body: some View {
        HStack(spacing: 0) {
            ForEach(PrivacyMaskStyle.allCases) { style in
                segment(for: style)
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.black.opacity(0.25))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(Color.white.opacity(0.06), lineWidth: 1)
        )
    }

    private func segment(for style: PrivacyMaskStyle) -> some View {
        let isSelected = selection == style
        let bg: Color = isSelected ? Color.white.opacity(0.10) : .clear
        let fg: Color = .white.opacity(isSelected ? 1.0 : 0.6)
        return Button(action: { selection = style }) {
            Text(style.label)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(fg)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous).fill(bg)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Privacy preview card

private struct PrivacyPreviewCard: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        ZStack {
            // The "screen" being protected — wallpaper, a window, the dock.
            // Lives under the privacy mask so the user sees what gets hidden.
            ZStack {
                wallpaperBackdrop

                EmptyWindowMock()
                    .frame(width: 420, height: 250)

                VStack {
                    Spacer()
                    MiniDock()
                        .padding(.bottom, 12)
                }
            }
            .modifier(PrivacyMaskEffect(
                style: settings.privacyMaskStyle,
                intensity: settings.privacyMaskIntensity
            ))

            // Camera-feed badge in the top-left, suggesting "two faces seen".
            VStack {
                HStack {
                    PeekDetectionBadge()
                        .padding(.leading, 14)
                        .padding(.top, 14)
                    Spacer()
                }
                Spacer()
            }

            if settings.privacyShowWarning {
                WarningOverlay()
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.07), lineWidth: 1)
        )
    }

    private var wallpaperBackdrop: some View {
        LinearGradient(
            colors: [
                Color(red: 0.08, green: 0.10, blue: 0.18),
                Color(red: 0.18, green: 0.10, blue: 0.22),
                Color(red: 0.08, green: 0.06, blue: 0.14)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

private struct PrivacyMaskEffect: ViewModifier {
    let style: PrivacyMaskStyle
    let intensity: Double

    func body(content: Content) -> some View {
        switch style {
        case .blur:
            // Real Gaussian blur on the underlying content; intensity scales
            // both the blur radius and a faint dim laid on top so the user
            // sees a smooth gradient between subtle and opaque.
            content
                .blur(radius: 4 + 22 * intensity)
                .overlay(Color.black.opacity(0.05 + 0.30 * intensity))
        case .blackout:
            // Solid wash; intensity controls how far it gets to fully
            // opaque black. Even at 0% there's a clear veil so it always
            // reads as "hidden", just dial-able.
            content
                .overlay(Color.black.opacity(0.55 + 0.45 * intensity))
        }
    }
}

private struct PeekDetectionBadge: View {
    var body: some View {
        HStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(Color.white.opacity(0.10))
                    .frame(width: 22, height: 22)
                Image(systemName: "person.2.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
            }
            VStack(alignment: .leading, spacing: 1) {
                Text("Peek detected")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
                Text("2 faces in frame")
                    .font(.system(size: 9.5))
                    .foregroundStyle(.white.opacity(0.55))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            Capsule().fill(Color.black.opacity(0.45))
        )
        .overlay(
            Capsule().strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
        )
    }
}

private struct WarningOverlay: View {
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "eye.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white.opacity(0.95))
            Text("someone's peeking")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white.opacity(0.95))
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(
            Capsule().fill(Color.black.opacity(0.45))
        )
        .overlay(
            Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.45), radius: 14)
    }
}

// MARK: - Privacy "how it works"

private struct PrivacyHowItWorksCard: View {
    var body: some View {
        HStack(alignment: .center, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text("How it works")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                Text("The camera watches for a second face entering the frame. The instant one appears, your screen is masked — and it clears the moment they walk away.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: 280, alignment: .leading)

            Spacer(minLength: 0)

            HStack(spacing: 10) {
                PrivacyStepThumb(state: .clear, caption: "You're working alone")
                StepArrow()
                PrivacyStepThumb(state: .detected, caption: "A second face appears")
                StepArrow()
                PrivacyStepThumb(state: .masked, caption: "Your screen is masked")
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(GlassCardBackground())
    }
}

private enum PrivacyStepState { case clear, detected, masked }

private struct PrivacyStepThumb: View {
    let state: PrivacyStepState
    let caption: String

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(LinearGradient(
                        colors: [
                            Color(red: 0.10, green: 0.12, blue: 0.20),
                            Color(red: 0.18, green: 0.10, blue: 0.22)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ))
                    .frame(width: 96, height: 60)
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
                    )

                ZStack {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Color(white: 0.18))
                        .frame(width: 70, height: 40)

                    if state == .masked {
                        // Mask preview — a soft blur veil + tiny eye glyph.
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.black.opacity(0.55))
                            .frame(width: 70, height: 40)
                        Image(systemName: "eye.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
                        .frame(width: 70, height: 40)
                )

                if state == .detected {
                    // Two head silhouettes peeking from the corner — tells
                    // the "second face appeared" beat at a glance.
                    VStack {
                        HStack {
                            Spacer()
                            HStack(spacing: -3) {
                                personDot(opacity: 0.85)
                                personDot(opacity: 0.55)
                            }
                            .padding(.trailing, 6)
                            .padding(.top, 6)
                        }
                        Spacer()
                    }
                    .frame(width: 96, height: 60)
                }
            }

            Text(caption)
                .font(.system(size: 9.5))
                .foregroundStyle(.white.opacity(0.55))
                .multilineTextAlignment(.center)
                .frame(width: 96)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func personDot(opacity: Double) -> some View {
        ZStack {
            Circle()
                .fill(Color.black.opacity(0.55))
                .frame(width: 14, height: 14)
            Image(systemName: "person.fill")
                .font(.system(size: 7, weight: .bold))
                .foregroundStyle(.white.opacity(opacity))
        }
    }
}

// MARK: - Presence Wilt detail pane

private struct PresenceWiltPane: View {
    @ObservedObject var settings: AppSettings
    @State private var previewWilted: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            header
            heroCard
            timingCard
            Spacer(minLength: 0)
            privacyBanner
        }
        .padding(.horizontal, Layout.detailHPad)
        .padding(.top, Layout.detailVPad + Layout.titleBarInset)
        .padding(.bottom, Layout.detailVPad)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Presence Wilt")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(.white)
                Text("Slowly dims the screen when you step away.\nBlooms back the instant you return.")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Toggle("", isOn: $settings.presenceEnabled)
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.large)
                .padding(.top, 4)
        }
    }

    private var heroCard: some View {
        HStack(alignment: .top, spacing: 22) {
            WiltPreview(
                wilted: previewWilted,
                depth: settings.presenceWiltDepth,
                duration: settings.presenceWiltDuration,
                onToggle: { previewWilted.toggle() }
            )
                .frame(maxWidth: .infinity)
                .frame(height: 280)
            PresenceHowItWorks()
                .frame(width: 220, height: 280, alignment: .topLeading)
        }
        .padding(20)
        .background(GlassCardBackground())
    }

    private var timingCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Timing & feel")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))

            sliderRow(
                title: "Absence delay",
                value: $settings.presenceAbsenceDelay,
                range: 1.0...10.0,
                leftLabel: "Quick",
                rightLabel: "Patient",
                valueLabel: String(format: "%.1f s", settings.presenceAbsenceDelay)
            )

            sliderRow(
                title: "Wilt depth",
                value: $settings.presenceWiltDepth,
                range: 0.2...0.95,
                leftLabel: "Soft",
                rightLabel: "Deep",
                valueLabel: "\(Int((settings.presenceWiltDepth * 100).rounded()))%"
            )

            sliderRow(
                title: "Wilt duration",
                value: $settings.presenceWiltDuration,
                range: 0.5...4.0,
                leftLabel: "Snap",
                rightLabel: "Slow",
                valueLabel: String(format: "%.1f s", settings.presenceWiltDuration)
            )
        }
        .padding(20)
        .background(GlassCardBackground())
    }

    private var privacyBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 16))
                .foregroundStyle(.white.opacity(0.65))
            VStack(alignment: .leading, spacing: 2) {
                Text("Your privacy is our priority.")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
                Text("Presence detection runs locally — only the on/off signal drives the overlay.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.white.opacity(0.5))
            }
            Spacer()
            Button("Learn About Privacy…") {}
                .controlSize(.small)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(GlassCardBackground())
    }

    private func sliderRow(
        title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        leftLabel: String,
        rightLabel: String,
        valueLabel: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
                Spacer(minLength: 0)
                Text(valueLabel)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.6))
                    .monospacedDigit()
            }
            Slider(value: value, in: range)
                .tint(Color.accentColor)
            HStack {
                Text(leftLabel)
                Spacer()
                Text(rightLabel)
            }
            .font(.system(size: 10.5))
            .foregroundStyle(.white.opacity(0.4))
        }
    }
}

private struct PresenceHowItWorks: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text("How it works")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                Text("When your face leaves the frame for long enough, the screen quietly cools down. It blooms back as soon as you sit down.")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 14) {
                HowItWorksRow(
                    icon: "figure.walk.departure",
                    title: "Patient by design",
                    description: "Long threshold ignores brief glances away."
                )
                HowItWorksRow(
                    icon: "moon.stars.fill",
                    title: "Cool fade",
                    description: "A desaturated dim, not a hard blackout."
                )
                HowItWorksRow(
                    icon: "sparkles",
                    title: "Instant bloom",
                    description: "Returns the moment your eyes are back."
                )
            }

            Spacer(minLength: 0)
        }
    }
}

/// Animated mock of the wilt overlay. Tap the screen mock to toggle the
/// state — the depth and duration sliders feed straight into the SwiftUI
/// animation so the user previews exactly what they're configuring.
private struct WiltPreview: View {
    let wilted: Bool
    let depth: Double
    let duration: Double
    let onToggle: () -> Void

    var body: some View {
        ZStack {
            wallpaperBackdrop

            EmptyWindowMock()
                .frame(width: 420, height: 230)

            VStack {
                Spacer()
                MiniDock()
                    .padding(.bottom, 12)
            }

            // The wilt veil — colour matches the on-screen overlay's
            // base tint (cool dark) so the preview reads accurately.
            Color(red: 0.04, green: 0.06, blue: 0.10)
                .opacity(wilted ? depth : 0)
                .animation(.easeInOut(duration: duration), value: wilted)

            // Hint chip in the corner — tells the user the preview is
            // interactive, and which state is active right now.
            VStack {
                HStack {
                    Spacer()
                    PreviewToggleChip(label: wilted ? "Wilted — tap to bloom" : "Active — tap to wilt")
                        .padding(.trailing, 14)
                        .padding(.top, 14)
                }
                Spacer()
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.white.opacity(0.07), lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture(perform: onToggle)
    }

    private var wallpaperBackdrop: some View {
        LinearGradient(
            colors: [
                Color(red: 0.10, green: 0.13, blue: 0.22),
                Color(red: 0.18, green: 0.10, blue: 0.22)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

private struct PreviewToggleChip: View {
    let label: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "hand.tap.fill")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
            Text(label)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.85))
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(Capsule().fill(Color.black.opacity(0.45)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
    }
}

// MARK: - Calibration detail pane

private struct CalibrationPane: View {
    @ObservedObject var settings: AppSettings
    let onCalibrate: () -> Void
    let onCancelCalibration: () -> Void

    /// In-pane phase. `briefing` is the pre-flight explainer, `running`
    /// shows the live progress; both are local to the pane so they don't
    /// pollute global app state.
    @State private var phase: Phase = .idle

    enum Phase { case idle, briefing, running }

    var body: some View {
        ZStack {
            mainContent
                .opacity(phase == .idle ? 1 : 0.18)
                .blur(radius: phase == .idle ? 0 : 6)
                .allowsHitTesting(phase == .idle)

            if phase == .briefing {
                CalibrationBriefingOverlay(
                    onStart: {
                        // Camera-on + calibrator start happen inside the
                        // delegate. We flip phase first so the running
                        // overlay shows immediately on tap.
                        phase = .running
                        onCalibrate()
                    },
                    onCancel: { phase = .idle }
                )
                .transition(.opacity.combined(with: .scale(scale: 0.97)))
            }

            if phase == .running {
                CalibrationRunningOverlay(
                    settings: settings,
                    onCancel: {
                        onCancelCalibration()
                        phase = .idle
                    }
                )
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.22), value: phase)
        .onChange(of: settings.calibrationActive) { active in
            // The delegate flips this back to false when calibration ends
            // — completed or cancelled — so we drop back to the idle hero.
            if !active && phase == .running {
                phase = .idle
            }
        }
    }

    private var mainContent: some View {
        VStack(alignment: .leading, spacing: 22) {
            header

            HStack(alignment: .top, spacing: Layout.cardsRowSpacing) {
                CalibrationHeroCard(
                    settings: settings,
                    onStart: { phase = .briefing }
                )
                .frame(width: Layout.settingsCardWidth, height: Layout.cardsRowHeight)

                CalibrationVisualCard(score: settings.calibrationScore)
                    .frame(width: Layout.previewCardWidth, height: Layout.cardsRowHeight)
            }

            CalibrationTipsCard()
                .frame(width: Layout.detailContentWidth, height: Layout.howItWorksHeight)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, Layout.detailHPad)
        .padding(.top, Layout.detailVPad + Layout.titleBarInset)
        .padding(.bottom, Layout.detailVPad)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Calibration")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(.white)
            Text("Teach your Mac where you're really looking.\nA 9-point grid, takes about thirty seconds.")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.55))
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Calibration hero card (idle state, left side)

private struct CalibrationHeroCard: View {
    @ObservedObject var settings: AppSettings
    let onStart: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .center, spacing: 14) {
                AccuracyGauge(score: settings.calibrationScore)
                    .frame(width: 140, height: 140)
                    .padding(.top, 8)

                VStack(spacing: 4) {
                    Text(statusTitle)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(statusSubtitle)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.55))
                        .multilineTextAlignment(.center)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 6)
                }
            }
            .frame(maxWidth: .infinity)

            Spacer(minLength: 18)

            Divider().overlay(Color.white.opacity(0.06))

            VStack(spacing: 10) {
                metric(label: "Last calibrated", value: lastCalibratedLabel)
                metric(label: "Grid points", value: "\(settings.calibrationTotalSteps)")
            }
            .padding(.vertical, 14)

            Button(action: onStart) {
                HStack(spacing: 8) {
                    Image(systemName: "scope")
                    Text(settings.calibrationScore == nil ? "Start Calibration" : "Recalibrate")
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding(18)
        .background(GlassCardBackground())
    }

    private var statusTitle: String {
        guard let score = settings.calibrationScore else { return "Not calibrated" }
        if score >= 0.85 { return "Excellent" }
        if score >= 0.70 { return "Good" }
        if score >= 0.55 { return "Fair" }
        return "Poor — recalibrate"
    }

    private var statusSubtitle: String {
        if settings.calibrationScore == nil {
            return "Eye tracking is using a fallback heuristic. Calibrate to teach it where you're really looking."
        }
        return "Recalibrate after big changes — new monitor, posture, or lighting."
    }

    private var lastCalibratedLabel: String {
        guard let date = settings.calibrationLastDate else { return "Never" }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter.localizedString(for: date, relativeTo: Date())
    }

    private func metric(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(.white.opacity(0.55))
            Spacer()
            Text(value)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.92))
                .monospacedDigit()
        }
    }
}

/// Circular ring gauge with the accuracy percentage at the centre. The
/// ring colour and fill amount track the score; an empty ring with an
/// "i" glyph is shown when there's no calibration yet.
private struct AccuracyGauge: View {
    let score: Double?

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.07), lineWidth: 8)

            if let score {
                Circle()
                    .trim(from: 0, to: CGFloat(score))
                    .stroke(
                        AngularGradient(
                            colors: ringColors,
                            center: .center,
                            startAngle: .degrees(-90),
                            endAngle: .degrees(-90 + 360 * score)
                        ),
                        style: StrokeStyle(lineWidth: 8, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .shadow(color: ringColors.first?.opacity(0.45) ?? .clear, radius: 6)

                VStack(spacing: 2) {
                    Text("\(Int((score * 100).rounded()))")
                        .font(.system(size: 38, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .monospacedDigit()
                    Text("ACCURACY")
                        .font(.system(size: 9, weight: .semibold))
                        .tracking(1.2)
                        .foregroundStyle(.white.opacity(0.5))
                }
            } else {
                VStack(spacing: 6) {
                    Image(systemName: "scope")
                        .font(.system(size: 26, weight: .light))
                        .foregroundStyle(.white.opacity(0.55))
                    Text("Not\ncalibrated")
                        .font(.system(size: 10.5, weight: .medium))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white.opacity(0.55))
                        .lineSpacing(1)
                }
            }
        }
    }

    /// Bucketed gradient — green at the top, amber for "fair", red for
    /// poor. The angular gradient gives a single nice ring that matches
    /// the bucket without a hard colour switch.
    private var ringColors: [Color] {
        guard let score else { return [] }
        if score >= 0.70 {
            return [
                Color(red: 0.30, green: 0.85, blue: 0.50),
                Color(red: 0.20, green: 0.78, blue: 0.45)
            ]
        }
        if score >= 0.55 {
            return [
                Color(red: 1.00, green: 0.74, blue: 0.18),
                Color(red: 0.95, green: 0.55, blue: 0.20)
            ]
        }
        return [
            Color(red: 1.00, green: 0.40, blue: 0.35),
            Color(red: 0.95, green: 0.30, blue: 0.45)
        ]
    }
}

// MARK: - Calibration visual card (idle state, right side)

/// Animated screen-mockup that shows what calibration actually looks like:
/// a 9-point grid against a wallpaper. One point pulses softly in turn so
/// the visual feels alive without overpromising.
private struct CalibrationVisualCard: View {
    let score: Double?
    @State private var pulseIndex: Int = 4

    /// Cycle the pulsing point around the grid so the card has a heartbeat.
    private let cycleTimer = Timer.publish(every: 1.6, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            wallpaperBackdrop

            // Subtle vignette so the grid sits in the centre of attention.
            RadialGradient(
                colors: [
                    Color.black.opacity(0),
                    Color.black.opacity(0.40)
                ],
                center: .center,
                startRadius: 80,
                endRadius: 360
            )

            GeometryReader { geo in
                let inset: CGFloat = 56
                let area = CGRect(x: 0, y: 0, width: geo.size.width, height: geo.size.height)
                    .insetBy(dx: inset, dy: inset)

                ZStack {
                    gridLines(in: area)
                    ForEach(0..<9) { idx in
                        let row = idx / 3
                        let col = idx % 3
                        let x = area.minX + area.width * CGFloat(col) / 2
                        let y = area.minY + area.height * CGFloat(row) / 2
                        CalibrationDot(
                            brightness: dotBrightness(for: idx),
                            pulsing: idx == pulseIndex
                        )
                        .position(x: x, y: y)
                    }
                }
            }

            VStack {
                Spacer()
                HStack {
                    legend
                    Spacer()
                    if let score {
                        scoreChip(score: score)
                    } else {
                        infoChip
                    }
                }
                .padding(16)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.07), lineWidth: 1)
        )
        .onReceive(cycleTimer) { _ in
            withAnimation(.easeInOut(duration: 0.6)) {
                pulseIndex = (pulseIndex + 1) % 9
            }
        }
    }

    private var wallpaperBackdrop: some View {
        LinearGradient(
            colors: [
                Color(red: 0.07, green: 0.10, blue: 0.20),
                Color(red: 0.13, green: 0.09, blue: 0.22),
                Color(red: 0.04, green: 0.05, blue: 0.13)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private func gridLines(in area: CGRect) -> some View {
        Path { path in
            for i in 0...2 {
                let y = area.minY + area.height * CGFloat(i) / 2
                path.move(to: CGPoint(x: area.minX, y: y))
                path.addLine(to: CGPoint(x: area.maxX, y: y))
                let x = area.minX + area.width * CGFloat(i) / 2
                path.move(to: CGPoint(x: x, y: area.minY))
                path.addLine(to: CGPoint(x: x, y: area.maxY))
            }
        }
        .stroke(
            Color.white.opacity(0.05),
            style: StrokeStyle(lineWidth: 1, dash: [3, 5])
        )
    }

    private func dotBrightness(for idx: Int) -> Double {
        guard let score else { return 0.55 }
        return 0.45 + 0.55 * score
    }

    private var legend: some View {
        HStack(spacing: 8) {
            CalibrationDot(brightness: 0.85, pulsing: false)
                .frame(width: 14, height: 14)
            Text("9-point gaze map")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.6))
        }
    }

    private func scoreChip(score: Double) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 10))
                .foregroundStyle(Color(red: 0.30, green: 0.85, blue: 0.50))
            Text("Accuracy \(Int((score * 100).rounded()))%")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.92))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(Color.black.opacity(0.45)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
    }

    private var infoChip: some View {
        HStack(spacing: 6) {
            Image(systemName: "info.circle")
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.7))
            Text("Tap Start to calibrate")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.85))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(Color.black.opacity(0.45)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
    }
}

private struct CalibrationDot: View {
    let brightness: Double
    let pulsing: Bool

    @State private var pulse: CGFloat = 0

    var body: some View {
        ZStack {
            // Soft outer halo that breathes when this dot is the active
            // one in the cycle. Gives the visual its heartbeat.
            Circle()
                .fill(Color.white.opacity(0.12 + 0.18 * brightness))
                .frame(width: 36, height: 36)
                .scaleEffect(pulsing ? (1.0 + 0.30 * pulse) : 1.0)
                .opacity(pulsing ? (0.85 - 0.55 * pulse) : 0.55)
                .blur(radius: 6)

            Circle()
                .fill(Color.white.opacity(0.05 + 0.12 * brightness))
                .frame(width: 28, height: 28)
            Circle()
                .strokeBorder(
                    Color.white.opacity(0.30 + 0.55 * brightness),
                    lineWidth: 1.5
                )
                .frame(width: 22, height: 22)
            Circle()
                .fill(Color.white.opacity(0.65 + 0.30 * brightness))
                .frame(width: 7, height: 7)
        }
        .shadow(color: Color.white.opacity(0.12 + 0.20 * brightness), radius: 6)
        .onAppear {
            guard pulsing else { return }
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) {
                pulse = 1
            }
        }
        .onChange(of: pulsing) { newValue in
            pulse = 0
            if newValue {
                withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) {
                    pulse = 1
                }
            }
        }
    }
}

private struct CalibrationTipsCard: View {
    var body: some View {
        HStack(alignment: .center, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Get the best fit")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                Text("Sit how you normally do, keep the camera in clear view, and follow each dot with your eyes (not your head).")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: 280, alignment: .leading)

            Spacer(minLength: 0)

            HStack(spacing: 10) {
                CalibrationTipChip(icon: "eye.fill", title: "Just your eyes")
                CalibrationTipChip(icon: "lightbulb.fill", title: "Even lighting")
                CalibrationTipChip(icon: "person.fill.viewfinder", title: "Stay in frame")
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(GlassCardBackground())
    }
}

private struct CalibrationTipChip: View {
    let icon: String
    let title: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.85))
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.85))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.white.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
        )
    }
}

// MARK: - Briefing overlay (pre-flight onboarding)

private struct CalibrationBriefingOverlay: View {
    let onStart: () -> Void
    let onCancel: () -> Void

    var body: some View {
        ZStack {
            // Dim scrim so the user knows the rest of the pane is paused.
            Color.black.opacity(0.55)
                .ignoresSafeArea()
                .onTapGesture(perform: onCancel)

            VStack(spacing: 0) {
                VStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(Color.white.opacity(0.08))
                            .frame(width: 64, height: 64)
                        Image(systemName: "scope")
                            .font(.system(size: 28, weight: .light))
                            .foregroundStyle(.white)
                    }
                    .padding(.top, 6)

                    VStack(spacing: 6) {
                        Text("Quick calibration")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(.white)
                        Text("Three things to know before you start. It takes about thirty seconds.")
                            .font(.system(size: 12.5))
                            .foregroundStyle(.white.opacity(0.6))
                            .multilineTextAlignment(.center)
                            .lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: 360)
                    }
                }
                .padding(.top, 28)
                .padding(.bottom, 18)

                VStack(spacing: 10) {
                    BriefingStep(
                        number: 1,
                        icon: "eye.fill",
                        title: "Follow each dot with your eyes",
                        description: "A dot will appear, then move. Keep your head still — only your eyes need to move."
                    )
                    BriefingStep(
                        number: 2,
                        icon: "person.fill.viewfinder",
                        title: "Stay in the camera's view",
                        description: "Sit at a normal distance with even light on your face. Glasses are fine."
                    )
                    BriefingStep(
                        number: 3,
                        icon: "video.fill",
                        title: "Camera turns on automatically",
                        description: "Eye tracking switches on for calibration and stays on after — flip it off any time from the sidebar."
                    )
                }
                .padding(.horizontal, 22)

                HStack(spacing: 10) {
                    Button(action: onCancel) {
                        Text("Not now")
                            .fontWeight(.medium)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)

                    Button(action: onStart) {
                        HStack(spacing: 6) {
                            Image(systemName: "play.fill")
                            Text("Start Now")
                                .fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }
                .padding(.horizontal, 22)
                .padding(.top, 22)
                .padding(.bottom, 22)
            }
            .frame(width: 520)
            .background(BriefingCardBackground())
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.55), radius: 28, y: 12)
        }
    }
}

private struct BriefingStep: View {
    let number: Int
    let icon: String
    let title: String
    let description: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                Circle()
                    .fill(Color.white.opacity(0.08))
                    .frame(width: 36, height: 36)
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white.opacity(0.92))
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text("Step \(number)")
                        .font(.system(size: 9.5, weight: .semibold))
                        .tracking(1.2)
                        .foregroundStyle(.white.opacity(0.45))
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.95))
                }
                Text(description)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.white.opacity(0.06), lineWidth: 1)
        )
    }
}

private struct BriefingCardBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.10, green: 0.12, blue: 0.18),
                    Color(red: 0.06, green: 0.07, blue: 0.13)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            LinearGradient(
                colors: [Color.white.opacity(0.05), Color.white.opacity(0)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }
}

// MARK: - Running overlay (live progress)

private struct CalibrationRunningOverlay: View {
    @ObservedObject var settings: AppSettings
    let onCancel: () -> Void

    @State private var ringPhase: CGFloat = 0

    var body: some View {
        ZStack {
            Color.black.opacity(0.55)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                VStack(spacing: 22) {
                    pulsingEye

                    VStack(spacing: 6) {
                        Text("Calibrating…")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(.white)
                        Text("Look at the dot on your screen. Keep your head still and follow each one with your eyes.")
                            .font(.system(size: 12.5))
                            .foregroundStyle(.white.opacity(0.6))
                            .multilineTextAlignment(.center)
                            .lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: 380)
                    }
                }
                .padding(.top, 28)
                .padding(.bottom, 22)

                progressBlock
                    .padding(.horizontal, 28)
                    .padding(.bottom, 22)

                Button(action: onCancel) {
                    HStack(spacing: 6) {
                        Image(systemName: "xmark")
                        Text("Cancel")
                            .fontWeight(.medium)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .padding(.horizontal, 28)
                .padding(.bottom, 22)
            }
            .frame(width: 480)
            .background(BriefingCardBackground())
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.55), radius: 28, y: 12)
        }
        .onAppear {
            withAnimation(.linear(duration: 1.6).repeatForever(autoreverses: false)) {
                ringPhase = 1
            }
        }
    }

    /// Big eye glyph with a thin trim ring spinning around it — gives the
    /// running state a clear "active, working" beat without faking the
    /// real progress, which lives at the bottom as a step counter.
    private var pulsingEye: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.08), lineWidth: 2)
                .frame(width: 96, height: 96)
            Circle()
                .trim(from: 0, to: 0.18)
                .stroke(
                    Color(red: 0.30, green: 0.85, blue: 0.50),
                    style: StrokeStyle(lineWidth: 2.5, lineCap: .round)
                )
                .frame(width: 96, height: 96)
                .rotationEffect(.degrees(360 * Double(ringPhase)))

            Circle()
                .fill(Color.white.opacity(0.06))
                .frame(width: 72, height: 72)
            Image(systemName: "eye.fill")
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(.white)
        }
    }

    private var progressBlock: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Point \(min(settings.calibrationCurrentStep + 1, settings.calibrationTotalSteps)) of \(settings.calibrationTotalSteps)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .monospacedDigit()
                Spacer()
                Text(progressLabel)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.55))
                    .monospacedDigit()
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.10))
                    Capsule()
                        .fill(LinearGradient(
                            colors: [
                                Color(red: 0.30, green: 0.85, blue: 0.50),
                                Color(red: 0.20, green: 0.78, blue: 0.65)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        ))
                        .frame(width: geo.size.width * progressFraction)
                        .animation(.easeOut(duration: 0.4), value: settings.calibrationCurrentStep)
                }
            }
            .frame(height: 6)
        }
    }

    private var progressFraction: CGFloat {
        let total = max(settings.calibrationTotalSteps, 1)
        let step = max(min(settings.calibrationCurrentStep, total), 0)
        return CGFloat(step) / CGFloat(total)
    }

    private var progressLabel: String {
        "\(Int((Double(progressFraction) * 100).rounded()))%"
    }
}

// MARK: - Live Preview detail pane

private struct LivePreviewPane: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            header

            HStack(alignment: .top, spacing: Layout.cardsRowSpacing) {
                LivePreviewSidePanel(settings: settings)
                    .frame(width: Layout.settingsCardWidth, height: Layout.cardsRowHeight)
                LivePreviewStage(active: settings.trackingEnabled)
                    .frame(width: Layout.previewCardWidth, height: Layout.cardsRowHeight)
            }

            LivePreviewLegend()
                .frame(width: Layout.detailContentWidth, height: Layout.howItWorksHeight)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, Layout.detailHPad)
        .padding(.top, Layout.detailVPad + Layout.titleBarInset)
        .padding(.bottom, Layout.detailVPad)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Live Preview")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(.white)
                Text("See exactly what the tracker sees — your face, your eyes, your pupils — in real time.")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Toggle("", isOn: $settings.trackingEnabled)
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.large)
                .padding(.top, 4)
        }
    }
}

private struct LivePreviewSidePanel: View {
    @ObservedObject var settings: AppSettings
    @State private var streaming: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Status")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))

                HStack(spacing: 10) {
                    Circle()
                        .fill(statusColor)
                        .frame(width: 8, height: 8)
                    Text(statusTitle)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                }
                Text(statusSubtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.55))
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider().overlay(Color.white.opacity(0.06))

            VStack(alignment: .leading, spacing: 8) {
                Text("Overlays")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))

                Toggle(isOn: $settings.showDebugDot) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Show gaze dot")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.92))
                        Text("Draws a red dot wherever the system thinks\nyou're looking, on top of the screen.")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.5))
                            .lineSpacing(1)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .toggleStyle(.switch)
                .controlSize(.small)
            }

            Divider().overlay(Color.white.opacity(0.06))

            VStack(alignment: .leading, spacing: 6) {
                Text("Tracking")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))

                metric(label: "Eye landmarks", value: "Vision framework")
                metric(label: "Pupil detection", value: "Per-frame")
                metric(label: "Update rate", value: "30 Hz")
            }

            Spacer(minLength: 0)

            Text("Everything runs on your Mac. The camera feed stays on-device and is never recorded.")
                .font(.system(size: 10.5))
                .foregroundStyle(.white.opacity(0.45))
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .background(GlassCardBackground())
        .task {
            while !Task.isCancelled {
                streaming = GazeProvider.shared.visionSource?.isCameraStreaming() ?? false
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
        }
    }

    private var statusColor: Color {
        if !settings.trackingEnabled { return Color.white.opacity(0.35) }
        return streaming
            ? Color(red: 0.27, green: 0.79, blue: 0.27)
            : Color(red: 1.00, green: 0.74, blue: 0.18)
    }

    private var statusTitle: String {
        if !settings.trackingEnabled { return "Tracking off" }
        return streaming ? "Streaming" : "Starting…"
    }

    private var statusSubtitle: String {
        if !settings.trackingEnabled {
            return "Flip Eye Tracking on to see the live camera feed and landmarks."
        }
        return streaming
            ? "Receiving frames from the selected camera."
            : "Waiting for the first frame from the camera."
    }

    private func metric(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(.white.opacity(0.55))
            Spacer()
            Text(value)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.92))
        }
    }
}

private struct LivePreviewStage: View {
    let active: Bool

    var body: some View {
        ZStack {
            backdrop

            if active {
                LivePreviewView()
                    .padding(18)
            } else {
                offState
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.07), lineWidth: 1)
        )
    }

    private var backdrop: some View {
        LinearGradient(
            colors: [
                Color(red: 0.04, green: 0.05, blue: 0.10),
                Color(red: 0.06, green: 0.05, blue: 0.12)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var offState: some View {
        VStack(spacing: 12) {
            Image(systemName: "video.slash.fill")
                .font(.system(size: 34))
                .foregroundStyle(.white.opacity(0.35))
            VStack(spacing: 3) {
                Text("Camera is off")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.7))
                Text("Turn on Eye Tracking to see the live feed.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white.opacity(0.45))
            }
        }
    }
}

private struct LivePreviewLegend: View {
    var body: some View {
        HStack(alignment: .center, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Reading the preview")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                Text("Bright green outlines mark the eye contours. The small dots inside are the pupils — the input the gaze estimator works from.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: 320, alignment: .leading)

            Spacer(minLength: 0)

            HStack(spacing: 10) {
                LegendItem(symbol: "eye", swatch: Color.green, title: "Eye outline")
                LegendItem(symbol: "circle.fill", swatch: Color.green, title: "Pupil dot")
                LegendItem(symbol: "scope", swatch: Color.red, title: "Gaze dot (optional)")
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(GlassCardBackground())
    }
}

private struct LegendItem: View {
    let symbol: String
    let swatch: Color
    let title: String

    var body: some View {
        HStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(swatch.opacity(0.18))
                    .frame(width: 22, height: 22)
                Image(systemName: symbol)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(swatch)
            }
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.85))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.white.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
        )
    }
}

// MARK: - Heatmap detail pane

private struct HeatmapPane: View {
    @State private var snapshot: HeatmapSnapshot = HeatmapRecorder.shared.snapshot()

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            header

            HStack(alignment: .top, spacing: Layout.cardsRowSpacing) {
                HeatmapSidePanel(snapshot: snapshot, onReset: {
                    HeatmapRecorder.shared.reset()
                    snapshot = HeatmapRecorder.shared.snapshot()
                })
                .frame(width: Layout.settingsCardWidth, height: Layout.cardsRowHeight)

                HeatmapStage(snapshot: snapshot)
                    .frame(width: Layout.previewCardWidth, height: Layout.cardsRowHeight)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, Layout.detailHPad)
        .padding(.top, Layout.detailVPad + Layout.titleBarInset)
        .padding(.bottom, Layout.detailVPad)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task {
            while !Task.isCancelled {
                snapshot = HeatmapRecorder.shared.snapshot()
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Heatmap")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(.white)
            Text("Where your eyes spent the day. Live aggregated gaze density across the screen.")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.55))
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct HeatmapSidePanel: View {
    let snapshot: HeatmapSnapshot
    let onReset: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Recording")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))

                metric(label: "Samples", value: formatted(snapshot.totalSamples))
                metric(label: "Cells covered", value: formatted(snapshot.cells.count))
                metric(label: "Peak cell", value: formatted(snapshot.maxCount))
                metric(label: "Started", value: relativeStarted)
            }

            Divider().overlay(Color.white.opacity(0.06))

            VStack(alignment: .leading, spacing: 8) {
                Text("Manage")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))

                Button(role: .destructive, action: onReset) {
                    Label("Reset heatmap", systemImage: "trash")
                }
                .controlSize(.regular)

                Text("Wipes the recorded data and starts a new session.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.white.opacity(0.45))
                    .lineSpacing(1)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)

            Text("Heatmap data lives only on your Mac, in Application Support. Nothing leaves the device.")
                .font(.system(size: 10.5))
                .foregroundStyle(.white.opacity(0.45))
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .background(GlassCardBackground())
    }

    private var relativeStarted: String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return formatter.localizedString(for: snapshot.startedAt, relativeTo: Date())
    }

    private func formatted(_ value: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        return f.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    private func metric(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(.white.opacity(0.55))
            Spacer()
            Text(value)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.92))
                .monospacedDigit()
        }
    }
}

private struct HeatmapStage: View {
    let snapshot: HeatmapSnapshot

    var body: some View {
        ZStack {
            backdrop

            if snapshot.totalSamples == 0 {
                emptyState
            } else {
                HeatmapCanvas(snapshot: snapshot)
                    .padding(18)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.07), lineWidth: 1)
        )
    }

    private var backdrop: some View {
        LinearGradient(
            colors: [
                Color(red: 0.04, green: 0.05, blue: 0.10),
                Color(red: 0.06, green: 0.05, blue: 0.12)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "rectangle.dashed")
                .font(.system(size: 34))
                .foregroundStyle(.white.opacity(0.35))
            VStack(spacing: 3) {
                Text("No samples yet")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.7))
                Text("Once tracking is on and the gaze settles, this fills in.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white.opacity(0.45))
            }
        }
    }
}

/// Renders the heatmap as a grid of coloured cells. Bounds the drawing to
/// the actual data extent so a sparse session doesn't render as a tiny dot
/// in the corner. Y is flipped because the recorder uses screen coords
/// (bottom-left origin) and Canvas is top-left.
private struct HeatmapCanvas: View {
    let snapshot: HeatmapSnapshot

    var body: some View {
        Canvas { ctx, size in
            let cells = snapshot.cells
            guard !cells.isEmpty else { return }

            let cols = cells.keys.map(\.col)
            let rows = cells.keys.map(\.row)
            let minCol = cols.min() ?? 0
            let maxCol = cols.max() ?? 0
            let minRow = rows.min() ?? 0
            let maxRow = rows.max() ?? 0

            let dataW = CGFloat(maxCol - minCol + 1)
            let dataH = CGFloat(maxRow - minRow + 1)
            guard dataW > 0, dataH > 0 else { return }

            let cell = min(size.width / dataW, size.height / dataH)
            let drawW = cell * dataW
            let drawH = cell * dataH
            let originX = (size.width - drawW) / 2
            let originY = (size.height - drawH) / 2

            let maxCount = max(snapshot.maxCount, 1)
            for (key, count) in cells {
                let intensity = sqrt(CGFloat(count) / CGFloat(maxCount))
                let cx = originX + CGFloat(key.col - minCol) * cell
                let cy = originY + CGFloat(maxRow - key.row) * cell
                let rect = CGRect(x: cx, y: cy, width: cell, height: cell)
                ctx.fill(Path(rect), with: .color(heatColor(intensity: intensity)))
            }
        }
    }

    private func heatColor(intensity: CGFloat) -> Color {
        let t = max(0, min(1, intensity))
        if t < 0.5 {
            let p = t / 0.5
            return Color(red: 0.0, green: 0.45 + 0.45 * p, blue: 1.0 - 0.6 * p)
                .opacity(0.35 + 0.35 * t)
        } else {
            let p = (t - 0.5) / 0.5
            return Color(red: 0.0 + 0.95 * p, green: 0.9 - 0.75 * p, blue: 0.0)
                .opacity(0.55 + 0.40 * t)
        }
    }
}
