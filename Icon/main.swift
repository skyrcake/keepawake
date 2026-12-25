import AppKit

// Draws the app icon at every size into the .iconset folder given as argument.
func appIcon(_ pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let context = NSGraphicsContext.current!.cgContext
    context.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)

    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
    let night = NSGradient(starting: NSColor(red: 0.07, green: 0.06, blue: 0.20, alpha: 1),
                           ending: NSColor(red: 0.27, green: 0.18, blue: 0.56, alpha: 1))!
    night.draw(in: tile, angle: 90)

    context.translateBy(x: 512, y: 512)
    context.scaleBy(x: 33, y: 33)
    context.translateBy(x: -11, y: -9)
    NSColor(red: 0.97, green: 0.95, blue: 1, alpha: 1).set()
    CanIcon.wings.fill()
    CanIcon.drawLid()
    NSColor(red: 1, green: 0.45, blue: 0.10, alpha: 1).set()
    CanIcon.can().fill()
    NSColor.white.set()
    CanIcon.bolt.fill()
    return rep.representation(using: .png, properties: [:])!
}

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
for size in [16, 32, 128, 256, 512] {
    try appIcon(size).write(to: folder.appendingPathComponent("icon_\(size)x\(size).png"))
    try appIcon(size * 2).write(to: folder.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
