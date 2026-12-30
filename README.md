<div align="center">
  <img src="docs/icon.png" width="112" alt="InkWall">
  <h1>InkWall · 动态壁纸</h1>
  <p>把本地视频放在 Mac 桌面图标下。关掉窗口，壁纸继续播放。</p>
  <p>Apple Silicon · macOS 27.3+ · SwiftUI + AppKit + AVFoundation · GPLv3</p>
  <a href="https://github.com/CRonnie7/InkWall/releases/latest">下载 / Releases</a> · <a href="docs/English.md">English</a> · <a href="CHANGELOG.md">更新记录</a>
</div>

## 第一次使用

下载 Release 中的应用 ZIP，解压后打开「动态壁纸」。也可以用下面的命令从源码构建。应用没有内置视频，首次使用时请导入自己有权使用的本地 MP4 或 MOV 文件。

1. 在「概览」点「导入」，或将视频拖到应用图标。建议先试用 H.264 视频。
2. 在「壁纸库」选择缩略图。可搜索、收藏、随机切换，右键可重新定位移动过的文件。移除条目会保留原视频。
3. 关闭窗口后，应用留在后台，菜单栏和 Dock 不显示图标。再次双击应用即可打开控制窗口。要停止播放并尝试恢复原壁纸，点侧栏的「退出并恢复桌面」。

**下载前请注意**　当前二进制面向 Apple 芯片，最低 macOS 27.3，使用本地临时签名，未经 Developer ID 签名和 Apple 公证。macOS 可能阻止打开下载的应用。如遇此情况，建议检查源码并在本机构建。界面语言为简体中文。

## 功能

- 静音循环，支持 0.25× 到 2× 播放、画面裁切、独立显示器选择和保存当前帧。
- 定时轮换全部视频或仅轮换收藏。可按桌面遮挡、低电量模式和电池供电情况暂停。
- 应用窗口可跟随系统或固定为浅色、深色。可选的外观联动会根据视频亮度调整整个 Mac 的外观，默认关闭。启用后可能要求授权控制「系统事件」，关闭后保留当前系统外观。
- ⌘1、⌘2、⌘3 切换页面，⌘O 导入，概览页 ⌘R 随机播放，壁纸库 ⌘F 搜索。

## 系统壁纸与隐私

应用在本机保存视频路径、收藏和设置，不上传视频。为使菜单栏配色更接近视频，默认会将匹配静帧设为系统桌面背景，并短暂露出约 2.2 秒。静帧保存在 `~/Library/Application Support/InkWall/Frames`，退出后文件可能保留。系统可能在空间切换或锁屏时显示底图，请留意所选画面的隐私。应用不会主动设置屏保或播放锁屏视频。

在「设置 → 高级维护」可以重新同步、停止同步并恢复原图，或选择备用图片。请保留原始壁纸。强制退出、原图移动、多显示器或独立空间下可能需要手动恢复。删除应用前建议先正常退出。

## 从源码构建

需要 macOS 图形会话和带有 Swift、macOS SDK 的 Apple 开发工具。已在 Apple 芯片和 macOS 27.3.1 上验证。

```bash
git clone https://github.com/CRonnie7/InkWall.git
cd InkWall
bash build.sh
open "build/动态壁纸.app"
```

构建脚本在本机生成图标、编译和签名。运行界面自检前先退出其他实例，在项目目录执行以下命令。

```bash
"build/动态壁纸.app/Contents/MacOS/Ink" --test
```

自检会短暂显示窗口，检查两种主题下的页面布局、滑块运动、亮度分类和窗口重开。如有已选视频，也会检查播放器出画。自检不写入系统底图。未全面验证多显示器、独立桌面空间及其他系统版本。

## 授权与致谢

InkWall 依据 [GNU GPL 第 3 版](LICENSE) 发布。交互设计参考 [FlClash](https://github.com/chen08209/FlClash) 及 [Prism UI 的分段控件](https://github.com/chen08209/prism_ui/blob/c661c8040033daac613f12e8bedae0f4d061e69f/lib/segmented_control.dart)。详见[来源说明](NOTICE.md)。仓库和应用均不含壁纸媒体。
