import CoreGraphics

/// Decides what each physical button press means. No system calls, so it can be tested alone.
struct ButtonProcessor {
    enum Outcome: Equatable {
        case pass                              // leave the event alone
        case rewrite(CGMouseButton, CGEventFlags) // turn it into this click
        case swallow                           // hide it from apps
        case run(Mapping)                      // hide it and do this once
        case holdModifier(CGEventFlags)
        case releaseModifier(CGEventFlags)
        case slowPointer(Bool)
        case waitForHold                       // tap or hold: not known yet
        case dragLock(Bool)
        case holdScroll(Bool)
        case scrollBy(Double, Double)
        case lockHeld                          // hide the release and keep the left button down, as a locked drag
    }

    /// A switch that reopens and closes faster than a finger can is worn, not double-clicked.
    static let bounceWindow = 0.03
    static let holdDelay = 0.35
    static let gestureDistance = 60.0
    static let clickLockDelay = 1.0

    var config: Config
    var app: String?                           // frontmost app's bundle identifier
    private var active: [Int: Mapping] = [:]
    private var waiting: [Int: Double] = [:]   // tap-or-hold presses, by press time
    private var travel: [Int: CGVector] = [:]  // gestures in progress
    private var lastUp: [Int: Double] = [:]
    private var downAt: [Int: Double] = [:]
    private(set) var lastWasBounce = false
    private(set) var dragLocked = false

    init(config: Config, app: String? = nil) { self.config = config; self.app = app }

    /// macOS button number -> the number printed in Evoluent's diagrams.
    /// From the driver's report flags 01 04 02 10 08 20.
    static func label(forButton number: Int) -> Int? {
        [0: 1, 2: 2, 1: 3, 4: 4, 3: 5, 5: 6][number]
    }

    var secondaryHeld: Bool { active.values.contains { $0.kind == .secondary } }
    var anyHeld: Bool { !active.isEmpty || dragLocked }
    var paused: Bool { config.has(.autoPause) && (app.map(config.pausedApps.contains) ?? false) }
    func actionName(_ number: Int) -> String { active[number]?.name ?? "Not changed" }

    mutating func down(_ number: Int, time: Double) -> Outcome {
        lastWasBounce = lastUp[number].map { time - $0 < Self.bounceWindow } ?? false
        if dragLocked {                        // any button lets go of a locked drag
            dragLocked = false
            active[number] = Mapping(action: 0)
            return .dragLock(false)
        }
        if lastWasBounce && config.has(.ignoreBounces) {
            active[number] = Mapping(action: 0)
            return .swallow
        }
        guard let label = Self.label(forButton: number), !paused else { return .pass }
        let buttons = (config.has(.appButtons) ? app.flatMap { config.apps[$0] } : nil) ?? config.buttons
        let mapping = secondaryHeld && label <= buttons.secondary.count
            ? buttons.secondary[label - 1] : buttons.primary[label - 1]
        // An action whose function is switched off leaves the button as a normal mouse button.
        if let feature = Actions.byID[mapping.action]?.feature, !config.has(feature) { return .pass }
        active[number] = mapping
        downAt[number] = time
        if config.has(.tapHold) && mapping.hold != nil && mapping.canHold {
            waiting[number] = time
            return .waitForHold
        }
        switch mapping.kind {
        case .click: return held(number)
        case .disabled, .secondary: return .swallow
        case .modifier(let flags): return .holdModifier(flags)
        case .slowPointer: return .slowPointer(true)
        case .dragLock: dragLocked = true; return .dragLock(true)
        case .gesture: travel[number] = .zero; return .swallow
        case .holdScroll: return .holdScroll(true)
        case .doubleClick, .key, .media, .macro, .open, .shortcut, .text, .pointerSpeed: return .run(mapping)
        }
    }

    /// Called once the hold delay has passed. Returns what to do if the button is still down.
    mutating func holdDue(_ number: Int, pressedAt: Double) -> Mapping? {
        guard waiting[number] == pressedAt, let hold = active[number]?.hold else { return nil }
        waiting[number] = nil
        return Mapping(action: hold)
    }

    mutating func drag(_ number: Int, dx: Double = 0, dy: Double = 0) -> Outcome {
        if active[number]?.kind == .holdScroll { return .scrollBy(dx, dy) }
        if var t = travel[number] {
            t.dx += dx; t.dy += dy
            travel[number] = t
            guard max(abs(t.dx), abs(t.dy)) >= Self.gestureDistance else { return .swallow }
            travel[number] = nil               // one gesture per press
            let direction = abs(t.dx) > abs(t.dy) ? (t.dx < 0 ? 0 : 1) : (t.dy < 0 ? 2 : 3)
            return .run(Mapping(action: config.gestures[direction]))
        }
        return held(number)
    }

    /// Uses whatever was decided at press time, even if settings or the app changed since.
    private func held(_ number: Int) -> Outcome {
        guard let mapping = active[number] else { return .pass }
        if case .click(let button, let flags) = mapping.kind {
            return Int(button.rawValue) == number && flags.isEmpty ? .pass : .rewrite(button, flags)
        }
        return .swallow
    }

    mutating func up(_ number: Int, time: Double) -> Outcome {
        lastUp[number] = time
        travel[number] = nil
        let outcome = held(number)
        let mapping = active.removeValue(forKey: number)
        let pressed = downAt.removeValue(forKey: number)
        // Click lock: a left click held long enough stays held until the next press.
        if config.has(.clickLock), let mapping, case .click(.left, let flags) = mapping.kind, flags.isEmpty,
           let pressed, time - pressed >= Self.clickLockDelay {
            dragLocked = true
            return .lockHeld
        }
        if waiting.removeValue(forKey: number) != nil, let mapping {
            return mapping.kind == .disabled ? .swallow : .run(mapping)   // it was a tap
        }
        switch mapping?.kind {
        case .modifier(let flags)?: return .releaseModifier(flags)
        case .slowPointer?: return .slowPointer(false)
        case .holdScroll?: return .holdScroll(false)
        default: return outcome
        }
    }
}
