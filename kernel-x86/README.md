# SXOS1 —— 自己写的手机界面系统（开机一条神龙）

一个**从零写起、真能启动**的手机系统：没有 Linux、没有 Android、没有 libc，整个系统就是 `src/kernel.c` 一个 C 文件加 40 行引导汇编，直接往显存里画。

![开机](shots/00_boot.png)
![锁屏](shots/01_lockscreen.png)
![桌面](shots/02_home.png)

## 开机画面

一上电，GRUB 把内核装进内存、切成 1024×768×32 位色，内核第一件事就是画开机画面：

1. 黑屏中央的神龙**由暗到亮淡入**（逐帧透明度混合，16 级）
2. 龙下面浮出系统名 `SXOS1` 和「正在启动」
3. 金色进度条走满，进入锁屏

龙不是手绘的代码图形，是一张 368×400 的 RGBA 贴图，构建时用 `objcopy -I binary` 变成一个目标文件链进内核（在只读段里，运行时零拷贝），内核用逐像素 alpha 混合贴到帧缓冲上。

## 它真的是一个操作系统

| 层次 | 这里是怎么做的 |
|---|---|
| 引导 | GRUB 按 Multiboot 规范加载 ELF，切到 1024×768×32 线性帧缓冲后跳进来 |
| 内核 | 32 位保护模式，`-ffreestanding -nostdlib`，自己实现 `memset/memcpy`，一行不依赖标准库 |
| 显卡 | 直接写帧缓冲，圆角矩形、渐变、抗锯齿文字混色全部手写 |
| 图片 | 构建期 RGBA 裸数据 → `objcopy` → `.o`，链接进内核，运行时 alpha 混合 |
| 字 | 中文没有字体引擎可用，构建时用 Noto Sans CJK 把要用的字预渲染成点阵，烘进 `glyphs.h` |
| 时钟 | 直读 CMOS RTC（0x70/0x71），BCD 解码，星期用 Zeller 公式现算（BIOS 的星期寄存器返回 0，不可用） |
| 输入 | PS/2 鼠标：向 8042 控制器发 0xD4/0xF4 初始化，轮询 0x64 状态口收 3 字节包，转成"触摸点" |
| 交互 | 每次绘制时登记点击区域（命中矩形 + 动作号），点击落在哪个矩形就切哪个界面 |
| 界面 | 开机动画 / 锁屏 / 桌面 12 个应用 / 电话拨号盘 / 短信列表 / 设置列表 / 其他应用占位页 |
| 体积 | ISO **1.5 MB**，其中 576 KB 是那条龙 |

## 怎么跑

**Linux**
```bash
sudo apt install qemu-system-x86 nasm gcc-multilib grub-pc-bin xorriso python3-pil fonts-noto-cjk
bash build.sh          # 出 out/SXOS1.iso
./run.sh               # 直接看
```

**Windows**
1. 装 QEMU：https://qemu.weilnetz.de/w64/
2. 把 `run.bat` 里的路径改成你的 `qemu-system-i386.exe`
3. 双击 `run.bat`

**真实机器**
`sudo dd if=out/SXOS1.iso of=/dev/sdX bs=4M` 写到 U 盘，从 U 盘启动。只有 BIOS/CSM 引导，纯 UEFI 的机器要开兼容模式。

镜像里已经包含编译好的 `out/SXOS1.iso`，只跑不编译的话，装个 QEMU 就够。

## 关于「兼容安卓、兼容苹果、兼容 Windows10」

**三家原生软件同时跑在同一个系统上，这件事在技术上不成立**，不是难，是不可能的。三家的可执行文件格式、系统调用、图形与安全模型完全互斥：

| 生态 | 文件形态 | 能不能在这里跑 | 真实可行的做法 |
|---|---|---|---|
| 安卓 | `.apk`（DEX + ART 运行时 + Binder/AIDL + HAL） | **能** | 换底座：不是自写内核，而是 AOSP/Android-x86 打底，再挂自己的桌面外壳（SXOS1 的 UI 层做成 Launcher + SystemUI 替换） |
| Windows | `.exe`（PE + Win32 API + DirectX） | **有条件能** | x86 上跑 Wine/Proton，绝大多数老软件和游戏可用；缺的是驱动级、反作弊、.NET 新版的部分场景 |
| 苹果 | `.ipa`（ARM64 Mach-O + 苹果私有框架 + 强制代码签名 + FairPlay） | **不能** | 没有非苹果硬件上的合法运行路径。工程上唯一替代是 PWA / 网页应用，不是原生 iOS 程序 |

也就是说，市面上一台设备同时吃三家的说法，能兑现的只有：**安卓原生 + Windows 靠 Wine 兼容层 + iOS 用网页应用代替**。任何宣称能跑 iOS 原生 App 的国产「兼容系统」，实际都是网页套壳或远程串流。

### 如果真要做成产品，SXOS1 应该是这个形状

```
┌─────────────────────────────────────────┐
│  SXOS1 桌面外壳（自己的 Launcher/设置/商店）│  ← 现在这个自写内核能独立验证的部分
├─────────────────────────────────────────┤
│  安卓运行时  │  Wine/Proton  │  PWA 容器  │
│  (AOSP 容器) │  (Win32 API)  │  (WebView) │
├─────────────────────────────────────────┤
│      Linux 内核 + 图形栈（Wayland/GBM）    │
├─────────────────────────────────────────┤
│              硬件 / BSP                    │
└─────────────────────────────────────────┘
```

- 安卓应用：AOSP 的 ART 运行时直接跑 APK，兼容性最好（这条路是现成的，Android-x86 / Waydroid 都是这么做的）
- Windows 程序：Wine 9 以上，加 DXVK/VKD3D 跑图形；ARM 设备上还要 Box64 做指令翻译
- 苹果应用：只保留「加桌面书签、当网页应用用」这一条

这个自写内核的版本，价值在于**验证外壳**：开机动画、桌面、交互、品牌全部可控、1.5 MB、启动 5 秒内。真做产品时它是最上层那件壳，底座换成 Linux + AOSP + Wine。

## 目录

```
src/boot.asm      GRUB multiboot 头 + 进保护模式 + 开帧缓冲
src/kernel.c      全部内核与界面代码
src/glyphs.h      构建时生成的中文字模（别手改）
src/link.ld       链接脚本
tools/genfont.py  字模生成器（要加中文字就往 CORPUS 里加）
assets/dragon.*   开机神龙贴图（PNG 和 RGBA 裸数据）
iso/boot/grub/    grub.cfg
build.sh          一键构建
run.sh / run.bat  Linux / Windows 启动脚本
```

## 已知限制

- 只有 BIOS 引导，无 UEFI 原生支持
- 鼠标点击偶发丢包（PS/2 控制器缓冲溢出），点两下即可
- 应用里只有电话、短信、设置是真的，其余是占位页
- 没有文件系统、没有网络、没有多任务，单线程事件循环

MIT License
