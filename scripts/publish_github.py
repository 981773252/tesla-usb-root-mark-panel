#!/usr/bin/env python3
"""
一键发布本目录到 GitHub（Windows / macOS 通用，仅需 Python 3.9+ 标准库）。

用法：
  GITHUB_TOKEN=你的PAT python3 scripts/publish_github.py [--release]
或者直接运行，按提示输入 PAT。

--release 会额外把 ../dist 中的 Windows / macOS 一键安装包与可选大体积资源作为 Release v1.0.6 附件上传。
PAT 申请：GitHub → Settings → Developer settings → Personal access tokens → Tokens (classic)，勾选 repo 权限。
"""
from __future__ import annotations

import base64
import getpass
import hashlib
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DIST = ROOT.parent / "dist"
REPO_NAME = "tesla-usb-root-mark-panel"
TAG = "v1.0.6"
API = "https://api.github.com"
SKIP_DIRS = {".git", "__pycache__", "backups", "usb_data_backup", "rootssh_runtime"}
SKIP_SUFFIX = (".bak", ".tmp", ".DS_Store", ".pyc", ".miora")
SKIP_ASSET_PREFIXES = (
    "assets/apviz-toolchain.tar.gz",
    "assets/arc10/ARC10_Model3_Offline.zip",
    "assets/arc10/ARC10_ModelY_Offline.zip",
    "assets/arc10/arc10-bundle.tar.gz",
    "assets/arc10/preview/",
)
RELEASE_ASSETS = (
    "Tesla-Mark-Panel-Windows-v1.0.6.zip",
    "Tesla-Mark-Panel-Mac-v1.0.6.dmg",
    "arc10-bundle.tar.gz",
)

RELEASE_BODY = """## 🆕 v1.0.6 · 修复「点安装应用商店 / 应用没反应，没有真正装到车机面板」

### 现象
隧道已显示连通，但在面板「③ 应用与快捷开关」点「安装 / 启用商店」没有反应，车机屏幕上也没有出现应用商店图标，像是没写进去。

### 原因
1. **安装按钮被静默禁用**：只要面板内部的「配置表」没成功读到车机真实值（记为离线），所有「安装 / 删除」按钮就会被设成 `disabled`，而禁用状态没有任何提示——点下去完全没反应，也不报错。
2. **装完商店没有刷新车机桌面**：面板自动安装 PlaidBox 时带的参数会跳过 UI 刷新（`--no-reload`），装完只启动了后台挂载与守护进程，车机桌面没重新加载，所以用户看不到「应用商店」图标；点「启用商店」时也只做了挂载启用，没有刷新桌面。
3. 安装/删除按钮在隧道未连通时同样被静默禁用，不会给出原因。

### 修复
- **安装 / 删除按钮不再因「配置表离线」被禁用**：只受「正在执行中」限制；隧道未连通时点击会弹出明确提示（「隧道未连通：请先…」），不再毫无反应。
- **安装 PlaidBox 后刷新车机桌面**：去掉 `--no-reload`，安装完成会按 P 挡安全联锁自动 `reload-ui`，车机桌面立即出现「应用商店 / PlaidBox」图标。
- **「启用商店」后自动刷新桌面**：`sh mark-apps.sh appstore on` 在启用挂载 / 守护进程后，P 挡会自动刷新车机 UI；非 P 挡会提示「驻车后点「刷新 UI/图标」」。
- 安装失败时日志会完整保留车机端输出（Python 下载安装脚本失败、车机连不上 plaidbox.lolis.in 等都会写在面板日志区，方便定位）。

### 下载与安装
| 系统 | 下载 | 说明 |
| --- | --- | --- |
| **Windows 10 / 11（推荐）** | `Tesla-Mark-Panel-Windows-v1.0.6.zip` | 解压后双击 `Tesla-Mark-Panel\\INSTALL-Windows.bat`，免装 Python / pip |
| **macOS** | `Tesla-Mark-Panel-Mac-v1.0.6.dmg` | 拖进「应用程序」或双击 `INSTALL-Mac.command` |

> 升级后请先完全退出旧版面板再启动。若点安装后仍未出现图标：请把面板日志区的文字发出来，重点看是否有「下载 PlaidBox 安装脚本失败」或车机端 `curl` 报错（车机需要能访问 plaidbox.lolis.in，可用手机热点让车机联网后重试）。

---

### 历史版本要点
- **v1.0.5**：修复隧道触发命令网段/多 IP、revwatch 半开连接、僵死 holder 4 秒接管、真实 SSH 探活、Windows 防火墙一键放行；修复 `sites.conf` 引号与占位符解析、单行 5 列重排。
- **v1.0.4**：自动部署车机端脚本、自动生成补丁副本、PlaidBox / 热点 / AllPlay 自动安装、跨固件自动重定位、车机端就绪横幅。
- **v1.0.3**：车辆模型管理器修复、ARC 10 模型 20 款在线安装 / 删除、Windows 免 Python 整合包、隧道自动发现。
"""


def git_blob_sha1(data: bytes) -> str:
    return hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()


