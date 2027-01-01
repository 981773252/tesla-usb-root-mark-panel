## 🆕 v1.0.12 · 300.12 LVM 触发盘 + EAP 无模块（sdv 开关法）+ 页面整理

### 新增
- **300.12 车机 · LVM 触发盘（整盘 128 MiB）**：逐字节移植参考库 `SZK01010101010101/tesla-rootssh` 的 300.12 LVM 引擎（`lvm300/`：`lvm_usb.py` / `B_66030_blob.bin` / `ssh_agent.sh` / `sector_agent.sh` / `usbdisk.py` / `netinfo.py`），在「① U 盘 / SSH 通道」新增 **2b 区**：
  - 车机芯片：AMD（Ryzen · infoz） / Atom（Intel MCU2 · ice）
  - 代理：SSH 反连（需本机 HTTP 8000 + 2222） / 扇区邮箱（预埋 `id; uname -a`，免网络） / 扇区邮箱 + 预埋触发命令（拉 fixip.sh）
  - 「制作 300.12 LVM 触发盘（整盘写）」（会清空 U 盘，二次确认 + 管理员授权）、「LVM 盘检查」（只读看加载器命中 / 代理 / REV_HOSTS / 扇区邮箱输出区 / `uid=0(root)`）、「扇区邮箱发命令」（往 LBA 131200 写新命令）。
  - 与 200.11 的 N-2 末扇区链二选一：整盘被认成 LVM2_member 后 REMOVE_CMD 不再触发。
- **EAP 无模块（sdv 开关法）**：移植参考库 `eap_mod.py` 为 `eap300.py`，在「③ 应用与快捷开关」新增 EAP 区块：
  - 状态芯片：keepalive 运行中 / VAPI Enhanced / 开机自启 / 召唤就绪 / 自动泊车 / VAPI 被抹回·已停写
  - 「读取现状」「启用 EAP」「停用并还原」
  - 非 AMD 300.12 先校验 summon「配置变化不自动重启」补丁已刷入并挂载；AMD 300.12 走精确 SHA-256 的 libQtCarUtils 重启补丁（独立副本 `libUtils.eap.patch`，不与其他副本混用），失败自动回滚并还原。
  - 修正参考库回读把 `VAPI_autopilot` 写死 `Enhanced` 的问题：本车已是 `SelfDriving` / `Enhanced` 时不再误判失败。

### 页面整理
- 「③ 应用与快捷开关」把 ①~⑧ 手动开关组收进可折叠的「高级手动开关」区（应用商店 / CarPlay AllPlay / 红果 / 远光灯 / 实时摄像头 / SR 增强 / WiFi 热点 / 分屏地图 UI），页面默认只保留应用卡、功能仓库图文卡与新增的 EAP 区，不再堆满按钮。
- 新增「扇区邮箱发命令」输入框与输出文本框；300.12 LVM 与 EAP 操作都在页内显示结果。

### 兼容
- Windows 免 Python 包 / macOS dmg 同步升级到 v1.0.12；200.11 与 300.12 车机均可使用。
