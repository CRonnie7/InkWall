import AVFoundation
import AppKit
import IOKit.ps
import ServiceManagement
import SwiftUI

let app = NSApplication.shared
let d = UserDefaults.standard

let test = CommandLine.arguments.contains("--test")
func displayError(_ s: String) {
  app.activate(ignoringOtherApps: true)
  let a = NSAlert()
  a.messageText = s
  a.runModal()
}
func battery() -> Bool {
  guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else { return false }
  return IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String? == "Battery Power"
}
private final class PanelTestResult {
  var motionOK = false
  var themeOK = true
}
class Owner: NSObject, NSApplicationDelegate, ObservableObject {
  @Published var panelTheme = d.integer(forKey: "panelTheme") {
    didSet {
      if !test { d.set(panelTheme, forKey: "panelTheme") }
      applyPanelTheme()
    }
  }
  func applyPanelTheme() {
    panel?.appearance =
      panelTheme == 0 ? nil : NSAppearance(named: panelTheme == 1 ? .aqua : .darkAqua)
  }
  @Published var favoritesOnly = false
  @Published var showBackdropAdvanced = false
  let appearanceSync = AppearanceSync()
  var primaryDesk: Desk? {
    desks.first(where: {
      ($0.screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?
        .uint32Value == CGMainDisplayID()
    }) ?? desks.first
  }
  var favorites = Set(d.stringArray(forKey: "favorites") ?? [])
  func star(_ file: String) {
    if !favorites.insert(file).inserted { favorites.remove(file) }
    d.set(Array(favorites), forKey: "favorites")
    refresh()
  }
  func shuffle(_ v: Desk, automatic: Bool = false) {
    let available = files.filter {
      $0 != v.path && (!automatic || !d.bool(forKey: v.id + "onlyFav") || favorites.contains($0))
        && FileManager.default.isReadableFile(atPath: $0)
    }
    v.lastChange = Date()
    if let file = available.randomElement() { use(file, v, automaticChange: automatic) }
  }
  func locate(_ file: String, _ current: Desk) {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.movie]
    guard panel.runModal() == .OK, let url = panel.url else { return }
    Task { @MainActor in
      let asset = AVURLAsset(url: url)
      guard (try? await asset.load(.isPlayable)) == true,
        let tracks = try? await asset.loadTracks(withMediaType: .video), !tracks.isEmpty
      else {
        displayError("该文件没有可播放的视频轨道")
        return
      }
      guard let i = self.files.firstIndex(of: file) else { return }
      Thumb.cache.removeObject(forKey: file as NSString)
      if self.files.contains(url.path) && file != url.path {
        self.files.remove(at: i)
      } else {
        self.files[i] = url.path
      }
      d.set(self.files, forKey: "library")
      if self.favorites.remove(file) != nil {
        self.favorites.insert(url.path)
        d.set(Array(self.favorites), forKey: "favorites")
      }
      for desk in self.desks where desk.path == file || d.string(forKey: desk.id) == file {
        self.use(url.path, desk)
      }
      self.refresh()
    }
  }
  func applicationWillTerminate(_ n: Notification) {
    guard !test else { return }
    for v in desks where v.base.enabled {
      v.base.restore(v.screen)
      d.set(true, forKey: v.id + "resume")
    }
  }
  @objc func spaceChanged() {
    for v in desks where !v.path.isEmpty {
      if v.paletteRefreshToken == nil { v.win.orderFrontRegardless() }
      v.layout()
      v.sync()
    }
    reconcileBackdrops()
  }
  private var reconcileTask: Task<Void, Never>?
  func reconcileBackdrops() {
    guard !test else { return }
    reconcileTask?.cancel()
    reconcileTask = Task { @MainActor [weak self] in
      try? await Task.sleep(for: .milliseconds(750))
      guard !Task.isCancelled, let self, !self.sleeping else { return }
      for v in self.desks { v.base.reconcileCurrentSpace(v) }
    }
  }
  @objc func sessionActive() { reconcileBackdrops() }
  var desks = [Desk](), sleeping = false, panel: NSWindow?
  @Published var index = 0
  @Published var settings = false
  @Published var removed: String?
  var previousIndex = 0, previousScreens = [String]()
  func remove(_ file: String) {
    guard let i = files.firstIndex(of: file) else { return }
    previousIndex = i
    previousScreens = desks.filter { $0.path == file }.map { $0.id }
    for desk in desks where desk.path == file {
      desk.load("")
      d.removeObject(forKey: desk.id)
    }
    files.remove(at: i)
    d.set(files, forKey: "library")
    removed = file
    refresh()
  }
  func undo(_ file: String) {
    if !files.contains(file) {
      files.insert(file, at: min(previousIndex, files.count))
      d.set(files, forKey: "library")
    }
    for desk in desks where previousScreens.contains(desk.id) && desk.path.isEmpty {
      use(file, desk)
    }
    removed = nil
    refresh()
  }
  @Published var page = 0
  @Published var compact = false
  @Published var hover = -1
  @Published var top: CGFloat = 0
  @Published var bottom: CGFloat = 38
  @Published var search = false
  @Published var query = ""
  @Published var revision = 0
  func refresh() { revision += 1 }
  func show() {
    if panel == nil {
      let w = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 846, height: 582),
        styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
      w.title = "动态壁纸"
      w.isReleasedWhenClosed = false
      w.contentView = NSHostingView(rootView: Panel(o: self))
      w.center()
      w.collectionBehavior = [.moveToActiveSpace]
      panel = w
      applyPanelTheme()
    }
    app.activate(ignoringOtherApps: true)
    panel?.deminiaturize(nil)
    panel?.makeKeyAndOrderFront(nil)
    refresh()
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    show()
    return false
  }
  var files = d.stringArray(forKey: "library") ?? []
  func applicationDidFinishLaunching(_ n: Notification) {
    d.register(defaults: ["hide": true, "low": true])
    rebuild()
    if !test {
      for v in desks where v.base.automatic && d.bool(forKey: v.id + "resume") && !v.path.isEmpty {
        let current = NSWorkspace.shared.desktopImageURL(for: v.screen)?.path
        // A normal quit can record sync as off before the wallpaper service has
        // finished restoring the old image. If resume is still requested and
        // the current background is ours, recover that session on restart.
        if NSWorkspace.shared.desktopImageURL(for: v.screen).map(v.base.managed) == true
          || current == v.base.original
        {
          v.base.forceFollow(v)
        }
      }
      if let v = primaryDesk { appearanceSync.update(v) }
    }
    show()
    let nc = NSWorkspace.shared.notificationCenter
    nc.addObserver(
      self, selector: #selector(spaceChanged), name: NSWorkspace.activeSpaceDidChangeNotification,
      object: nil)
    nc.addObserver(
      self, selector: #selector(sleepScreen), name: NSWorkspace.screensDidSleepNotification,
      object: nil)
    nc.addObserver(
      self, selector: #selector(wakeScreen), name: NSWorkspace.screensDidWakeNotification,
      object: nil)
    nc.addObserver(
      self, selector: #selector(sessionActive),
      name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)
    Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in self.tick() }
    if test {
      // Exercise both window appearances without changing system preferences.
      let probe = Lens(frame: NSRect(x: 0, y: 0, width: 560, height: 56))
      let window = panel!
      window.contentView!.addSubview(probe)
      probe.alphaValue = 0.001
      probe.choose(6)
      let report = PanelTestResult()

      for step in 0..<6 {
        Timer.scheduledTimer(withTimeInterval: Double(step) * 0.73 + 0.1, repeats: false) { _ in
          let page = step % 3
          self.panelTheme = step < 3 ? 1 : 2
          self.page = page
          self.top = CGFloat(page) * 46
          self.bottom = self.top + 38
          window.contentView?.layoutSubtreeIfNeeded()
          let appearance = window.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua])
          let size = window.contentView!.fittingSize
          report.themeOK =
            report.themeOK && appearance == (step < 3 ? .aqua : .darkAqua) && size.width <= 847
            && size.height <= 583
          print("Page", page, size, "theme", self.panelTheme)
          if step == 1 { report.motionOK = probe.x.value > probe.center(5) }
          if step == 3 {
            report.motionOK =
              report.motionOK && probe.clock == nil && abs(probe.x.value - probe.center(6)) < 0.1
            probe.choose(0)
          }
        }
      }
      Timer.scheduledTimer(withTimeInterval: 4.85, repeats: false) { _ in
        let w = self.panel!
        let ok =
          w.isVisible
          && (self.desks.first.map { $0.path.isEmpty || $0.layer.isReadyForDisplay } ?? false)
        report.motionOK =
          report.motionOK && probe.clock == nil && abs(probe.x.value - probe.center(0)) < 0.1
        probe.removeFromSuperview()
        w.close()
        self.show()
        let tones =
          WallpaperTone.classify([0.1, 0.3, 0.2]) == .dark
          && WallpaperTone.classify([0.9, 0.7, 0.8]) == .light
          && WallpaperTone.classify([0.45, 0.5, 0.55]) == .neutral
        print(
          "Video", ok, "reopen", w.isVisible, "tone", tones, "theme", report.themeOK, "motion",
          report.motionOK)
        exit(ok && w.isVisible && tones && report.themeOK && report.motionOK ? 0 : 1)
      }
    }
  }
  func rebuild() {
    let old = desks
    desks = NSScreen.screens.map { s in
      let id =
        "screen"
        + String(describing: s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")]!)
      if let existing = old.first(where: { $0.id == id }) {
        existing.screen = s
        existing.win.setFrame(s.frame, display: true)
        existing.layout()
        return existing
      }
      return Desk(s)
    }
    if index >= desks.count { index = 0 }
  }
  func applicationDidChangeScreenParameters(_ n: Notification) {
    if panel != nil {
      rebuild()
      refresh()
    }
  }
  private var lastPlayback: [Bool] = []
  func tick() {
    defer {
      let state = desks.map { $0.p.rate > 0 }
      if state != lastPlayback {
        lastPlayback = state
        if panel?.isVisible == true && page == 0 { refresh() }
      }
    }
    for v in desks {
      v.layout()
      v.sync()
      let period = d.integer(forKey: v.id + "period")
      if !test && !sleeping && !v.paused && v.p.rate > 0 && !v.path.isEmpty && period > 0
        && Date().timeIntervalSince(v.lastChange) >= Double(period * 60)
      {
        shuffle(v, automatic: true)
      }
      if !test && !v.path.isEmpty
        && (v.loop.status == .failed || v.p.currentItem?.status == .failed)
      {
        v.load("")
        d.removeObject(forKey: v.id)
        refresh()
        displayError("视频播放失败，已恢复系统桌面。")
      }
    }
  }
  @objc func sleepScreen() {
    sleeping = true
    tick()
  }
  @objc func wakeScreen() {
    sleeping = false
    tick()
    reconcileBackdrops()
  }
  func use(_ file: String, _ v: Desk, automaticChange: Bool = false) {
    guard FileManager.default.fileExists(atPath: file) else {
      locate(file, v)
      return
    }
    d.set(file, forKey: v.id)
    v.load(file)
    v.base.followSelectedVideo(v, automaticChange: automaticChange)
    if primaryDesk === v { appearanceSync.update(v) }
    refresh()
  }
  func ingest(_ urls: [URL], _ v: Desk) {
    Task { @MainActor in
      var first: String?
      for url in urls {
        let asset = AVURLAsset(url: url)
        guard (try? await asset.load(.isPlayable)) == true,
          let tracks = try? await asset.loadTracks(withMediaType: .video), !tracks.isEmpty
        else {
          displayError("无法播放 " + url.lastPathComponent)
          continue
        }
        if !self.files.contains(url.path) { self.files.append(url.path) }
        if first == nil { first = url.path }
      }
      d.set(self.files, forKey: "library")
      if let f = first {
        self.use(f, v)
        self.query = ""
        self.favoritesOnly = false
        self.removed = nil
      }
    }
  }
  func application(_ sender: NSApplication, open urls: [URL]) {
    DispatchQueue.main.async { if let v = self.desks.first { self.ingest(urls, v) } }
  }
  func snapshot(_ v: Desk) {
    let path = v.path
    let time = v.p.currentTime()
    Task { @MainActor in
      let g = AVAssetImageGenerator(asset: AVURLAsset(url: URL(fileURLWithPath: path)))
      g.appliesPreferredTrackTransform = true
      g.requestedTimeToleranceBefore = .zero
      g.requestedTimeToleranceAfter = .zero
      do {
        let (image, _) = try await g.image(at: time)
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "壁纸.png"
        app.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK, let url = panel.url {
          try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(
            to: url)
        }
      } catch { displayError(error.localizedDescription) }
    }
  }
}
let owner = Owner()
app.delegate = owner
app.run()
