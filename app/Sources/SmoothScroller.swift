import Foundation

/// Spreads each wheel click over several small movements.
final class SmoothScroller {
    private let queue = DispatchQueue(label: "smooth scroll", qos: .userInteractive)
    private let send: (Int32, Int32) -> Void   // vertical, horizontal pixels
    private var left = (y: 0.0, x: 0.0)
    private var timer: DispatchSourceTimer?

    init(send: @escaping (Int32, Int32) -> Void) { self.send = send }

    /// The next movement: quick at first, then easing out. Never zero while a whole pixel is left.
    static func step(_ left: Double) -> Int32 {
        guard abs(left) >= 1 else { return 0 }
        let size = max(1, abs(left) * 0.2).rounded()
        return Int32(left < 0 ? -size : size)
    }

    func add(y: Double, x: Double) {
        queue.async { [self] in
            // Changing direction should respond at once, not finish the old scroll first.
            left.y = left.y * y < 0 ? y : left.y + y
            left.x = left.x * x < 0 ? x : left.x + x
            guard timer == nil else { return }
            let t = DispatchSource.makeTimerSource(queue: queue)
            t.schedule(deadline: .now(), repeating: 1.0 / 120)
            t.setEventHandler { [self] in tick() }
            timer = t
            t.resume()
        }
    }

    private func tick() {
        let y = Self.step(left.y), x = Self.step(left.x)
        if y == 0 && x == 0 {
            timer?.cancel()
            timer = nil
            left = (0, 0)
            return
        }
        left.y -= Double(y)
        left.x -= Double(x)
        send(y, x)
    }
}
