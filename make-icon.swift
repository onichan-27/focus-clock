// Draws AppIcon.icns: a black rounded square with seven-segment "12:00".  Usage: swift make-icon.swift <output.icns>
import AppKit
let out = URL(fileURLWithPath: CommandLine.arguments[1])
let set = FileManager.default.temporaryDirectory.appendingPathComponent("FocusClock-\(getpid()).iconset")
try! FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
let segs: [Character: String] = ["0": "abcdef", "1": "bc", "2": "abged"]
func draw(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let t = NSAffineTransform(); t.scale(by: CGFloat(px) / 1024); t.concat()
    let body = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    NSGradient(starting: NSColor(white: 0.20, alpha: 1), ending: NSColor(white: 0.05, alpha: 1))!.draw(in: body, angle: -90)
    let screen = NSBezierPath(roundedRect: NSRect(x: 160, y: 330, width: 704, height: 364), xRadius: 120, yRadius: 120)
    NSColor(white: 0.01, alpha: 1).setFill(); screen.fill()
    let on = NSColor(red: 0.953, green: 0.941, blue: 0.910, alpha: 1)
    let glow = NSShadow(); glow.shadowColor = on.withAlphaComponent(0.55); glow.shadowBlurRadius = 22 * CGFloat(px) / 1024; glow.set()
    on.setFill()
    let w: CGFloat = 96, h: CGFloat = 220, k: CGFloat = 15, g: CGFloat = 4, y0: CGFloat = 402
    func hex(_ a: NSPoint, _ b: NSPoint) {   // one segment, pointed at both ends
        let p = NSBezierPath(), horiz = a.y == b.y
        let pts = horiz ? [(a.x+g, a.y), (a.x+g+k, a.y+k), (b.x-g-k, a.y+k), (b.x-g, a.y), (b.x-g-k, a.y-k), (a.x+g+k, a.y-k)]
                        : [(a.x, a.y+g), (a.x+k, a.y+g+k), (a.x+k, b.y-g-k), (a.x, b.y-g), (a.x-k, b.y-g-k), (a.x-k, a.y+g+k)]
        p.move(to: NSPoint(x: pts[0].0, y: pts[0].1)); pts.dropFirst().forEach { p.line(to: NSPoint(x: $0.0, y: $0.1)) }
        p.close(); p.fill()
    }
    for (c, x) in zip("1200", [177, 318, 514, 655] as [CGFloat]) {
        let l = x, r = x + w, m = y0 + h / 2, top = y0 + h
        let pos: [Character: (NSPoint, NSPoint)] = [
            "a": (NSPoint(x: l, y: top), NSPoint(x: r, y: top)), "g": (NSPoint(x: l, y: m), NSPoint(x: r, y: m)), "d": (NSPoint(x: l, y: y0), NSPoint(x: r, y: y0)),
            "b": (NSPoint(x: r, y: m), NSPoint(x: r, y: top)), "c": (NSPoint(x: r, y: y0), NSPoint(x: r, y: m)),
            "e": (NSPoint(x: l, y: y0), NSPoint(x: l, y: m)), "f": (NSPoint(x: l, y: m), NSPoint(x: l, y: top))]
        for s in segs[c]! { hex(pos[s]!.0, pos[s]!.1) }
    }
    for y in [y0 + 62, y0 + 158] as [CGFloat] { NSBezierPath(ovalIn: NSRect(x: 464 - 17, y: y - 17, width: 34, height: 34)).fill() }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}
for s in [16, 32, 128, 256, 512] {
    try! draw(s).write(to: set.appendingPathComponent("icon_\(s)x\(s).png"))
    try! draw(s * 2).write(to: set.appendingPathComponent("icon_\(s)x\(s)@2x.png"))
}
let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil"); p.arguments = ["-c", "icns", set.path, "-o", out.path]
try! p.run(); p.waitUntilExit(); try? FileManager.default.removeItem(at: set); exit(p.terminationStatus)
