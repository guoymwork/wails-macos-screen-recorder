# 🎬 macOS 录屏软件

基于 [Wails](https://wails.io) + ScreenCaptureKit 构建的 macOS 原生录屏工具。

![Platform](https://img.shields.io/badge/platform-macOS%2013%2B-blue)
![Go](https://img.shields.io/badge/Go-1.21%2B-00ADD8?logo=go)
![License](https://img.shields.io/badge/license-MIT-green)

## ✨ 功能特性

- 🖥️ **全屏录制** — 基于 ScreenCaptureKit，高效捕获屏幕内容
- ⏸️ **暂停/继续** — 录制过程中随时暂停和恢复
- 🎚️ **画质可选** — 支持三档码率：标清 (2.5 Mbps) / 高清 (6 Mbps) / 超清 (15 Mbps)
- 📁 **自动保存** — 录制文件自动保存到 `~/Movies/ScreenRecordings`
- 📋 **历史记录** — 内置录制列表，显示文件名、大小和时长
- 📂 **一键打开** — 快速打开输出文件夹
- 🎨 **原生 UI** — 简洁美观的中文界面
- 📦 **DMG 安装包** — 支持打包为 `.dmg` 分发安装

## 📸 界面预览

> 启动后在桌面顶部显示一个小巧的控制面板，点击按钮即可开始录制。

## 🚀 快速开始

### 环境要求

| 依赖 | 版本 |
|------|------|
| macOS | 13.0 (Ventura) 或更高 |
| Go | 1.21+ |
| Wails | v2 |
| Xcode Command Line Tools | 最新 |

### 安装依赖

```bash
# 安装 Go
brew install go

# 安装 Wails CLI
go install github.com/wailsapp/wails/v2/cmd/wails@latest

# 安装 Wails 系统依赖
wails doctor
```

### 克隆项目

```bash
git clone https://github.com/guoymwork/wails-macos-screen-recorder.git
cd wails-macos-screen-recorder
```

### 开发运行

```bash
wails dev
```

### 构建 & 打包 DMG

```bash
# 一键构建 + 签名 + DMG + 安装到 /Applications
./build.sh
```

构建完成后：
- 应用安装到 `/Applications/ScreenRecorder.app`
- DMG 文件生成在项目根目录：`ScreenRecorder.dmg`

## 📂 项目结构

```
wails-macos/
├── main.go                          # Wails 入口
├── app.go                           # Go 应用逻辑（Start/Stop/Status）
├── wails.json                       # Wails 配置
├── build.sh                         # 构建 & 打包脚本
├── icon.png                         # 应用图标源文件 (1024×1024)
├── icon.icns                        # macOS 图标集
├── build/
│   ├── appicon.png                  # Wails 默认图标
│   └── darwin/
│       ├── Info.plist               # macOS 应用配置
│       └── Info.dev.plist           # 开发环境配置
├── frontend/
│   ├── index.html                   # 前端 UI（HTML/CSS/JS 一体）
│   └── src/
│       ├── main.js                  # 前端逻辑
│       └── style.css                # 样式
├── internal/
│   └── recorder/
│       ├── recorder.go              # Go→C 桥接层
│       ├── recorder.h               # C 头文件
│       └── recorder.m               # Objective-C 录屏核心实现
├── go.mod
└── go.sum
```

## 🏗️ 技术架构

```
┌─────────────┐     ┌──────────────┐     ┌─────────────────┐
│  前端 UI     │────▶│  Wails (Go)  │────▶│  ObjC 录屏引擎   │
│  HTML/JS/CSS │◀────│  app.go      │◀────│  recorder.m      │
└─────────────┘     └──────────────┘     └─────────────────┘
     WebView            Go RPC           ScreenCaptureKit
                                              │
                                              ▼
                                       ┌─────────────┐
                                       │ AVAssetWriter│
                                       │   MP4 输出    │
                                       └─────────────┘
```

**核心流程：**
1. 前端通过 Wails 绑定调用 Go 方法
2. Go 通过 CGo 调用 Objective-C 录屏引擎
3. 使用 `SCStream` 捕获屏幕帧
4. 通过 `AVAssetWriter` 编码为 H.264 MP4
5. 文件保存到 `~/Movies/ScreenRecordings/`

## 🔐 权限说明

首次运行时，macOS 会请求**屏幕录制权限**。请在「系统设置 → 隐私与安全性 → 屏幕录制」中允许本应用。

如果遇到权限问题，可以尝试重置：
```bash
tccutil reset ScreenCapture
```

## 📦 下载安装

前往 [Releases](https://github.com/guoymwork/wails-macos-screen-recorder/releases) 页面下载最新的 `ScreenRecorder.dmg` 安装包。

双击 DMG → 拖动到 Applications 文件夹即可完成安装。

## 🛠️ 开发调试

```bash
# 开发模式（热重载）
wails dev

# 仅构建（不打包）
wails build

# 完整构建 + DMG
./build.sh
```

## 📄 License

MIT License
