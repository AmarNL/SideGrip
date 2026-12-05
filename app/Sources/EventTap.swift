import AppKit
import CoreGraphics

/// Receives mouse events on its own thread, so a busy settings window can't delay clicks.
final class EventTap {
    private static let marker: Int64 = 0x45564F4C   // marks events this app posts
    private let lock = NSLock()
    private var processor: ButtonProcessor
    private var heldFlags: CGEventFlags = []
    private var timeoutCount = 0
    private let sender = SenderCheck()
    private var mouseTap: CFMachPort?
    private var keyTap: CFMachPort?
    private var moveTap: CFMachPort?
    private let source = CGEventSource(stateID: .hidSystemState)
    private lazy var smooth = SmoothScroller { [weak self] y, x in self?.scrollPixels(y: y, x: x) }
    private var on = true
    private var autoClick = AutoClicker()
    private var autoClickWaiting = false
    private var lastWheel = -Double.infinity
    private var lastWheelDirection: Int64 = 0

    struct Press {
        var number: Int      // macOS button number
        var action: String
        var bounce: Bool
    }
    /// Both are called on the main thread.
    var onPress: ((Press) -> Void)?
    var onSlow: ((Bool) -> Void)?
    /// Change Pointer Speed was pressed.
    var onNextSpeed: (() -> Void)?

    init(config: Config) {
        processor = ButtonProcessor(config: config)
    }

    var canIdentifyMouse: Bool { sender.available }
    var isRunning: Bool { mouseTap != nil }
    var isReceiving: Bool { mouseTap.map { CGEvent.tapIsEnabled(tap: $0) } ?? false }
    /// How often macOS paused the app for answering too slowly.
    var timeouts: Int { lock.withLock { timeoutCount } }

    func update(_ config: Config) {
        lock.withLock { processor.config = config }
        updateMoveTap()
    }

    func setFrontmost(_ app: String?) { lock.withLock { processor.app = app } }

