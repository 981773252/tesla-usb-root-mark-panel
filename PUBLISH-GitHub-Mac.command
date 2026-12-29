#!/bin/bash
cd "$(dirname "$0")" || exit 1
PY="$(command -v python3 || echo /usr/bin/python3)"
echo "即将把整个目录发布到 GitHub 仓库 tesla-usb-root-mark-panel"
echo "需要 GitHub PAT（勾选 repo 权限）：https://github.com/settings/tokens"
"$PY" scripts/publish_github.py "$@"
RC=$?
echo "退出码 $RC"
read -r -p "按回车退出…" _
exit "$RC"
