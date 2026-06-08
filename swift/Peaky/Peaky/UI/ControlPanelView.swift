import AppKit
import SwiftUI

struct ControlPanelView: View {
    @ObservedObject var settings: AppSettings
    let onRecalibrate: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header

            Divider()

            LivePreviewView()
                .frame(height: 180)
                .padding(.horizontal, 16)
                .padding(.top, 12)

            VStack(alignment: .leading, spacing: 10) {
                Toggle("Window highlight", isOn: $settings.highlightEnabled)
                Toggle("Look-away pause", isOn: $settings.lookAwayEnabled)
                Toggle("Privacy peek", isOn: $settings.privacyEnabled)
                Toggle("Presence wilt", isOn: $settings.presenceEnabled)
                Toggle("Show gaze dot", isOn: $settings.showDebugDot)
            }
            .toggleStyle(.switch)
            .padding(16)

            Divider()

            calibrationSection

            Spacer(minLength: 0)

            Divider()

            quitSection
        }
        .frame(width: 320)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "eye.fill")
                .foregroundColor(.accentColor)
            Text("Peaky").font(.headline)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var calibrationSection: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Calibration")
                    .font(.subheadline)
                    .fontWeight(.medium)
                if let score = settings.calibrationScore {
                    Text("Accuracy: \(Int(score * 100))%")
                        .font(.caption)
                        .foregroundColor(.secondary)
                } else {
                    Text("Not calibrated — using fallback heuristic")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            Spacer()
            Button(action: onRecalibrate) {
                Text(settings.calibrationScore == nil ? "Calibrate" : "Recalibrate")
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(16)
    }

    private var quitSection: some View {
        HStack {
            Spacer()
            Button(role: .destructive) {
                NSApplication.shared.terminate(nil)
            } label: {
                Label("Quit Peaky", systemImage: "power")
            }
            .buttonStyle(.bordered)
            Spacer()
        }
        .padding(16)
    }
}
