import AppKit

let image = NSImage(size: NSSize(width: 1024, height: 1024))
image.lockFocus()
func c(_ hex: Int) -> NSColor {
  NSColor(
    srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255,
    blue: CGFloat(hex & 255) / 255, alpha: 1)
}
let tile = NSBezierPath(
  roundedRect: NSRect(x: 95, y: 95, width: 834, height: 834), xRadius: 188, yRadius: 188)
let sh = NSShadow()
sh.shadowOffset = NSSize(width: 0, height: -12)
sh.shadowBlurRadius = 20
sh.shadowColor = c(0x1d1739).withAlphaComponent(0.4)
sh.set()
c(0x251940).setFill()
tile.fill()
tile.addClip()
NSGradient(colors: [c(0xff9279), c(0x9851bc), c(0x242052)])!.draw(in: tile, angle: 75)
c(0xffefd6).setFill()
NSBezierPath(ovalIn: NSRect(x: 264, y: 263, width: 496, height: 496)).fill()
for (i, color) in [0xe9758b, 0x833f95, 0x282047].enumerated() {
  let y = CGFloat(480 - i * 104)
  let p = NSBezierPath()
  p.move(to: .init(x: 80, y: y))
  p.curve(
    to: .init(x: 950, y: y + 110), controlPoint1: .init(x: 480, y: y - 350),
    controlPoint2: .init(x: 620, y: y + 295))
  p.line(to: .init(x: 950, y: 60))
  p.line(to: .init(x: 80, y: 60))
  p.close()
  c(color).setFill()
  p.fill()
}
let p = NSBezierPath()
p.move(to: .init(x: 461, y: 632))
p.line(to: .init(x: 461, y: 429))
p.line(to: .init(x: 627, y: 531))
p.close()
p.lineJoinStyle = .round
p.lineWidth = 29
NSColor.white.set()
p.fill()
p.stroke()
image.unlockFocus()
try NSBitmapImageRep(data: image.tiffRepresentation!)!.representation(using: .png, properties: [:])!
  .write(to: URL(fileURLWithPath: "build/icon.png"))
