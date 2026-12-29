#!/bin/sh
# 车辆模型订阅 / MCU2-Model-Manager 管理（面板 ⑦ 车辆模型用）
# 只做 mount --bind 覆盖，不写原厂分区；重启车机自动恢复原厂。
MM=/home/thirdparty/apviz-models
SCRIPTS=$MM/scripts
STATE=$MM/data/state
SOURCES=$STATE/sources.json
PKG=/tmp/model-manager/MCU2-Model-Manager-0.2.0.tar.gz
REL=https://github.com/DooperJ/MCU2-Model-Manager/releases/download/v0.2.0/MCU2-Model-Manager-0.2.0.tar.gz
PKG_SIZE=2351779
ZIP=/usr/tesla/UI/assets/ap_visualization.zip
REPO_Y=https://github.com/rapRabbit/tesla-apviz-models-y
REPO_TY=https://github.com/Zhangtaiy/tesla-apviz-models-ty
# 车机 AppArmor 给 /usr/bin/jq 加了 profile，禁止它读取任意路径（连 /etc/hostname 都 DENIED），
# 因此订阅源一律用纯 shell 读写，不调用 jq，否则订阅会静默失效、订阅数恒为 0。

src_init(){
  mkdir -p "$STATE"
  [ -f "$SOURCES" ] || echo '{"sources":[]}' > "$SOURCES"
}
src_list(){
  src_init
  grep -o '"link"[[:space:]]*:[[:space:]]*"[^"]*"' "$SOURCES" 2>/dev/null |
    sed 's/^"link"[[:space:]]*:[[:space:]]*"//; s/"$//'
}
src_write(){
  { printf '{"sources":['
    first=1
    for l in "$@"; do
      [ -n "$l" ] || continue
      [ "$first" = 1 ] || printf ','
      printf '{"link":"%s"}' "$l"
      first=0
    done
    printf ']}\n'
  } > "$SOURCES.tmp" && mv -f "$SOURCES.tmp" "$SOURCES"
}
src_add(){
  link="$1"
  [ -n "$link" ] || { echo "  !! 缺少仓库地址，订阅未执行"; return 1; }
  src_init
  if src_list | grep -Fxq "$link"; then echo "  已订阅：$link"; return 0; fi
  set -- $(src_list) "$link"
  src_write "$@" || { echo "  !! 写入订阅失败"; return 1; }
  echo "  已订阅：$link"
}
src_del(){
  link="$1"
  src_init
  keep=""
  for l in $(src_list); do [ "$l" = "$link" ] || keep="$keep $l"; done
  src_write $keep || { echo "  !! 写入订阅失败"; return 1; }
  echo "  已取消订阅：$link"
}
src_hup(){
  if pkill -HUP -x apviz-modelsd 2>/dev/null; then
    echo "  已通知管理器重载订阅源"
  else
    echo "  !! 管理器服务没在跑：订阅已保存，但车机还读不到。请到「② 车机配置开关」点「车辆模型管理器 → 安装启动」。"
  fi
}
svc_up(){ pgrep -x apviz-modelsd >/dev/null 2>&1; }
mount_layers(){ grep -c " $ZIP " /proc/mounts 2>/dev/null || echo 0; }

status(){
  echo "[车辆模型] 固件 $(cat /etc/customer-version 2>/dev/null) / $(cat /etc/product-platform 2>/dev/null)"
  ins=NO; [ -f "$SCRIPTS/start.sh" ] && ins=YES
  svc=NO; svc_up && svc=YES
  echo "  管理器=$ins 服务=$svc 订阅数=$(src_list | wc -l) 挂载层=$(mount_layers)"
  echo "  MODELSTATE installed=$ins svc=$svc car=MODEL_Y"
  echo "[订阅仓库]"
  n=0
  for l in $(src_list); do echo "  SOURCE $l"; n=$((n+1)); done
  [ "$n" = 0 ] && echo "  （还没有订阅，点网页端「订阅」添加）"
  echo "[底层包] 当前=$([ "$(mount_layers)" != 0 ] && echo 已挂载 || echo 原厂)  sha256=$(sha256sum "$ZIP" 2>/dev/null | cut -d' ' -f1 | cut -c1-16)…"
  echo "  提示：原厂包同时含 Ego/Bayberry/Bayberry.tscn（焕新 Y）与 Ego/3/Model_3.tscn（Model 3），"
  echo "        两个仓库的 requires.cars 分别是 MODEL_Y 与 MODEL_3，管理器会按车型过滤。"
  echo "[之前装过的功能 / 补丁仓库]"
  [ -x /home/tesla/mark-apps.sh ] && sh /home/tesla/mark-apps.sh feature status 2>/dev/null || true
}

