#!/bin/bash
set -e
cd /home/user/Doubao/chats/38461088828253954/sxos1-check-app
export JAVA_HOME=/home/user/localroot/root/usr/lib/jvm/java-17-openjdk-amd64
export PATH=$JAVA_HOME/bin:$PATH
SDK=/home/user/Doubao/chats/38461088828253954/sxos1-apk/sdk
rm -rf build && mkdir -p build/gen build/classes build/dex
$SDK/android-14/aapt2 compile --dir res -o build/res.zip
$SDK/android-14/aapt2 link -o build/base.apk -I $SDK/android-13/android.jar \
  --manifest AndroidManifest.xml --java build/gen --min-sdk-version 21 --target-sdk-version 33 build/res.zip
find src build/gen -name '*.java' > build/srcs.txt
javac -source 8 -target 8 -Xlint:-options -nowarn -classpath $SDK/android-13/android.jar -d build/classes @build/srcs.txt
find build/classes -name '*.class' > build/classes.txt
$SDK/android-14/d8 --lib $SDK/android-13/android.jar --min-api 21 --output build/dex $(cat build/classes.txt | tr '\n' ' ')
cd build/dex && cp ../base.apk ../app-unsigned.apk && zip -q -u ../app-unsigned.apk classes.dex && cd ../..
$SDK/android-14/zipalign -f -p 4 build/app-unsigned.apk build/app-aligned.apk
cp /home/user/Doubao/chats/38461088828253954/sxos1-apk/sxos1.keystore ./sxos1.keystore
$SDK/android-14/apksigner sign --ks sxos1.keystore --ks-pass pass:sxos1key --key-pass pass:sxos1key \
  --ks-key-alias sxos1 --out SXOS1体检.apk build/app-aligned.apk
$SDK/android-14/apksigner verify SXOS1体检.apk && echo 签名OK
ls -l SXOS1体检.apk | awk '{print $5" 字节"}'
$SDK/android-14/aapt2 dump badging SXOS1体检.apk 2>/dev/null | head -1
