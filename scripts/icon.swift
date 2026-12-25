// Uygulama ikonunu çizer: swift scripts/icon.swift <çıktı.png>
import AppKit
let size = 1024.0
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size), bitsPerSample: 8, samplesPerPixel: 4,
                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
NSGradient(starting: NSColor(red: 0.10, green: 0.20, blue: 0.46, alpha: 1), ending: NSColor(red: 0.16, green: 0.40, blue: 0.78, alpha: 1))!.draw(in: tile, angle: 90)
// Seçilmiş kelime izlenimi: sarı vurgu üzerinde harfler
NSColor(red: 1.0, green: 0.80, blue: 0.30, alpha: 1).setFill()
NSBezierPath(roundedRect: NSRect(x: 212, y: 330, width: 600, height: 360), xRadius: 44, yRadius: 44).fill()
let base = NSFont.systemFont(ofSize: 370, weight: .bold)
let font = NSFont(descriptor: base.fontDescriptor.withDesign(.serif)!, size: 370)!
let text = NSAttributedString(string: "Aa", attributes: [.font: font, .foregroundColor: NSColor(red: 0.08, green: 0.15, blue: 0.36, alpha: 1)])
let line = CTLineCreateWithAttributedString(text)
let context = NSGraphicsContext.current!.cgContext
let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
context.textPosition = CGPoint(x: 512 - bounds.midX, y: 510 - bounds.midY)
CTLineDraw(line, context)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
