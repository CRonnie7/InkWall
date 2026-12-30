import AVFoundation
import AppKit
import ImageIO

// Keep a recoverable original. Never overwrite a background changed outside this app.
final class Background {
  let id: String
  var job: Task<Void, Never>?
  private var operationID: UUID?
  var isApplying: Bool { operationID != nil }
  func cancelPending() {
    job?.cancel()
    job = nil
    operationID = nil
    if status.hasPrefix("正在") { status = enabled ? "同步已开启" : "未同步" }
  }
  var status = "未同步"
  var folder: URL {
    FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("InkWall/Frames", isDirectory: true)
  }
  var mode: Int {
    get { d.integer(forKey: id + "mode") }
    set {
      d.set(newValue, forKey: id + "mode")
      owner.refresh()
    }
  }
  var applied: Int { d.integer(forKey: id + "applied") }
  var pinned: URL { folder.appendingPathComponent(id + "-fixed.jpg") }
  var enabled: Bool { d.bool(forKey: id + "linked") }
  var original: String? { d.string(forKey: id + "original") }
  // The preferences record intent; the wallpaper service is the source of truth for the active Space.
  func isManaged(on screen: NSScreen) -> Bool {
    NSWorkspace.shared.desktopImageURL(for: screen).map(managed) == true
  }
  func displayStatus(on screen: NSScreen) -> String {
    if isApplying { return status }
    let active = isManaged(on: screen)
    if active && !enabled { return "当前桌面仍使用应用底图，可恢复原图" }
    if enabled && !active { return "当前桌面未同步；可重新应用" }
    return status
  }
  init(_ id: String) {
    self.id = id
    status = enabled ? "已开启静帧同步" : "未同步"
  }
  deinit { job?.cancel() }
  var automatic: Bool { !d.bool(forKey: id + "automaticBackdropDisabled") }
  func disableAutomatic(_ screen: NSScreen) {
    d.set(true, forKey: id + "automaticBackdropDisabled")
    restore(screen)
  }
  func forceFollow(_ desk: Desk) {
    d.set(false, forKey: id + "automaticBackdropDisabled")
    mode = 0
    apply(desk, manual: true)
  }
  func followSelectedVideo(_ desk: Desk, automaticChange: Bool = false) {
    guard automatic else { return }
    mode = 0
    // The user is choosing a new video, so a previously unsynced Space must
    // not suppress that explicit action. Automatic rotation remains cautious.
    if automaticChange && enabled && applied == 0 {
      if let active = NSWorkspace.shared.desktopImageURL(for: desk.screen),
        !managed(active), active.path == original
      {
        apply(desk, manual: true)
      } else {
        apply(desk)
      }
    } else {
      apply(desk, manual: true)
    }
  }
  func reconcileCurrentSpace(_ desk: Desk) {
    guard !test, automatic, enabled, !isApplying, !desk.path.isEmpty,
      let active = NSWorkspace.shared.desktopImageURL(for: desk.screen)
    else { return }
    // macOS can switch back to the saved original when entering another
    // Space or returning from the lock screen. Repair only our own known
    // background; never silently replace an unrelated user selection.
    if !managed(active) && active.path != original { return }
    let latest = d.string(forKey: id + "latestFrame")
    let latestVideo = d.string(forKey: id + "latestVideo")
    if managed(active) && active.path == latest && latestVideo == desk.path { return }
    apply(desk, manual: true)
  }
  func managed(_ u: URL) -> Bool {
    u.deletingLastPathComponent().standardizedFileURL == folder.standardizedFileURL
      && u.lastPathComponent.hasPrefix(id + "-")
  }
  func message(_ s: String) {
    status = s
    owner.refresh()
  }
  func restore(_ screen: NSScreen) {
    guard !test else { return }
    cancelPending()
    guard let url = NSWorkspace.shared.desktopImageURL(for: screen) else {
      message("无法读取当前系统壁纸")
      return
    }
    if managed(url) {
      guard
        let old = [original, d.string(forKey: id + "chosen")]
          .compactMap({ $0 }).first(where: { FileManager.default.isReadableFile(atPath: $0) })
      else {
        message("原图已移动，请重新选择原图")
        return
      }
      do {
        var options: [NSWorkspace.DesktopImageOptionKey: Any] = [:]
        if let data = d.data(forKey: id + "options"),
          let dict = try? NSKeyedUnarchiver.unarchivedObject(
            ofClasses: [NSDictionary.self, NSString.self, NSNumber.self, NSColor.self], from: data)
            as? [String: Any]
        {
          for (key, value) in dict {
            options[NSWorkspace.DesktopImageOptionKey(rawValue: key)] = value
          }
        }
        let originalURL = URL(fileURLWithPath: old)
        try NSWorkspace.shared.setDesktopImageURL(originalURL, for: screen, options: options)
      } catch {
        message(error.localizedDescription)
        return
      }
    }
    d.set(false, forKey: id + "linked")
    d.set(false, forKey: id + "resume")
    message(isManaged(on: screen) ? "恢复请求已提交，等待系统切换；必要时可重试" : "同步已关闭")
  }
  func chooseOriginal() {
    let p = NSOpenPanel()
    p.allowedContentTypes = [.image]
    if p.runModal() == .OK, let url = p.url {
      d.set(url.path, forKey: id + "chosen")
      d.set(url.path, forKey: id + "original")
      message("已记录恢复图片")
    }
  }
  // Retain recent frames and every file still referenced by any Space,
  // display or wallpaper configuration. Only prune our own generated JPGs.
  private func pruneUnreferencedFrames(keeping current: URL) {
    let fm = FileManager.default
    guard
      let data = try? Data(
        contentsOf: fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
          .appendingPathComponent("com.apple.wallpaper/Store/Index.plist")),
      let plist = try? PropertyListSerialization.propertyList(from: data, format: nil),
      let files = try? fm.contentsOfDirectory(
        at: folder,
        includingPropertiesForKeys: [.contentModificationDateKey])
    else { return }
    var protected = Set([current.standardizedFileURL.path])
    func scan(_ value: Any) {
      if let dict = value as? [String: Any] {
        for item in dict.values { scan(item) }
      } else if let array = value as? [Any] {
        for item in array { scan(item) }
      } else if let blob = value as? Data,
        let decoded = try? PropertyListSerialization.propertyList(from: blob, format: nil)
      {
        scan(decoded)
      } else if let path = value as? String, let u = URL(string: path), u.isFileURL {
        protected.insert(u.standardizedFileURL.path)
      }
    }
    scan(plist)
    let generated = files.filter {
      $0.lastPathComponent.hasPrefix(id + "-frame-") && $0.pathExtension == "jpg"
    }.sorted {
      (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
        ?? .distantPast
        > (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
        ?? .distantPast
    }
    for u in generated.dropFirst(10) where !protected.contains(u.standardizedFileURL.path) {
      if let date = try? u.resourceValues(forKeys: [.contentModificationDateKey])
        .contentModificationDate,
        Date().timeIntervalSince(date) > 86400
      {
        try? fm.removeItem(at: u)
      }
    }
  }
  func apply(_ desk: Desk, manual: Bool = false, resuming: Bool = false) {
    if !manual && applied != 0 { return }
    let selection = max(0, min(2, manual && !resuming ? mode : applied))
    guard !test, !desk.path.isEmpty, manual || enabled else { return }
    let screen = desk.screen
    let ws = NSWorkspace.shared
    guard let previous = ws.desktopImageURL(for: screen), previous.isFileURL else {
      message("未找到可恢复的系统图片，请先在系统中选择静态壁纸")
      return
    }
    if !managed(previous) {
      guard manual else {
        message("系统壁纸已变化，自动同步暂停")
        return
      }
      var old = previous.path
      if !FileManager.default.isReadableFile(atPath: old) {
        let parent = previous.deletingLastPathComponent()
        let candidates =
          ((try? FileManager.default.contentsOfDirectory(
            at: parent, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? [])
          .compactMap { dir -> URL? in
            guard dir.hasDirectoryPath else { return nil }
            let candidate = dir.appendingPathComponent(previous.lastPathComponent)
            return FileManager.default.isReadableFile(atPath: candidate.path) ? candidate : nil
          }
        if candidates.count == 1 { old = candidates[0].path }
      }
      if !FileManager.default.isReadableFile(atPath: old),
        let saved = d.string(forKey: id + "chosen"),
        FileManager.default.isReadableFile(atPath: saved)
      {
        old = saved
      }
      guard FileManager.default.isReadableFile(atPath: old) else {
        message("系统原图已移动，请先指定恢复图片")
        return
      }
      d.set(old, forKey: id + "original")
      let opts = Dictionary(
        uniqueKeysWithValues: (ws.desktopImageOptions(for: screen) ?? [:]).map {
          ($0.key.rawValue, $0.value)
        })
      d.set(
        try? NSKeyedArchiver.archivedData(withRootObject: opts, requiringSecureCoding: true),
        forKey: id + "options")
    }
    guard original != nil else {
      message("请先指定恢复图片")
      return
    }
    cancelPending()
    let operation = UUID()
    operationID = operation
    let path = desk.path
    let seconds = desk.p.currentTime().seconds
    let time = CMTime(
      seconds: seconds.isFinite && seconds > 0 ? seconds : 0, preferredTimescale: 600)
    let size = screen.frame.size.applying(
      CGAffineTransform(scaleX: screen.backingScaleFactor, y: screen.backingScaleFactor))
    let fit = d.bool(forKey: id + "fit")
    let x = d.double(forKey: id + "x")
    let y = d.double(forKey: id + "y")
    message("正在生成桌面底图…")
    job = Task { @MainActor [weak self, weak desk] in
      defer {
        if let self, self.operationID == operation {
          self.operationID = nil
          self.job = nil
          owner.refresh()
        }
      }
      let gen = AVAssetImageGenerator(asset: AVURLAsset(url: URL(fileURLWithPath: path)))
      gen.appliesPreferredTrackTransform = true
      gen.requestedTimeToleranceBefore = .zero
      gen.requestedTimeToleranceAfter = .zero
      do {
        let frame: CGImage
        if selection == 2 {
          guard
            let dark = CGContext(
              data: nil, width: 16, height: 16, bitsPerComponent: 8, bytesPerRow: 0,
              space: CGColorSpaceCreateDeviceRGB(),
              bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
          else { throw CocoaError(.fileWriteUnknown) }
          dark.setFillColor(red: 0.045, green: 0.063, blue: 0.09, alpha: 1)
          dark.fill(CGRect(x: 0, y: 0, width: 16, height: 16))
          guard let image = dark.makeImage() else { throw CocoaError(.fileWriteUnknown) }
          frame = image
        } else if selection == 1 && resuming {
          guard let self, let img = NSImage(contentsOf: self.pinned),
            let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil)
          else { throw CocoaError(.fileReadNoSuchFile) }
          frame = cg
        } else {
          frame = try await gen.image(at: time).image
        }
        guard let self, let desk, !Task.isCancelled, desk.path == path else { return }
        // Keep image scaling and JPEG encoding off the main actor.
        let bytes = try await FrameEncoder.shared.encode(frame, size: size, fit: fit, x: x, y: y)
        guard !Task.isCancelled, self.operationID == operation, desk.path == path else { return }
        let fm = FileManager.default
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        // macOS caches its wallpaper choice by URL. Reusing A/B filenames
        // can leave the locked presentation rendering an earlier decoded
        // image even when the file's bytes have changed.
        let url = folder.appendingPathComponent(id + "-frame-" + UUID().uuidString + ".jpg")
        guard ws.desktopImageURL(for: screen) == previous else {
          message("桌面已切换，请重新同步")
          return
        }
        if selection == 1 && !resuming { try bytes.write(to: pinned, options: .atomic) }
        try bytes.write(to: url, options: .atomic)
        try ws.setDesktopImageURL(
          url, for: screen,
          options: [
            .imageScaling: NSImageScaling.scaleProportionallyUpOrDown.rawValue,
            .allowClipping: true,
          ])
        d.set(selection, forKey: id + "applied")
        d.set(true, forKey: id + "linked")
        d.set(true, forKey: id + "resume")
        let label = ["跟随视频", "固定静帧", "深色底图"][selection]
        for _ in 0..<12 {
          guard !Task.isCancelled, desk.path == path else { return }
          if ws.desktopImageURL(for: screen) == url {
            d.set(url.path, forKey: id + "latestFrame")
            d.set(path, forKey: id + "latestVideo")
            pruneUnreferencedFrames(keeping: url)
            // The file is now assigned to macOS. Let it present the matching still
            // without our custom desktop overlay so WindowServer can recompute
            // the menu-bar contrast. Always re-show on cancellation or error.
            message("正在刷新菜单栏配色…")
            let token = desk.exposeNativeBackground()
            defer { desk.finishPaletteRefresh(token) }
            // The wallpaper image service and WindowServer update asynchronously.
            // An intentionally conservative first release delay is preferable to
            // toggling system-wide settings or private system services.
            try await Task.sleep(for: .milliseconds(2200))
            guard !Task.isCancelled, desk.path == path else { return }
            guard ws.desktopImageURL(for: screen) == url else {
              message("桌面已切换，请重新应用")
              return
            }
            message(label + " · " + Date().formatted(date: .omitted, time: .shortened))
            return
          }
          try await Task.sleep(for: .milliseconds(150))
        }
        message("系统未确认底图切换，请在当前桌面重试")
      } catch { if !Task.isCancelled { self?.message("同步失败 · " + error.localizedDescription) } }
    }
  }
}

private actor FrameEncoder {
  static let shared = FrameEncoder()
  func encode(_ frame: CGImage, size: CGSize, fit: Bool, x: Double, y: Double) throws -> Data {
    try Task.checkCancellation()
    let w = CGFloat(frame.width)
    let h = CGFloat(frame.height)
    let scale =
      fit ? min(size.width / w, size.height / h) : max(size.width / w, size.height / h)
    let rect = CGRect(
      x: (size.width - w * scale) * (1 + (fit ? 0 : x)) / 2,
      y: (size.height - h * scale) * (1 + (fit ? 0 : y)) / 2, width: w * scale,
      height: h * scale)
    guard
      let ctx = CGContext(
        data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8,
        bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    else { throw CocoaError(.fileWriteUnknown) }
    ctx.setFillColor(gray: 0, alpha: 1)
    ctx.fill(CGRect(origin: .zero, size: size))
    ctx.interpolationQuality = .high
    ctx.draw(frame, in: rect)
    let data = NSMutableData()
    guard let image = ctx.makeImage(),
      let dest = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil)
    else { throw CocoaError(.fileWriteUnknown) }
    CGImageDestinationAddImage(
      dest, image, [kCGImageDestinationLossyCompressionQuality: 0.96] as CFDictionary)
    guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileWriteUnknown) }
    return data as Data
  }
}
