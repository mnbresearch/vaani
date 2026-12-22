import AppKit
import AVFoundation
import SwiftUI

/// What the setup window shows. The controller refreshes it every second.
@MainActor
final class SetupStatus: ObservableObject {
    @Published var microphone = false
    @Published var accessibility = false
    @Published var modelReady = false
    @Published var modelNote = "Getting the speech model ready…"
    @Published var keyLabel = "Right Option (⌥)"
    @Published var holdToTalk = true
    @Published var hasAIKey = false

    var allSet: Bool { microphone && accessibility && modelReady }
}

/// First-run window: three checks, then a box to try a dictation in.
struct WelcomeView: View {
    @ObservedObject var status: SetupStatus
    var openMicrophone: () -> Void
    var openAccessibility: () -> Void
    var openSettings: () -> Void
    var done: () -> Void
    @State private var practice = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                if let icon = NSApp.applicationIconImage {
                    Image(nsImage: icon).resizable().frame(width: 56, height: 56)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text("Welcome to Vaani").font(.system(size: 24, weight: .bold, design: .rounded))
                    Text("Speak anywhere you can type. Speech is turned into text on this Mac.")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(spacing: 10) {
                step(1, "Microphone", "So Vaani can hear you while you hold the key.",
                     ok: status.microphone, button: "Allow…", action: openMicrophone)
                step(2, "Accessibility", "So Vaani can notice the key and type into the app you are using.",
                     ok: status.accessibility, button: "Open Settings…", action: openAccessibility)
                step(3, "Speech model", status.modelNote, ok: status.modelReady, button: nil, action: {})
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(status.holdToTalk
                     ? "Try it: click in the box, hold \(status.keyLabel), speak, then let go."
                     : "Try it: click in the box, press \(status.keyLabel), speak, then press it again.")
                    .font(.headline)
                TextEditor(text: $practice)
                    .font(.system(size: 15, design: .rounded))
                    .frame(height: 90)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.3)))
                    .disabled(!status.allSet)
                Text("Say \"new line\", \"comma\" or \"scratch that\". Double-tap the key for hands-free.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            HStack {
                if !status.hasAIKey {
                    Button("Add an AI key for styles and charts…", action: openSettings)
                        .buttonStyle(.link)
                }
                Spacer()
                Button(status.allSet ? "Done" : "Finish later", action: done)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 520)
    }

    private func step(_ n: Int, _ title: String, _ detail: String, ok: Bool,
                      button: String?, action: @escaping () -> Void) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                Circle().fill(ok ? Color.green : Color.secondary.opacity(0.2)).frame(width: 26, height: 26)
                if ok {
                    Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                } else {
                    Text("\(n)").font(.system(size: 13, weight: .semibold, design: .rounded))
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 14, weight: .semibold))
                Text(detail).font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            if !ok, let button {
                Button(button, action: action)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(0.07)))
    }
}
