# InkWall for macOS

InkWall plays local videos behind desktop icons using SwiftUI, AppKit and AVFoundation. The interface is in Simplified Chinese. No account, bundled videos or remote library are required.

## Install and use

The [release build](https://github.com/CRonnie7/InkWall/releases/latest) requires Apple Silicon and macOS 27.3 or later. Tested on macOS 27.3.1. It is ad hoc signed and has no Developer ID signature or Apple notarization. If macOS blocks the download, review and build the source locally with Apple developer tools.

```bash
git clone https://github.com/CRonnie7/InkWall.git
cd InkWall
bash build.sh
open "build/动态壁纸.app"
```

Use ⌘O to import a local movie you have permission to use. Try H.264 MP4 first. ⌘1 opens playback controls, ⌘2 opens the library and ⌘3 opens settings. Close the window to keep playing. There is no Dock or menu bar icon. Reopen the app to access controls. Use the power button at the bottom of the sidebar to quit and attempt to restore your original wallpaper.

## Privacy and system integration

InkWall stores media paths and preferences locally. Removing a library item leaves the source file intact. By default it sets a matching still as the system desktop picture and briefly exposes it for menu bar contrast. JPEG files may remain under `~/Library/Application Support/InkWall/Frames`. The system may show stills during Spaces transitions or on the lock screen. InkWall does not install a screen saver or play video on the lock screen. Keep the original desktop picture available. Settings → 高级维护 offers restore and resync controls. Recovery after force quit or on independent Spaces may require manual intervention.

The optional appearance feature controls system light and dark mode via System Events and may require Automation permission. Turning it off leaves the current macOS appearance unchanged. The app window also has an independent theme selector.

[GPLv3](../LICENSE) · [Credits](../NOTICE.md) · [中文](../README.md)
