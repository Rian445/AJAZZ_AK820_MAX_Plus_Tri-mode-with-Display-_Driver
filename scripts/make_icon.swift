// Draws the AK820 Control app icon and writes Resources/AppIcon.icns.
// Usage: swift scripts/make_icon.swift   (run from the AK820Control folder)
import AppKit

let size: CGFloat = 1024

func gradient(_ colors: [NSColor], _ locs: [CGFloat]? = nil) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors.map(\.cgColor) as CFArray, locations: locs)!
}

func drawIcon(in ctx: CGContext) {
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: NSColor.black.withAlphaComponent(0.45).cgColor)
    ctx.addPath(tilePath); ctx.setFillColor(NSColor.black.cgColor); ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(tilePath); ctx.clip()
    ctx.drawLinearGradient(gradient([NSColor(red: 0.20, green: 0.21, blue: 0.25, alpha: 1),
                                     NSColor(red: 0.07, green: 0.075, blue: 0.10, alpha: 1)]),
                           start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])

    // RGB underglow.
    let glowColors: [NSColor] = [.systemRed, .systemOrange, .systemYellow, .systemGreen, .systemTeal, .systemBlue, .systemPurple]
    let board = CGRect(x: 180, y: 330, width: 664, height: 330)
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: 70, color: NSColor.systemPurple.withAlphaComponent(0.9).cgColor)
    let glowPath = CGPath(roundedRect: board.insetBy(dx: -6, dy: -6), cornerWidth: 54, cornerHeight: 54, transform: nil)
    ctx.addPath(glowPath); ctx.clip()
    ctx.drawLinearGradient(gradient(glowColors), start: CGPoint(x: board.minX, y: 0), end: CGPoint(x: board.maxX, y: 0), options: [])
    ctx.restoreGState()

    // Keyboard case.
    let casePath = CGPath(roundedRect: board, cornerWidth: 48, cornerHeight: 48, transform: nil)
    ctx.saveGState()
    ctx.addPath(casePath); ctx.clip()
    ctx.drawLinearGradient(gradient([NSColor(white: 0.30, alpha: 1), NSColor(white: 0.16, alpha: 1)]),
                           start: CGPoint(x: 512, y: board.maxY), end: CGPoint(x: 512, y: board.minY), options: [])
    ctx.restoreGState()

    // Keycaps: 5 rows on a 15-unit grid (right column reserved), plus the little screen.
    let pad: CGFloat = 28
    let unit = (board.width - pad * 2) / 16.2
    let rowH = (board.height - pad * 2) / 5
    let rows: [[CGFloat]] = [
        [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 2],
        [1.5, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1.5],
        [1.75, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 2.25],
        [2.25, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1.75, 1],
        [1.25, 1.25, 1.25, 6.25, 1, 1, 1, 1, 1],
    ]
    for (r, widths) in rows.enumerated() {
        var x = board.minX + pad
        let y = board.maxY - pad - CGFloat(r + 1) * rowH
        for (i, w) in widths.enumerated() {
            let cap = CGRect(x: x + 4, y: y + 5, width: unit * w - 8, height: rowH - 10)
            let p = CGPath(roundedRect: cap, cornerWidth: 9, cornerHeight: 9, transform: nil)
            ctx.addPath(p)
            let accent = (r == 4 && i == 3)
            ctx.setFillColor((accent ? NSColor(red: 0.95, green: 0.55, blue: 0.15, alpha: 1) : NSColor(white: 0.88, alpha: 1)).cgColor)
            ctx.fillPath()
            x += unit * w
        }
        // Right-hand nav column.
        if r > 0 {
            let cap = CGRect(x: board.maxX - pad - unit + 4, y: y + 5, width: unit - 8, height: rowH - 10)
            ctx.addPath(CGPath(roundedRect: cap, cornerWidth: 9, cornerHeight: 9, transform: nil))
            ctx.setFillColor(NSColor(white: 0.62, alpha: 1).cgColor)
            ctx.fillPath()
        }
    }
    // The TFT screen in the top-right corner.
    let screen = CGRect(x: board.maxX - pad - unit + 4, y: board.maxY - pad - rowH + 5, width: unit - 8, height: rowH - 10)
    ctx.saveGState()
    ctx.addPath(CGPath(roundedRect: screen, cornerWidth: 6, cornerHeight: 6, transform: nil)); ctx.clip()
    ctx.drawLinearGradient(gradient([NSColor.systemTeal, NSColor.systemBlue, NSColor.systemPurple]),
                           start: CGPoint(x: screen.minX, y: screen.maxY), end: CGPoint(x: screen.maxX, y: screen.minY), options: [])
    ctx.restoreGState()

    ctx.restoreGState()
}

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
drawIcon(in: NSGraphicsContext.current!.cgContext)
NSGraphicsContext.restoreGraphicsState()

let fm = FileManager.default
let iconset = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("AK820Icon.iconset")
try? fm.removeItem(at: iconset)
try fm.createDirectory(at: iconset, withIntermediateDirectories: true)
let master = iconset.appendingPathComponent("master.png")
try rep.representation(using: .png, properties: [:])!.write(to: master)

func run(_ args: [String]) {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    p.arguments = args
    p.standardOutput = FileHandle.nullDevice
    try! p.run(); p.waitUntilExit()
}
for s in [16, 32, 128, 256, 512] {
    run(["sips", "-z", "\(s)", "\(s)", master.path, "--out", iconset.appendingPathComponent("icon_\(s)x\(s).png").path])
    run(["sips", "-z", "\(s * 2)", "\(s * 2)", master.path, "--out", iconset.appendingPathComponent("icon_\(s)x\(s)@2x.png").path])
}
try fm.removeItem(at: master)
try fm.createDirectory(atPath: "Resources", withIntermediateDirectories: true)
run(["iconutil", "-c", "icns", iconset.path, "-o", "Resources/AppIcon.icns"])
print("Wrote Resources/AppIcon.icns")
