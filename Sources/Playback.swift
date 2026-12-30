import AVFoundation
import AppKit
import IOKit.ps
import ServiceManagement
import SwiftUI

class Desk {
  let win = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
  let p = AVQueuePlayer(), layer = AVPlayerLayer(), host = NSView()
  var loop: AVPlayerLooper!
  var screen: NSScreen
  let base: Background
  var lastChange = Date()
  let id: String
  var path = "", paused = false, rate: Float = 1
  // A new native background cannot update the macOS menu-bar palette while our
  // desktop overlay is occluding it. Briefly expose the matched native frame,
  // then re-show this same AVPlayerLayer (never restart or re-encode the movie).
  private(set) var paletteRefreshToken: UUID?
  func exposeNativeBackground() -> UUID {
    let token = UUID()
    paletteRefreshToken = token
    win.orderOut(nil)
    return token
  }
  func finishPaletteRefresh(_ token: UUID) {
    guard paletteRefreshToken == token else { return }
    paletteRefreshToken = nil
    if !path.isEmpty {
      win.orderFrontRegardless()
      layout()
      sync()
    }
  }
  init(_ s: NSScreen) {
    id =
      "screen" + String(describing: s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")]!)
    screen = s
    base = Background(id)
    win.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
    win.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
    win.ignoresMouseEvents = true
    win.hasShadow = false
    win.backgroundColor = .black
    win.setFrame(s.frame, display: true)
    win.contentView = host
    host.wantsLayer = true
    host.layer!.masksToBounds = true
    p.isMuted = true
    layer.player = p
    host.layer!.addSublayer(layer)

    rate = Float(d.double(forKey: id + "rate"))
    if rate == 0 { rate = 1 }
    let saved = d.string(forKey: id) ?? ""
    if !saved.isEmpty && owner.files.contains(saved)
      && FileManager.default.fileExists(atPath: saved)
    {
      load(saved)
    }

  }
  deinit {
    p.pause()
    win.orderOut(nil)
  }
  func load(_ file: String) {
    base.cancelPending()
    paletteRefreshToken = nil
    lastChange = Date()
    path = file
    p.pause()
    loop?.disableLooping()
    p.removeAllItems()
    if file.isEmpty {
      base.cancelPending()
      if base.enabled { base.restore(screen) }
      loop = nil
      win.orderOut(nil)
      return
    }
    win.orderFrontRegardless()
    loop = AVPlayerLooper(player: p, templateItem: AVPlayerItem(url: URL(fileURLWithPath: file)))
    layout()
    sync()
  }
  func layout() {
    let b = host.bounds
    let size = p.currentItem?.presentationSize ?? .zero
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    var rect = b
    let fit = d.bool(forKey: id + "fit")
    let gravity: AVLayerVideoGravity = fit ? .resizeAspect : .resizeAspectFill
    if layer.videoGravity != gravity { layer.videoGravity = gravity }
    if !fit {
      if size.width > 0 && size.height > 0 {
        let scale = max(b.width / size.width, b.height / size.height)
        let w = size.width * scale
        let h = size.height * scale
        rect = CGRect(
          x: (b.width - w) * (1 + d.double(forKey: id + "x")) / 2,
          y: (b.height - h) * (1 + d.double(forKey: id + "y")) / 2, width: w, height: h)
      }
    }
    if layer.frame != rect { layer.frame = rect }

    CATransaction.commit()
  }
  func sync() {
    guard !path.isEmpty else { return }
    let viewing =
      owner.page == 0 && owner.panel?.occlusionState.contains(.visible) == true
      && owner.desks.indices.contains(owner.index) && owner.desks[owner.index] === self
    let stop =
      paused || owner.sleeping || (d.bool(forKey: "battery") && battery())
      || (d.bool(forKey: "low") && ProcessInfo.processInfo.isLowPowerModeEnabled)
      || (!test && !viewing && paletteRefreshToken == nil && d.bool(forKey: "hide")
        && !win.occlusionState.contains(.visible))
    if stop { if p.rate != 0 { p.pause() } } else if p.rate != rate { p.rate = rate }
  }
}
