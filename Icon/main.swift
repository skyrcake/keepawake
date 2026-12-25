import AppKit
import SwiftUI

// Draws the app icon into the .iconset folder given as argument.
// Three flat colors, on a grid of 32 units inside the tile.
let night = CGColor(srgbRed: 0x0B / 255, green: 0x0B / 255, blue: 0x0C / 255, alpha: 1)
let paper = CGColor(srgbRed: 0xF3 / 255, green: 0xF2 / 255, blue: 0xEC / 255, alpha: 1)
let accent = CGColor(srgbRed: 0xF0 / 255, green: 0x1E / 255, blue: 0xF0 / 255, alpha: 1)

let tile = RoundedRectangle(cornerRadius: 190, style: .continuous)
    .path(in: CGRect(x: 100, y: 100, width: 824, height: 824)).cgPath

typealias Corner = (x: CGFloat, y: CGFloat)
let body: [Corner] = [(12.7, 4.8), (19.3, 4.8), (20.4, 6.3), (20.4, 20), (19.3, 22.8), (12.7, 22.8), (11.6, 20), (11.6, 6.3)]
let lid: [Corner] = [(12.4, 23.5), (19.6, 23.5), (19.6, 24.7), (12.4, 24.7)]
let tab: [Corner] = [(15.6, 25.3), (16.5, 25.3), (18.8, 26.3), (18.8, 27.3), (15.6, 26)]
let bolt: [Corner] = [(17.6, 18.9), (13.1, 12.6), (15.7, 12.6), (14.4, 7.9), (18.9, 14.2), (16.3, 14.2)]

func appIcon(_ pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
    context.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    context.addPath(tile)
    context.setFillColor(night)
    context.fillPath()

    context.translateBy(x: 100, y: 100)
    context.scaleBy(x: 824 / 32, y: 824 / 32)
    for (shape, color) in [(body, paper), (lid, paper), (tab, paper), (bolt, accent)] {
        context.addLines(between: shape.map { CGPoint(x: $0.x, y: $0.y) })
        context.setFillColor(color)
        context.fillPath()
    }
    // The same wings as in the menu bar, sized for this can.
    context.translateBy(x: 16 - 11 * 1.15, y: 4.7)
    context.scaleBy(x: 1.15, y: 1.15)
    context.addPath(CanIcon.wings.cgPath)
    context.setFillColor(paper)
    context.fillPath()
    return rep.representation(using: .png, properties: [:])!
}

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
// No 16 or 32: macOS draws a gray frame around them. It scales the 128 image down instead.
for size in [128, 256, 512] {
    try appIcon(size).write(to: folder.appendingPathComponent("icon_\(size)x\(size).png"))
    try appIcon(size * 2).write(to: folder.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
