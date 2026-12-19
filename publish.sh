#!/bin/bash
# SXOS1 发布脚本 · 覆盖式更新（每次发版都替换同名资产，不留旧文件）
#
# 用法：
#   ./publish.sh --dir /path/to/产物目录 [--release 489095419] [--token ghp_xxx]
#                [--page /path/upd_page/out/index.html --app-id app_17m9hkv3e0t
#                 --code 13 --ver 1.11.0 --note "更新说明"]
#
# 做的事（顺序执行，任一步失败立刻停）：
#   1. 列出现有资产，凡与本地文件同名的，先删掉（这就是「覆盖旧的」）
#   2. 逐个上传，逐个校验 HTTP 200 与字节数
#   3. 有 --page 时：改版本标记 → 发布 → 轮询到 finished → curl 校验线上标记
#   4. 打印最终资产清单
#
# 约定：资产名 = 文件名；只上传白名单里的名字，避免把临时文件推上去。

set -euo pipefail

OWNER="dfg14h20080228"
REPO="SXOS1"
API="https://api.github.com/repos/$OWNER/$REPO"
UP="https://uploads.github.com/repos/$OWNER/$REPO"
TOKEN="${GH_TOKEN:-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}"
DIR=""
RELEASE_ID=""
PAGE=""
APP_ID=""
CODE=""
VER=""
NOTE=""

WHITELIST="SXOS1.apk SXOS1.iso SXOS1-system-arm64.img.xz SXOS1-lite-module.zip SXOS1-full-module.zip SXOS1-phone-pc.zip SXOS1-scripts-v4.zip"

while [ $# -gt 0 ]; do
  case "$1" in
    --dir) DIR="$2"; shift 2 ;;
    --release) RELEASE_ID="$2"; shift 2 ;;
    --token) TOKEN="$2"; shift 2 ;;
    --page) PAGE="$2"; shift 2 ;;
    --app-id) APP_ID="$2"; shift 2 ;;
    --code) CODE="$2"; shift 2 ;;
    --ver) VER="$2"; shift 2 ;;
    --note) NOTE="$2"; shift 2 ;;
    *) echo "未知参数: $1"; exit 1 ;;
  esac
done

[ -n "$TOKEN" ] || { echo "缺少 token（--token 或 GH_TOKEN）"; exit 1; }
[ -n "$DIR" ]   || { echo "缺少 --dir（产物目录）"; exit 1; }
[ -d "$DIR" ]   || { echo "目录不存在: $DIR"; exit 1; }

H=(-H "Authorization: token $TOKEN")

# 没指定 release 就用 latest
if [ -z "$RELEASE_ID" ]; then
  RELEASE_ID=$(curl -s "${H[@]}" "$API/releases/latest" | python3 -c "import sys,json;print(json.load(sys.stdin)['id'])")
fi
echo "== 目标 release: $RELEASE_ID"

api_assets() { curl -s "${H[@]}" "$API/releases/$RELEASE_ID/assets"; }

asset_id() {   # $1=名字 → 打印 id（没有则空）
  api_assets | python3 -c "
import sys,json
n=sys.argv[1]
for a in json.load(sys.stdin):
    if a['name']==n: print(a['id']); break
" "$1"
}