pkg_ok(){
  [ -s "$PKG" ] && [ "$(stat -c %s "$PKG" 2>/dev/null)" = "$PKG_SIZE" ] && tar -tzf "$PKG" >/dev/null 2>&1
}
fetch_pkg(){
  mkdir -p /tmp/model-manager
  pkg_ok && return 0
  # 大小对但内容坏：删掉重下；大小不足：断点续传补齐（GitHub 大文件常被截断）
  [ "$(stat -c %s "$PKG" 2>/dev/null)" = "$PKG_SIZE" ] && rm -f "$PKG"
  i=0
  while [ "$i" -lt 6 ]; do
    pkg_ok && return 0
    i=$((i+1))
    echo "  下载安装包（第 $i 次，已有 $(stat -c %s "$PKG" 2>/dev/null || echo 0) / $PKG_SIZE 字节）"
    curl -sL -C - --max-time 200 -o "$PKG" "$REL" >/dev/null 2>&1 || true
  done
  pkg_ok && return 0
  echo "  安装包还没下完整（网络中断），已保留已下载部分；再点一次「安装启动」会继续补齐"
  return 1
}
install_mgr(){
  [ -f "$SCRIPTS/start.sh" ] && { echo "  已安装，跳过（如需升级先卸载或用新版安装包）"; return 0; }
  echo "  检查安装包"
  fetch_pkg || return 1
  echo "  校验并解压安装包"
  tar -xzf "$PKG" -C /tmp/model-manager || return 1
  echo "  执行 install.sh（不会重启 QtCar）"
  sh /tmp/model-manager/MCU2-Model-Manager/install.sh || return 1
  echo "  安装完成。下一步点「启动」，首次或重启后还要点「注册图标」（会黑屏约 10 秒，请 P 挡）"
}

restore(){
  echo ">> 回退到原厂模型（会同时卸掉 SR 显示增强的 bind 层）"
  n=0
  while grep -q " $ZIP " /proc/mounts 2>/dev/null; do
    umount "$ZIP" 2>/dev/null || { umount -l "$ZIP" 2>/dev/null || break; }
    n=$((n+1)); [ "$n" -gt 12 ] && break
  done
  echo "  卸载层数=$n"
  /sbin/sv restart apviz >/dev/null 2>&1 || true
  echo "  apviz 已重启，当前层=$(mount_layers)  原厂哈希=$(sha256sum "$ZIP" 2>/dev/null | cut -d' ' -f1 | cut -c1-16)…"
}

case "${1:-status}" in
  status|all)   status ;;
  install)      install_mgr ;;
  start)        [ -f "$SCRIPTS/start.sh" ] && sh "$SCRIPTS/start.sh" || echo "未安装管理器" ;;
  register)     [ -f "$SCRIPTS/register.sh" ] && sh "$SCRIPTS/register.sh" || echo "未安装管理器" ;;
  stop)         [ -f "$SCRIPTS/stop.sh" ] && sh "$SCRIPTS/stop.sh" || echo "未安装管理器" ;;
  restore)      restore ;;
  sources)      echo "[订阅仓库]"; for l in $(src_list); do echo "  SOURCE $l"; done ;;
  subscribe)    src_add "${2:-}" && src_hup; status ;;
  unsubscribe)  src_del "${2:-}" && src_hup; status ;;
  car)          echo "[车型] 当前车机=MODEL_Y（焕新 Y / Bayberry）"; echo "  Model 3 底层仓库 $REPO_TY 的 requires.cars=MODEL_3，在本车会被管理器过滤；"; echo "  要在本车使用需按 Bayberry.tscn / Model_Y.gd / 24 个轮毂场景重新打包 Y 适配版。" ;;
  features)     echo "[历史功能状态]";
                dv(){ dbus-send --system --print-reply=literal --dest=com.tesla.Debug /Debug com.tesla.Debug.get_data_value string:"$1" 2>/dev/null | tail -1 | tr -d ' \r\n'; };
                for p in "autoshift GUI_autoshiftDR" "fsdcontrol GUI_fsdControlEnabled" "summon GUI_smartSummonLeashTravelMeters" "livecam-car FEATURE_CamViewerServiceEnabled"; do
                  set -- $p; echo "  FEATURESTATE $1 $(dv "$2")"
                done;
                echo "  补丁文件：$(ls /var/car-menu/*.patch 2>/dev/null | wc -l) 个（libGUI / libVAPI / libApVizGodot / ap_visualization …）" ;;
  *)  echo "用法: sh mark-models.sh [status|install|start|register|stop|restore|sources|subscribe <仓库URL>|unsubscribe <仓库URL>|car]"; echo "  Y 仓库:  $REPO_Y"; echo "  M3 仓库: $REPO_TY" ;;
esac
