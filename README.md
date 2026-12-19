# SXOS1 手机系统

一个**从零自己写的手机系统**：自制 x86 / ARM64 内核 + 安卓系统层（金龙开机 + SXOS1 品牌 + Winlator）+ 一键安装 APK。

> 系统层 v2.1 起自带一套**保守性能调优**（I/O 预读、内存参数、日志降噪、动画 0.5x，可一键关闭）；刷机脚本 v3 修了刷 GSI 最常见的卡开机 logo 问题（AVB 未关）和分块刷写。详见 [docs/性能优化.md](docs/性能优化.md) 与 [docs/Winlator性能设置.md](docs/Winlator性能设置.md)。

> 作者：张师傅 · 杨凌同城水电维修
> 说明：这不是 Linux 发行版打包，内核是自己写的（GRUB Multiboot 引导、32 位保护模式直接操纵帧缓冲；ARM64 版走 EL1 + PL011 + 半主机落盘）。

---

## 这套东西能干什么

| 形态 | 跑在哪 | 效果 |
|---|---|---|
| `SXOS1.iso` | 电脑 / 虚拟机（x86） | 开机金龙动画 → 锁屏 → 12 应用桌面，能跑起来看到画面 |
| `SXOS1-arm64.elf` | ARM64（骁龙 / 天玑同架构） | 同样渲染开机画面与桌面 |
| `SXOS1 系统层`（Magisk 模块） | 安卓手机（需 root） | 安卓里出现金龙开机、型号变 SXOS1、多一个跑 Windows 程序的 Winlator |
| `SXOS1 安装助手.apk` | 安卓手机 | 自动检测 + 一键装模块 / 一键还原 / 检查更新 |
| 完整刷机包 | 安卓手机 + 电脑 | 刷 GSI 安卓底座 + 系统层，一条命令 |

---

## 目录结构

```
kernel-x86/        x86 自写内核（GRUB Multiboot，32 位保护模式，直接写帧缓冲）
kernel-arm64/      ARM64 自写内核（EL1、PL011 串口、ramfb + 半主机落盘）
android-module/    安卓 Magisk 系统层模块（金龙开机 + build.prop 改名 + Winlator）
android-app/       SXOS1 安装助手 APK 源码（Java，无 AndroidX 依赖，手写 aapt2 构建链）
bootanimation-src/ 开机动画源帧 + desc.txt（1080×2400 / 30fps）
pc-scripts/        电脑端 .bat 一键刷机 / 机型检测脚本
docs/              原理、构建、刷机、边界说明
使用说明书.md      完整图文步骤：装、刷、还原、常见问题
```

---

> 📖 **第一次用先看 [使用说明书.md](使用说明书.md)** —— 按你的手机情况选路线，装、刷、还原、常见问题全在里面。

---

## 刷机包 v3 + 系统层 v2.1（这一版才真的能刷进去）

**刷机脚本 v3 改的六件事**

1. 刷前读电量，低于 25% 直接劝退（刷一半没电最伤）
2. 刷 vbmeta 时带 `--disable-verity --disable-verification`——GSI 卡在开机 logo 的**首要原因**就是 AVB 校验没过
3. `fastboot -S 64M` 分块刷写，避免大镜像报 `data too large` 或卡死
4. 自动删 `product_a` / `product` 逻辑分区，解决"空间不足刷不进"
5. 自动读 `current-slot`，A/B 机型不再刷错槽位
6. 失败按报错分因提示（未解锁 / 线材 / A-only 镜像 / 空间不足），不丢一句"失败了"就走

**系统层 v2.1 的性能调优**（只动运行时参数，卸载即还原）

| 层 | 做了什么 |
|---|---|
| 内存 | `vm.swappiness=100`、`vfs_cache_pressure=60`、脏页阈值压低 |
| 存储 | 块设备 `read_ahead_kb=1024` |
| 日志 | `kernel.printk` 只留警告、logd 缓冲 256K |
| 观感 | 三级动画缩放 0.5x（卸载自动还原 1.0） |
| 图形 | `debug.sf.latch_unsignaled=1`、界面强制硬件加速 |

