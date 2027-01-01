#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""300.12 LVM 代理用的本机 SSH 密钥（与在线工具 rootssh_kit 共用同一套密钥）。

参考库 lvm_usb.py 直接 import sshkey 的 pubkey("id_tesla") / privkey("id_rev")；
这里把这两个函数接到本工具的 rootssh_kit.runtime_dir()/ssh 上，
保证 300.12 LVM 盘装出的 sshd:2222 / revwatch 与在线工具的 HTTP:8000 + 反向 SSH:2222 完全匹配。
"""
from __future__ import annotations

import sys
from pathlib import Path

_PARENT = str(Path(__file__).resolve().parent.parent)
if _PARENT not in sys.path:
    sys.path.insert(0, _PARENT)

import rootssh_kit  # noqa: E402

NAMES = ("id_tesla", "id_rev", "host_rev_key")


def appdata_dir() -> str:
    return str(rootssh_kit.runtime_dir())


def key_dir() -> str:
    return str(rootssh_kit.keys_dir())


def ensure() -> str:
    rootssh_kit.ensure_keys()
    return key_dir()


def path(name: str) -> str:
    return str(rootssh_kit.keys_dir() / name)


def pubkey(name: str = "id_tesla") -> str:
    ensure()
    return Path(path(name + ".pub")).read_text(encoding="ascii").strip()


def privkey(name: str = "id_rev") -> str:
    ensure()
    return Path(path(name)).read_text(encoding="ascii").strip()


def main() -> None:
    import argparse
    import json
    ap = argparse.ArgumentParser()
    ap.add_argument("--json", action="store_true")
    a = ap.parse_args()
    d = ensure()
    if a.json:
        print(json.dumps({"dir": d, "id_tesla": path("id_tesla"),
                          "id_tesla_pub": pubkey("id_tesla"),
                          "id_rev_priv": privkey("id_rev")}))
    else:
        print(d)


if __name__ == "__main__":
    main()
