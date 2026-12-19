#!/bin/bash
# 用法：./publish.sh <GitHubToken> [仓库名]
# token 生成：GitHub → 头像 → Settings → Developer settings →
#            Personal access tokens → Tokens (classic) → Generate new token → 勾 repo
set -e
TOKEN="$1"; REPO="${2:-SXOS1}"; USER="dfg14h20080228"
[ -z "$TOKEN" ] && { echo "缺少 token"; exit 1; }
curl -s -X POST https://api.github.com/user/repos \
  -H "Authorization: token $TOKEN" \
  -d "{\"name\":\"$REPO\",\"description\":\"SXOS1 自写手机系统：x86/ARM64 内核 + 安卓系统层 + 安装 APK\",\"private\":false}" \
  -o /dev/null -w "创建仓库: %{http_code}\n" || true
git remote remove origin 2>/dev/null || true
git remote add origin "https://$TOKEN@github.com/$USER/$REPO.git"
git branch -M main
git push -u origin main
echo "完成：https://github.com/$USER/$REPO"