关掉调优：`su -c "touch /data/adb/modules/sxos1system/no_tuning"` 后重启。
看生效情况：`su -c "cat /data/local/tmp/sxos1_tuning.log"`。

---

## 安装助手 v1.8.2 优化

- **安装前预检**：先看有没有网、存储够不够（不足直接告诉你差多少），不再白等一次失败
- **更新包校验**：下载完核对包名 + 版本号，下到网页、半截包、别人的包一律拦下并删除
- **更新源双保险**：主源（在线更新页）挂了自动切 GitHub 官方发布读版本
- **崩溃自动记日志**：写到 `Android/data/com.sxos1.tool/files/log/crash.txt`，出问题发我就能定位
- **深色状态栏/导航栏**统一成 App 底色，不再出现白条
- **内存判断更实**：≥6 GB 才提示“够跑 Winlator”，3-6 GB 明确说“够装系统层、跑 Win 偏紧”

---

## 安装助手 v1.8.1 修复

- 「检查更新」检测到新版却**看不到下载按钮**：更新按钮改为卡片里常驻，检测到新版即显示
- 版本号显示错误（卡片一直显示旧版本）：已修正为读取真实版本
- 系统层下载链改 `releases/latest/download/...`，以后发版只要资产同名就自动跟随最新

---

## 安装助手 v1.8 优化记录

- **体积**：477 KB → **149 KB**（开机龙图与图标改 WebP，画质不变）
- **下载源**：系统层改走 GitHub 官方发布为主源，原来豆包短链做自动备份，主源不通自动切换
- **稳定性**：修掉 su 输出管道可能读死锁的问题，加 25 秒超时（root 授权框一直不点不会卡死）
- **下载体验**：显示实时速度、剩余时间；续传按 Content-Range 精确核对总长
- **防半包**：下载完校验 zip 尾部 EOCD，半截文件不会再被拿去装
- **卸载**：标记卸载后不再直接重启，改为询问

---

## 快速开始

### 一、只想在电脑上看看这个系统长什么样

```bash
cd kernel-x86 && ./build.sh && ./run.sh      # 需要 nasm / gcc / qemu / grub-mkrescue
```

会生成 `out/SXOS1.iso` 并直接用 QEMU 启动。虚拟机里鼠标当触摸点。

### 二、手机上装（不用电脑）

1. 装 `SXOS1 安装助手.apk`
2. 打开自动检测 → 看结论
3. 有 root：点「装精简版（8 MB）」→ 重启 → 看到金龙
4. 不想要了：点「③ 一键还原」

### 三、编译 APK

```bash
cd android-app
./build.sh     # 需要 JDK 17 + Android build-tools 34 + platform android-33
```

产物 `SXOS1安装助手.apk`，签名用的是仓库外的自建 keystore（见 `docs/APK构建说明.md`）。

---

## 支持范围（别信口开河，这里是实话）

- **处理器**：ARM64 手机（高通骁龙、联发科天玑都是 ARM64）→ 支持。32 位老机 → 不支持。
- **苹果**：不支持，iOS 不允许装第三方系统，这是苹果的硬限制，任何软件都绕不过。
- **跑 Windows 程序**：靠 Winlator（Wine 9 + Box64 + WoW64），能跑不少 exe，但不是原生 Windows，吃内存（建议 6 GB 以上）。
- **"一家系统同时跑安卓和 Windows"**：技术上做不到"原生共存"，这套的做法是「安卓为底座 + Win 兼容层」，这也是所有同类方案唯一可行的路子。

## 风险与回滚

- 系统层走 Magisk 挂载，**不改系统分区**，卸载模块即完全还原。
- 刷 GSI 底座会清空数据，务必先备份；不满足条件（Treble / A/B / 解锁）别硬刷。
- 检测工具全程只读，跑错了没风险。

## 许可

GPL-3.0，见 `LICENSE`。（模块目录内沿用 Magisk 模块模板的 GPL-3 许可。）

---

## 直接下载