def req(method: str, path: str, token: str, body: dict | None = None,
        raw: bytes | None = None, content_type: str | None = None, retries: int = 3):
    data = raw if raw is not None else (json.dumps(body).encode("utf-8") if body is not None else None)
    headers = {
        "Accept": "application/vnd.github+json",
        "Authorization": f"Bearer {token}",
        "User-Agent": "mark-tesla-usb-root-publisher",
        "X-GitHub-Api-Version": "2022-11-28",
    }
    if content_type:
        headers["Content-Type"] = content_type
    url = path if path.startswith("https://") else API + path
    r = urllib.request.Request(url, data=data, headers=headers, method=method)
    for attempt in range(retries):
        try:
            with urllib.request.urlopen(r, timeout=180) as resp:
                text = resp.read().decode("utf-8")
                return json.loads(text) if text else {}
        except urllib.error.HTTPError as e:
            msg = e.read().decode("utf-8", "replace")
            raise RuntimeError(f"{method} {path} 失败 HTTP {e.code}: {msg[:400]}") from e
        except (urllib.error.URLError, TimeoutError, OSError) as e:
            if attempt + 1 >= retries:
                raise RuntimeError(f"{method} {path} 网络失败：{e}") from e
            time.sleep(2 * (attempt + 1))
    return {}


def main() -> int:
    token = os.environ.get("GITHUB_TOKEN") or getpass.getpass("请输入 GitHub PAT（需要 repo 写权限）：").strip()
    if not token:
        print("未输入 PAT，已取消。")
        return 1

    me = req("GET", "/user", token)
    owner = me["login"]
    print(f"账号：{owner}")

    try:
        repo = req("GET", f"/repos/{owner}/{REPO_NAME}", token)
        print(f"仓库已存在：{repo['html_url']}")
    except RuntimeError as e:
        if "HTTP 404" not in str(e):
            raise
        repo = req("POST", "/user/repos", token, {
            "name": REPO_NAME,
            "description": "Tesla USB Root Mark 面板：Windows/macOS 一键启动 + U盘Root/SSH + 车机功能补丁可装可删",
            "private": False,
            "auto_init": True,
        })
        print(f"已创建公开仓库：{repo['html_url']}")

    files = []
    for p in sorted(ROOT.rglob("*")):
        if not p.is_file():
            continue
        rel = p.relative_to(ROOT)
        posix = rel.as_posix()
        if any(part in SKIP_DIRS for part in rel.parts) or rel.name.endswith(SKIP_SUFFIX):
            continue
        if any(posix.startswith(pref) for pref in SKIP_ASSET_PREFIXES):
            continue
        if rel.name == "publish_github.py":
            continue
        files.append((posix, p))
    print(f"检查 {len(files)} 个文件…")

    uploaded = skipped = 0
    for rel, p in files:
        data = p.read_bytes()
        sha = git_blob_sha1(data)
        try:
            existing = req("GET", f"/repos/{owner}/{REPO_NAME}/contents/{rel}", token)
            if existing.get("sha") == sha:
                skipped += 1
                continue
            payload = {"message": f"publish: {rel}", "content": base64.b64encode(data).decode("ascii"),
                       "sha": existing["sha"]}
        except RuntimeError as e:
            if "HTTP 404" not in str(e):
                raise
            payload = {"message": f"publish: {rel}", "content": base64.b64encode(data).decode("ascii")}
        req("PUT", f"/repos/{owner}/{REPO_NAME}/contents/{rel}", token, payload)
        uploaded += 1
        print(f"  ✓ {rel}")
    print(f"源码同步完成：上传 {uploaded}，未变更跳过 {skipped}")

    if "--release" in sys.argv:
        assets = [DIST / name for name in RELEASE_ASSETS if (DIST / name).is_file()]
        try:
            rel_info = req("GET", f"/repos/{owner}/{REPO_NAME}/releases/tags/{TAG}", token)
            req("PATCH", f"/repos/{owner}/{REPO_NAME}/releases/{rel_info['id']}", token, {
                "name": f"Tesla Mark Panel {TAG} · Windows / macOS 精简安装包（ARC10 在软件内在线安装）",
                "body": RELEASE_BODY, "draft": False, "prerelease": False,
            })
            print("已更新 Release 说明")
        except RuntimeError as e:
            if "HTTP 404" not in str(e):
                raise
            rel_info = req("POST", f"/repos/{owner}/{REPO_NAME}/releases", token, {
                "tag_name": TAG,
                "name": f"Tesla Mark Panel {TAG} · Windows / macOS 精简安装包（ARC10 在软件内在线安装）",
                "body": RELEASE_BODY,
                "draft": False,
                "prerelease": False,
            })
        existing_assets = {a["name"]: a["id"] for a in rel_info.get("assets", [])}
        for asset in assets:
            if asset.name in existing_assets:
                req("DELETE", f"/repos/{owner}/{REPO_NAME}/releases/assets/{existing_assets[asset.name]}", token)
                print(f"  - 更新 Release 附件：{asset.name}")
            url = f"https://uploads.github.com/repos/{owner}/{REPO_NAME}/releases/{rel_info['id']}/assets?name={urllib.parse.quote(asset.name)}"
            req("POST", url, token, raw=asset.read_bytes(),
                content_type="application/octet-stream")
            print(f"  ↑ Release 附件：{asset.name}")
        print("Release 地址：" + rel_info["html_url"])

    print("\n发布完成：" + repo["html_url"])
    print("Windows 双击 INSTALL-Windows.bat（免 Python）；macOS 打开 Tesla-Mark-Panel-Mac.dmg 即可使用。")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as ex:
        print(f"\n发布失败：{ex}", file=sys.stderr)
        sys.exit(1)
