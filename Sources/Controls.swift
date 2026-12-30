import AVFoundation
import AppKit
import IOKit.ps
import ServiceManagement
import SwiftUI

struct Preview: NSViewRepresentable {
  let player: AVPlayer
  func makeNSView(context: Context) -> NSView {
    let view = NSView()
    let layer = AVPlayerLayer(player: player)
    layer.videoGravity = .resizeAspectFill
    view.layer = layer
    view.wantsLayer = true
    return view
  }
  func updateNSView(_ view: NSView, context: Context) {
    if let layer = view.layer as? AVPlayerLayer, layer.player !== player { layer.player = player }
  }
  static func dismantleNSView(_ view: NSView, coordinator: ()) {
    (view.layer as? AVPlayerLayer)?.player = nil
  }
}
final class Thumb: ObservableObject {
  static let cache = NSCache<NSString, NSImage>()
  @Published var image: NSImage?
  @Published var failed = false
  @MainActor func read(_ path: String) async {
    guard !Task.isCancelled else { return }
    let key = path as NSString
    if let cached = Self.cache.object(forKey: key) {
      image = cached
      return
    }
    let gen = AVAssetImageGenerator(asset: AVURLAsset(url: URL(fileURLWithPath: path)))
    gen.appliesPreferredTrackTransform = true
    gen.maximumSize = CGSize(width: 540, height: 340)
    for t in [1.0, 0.0] {
      guard !Task.isCancelled else { return }
      if let (cg, _) = try? await gen.image(at: CMTime(seconds: t, preferredTimescale: 600)),
        !Task.isCancelled
      {
        let img = NSImage(cgImage: cg, size: .zero)
        image = img
        Self.cache.countLimit = 60
        Self.cache.setObject(img, forKey: key)
        return
      }
    }
    if !Task.isCancelled { failed = true }
  }
}
struct Cover: View {
  @Environment(\.accessibilityReduceMotion) var reduce
  let file: String
  @StateObject private var model = Thumb()
  var body: some View {
    GeometryReader { g in
      ZStack {
        Color.primary.opacity(0.08)
        if let img = model.image {
          Image(nsImage: img).resizable().scaledToFill().frame(
            width: g.size.width, height: g.size.height
          ).clipped()
        } else if model.failed {
          Label("无法预览", systemImage: "exclamationmark.triangle")
        } else {
          ProgressView().controlSize(.small)
        }
      }.frame(width: g.size.width, height: g.size.height).animation(
        reduce ? nil : .easeOut(duration: 0.16), value: model.image != nil)
    }.aspectRatio(16 / 9, contentMode: .fit).task(id: file) { await model.read(file) }
  }
}
struct FluidSwitch: ToggleStyle {
  @GestureState var drag: CGFloat? = nil
  @Environment(\.accessibilityReduceMotion) var reduce
  func makeBody(configuration c: Configuration) -> some View {
    let on = c.isOn
    let offset = max(-2, min(24, (on ? 22 : 0) + (drag ?? 0)))
    let active = drag != nil && !reduce
    return ZStack(alignment: .leading) {
      Capsule().fill(Color.primary.opacity(0.23))
      Capsule().fill(Color.blue).opacity(min(1, max(0, offset / 22)))
      Color.white.opacity(0.86).clipShape(Capsule()).frame(
        width: active ? 36 : 27, height: active ? 28 : 22
      )
      .glassEffect(.regular.tint(.white.opacity(0.82)).interactive(), in: .capsule)
      .shadow(color: .black.opacity(0.14), radius: 2, y: 1)
      .offset(x: offset + (active ? -2.5 : 2))
    }.frame(width: 53, height: 26).contentShape(Rectangle())
      .animation(reduce ? nil : .interpolatingSpring(stiffness: 500, damping: 36), value: offset)
      .animation(reduce ? nil : .spring(response: 0.32, dampingFraction: 0.62), value: active)
      .gesture(
        DragGesture(minimumDistance: 0).updating($drag) { e, s, _ in s = e.translation.width }
          .onEnded { e in
            let dx = e.translation.width
            let next =
              abs(dx) < 3
              ? !on : (on ? 22 : 0) + dx + min(5, max(-5, e.velocity.width * 0.012)) > 11
            if next != on { c.isOn = next }
          }
      )
      .accessibilityRepresentation {
        Toggle(isOn: Binding(get: { c.isOn }, set: { c.isOn = $0 })) { c.label }.toggleStyle(
          .switch)
      }
  }
}
struct Touch: ButtonStyle {
  @Environment(\.accessibilityReduceMotion) var reduce
  func makeBody(configuration c: Configuration) -> some View {
    c.label.contentShape(Rectangle()).opacity(c.isPressed ? 0.85 : 1)
      .scaleEffect(x: c.isPressed && !reduce ? 1.012 : 1, y: c.isPressed && !reduce ? 0.965 : 1)
      .animation(
        reduce
          ? nil
          : .interpolatingSpring(
            stiffness: c.isPressed ? 600 : 390, damping: c.isPressed ? 39 : 26), value: c.isPressed)
  }
}
struct Spring {
  var value: CGFloat = 0, velocity: CGFloat = 0
  mutating func step(_ target: CGFloat, _ k: CGFloat, _ c: CGFloat, _ h: CGFloat) {
    velocity += (k * (target - value) - c * velocity) * h
    value += velocity * h
  }
}
class PassthroughGlass: NSGlassEffectView {
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
class Lens: NSView {
  let lens = PassthroughGlass()
  let labels = NSTextField(labelWithString: "")
  override init(frame: NSRect) {
    super.init(frame: frame)
    updateTheme()

    labels.alignment = .center
    labels.font = .systemFont(ofSize: 13, weight: .semibold)
    let container = NSView()
    container.addSubview(labels)
    lens.contentView = container
    addSubview(lens)
  }
  required init?(coder: NSCoder) { fatalError() }
  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateTheme()
    needsDisplay = true
  }
  private func updateTheme() {
    let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    // Light glass is pale even when tinted; dark lettering gives the
    // selected speed a readable contrast in Aqua. Use white on dark glass.
    lens.tintColor =
      dark
      ? NSColor(srgbRed: 0.05, green: 0.26, blue: 0.58, alpha: 0.68)
      : NSColor(srgbRed: 0.62, green: 0.79, blue: 1, alpha: 0.74)
    labels.textColor = dark ? .white : NSColor(srgbRed: 0.04, green: 0.15, blue: 0.31, alpha: 1)
  }
  func positionGlass() {
    let mid = bounds.midY
    if unit <= 0 { return }
    let stretch = min(1.45, max(0.78, 1 + strain.value))
    let z = lift.value
    let w = (unit - 6 + 23 * z) * stretch
    let h = min(54, (32 + 17 * z) / pow(stretch, 1.07))
    let width = min(bounds.width, w)
    let origin = min(bounds.width - width, max(0, x.value - width / 2))
    let rect = NSRect(x: origin, y: mid - h / 2, width: width, height: h)

    CATransaction.begin()
    CATransaction.setDisableActions(true)
    defer { CATransaction.commit() }
    lens.frame = rect
    lens.cornerRadius = h / 2
    let i = max(0, min(6, Int(x.value / unit)))
    if labels.stringValue != captions[i] { labels.stringValue = captions[i] }
    labels.frame = NSRect(x: 0, y: (h - 18) / 2, width: width, height: 18)
  }

