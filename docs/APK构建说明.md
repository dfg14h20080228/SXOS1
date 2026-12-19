# 编译 SXOS1 安装助手 APK

## 依赖

- JDK 17
- Android build-tools 34（aapt2 / d8 / zipalign / apksigner）
- Android platform android-33 的 `android.jar`

无需 Gradle、无需 AndroidX、无需完整 SDK Manager。

## 步骤

```bash
mkdir -p sdk && cd sdk
curl -LO https://dl.google.com/android/repository/build-tools_r34-linux.zip
curl -LO https://dl.google.com/android/repository/platform-33_r02.zip
unzip build-tools_r34-linux.zip    # -> android-14/
unzip platform-33_r02.zip          # -> android-13/
cd ..

./build.sh
```

`build.sh` 流程：`aapt2 compile` → `aapt2 link` → `javac -source 8` → `d8` → 打 dex → `zipalign` → `apksigner`。

## 签名

首次运行自动用 `keytool` 生成 `sxos1.keystore`（口令 `sxos1key`）。
**正式发布请自己换 keystore**，否则任何人拿到本仓库都能签出"同样身份"的包。
