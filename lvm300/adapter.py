#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""把参考库 SZK01010101010101/tesla-rootssh 的 300.12 LVM 引擎接入本在线工具。

镜像布局 / blob / 代理 / 芯片调参 / LBA 常量全部逐字节沿用参考库 lvm_usb.py；
仅做两处与本工具对接的适配：
  1. sshkey 模块已改为读取本工具 rootssh_kit 的 id_tesla / id_rev（见 lvm300/sshkey.py）
  2. 代理末尾拉 fixip.sh 的 URL 附带本工具 HTTP:8000 的 token（否则会被本工具 404 拒绝）
"""
from __future__ import annotations

import contextlib
import io
import json
import os
import platform
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
PARENT = HERE.parent
for _p in (str(HERE), str(PARENT)):
    if _p not in sys.path:
        sys.path.insert(0, _p)

import lvm_usb  # noqa: E402

try:
    import rootssh_kit  # noqa: E402
except Exception:  # noqa: BLE001
    rootssh_kit = None


def fixip_token() -> str:
    if rootssh_kit is None:
        return ""
    try:
        return rootssh_kit.fixip_token()
    except Exception:  # noqa: BLE001
        return ""


def _with_token(text):
    """给参考库 ssh_agent.sh / 预埋触发命令里的 fixip.sh URL 附上本工具 HTTP token。"""
    tok = fixip_token()
    if not tok:
        return text
    if isinstance(text, bytes):
        return (text.replace(b'/fixip.sh"', ('/fixip.sh?t=%s"' % tok).encode("ascii"))
                    .replace(b'http://$H:8000/fixip.sh ',
                             ('http://$H:8000/fixip.sh?t=%s ' % tok).encode("ascii")))
    return (text.replace('/fixip.sh"', '/fixip.sh?t=%s"' % tok)
                .replace('http://$H:8000/fixip.sh ', 'http://$H:8000/fixip.sh?t=%s ' % tok))


def build_image(hosts="", port=2222, chip=lvm_usb.CHIP_AMD, agent="ssh",
                cmd=lvm_usb.AGENT_DEFAULT_CMD, cid=1):
    """与 lvm_usb.build_image 完全一致，只把 fixip URL 附上本工具的 token。"""
    orig_render = lvm_usb.render_agent
    orig_trigger = lvm_usb.trigger_cmd

    def render(hosts_, port_):
        return _with_token(orig_render(hosts_, port_))

    def trigger(ips_):
        return _with_token(orig_trigger(ips_))

    lvm_usb.render_agent = render
    lvm_usb.trigger_cmd = trigger
    try:
        return lvm_usb.build_image(hosts, port, chip, agent, cmd, cid)
    finally:
        lvm_usb.render_agent = orig_render
        lvm_usb.trigger_cmd = orig_trigger


def _call_json(fn, *args, **kwargs) -> dict:
    buf = io.StringIO()
    with contextlib.redirect_stdout(buf):
        rc = fn(*args, **kwargs)
    line = buf.getvalue().strip().splitlines()[-1] if buf.getvalue().strip() else "{}"
    try:
        res = json.loads(line)
    except Exception:  # noqa: BLE001
        res = {"ok": False, "msg": line or "无输出"}
    res["rc"] = rc
    return res


def write_device(dev: str, ips, port: int, chip: str, agent: str,
                 cmd: str, cid: int, trigger: bool) -> dict:
    # 「扇区邮箱 + 预埋触发命令（拉 fixip.sh）」：cmd 换成从 PC 拉 fixip.sh 的触发命令（附本工具 token）
    if trigger and agent == "sector":
        cmd = _with_token(lvm_usb.trigger_cmd(list(ips or [])))
    orig_build = lvm_usb.build_image

    def patched(*a, **kw):
        return build_image(*a, **kw)

    lvm_usb.build_image = patched
    try:
        if platform.system() == "Windows":
            return _win_write(dev, " ".join(ips or []), port, chip, agent, cmd, cid, trigger)
        return _call_json(lvm_usb.cmd_write, dev, ips, port, True, chip, agent, cmd, cid)
    finally:
        lvm_usb.build_image = orig_build


def inspect_device(dev: str) -> dict:
    if platform.system() == "Windows":
        return _win_inspect(dev)
    return _call_json(lvm_usb.cmd_inspect, dev)


def send_cmd(dev: str, cmd: str, cid=None) -> dict:
    if platform.system() == "Windows":
        return _win_send_cmd(dev, cmd, cid)
    return _call_json(lvm_usb.cmd_send_cmd, dev, cmd, cid)


# ── Windows 裸盘读写（等价 win/LvmDisk.cs，复用 helper.py 的 _open_device） ──────
def _win_device(dev: str) -> str:
    s = str(dev or "").strip()
    if not s:
        raise ValueError("未指定磁盘设备")
    if s.startswith("\\\\.\\") or s.startswith("/"):
        return s
    if s.upper().startswith("PHYSICALDRIVE"):
        return "\\\\.\\" + s
    if s.isdigit():
        return "\\\\.\\PhysicalDrive" + s
    return s


def _win_read(dev: str, off: int, n: int) -> bytes:
    import helper
    fd = helper._open_device(dev, False)
    try:
        if hasattr(os, "pread"):
            out = bytearray()
            while len(out) < n:
                chunk = os.pread(fd, n - len(out), off + len(out))
                if not chunk:
                    break
                out.extend(chunk)
            return bytes(out)
        os.lseek(fd, off, os.SEEK_SET)
        return os.read(fd, n)
    finally:
        os.close(fd)


def _win_write_raw(dev: str, off: int, data: bytes) -> None:
    import helper
    fd = helper._open_device(dev, True)
    try:
        written = helper._write_at(fd, data, off)
        if written != len(data):
            raise IOError("写盘短写：%d / %d" % (written, len(data)))
    finally:
        os.close(fd)


def _win_write(dev: str, hosts: str, port: int, chip: str, agent: str,
               cmd: str, cid: int, trigger: bool) -> dict:
    try:
        path = _win_device(dev)
        raw, ag = build_image(hosts, port, chip, agent, cmd, cid)
        import helper
        fd = helper._open_device(path, False)
        try:
            sectors, _ = helper.device_geometry(fd, path)
            total = sectors * 512
        finally:
            os.close(fd)
        if total < lvm_usb.IMG_SIZE:
            return {"ok": False, "msg": "U 盘只有 %.1f MB（< 128 MiB），放不下 LVM 镜像"
                    % (total / 1e6)}
        step = 4 * 1024 * 1024
        for i in range(0, len(raw), step):
            _win_write_raw(path, i, raw[i:i + step])
        hb = _win_read(path, 0, lvm_usb.BLOB_BYTES)
        agb = _win_read(path, lvm_usb.AGENT_LBA * 512, len(ag))
        if hb != raw[:lvm_usb.BLOB_BYTES] or agb != ag:
            return {"ok": False, "msg": "回读校验失败（blob=%s / agent=%s）"
                    % (hb == raw[:lvm_usb.BLOB_BYTES], agb == ag)}
        return {"ok": True, "device": path, "size": lvm_usb.IMG_SIZE,
                "agent": agent, "agent_bytes": len(ag), "chip": chip,
                "blob_sha256": lvm_usb.blob_sha256(chip), "hosts": hosts, "port": port}
    except Exception as exc:  # noqa: BLE001
        return {"ok": False, "msg": str(exc)}


def _win_inspect(dev: str) -> dict:
    try:
        path = _win_device(dev)
        head = _win_read(path, 0, lvm_usb.BLOB_BYTES)
        agent = _win_read(path, lvm_usb.AGENT_LBA * 512, lvm_usb.AGENT_BYTES)
        mark = _win_read(path, lvm_usb.RAN_MARK_LBA * 512, 512)
        kind = lvm_usb.agent_kind(agent)
        chip = lvm_usb.chip_of_blob(head)
        hosts = ""
        import re
        m = re.search(rb'(?m)^REV_HOSTS="([^"]*)"$', agent)
        if m:
            hosts = m.group(1).decode("ascii", "replace")
        r = {"ok": True, "device": path, "is_lvm_boot": bool(chip), "chip": chip,
             "agent_mode": kind, "has_agent": agent.startswith(b"#!/bin/sh"),
             "ran": bool(mark) and mark[0] == lvm_usb.RAN_MARK,
             "marker_byte": mark[0] if mark else None, "hosts": hosts,
             "agent_head": agent[:64].decode("ascii", "replace").split("\n")[0]}
        if kind == "sector":
            r["cmd"] = lvm_usb._text(_win_read(path, lvm_usb.CMD_LBA * 512, 512), 512)
            r["status"] = lvm_usb._text(_win_read(path, lvm_usb.STAT_LBA * 512, 512), 64)
            out_txt = lvm_usb._text(_win_read(path, lvm_usb.OUT_LBA * 512,
                                              lvm_usb.OUT_SECTORS * 512), 4096)
            r["out"] = out_txt
            r["root_confirmed"] = "uid=0(root)" in out_txt
            r["flags"] = {str(lba): lvm_usb._text(_win_read(path, lba * 512, 512), 16)
                          for lba in lvm_usb.AGENT_FLAG_LBAs}
        return r
    except Exception as exc:  # noqa: BLE001
        return {"ok": False, "msg": str(exc)}


def _win_send_cmd(dev: str, cmd: str, cid=None) -> dict:
    try:
        path = _win_device(dev)
        old = _win_read(path, lvm_usb.CMD_LBA * 512, 512)
        if cid is None:
            oldid = lvm_usb._text(old).split("\n", 1)[0].strip()
            cid = (int(oldid) + 1) if oldid.isdigit() else 1
        payload = (str(int(cid)) + "\n" + cmd).encode("utf-8")
        if len(payload) > lvm_usb.SECTOR - 2:
            return {"ok": False, "msg": "命令太长（%d B，上限 510 B）" % len(payload)}
        _win_write_raw(path, lvm_usb.CMD_LBA * 512,
                       payload + b" " * (lvm_usb.SECTOR - len(payload)))
        back = _win_read(path, lvm_usb.CMD_LBA * 512, 512)
        okv = back.startswith(payload)
        return {"ok": okv, "id": int(cid), "cmd": cmd, "device": path,
                "readback": lvm_usb._text(back, 120)}
    except Exception as exc:  # noqa: BLE001
        return {"ok": False, "msg": str(exc)}