| 文件 | 地址 |
|---|---|
| 安装助手 APK（v1.8.2，153 KB） | https://github.com/dfg14h20080228/SXOS1/releases/latest/download/SXOS1.apk |
| 刷机脚本包 v3（10 KB，含两个 .bat 与文档） | https://github.com/dfg14h20080228/SXOS1/releases/latest/download/SXOS1-scripts-v3.zip |
| 系统层·精简版（8 MB，金龙开机+改名） | https://github.com/dfg14h20080228/SXOS1/releases/latest/download/SXOS1-lite-module.zip |
| 系统层·完整版（158 MB，含 Winlator） | https://github.com/dfg14h20080228/SXOS1/releases/latest/download/SXOS1-full-module.zip |
| 全部版本页 | https://github.com/dfg14h20080228/SXOS1/releases |
| 源码仓库 | https://github.com/dfg14h20080228/SXOS1 |

仓库内 `release/SXOS1安装助手-v1.8.2.apk` 也可直接点开下载；完整一键刷机包（1.1G，含 GSI 镜像）体积超出 GitHub 单文件限制，走网盘/本地分发。

## 自测与实测（2026-12-19）

电脑版 `kernel-x86` 已在 QEMU 里跑通并逐项点击验证，修掉 7 个真实缺陷（CPU 满载、鼠标拖动断流、连点、整屏重画、中文缺字、未定义行为等），
细节见 **[docs/自测报告.md](docs/自测报告.md)**，实拍图见 `docs/screenshots/`。

| 锁屏 | 桌面 |
| --- | --- |
| ![](docs/screenshots/lock.png) | ![](docs/screenshots/home.png) |

| 计算器（5+3=8） | 时钟 | 相册 | 设置 |
| --- | --- | --- | --- |
| ![](docs/screenshots/calc.png) | ![](docs/screenshots/clock.png) | ![](docs/screenshots/gal.png) | ![](docs/screenshots/set.png) |

## 发布规则：覆盖式更新（每次发版只留最新一套）

仓库只保留 **一个 latest 发布**，每次更新都按「同名先删、再传新的」覆盖，绝不堆旧文件。

```bash
# 把要发的产物放进一个目录，名字就用资产名，然后一条命令
bash publish.sh --dir /path/to/产物
```

`publish.sh` 会依次做四件事，任一步失败立刻停：

1. 拉出 release 现有资产，**凡与本地同名的先删掉**（这就是覆盖，不留两份）
2. 逐个上传，并校验远端字节数与本地一致
3. 需要改更新页时加 `--page ... --app-id ... --code 13 --ver 1.x.x --note "..."`，自动改标记、发布、轮询到 `finished`、校验线上标记
4. 打印线上最终资产清单

固定资产名（白名单，只有这些会被传）：

| 资产 | 内容 |
|---|---|
| `SXOS1.apk` | 安装助手（离线一体包：安卓系统层 + 电脑系统都在包里） |
| `SXOS1-lite-module.zip` | 安卓系统层精简版（8 MB） |
| `SXOS1-full-module.zip` | 安卓系统层完整版（含 Winlator，158 MB） |
| `SXOS1-phone-pc.zip` | 手机跑电脑系统脚本（Termux + QEMU） |
| `SXOS1-scripts-v4.zip` | 电脑端一键刷机/安装脚本 |
| `SXOS1.iso` | 电脑系统镜像（x86） |

APK 内置的下载地址全部走 `releases/latest/download/<资产名>`，所以**只要按这套名字覆盖，App 里所有入口永远指向最新版**，不需要改代码。

## 一条命令发版（以后每次更新都照这个来）

```bash
./make-release.sh --code 15 --ver 1.13.0 --note "这次改了什么"
```

它会连做六件事，任何一步失败立刻退出：

1. 把版本号写进 `MainActivity.java` / `AndroidManifest.xml` / `build.sh`
2. 重打模块 zip（lite / full / phone-pc / scripts）
3. 把模块、ISO、脚本塞进 APK 的 assets，重新构建 APK
4. `publish.sh` 覆盖上传：**同名资产先删再传**，且**白名单外的残留资产一并删掉**
5. 改更新页标记 → 发布 → 轮询到 `finished`
6. 六个固定地址逐个校验 HTTP 200

不确定会做什么时先干跑：`./make-release.sh --dry-run`（只准备、不删除不上传）。

**硬规则**：仓库永远只有一个 latest 发布、只有这六个资产名。旧版本、旧名字、临时文件都不会留在线上。
