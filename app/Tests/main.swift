import CoreGraphics
import Foundation

var failures = 0
func check(_ name: String, _ ok: Bool) { print(ok ? "ok   " : "FAIL ", name); if !ok { failures += 1 } }

var clock = 0.0
extension ButtonProcessor {
    mutating func down(_ n: Int) -> Outcome { clock += 1; return down(n, time: clock) }
    mutating func up(_ n: Int) -> Outcome { clock += 1; return up(n, time: clock) }
}

// macOS numbers: button1=0 button2=2 button3=1 button4=4 button5=3 button6=5
var p = ButtonProcessor(config: .defaults)
check("button 1 is a plain left click", p.down(0) == .pass && p.drag(0) == .pass && p.up(0) == .pass)
check("button 3 is a plain right click", p.down(1) == .pass && p.up(1) == .pass)
check("button 2 double-clicks once", p.down(2) == .run(Mapping(action: 9)) && p.drag(2) == .swallow && p.up(2) == .swallow)
check("button 4 is Forward", p.down(4) == .run(Mapping(action: 12)) && p.up(4) == .swallow)
check("button 5 is Back", p.down(3) == .run(Mapping(action: 4)) && p.up(3) == .swallow)
check("unknown buttons are left alone", p.down(7) == .pass && p.up(7) == .pass)

var c = Config.defaults
c.buttons.secondary[0] = Mapping(action: 6)          // 6+1 = Copy
c.buttons.primary[1] = Mapping(action: 1)            // 2 = Left Click
c.buttons.primary[4] = Mapping(action: 38)           // 5 = Shift
c.buttons.primary[3] = Mapping(action: 15)           // 4 = Cmd-click
p = ButtonProcessor(config: c)
check("button 6 alone does nothing", p.down(5) == .swallow && p.drag(5) == .swallow && p.secondaryHeld)
check("6+1 uses the secondary function", p.down(0) == .run(Mapping(action: 6)))
check("release order 6 then 1 stays consistent", p.up(5) == .swallow && p.up(0) == .swallow && !p.secondaryHeld)
check("button 1 is normal again", p.down(0) == .pass && p.up(0) == .pass)
check("button 2 as left click can drag", p.down(2) == .rewrite(.left, []) && p.drag(2) == .rewrite(.left, []) && p.up(2) == .rewrite(.left, []))
check("modifier held and released", p.down(3) == .holdModifier(.maskShift) && p.drag(3) == .swallow && p.up(3) == .releaseModifier(.maskShift))
check("Cmd-click", p.down(4) == .rewrite(.left, .maskCommand) && p.up(4) == .rewrite(.left, .maskCommand))
_ = p.down(2); p.config.buttons.primary[1] = Mapping(action: 0)
check("changing settings mid-press still releases the click", p.up(2) == .rewrite(.left, []))

// New in 2.1
c = .defaults
c.features = [.slowPointer, .appButtons]
c.buttons.primary[3] = Mapping(action: 101)
c.apps["com.apple.Safari"] = Config.defaults.buttons
c.apps["com.apple.Safari"]!.primary[4] = Mapping(action: 113)
p = ButtonProcessor(config: c)
check("slow pointer starts and stops", p.down(4) == .slowPointer(true) && p.drag(4) == .swallow && p.up(4) == .slowPointer(false))
p.app = "com.apple.Safari"
check("an app can have its own buttons", p.down(3) == .run(Mapping(action: 113)) && p.up(3) == .swallow)
p.app = "com.apple.finder"
check("other apps use the normal buttons", p.down(3) == .run(Mapping(action: 4)) && p.up(3) == .swallow)

p = ButtonProcessor(config: .defaults)
_ = p.down(0, time: 100); _ = p.up(0, time: 100.1)
check("a bounce is noticed but allowed by default", p.down(0, time: 100.11) == .pass && p.lastWasBounce)
_ = p.up(0, time: 100.2)
p.config.features = [.ignoreBounces]
check("a bounce is blocked when asked", p.down(0, time: 100.21) == .swallow && p.up(0, time: 100.22) == .swallow)
check("a real double click still works", p.down(0, time: 100.30) == .pass && !p.lastWasBounce && p.up(0, time: 100.35) == .pass)

