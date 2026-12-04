import AppKit
import SwiftUI

struct Recorder: View {
    @StateObject private var keys: Local<[KeyStroke]>
    private let done: ([KeyStroke]) -> Void
    @Environment(\.dismiss) private var dismiss
    @StateObject private var monitor = Local<Any?>(nil)

    init(keys: [KeyStroke], done: @escaping ([KeyStroke]) -> Void) {
        _keys = StateObject(wrappedValue: Local(keys))
        self.done = done
    }

    var body: some View {
        VStack(spacing: 14) {
            Text("Press the keys to record").font(.headline)
            Text(keys.value.isEmpty ? "Waiting…" : keys.value.map(\.label).joined(separator: "  "))
                .frame(width: 320, height: 60).background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
            HStack {
                Button("Clear") { keys.value = [] }
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Save") { done(keys.value); dismiss() }.buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .onAppear {
            monitor.value = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
                if !e.isARepeat { keys.value.append(Self.stroke(e)) }
                return nil
            }
        }
        .onDisappear { if let m = monitor.value { NSEvent.removeMonitor(m) } }
    }

    static func stroke(_ e: NSEvent) -> KeyStroke {
        let m = e.modifierFlags
        var label = ""
        for (flag, symbol) in [(NSEvent.ModifierFlags.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")] where m.contains(flag) {
            label += symbol
        }
        let special: [UInt16: String] = [36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 53: "Esc", 117: "⌦", 115: "Home", 119: "End",
            116: "PgUp", 121: "PgDn", 123: "←", 124: "→", 125: "↓", 126: "↑", 122: "F1", 120: "F2", 99: "F3", 118: "F4",
            96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12"]
        label += special[e.keyCode] ?? (e.charactersIgnoringModifiers ?? "").uppercased()
        let keep: NSEvent.ModifierFlags = [.control, .option, .shift, .command, .function, .numericPad]
        return KeyStroke(code: e.keyCode, flags: UInt64(m.intersection(keep).rawValue), label: label)
    }
}
