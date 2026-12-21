# Frostlet ❄

**[点开玩 · 电脑和手机](https://zhoubingchuan.github.io/Frostlet/)**　·　**[下载 Mac 版](https://github.com/zhoubingchuan/Frostlet/raw/refs/heads/main/Frostlet.zip)**

把鼠标沿着窗沿扫过去。雪会掉下来，过一会儿又积起来。那只举着「DON’T TOUCH」的小幽灵，碰一下试试？

[![Frostlet 网页版，雪夜里的日历和时钟](preview.png)](https://zhoubingchuan.github.io/Frostlet/)

## 网页里玩

拖动时钟和日历，试试扫雪、关窗和召唤幽灵。手机可以用手指操作。拍视频时点「净屏」或按 H，再点一下空白处或按 H 恢复。网页只在浏览器里模拟窗口。

## 让雪落在 Mac 的真实窗口上

1. 下载上方的 **Frostlet.zip**，解压后打开 **Frostlet.app**。支持 macOS 13 或更新版本，包含 Apple 芯片和 Intel 两种架构。
2. 第一次启动会弹出一只可以拖动的时钟。把任意普通窗口往下拖一点，在上方给幽灵留出约 150 像素。把鼠标移过积雪，或者最小化窗口，看看雪怎么掉下来。
3. 点菜单栏的 **雪花** 就能调雪量、关闭彩灯、切换雪夜背景、重新铺雪或退出。关掉时钟后，桌面飘雪仍在运行。退出时临时背景一起消失。

此版本只做了本地签名，未经 Apple 公证。macOS 可能拦截从网络下载的应用。可以留在网页版，也可以审阅代码后自行编译。了解系统提示请看 [Apple 的说明](https://support.apple.com/zh-cn/guide/mac-help/mh40616/mac)。

下载包的 SHA-256 为 `f1d667b7399dd3c126392bb956805678d9a25228f463eee9883a03cdc8e24e76`。

## 隐私和兼容性

程序在本地根据可见窗口的编号、范围、层次和鼠标位置计算积雪，不抓取屏幕像素、不记录键盘输入，也不联网。飘雪层允许鼠标点击穿过。部分全屏窗口、悬浮面板、紧贴屏幕顶部的窗口可能看不到积雪或幽灵。使用其他壁纸工具时可以关掉「雪夜背景」。

## 本地构建

安装 Xcode 或其命令行工具后，在项目目录运行以下命令。

```sh
bash build.sh
open build/Frostlet.app
```

`Weather.swift` 管理粒子、积雪和幽灵。`Desktop.swift` 负责获取窗口位置、绘制透明图层和桌面时钟。`main.swift` 负责菜单和更新循环。网页使用原生 Canvas，直接打开 `index.html` 就能运行。
