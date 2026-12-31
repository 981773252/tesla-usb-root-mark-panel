#!/bin/sh
# [apviz-lock-model] 保持 Godot apviz（自定义车模）常驻，换档/退出 App 不再切回 Unreal 原厂车模
# 原理：/etc/sv/apviz/run 去掉 sv stop unreal-apviz；
#       /etc/sv/unreal-apviz/run 换成占位脚本（只确保 apviz 在跑，不启动 Unreal、不杀 apviz）
# 用 bind 挂载实现（根文件系统只读）。还原： sh /home/tesla/apviz-lock-model.sh off
D=/home/tesla/lockmodel
LOG=/var/tmp/apviz-lock-model.log
log(){ echo "$(date) $*" >> "$LOG"; }
if [ "$1" = "off" ]; then
  for s in apviz unreal-apviz; do
    t=/etc/sv/$s/run
    grep -q " $t " /proc/mounts && umount "$t" 2>/dev/null && log "unmounted $t"
  done
  log "off"
  exit 0
fi
[ -f "$D/apviz.run" ] && [ -f "$D/unreal-apviz.run" ] || exit 0
for s in apviz unreal-apviz; do
  t=/etc/sv/$s/run
  if ! grep -q " $t " /proc/mounts; then
    mount --bind "$D/$s.run" "$t" 2>/dev/null && log "bind $t"
  fi
  mount -o remount,exec "$t" 2>/dev/null || true
done
exit 0
