#!/bin/sh
# 车机重启后自动恢复：补丁 bind 挂载 + 服务重启 + 数据值（由 fixip.sh 或手动触发）
LOG=/var/tmp/autorestore.log
exec >> "$LOG" 2>&1
echo "=== autorestore $(date) ==="
[ -e /sys/kernel/security/xpin/enforce ] && echo 0 > /sys/kernel/security/xpin/enforce
SRV=/usr/tesla/UI/bin/QtCarServer
if [ -f /var/car-menu/QtCarServer.patch ]; then
  grep -q " $SRV " /proc/mounts || mount --bind /var/car-menu/QtCarServer.patch "$SRV"
fi
grep -q " /usr/tesla/UI/lib/libQtCarGUI.so.1.0.0 " /proc/mounts || mount --bind /var/car-menu/libGUI.patch /usr/tesla/UI/lib/libQtCarGUI.so.1.0.0
grep -q " /usr/tesla/UI/lib/libQtCarVAPI.so.1.0.0 " /proc/mounts || mount --bind /var/car-menu/libVAPI.patch /usr/tesla/UI/lib/libQtCarVAPI.so.1.0.0
grep -q " /usr/tesla/UI/lib/libQtCarUtils.so.1.0.0 " /proc/mounts || mount --bind /var/car-menu/libUtils.patch /usr/tesla/UI/lib/libQtCarUtils.so.1.0.0
RUN=/etc/sv/hermes-livestream/run
HLRUN=/var/car-menu/mark-apps-bundle/livecam/hl_run.patched
[ -f "$HLRUN" ] || HLRUN=/var/tmp/infoz_livecam_patch/hl_run.patched
if [ -f "$HLRUN" ] && [ ! -f /var/car-menu/feature-state/livecam-car.off ]; then
  grep -q " $RUN " /proc/mounts || mount --bind "$HLRUN" "$RUN"
fi
# /var 分区带 noexec，bind 后必须 remount,exec，否则 QtCar 起不来只剩 T 标
for t in "$SRV" /usr/tesla/UI/lib/libQtCarGUI.so.1.0.0 /usr/tesla/UI/lib/libQtCarVAPI.so.1.0.0 /usr/tesla/UI/lib/libQtCarUtils.so.1.0.0 "$RUN"; do
  mount -o remount,exec "$t" 2>/dev/null || true
done
mkdir -p /tmp/dashcam
LIVECAM_OFF=/var/car-menu/feature-state/livecam-car.off
if [ ! -f "$LIVECAM_OFF" ]; then
  printf '\n' > /tmp/dashcam/remote_dashcam_enabled
  chown tesla:tesla /tmp/dashcam/remote_dashcam_enabled 2>/dev/null || true
  chmod 770 /tmp/dashcam/remote_dashcam_enabled 2>/dev/null || true
else
  rm -f /tmp/dashcam/remote_dashcam_enabled
fi
/sbin/sv up hermes-livestream 2>/dev/null || true
/sbin/sv restart qtcar-carserver 2>/dev/null || true
/sbin/sv restart qtcar 2>/dev/null || true
/sbin/sv restart qtcar-vehicle 2>/dev/null || true
sleep 20
for i in 1 2 3 4 5; do
  if [ ! -f "$LIVECAM_OFF" ]; then
    for k in FEATURE_CamViewerServiceEnabled GUI_CamViewerServiceEnabled GUI_mobileCameraAccessEnabled GUI_mobileAccessEnabled FEATURE_webcamEnabled; do
      /usr/local/bin/sdv $k true >/dev/null 2>&1 || true
    done
  fi
  if [ ! -f /var/car-menu/feature-state/autoshift.off ]; then
    /usr/local/bin/sdv GUI_autoshiftDR true >/dev/null 2>&1 || true
  fi
  for k in FEATURE_enableGrokEarlyAccess FEATURE_enableGrokForcedOverride; do
    /usr/local/bin/sdv $k true >/dev/null 2>&1 || true
  done
  /usr/local/bin/sdv MEDIA_needAuthToken false >/dev/null 2>&1 || true
  sleep 2
done
# --- PlaidBox 应用商店 ---
# --- Grok home shard + auth gate (repo grok-eu.sh) ---
mkdir -p /tmp/car-assist
rm -f /tmp/car-assist/force-na /tmp/car-assist/force-eu /tmp/car-assist/force-cn
touch /tmp/car-assist/force-cn
/sbin/sv restart car-assist 2>/dev/null || true
rm -rf /service/grok-keepalive
mkdir -p /service/grok-keepalive
printf '#!/bin/sh\nexec /bin/sh /home/tesla/grok-keepalive-loop.sh\n' > /service/grok-keepalive/run
chmod +x /service/grok-keepalive/run

bash /opt/games/usr/appstore/bin/appstore-ctl.sh enable 2>&1 | tail -1
echo THAWED > /sys/fs/cgroup/freezer/chromium/freezer.state 2>/dev/null
# --- AllPlay 无线 CarPlay（/tmp 重启即失，从持久包重新展开）---
if [ -f /var/car-menu/allplay-tesla-deploy.tar.gz ]; then
  mkdir -p /sys/fs/cgroup/memory/allplay
  echo 2147483648 > /sys/fs/cgroup/memory/allplay/memory.memsw.limit_in_bytes 2>/dev/null
  echo 2147483648 > /sys/fs/cgroup/memory/allplay/memory.limit_in_bytes 2>/dev/null
  echo $$ > /sys/fs/cgroup/memory/allplay/cgroup.procs 2>/dev/null
  cd /tmp && tar xzf /var/car-menu/allplay-tesla-deploy.tar.gz && sh /tmp/allplay-tesla/restart_media.sh 2>&1 | tail -3
fi
# --- SR 显示增强（lane-smooth-tesla）持久化恢复 + 保活 ---
if [ -f /var/car-menu/feature-state/lanesmooth.on ] && [ ! -f /var/car-menu/feature-state/lanesmooth.off ] && [ -f /home/tesla/mark-apps.sh ]; then
  sh /home/tesla/mark-apps.sh apviz on 2>&1 | tail -5
fi
mkdir -p /service/apviz-keepalive
printf '#!/bin/sh\nexec /bin/sh /home/tesla/apviz-keepalive.sh\n' > /service/apviz-keepalive/run
chmod +x /service/apviz-keepalive/run
/sbin/sv start apviz-keepalive >/dev/null 2>&1 || true
echo "autorestore done"
# --- Native Grok voice bypass (car mic -> Mac whisper+GPT -> car speaker) ---
mkdir -p /service/grok-native-bridge
printf "#!/bin/sh\nexec /bin/sh /home/tesla/grok-native-bridge.sh\n" > /service/grok-native-bridge/run
chmod +x /service/grok-native-bridge/run
