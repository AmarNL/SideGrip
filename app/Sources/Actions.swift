import CoreGraphics
import Foundation

enum ActionKind: Equatable {
    case disabled
    case click(CGMouseButton, CGEventFlags)
    case doubleClick
    case key(CGKeyCode, CGEventFlags)
    case media(Int)
    case macro
    case open
    case secondary
    case modifier(CGEventFlags)
    case slowPointer
    case dragLock
    case gesture
    case holdScroll
    case shortcut
    case text
    case pointerSpeed
}

struct ActionDef: Identifiable {
    let id: Int
    let name: String
    let kind: ActionKind

    /// The function that must be switched on before this action works.
    var feature: Feature? {
        switch kind {
        case .slowPointer: return .slowPointer
        case .dragLock: return .dragLock
        case .gesture: return .gestures
        case .holdScroll: return .holdScroll
        case .shortcut: return .shortcuts
        case .text: return .savedText
        default: return nil
        }
    }

    /// Finishes at once and needs nothing else chosen, so it can be a hold or gesture action.
    var isSimple: Bool {
        switch kind {
        case .key, .media, .doubleClick, .pointerSpeed: return true
        default: return false
        }
    }
}

/// Optional functions. Every one is off until the person turns it on.
enum Feature: String, Codable, CaseIterable {
    case tapHold, dragLock, gestures, holdScroll, slowPointer, shortcuts, savedText, appButtons
    case smoothScroll, reverseScroll
    case ignoreBounces, autoPause, dock
    case smartScroll, autoClick, clickLock
}

/// What a button can do. Ids below 100, with their key codes and modifiers, come from the
/// original 1.4.1 driver (Dashboard and Activate Spaces are gone: macOS removed them).
/// Ids from 100 up are new. Ids are saved in people's settings, so never reuse one.
enum Actions {
    private static let arrow: CGEventFlags = [.maskControl, .maskSecondaryFn, .maskNumericPad]
    private static let cmd = CGEventFlags.maskCommand
    private static let cmdShift: CGEventFlags = [.maskCommand, .maskShift]

    static let macroID = 14
    static let secondaryID = 25
    static let openID = 100
    private static let fn = CGEventFlags.maskSecondaryFn

