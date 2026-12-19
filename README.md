# SXOS1 手机系统

一个**从零自己写的手机系统**：自制 x86 / ARM64 内核 + 安卓系统层（金龙开机 + SXOS1 品牌 + Winlator）+ 一键安装 APK。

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
| 系统层·精简版（8 MB，金龙开机+改名） | https://github.com/dfg14h20080228/SXOS1/releases/latest/download/SXOS1-lite-module.zip |
| 系统层·完整版（158 MB，含 Winlator） | https://github.com/dfg14h20080228/SXOS1/releases/latest/download/SXOS1-full-module.zip |
| 全部版本页 | https://github.com/dfg14h20080228/SXOS1/releases |
| 源码仓库 | https://github.com/dfg14h20080228/SXOS1 |

仓库内 `release/SXOS1安装助手-v1.8.2.apk` 也可直接点开下载；完整一键刷机包（1.1G，含 GSI 镜像）体积超出 GitHub 单文件限制，走网盘/本地分发。