// New in SideGrip 3.0. Every function is off at first.
check("every function starts off", Config.defaults.features.isEmpty && Config.defaults.heldWheel == .normal)
func with(_ f: Set<Feature>, _ m: Mapping) -> ButtonProcessor {
    var c = Config.defaults; c.features = f; c.buttons.primary[3] = m
    return ButtonProcessor(config: c)
}
for id in [101, 102, 103, 104, 105, 106] {
    p = with([], Mapping(action: id))
    check("\(Actions.byID[id]!.name) does nothing while switched off", p.down(4) == .pass && p.drag(4) == .pass && p.up(4) == .pass)
}
let both = Mapping(action: 12, hold: 110)
p = with([.tapHold], both)
check("a tap runs the tap action", p.down(4, time: 1) == .waitForHold && p.up(4, time: 1.1) == .run(both) && p.holdDue(4, pressedAt: 1) == nil)
check("a hold runs the hold action once", p.down(4, time: 2) == .waitForHold && p.holdDue(4, pressedAt: 2) == Mapping(action: 110)
      && p.holdDue(4, pressedAt: 2) == nil && p.up(4, time: 3) == .swallow)
p = with([], both)
check("no waiting when tap or hold is off", p.down(4) == .run(both) && p.up(4) == .swallow)
p = with([.dragLock], Mapping(action: 102))
check("drag lock stays on after letting go", p.down(4) == .dragLock(true) && p.up(4) == .swallow && p.dragLocked)
check("the next click releases it", p.down(0) == .dragLock(false) && p.up(0) == .swallow && !p.dragLocked && p.down(0) == .pass && p.up(0) == .pass)
p = with([.gestures], Mapping(action: 103))
check("a gesture fires once", p.down(4) == .swallow && p.drag(4, dx: -40, dy: 3) == .swallow
      && p.drag(4, dx: -40, dy: 3) == .run(Mapping(action: 34)) && p.drag(4, dx: -90) == .swallow && p.up(4) == .swallow)
_ = p.down(4)
check("gesture up is Mission Control", p.drag(4, dx: 5, dy: -70) == .run(Mapping(action: 31)) && p.up(4) == .swallow)
p = with([.holdScroll], Mapping(action: 104))
check("hold to scroll", p.down(4) == .holdScroll(true) && p.drag(4, dx: 2, dy: 9) == .scrollBy(2, 9) && p.up(4) == .holdScroll(false))
p = with([.autoPause], Mapping(action: 12)); p.config.pausedApps = ["game"]; p.app = "game"
check("paused in chosen apps", p.down(4) == .pass && p.up(4) == .pass)
p.app = "other"
check("works in other apps", p.down(4) == .run(Mapping(action: 12)) && p.up(4) == .swallow)
for total in [30.0, -90, 1, 347] {
    var left = total, sum = 0.0, steps = 0
    while SmoothScroller.step(left) != 0 && steps < 500 { let d = Double(SmoothScroller.step(left)); left -= d; sum += d; steps += 1 }
    check("smooth scroll of \(total) moves exactly that far in \(steps) steps", sum == total && steps < 60)
}
let sample = "Amar, Straße 12 👨‍👩‍👧 and a longer line of text"
var typed = ""
for e in EventTap.typing(sample, nil) where e.type == .keyDown {
    var n = 0, buffer = [UniChar](repeating: 0, count: 64)
    e.keyboardGetUnicodeString(maxStringLength: 64, actualStringLength: &n, unicodeString: &buffer)
    typed += String(utf16CodeUnits: buffer, count: n)
}
check("saved text is typed exactly", typed == sample)

func wheel(_ n: Int32) -> CGEvent { CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: n, wheel2: 0, wheel3: 0)! }
var s = wheel(3)
let before = s.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1)
EventTap.reverse(s)
check("scroll reverses", s.getIntegerValueField(.scrollWheelEventDeltaAxis1) == -3
      && s.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1) == -before)
s = wheel(3); EventTap.sideways(s)
check("scroll goes sideways", s.getIntegerValueField(.scrollWheelEventDeltaAxis1) == 0
      && s.getIntegerValueField(.scrollWheelEventDeltaAxis2) == 3
      && s.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2) == before)
check("action ids are unique and defaults exist", Set(Actions.all.map(\.id)).count == Actions.all.count
      && (Config.defaults.buttons.primary + Config.defaults.buttons.secondary).allSatisfy { Actions.byID[$0.action] != nil })

// New in SideGrip 3.1
p = ButtonProcessor(config: .defaults)
check("click lock off: a long press is a normal click", p.down(0, time: 10) == .pass && p.up(0, time: 12) == .pass)
p.config.features = [.clickLock]
check("click lock: a short press is a normal click", p.down(0, time: 20) == .pass && p.up(0, time: 20.5) == .pass)
check("click lock: a long press keeps the button held", p.down(0, time: 30) == .pass && p.up(0, time: 31.2) == .lockHeld && p.dragLocked)
check("click lock: the next click lets go", p.down(0, time: 40) == .dragLock(false) && p.up(0, time: 40.1) == .swallow && !p.dragLocked)
check("click lock: the right button is never locked", p.down(1, time: 50) == .pass && p.up(1, time: 52) == .pass)
var a = AutoClicker()
a.moved(dx: 2, dy: 0, at: 0)
check("auto click: small movements don't count", a.check(at: 5, delay: 1) == nil)
a.moved(dx: 10, dy: 0, at: 1)
check("auto click: waits until the pointer is still", a.check(at: 1.5, delay: 1) == 0.5)
check("auto click: clicks once", a.check(at: 2, delay: 1) == 0 && a.check(at: 3, delay: 1) == nil)
a.moved(dx: 10, dy: 0, at: 4); a.reset()
check("auto click: a real click cancels it", a.check(at: 6, delay: 1) == nil)
check("smart scroll", SmartScroll.factor(0.2) == 1 && abs(SmartScroll.factor(0.05) - 2) < 0.001 && SmartScroll.factor(0.001) == 4)
s = wheel(3); EventTap.scale(s, by: 2)
check("smart scroll moves further", s.getIntegerValueField(.scrollWheelEventDeltaAxis1) == 6
      && s.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1) == before * 2)