    static let groups: [(name: String, actions: [ActionDef])] = [
        ("Mouse", [
            .init(id: 1, name: "Left Click", kind: .click(.left, [])),
            .init(id: 2, name: "Right Click", kind: .click(.right, [])),
            .init(id: 37, name: "Middle Click", kind: .click(.center, [])),
            .init(id: 9, name: "Double Click", kind: .doubleClick),
            .init(id: 15, name: "Left Click + Command", kind: .click(.left, .maskCommand)),
            .init(id: 16, name: "Left Click + Option", kind: .click(.left, .maskAlternate)),
            .init(id: 17, name: "Left Click + Shift", kind: .click(.left, .maskShift)),
            .init(id: 101, name: "Slow Pointer While Held", kind: .slowPointer),
            .init(id: 102, name: "Drag Lock", kind: .dragLock),
            .init(id: 103, name: "Gestures", kind: .gesture),
            .init(id: 104, name: "Hold to Scroll", kind: .holdScroll),
            .init(id: 165, name: "Change Pointer Speed", kind: .pointerSpeed),
            .init(id: 25, name: "Secondary Functions", kind: .secondary),
            .init(id: 0, name: "Disabled", kind: .disabled),
        ]),
        ("Custom", [
            .init(id: 14, name: "Keystroke Recording", kind: .macro),
            .init(id: 100, name: "Open App, File or Folder", kind: .open),
            .init(id: 105, name: "Run Shortcut", kind: .shortcut),
            .init(id: 106, name: "Type Saved Text", kind: .text),
        ]),
        ("Browser and Tabs", [
            .init(id: 4, name: "Back", kind: .key(33, cmd)),
            .init(id: 12, name: "Forward", kind: .key(30, cmd)),
            .init(id: 110, name: "Reload", kind: .key(15, cmd)),
            .init(id: 111, name: "New Tab", kind: .key(17, cmd)),
            .init(id: 112, name: "Reopen Closed Tab", kind: .key(17, cmdShift)),
            .init(id: 113, name: "Previous Tab", kind: .key(33, cmdShift)),
            .init(id: 114, name: "Next Tab", kind: .key(30, cmdShift)),
            .init(id: 115, name: "Zoom In", kind: .key(24, cmd)),
            .init(id: 116, name: "Zoom Out", kind: .key(27, cmd)),
        ]),
        ("Editing", [
            .init(id: 6, name: "Copy", kind: .key(8, cmd)),
            .init(id: 7, name: "Cut", kind: .key(7, cmd)),
            .init(id: 21, name: "Paste", kind: .key(9, cmd)),
            .init(id: 120, name: "Select All", kind: .key(0, cmd)),
            .init(id: 33, name: "Undo", kind: .key(6, cmd)),
            .init(id: 121, name: "Redo", kind: .key(6, cmdShift)),
            .init(id: 122, name: "Save", kind: .key(1, cmd)),
            .init(id: 11, name: "Find", kind: .key(3, cmd)),
        ]),
        ("Sound and Screen", [
            .init(id: 130, name: "Play/Pause", kind: .media(16)),
            .init(id: 131, name: "Next Track", kind: .media(17)),
            .init(id: 132, name: "Previous Track", kind: .media(18)),
            .init(id: 133, name: "Volume Up", kind: .media(0)),
            .init(id: 134, name: "Volume Down", kind: .media(1)),
            .init(id: 135, name: "Mute", kind: .media(7)),
            .init(id: 136, name: "Brightness Up", kind: .media(2)),
            .init(id: 137, name: "Brightness Down", kind: .media(3)),
        ]),
        ("Windows and Mac", [
            .init(id: 31, name: "Show Mission Control", kind: .key(126, arrow)),
            .init(id: 32, name: "Show Application Windows", kind: .key(125, arrow)),
            .init(id: 34, name: "Move Left a Space", kind: .key(123, arrow)),
            .init(id: 35, name: "Move Right a Space", kind: .key(124, arrow)),
            .init(id: 27, name: "Show/Hide Desktop", kind: .key(103, .maskSecondaryFn)),
            .init(id: 28, name: "Show/Hide Dock", kind: .key(2, [.maskCommand, .maskAlternate])),
            .init(id: 140, name: "Next Window", kind: .key(50, cmd)),
            .init(id: 141, name: "Full Screen", kind: .key(3, [.maskCommand, .maskControl])),
            .init(id: 5, name: "Close", kind: .key(13, cmd)),
            .init(id: 146, name: "Quit App", kind: .key(12, cmd)),
            .init(id: 18, name: "Minimize", kind: .key(46, cmd)),
            .init(id: 147, name: "Fill Screen", kind: .key(3, [.maskSecondaryFn, .maskControl])),
            .init(id: 142, name: "Spotlight", kind: .key(49, cmd)),
            .init(id: 143, name: "Lock Screen", kind: .key(12, [.maskCommand, .maskControl])),
            .init(id: 144, name: "Emoji Picker", kind: .key(49, [.maskCommand, .maskControl])),
            .init(id: 13, name: "Info", kind: .key(34, cmd)),
            .init(id: 3, name: "Applications (Finder)", kind: .key(0, cmdShift)),
            .init(id: 24, name: "Screenshot to File", kind: .key(20, cmdShift)),
            .init(id: 22, name: "Screenshot to Clipboard", kind: .key(20, [.maskCommand, .maskShift, .maskControl])),
            .init(id: 145, name: "Screenshot Toolbar", kind: .key(23, cmdShift)),
        ]),
        ("Keys", [
            .init(id: 23, name: "Return", kind: .key(36, [])),
            .init(id: 10, name: "Escape", kind: .key(53, [])),
            .init(id: 8, name: "Delete", kind: .key(51, [])),
            .init(id: 164, name: "Forward Delete", kind: .key(117, fn)),
            .init(id: 29, name: "Spacebar", kind: .key(49, [])),
            .init(id: 30, name: "Tab", kind: .key(48, [])),
            .init(id: 20, name: "Page Up", kind: .key(116, .maskSecondaryFn)),
            .init(id: 19, name: "Page Down", kind: .key(121, .maskSecondaryFn)),
            .init(id: 150, name: "Home", kind: .key(115, .maskSecondaryFn)),
            .init(id: 151, name: "End", kind: .key(119, .maskSecondaryFn)),
            .init(id: 38, name: "Shift Key", kind: .modifier(.maskShift)),
            .init(id: 39, name: "Control Key", kind: .modifier(.maskControl)),
            .init(id: 40, name: "Option Key", kind: .modifier(.maskAlternate)),
            .init(id: 41, name: "Command Key", kind: .modifier(.maskCommand)),
        ]),
        ("Function Keys", zip(152...163, [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111]).enumerated().map { i, k in
            ActionDef(id: k.0, name: "F\(i + 1)", kind: .key(CGKeyCode(k.1), fn))
        }),
    ]
    static let all = groups.flatMap(\.actions)
    static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
    /// Actions from SideGrip-X that a Mac does with another action: Run (Windows and Linux) is Spotlight.
    static let sameAs = [148: 142]
}

struct KeyStroke: Codable, Equatable {
    var code: UInt16
    var flags: UInt64
    var label: String
}

struct Mapping: Codable, Equatable {
    var action: Int
    var macro: [KeyStroke] = []
    var path: String?           // for "Open App, File or Folder"
    var text: String?           // the saved text, or the name of the shortcut
    var hold: Int?              // action when the button is held instead of tapped
    var kind: ActionKind { Actions.byID[action]?.kind ?? .disabled }
    var name: String { Actions.byID[action]?.name ?? "Unknown" }

    /// Clicks can't have a hold action, because holding a click is how you drag.
    var canHold: Bool {
        switch kind {
        case .key, .media, .macro, .open, .doubleClick, .shortcut, .text, .disabled, .pointerSpeed: return true
        default: return false
        }
    }
}

