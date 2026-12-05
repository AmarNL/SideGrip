import AppKit
import SwiftUI

/// Local view state. `@State` needs a compiler plugin that only ships with full Xcode.
final class Local<T>: ObservableObject {
    @Published var value: T
    init(_ value: T) { self.value = value }
}

struct SettingsView: View {
    @ObservedObject var model: Model

    var body: some View {
        VStack(spacing: 12) {
            if !model.status.trusted {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Text("Allow this app under Accessibility so it can change what the buttons do.")
                    Spacer()
                    Button("Allow…") { model.requestAccess() }
                }
                .padding(10).background(.orange.opacity(0.15), in: RoundedRectangle(cornerRadius: 8))
            }
            TabView(selection: $model.tab) {
                ButtonsTab(model: model).tabItem { Text("Buttons") }.tag(Tab.buttons)
                FunctionsTab(model: model).tabItem { Text("Functions") }.tag(Tab.functions)
                GeneralTab(model: model).tabItem { Text("General") }.tag(Tab.general)
                DiagnosticsTab(model: model).tabItem { Text("Diagnostics") }.tag(Tab.diagnostics)
                AboutTab().tabItem { Text("About") }.tag(Tab.about)
            }
        }
        .padding(16)
        .frame(width: 860, height: 620)
    }
}

struct ButtonsTab: View {
    @ObservedObject var model: Model

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                if model.config.has(.appButtons) {
                    Picker("Settings for", selection: $model.editingApp) {
                        Text("All apps").tag(String?.none)
                        ForEach(model.config.apps.keys.sorted(), id: \.self) { Text(Model.appName($0)).tag(String?.some($0)) }
                    }
                    .fixedSize()
                    Button("Add App…") { model.addApp() }
                    if model.editingApp != nil { Button("Remove") { model.removeApp() } }
                }
                Spacer()
                Button("Reset Buttons…") { model.resetButtons() }
            }
            HStack(alignment: .top, spacing: 24) {
                VStack(spacing: 10) {
                    if let url = Bundle.main.url(forResource: "mouse", withExtension: "png"), let image = NSImage(contentsOf: url) {
                        Image(nsImage: image).padding(8).background(.white, in: RoundedRectangle(cornerRadius: 8))
                            .accessibilityLabel("Mouse with buttons numbered 1 to 6")
                    }
                    Label(model.status.mouse == nil ? "No Evoluent mouse connected" : "Evoluent mouse connected",
                          systemImage: model.status.mouse == nil ? "xmark.circle" : "checkmark.circle.fill")
                        .foregroundStyle(model.status.mouse == nil ? Color.secondary : .green)
                    Text(model.lastPressed.map { "Last pressed: button \($0)" } ?? "Press a mouse button to test it")
                        .foregroundStyle(.secondary)
                }
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(0..<6, id: \.self) { i in
                        MappingRow(model: model, title: "Button \(i + 1)", mapping: $model.buttons.primary[i], highlighted: model.lastPressed == i + 1)
                    }
                    Text("Hold the Secondary Functions button and press").font(.headline).padding(.top, 8)
                    ForEach(0..<4, id: \.self) { i in
                        MappingRow(model: model, title: "Button \(i + 1)", mapping: $model.buttons.secondary[i], allowSecondary: false)
                    }
                }
                .id(model.editingApp)   // fresh rows for each app, so switching apps never opens the recorder
            }
            Spacer(minLength: 0)
        }
        .padding(16)
    }
}

struct MappingRow: View {
    @ObservedObject var model: Model
    let title: String
    @Binding var mapping: Mapping
    var highlighted = false
    var allowSecondary = true
    @StateObject private var recording = Local(false)
    @StateObject private var writing = Local(false)

