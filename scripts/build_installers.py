#!/usr/bin/env python3
"""
从发布目录生成 Windows / macOS 一键安装包（仅用 Python 标准库 + 系统自带打包工具）。

产物（默认写到 ../dist）：
  Tesla-Mark-Panel-Setup-Windows.bat   单文件 Windows 安装器（内嵌完整程序）
  Tesla Mark Panel.app                 macOS 应用包
  INSTALL-Mac.command                  macOS 一键安装到「应用程序」
  Tesla-Mark-Panel-Mac.dmg             macOS 分发镜像
"""
from __future__ import annotations

import base64
import os
import plistlib
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DIST = ROOT.parent / "dist"
APP_NAME = "Tesla Mark Panel"
PREFIX = "Tesla-Mark-Panel/"
SKIP_PARTS = {"__pycache__", ".git", "rootssh_runtime", "backups"}
SKIP_SUFFIX = (".pyc", ".DS_Store", ".bak", ".tmp", ".miora")

PS_EXTRACT = r"""
$raw = [IO.File]::ReadAllText($env:TMP_SETUP_PATH)
$a = '::===PAYLOAD_BEGIN==='
$b = '::===PAYLOAD_END==='
$i = $raw.IndexOf($a)
$j = $raw.IndexOf($b)
if ($i -lt 0 -or $j -le $i) { throw 'payload markers not found' }
$b64 = [Regex]::Replace($raw.Substring($i + $a.Length, $j - $i - $a.Length), '\s+', '')
$zip = Join-Path $env:TEMP 'tesla-mark-panel-setup.zip'
[IO.File]::WriteAllBytes($zip, [Convert]::FromBase64String($b64))
$tmp = Join-Path $env:TEMP ('tesla-mark-panel-' + [guid]::NewGuid().ToString('N').Substring(0,8))
New-Item -ItemType Directory -Path $tmp | Out-Null
Expand-Archive -LiteralPath $zip -DestinationPath $tmp -Force
Remove-Item -LiteralPath $zip -Force -ErrorAction SilentlyContinue
$installer = Join-Path $tmp 'Tesla-Mark-Panel\INSTALL-Windows.bat'
if (-not (Test-Path -LiteralPath $installer)) { throw 'INSTALL-Windows.bat missing in payload' }
& $installer
Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
"""


def payload_files() -> list[Path]:
    out = []
    for p in sorted(ROOT.rglob("*")):
        if not p.is_file():
            continue
        rel = p.relative_to(ROOT)
        if any(part in SKIP_PARTS for part in rel.parts) or rel.name.endswith(SKIP_SUFFIX):
            continue
        out.append(p)
    return out