struct Buttons: Codable, Equatable {
    var primary: [Mapping]      // buttons 1...6
    var secondary: [Mapping]    // secondary button + 1...4
}

/// What the wheel does while the Secondary Functions button is held.
enum WheelMode: String, Codable, CaseIterable {
    case normal = "Scroll normally", horizontal = "Scroll sideways", volume = "Change volume", zoom = "Zoom in and out"
}

struct Config: Codable, Equatable {
    var buttons: Buttons
    var apps: [String: Buttons] = [:]   // by bundle identifier
    var pointerLevel: Int
    var scrollLevel: Int
    var heldWheel = WheelMode.normal
    var features: Set<Feature> = []
    var gestures = [34, 35, 31, 32]     // actions for left, right, up, down
    var pausedApps: [String] = []
    var autoClickDelay = 1.0           // seconds the pointer must stay still

    func has(_ feature: Feature) -> Bool { features.contains(feature) }

    /// Speed steps used by the original driver.
    static let levels: [Double] = [0, 0.125, 0.3125, 0.5, 0.6875, 0.875, 1, 1.5, 2, 3]

    static func nearestLevel(_ value: Double) -> Int {
        levels.indices.min { abs(levels[$0] - value) < abs(levels[$1] - value) }!
    }

    /// The steps Change Pointer Speed goes through: slow, normal and fast.
    static let speedSteps = [2, 5, 8]

    /// The next step up, or the first after the fastest. A speed between steps goes to the next one up.
    static func nextSpeed(_ level: Int) -> Int { speedSteps.first { $0 > level } ?? speedSteps[0] }

    /// The choices for how long the pointer stays still before Auto Click clicks.
    static let autoClickDelays = [0.5, 1, 1.5, 2, 3]

    static let defaults = Config(
        buttons: Buttons(primary: [1, 9, 2, 12, 4, 25].map { Mapping(action: $0) },
                         secondary: [1, 9, 2, 12].map { Mapping(action: $0) }),
        pointerLevel: 5, scrollLevel: 5)

    /// Guards against damaged or hand-edited settings files.
    var isValid: Bool {
        ([buttons] + apps.values).allSatisfy { $0.primary.count == 6 && $0.secondary.count == 4 }
            && gestures.count == 4 && Self.levels.indices.contains(pointerLevel) && Self.levels.indices.contains(scrollLevel)
            && (0.3...5).contains(autoClickDelay)
    }

    static func load(_ data: Data) -> Config? {
        guard let config = try? JSONDecoder().decode(Config.self, from: data), config.isValid else { return nil }
        return config
    }
}

extension Config {
    private enum OldKeys: String, CodingKey { case primary, secondary, reverseScroll, ignoreBounces }

    /// Also reads settings saved by VerticalMouse 2.0 and 2.1.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let old = try decoder.container(keyedBy: OldKeys.self)
        if let b = try c.decodeIfPresent(Buttons.self, forKey: .buttons) {
            buttons = b
        } else {
            buttons = Buttons(primary: try old.decode([Mapping].self, forKey: .primary),
                              secondary: try old.decode([Mapping].self, forKey: .secondary))
        }
        apps = try c.decodeIfPresent([String: Buttons].self, forKey: .apps) ?? [:]
        pointerLevel = try c.decode(Int.self, forKey: .pointerLevel)
        scrollLevel = try c.decode(Int.self, forKey: .scrollLevel)
        heldWheel = try c.decodeIfPresent(WheelMode.self, forKey: .heldWheel) ?? .normal
        gestures = try c.decodeIfPresent([Int].self, forKey: .gestures) ?? [34, 35, 31, 32]
        pausedApps = try c.decodeIfPresent([String].self, forKey: .pausedApps) ?? []
        autoClickDelay = try c.decodeIfPresent(Double.self, forKey: .autoClickDelay) ?? 1
        if let names = try c.decodeIfPresent([String].self, forKey: .features) {
            features = Set(names.compactMap(Feature.init))
        } else {
            // Older versions had no switches. Keep on whatever was in use.
            if try old.decodeIfPresent(Bool.self, forKey: .reverseScroll) == true { features.insert(.reverseScroll) }
            if try old.decodeIfPresent(Bool.self, forKey: .ignoreBounces) == true { features.insert(.ignoreBounces) }
            if !apps.isEmpty { features.insert(.appButtons) }
            let used = ([buttons] + apps.values).flatMap { $0.primary + $0.secondary }
            features.formUnion(used.compactMap { Actions.byID[$0.action]?.feature })
        }
        // Settings from SideGrip-X can hold actions a Mac does with another action.
        func mac(_ id: Int) -> Int { Actions.sameAs[id] ?? id }
        func mac(_ b: Buttons) -> Buttons {
            func m(_ x: Mapping) -> Mapping { var x = x; x.action = mac(x.action); x.hold = x.hold.map(mac); return x }
            return Buttons(primary: b.primary.map(m), secondary: b.secondary.map(m))
        }
        buttons = mac(buttons)
        apps = apps.mapValues(mac)
        gestures = gestures.map(mac)
    }
}
