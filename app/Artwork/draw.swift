// Draws the app icon and the numbered mouse picture.
// Run from the app folder: swiftc Artwork/draw.swift -o /tmp/draw && /tmp/draw Resources
import AppKit

func rgb(_ h: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: 1)
}
func P(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: x, y: y) }
func line(_ points: [NSPoint], _ color: NSColor, _ width: CGFloat) {
    let p = NSBezierPath()
    p.move(to: points[0])
    points.dropFirst().forEach { p.line(to: $0) }
    stroke(p, color, width)
}
func stroke(_ p: NSBezierPath, _ color: NSColor, _ width: CGFloat) {
    color.setStroke()
    p.lineWidth = width
    p.lineCapStyle = .round
    p.stroke()
}

/// The upright mouse, seen from behind.
func mouse(body: NSColor, lines: NSColor, wheel: NSColor) {
    let b = NSBezierPath()
    b.move(to: P(300, 290))
    b.curve(to: P(545, 775), controlPoint1: P(285, 520), controlPoint2: P(400, 775))
    b.curve(to: P(690, 440), controlPoint1: P(680, 775), controlPoint2: P(700, 600))
    b.curve(to: P(760, 290), controlPoint1: P(690, 370), controlPoint2: P(760, 350))
    b.curve(to: P(300, 290), controlPoint1: P(640, 235), controlPoint2: P(420, 235))
    b.close()
    body.setFill()
    b.fill()
    NSGraphicsContext.saveGraphicsState()
    b.addClip()
    let s = NSBezierPath()
    s.move(to: P(548, 790))
    s.curve(to: P(560, 240), controlPoint1: P(470, 620), controlPoint2: P(490, 400))
    stroke(s, lines, 26)
    for y in [CGFloat(600), 490] { line([P(505, y), P(760, y - 18)], lines, 20) }
    NSGraphicsContext.restoreGraphicsState()
    let w = NSBezierPath(roundedRect: NSRect(x: 648, y: 606, width: 54, height: 104), xRadius: 27, yRadius: 27)
    wheel.setFill()
    w.fill()
    stroke(w, lines, 16)
}

func icon() {
    NSGradient(starting: rgb(0x0B3B3C), ending: rgb(0x1C8C7E))!
        .draw(in: NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185), angle: 90)
    mouse(body: rgb(0xF6F3EA), lines: rgb(0x17796E), wheel: rgb(0xF2B544))
}

func diagram() {
    mouse(body: rgb(0x2E3338), lines: rgb(0x8A939B), wheel: rgb(0xF2B544))
    // thumb buttons
    for (a, b) in [(P(392, 640), P(340, 545)), (P(328, 500), P(309, 400))] { line([a, b], rgb(0x8A939B), 30) }
    let labels: [(String, NSPoint, NSPoint)] = [
        ("1", P(600, 700), P(830, 770)), ("4", P(690, 655), P(830, 655)), ("2", P(630, 540), P(830, 540)),
        ("3", P(630, 420), P(830, 425)), ("5", P(366, 592), P(215, 640)), ("6", P(318, 450), P(215, 470)),
    ]
    for (text, from, to) in labels {
        line([from, to], rgb(0xC9431F), 7)
        let s = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 72, weight: .semibold), .foregroundColor: NSColor.black])
        let size = s.size()
        s.draw(at: P(to.x > 500 ? to.x + 18 : to.x - 18 - size.width, to.y - size.height / 2))
    }
}

/// `area` is the part of the 1024-unit drawing to show.
func png(_ area: NSRect, pixelsWide: Int, points: CGFloat, to path: String, _ draw: () -> Void) {
    let scale = CGFloat(pixelsWide) / area.width, high = Int((area.height * scale).rounded())
    let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixelsWide, pixelsHigh: high, bitsPerSample: 8, samplesPerPixel: 4,
                             hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r)
    let t = NSAffineTransform()
    t.scale(by: scale)
    t.translateX(by: -area.minX, yBy: -area.minY)
    t.concat()
    draw()
    r.size = NSSize(width: points, height: points * area.height / area.width)
    try! r.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

let out = CommandLine.arguments[1]
png(NSRect(x: 130, y: 220, width: 800, height: 620), pixelsWide: 440, points: 220, to: "\(out)/mouse.png", diagram)

let set = NSTemporaryDirectory() + "SideGrip.iconset"
try? FileManager.default.createDirectory(atPath: set, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        png(NSRect(x: 0, y: 0, width: 1024, height: 1024), pixelsWide: size * scale, points: CGFloat(size * scale),
            to: "\(set)/icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png", icon)
    }
}
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", set, "-o", "\(out)/AppIcon.icns"]
try! p.run()
p.waitUntilExit()