def make_payload_zip(zip_path: Path) -> None:
    with zipfile.ZipFile(zip_path, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for p in payload_files():
            z.write(p, PREFIX + p.relative_to(ROOT).as_posix())


def build_windows(zip_path: Path) -> Path:
    b64 = base64.b64encode(zip_path.read_bytes()).decode("ascii")
    chunks = "\n".join(b64[i:i + 116] for i in range(0, len(b64), 116))
    ps_b64 = base64.b64encode(PS_EXTRACT.strip().encode("utf-16-le")).decode("ascii")
    head = f"""@echo off
chcp 65001 >nul 2>nul
title Tesla Mark Panel - 一键安装程序
echo ============================================================
echo   Tesla USB Root · Mark 面板 —— Windows 单文件安装程序
echo ============================================================
echo.
echo 正在解压并启动安装，请稍候（约 3~10 秒）…
set "TMP_SETUP_PATH=%~f0"
powershell -NoProfile -ExecutionPolicy Bypass -EncodedCommand "{ps_b64}"
if errorlevel 1 (
  echo.
  echo [错误] 安装失败，请把上方输出截图发给维护者。
  pause
  exit /b 1
)
exit /b 0
::===PAYLOAD_BEGIN===
"""
    out = DIST / "Tesla-Mark-Panel-Setup-Windows.bat"
    out.write_text(head + chunks + "\n::===PAYLOAD_END===\n", encoding="utf-8", newline="\r\n")
    return out


LAUNCH_SH = """#!/bin/bash
# Tesla Mark Panel macOS .app launcher
cd "$(dirname "$0")/../Resources/app" || exit 1
LOG="$HOME/Library/Logs/TeslaMarkPanel.log"
mkdir -p "$(dirname "$LOG")"

PY=""
for c in python3 /usr/bin/python3 /opt/homebrew/bin/python3 /usr/local/bin/python3; do
  if "$c" -c 'import sys; sys.exit(0 if sys.version_info >= (3,9) else 1)' 2>/dev/null; then
    PY="$c"; break
  fi
done

if [ -z "$PY" ]; then
  osascript -e 'display alert "需要 Python 3.9 或更高版本" message "请到 python.org/downloads/macos/ 安装 Python 3.9+，或安装 Xcode 命令行工具后重新打开 Tesla Mark Panel。"' >/dev/null 2>&1
  open "https://www.python.org/downloads/macos/"
  exit 1
fi

echo "启动时间：$(date)" >> "$LOG"
exec "$PY" app.py >> "$LOG" 2>&1
"""

INSTALL_MAC = """#!/bin/bash
cd "$(dirname "$0")" || exit 1
echo "============================================================"
echo "  Tesla USB Root · Mark 面板 —— macOS 一键安装"
echo "============================================================"

APP="Tesla Mark Panel.app"
if [ ! -d "$APP" ]; then
  echo "[错误] 同目录下找不到 $APP，请完整解压后再运行。"
  read -r -p "按回车退出…" _
  exit 1
fi

echo "正在安装到 /Applications …"
if rm -rf "/Applications/$APP" 2>/dev/null; then
  :
fi
cp -R "$APP" /Applications/ || {
  echo "[错误] 复制到 /Applications 失败，请手动把 $APP 拖进「应用程序」。"
  read -r -p "按回车退出…" _
  exit 1
}
echo "安装完成！正在打开应用…"
open "/Applications/$APP"
echo "以后在「启动台 / 应用程序」中双击 Tesla Mark Panel 即可打开。"
echo "卸载：把 /Applications/$APP 拖到废纸篓。"
"""


def build_macos(zip_path: Path) -> tuple[Path, Path, Path | None]:
    appdir = DIST / f"{APP_NAME}.app"
    contents = appdir / "Contents"
    if appdir.exists():
        shutil.rmtree(appdir)
    (contents / "MacOS").mkdir(parents=True)
    (contents / "Resources" / "app").mkdir(parents=True)

    plist = {
        "CFBundleName": APP_NAME,
        "CFBundleDisplayName": APP_NAME,
        "CFBundleIdentifier": "com.mark.tesla-usb-root-panel",
        "CFBundleExecutable": "launch",
        "CFBundleIconFile": "icon.icns",
        "CFBundlePackageType": "APPL",
        "CFBundleShortVersionString": "1.0.2",
        "CFBundleVersion": "102",
        "LSMinimumSystemVersion": "10.15",
        "NSHighResolutionCapable": True,
        "CFBundleInfoDictionaryVersion": "6.0",
    }
    with (contents / "Info.plist").open("wb") as f:
        plistlib.dump(plist, f)
    shutil.copy2(ROOT / "assets" / "icon.icns", contents / "Resources" / "icon.icns")

    launcher = contents / "MacOS" / "launch"
    launcher.write_text(LAUNCH_SH, encoding="utf-8")
    launcher.chmod(0o755)

    with zipfile.ZipFile(zip_path) as z:
        for info in z.infolist():
            if info.is_dir():
                continue
            rel = info.filename[len(PREFIX):]
            target = contents / "Resources" / "app" / rel
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(z.read(info))
            if rel.startswith("scripts/") or rel in ("START-Mac.command", "INSTALL-Mac.command"):
                target.chmod(0o755)

    install_cmd = DIST / "INSTALL-Mac.command"
    install_cmd.write_text(INSTALL_MAC, encoding="utf-8")
    install_cmd.chmod(0o755)

    dmg = None
    if sys.platform == "darwin" and shutil.which("hdiutil"):
        stage = DIST / "_dmg_stage"
        if stage.exists():
            shutil.rmtree(stage)
        stage.mkdir()
        shutil.copytree(appdir, stage / f"{APP_NAME}.app", symlinks=True)
        shutil.copy2(install_cmd, stage / "INSTALL-Mac.command")
        (stage / "安装说明.txt").write_text(
            "Tesla USB Root · Mark 面板\n\n"
            "1. 把「Tesla Mark Panel.app」拖进「应用程序」，然后双击打开；\n"
            "   或双击 INSTALL-Mac.command 一键安装。\n"
            "2. 首次需要 Python 3.9+（python.org/downloads/macos/）。\n"
            "3. 若提示「无法打开，因为来自身份不明的开发者」：\n"
            "   在访达中右键点应用 → 打开 → 打开，一次即可。\n"
            "4. 面板只监听 127.0.0.1，不联网上传数据。\n",
            encoding="utf-8",
        )
        dmg = DIST / "Tesla-Mark-Panel-Mac.dmg"
        if dmg.exists():
            dmg.unlink()
        subprocess.run(
            ["hdiutil", "create", "-volname", "Tesla Mark Panel", "-srcfolder", str(stage),
             "-ov", "-format", "UDZO", str(dmg)],
            check=True, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE,
        )
        shutil.rmtree(stage)
    return appdir, install_cmd, dmg


def build_windows_bundled(zip_path: Path) -> Path | None:
    """把官方 Windows 嵌入式 Python 一起打进 ZIP，做到「解压双击即用，无需预装 Python」。"""
    runtime_zip = DIST / "_python_embed.zip"
    if not runtime_zip.is_file():
        return None
    out = DIST / "Tesla-Mark-Panel-Windows-NoPython.zip"
    with zipfile.ZipFile(zip_path) as src, zipfile.ZipFile(runtime_zip) as rt, \
            zipfile.ZipFile(out, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as dst:
        for info in src.infolist():
            if info.is_dir():
                continue
            dst.writestr(info, src.read(info))
        for info in rt.infolist():
            if info.is_dir():
                continue
            dst.writestr(PREFIX + "runtime/" + info.filename, rt.read(info))
        dst.writestr(PREFIX + "runtime/", b"")
    return out


def main() -> int:
    DIST.mkdir(parents=True, exist_ok=True)
    zip_path = DIST / "_payload.zip"
    make_payload_zip(zip_path)
    win = build_windows(zip_path)
    win_full = build_windows_bundled(zip_path)
    appdir, mac_cmd, dmg = build_macos(zip_path)
    zip_path.unlink()
    print("已生成：")
    for p in (win, win_full, appdir, mac_cmd, dmg):
        if p:
            print(f"  {p}  ({p.stat().st_size if p.is_file() else '目录'})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
