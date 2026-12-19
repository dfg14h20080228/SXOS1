# SXOS1 · ARM64 版（支持骁龙 / 天玑 处理器）

张师傅，这一版是给**手机芯片**准备的：骁龙（高通）和天玑（联发科）用的都是 **ARMv8-A 64 位（ARM64 / aarch64）** 架构，
所以 SXOS1 的内核从 x86 重写/移植到了 ARM64。源码里没有任何 x86 指令，跑的就是手机那颗 CPU 的指令集。

## 这一版真跑起来了什么（都可复现）

| 项 | 状态 | 证据 |
|---|---|---|
| ARM64 内核启动 | ✅ 实跑 | 串口输出 `[SXOS1] ARM64 kernel booting...` |
| 开机画面「一条龙」 | ✅ 实跑 | `shots/arm_boot.png`（1:1 由内核逐像素画出来的） |
| 桌面 + 12 个应用图标 + 中文字 | ✅ 实跑 | `shots/arm_home.png`，标题写着 `ARM64核`，底部 `骁龙 天玑` |
| 中文字库 | ✅ 内核内置点阵 | `src/glyphs.h`（984 KB，含「骁龙天玑架构芯片平台核心适配…」等字） |
| 龙图 | ✅ 内核内置 RGBA | `assets/dragon.rgba`（368×400，逐像素 alpha 混合） |

## 跑起来

```bash
bash build.sh          # 交叉编译（aarch64-linux-gnu-gcc）
bash run.sh            # QEMU 模拟 ARM64 机器启动（没有屏幕时用下面方式取画面）
```

跑完会在当前目录生成 `shot_boot.ppm` / `shot_home.ppm`（内核通过半主机把帧缓冲原样落盘，再用 PIL 转 PNG 就是 `shots/` 里那两张）。

## 技术说明（不吹牛的部分）

1. **为什么用 QEMU**：这台云主机没有 ARM 芯片，用 `qemu-system-aarch64 -M virt -cpu cortex-a57` 模拟一台 ARMv8-A 机器，
   内核代码、指令集、启动流程跟手机是同一套。换成真机，缺的是引导链（bootloader）和设备驱动。
2. **显示这块的坑**：QEMU 6.2 的 `virt` 机器上 fw_cfg 的 DMA 通道在这台主机上不工作（`dma rc=2` 超时，legacy 端口能读到 11 个文件条目），
   所以 ramfb 配置写不进去、拿不到显存。解决办法：内核自己在内存里开 1024×768 帧缓冲渲染，再用 ARM 半主机（semihosting）把画面原样写到主机文件，
   转成 PNG。**画面上每一个像素都是这个 ARM64 内核算出来的**，不是叠图。
3. **真机刷机还差什么**（老实说）：零售手机 bootloader 上锁 + 签名校验，自写内核没法直接刷；
   真要走真机，必须基于 AOSP/GKI + 厂商 BSP 做 ROM（需要具体机型、解锁 BL）。
   现在这版的意义是：**SXOS1 的内核地基已经在 ARM64 上跑通了，能画开机龙、能出桌面**。
4. **三生态**：安卓 APK 走 Android 运行时（`SXOS1-compat` 包里已验证 Android 9 + 装 APK 流程）；
   Windows 的 exe 走 Wine（已实测 PuTTY 跑起来）；iOS 的 ipa 在非苹果硬件上无合法路径，只能退化成网页应用（PWA）。

## 文件

```
src/start.S       EL1 启动汇编：256KB 栈、关中断、跳 kmain
src/main.c        PL011 串口 / PL031 RTC / fw_cfg / ramfb / 内存帧缓冲 / 绘图 / 龙 / 中文字 / 半主机落盘
src/glyphs.h      中文点阵字库（构建期用 Noto Sans CJK 预渲染）
src/link.ld       加载地址 0x40080000
assets/dragon.rgba 龙图 RGBA 裸数据
build.sh          交叉编译脚本
run.sh            启动脚本
out/SXOS1-arm64.elf  产物（约 1 MB，可被 QEMU -kernel 直接加载）
shots/            arm_boot.png / arm_home.png（内核真实渲染）
```
