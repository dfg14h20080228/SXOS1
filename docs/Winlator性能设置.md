# Winlator 流畅度设置（SXOS1 配套）

系统层里预装的 Winlator 只是"能跑起来"的默认配置。想让它更流畅，需要在 **Winlator 里改容器设置**——这些参数每个版本路径略有不同，但项名基本一致，按下面这张表填即可。

> 前提：芯片是骁龙/天玑（ARM64），内存 **6 GB 以上**。4 GB 机器能开但不建议跑大型软件。

---

## 一、图形（影响最大的一档）

| 设置项 | 推荐值 | 说明 |
|---|---|---|
| 图形驱动 Graphics driver | **Turnip**（骁龙/Adreno）<br>**VirGL**（天玑/麒麟/Mali） | Turnip 是 Adreno 的开源 Vulkan 驱动，性能最好；Mali 用 VirGL 兼容性更稳 |
| DX 包装器 DX Wrapper | **DXVK** | D3D9/10/11 游戏和软件都走 Vulkan，比 WineD3D 快一截 |
| DXVK 版本 | 2.3 及以上 | 旧版本在 Turnip 上有崩溃问题 |
| 屏幕分辨率 Screen size | **1280 × 720** | 分辨率是帧数第一杀手，1080p 直接砍一半帧 |
| DPI | **96 ~ 120** | 太高会让窗口元素变大、渲染更重 |
| 显示模式 | 全屏（Fullscreen），**关掉 Wine 虚拟桌面** | 少一层合成，少一次拷贝 |

## 二、Box64（x86 指令翻译，影响启动速度和 CPU 占用）

在容器设置的 Box64 一栏（有的版本叫 Box64 Preset / Environment variables）填这些环境变量：

```
BOX64_DYNAREC_BIGBLOCK=3
BOX64_DYNAREC_STRONGMEM=1
BOX64_DYNAREC_SAFEFLAGS=2
BOX64_DYNAREC_FASTNAN=1
BOX64_DYNAREC_FASTROUND=1
BOX64_DYNAREC_X87DOUBLE=0
BOX64_DYNAREC_CALLRET=1
BOX64_DYNAREC_BLEEDING_EDGE=0
```

含义：`BIGBLOCK=3` 让翻译块更大（提速最明显）；`STRONGMEM=1` 和 `SAFEFLAGS=2` 是"比默认更严一点"的兼容档，不容易崩；`X87DOUBLE=0` 用单精度浮点，速度更快，极少数老软件会算错，遇到再改回 1。

## 三、Wine / 系统环境变量

```
WINEDEBUG=-all
MESA_NO_ERROR=1
MESA_GLTHREAD=true
vblank_mode=0
DXVK_HUD=0
```

`WINEDEBUG=-all` 关掉 Wine 的调试输出，能明显减少日志写盘；`vblank_mode=0` 关垂直同步限制，帧数上限放开。

## 四、CPU 与内存

- **CPU 亲和性**：只勾**大核**（比如 8 核机器勾 4–7，6 核机器勾 3–5）。给小核跑会让模拟器频繁迁移，反而更卡。
- **容器内存**：6 GB 手机给 2048 MB，8 GB 以上给 3072–4096 MB。给太多会把安卓系统挤到 zram，整体都卡。
- **别同时开一堆安卓 App**：Winlator 跑起来后内存吃紧，后台留 2 GB 给安卓比较稳。

## 五、刷完系统的调优（系统层 v2.1 自动做）

模块开机自动执行的部分，可以用这条命令看：

```
adb shell su -c "cat /data/local/tmp/sxos1_tuning.log"
```

里面能看到 `vm.swappiness`、`read_ahead_kb`、动画缩放是否生效。想临时关掉全部调优：

```
adb shell su -c "touch /data/adb/modules/sxos1system/no_tuning"
```

重启后即恢复原厂行为（动画缩放也会回到 1.0）。

---

## 六、说清楚预期

- **骁龙 8 系 / 天玑 9000 系**：办公软件（Office、看图、老游戏）体验尚可，DXVK 下部分 D3D9 游戏能到 30–60 帧。
- **骁龙 7 系 / 天玑 8000 系**：轻量 exe 可用，3D 游戏基本别指望。
- **6 GB 以下内存**：能启动，跑大软件会频繁换页，卡顿明显。

Winlator 本质是 Wine + Box64 的兼容层，**不是原生 Windows**，"任何 exe 都流畅"不存在；参数调对了能把它压榨到这套方案的上限。