check("change pointer speed steps", [2, 5, 8, 9, 6].map(Config.nextSpeed) == [5, 8, 2, 2, 8])
p = with([], Mapping(action: 165))
check("change pointer speed runs once", p.down(4) == .run(Mapping(action: 165)) && p.up(4) == .swallow)
check("new actions exist", [146, 147, 152, 163, 164, 165].allSatisfy { Actions.byID[$0] != nil } && Actions.byID[148] == nil)
let fromX = #"{"buttons":{"primary":[{"macro":[],"action":148},{"macro":[],"action":9},{"macro":[],"action":2},{"macro":[],"action":12,"hold":148},{"macro":[],"action":4},{"macro":[],"action":25}],"secondary":[{"macro":[],"action":1},{"macro":[],"action":9},{"macro":[],"action":2},{"macro":[],"action":12}]},"features":["autoClick","somethingNew"],"autoClickDelay":2,"pointerLevel":5,"scrollLevel":5}"#
let x = Config.load(Data(fromX.utf8))
check("settings from SideGrip-X: Run is Spotlight", x?.buttons.primary[0].action == 142 && x?.buttons.primary[3].hold == 142)
check("settings from SideGrip-X: the auto click wait is kept", x?.autoClickDelay == 2 && x?.features == [.autoClick])
check("the auto click wait is checked", Config.load(Data(fromX.replacingOccurrences(of: ":2,", with: ":60,").utf8)) == nil)

// Settings
check("settings survive saving", Config.load(try JSONEncoder().encode(c)) == c)
let v20 = #"{"secondary":[{"macro":[],"action":1},{"macro":[],"action":9},{"macro":[],"action":2},{"macro":[],"action":12}],"reverseScroll":true,"primary":[{"macro":[],"action":1},{"macro":[],"action":6},{"macro":[],"action":2},{"macro":[],"action":12},{"macro":[],"action":4},{"macro":[],"action":25}],"pointerLevel":9,"scrollLevel":5}"#
let old = Config.load(Data(v20.utf8))
check("settings from 2.0 are kept", old?.pointerLevel == 9 && old?.features == [.reverseScroll] && old?.buttons.primary[1].action == 6)
let v21 = #"{"buttons":{"primary":[{"macro":[],"action":1},{"macro":[],"action":9},{"macro":[],"action":2},{"macro":[],"action":101},{"macro":[],"action":4},{"macro":[],"action":25}],"secondary":[{"macro":[],"action":1},{"macro":[],"action":9},{"macro":[],"action":2},{"macro":[],"action":12}]},"reverseScroll":false,"ignoreBounces":true,"heldWheel":"Scroll normally","pointerLevel":5,"scrollLevel":5,"apps":{}}"#
check("functions used in 2.1 stay on", Config.load(Data(v21.utf8))?.features == [.ignoreBounces, .slowPointer])
check("damaged settings are refused", Config.load(Data(v20.replacingOccurrences(of: "9,\"scroll", with: "99,\"scroll").utf8)) == nil
      && Config.load(Data("{}".utf8)) == nil)

// Real hardware: change the speed, read it back, put it back.
let mouse = MouseDevice()
if let old = mouse.currentSpeeds() {
    var t = Config.defaults; t.pointerLevel = 6; t.scrollLevel = 6
    let applied = mouse.apply(t), now = mouse.currentSpeeds()
    mouse.setSlow(true, t)
    let slow = mouse.currentSpeeds()
    mouse.restore()
    let restored = mouse.currentSpeeds()
    check("mouse speed can be set", applied && now! == (1.0, 1.0))
    check("slow pointer is a quarter speed", slow!.pointer == 0.25)
    check("mouse speed is restored to \(old)", restored! == old)
    print("      \(mouse.info!)")
} else { print("skip  no Evoluent mouse connected") }
check("macOS can identify the sending mouse", SenderCheck().available)
print(failures == 0 ? "ALL PASSED" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