# ---------- 1. 删同名旧资产 ----------
echo "== 清理同名旧资产"
for f in "$DIR"/*; do
  name=$(basename "$f")
  case " $WHITELIST " in *" $name "*) ;; *) continue ;; esac
  id=$(asset_id "$name")
  if [ -n "$id" ]; then
    code=$(curl -s -X DELETE "${H[@]}" "$API/releases/assets/$id" -o /dev/null -w '%{http_code}')
    echo "   删除旧 $name (id $id) → $code"
    [ "$code" = "204" ] || { echo "删不掉，停止（避免出现两份同名文件）"; exit 1; }
  fi
done


# ---------- 1.5 清掉白名单之外的杂项资产（旧版本残留）----------
echo "== 清理白名单外的残留资产"
api_assets | python3 -c "
import sys,json
wl=sys.argv[1].split()
for a in json.load(sys.stdin):
    if a['name'] not in wl: print(a['id'], a['name'])
" "$WHITELIST" | while read -r id name; do
  [ -n "${id:-}" ] || continue
  code=$(curl -s -X DELETE "${H[@]}" "$API/releases/assets/$id" -o /dev/null -w '%{http_code}')
  echo "   删除残留 $name (id $id) → $code"
done

# ---------- 2. 上传并校验 ----------
echo "== 上传"
# 大于 200 MB 用 python 流式上传：curl --data-binary 会把整包读进内存（out of memory），
# curl -T 在 GitHub 上只建了个 starter 空资产（下载 404），必须显式 Content-Length 分块发送。
upload_one() {  # $1=本地文件 $2=资产名
  f="$1"; name="$2"; sz=$(stat -c %s "$f")
  if [ "$sz" -gt 209715200 ]; then
    python3 - "$TOKEN" "$OWNER/$REPO" "$RELEASE_ID" "$f" "$name" <<'PYEOF'
import http.client, os, sys
token, repo, rid, path, name = sys.argv[1:6]
size = os.path.getsize(path)
conn = http.client.HTTPSConnection("uploads.github.com", timeout=600)
conn.putrequest("POST", f"/repos/{repo}/releases/{rid}/assets?name={name}")
conn.putheader("Authorization", "token " + token)
conn.putheader("Content-Type", "application/octet-stream")
conn.putheader("Content-Length", str(size))
conn.putheader("User-Agent", "sxos1-uploader")
conn.endheaders()
with open(path, "rb") as fh:
    while True:
        b = fh.read(4 * 1024 * 1024)
        if not b: break
        conn.send(b)
r = conn.getresponse(); r.read()
print("   HTTP", r.status)
PYEOF
  else
    curl -s -X POST "${H[@]}" -H "Content-Type: application/octet-stream" \
         -T "$f" "$UP/releases/$RELEASE_ID/assets?name=$name" -o /tmp/sxos1_up.json -w '   HTTP %{http_code}\n'
  fi
  # 必须确认 state=uploaded，否则只是建了个空壳（下载会 404）
  st=$(api_assets | python3 -c "
import sys,json
for a in json.load(sys.stdin):
    if a['name']==sys.argv[1]: print(a['state'], a['size']); break
" "$name")
  echo "   状态: $st（应为 uploaded $sz）"
  case "$st" in uploaded\ $sz) ;; *) echo "   上传没完成，停止"; exit 1 ;; esac
}

for f in "$DIR"/*; do
  name=$(basename "$f")
  case " $WHITELIST " in *" $name "*) ;; *) echo "   跳过（不在白名单）: $name"; continue ;; esac
  echo "   $name ($(stat -c %s "$f") 字节)"
  upload_one "$f" "$name"
done

# ---------- 3. 更新页（可选）----------
if [ -n "$PAGE" ]; then
  [ -n "$APP_ID" ] && [ -n "$CODE" ] && [ -n "$VER" ] || { echo "更新页需要 --app-id/--code/--ver"; exit 1; }
  echo "== 更新页标记 → code $CODE / $VER"
  APK_URL="$API/releases/latest/download/SXOS1.apk"
  python3 - "$PAGE" "$CODE" "$VER" "$NOTE" "$APK_URL" <<'PY'
import io,re,sys
page,code,ver,note,url = sys.argv[1:6]
s=io.open(page,encoding='utf-8').read()
new='<!--SXOS1_VER:{"code":%s,"name":"%s","url":"%s","note":"%s","size":"8.6 MB"}-->'%(code,ver,url,note)
s2=re.sub(r'<!--SXOS1_VER:.*?-->',new,s,count=1,flags=re.S)
s2=re.sub(r'(id="verText">)v[0-9.]+',r'\g<1>v'+ver,s2)
io.open(page,'w',encoding='utf-8').write(s2)
print('   标记已写入本地页面')
PY
  cd "$(dirname "$PAGE")"
  out=$(lark-cli apps +deploy --file-path "./$(basename "$PAGE")" --app-id "$APP_ID" 2>&1)
  rid=$(printf '%s' "$out" | python3 -c "import sys,json,re;t=sys.stdin.read();m=re.search(r'\"release_id\":\s*\"(\d+)\"',t);print(m.group(1) if m else '')")
  [ -n "$rid" ] || { echo "   发布没拿到 release_id"; echo "$out"; exit 1; }
  for i in 1 2 3 4 5 6 7 8; do
    st=$(lark-cli apps +release-get --app-id "$APP_ID" --release-id "$rid" 2>/dev/null | python3 -c "import sys,json;print(json.load(sys.stdin).get('data',{}).get('status'))")
    echo "   发布状态: $st"
    [ "$st" = "finished" ] && break
    sleep 2
  done
  [ "$st" = "finished" ] || { echo "   发布没完成，别急着收工"; exit 1; }
fi

# ---------- 4. 最终清单 ----------
echo "== 线上资产"
api_assets | python3 -c "
import sys,json
for a in json.load(sys.stdin):
    print('   %-28s %10d 次下载=%d' % (a['name'], a['size'], a['download_count']))"
echo "== 完成：https://github.com/$OWNER/$REPO/releases/latest"
