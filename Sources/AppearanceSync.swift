import AVFoundation
import AppKit
import CoreGraphics
import Foundation

enum WallpaperTone: String {
  case dark, light, neutral
  static func classify(_ values: [Double]) -> WallpaperTone {
    guard !values.isEmpty else { return .neutral }
    let sorted = values.sorted()
    let midpoint = sorted.count / 2
    let score =
      sorted.count.isMultiple(of: 2)
      ? (sorted[midpoint - 1] + sorted[midpoint]) / 2 : sorted[midpoint]
    // A middle band avoids changing appearance for ambiguous or mixed-color scenes.
    if score <= 0.43 { return .dark }
    if score >= 0.58 { return .light }
    return .neutral
  }

  static func brightness(_ image: CGImage) -> Double? {
    let w = 48
    let h = 48
    guard let color = CGColorSpace(name: CGColorSpace.sRGB),
      let ctx = CGContext(
        data: nil, width: w, height: h, bitsPerComponent: 8,
        bytesPerRow: w * 4, space: color,
        bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue
          | CGImageAlphaInfo.premultipliedLast.rawValue),
      let data = ctx.data
    else { return nil }
    ctx.interpolationQuality = .medium
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
    let p = data.assumingMemoryBound(to: UInt8.self)
    var sum = 0.0
    for i in 0..<(w * h) {
      let n = i * 4
      sum += (0.2126 * Double(p[n]) + 0.7152 * Double(p[n + 1]) + 0.0722 * Double(p[n + 2])) / 255
    }
    return sum / Double(w * h)
  }
}

final class AppearanceSync {
  private var job: Task<Void, Never>?
  private var serial = UUID()
  var status = "关闭"
  var enabled: Bool { d.bool(forKey: "adaptiveAppearance") }
  func setEnabled(_ on: Bool, desk: Desk?) {
    d.set(on, forKey: "adaptiveAppearance")
    if !on {
      serial = UUID()
      job?.cancel()
      status = "关闭"
      owner.refresh()
    } else if let desk, !desk.path.isEmpty {
      update(desk)
    } else {
      status = "选择壁纸后自动判断"
      owner.refresh()
    }
  }

  func update(_ desk: Desk) {
    guard enabled, !test, !desk.path.isEmpty else { return }
    job?.cancel()
    let token = UUID()
    serial = token
    let path = desk.path
    status = "正在分析壁纸色调…"
    owner.refresh()
    job = Task { @MainActor [weak self, weak desk] in
      guard let self else { return }
      do {
        try await Task.sleep(for: .milliseconds(350))
        let asset = AVURLAsset(url: URL(fileURLWithPath: path))
        let duration = try await asset.load(.duration).seconds
        guard duration.isFinite, duration > 0 else { throw CocoaError(.fileReadCorruptFile) }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 96, height: 96)
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.25, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.25, preferredTimescale: 600)
        var brightness: [Double] = []
        for fraction in [0.15, 0.5, 0.85] {
          try Task.checkCancellation()
          if let result = try? await generator.image(
            at: CMTime(seconds: duration * fraction, preferredTimescale: 600)),
            let luma = WallpaperTone.brightness(result.image)
          {
            brightness.append(luma)
          }
        }
        guard let desk, self.serial == token, self.enabled, desk.path == path, !Task.isCancelled
        else { return }
        guard !brightness.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        let tone = WallpaperTone.classify(brightness)
        if tone == .neutral {
          self.status = "中性色调 · 保持当前外观"
          owner.refresh()
          return
        }
        let wantDark = tone == .dark
        let currentDark = app.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let label = wantDark ? "深色" : "浅色"
        if currentDark == wantDark {
          self.status = "已匹配 · " + label
          owner.refresh()
          return
        }
        self.status = "正在切换至" + label + "外观…"
        owner.refresh()
        // System Events exposes this user-facing appearance preference. This
        // is opt-in and may require macOS Automation consent on first use.
        let error = await Task.detached(priority: .utility) {
          AppearanceSync.setSystemDark(wantDark)
        }.value
        guard self.serial == token, self.enabled else { return }
        if let error {
          self.status = "未切换 · " + error
          // Do not keep requesting Automation permission after a refusal.
          d.set(false, forKey: "adaptiveAppearance")
        } else {
          self.status = "已匹配 · " + label
        }
        owner.refresh()
      } catch {
        if self.serial == token && self.enabled && !Task.isCancelled {
          self.status = "无法分析此视频 · 保持原外观"
          owner.refresh()
        }
      }
    }
  }
  private static func setSystemDark(_ dark: Bool) -> String? {
    let process = Process()
    let pipe = Pipe()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    process.arguments = [
      "-e",
      "tell application \"System Events\" to tell appearance preferences to set dark mode to "
        + (dark ? "true" : "false"),
      "-e", "tell application \"System Events\" to get dark mode of appearance preferences",
    ]
    process.standardOutput = pipe
    process.standardError = pipe
    do {
      try process.run()
      let data = pipe.fileHandleForReading.readDataToEndOfFile()
      process.waitUntilExit()
      let reply = String(decoding: data, as: UTF8.self).trimmingCharacters(
        in: .whitespacesAndNewlines)
      guard process.terminationStatus == 0 else {
        if reply.contains("-1743") || reply.localizedCaseInsensitiveContains("not authorized") {
          return "需要自动化授权"
        }
        return "系统拒绝外观更改"
      }
      guard reply.components(separatedBy: .newlines).last == (dark ? "true" : "false") else {
        return "系统外观未确认"
      }
      return nil
    } catch { return "无法调用系统外观" }
  }
}
