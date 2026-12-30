#!/usr/bin/env python3
"""
一键发布本目录到 GitHub（Windows / macOS 通用，仅需 Python 3.9+ 标准库）。

用法：
  GITHUB_TOKEN=你的PAT python3 scripts/publish_github.py [--release]
或者直接运行，按提示输入 PAT。

--release 会额外把 ../dist 中的 Windows / macOS 一键安装包与可选大体积资源作为 Release v1.0.9 附件上传。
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
TAG = "v1.0.9"
API = "https://api.github.com"
SKIP_DIRS = {".git", "__pycache__", "backups", "usb_data_backup", "rootssh_runtime"}
SKIP_SUFFIX = (".bak", ".tmp", ".DS_Store", ".pyc", ".miora")
SKIP_ASSET_PREFIXES = (
    "assets/apviz-toolchain.tar.gz",
    "assets/arc10/ARC10_Model3_Offline.zip",
    "assets/arc10/ARC10_ModelY_Offline.zip",
    "assets/arc10/arc10-bundle",
    "assets/arc10/preview/",
)
RELEASE_ASSETS = (
    "Tesla-Mark-Panel-Windows-v1.0.9.zip",
    "Tesla-Mark-Panel-Mac-v1.0.9.dmg",
    "arc10-bundle.tar.gz",
    "arc10-bundle-MODEL_Y.tar.gz",
    "arc10-bundle-MODEL_3.tar.gz",
    "arc10-preview.zip",
)

RELEASE_BODY = """## 🆕 v1.0.9 · 车辆模型升级 ARC 10 V2（新车型）+ 分车型安装框 + 每款仅 3 张预览图

### 1. 换成全新的 ARC 10 V2 模型（旧版全部删除）
- 上架 ARC 10 V2 离线模型：**Model Y 10 款 + Model 3 10 款**（赤鲨 R9 碳翼仿赛、沙暴 MX 越野、黑爵 C8 长叉巡航、海鹞 FX、银隼 P4、玄翼 NX、熔岩 V12、极光 LM、海魂 GT、金锋 GP，版本 0.95）。
- 安装时会**自动清理旧版 ARC 10 残留**（旧的 20 款模型目录、旧清单、旧预览图、旧订阅占位），不会新旧混在一起。
- 删除也按车型走：删除 Model Y 不影响 Model 3，反之亦然。

### 2. 面板「⑦ 车辆模型」新增两个分车型安装框
- 顶部新增 **特斯拉 Model Y（10 款）** 与 **特斯拉 Model 3（10 款）** 两个独立安装框，各自「安装 / 删除」；点哪个就只往车机装哪个车型的 10 款，不再一次性装 20 款。
- 每个车型卡片下方同样按所属车型安装 / 删除；车机「车辆模型」里按 `MODEL_Y` / `MODEL_3` 分类，另一车型的模型照旧标注「不适配」不可选。

### 3. 每个车型只保留 3 张预览图，减小占用
- 每个车型只带 **3 张旋转预览图（0° / 120° / 240°）**，清单同步裁剪，不再带 72 张连拍和 7 张场景图。
- 体积大幅下降：**单车型包 6.4 MB、两车型合并 11.4 MB**（旧版 49.8 MB）；车机上每款只占 3 张图，加载更快、更省内存。
- 同时修复了「没有预览图」：预览图按管理器约定存到 `pictures/<pictures_id>/<sha前20位>.jpg`（旧包把图片平铺成了 `pictures/<hash>.jpg`，管理器会当垃圾清掉）。

### 4. 其他
- 面板预览缩略图来自 V2 渲染图（每个车型一张缩略图 + 名称/版本/体积已更新为 0.95 与 V2 名称）。
- 修复状态栏挂载层数多打印一行 `0` 的问题（CarPlay 车辆模型状态）。

### 升级提示
退出旧版面板 → 下载 v1.0.9 覆盖 → 打开「⑦ 车辆模型」→ 点「安装 Model Y 模型」（Model Y 车）或「安装 Model 3 模型」。安装完退出重进车机的「车辆模型」应用即可看到 10 款 V2 模型与预览图。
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