    var body: some View {
        HStack {
            Text(title).fontWeight(highlighted ? .bold : .regular)
                .foregroundStyle(highlighted ? Color.accentColor : .primary)
                .frame(width: 65, alignment: .leading)
            Picker("", selection: Binding(get: { mapping.action }, set: pick)) {
                ForEach(Actions.groups, id: \.name) { group in
                    Section(group.name) {
                        ForEach(group.actions.filter(isOffered)) { Text(isOff($0) ? "\($0.name) (off)" : $0.name).tag($0.id) }
                    }
                }
            }
            .labelsHidden()
            .frame(width: 205)
            .accessibilityLabel(title)
            extra.lineLimit(1)
            if model.config.has(.tapHold) && mapping.canHold {
                Picker("Hold", selection: $mapping.hold) {
                    Text("Same as tap").tag(Int?.none)
                    ForEach(Actions.all.filter(\.isSimple)) { Text($0.name).tag(Int?.some($0.id)) }
                }
                .frame(width: 170)
            }
        }
        .sheet(isPresented: $recording.value) { Recorder(keys: mapping.macro) { mapping.macro = $0 } }
        .sheet(isPresented: $writing.value) { TextSheet(text: mapping.text ?? "") { mapping.text = $0 } }
    }

    /// Runs only when the person picks from the menu, never when settings are loaded or reset.
    private func pick(_ action: Int) {
        guard action != mapping.action else { return }
        var new = mapping
        new.action = action
        new.text = nil      // a saved text is never the name of a shortcut
        mapping = new
        DispatchQueue.main.async {
            switch new.kind {
            case .macro where new.macro.isEmpty: recording.value = true
            case .open where new.path == nil: choose()
            case .text: writing.value = true
            default: break
            }
        }
    }

    @ViewBuilder private var extra: some View {
        switch mapping.kind {
        case .macro:
            Button(mapping.macro.isEmpty ? "Record…" : short(mapping.macro.map(\.label).joined(separator: " "))) { recording.value = true }
        case .open:
            Button(mapping.path.map { short(FileManager.default.displayName(atPath: $0)) } ?? "Choose…") { choose() }
        case .text:
            Button(mapping.text.map(short) ?? "Write…") { writing.value = true }
        case .shortcut:
            Picker("", selection: $mapping.text) {
                Text("Choose…").tag(String?.none)
                ForEach(model.shortcuts, id: \.self) { Text($0).tag(String?.some($0)) }
            }
            .labelsHidden()
            .onAppear { model.loadShortcuts() }
        default: EmptyView()
        }
    }

    private func short(_ text: String) -> String {
        let line = text.replacingOccurrences(of: "\n", with: " ")
        return line.count > 12 ? line.prefix(11) + "…" : line
    }

    private func isOff(_ a: ActionDef) -> Bool { a.feature.map { !model.config.has($0) } ?? false }
    private func isOffered(_ a: ActionDef) -> Bool {
        (allowSecondary || a.id != Actions.secondaryID) && (!isOff(a) || a.id == mapping.action)
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        if panel.runModal() == .OK, let url = panel.url { mapping.path = url.path }
    }
}

struct TextSheet: View {
    @StateObject private var text: Local<String>
    private let done: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    init(text: String, done: @escaping (String) -> Void) {
        _text = StateObject(wrappedValue: Local(text))
        self.done = done
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Text to type").font(.headline)
            TextEditor(text: $text.value).frame(width: 360, height: 100)
            Text("This is saved on your Mac without protection, so don't use it for passwords.").foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Save") { done(text.value); dismiss() }.buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
    }
}

extension Feature {
    var title: String {
        switch self {
        case .tapHold: return "Tap or hold"
        case .dragLock: return "Drag lock"
        case .gestures: return "Gestures"
        case .holdScroll: return "Hold to scroll"
        case .slowPointer: return "Slow pointer"
        case .shortcuts: return "Run Apple Shortcuts"
        case .savedText: return "Type saved text"
        case .appButtons: return "Different buttons for each app"
        case .smoothScroll: return "Smooth scrolling"
        case .reverseScroll: return "Reverse scroll direction"
        case .ignoreBounces: return "Ignore accidental repeat clicks"
        case .autoPause: return "Pause in chosen apps"
        case .dock: return "Show in the Dock"
        case .smartScroll: return "Smart scrolling"
        case .autoClick: return "Auto click"
        case .clickLock: return "Click lock"
        }
    }

