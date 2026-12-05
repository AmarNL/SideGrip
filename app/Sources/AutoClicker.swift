import Foundation

/// Decides when Auto Click clicks: once, after the pointer has moved and then stayed still. No system calls, so it can be tested alone.
struct AutoClicker {
    /// Smaller movements, such as a hand resting on the mouse, don't count.
    static let minDistance = 5.0

    private var distance = 0.0
    private var lastMove = 0.0

    mutating func moved(dx: Double, dy: Double, at time: Double) {
        distance += (dx * dx + dy * dy).squareRoot()
        lastMove = time
    }

    /// A button was pressed, or Auto Click shouldn't click for the movement so far.
    mutating func reset() { distance = 0 }

    /// Nil: nothing to do. Zero: click now. Otherwise: look again after this many seconds.
    mutating func check(at time: Double, delay: Double) -> Double? {
        guard distance >= Self.minDistance else { return nil }
        let wait = lastMove + delay - time
        if wait > 0.001 { return wait }
        distance = 0
        return 0
    }
}

enum SmartScroll {
    /// Wheel clicks closer together than this move further.
    static let fast = 0.1, most = 4.0

    /// How much further one wheel click scrolls, from the seconds since the one before it.
    static func factor(_ seconds: Double) -> Double { seconds >= fast || seconds <= 0 ? 1 : min(most, fast / seconds) }
}
