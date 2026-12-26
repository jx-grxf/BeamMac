// Draws Assets/DMG/background.png and @2x: brushed metal with a shift gate from
// the app to Applications. Usage: swift script/dmg_background.swift Assets/DMG
// The places match script/dmg_layout.swift. It stays light, because Finder
// writes the names below the icons in black on a picture, in dark mode as well.
import AppKit

let size = NSSize(width: 640, height: 400)
let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)

func draw() {
  let bounds = NSRect(origin: .zero, size: size)
  NSGradient(colors: [NSColor(white: 0.985, alpha: 1), NSColor(white: 0.90, alpha: 1)])!.draw(in: bounds, angle: -90)
  var random = SystemRandomNumberGenerator()
  for y in stride(from: 0.0, to: size.height, by: 0.5) {
    NSColor(white: Bool.random(using: &random) ? 1 : 0.6, alpha: .random(in: 0.0...0.05)).setFill()
    NSRect(x: 0, y: y, width: size.width, height: 0.5).fill(using: .sourceOver)
  }

  // The slot, cut into the metal: dark inside, light on its lower edge.
  let middle: CGFloat = size.height - 200
  let slot = NSRect(x: 252, y: middle - 11, width: 136, height: 22)
  let path = NSBezierPath(roundedRect: slot, xRadius: 11, yRadius: 11)
  NSGraphicsContext.saveGraphicsState()
  let edge = NSShadow()
  edge.shadowColor = .white
  edge.shadowOffset = NSSize(width: 0, height: -1.5)
  edge.set()
  NSColor(white: 0.17, alpha: 1).setFill()
  path.fill()
  NSGraphicsContext.restoreGraphicsState()
  NSGradient(colors: [NSColor(white: 0.08, alpha: 1), NSColor(white: 0.24, alpha: 1)])!.draw(in: path, angle: -90)

  let arrows = NSColor(white: 1, alpha: 1)
  for index in 0..<3 {
    let x = slot.minX + 58 + CGFloat(index) * 22
    let chevron = NSBezierPath()
    chevron.move(to: NSPoint(x: x, y: middle + 5))
    chevron.line(to: NSPoint(x: x + 5, y: middle))
    chevron.line(to: NSPoint(x: x, y: middle - 5))
    chevron.lineWidth = 2
    chevron.lineCapStyle = .round
    chevron.lineJoinStyle = .round
    arrows.withAlphaComponent(0.35 + 0.25 * CGFloat(index)).setStroke()
    chevron.stroke()
  }

  let knob = NSRect(x: slot.minX - 8, y: middle - 20, width: 40, height: 40)
  NSGraphicsContext.saveGraphicsState()
  let shadow = NSShadow()
  shadow.shadowColor = NSColor.black.withAlphaComponent(0.4)
  shadow.shadowOffset = NSSize(width: 0, height: -3)
  shadow.shadowBlurRadius = 6
  shadow.set()
  NSColor(red: 0.86, green: 0.20, blue: 0.18, alpha: 1).setFill()
  NSBezierPath(ovalIn: knob).fill()
  NSGraphicsContext.restoreGraphicsState()
  NSGradient(colorsAndLocations: (NSColor(red: 1, green: 0.55, blue: 0.5, alpha: 1), 0), (NSColor(red: 0.89, green: 0.22, blue: 0.2, alpha: 1), 0.45), (NSColor(red: 0.62, green: 0.1, blue: 0.1, alpha: 1), 1))!
    .draw(in: NSBezierPath(ovalIn: knob), relativeCenterPosition: NSPoint(x: -0.35, y: 0.4))

  func text(_ string: String, _ y: CGFloat, _ font: NSFont, _ white: CGFloat) {
    let line = NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: NSColor(white: white, alpha: 1)])
    line.draw(at: NSPoint(x: (size.width - line.size().width) / 2, y: y))
  }
  text("Drag BeamMac into Applications", 340, .systemFont(ofSize: 17, weight: .semibold), 0.13)
  text("BeamMac in „Programme“ ziehen", 316, .systemFont(ofSize: 13), 0.36)
}

for scale in [1, 2] {
  let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: Int(size.width) * scale, pixelsHigh: Int(size.height) * scale, bitsPerSample: 8,
    samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  bitmap.size = size
  NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
  draw()
  try bitmap.representation(using: .png, properties: [:])!
    .write(to: directory.appending(path: scale == 1 ? "background.png" : "background@2x.png"))
}