    var detail: String {
        switch self {
        case .tapHold: return "Give a button a second action for when you hold it."
        case .dragLock: return "Click once to start dragging, and again to let go."
        case .gestures: return "Hold a button and move the mouse."
        case .holdScroll: return "Hold a button and move the mouse to scroll."
        case .slowPointer: return "Hold a button to move the pointer slowly."
        case .shortcuts: return "Run one of your shortcuts with a button."
        case .savedText: return "Type something you use often, such as your address."
        case .appButtons: return "For example, different buttons in Safari and Finder."
        case .smoothScroll: return "The wheel glides instead of jumping."
        case .reverseScroll: return "For this mouse only."
        case .ignoreBounces: return "For when single clicks sometimes count as double clicks."
        case .autoPause: return "The mouse works normally there, for example in games."
        case .dock: return "As well as in the menu bar."
        case .smartScroll: return "The wheel moves further when you roll it quickly."
        case .autoClick: return "Clicks for you when the pointer stops moving."
        case .clickLock: return "Hold the left button for a second to keep it held, then click again to let go. For dragging without holding."
        }
    }
}

struct FunctionsTab: View {
    @ObservedObject var model: Model

    var body: some View {
        Form {
            Section {
                LabeledContent("Everything here is off until you turn it on.") { Button("Turn All Off") { model.turnAllOff() } }
            }
            Section {
                ForEach([Feature.tapHold, .dragLock, .holdScroll, .slowPointer, .shortcuts, .savedText, .appButtons, .gestures], id: \.self, content: toggle)
                if model.config.has(.gestures) {
                    ForEach(Array(["Left", "Right", "Up", "Down"].enumerated()), id: \.offset) { i, name in
                        Picker("Move \(name.lowercased())", selection: $model.config.gestures[i]) {
                            ForEach(Actions.all.filter(\.isSimple)) { Text($0.name).tag($0.id) }
                        }
                    }
                }
            } header: { Text("Buttons") } footer: {
                Text("After turning one on, choose it for a button on the Buttons page.").foregroundStyle(.secondary)
            }
            Section("Clicking") {
                toggle(.clickLock)
                toggle(.autoClick)
                if model.config.has(.autoClick) {
                    Picker("Wait before clicking", selection: $model.config.autoClickDelay) {
                        ForEach(Config.autoClickDelays, id: \.self) { Text($0 == 1 ? "1 second" : "\($0.formatted()) seconds").tag($0) }
                    }
                }
            }
            Section("Wheel") {
                toggle(.smoothScroll)
                toggle(.smartScroll)
                toggle(.reverseScroll)
                Picker("While holding the Secondary Functions button", selection: $model.config.heldWheel) {
                    ForEach(WheelMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
            }
            Section("Other") {
                toggle(.ignoreBounces)
                toggle(.dock)
                toggle(.autoPause)
                if model.config.has(.autoPause) {
                    ForEach(model.config.pausedApps, id: \.self) { id in
                        LabeledContent(Model.appName(id)) { Button("Remove") { model.config.pausedApps.removeAll { $0 == id } } }
                    }
                    Button("Add App…") { model.addPausedApp() }
                }
            }
        }
        .formStyle(.grouped)
    }

    private func toggle(_ f: Feature) -> some View {
        Toggle(isOn: Binding(get: { model.config.has(f) }, set: { model.setFeature(f, $0) })) {
            Text(f.title)
            Text(f.detail)
        }
    }
}

struct GeneralTab: View {
    @ObservedObject var model: Model

    var body: some View {
        Form {
            Section {
                Toggle("Open at login", isOn: Binding(get: { model.loginItem }, set: model.setLoginItem))
                Toggle("Change what the buttons do", isOn: $model.enabled)
            }
            Section("Speed (this mouse only)") {
                speed("Pointer speed", $model.config.pointerLevel)
                speed("Wheel speed", $model.config.scrollLevel)
            }
            Section("Settings") {
                LabeledContent("Save a copy or move to another Mac") {
                    Button("Export…") { model.exportSettings() }
                    Button("Import…") { model.importSettings() }
                }
                LabeledContent("Start again") { Button("Restore Defaults…") { model.restoreDefaults() } }
            }
        }
        .formStyle(.grouped)
    }

    private func speed(_ title: String, _ level: Binding<Int>) -> some View {
        Slider(value: Binding(get: { Double(level.wrappedValue) }, set: { level.wrappedValue = Int($0.rounded()) }),
               in: 0...Double(Config.levels.count - 1), step: 1) { Text(title) }
               minimumValueLabel: { Text("Slow") } maximumValueLabel: { Text("Fast") }
    }
}

struct DiagnosticsTab: View {
    @ObservedObject var model: Model

    var body: some View {
        let s = model.status
        VStack(alignment: .leading, spacing: 8) {
            row(s.mouse != nil, "Mouse", s.mouse.map { "\($0.product), \($0.transport), firmware \($0.firmware)" } ?? "Not connected. Check the cable or receiver.")
            row(s.trusted, "Accessibility", s.trusted ? "Allowed" : "Not allowed. Click Allow… above.")
            row(s.receiving, "Mouse events", s.receiving ? "Being received" : model.enabled ? "Not being received" : "Paused")
            row(s.canIdentify, "Tell mice apart", s.canIdentify ? "Supported" : "Not supported by this macOS, so buttons can't be changed")
            row(s.timeouts == 0, "Response", s.timeouts == 0 ? "No delays" : "macOS paused the app \(s.timeouts) times for being slow")
            row(model.bounces == 0, "Switches", model.bounces == 0 ? "No accidental repeats seen" : "\(model.bounces) accidental repeats. A switch may be wearing out.")
            Text("Speed in use: pointer \(s.pointer.formatted()), wheel \(s.scroll.formatted())").foregroundStyle(.secondary)

            Text("Button presses").font(.headline).padding(.top, 6)
            ScrollView {
                VStack(alignment: .leading, spacing: 3) {
                    if model.log.isEmpty { Text("Press the mouse buttons to see them here.").foregroundStyle(.secondary) }
                    ForEach(model.log) { Text($0.text).font(.system(.callout, design: .monospaced)) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
            }
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
            HStack {
                Text("Nothing here is saved or sent.").foregroundStyle(.secondary)
                Spacer()
                Button("Clear") { model.clearLog() }
                Button("Copy Report") { model.copyReport() }
            }
        }
        .padding(16)
    }

    private func row(_ ok: Bool, _ title: String, _ detail: String) -> some View {
        HStack {
            Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill").foregroundStyle(ok ? .green : .orange)
                .accessibilityLabel(ok ? "OK" : "Problem")
            Text(title).frame(width: 110, alignment: .leading)
            Text(detail).foregroundStyle(.secondary)
        }
    }
}

struct AboutTab: View {
    var body: some View {
        HStack(alignment: .top, spacing: 36) {
            VStack(spacing: 8) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 128, height: 128).accessibilityHidden(true)
                Text("SideGrip").font(.largeTitle.bold())
                Text("Version \(Model.version)").foregroundStyle(.secondary)
                Text("Updated by Amar Rassam")
            }
            VStack(alignment: .leading, spacing: 12) {
                Text("A good mouse needs a good app").font(.title2.bold())
                Text("There was nothing wrong with my mouse. The problem was its app. It was made in 2018 for Intel Macs, and my Mac can't run its driver.")
                Text("A good mouse shouldn't end up in a drawer because of old software. So the app was rebuilt from scratch for today's Macs, with all six buttons and new functions the old one never had.")
                Text("The mouse was always good. Now its app is too.")
                Text("Amar Rassam").italic()
                Text("Works with Evoluent VerticalMouse models that have six buttons. Based on how Evoluent's version 1.4.1 worked. Not made or supported by Evoluent.")
                    .font(.callout).foregroundStyle(.secondary).padding(.top, 10)
            }
            .frame(width: 420, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
