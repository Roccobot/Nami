
<p align="center">
<h1 align="center">Nami</h1>
<h3 align="center">Waterfall-style Image Viewer for macOS<br><br><a href="https://roccobot.github.io/Nami/">Website</a> · <a href="./README_zh.md">[中文说明]</a></h3>
</p>

[![](https://img.shields.io/github/release/Roccobot/Nami.svg?color=blue)](https://github.com/Roccobot/Nami/releases/latest "GitHub release") [![](https://img.shields.io/github/downloads/Roccobot/Nami/total?color=blue)](https://github.com/Roccobot/Nami/releases/latest "GitHub downloads") ![GitHub License](https://img.shields.io/github/license/Roccobot/Nami?color=blue)

Nami is a fork of [FlowVision](https://github.com/netdcy/FlowVision) by netdcy.

## Screenshots

### Light Mode
![preview](https://roccobot.github.io/Nami/images/hero-light-en.webp)

### Dark Mode
![preview](https://roccobot.github.io/Nami/images/hero-dark-en.webp)

## Features:
 - Adaptive layout mode, light/dark mode
 - Convenient file management (similar to Finder)
 - Right-click gestures, quickly find the previous/next folder with images/videos
 - Performance optimizations for directories with a large number of images
 - High-quality scaling (reduces moiré and other issues)
 - Support for video playback
 - Support for HDR display
 - Recursive mode

## Installation and Usage

### System Requirements

 - macOS 12 or later

### Privacy and Security

 - Open source
 - No Internet connection

### Download

Download the latest version from the [website](https://roccobot.github.io/Nami/) or from [Releases](https://github.com/Roccobot/Nami/releases/latest). The app is signed with a Developer ID and notarized by Apple: unzip it and move `Nami.app` to the Applications folder.

## Instructions:
### In Image View:
 - Double-click to open/close the image
 - Hold down the right/left mouse button and scroll the wheel to zoom
 - Hold down the middle mouse button and drag to move the window
 - Long press the left mouse button to switch to 100% zoom
 - Long press the right mouse button to fit the image to the view
### Right-Click Gestures:
 - Right/Left: Switch to the next/previous folder with images/videos (logically equivalent to the next folder when sorting all folders on the disk)
 - Up: Switch to the parent directory
 - Down: Return to the previous directory
 - Up-Right: Switch to the next folder with images at the same level as the current folder
 - Down-Right: Close the tab/window
### Keyboard Shortcuts:
 - W: Same as the right-click gesture Up
 - A/D: Same as the right-click gesture Left/Right
 - S: Same as the right-click gesture Down

## Build

### Environment

Xcode 15.2+

### Libraries

 - https://github.com/arthenica/ffmpeg-kit
 - https://github.com/attaswift/BTree
 - https://github.com/sindresorhus/Settings

### Steps

1. Clone the source code of the project and libraries.
2. For ffmpeg-kit, it need to be built to binary first. If you want to save time, you can directly download its pre-built binary, named like `ffmpeg-kit-full-gpl-6.0-macos-xcframework.zip` (not LTS version). Unzip it, then execute this in terminal to remove its quarantine attribute:

    ```
    sudo xattr -rd com.apple.quarantine ./ffmpeg-kit-full-gpl-6.0-macos-xcframework
    ```
    
    (Due to the project being discontinued and copyright reasons, the prebuilt binaries have been removed. Here is a [backup](https://github.com/netdcy/ffmpeg-kit/releases/download/v6.0/ffmpeg-kit-full-gpl-6.0-macos-xcframework.zip) of original file.)

3. Organize the directory structure as shown below:

    ```
    ├── Nami
    │   ├── FlowVision.xcodeproj
    │   └── FlowVision
    │       └── Sources
    ├── ffmpeg-kit-build
    │   └── bundle-apple-xcframework-macos
    │       ├── ffmpegkit.xcframework
    │       └── ...
    ├── BTree
    │   ├── Package.swift
    │   └── Sources
    └── Settings
        ├── Package.swift
        └── Sources
    ```

4. Open `FlowVision.xcodeproj` by Xcode, click 'Product' -> 'Build For' -> 'Profiling' in menu bar.
5. Then 'Product' -> 'Show Build Folder in Finder', and you will find the app is at `Products/Release/Nami.app`.

`scripts/release.sh` builds the signed and notarized zip for a release.

## Donate

Nami is built on the work of netdcy, the developer of FlowVision. If you find it helpful, you can support them.

[!["Buy Me A Coffee"](https://www.buymeacoffee.com/assets/img/custom_images/orange_img.png)](https://buymeacoffee.com/netdcyn)

<img src="https://flowvision.app/donate.jpg" alt="WeChat Donate" width="350"/>

## License

This project is licensed under the GPL License, like FlowVision. See the [LICENSE](https://github.com/Roccobot/Nami/blob/main/LICENSE) file for the full license text.

