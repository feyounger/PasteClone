import AppKit

let pixels = 1024
guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: pixels,
    pixelsHigh: pixels,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
), let graphics = NSGraphicsContext(bitmapImageRep: rep) else {
    fputs("failed to create bitmap\n", stderr)
    exit(1)
}

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = graphics

let canvas = NSRect(x: 0, y: 0, width: pixels, height: pixels)
NSColor.clear.setFill()
NSBezierPath(rect: canvas).fill()

let iconRect = NSRect(x: 90, y: 90, width: 844, height: 844)
let iconPath = NSBezierPath(roundedRect: iconRect, xRadius: 190, yRadius: 190)

let gradient = NSGradient(
    starting: NSColor(calibratedRed: 1.00, green: 0.49, blue: 0.25, alpha: 1),
    ending: NSColor(calibratedRed: 0.88, green: 0.20, blue: 0.08, alpha: 1)
)
gradient?.draw(in: iconPath, angle: -90)

NSColor.white.withAlphaComponent(0.16).setStroke()
iconPath.lineWidth = 8
iconPath.stroke()

let symbolConfig = NSImage.SymbolConfiguration(pointSize: 500, weight: .semibold)
    .applying(NSImage.SymbolConfiguration(paletteColors: [NSColor.white]))
if let symbol = NSImage(systemSymbolName: "doc.on.clipboard.fill", accessibilityDescription: nil)?
    .withSymbolConfiguration(symbolConfig) {
    let target = NSRect(x: 252, y: 252, width: 520, height: 520)
    symbol.draw(in: target, from: .zero, operation: .sourceOver, fraction: 1.0, respectFlipped: false, hints: nil)
} else {
    fputs("warning: symbol not found\n", stderr)
}

graphics.flushGraphics()
NSGraphicsContext.restoreGraphicsState()

guard let png = rep.representation(using: .png, properties: [:]) else {
    fputs("failed to encode png\n", stderr)
    exit(1)
}
let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon_1024.png")
try png.write(to: out, options: .atomic)
print("wrote \(out.path)")
