#!/bin/bash
# 拉取离线一体包需要的三个内置资产，放到 app/assets/
set -e
cd "$(dirname "$0")"
BASE="https://github.com/dfg14h20080228/SXOS1/releases/latest/download"
mkdir -p app/assets
echo "[1/3] SXOS1-full-module.zip（158 MB，一体包内置完整系统层）"
curl -fL --retry 3 -o app/assets/SXOS1-full-module.zip "$BASE/SXOS1-full-module.zip"
echo "[2/3] SXOS1.iso"
curl -fL --retry 3 -o app/assets/SXOS1.iso "$BASE/SXOS1.iso"
echo "[3/3] run-sxos1.sh（从 phone-pc 包里取）"
TMP=$(mktemp -d)
curl -fL --retry 3 -o "$TMP/p.zip" "$BASE/SXOS1-phone-pc.zip"
unzip -o -q "$TMP/p.zip" run-sxos1.sh -d app/assets
rm -rf "$TMP"
chmod 644 app/assets/run-sxos1.sh
ls -lh app/assets