  let rates: [Float] = [0.25, 0.5, 0.75, 1, 1.25, 1.5, 2]
  lazy var captions = rates.map { String(format: "%g×", $0) }
  var selected = 3, moving = false, reduced = false, grab: CGFloat = 0, goal: CGFloat = 0
  var x = Spring(), lift = Spring(), strain = Spring(), last = 0.0
  var stamp = 0.0, raisedUntil = 0.0
  var clock: CADisplayLink?, changed: ((Float) -> Void)?
  var unit: CGFloat { bounds.width / 7 }
  func center(_ n: Int) -> CGFloat { (CGFloat(n) + 0.5) * unit }
  override var acceptsFirstResponder: Bool { true }
  override func setFrameSize(_ size: NSSize) {
    let resized = size.width != bounds.width
    super.setFrameSize(size)
    if resized && !moving {
      goal = center(selected)
      rest()
    }
  }
  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    if window == nil {
      moving = false
      goal = center(selected)
      rest()
    } else {
      updateTheme()
      needsDisplay = true
    }
  }
  func rest() {
    clock?.invalidate()
    clock = nil
    x = Spring(value: goal)
    lift = Spring()
    strain = Spring()
    positionGlass()
    needsDisplay = true
  }
  func wake() {
    if reduced {
      rest()
      return
    }
    if clock != nil { return }
    last = CACurrentMediaTime()
    let link = displayLink(target: self, selector: #selector(frameStep(_:)))
    clock = link
    link.add(to: .main, forMode: .common)
  }
  @objc private func frameStep(_ link: CADisplayLink) {
    guard link === clock, window?.isVisible == true else {
      if link === clock {
        moving = false
        goal = center(selected)
        rest()
      }
      link.invalidate()
      return
    }
    let now = CACurrentMediaTime()
    let dt = min(0.06, now - last)
    last = now
    let n = max(1, Int(ceil(dt / 0.003)))
    advance(dt, n)
    positionGlass()
    needsDisplay = true
    if moving && abs(x.value - goal) < 0.01 && abs(x.velocity) < 0.1 && abs(1 - lift.value) < 0.001
      && abs(strain.value) < 0.001 && abs(strain.velocity) < 0.01
    {
      clock?.invalidate()
      clock = nil
    }
    if !moving && abs(x.value - goal) < 0.02 && abs(x.velocity) < 0.1 && abs(strain.value) < 0.002
      && abs(strain.velocity) < 0.03 && lift.value < 0.002
    {
      rest()
    }
  }
  func advance(_ dt: Double, _ n: Int) {
    for _ in 0..<n {
      let h = dt / Double(n)
      x.step(goal, moving ? 500 : 240.25, moving ? 39 : 26.35, h)
      lift.step(moving || CACurrentMediaTime() < raisedUntil ? 1 : 0, 600, 48, h)
      strain.step(abs(x.velocity) * 0.000105, 162, 9.6, h)
    }
  }
  func hit(_ e: NSEvent) -> CGFloat { convert(e.locationInWindow, from: nil).x }
  override func mouseDown(with e: NSEvent) {
    window?.makeFirstResponder(self)
    let p = hit(e)
    grab = abs(p - x.value) < unit / 2 ? p - x.value : 0
    stamp = e.timestamp
    raisedUntil = CACurrentMediaTime() + 0.105
    moving = true
    mouseDragged(with: e)
  }
  override func mouseDragged(with e: NSEvent) {
    guard moving else { return }
    let p = hit(e) - grab
    let edge = min(center(6), max(center(0), p))
    let old = goal
    goal = edge + (reduced ? 0 : 12 * tanh((p - edge) / 24))
    let elapsed = min(0.045, max(0, e.timestamp - stamp))
    let now = CACurrentMediaTime()
    if !reduced && elapsed > 0 && clock != nil && now - last < elapsed * 0.5 && old != goal {
      advance(elapsed, Int(ceil(elapsed / 0.003)))
      last = now
    }
    stamp = e.timestamp
    wake()
  }
  func choose(_ n: Int) {
    if abs(goal - x.value) > 35 { raisedUntil = CACurrentMediaTime() + 0.09 }
    moving = false
    selected = min(6, max(0, n))
    goal = center(selected)
    wake()
    changed?(rates[selected])
    setAccessibilityValue(String(format: "%g×", rates[selected]))
  }
  override func mouseUp(with e: NSEvent) {
    if moving {
      mouseDragged(with: e)
      choose(Int(goal / max(1, unit)))
    }
  }
  override func keyDown(with e: NSEvent) {
    switch e.keyCode {
    case 123: choose(selected - 1)
    case 124: choose(selected + 1)
    case 53: choose(selected)
    default: super.keyDown(with: e)
    }
  }
  override func accessibilityPerformIncrement() -> Bool {
    choose(selected + 1)
    return true
  }
  override func accessibilityPerformDecrement() -> Bool {
    choose(selected - 1)
    return true
  }
  override func draw(_ dirtyRect: NSRect) {
    let mid = bounds.midY
    NSColor.labelColor.withAlphaComponent(0.07).setFill()
    NSBezierPath(roundedRect: bounds.insetBy(dx: 0, dy: 8), xRadius: 20, yRadius: 20).fill()
    for i in rates.indices {
      if abs(center(i) - lens.frame.midX) < lens.frame.width * 0.46 { continue }
      let label = captions[i] as NSString
      let attr: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
        .foregroundColor: NSColor.labelColor,
      ]
      let size = label.size(withAttributes: attr)
      label.draw(
        at: NSPoint(x: center(i) - size.width / 2, y: mid - size.height / 2), withAttributes: attr)
    }
  }
}
struct Speeds: NSViewRepresentable {
  @ObservedObject var o: Owner
  let v: Desk
  @Environment(\.accessibilityReduceMotion) var reduce
  func makeNSView(context: Context) -> Lens {
    let a = Lens()
    a.setAccessibilityElement(true)
    a.setAccessibilityRole(.slider)
    a.setAccessibilityLabel("播放速度")
    return a
  }
  func updateNSView(_ a: Lens, context: Context) {
    a.changed = { r in
      v.rate = r
      d.set(r, forKey: v.id + "rate")
      v.sync()
      o.refresh()
    }
    if reduce && !a.reduced { a.rest() }
    a.reduced = reduce
    let idx = a.rates.firstIndex(of: v.rate) ?? 3
    if idx != a.selected && !a.moving {
      a.selected = idx
      a.goal = a.center(idx)
      a.rest()
    }
    a.setAccessibilityValue(String(format: "%g×", v.rate))
  }
}
