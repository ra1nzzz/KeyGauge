# KeyGauge · 键盘电量

A small native macOS menu bar app for Bluetooth keyboard battery levels. Built with Objective-C, AppKit and IOKit. No third-party dependencies.

在菜单栏显示蓝牙键盘图标和剩余电量。点击图标可以查看设备名、连接状态和上次检查时间，也可以立即刷新、设置登录时启动或退出。

## 构建与运行

需要 macOS 13 或更高版本，以及 Xcode 或 Xcode Command Line Tools。在仓库根目录运行以下命令。

```sh
bash build.sh
open ./键盘电量.app
```

构建脚本会先运行测试，再为当前 Mac 的架构编译应用并进行本地签名。你可以将生成的应用移入「应用程序」后再启动。应用只在菜单栏显示。

## 调整位置

首次运行时，应用会请求靠右显示，具体位置取决于 macOS 版本、菜单栏空间和现有排列。要手动调整，请先按住 ⌘ Command 键，再拖动键盘图标到系统电池图标旁，松开鼠标后再松开 ⌘。位置由 macOS 管理。

## 电量从哪里来

- 通过 IOKit 识别已连接的蓝牙键盘，用设备名匹配 `pmset -g accps` 中的配件电量。
- 同时连接多把键盘时，显示第一把能唯一匹配电量记录的键盘。部分键盘不向 macOS 报告电量。未连接、同名无法区分或缺少读数时显示横线。
- 每分钟检查一次，设备变化、唤醒和打开菜单时也会刷新。电量降至 20% 或以下时提示。读数更新速度取决于键盘和系统。
- 应用不联网，不读取按键内容。测试结束会在本机终端显示检测到的键盘名称与电量。

## Build and use

On macOS 13 or later, install the Xcode Command Line Tools and run the commands above. Hold Command and drag the keyboard icon next to the system battery. KeyGauge shows a dash when no unique battery reading is available. The app runs locally without collecting keystrokes or sending data over the network.
