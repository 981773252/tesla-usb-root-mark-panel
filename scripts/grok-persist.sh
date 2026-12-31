#!/bin/sh
# Grok 原生助手持久化看护：
#  - 保持沙箱 hosts/CA 绑定、features/grok
#  - 保持 Grok 相关数据值为 true
#  - 保持 car-assist 为 grok 模式
#  - 保持 "Hey Grok" 自定义唤醒词注册
# [usb-autoinstall] 只有启用过 Grok 才看护（未启用时不动 car-assist）
[ -f /home/tesla/u/state/grok.on ] || exit 0
export DBUS_SYSTEM_BUS_ADDRESS=unix:path=/var/run/dbus/system_bus_socket
LOG=/var/tmp/grok-persist.log
PIDFILE=/var/run/grok-persist.pid
if [ -f "$PIDFILE" ]; then
  P=$(cat "$PIDFILE" 2>/dev/null)
  if [ -n "$P" ] && kill -0 "$P" 2>/dev/null && [ "$P" != "$$" ]; then exit 0; fi
fi
echo $$ > "$PIDFILE"
trap 'rm -f "$PIDFILE"' EXIT
log() { echo "$(date '+%m-%d %H:%M:%S') $*" >> "$LOG"; }
log "start"
# 兼容旧版：旧版把 sandbox-car-assist.vars bind 挂载到 /etc/sandbox.d/vars/car-assist.vars。
# 该文件被挂载后，PlaidBox 同步内存盘时 rm -rf 会 EBUSY 中止（set -e），
# 导致 /etc/sandbox.d/vars 只剩 car-assist.vars、chromium 找不到 profile，商店/网页应用全部打不开。
if grep -q " /etc/sandbox.d/vars/car-assist.vars " /proc/mounts 2>/dev/null; then
  umount -l /etc/sandbox.d/vars/car-assist.vars 2>/dev/null || true
  log "umount legacy bind sandbox vars"
fi
while true; do
  [ -f /home/tesla/u/state/grok.on ] || { log "grok.on removed, exit"; exit 0; }
  # 1) 沙箱 vars：拷贝覆盖（不再 bind 挂载）
  if [ -f /var/etc/grok-gw/sandbox-car-assist.vars ] && [ -d /etc/sandbox.d/vars ]; then
    if ! cmp -s /var/etc/grok-gw/sandbox-car-assist.vars /etc/sandbox.d/vars/car-assist.vars 2>/dev/null; then
      cp -f /var/etc/grok-gw/sandbox-car-assist.vars /etc/sandbox.d/vars/car-assist.vars 2>/dev/null && chmod 644 /etc/sandbox.d/vars/car-assist.vars 2>/dev/null && log "copy sandbox vars"
    fi
  fi
  # 2) features/grok
  [ -f /var/etc/features/grok ] || { touch /var/etc/features/grok 2>/dev/null && log "touch features/grok"; }
  # 3) 数据值
  for k in FEATURE_enableGrokEarlyAccess FEATURE_enableGrokForcedOverride GUI_featureGrokEnabled GUI_wakeWordEnabled; do
    v=$(dbus-send --system --print-reply --dest=com.tesla.CenterDisplayDbus /LocalDataValue com.tesla.LocalDataValue.DataGetValueRequest string:$k 2>/dev/null | tail -1 | sed -n 's/.*"\(.*\)".*/\1/p')
    if [ "$v" != "true" ]; then
      /usr/local/bin/sdv "$k" true >/dev/null 2>&1
      log "sdv $k true (was '$v')"
    fi
  done
  # 4) 自定义唤醒词由车机 GUI/云端流程负责，这里不再直接注册（缺 verifyData 会失败）
  # 5) car-assist 模式
  if ! ps aux 2>/dev/null | grep "car-assist --" | grep -v grep | grep -q -- "--ass=grok"; then
    log "car-assist not grok -> restart"
    /sbin/sv restart car-assist >/dev/null 2>&1
    sleep 3
  fi
  sleep 4
done
