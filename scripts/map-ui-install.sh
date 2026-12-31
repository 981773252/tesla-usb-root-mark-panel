#!/bin/sh
# 分屏导航地图 UI（WebApp）一键注入 / 卸载
# 资源包：/var/car-menu/map-ui.tar.gz（随面板 car kit 下发，离线可用）
# 用法：sh /home/tesla/map-ui-install.sh [on|off|status]
ID=tesla.mapui
BUNDLE=/var/car-menu/map-ui.tar.gz
CTL=/opt/games/usr/appstore/bin/appstore-ctl.sh
MARK=/home/tesla/mark-apps.sh
STORE=/opt/games/usr/appstore/webapps/$ID
UI=/usr/tesla/UI/assets/web-apps/$ID
BACKUP=/var/car-menu/sideload-icons/$ID

sync_all(){
  [ -f "$CTL" ] && bash "$CTL" sync >/dev/null 2>&1
  [ -f "$MARK" ] && sh "$MARK" icons >/dev/null 2>&1
}

case "${1:-status}" in
  on|install)
    [ -f "$BUNDLE" ] || { echo "缺少资源包 $BUNDLE，请先在面板点「部署车机端」"; exit 1; }
    T=$(mktemp -d /tmp/mapui.XXXXXX) || exit 1
    tar -xzf "$BUNDLE" -C "$T" || { rm -rf "$T"; echo "资源包解压失败"; exit 1; }
    [ -f "$T/$ID/webapp.json" ] && [ -f "$T/$ID/http/index.html" ] || { rm -rf "$T"; echo "资源包结构不完整"; exit 1; }
    for d in "$STORE" "$UI" "$BACKUP"; do
      rm -rf "$d"
      cp -a "$T/$ID" "$d" || { rm -rf "$T"; echo "复制失败：$d"; exit 1; }
      chmod -R a+rX "$d" 2>/dev/null
      [ -f "$d/config" ] && chmod 755 "$d/config" 2>/dev/null
    done
    rm -rf "$T"
    sync_all
    echo ">> 分屏导航地图 UI 已注入（$ID）"
    echo "   如需立即刷新桌面，P 挡执行：sh $MARK reload"
    ;;
  off|remove)
    for d in "$STORE" "$UI" "$BACKUP"; do rm -rf "$d"; done
    sync_all
    echo ">> 分屏导航地图 UI 已卸载"
    ;;
  status)
    echo "[分屏导航地图 UI] $ID"
    echo "  资源包：$([ -f "$BUNDLE" ] && echo YES || echo NO)"
    echo "  商店目录：$([ -f "$STORE/webapp.json" ] && echo YES || echo NO)"
    echo "  页面目录：$([ -f "$UI/http/index.html" ] && echo YES || echo NO)"
    echo "  持久备份：$([ -f "$BACKUP/http/index.html" ] && echo YES || echo NO)"
    ;;
  *)
    echo "用法：sh $0 [on|off|status]"
    exit 1
    ;;
esac
