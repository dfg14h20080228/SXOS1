#!/bin/bash
set -e
cd /home/user/Doubao/chats/38461088828253954/sxos1-apk
export JAVA_HOME=/home/user/localroot/root/usr/lib/jvm/java-17-openjdk-amd64
export PATH=$JAVA_HOME/bin:$PATH
BT=sdk/android-14
AJAR=sdk/android-13/android.jar
rm -rf build && mkdir -p build/gen build/classes build/dex

echo "[1/7] aapt2 compile"
$BT/aapt2 compile --dir app/res -o build/res.zip

echo "[2/7] aapt2 link"
$BT/aapt2 link -o build/base.apk \
  -I $AJAR \
  --manifest app/AndroidManifest.xml \
  -A app/assets \
  --java build/gen \
  --min-sdk-version 21 --target-sdk-version 33 \
  --version-code 16 --version-name 1.13.1 \
  build/res.zip

echo "[3/7] javac"
find app/src build/gen -name '*.java' > build/srcs.txt
javac -source 8 -target 8 -Xlint:-options -nowarn \
  -classpath $AJAR -d build/classes @build/srcs.txt

echo "[4/7] d8"
find build/classes -name '*.class' > build/classes.txt
$BT/d8 --lib $AJAR --min-api 21 --output build/dex $(cat build/classes.txt | tr '\n' ' ')

echo "[5/7] 打包 dex"
cd build/dex && cp ../base.apk ../app-unsigned.apk && zip -q -u ../app-unsigned.apk classes.dex && cd ../..
$BT/zipalign -f -p 4 build/app-unsigned.apk build/app-aligned.apk

echo "[6/7] 签名"
if [ ! -f sxos1.keystore ]; then
  keytool -genkeypair -keystore sxos1.keystore -alias sxos1 -keyalg RSA -keysize 2048 \
    -validity 10950 -storepass sxos1key -keypass sxos1key \
    -dname "CN=SXOS1, OU=Yangling, O=SXOS1, L=Xianyang, ST=Shaanxi, C=CN" >/dev/null 2>&1
fi
$BT/apksigner sign --ks sxos1.keystore --ks-pass pass:sxos1key --key-pass pass:sxos1key \
  --out SXOS1安装助手.apk build/app-aligned.apk

echo "[7/7] 校验"
$BT/apksigner verify --print-certs SXOS1安装助手.apk | head -5
ls -lh SXOS1安装助手.apk | awk '{print "APK:", $5}'
unzip -l SXOS1安装助手.apk | tail -20
