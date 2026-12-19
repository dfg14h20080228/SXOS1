# 内置资产（打包前先拉下来，仓库不存大文件）

离线一体包要用的三个文件不放进 git（体积大、且 .gitignore 排除 *.zip / *.iso）。
构建前在 `android-app/` 目录执行：

```bash
bash fetch-assets.sh
```

会从 GitHub 最新发布拉取：

| 文件 | 来源资产 | 大小 |
|---|---|---|
| `SXOS1-full-module.zip` | `SXOS1-full-module.zip` | 7.9 MB |
| `SXOS1.iso` | `SXOS1.iso` | 1.5 MB |
| `run-sxos1.sh` | `SXOS1-phone-pc.zip` 内的脚本 | 3 KB |
