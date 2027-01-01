# Tesla Mark Panel v1.0.18 · 修复「隧道连不上」集中爆发 + 触发加速 + U 盘日志回读

## ① 根因修复：Mac 升级后密钥全部失配（这轮「很多人连不上隧道」的主因）

- **问题**：macOS 安装脚本此前是 `rm -rf` 整个 App 再复制，升级时把
  `rootssh_runtime`（SSH 密钥 + fixip token）一起删掉 → 新密钥一生成，
  车机端残留的旧 `fixip.sh`（旧 `id_rev` 私钥）与旧 U 盘（旧 token）全部失配：
  revwatch 报 `Permission denied`、旧盘触发 404，隧道永远连不上。
  Windows 版安装脚本早已用 `robocopy /XD rootssh_runtime` 排除，不受影响。
- **修复**：密钥目录迁移到升级不会覆盖的稳定位置
  （macOS `~/Library/Application Support/TeslaMarkPanel/rootssh_runtime`，
  Windows `%APPDATA%\TeslaMarkPanel\rootssh_runtime`，Linux `~/.local/share/...`）。
  首次运行自动把 app 目录内的旧密钥迁移过去（已丢密钥的用户需重做一次 U 盘）。
- **发布包确认不携带任何密钥**：打包脚本跳过 `rootssh_runtime`，仅注入 pydeps。

## ② 触发 / 发现提速（热点场景实测显著变快）

- 触发命令从**串行逐个 curl**（每个候选最多等 3 秒）改为**并行探测**：
  ARP(MAC) → 默认网关 → 预置 IP 同时发起，谁先下载成功谁生效（原子替换）。
- 恢复「自身 /24 子网 32 并发倒序扫描」兜底（`curl -m1`）：电脑换网、IP 变化
  后车机也能自己找到电脑——此前 IP 一变就永远找不到，插入车机完全没反应。
- revwatch 候选顺序调整：ARP 匹配 IP → 预置 IP → 网关（热点网关是手机不是电脑，
  之前每次轮询都先白等 4 秒）→ 192.168.137.1；连接超时 4s→3s，去掉候选间 sleep。

## ③ U 盘日志回读（排查「插入车机没反应」不用再猜）

- 车机端 fixip / revwatch 会把诊断日志（rev_res、revwatch.log、sshd 日志、
  路由/ARP 表）写回车机上已挂载的 U 盘（`tesla-root-diag.txt`）：
  触发后把 U 盘再插回车机留 30 秒 → 拔出插回电脑即可读到车机侧发生了什么。
- 面板「① U 盘 / SSH 通道」新增 **「插回 U 盘 · 读取车机日志」** 按钮：
  自动扫描本机挂载的 U 盘、显示日志原文，并给出自动诊断
  （密钥失配 / 防火墙拦截 / AP 隔离 / 触发未执行 / 固件被封 一目了然）。

## ④ macOS 防火墙一键放行

- 之前只有 Windows 有放行逻辑，macOS 完全没处理（应用防火墙拦 Python 入站）。
- 现在状态栏会提示并支持一键放行（`socketfilterfw --add --unblockapp`，弹管理员授权）。

## 其它

- EAP 停用回退修复（original.properties 逐键容错 + 增强键兜底还原，实测完整回退）；
  keepalive 保持写 `VAPI_autopilot 3`（SelfDriving）。
- 版本 1.0.18。

**下载**

- Windows：`Tesla-Mark-Panel-Windows-v1.0.18.zip`
- macOS：`Tesla-Mark-Panel-Mac-v1.0.18.dmg`
- 可选资源：`Tesla-Mark-Panel-Assets-v1.0.18.zip`（ARC10 离线包 / 预览图 / 编译工具链）

**升级须知**

- Mac 用户升级后如果之前已经「连不上」：车机端残留的是旧密钥的 fixip，
  请用 v1.0.18 重新「一键制作」U 盘并插车机触发一次，之后升级不再丢密钥。
- U 盘日志回读需要用 v1.0.18+ 软件制作的 U 盘（旧盘没有日志回写逻辑）。
