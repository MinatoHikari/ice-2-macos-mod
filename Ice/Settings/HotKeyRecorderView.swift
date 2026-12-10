//
//  HotKeyRecorderView.swift
//  Ice
//
//  A native shortcut recorder control for setting or clearing a global HotKey.
//

import AppKit
import DragonKit
import SwiftUI

/// Interactive control for recording, displaying, or clearing a global `HotKey`.
struct HotKeyRecorderView: View {
    @Binding var hotKey: HotKey?
    var onRecordingChange: (Bool) -> Void = { _ in }

    @State private var isRecording = false
    @State private var keyMonitor: Any?

    var body: some View {
        HStack(spacing: 6) {
            Button {
                if isRecording {
                    stopRecording()
                } else {
                    startRecording()
                }
            } label: {
                Text(buttonTitle)
                    .font(.system(.body, design: .rounded))
                    .foregroundStyle(isRecording ? Color.accentColor : (hotKey == nil ? .secondary : .primary))
                    .frame(minWidth: 118)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(isRecording ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.06))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .strokeBorder(
                                isRecording ? Color.accentColor : Color.primary.opacity(0.14),
                                lineWidth: isRecording ? 1.5 : 1
                            )
                    )
            }
            .buttonStyle(.plain)

            if hotKey != nil, !isRecording {
                Button {
                    hotKey = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help(L("app.general.quickSearch.clear"))
                .accessibilityLabel(L("app.general.quickSearch.clear"))
            }
        }
        .onDisappear {
            stopRecording()
        }
    }

    private var buttonTitle: String {
        if isRecording {
            return L("app.general.quickSearch.recording")
        }
        return hotKey?.displayString ?? L("app.general.quickSearch.record")
    }

    private func startRecording() {
        guard !isRecording else {
            return
        }
        isRecording = true
        onRecordingChange(true)
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            handleKeyEvent(event)
            return nil
        }
    }

    private func stopRecording() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        if isRecording {
            isRecording = false
            onRecordingChange(false)
        }
    }

    private func handleKeyEvent(_ event: NSEvent) {
        let modifiers = HotKey.carbonModifiers(from: event.modifierFlags)
        // Escape cancels recording without changing the current shortcut.
        if event.keyCode == 53 && modifiers == 0 {
            stopRecording()
            return
        }
        // Delete / Forward Delete with no modifiers clears the shortcut.
        if (event.keyCode == 51 || event.keyCode == 117) && modifiers == 0 {
            hotKey = nil
            stopRecording()
            return
        }
        let candidate = HotKey(keyCode: UInt32(event.keyCode), modifiers: modifiers)
        if candidate.isValid {
            hotKey = candidate
            stopRecording()
        }
    }
}
