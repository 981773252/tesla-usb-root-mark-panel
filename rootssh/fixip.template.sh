#!/bin/sh
# 车机开机自动拉起：独立 sshd 2222 + 反向 SSH 隧道守护
# 放在 /home/tesla/fixip.sh（/home 重启后保留），由 U 盘命令 "sh /home/tesla/fixip.sh" 触发
# 密钥与 IP/MAC 在电脑端运行时注入。
RES=/tmp/rev_res.txt
: > "$RES"
log(){ echo "$@" >> "$RES"; }
log "=== fixip setup $(date) ==="
log "uid=$(id)"
log "owner=__PC_MAC__ __PC_IPS__"
# 清理上次触发命令下载到一半的临时文件，避免残留旧脚本
rm -f /home/tesla/fixip.sh.n*
# udevd cgroup 默认仅 200MB：UDEV 触发的 ssh/revwatch 会全部计入，隧道 ssh 会被 OOM 杀掉
M=/sys/fs/cgroup/memory/udevd
[ -d "$M" ] && { echo 4294967296 > "$M/memory.memsw.limit_in_bytes" 2>/dev/null; echo 2147483648 > "$M/memory.limit_in_bytes" 2>/dev/null; }


# 先清理可能僵死的旧 sshd / revwatch，避免 2222 端口被半死进程占住
for P in $(ps -w 2>/dev/null | awk '/[s]shd/ && !/awk/ {print $1}'); do kill -9 "$P" 2>/dev/null; done
for P in $(ps -w 2>/dev/null | awk '/[r]evwatch.sh/ && !/awk/ {print $1}'); do kill -9 "$P" 2>/dev/null; done
# 旧的 -R 反向隧道 ssh 进程（id_rev）不会随 revwatch 一起退出，必须清掉，否则会占住电脑端 2200
for P in $(ps -w 2>/dev/null | awk '/[i]d_rev/ && /ssh/ {print $1}'); do kill -9 "$P" 2>/dev/null; done
# /proc 兜底：某些精简版 ps 不显示完整命令行；连旧版/系统残留的 sshd 一起清掉
for D in /proc/[0-9]*; do
  [ -r "$D/cmdline" ] || continue
  C=$(tr '\0' ' ' < "$D/cmdline" 2>/dev/null)
  P=${D##*/}
  [ "$P" = "$$" ] && continue
  case "$C" in
    *fixip.sh*|*curl*|*awk*) continue ;;
    *sshd*|*revwatch.sh*|*id_rev*)
      kill -9 "$P" 2>/dev/null
      ;;
  esac
done
rm -f /tmp/revwatch.pid /tmp/sshd_tesla.pid
sleep 2

mkdir -p /home/tesla/.ssh /root/.ssh /var/run/sshd /tmp
chmod 755 /var/run/sshd 2>/dev/null

cat > /home/tesla/.ssh/authorized_keys <<'EOF'
__TESLA_AUTH_PUBKEY__
EOF
cp /home/tesla/.ssh/authorized_keys /root/.ssh/authorized_keys
chmod 700 /home/tesla/.ssh /root/.ssh
chmod 600 /home/tesla/.ssh/authorized_keys /root/.ssh/authorized_keys

cat > /home/tesla/.ssh/id_rev <<'EOF'
__REV_PRIVATE_KEY__
EOF
chmod 600 /home/tesla/.ssh/id_rev

# 恢复出厂后系统 host key 可能丢失，改用 /home 下自带密钥兜底
if [ ! -f /var/etc/ssh/ssh_host_ed25519_key ]; then
  if [ ! -f /home/tesla/.ssh/host_ed25519_key ]; then
    /usr/bin/ssh-keygen -q -t ed25519 -f /home/tesla/.ssh/host_ed25519_key -N '' 2>>"$RES"
  fi
  HOSTKEY=/home/tesla/.ssh/host_ed25519_key
else
  HOSTKEY=/var/etc/ssh/ssh_host_ed25519_key
fi

cat > /home/tesla/.ssh/sshd_tesla.conf <<EOF
Port 2222
ListenAddress 127.0.0.1
HostKey $HOSTKEY
PermitRootLogin yes
PubkeyAuthentication yes
PasswordAuthentication no
KbdInteractiveAuthentication no
AuthorizedKeysFile /home/tesla/.ssh/authorized_keys
StrictModes no
MaxStartups 100:50:200
PerSourcePenalties no
LoginGraceTime 30
PidFile /tmp/sshd_tesla.pid
Subsystem sftp internal-sftp
EOF
: > /tmp/sshd_tesla.log
chmod 600 /home/tesla/.ssh/sshd_tesla.conf
chown -R tesla:tesla /home/tesla/.ssh
log "hostkey=$HOSTKEY"
/usr/sbin/sshd -t -f /home/tesla/.ssh/sshd_tesla.conf >>"$RES" 2>&1
log "sshd_test_rc=$?"
/usr/sbin/sshd -f /home/tesla/.ssh/sshd_tesla.conf -E /tmp/sshd_tesla.log >>"$RES" 2>&1
sleep 1
log "sshd2222=$(ss -lnt 2>/dev/null | grep ':2222 ' | head -1)"
log "sshd_log=$(tail -6 /tmp/sshd_tesla.log 2>/dev/null | tr '\n' ';')"

