import AVFoundation
import AppKit
import IOKit.ps
import ServiceManagement
import SwiftUI

struct Panel: View {
  @ObservedObject var o: Owner
  @Environment(\.accessibilityReduceMotion) var reduce
  @Environment(\.colorScheme) var scheme
  @Namespace var glass
  @FocusState var focus: Bool
  let names = ["概览", "壁纸库", "设置"],
    symbols = ["square.grid.2x2.fill", "photo.stack", "gearshape"]
  private var sidebarFont: Font { .system(size: 13, weight: .medium) }
  var card: Color { scheme == .dark ? Color(white: 0.185) : Color.white }
  var accentInk: Color {
    scheme == .dark
      ? Color(red: 0.56, green: 0.78, blue: 1)
      : Color(red: 0.035, green: 0.27, blue: 0.60)
  }
  func importMovie(_ v: Desk) {
    let p = NSOpenPanel()
    p.allowedContentTypes = [.movie]
    p.allowsMultipleSelection = true
    if p.runModal() == .OK { o.ingest(p.urls, v) }
  }
  func nav(_ i: Int) {
    guard i != o.page else { return }
    let down = i > o.page
    withAnimation(
      reduce ? nil : .interpolatingSpring(stiffness: 390, damping: 30).delay(down ? 0.043 : 0)
    ) { o.top = CGFloat(i) * 46 }
    withAnimation(
      reduce ? nil : .interpolatingSpring(stiffness: 390, damping: 30).delay(down ? 0 : 0.043)
    ) { o.bottom = CGFloat(i) * 46 + 38 }
    withAnimation(reduce ? nil : .easeOut(duration: 0.18)) { o.page = i }
  }
  var side: some View {
    VStack(alignment: .leading, spacing: 24) {
      Button {
        withAnimation(reduce ? nil : .spring(response: 0.38, dampingFraction: 0.77)) {
          o.compact.toggle()
        }
      } label: {
        Image(systemName: "sidebar.left").font(.title3).frame(width: 44, height: 32).glassEffect(
          .regular.interactive())
      }.help("展开或收起侧栏").keyboardShortcut("s", modifiers: [.command, .control])
      ZStack(alignment: .topLeading) {
        Color.clear.frame(height: max(1, o.bottom - o.top)).glassEffect(
          .regular.tint(.blue.opacity(0.24)).interactive(), in: .rect(cornerRadius: 14)
        ).offset(y: o.top).allowsHitTesting(false)
        VStack(spacing: 8) {
          ForEach(0..<3, id: \.self) { i in
            Button {
              nav(i)
            } label: {
              HStack(spacing: 0) {
                Image(systemName: symbols[i]).foregroundStyle(
                  i == o.page ? accentInk : Color.primary
                ).frame(width: 44)
                Text(names[i]).font(sidebarFont).foregroundStyle(Color.primary).fixedSize()
                Spacer()
              }.frame(width: 146, height: 38).frame(
                width: o.compact ? 44 : 146, alignment: .leading
              ).clipped().background(
                .primary.opacity(o.hover == i ? 0.055 : 0), in: RoundedRectangle(cornerRadius: 10))
            }.onHover { on in
              withAnimation(reduce ? nil : .easeOut(duration: 0.12)) {
                if on { o.hover = i } else if o.hover == i { o.hover = -1 }
              }
            }
            .accessibilityAddTraits(i == o.page ? .isSelected : []).help(names[i]).keyboardShortcut(
              KeyEquivalent(Character(String(i + 1))))
          }
        }
      }.frame(height: 130, alignment: .top)
      Spacer()
      Button {
        app.terminate(nil)
      } label: {
        HStack(spacing: 0) {
          Image(systemName: "power").frame(width: 44)
          Text("退出并恢复桌面").font(sidebarFont).foregroundStyle(Color.primary).fixedSize()
          Spacer(minLength: 0)
        }.frame(width: 146, height: 38).frame(
          width: o.compact ? 44 : 146, alignment: .leading
        ).clipped()
      }.help("退出并恢复桌面").keyboardShortcut("q")
    }.frame(width: o.compact ? 44 : 146, alignment: .leading).clipped().padding(12).glassEffect(
      .regular, in: .rect(cornerRadius: 22)
    ).padding(8)
  }
  var body: some View {
    if !o.desks.isEmpty {
      let v = o.desks[min(o.index, o.desks.count - 1)]
      HStack(spacing: 0) {
        side
        VStack(alignment: .leading, spacing: 16) {
          HStack {
            Text(names[o.page]).font(.system(size: 23, weight: .bold))
            Spacer()
            if o.desks.count > 1 {
              Picker("", selection: $o.index) {
                ForEach(o.desks.indices, id: \.self) { i in Text("显示器 \(i+1)").tag(i) }
              }.frame(width: 130)
            }
            if o.page == 1 {
              GlassEffectContainer(spacing: 8) {
                HStack(spacing: 10) {
                  if o.search {
                    HStack {
                      Image(systemName: "magnifyingglass")
                      TextField("搜索壁纸", text: $o.query).textFieldStyle(.plain).focused($focus)
                        .onAppear { focus = true }.onExitCommand { search(false) }
                      Button {
                        search(false)
                      } label: {
                        Image(systemName: "xmark.circle.fill")
                      }
                    }.padding(.horizontal, 12).frame(width: 215, height: 36).glassEffect(
                      .regular.interactive()
                    ).glassEffectID("search", in: glass).transition(
                      .scale(scale: 0.3, anchor: .trailing).combined(with: .opacity))
                  } else {
                    Button {
                      search(true)
                    } label: {
                      Image(systemName: "magnifyingglass").frame(width: 36, height: 36).glassEffect(
                        .regular.interactive(), in: .circle
                      ).glassEffectID("search", in: glass)
                    }.keyboardShortcut("f")
                  }
                  if o.page == 1 && !o.search {
                    Button {
                      o.favoritesOnly.toggle()
                    } label: {
                      Image(systemName: o.favoritesOnly ? "heart.fill" : "heart").frame(
                        width: 36, height: 36
                      ).glassEffect(.regular.interactive(), in: .circle)
                    }.help(o.favoritesOnly ? "显示全部" : "只看收藏")
                  }
                }
              }
            }
            if o.page == 0 && o.files.count > 1 {
              Button {
                o.shuffle(v)
              } label: {
                Image(systemName: "shuffle").frame(width: 36, height: 36).glassEffect(
                  .regular.interactive(), in: .circle)
              }.help("随机换一张").keyboardShortcut("r")
            }
            if o.page < 2 {
              Button {
                importMovie(v)
              } label: {
                Label("导入", systemImage: "plus").padding(.horizontal, 14).frame(height: 36)
                  .glassEffect(.regular.tint(.blue.opacity(0.14)).interactive()).foregroundStyle(
                    accentInk)
              }.keyboardShortcut("o")
            }
          }.frame(height: 38)
          ZStack(alignment: .top) {
            if o.page == 0 {
              if v.path.isEmpty { empty(v) } else { home(v) }
            } else if o.page == 1 {
              library(v)
            } else {
              ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                  appearanceSettings(v)
                  rotation(v)
                  preferences
                }
              }
            }
          }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).transition(.opacity)
        }.padding(22).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      }.frame(width: 846, height: 582).background(
        scheme == .dark ? Color(white: 0.115) : Color(red: 0.943, green: 0.942, blue: 0.957)
      ).foregroundStyle(Color.primary).buttonStyle(Touch()).tint(.blue)
    }
  }
  func search(_ yes: Bool) {
    withAnimation(
      reduce ? nil : .interpolatingSpring(stiffness: yes ? 390 : 600, damping: yes ? 30 : 37)
    ) {
      o.search = yes
      if !yes { o.query = "" }
    }
  }
  func home(_ v: Desk) -> some View {
    VStack(spacing: 14) {
      ZStack(alignment: .bottomLeading) {
        Color.black
        Preview(player: v.p).allowsHitTesting(false)
        LinearGradient(colors: [.clear, .black.opacity(0.88)], startPoint: .top, endPoint: .bottom)
          .frame(height: 136)
        HStack {
          VStack(alignment: .leading, spacing: 6) {
            HStack {
              Circle().fill(v.p.rate > 0 ? Color.green : .orange).frame(width: 8, height: 8)
              Text(v.paused ? "已暂停" : v.p.rate > 0 ? "正在播放" : "节能暂停或加载中").font(.callout)
            }
            Text(title(v.path).replacingOccurrences(of: "【哲风壁纸】", with: "")).font(.title2.bold())
              .lineLimit(1)
          }
          Spacer()
          Button {
            v.paused.toggle()
            v.sync()
            o.refresh()
          } label: {
            Image(systemName: v.paused ? "play.fill" : "pause.fill").font(.title2)
              .contentTransition(reduce ? .identity : .symbolEffect(.replace)).frame(
                width: 54, height: 54
              ).glassEffect(
                .regular.tint(.blue.opacity(0.55)).interactive(), in: .circle)
          }.keyboardShortcut(.space, modifiers: []).help(v.paused ? "继续播放" : "暂停播放")
        }.foregroundStyle(.white).padding(20)
      }.frame(height: 291).clipShape(RoundedRectangle(cornerRadius: 22))

      VStack(alignment: .leading, spacing: 2) {
        Label("播放速度", systemImage: "speedometer").font(.headline)
        Speeds(o: o, v: v).frame(height: 56)
      }.padding(15).background(card, in: RoundedRectangle(cornerRadius: 18))
      HStack {
        Picker(
          "画面",
          selection: Binding(
            get: { position(v) },
            set: { i in
              d.set(i == 0, forKey: v.id + "fit")
              d.set(i == 2 ? -1 : i == 3 ? 1 : 0, forKey: v.id + "x")
              d.set(i == 4 ? 1 : i == 5 ? -1 : 0, forKey: v.id + "y")
              v.layout()
              v.base.apply(v)
              o.refresh()
            })
        ) {
          ForEach(0..<6, id: \.self) { i in
            Text(["完整显示", "铺满 · 居中", "铺满 · 靠左", "铺满 · 靠右", "铺满 · 靠上", "铺满 · 靠下"][i]).tag(i)
          }
        }.frame(width: 205).tint(accentInk)
        Spacer()
        Button {
          o.snapshot(v)
        } label: {
          Label("保存当前帧", systemImage: "square.and.arrow.down").foregroundStyle(accentInk).padding(
            .horizontal, 12
          ).frame(height: 30).glassEffect(.regular.interactive())
        }
      }.padding(16).background(card, in: RoundedRectangle(cornerRadius: 18))
    }
  }
  func empty(_ v: Desk) -> some View {
    VStack(spacing: 16) {
      Image(systemName: "photo.on.rectangle.angled").font(.system(size: 44)).foregroundStyle(
        .secondary)
      Text(o.files.isEmpty ? "还没有壁纸" : "当前使用系统桌面").font(.title2.bold())
      Button {
        o.files.isEmpty ? importMovie(v) : nav(1)
      } label: {
        Text(o.files.isEmpty ? "导入视频" : "选择壁纸").padding(.horizontal, 20).frame(height: 40)
          .foregroundStyle(accentInk).glassEffect(.regular.tint(.blue.opacity(0.16)).interactive())
      }
    }.frame(maxWidth: .infinity, maxHeight: .infinity)
  }
  func library(_ v: Desk) -> some View {
    let items = o.files.filter { !o.favoritesOnly || o.favorites.contains($0) }.filter {
      o.query.isEmpty || title($0).localizedCaseInsensitiveContains(o.query)
    }
    // Size the grid from the outer viewport. A legacy scroller consumes width,
    // and letting that resize 16:9 covers can oscillate around the height limit.
    return GeometryReader { viewport in
      let gutter = max(18, NSScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy) + 2)
      let gridWidth = max(1, floor(viewport.size.width - gutter))
      ScrollView(.vertical) {
        if o.files.isEmpty {
          empty(v).frame(height: 390)
        } else if items.isEmpty {
          Text(o.favoritesOnly ? "没有匹配的收藏，点击心形查看全部" : "没有匹配的壁纸").padding(50)
        }
        LazyVGrid(
          columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 3), spacing: 16
        ) {
          ForEach(items, id: \.self) { file in
            ZStack(alignment: .topTrailing) {
              Button {
                o.use(file, v)
                if v.path == file { nav(0) }
              } label: {
                VStack(alignment: .leading, spacing: 0) {
                  Cover(file: file).overlay(alignment: .topLeading) {
                    if file == v.path {
                      Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(.white)
                        .frame(width: 26, height: 26).background(
                          Color(red: 0.03, green: 0.30, blue: 0.68), in: Circle()
                        ).overlay(Circle().stroke(.white.opacity(0.83), lineWidth: 1))
                        .padding(8)
                    }
                  }
                  Text(title(file).replacingOccurrences(of: "【哲风壁纸】", with: "")).font(.headline)
                    .foregroundStyle(Color.primary).lineLimit(1).truncationMode(.middle).padding(12)
                }.background(card).clipShape(RoundedRectangle(cornerRadius: 17)).overlay(
                  RoundedRectangle(cornerRadius: 17).stroke(
                    file == v.path ? Color.blue : Color.clear, lineWidth: 2))
              }.help(file).contextMenu {
                Button("重新定位视频…") { o.locate(file, v) }
                Button("从库中移除，保留原文件") { o.remove(file) }
              }
              Button {
                withAnimation(reduce ? nil : .snappy(duration: 0.2)) { o.star(file) }
              } label: {
                Image(systemName: o.favorites.contains(file) ? "heart.fill" : "heart")
                  .foregroundStyle(
                    o.favorites.contains(file)
                      ? (scheme == .dark
                        ? Color(red: 1, green: 0.53, blue: 0.68)
                        : Color(red: 0.65, green: 0.03, blue: 0.2)) : Color.primary
                  ).frame(
                    width: 26, height: 26
                  ).background(card.opacity(0.92), in: Circle()).glassEffect(
                    .regular.interactive(), in: .circle)
              }.help("收藏或取消收藏").padding(.top, 8).padding(.trailing, 42)
              Button {
                o.remove(file)
              } label: {
                Image(systemName: "minus").font(.caption.bold()).frame(width: 26, height: 26)
                  .background(card.opacity(0.92), in: Circle())
                  .glassEffect(.regular.interactive(), in: .circle)
              }.help("从库中移除，保留原文件").padding(8)
            }
          }
        }.padding(4).frame(width: gridWidth)
      }
    }.safeAreaInset(edge: .bottom) {
      if let file = o.removed {
        HStack {
          Text("已从库中移除，原视频已保留").font(.callout)
          Spacer()
          Button("撤销") { o.undo(file) }.foregroundStyle(accentInk)
        }.padding(14).glassEffect().padding(6)
      }
    }
  }

  func appearanceSettings(_ v: Desk) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      Label("外观", systemImage: "circle.lefthalf.filled").font(.headline)
      VStack(alignment: .leading, spacing: 13) {
        HStack {
          Label("应用外观", systemImage: "macwindow").font(.system(size: 14, weight: .medium))
          Spacer()
          Picker("应用外观", selection: $o.panelTheme) {
            Text("跟随系统").tag(0)
            Text("浅色").tag(1)
            Text("深色").tag(2)
          }.labelsHidden().pickerStyle(.segmented).frame(width: 244)
        }
        Divider()
        HStack(alignment: .center, spacing: 12) {
          VStack(alignment: .leading, spacing: 4) {
            Text("随壁纸切换系统深浅色").font(.system(size: 14, weight: .medium))
            Text("换片时按画面亮度调整整个 Mac 的外观。首次使用可能需要授权。")
              .font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(
                horizontal: false, vertical: true)
            if o.appearanceSync.enabled && o.appearanceSync.status != "关闭" {
              Text(o.appearanceSync.status).font(.callout).foregroundStyle(.secondary)
            }
          }
          Spacer()
          Toggle(
            "随壁纸切换系统深浅色",
            isOn: Binding(
              get: { o.appearanceSync.enabled },
              set: { o.appearanceSync.setEnabled($0, desk: o.primaryDesk) }
            )
          ).labelsHidden().toggleStyle(FluidSwitch())
        }
        Divider()
        Button {
          withAnimation(reduce ? nil : .easeInOut(duration: 0.18)) {
            o.showBackdropAdvanced.toggle()
          }
        } label: {
          HStack {
            Text("高级维护").font(.system(size: 13, weight: .medium))
            Spacer()
            Image(systemName: "chevron.down").font(.caption.bold())
              .rotationEffect(.degrees(o.showBackdropAdvanced ? 180 : 0)).foregroundStyle(
                .secondary)
          }.contentShape(Rectangle())
        }.accessibilityValue(o.showBackdropAdvanced ? "已展开" : "已收起")
        if o.showBackdropAdvanced {
          VStack(spacing: 10) {
            HStack {
              Text("菜单栏异常时手动刷新")
              Spacer()
              Button("重新同步") { v.base.forceFollow(v) }.buttonStyle(.glass)
                .disabled(v.path.isEmpty || v.base.isApplying)
            }
            HStack {
              Text("停止同步，恢复原墙纸")
              Spacer()
              Button("恢复原图") { v.base.disableAutomatic(v.screen) }.buttonStyle(.glass)
                .disabled(!v.base.enabled && !v.base.isManaged(on: v.screen))
            }
            HStack {
              Text("备用原墙纸")
              Spacer()
              Button("选择图片…") { v.base.chooseOriginal() }.buttonStyle(.glass)
                .disabled(v.base.isApplying)
            }
            HStack {
              Text("多个桌面空间")
              Spacer()
              Button("系统墙纸设置 ↗") {
                NSWorkspace.shared.open(
                  URL(string: "x-apple.systempreferences:com.apple.Wallpaper-Settings.extension")!)
              }.buttonStyle(.glass)
            }
          }.font(.callout).padding(.top, 3)
        }
      }.padding(15).background(card, in: RoundedRectangle(cornerRadius: 16))
    }
  }
  func rotation(_ v: Desk) -> some View {
    HStack {
      Label("自动轮换", systemImage: "arrow.triangle.2.circlepath")
      Picker(
        "",
        selection: Binding(
          get: { d.integer(forKey: v.id + "period") },
          set: {
            d.set($0, forKey: v.id + "period")
            v.lastChange = Date()
            o.refresh()
          })
      ) {
        ForEach([0, 5, 15, 30, 60, 180], id: \.self) { n in
          Text(n == 0 ? "关闭" : "每 " + String(n) + " 分钟").tag(n)
        }
      }.frame(width: 130).tint(accentInk)
      Spacer()
      Toggle(
        "仅轮换收藏",
        isOn: Binding(
          get: { d.bool(forKey: v.id + "onlyFav") },
          set: {
            d.set($0, forKey: v.id + "onlyFav")
            o.refresh()
          })
      ).toggleStyle(.checkbox)
    }.padding(15).background(card, in: RoundedRectangle(cornerRadius: 18))
  }

  var preferences: some View {
    VStack(alignment: .leading, spacing: 18) {
      Label("节能", systemImage: "leaf").font(.headline)
      VStack(alignment: .leading, spacing: 15) {
        option("桌面完全被遮挡时暂停", "hide")
        Divider()
        option("低电量模式下暂停", "low")
        Divider()
        option("使用电池时暂停", "battery")
      }.padding(20).background(card, in: RoundedRectangle(cornerRadius: 18))
      Label("启动", systemImage: "power").font(.headline)
      HStack {
        Text("登录时自动启动")
        Spacer()
        Toggle(
          "登录时自动启动",
          isOn: Binding(
            get: { SMAppService.mainApp.status == .enabled },
            set: { on in
              let service = SMAppService.mainApp
              do {
                if on {
                  if service.status != .requiresApproval { try service.register() }
                  if service.status == .requiresApproval {
                    SMAppService.openSystemSettingsLoginItems()
                  }
                } else {
                  try service.unregister()
                }
              } catch { displayError(error.localizedDescription) }
              o.refresh()
            })
        ).labelsHidden()
      }
      .padding(20).background(card, in: RoundedRectangle(cornerRadius: 18))
      Text("关闭窗口后壁纸继续运行。双击桌面上的「动态壁纸」可重新打开。").foregroundStyle(.secondary)
    }.toggleStyle(FluidSwitch())
  }
  func title(_ file: String) -> String {
    URL(fileURLWithPath: file).deletingPathExtension().lastPathComponent
  }
  func option(_ label: String, _ key: String) -> some View {
    HStack {
      Text(label)
      Spacer()
      Toggle(
        label,
        isOn: Binding(
          get: { d.bool(forKey: key) },
          set: {
            d.set($0, forKey: key)
            o.tick()
            o.refresh()
          })
      ).labelsHidden()
    }
  }
  func position(_ v: Desk) -> Int {
    if d.bool(forKey: v.id + "fit") { return 0 }
    let x = d.integer(forKey: v.id + "x")
    let y = d.integer(forKey: v.id + "y")
    return x < 0 ? 2 : x > 0 ? 3 : y > 0 ? 4 : y < 0 ? 5 : 1
  }
}