    func start() -> Bool {
        guard mouseTap == nil else { return true }
        let mouse: [CGEventType] = [.leftMouseDown, .leftMouseUp, .leftMouseDragged, .rightMouseDown, .rightMouseUp,
                                    .rightMouseDragged, .otherMouseDown, .otherMouseUp, .otherMouseDragged, .scrollWheel]
        guard let tap = makeTap(mouse) else { return false }
        mouseTap = tap
        // Only switched on while a button is acting as a modifier key.
        keyTap = makeTap([.keyDown, .keyUp])
        if let keyTap { CGEvent.tapEnable(tap: keyTap, enable: false) }

        // Only switched on while a drag is locked, or for Auto Click.
        moveTap = makeTap([.mouseMoved])
        updateMoveTap()

        let taps = [tap, keyTap, moveTap].compactMap { $0 }
        let thread = Thread {
            for t in taps {
                CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(nil, t, 0), .commonModes)
            }
            CFRunLoopRun()
        }
        thread.name = "mouse events"
        thread.qualityOfService = .userInteractive
        thread.start()
        return true
    }

    func setEnabled(_ on: Bool) {
        guard let mouseTap else { return }
        lock.withLock { self.on = on }
        CGEvent.tapEnable(tap: mouseTap, enable: on)
        updateMoveTap()
        if !on {
            let (held, locked) = lock.withLock { () -> (CGEventFlags, Bool) in
                let locked = processor.dragLocked
                processor = ButtonProcessor(config: processor.config, app: processor.app)   // forget half-finished presses
                return (heldFlags, locked)
            }
            if !held.isEmpty { setModifier(held, down: false) }
            if locked { setDragLock(false) }
            CGAssociateMouseAndMouseCursorPosition(1)
            onSlow?(false)
        }
    }

    private func makeTap(_ types: [CGEventType]) -> CFMachPort? {
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        return CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                 eventsOfInterest: mask, callback: { _, type, event, ref in
            Unmanaged<EventTap>.fromOpaque(ref!).takeUnretainedValue().handle(type, event)
        }, userInfo: Unmanaged.passUnretained(self).toOpaque())
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        let pass = Unmanaged.passUnretained(event)
        switch type {
        case .tapDisabledByTimeout:
            lock.withLock { timeoutCount += 1 }
            if let mouseTap { CGEvent.tapEnable(tap: mouseTap, enable: true) }
            return pass
        case .tapDisabledByUserInput:
            return pass
        case .mouseMoved:
            if event.getIntegerValueField(.eventSourceUserData) != Self.marker, sender.isEvoluent(event) { autoClickMoved(event) }
            return Unmanaged.passUnretained(moved(event))
        case .keyDown, .keyUp:
            event.flags.formUnion(lock.withLock { heldFlags })
            return pass
        default: break
        }
        guard event.getIntegerValueField(.eventSourceUserData) != Self.marker, sender.isEvoluent(event) else { return pass }
        event.flags.formUnion(lock.withLock { heldFlags })

        if type == .scrollWheel {
            return scroll(event) ? pass : nil
        }

        let number = Int(event.getIntegerValueField(.mouseEventButtonNumber))
        enum Phase { case down, drag, up }
        let phase: Phase
        switch type {
        case .leftMouseDown, .rightMouseDown, .otherMouseDown: phase = .down
        case .leftMouseUp, .rightMouseUp, .otherMouseUp: phase = .up
        default: phase = .drag
        }
        let time = ProcessInfo.processInfo.systemUptime
        let (outcome, press) = lock.withLock { () -> (ButtonProcessor.Outcome, Press?) in
            switch phase {
            case .down:
                autoClick.reset()
                let outcome = processor.down(number, time: time)
                return (outcome, Press(number: number, action: processor.actionName(number), bounce: processor.lastWasBounce))
            case .drag: return (processor.drag(number, dx: event.getDoubleValueField(.mouseEventDeltaX),
                                               dy: event.getDoubleValueField(.mouseEventDeltaY)), nil)
            case .up: return (processor.up(number, time: time), nil)
            }
        }
        if let press { DispatchQueue.main.async { self.onPress?(press) } }

        switch outcome {
        case .pass:
            return pass
        case .rewrite(let button, let flags):
            let types: [CGEventType]
            switch button {
            case .left: types = [.leftMouseDown, .leftMouseDragged, .leftMouseUp]
            case .right: types = [.rightMouseDown, .rightMouseDragged, .rightMouseUp]
            default: types = [.otherMouseDown, .otherMouseDragged, .otherMouseUp]
            }
            event.type = types[phase == .down ? 0 : phase == .drag ? 1 : 2]
            event.setIntegerValueField(.mouseEventButtonNumber, value: Int64(button.rawValue))
            event.flags.formUnion(flags)
            return pass
        case .swallow:
            return phase == .drag ? Unmanaged.passUnretained(moved(event)) : nil
        case .run(let mapping):
            run(mapping, at: event.location)
            return phase == .drag ? Unmanaged.passUnretained(moved(event)) : nil
        case .waitForHold:
            DispatchQueue.global(qos: .userInteractive).asyncAfter(deadline: .now() + ButtonProcessor.holdDelay) { [self] in
                guard let mapping = lock.withLock({ processor.holdDue(number, pressedAt: time) }) else { return }
                run(mapping, at: CGEvent(source: nil)?.location ?? .zero)
            }
            return nil
        case .dragLock(let on):
            setDragLock(on)
            return nil
        case .lockHeld:
            updateMoveTap()   // the left button stays down until the next press
            return nil
        case .holdScroll(let on):
            CGAssociateMouseAndMouseCursorPosition(on ? 0 : 1)   // keeps the pointer still while scrolling
            return nil
        case .scrollBy(let dx, let dy):
            scrollPixels(y: Int32(dy), x: Int32(dx))
            return nil
        case .holdModifier(let flags):
            setModifier(flags, down: true)
            return nil
        case .releaseModifier(let flags):
            setModifier(flags, down: false)
            return nil
        case .slowPointer(let on):
            DispatchQueue.main.async { self.onSlow?(on) }
            return nil
        }
    }

    /// A button that apps shouldn't see is down: keep the pointer moving, or a locked drag dragging.
    private func moved(_ event: CGEvent) -> CGEvent {
        let dragging = lock.withLock { processor.dragLocked }
        event.type = dragging ? .leftMouseDragged : .mouseMoved
        if dragging { event.setIntegerValueField(.mouseEventButtonNumber, value: 0) }
        return event
    }

    /// Mouse moves are only looked at while a drag is locked, or for Auto Click.
    private func updateMoveTap() {
        guard let moveTap else { return }
        let want = lock.withLock { on && (processor.dragLocked || processor.config.has(.autoClick)) }
        CGEvent.tapEnable(tap: moveTap, enable: want)
    }

    /// Auto Click only clicks a pointer moved by this mouse, with no buttons held. Call with the lock held.
    private var autoClickAllowed: Bool { on && processor.config.has(.autoClick) && !processor.paused && !processor.anyHeld }

    private func autoClickMoved(_ event: CGEvent) {
        let time = ProcessInfo.processInfo.systemUptime
        let delay = lock.withLock { () -> Double? in
            guard autoClickAllowed else { return nil }
            autoClick.moved(dx: event.getDoubleValueField(.mouseEventDeltaX), dy: event.getDoubleValueField(.mouseEventDeltaY), at: time)
            if autoClickWaiting { return nil }
            autoClickWaiting = true
            return processor.config.autoClickDelay
        }
        if let delay { checkAutoClick(after: delay) }
    }

    private func checkAutoClick(after delay: Double) {
        DispatchQueue.global(qos: .userInteractive).asyncAfter(deadline: .now() + delay) { [self] in
            let next = lock.withLock { () -> Double? in
                var next: Double?
                if autoClickAllowed {
                    next = autoClick.check(at: ProcessInfo.processInfo.systemUptime, delay: processor.config.autoClickDelay)
                } else {
                    autoClick.reset()
                }
                autoClickWaiting = (next ?? 0) > 0
                return next
            }
            if next == 0 {
                let point = CGEvent(source: nil)?.location ?? .zero
                for type in [CGEventType.leftMouseDown, .leftMouseUp] {
                    let e = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: .left)
                    e?.setIntegerValueField(.mouseEventClickState, value: 1)
                    post(e)
                }
            } else if let next {
                checkAutoClick(after: next)
            }
        }
    }

    private func setDragLock(_ on: Bool) {
        updateMoveTap()
        let e = CGEvent(mouseEventSource: source, mouseType: on ? .leftMouseDown : .leftMouseUp,
                        mouseCursorPosition: CGEvent(source: nil)?.location ?? .zero, mouseButton: .left)
        e?.setIntegerValueField(.mouseEventClickState, value: 1)
        post(e)
    }

    private func scrollPixels(y: Int32, x: Int32) {
        post(CGEvent(scrollWheelEvent2Source: source, units: .pixel, wheelCount: 2, wheel1: y, wheel2: x, wheel3: 0))
    }

    /// Returns false when the scroll was used for something else and apps shouldn't see it.
    private func scroll(_ event: CGEvent) -> Bool {
        let (config, held, paused) = lock.withLock { (processor.config, processor.secondaryHeld, processor.paused) }
        if paused { return true }
        let lines = event.getIntegerValueField(.scrollWheelEventDeltaAxis1)
        if held && lines != 0 {
            let natural = NSEvent(cgEvent: event)?.isDirectionInvertedFromDevice ?? false
            let up = (lines > 0) != natural
            switch config.heldWheel {
            case .volume: media(up ? 0 : 1); return false
            case .zoom: press(up ? 24 : 27, .maskCommand); return false
            case .horizontal: Self.sideways(event)
            case .normal: break
            }
        }
        if config.has(.reverseScroll) { Self.reverse(event) }
        if config.has(.smartScroll) && event.getIntegerValueField(.scrollWheelEventIsContinuous) == 0 {
            let direction = event.getIntegerValueField(.scrollWheelEventDeltaAxis1).signum() * 2
                + event.getIntegerValueField(.scrollWheelEventDeltaAxis2).signum()
            let time = ProcessInfo.processInfo.systemUptime
            let factor = lock.withLock { () -> Double in
                defer { lastWheel = time; lastWheelDirection = direction }
                return direction == lastWheelDirection ? SmartScroll.factor(time - lastWheel) : 1
            }
            if factor > 1 { Self.scale(event, by: factor) }
        }
        if config.has(.smoothScroll) && event.getIntegerValueField(.scrollWheelEventIsContinuous) == 0 {
            // Three times the point distance is about what apps scroll for one wheel click.
            smooth.add(y: event.getDoubleValueField(.scrollWheelEventPointDeltaAxis1) * 3,
                       x: event.getDoubleValueField(.scrollWheelEventPointDeltaAxis2) * 3)
            return false
        }
        return true
    }

    static func sideways(_ event: CGEvent) {
        let lines = event.getIntegerValueField(.scrollWheelEventDeltaAxis1)
        let points = event.getIntegerValueField(.scrollWheelEventPointDeltaAxis1)
        let fixed = event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1)
        event.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: 0)
        event.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: 0)
        event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: 0)
        event.setIntegerValueField(.scrollWheelEventDeltaAxis2, value: lines)
        event.setIntegerValueField(.scrollWheelEventPointDeltaAxis2, value: points)
        event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2, value: fixed)
    }

    /// Scrolls further for one wheel click, on both axes.
    static func scale(_ event: CGEvent, by factor: Double) {
        let axes: [(CGEventField, CGEventField, CGEventField)] = [
            (.scrollWheelEventDeltaAxis1, .scrollWheelEventPointDeltaAxis1, .scrollWheelEventFixedPtDeltaAxis1),
            (.scrollWheelEventDeltaAxis2, .scrollWheelEventPointDeltaAxis2, .scrollWheelEventFixedPtDeltaAxis2),
        ]
        for (line, point, fixed) in axes {
            let l = event.getIntegerValueField(line), p = event.getIntegerValueField(point), f = event.getDoubleValueField(fixed)
            // Setting the line delta resets the other two, so it goes first.
            event.setIntegerValueField(line, value: Int64((Double(l) * factor).rounded()))
            event.setIntegerValueField(point, value: Int64((Double(p) * factor).rounded()))
            event.setDoubleValueField(fixed, value: f * factor)
        }
    }

    static func reverse(_ event: CGEvent) {
        let lines = event.getIntegerValueField(.scrollWheelEventDeltaAxis1)
        let points = event.getIntegerValueField(.scrollWheelEventPointDeltaAxis1)
        let fixed = event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1)
        // Setting the line delta resets the other two, so it goes first.
        event.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: -lines)
        event.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: -points)
        event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: -fixed)
    }

    private func run(_ mapping: Mapping, at point: CGPoint) {
        switch mapping.kind {
        case .doubleClick:
            for click in 1...2 {
                for type in [CGEventType.leftMouseDown, .leftMouseUp] {
                    let e = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: .left)
                    e?.setIntegerValueField(.mouseEventClickState, value: Int64(click))
                    post(e)
                }
            }
        case .key(let code, let flags):
            press(code, flags)
        case .macro:
            for stroke in mapping.macro { press(stroke.code, CGEventFlags(rawValue: stroke.flags)) }
        case .media(let key):
            media(key)
        case .open:
            if let path = mapping.path { DispatchQueue.main.async { NSWorkspace.shared.open(URL(fileURLWithPath: path)) } }
        case .shortcut:
            guard let name = mapping.text else { return }
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            p.arguments = ["run", name]
            try? p.run()
        case .text:
            for event in Self.typing(mapping.text ?? "", source) { post(event) }
        case .pointerSpeed:
            DispatchQueue.main.async { self.onNextSpeed?() }
        default: break
        }
    }

    /// Types text directly, so the clipboard is left alone. macOS takes about 20 characters per event.
    static func typing(_ text: String, _ source: CGEventSource?) -> [CGEvent] {
        var chunks: [[UInt16]] = [[]]
        for character in text {
            let units = Array(String(character).utf16)
            if chunks[chunks.count - 1].count + units.count > 20 { chunks.append([]) }
            chunks[chunks.count - 1] += units
        }
        return chunks.filter { !$0.isEmpty }.flatMap { units in
            [true, false].compactMap { down in
                let e = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: down)
                e?.flags = []
                e?.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
                return e
            }
        }
    }

    private func press(_ code: CGKeyCode, _ flags: CGEventFlags) {
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down)
            e?.flags = flags
            post(e)
        }
    }

    /// The special keys on an Apple keyboard: volume, brightness, playback.
    private func media(_ key: Int) {
        DispatchQueue.main.async {
            for state in [0xA, 0xB] {   // down, up
                let e = NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: .init(rawValue: UInt(state) << 8),
                                           timestamp: 0, windowNumber: 0, context: nil, subtype: 8,
                                           data1: key << 16 | state << 8, data2: -1)
                self.post(e?.cgEvent)
            }
        }
    }

    private func setModifier(_ flags: CGEventFlags, down: Bool) {
        let now = lock.withLock { () -> CGEventFlags in
            if down { heldFlags.formUnion(flags) } else { heldFlags.subtract(flags) }
            return heldFlags
        }
        if let keyTap { CGEvent.tapEnable(tap: keyTap, enable: !now.isEmpty) }
        let keys: [(CGEventFlags, CGKeyCode)] = [(.maskShift, 56), (.maskControl, 59), (.maskAlternate, 58), (.maskCommand, 55)]
        for (flag, code) in keys where flags.contains(flag) {
            let e = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down)
            e?.type = .flagsChanged
            e?.flags = now
            post(e)
        }
    }

    private func post(_ event: CGEvent?) {
        event?.setIntegerValueField(.eventSourceUserData, value: Self.marker)
        event?.post(tap: .cghidEventTap)
    }
}