cat > /home/tesla/revwatch.sh.new <<'EOF'
#!/bin/sh
PIDFILE=/tmp/revwatch.pid
if [ -f "$PIDFILE" ]; then
  P=$(cat "$PIDFILE" 2>/dev/null)
  if [ -n "$P" ] && kill -0 "$P" 2>/dev/null && [ "$P" != "$$" ]; then exit 0; fi
fi
echo $$ > "$PIDFILE"
trap 'rm -f "$PIDFILE"' EXIT
LOG=/home/tesla/revwatch.log
SSH=/usr/bin/ssh
KEY=/home/tesla/.ssh/id_rev
CONF=/home/tesla/.ssh/sshd_tesla.conf
echo "=== revwatch start $(date) ===" >> "$LOG"
# 清掉上一次残留的隧道 ssh 进程（否则会占住电脑端 2200，新连接被拒）
for P in $(ps -w 2>/dev/null | awk '/[i]d_rev/ && /ssh/ {print $1}'); do kill -9 "$P" 2>/dev/null; done
while true; do
  mkdir -p /var/run/sshd
  chmod 755 /var/run/sshd 2>/dev/null
  if ! /sbin/ss -lnt 2>/dev/null | grep -q ':2222 '; then
    /usr/sbin/sshd -f "$CONF" -E /tmp/sshd_tesla.log >> "$LOG" 2>&1
  fi
  # 自动发现电脑：ARP 按电脑 MAC → 默认网关（手机/Windows 热点时电脑即网关）
  # → U 盘里预置的电脑 IP；每 2 轮扫描本机所有非回环 /24 网段（32 并发，倒序）
  CAND=""
  IPMAC=$(ip neigh 2>/dev/null | awk '$5=="__PC_MAC__" {print $1}' | head -1)
  [ -n "$IPMAC" ] && CAND="$IPMAC "
  GW=$(ip route 2>/dev/null | awk '/default/ {print $3}' | head -1)
  [ -n "$GW" ] && CAND="$CAND $GW "
  CAND="$CAND __PC_IPS__"
  SCAN=$(( $(cat /tmp/revwatch.scan 2>/dev/null || echo 0) + 1 ))
  echo "$SCAN" > /tmp/revwatch.scan
  if [ $((SCAN % 2)) = 0 ]; then
    for SUB in $(ip -4 addr 2>/dev/null | awk '/inet /&&!/127\./&&!/169\.254\./{sub(/\.[0-9]+\/.*/,"",$2);print $2}' | sort -u); do
      for i in $(seq 254); do
        (curl -fsS -m 1 "http://$SUB.$i:__HTTP_PORT__/healthz" >/dev/null 2>&1 && echo "$SUB.$i" >> /tmp/revwatch.found) &
        [ $((i%32)) = 0 ] && wait
      done
      wait
    done
    if [ -f /tmp/revwatch.found ]; then
      CAND="$CAND $(sort -u /tmp/revwatch.found | tr '\n' ' ')"
      rm -f /tmp/revwatch.found
    fi
  fi
  CAND=$(echo $CAND | tr ' ' '\n' | grep -v '^$' | sort -u | tr '\n' ' ')
  for H in $CAND; do
    [ -n "$H" ] || continue
    echo "$(date) try $H" >> "$LOG"
    "$SSH" -N -T -i "$KEY" -p __REV_PORT__ \
      -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
      -o PreferredAuthentications=publickey -o PubkeyAuthentication=yes \
      -o ConnectTimeout=3 -o ServerAliveInterval=10 -o ServerAliveCountMax=3 \
      -o TCPKeepAlive=yes -o ExitOnForwardFailure=yes \
      -R 127.0.0.1:2200:127.0.0.1:2222 "rev@$H" >> "$LOG" 2>&1
    sleep 2
  done
  # 日志太大就截短
  if [ -f "$LOG" ] && [ "$(wc -c < "$LOG")" -gt 120000 ]; then
    tail -200 "$LOG" > /tmp/revwatch.trim && cat /tmp/revwatch.trim > "$LOG"
  fi
  sleep 2
done
EOF
chmod 755 /home/tesla/revwatch.sh.new
chown tesla:tesla /home/tesla/revwatch.sh.new
mv -f /home/tesla/revwatch.sh.new /home/tesla/revwatch.sh

if [ -f /tmp/revwatch.pid ] && kill -0 "$(cat /tmp/revwatch.pid 2>/dev/null)" 2>/dev/null; then
  log "watchdog already running pid=$(cat /tmp/revwatch.pid)"
