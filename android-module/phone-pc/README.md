# 手机跑电脑系统 SXOS1（不用 root、不用刷机）

## 一分钟版
1. 手机装 **Termux**（F-Droid 版，或 GitHub termux/termux-app 的 APK；应用商店那个老版本装不了 qemu）。
2. 把 `run-sxos1.sh` 放进手机存储，Termux 里执行：
   ```bash
   termux-setup-storage
   cp /sdcard/SXOS1/run-sxos1.sh ~/
   bash ~/run-sxos1.sh
   ```
3. 第一次会自动装 QEMU（40 MB）+ 下载 SXOS1.iso（1.5 MB），然后开机进桌面：锁屏上滑 → 桌面 12 个图标 → 计算器/时钟/相册/设置都能点。

## 参数
| 命令 | 作用 |
|---|---|
| `bash run-sxos1.sh` | 512 MB 内存，窗口显示 |
| `bash run-sxos1.sh 768` | 给到 768 MB（6 GB 以上手机可用） |
| `bash run-sxos1.sh 512 vnc` | 用 VNC 显示（SDL 起不来时），VNC Viewer 连 `localhost:5901` |

## 为什么手机上会偏慢
手机 CPU 是 ARM，x86 系统只能靠 QEMU 纯软件翻译（没有 KVM 硬件加速），所以它只能「跑得动」，跑不到电脑那种速度。
SXOS1 内核做了空闲 `hlt` 休眠，静止时几乎不烧 CPU，不会让手机发热掉电。

## 要跑 Windows 软件怎么办
那是另一条路：装 **Winlator**（ARM 上跑 Windows 程序，走 Box64 + Wine）。系统层「完整版」已预装，或在安装助手里点「装 / 打开 Winlator」。
具体参数看 `docs/Winlator性能设置.md`。
