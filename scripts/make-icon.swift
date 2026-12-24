// Renders a 1024x1024 app icon PNG: swift scripts/make-icon.swift out.png
// A pinned note with its line struck through, on black.
import AppKit

let size = 1024
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
func color(_ hex: Int) -> NSColor {
    NSColor(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
}
NSGraphicsContext.saveGraphicsState()
let context = NSGraphicsContext(bitmapImageRep: rep)!
NSGraphicsContext.current = context
color(0x000000).setFill()
NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186).fill()

// The note, tilted 4 degrees.
context.cgContext.translateBy(x: 512, y: 500)
context.cgContext.rotate(by: 4 * .pi / 180)
color(0xFBF2A7).setFill()
NSBezierPath(roundedRect: NSRect(x: -250, y: -250, width: 500, height: 500), xRadius: 22, yRadius: 22).fill()

func stroke(_ hex: Int, _ width: CGFloat, _ from: NSPoint, _ to: NSPoint, _ a: NSPoint, _ b: NSPoint) {
    let path = NSBezierPath()
    path.lineWidth = width
    path.lineCapStyle = .round
    path.move(to: from)
    path.curve(to: to, controlPoint1: a, controlPoint2: b)
    color(hex).setStroke()
    path.stroke()
}
stroke(0x1B1B1B, 26, NSPoint(x: -150, y: 50), NSPoint(x: 150, y: 56), NSPoint(x: -60, y: 84), NSPoint(x: 50, y: 24))
stroke(0x1B1B1B, 26, NSPoint(x: -150, y: -80), NSPoint(x: 60, y: -74), NSPoint(x: -90, y: -52), NSPoint(x: 0, y: -104))
stroke(0xD9261C, 30, NSPoint(x: -205, y: 8), NSPoint(x: 210, y: 112), NSPoint(x: -70, y: 62), NSPoint(x: 70, y: 44))
color(0xD9261C).setFill()
NSBezierPath(ovalIn: NSRect(x: -40, y: 205, width: 80, height: 80)).fill()
NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
