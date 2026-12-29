#!/bin/sh
# SR 显示增强（lane-smooth-tesla）持久化保活
# 仅在用户已启用、且两层 bind 挂载意外丢失时自动恢复；不碰其他功能与模型管理器。
# 用户点「回退原厂」会写 /var/car-menu/feature-state/lanesmooth.off，之后不再自动恢复。
LOG=/var/tmp/apviz-keepalive.log
APVA=/usr/tesla/UI/lib/libApVizGodot.so.1.0.0
APVZ=/usr/tesla/UI/assets/ap_visualization.zip
APVCA=/var/car-menu/libApVizGodot.patch
APVCZ=/var/car-menu/ap_visualization.patch
FSTATE=/var/car-menu/feature-state
MARK=/home/tesla/mark-apps.sh

log(){ echo "$(date) $*" >> "$LOG"; }

apv_layers(){
  awk -v t="$1" -v p="/car-menu/$2" '$5=="/var"{k++;v=$3} $5==t{n++;d[$3]=1;if($4!=p && $4!=p"//deleted")bad=1} END{if(k!=1||bad)exit 1;for(x in d)if(x!=v)exit 1;print n+0}' /proc/self/mountinfo
}

while :; do
  if [ -f "$FSTATE/lanesmooth.off" ]; then
    sleep 20; continue
  fi
  na=$(apv_layers "$APVA" libApVizGodot.patch 2>/dev/null || echo BAD)
  nz=$(apv_layers "$APVZ" ap_visualization.patch 2>/dev/null || echo BAD)
  # BAD 表示存在非预期挂载层（例如模型管理器正在切换模型），不干扰
  if [ "$na" = BAD ] || [ "$nz" = BAD ]; then
    sleep 20; continue
  fi
  if [ "$na" != 0 ] && [ "$nz" != 0 ]; then
    [ ! -f "$FSTATE/lanesmooth.on" ] && touch "$FSTATE/lanesmooth.on"
    sleep 20; continue
  fi
  [ -f "$FSTATE/lanesmooth.on" ] || { sleep 20; continue; }
  [ -f "$APVCA" ] && [ -f "$APVCZ" ] || { sleep 20; continue; }
  log "SR 增强挂载丢失(lib=$na zip=$nz)，执行自动恢复"
  sh "$MARK" apviz on >> "$LOG" 2>&1
  sleep 20
done