else
  setsid /bin/sh /home/tesla/revwatch.sh >/home/tesla/revwatch.out 2>&1 </dev/null &
  log "watchdog launched pid=$!"
fi
sleep 1
log "procs=$(ps -w 2>/dev/null | grep -E 'sshd_tesla.conf|revwatch.sh' | grep -v grep | tr '\n' ';')"
log "done $(date)"

# ---- 备用直连 sshd (22222, 0.0.0.0) + 自动恢复钩子 ----
mkdir -p /var/run/sshd
if [ -f /home/tesla/.ssh/sshd_lan.conf ]; then
  for P in $(ps -w 2>/dev/null | awk '/[s]shd_lan/ {print $1}'); do kill -9 "$P" 2>/dev/null; done
  /usr/sbin/sshd -f /home/tesla/.ssh/sshd_lan.conf -E /tmp/sshd_lan.log >/dev/null 2>&1 || true
  log "lan_sshd=$(ss -lnt 2>/dev/null | grep ':22222 ' | head -1)"
fi
cat > /home/tesla/autorestore.sh <<'AUTORESTORE_EOF'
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
if [ -f /var/tmp/infoz_livecam_patch/hl_run.patched ]; then
  grep -q " $RUN " /proc/mounts || mount --bind /var/tmp/infoz_livecam_patch/hl_run.patched "$RUN"
fi
# /var 分区带 noexec，bind 后必须 remount,exec，否则 QtCar 起不来只剩 T 标
for t in "$SRV" /usr/tesla/UI/lib/libQtCarGUI.so.1.0.0 /usr/tesla/UI/lib/libQtCarVAPI.so.1.0.0 /usr/tesla/UI/lib/libQtCarUtils.so.1.0.0 "$RUN"; do
  mount -o remount,exec "$t" 2>/dev/null || true
done
mkdir -p /tmp/dashcam
printf '\n' > /tmp/dashcam/remote_dashcam_enabled
chown tesla:tesla /tmp/dashcam/remote_dashcam_enabled 2>/dev/null || true
chmod 770 /tmp/dashcam/remote_dashcam_enabled 2>/dev/null || true
/sbin/sv up hermes-livestream 2>/dev/null || true
/sbin/sv restart qtcar-carserver 2>/dev/null || true
/sbin/sv restart qtcar 2>/dev/null || true
/sbin/sv restart qtcar-vehicle 2>/dev/null || true
sleep 20
for i in 1 2 3 4 5; do
  for k in FEATURE_CamViewerServiceEnabled GUI_CamViewerServiceEnabled GUI_mobileCameraAccessEnabled GUI_mobileAccessEnabled FEATURE_webcamEnabled GUI_autoshiftDR; do
    /usr/local/bin/sdv $k true >/dev/null 2>&1 || true
  done
  sleep 2
done
# --- PlaidBox 应用商店 ---
bash /opt/games/usr/appstore/bin/appstore-ctl.sh enable 2>&1 | tail -1
echo THAWED > /sys/fs/cgroup/freezer/chromium/freezer.state 2>/dev/null
# --- 补回侧载图标（PlaidBox enable 重建合并层会盖掉手工落在可见层的侧载图标）---
if [ -d /var/car-menu/sideload-icons ]; then
  _WEB=/usr/tesla/UI/assets/web-apps
  _added=0
  for _d in /var/car-menu/sideload-icons/*/; do
    [ -d "$_d" ] || continue
    _b=$(basename "$_d")
    [ -d "$_WEB/$_b" ] && continue
    cp -a "$_d" "$_WEB/$_b" 2>/dev/null && chmod -R a+rX "$_WEB/$_b" 2>/dev/null && _added=1
  done
  if [ "$_added" = 1 ]; then
    echo "侧载图标已补回，重启桌面刷新"
    /sbin/sv restart qtcar >/dev/null 2>&1 || true
  fi
fi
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
AUTORESTORE_EOF
chmod 755 /home/tesla/autorestore.sh
if [ -f /home/tesla/autorestore.sh ]; then
  setsid /bin/sh /home/tesla/autorestore.sh >/home/tesla/autorestore.log 2>&1 </dev/null &
  log "autorestore launched"
fi

# 诊断回传：让电脑端看到车机侧 sshd / 守护进程真实状态
DIAG=$(cat "$RES" 2>/dev/null | tr '\n' ';' | cut -c1-900)
REVLOG=$(tail -8 /home/tesla/revwatch.log 2>/dev/null | tr '\n' ';' | cut -c1-500)
for H in __PC_IPS__; do
  curl -fsS -m 3 -G --data-urlencode "t=__FIXIP_TOKEN__" --data-urlencode "d=setup:$DIAG || revwatch:$REVLOG" \
    "http://$H:__HTTP_PORT__/diag" >/dev/null 2>&1 && break
done
exit 0
