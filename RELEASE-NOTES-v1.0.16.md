# Tesla Mark Panel v1.0.16 · EAP 增强开关（召唤解锁 / 免打灯确认变道 / 自动泊车）

对照 **baicyber/P4can-No-Reboot**（硬件 CAN 盒子固件）里的 EAP 相关功能，把能在纯软件侧实现的等价项合并进「EAP 无模块（sdv 开关法）」补丁。  
P4can 的召唤解锁/打灯变道是往 `0x293`、`0x3F8`、`0x3FD` 注入改写帧，无法照搬进 sdv 开关法；本版用**车机侧 sdv DataValue 等价项**实现同样效果，随 keepalive 一起保持：

- **召唤解锁（解除 R79 限制）**：`FEATURE_disableR79Restrictions=true` + `GUI_hardCoreSummon=true` + `GUI_applyEceR79=false`  
  （对应 P4can 的 R79 固定策略：bit19=0 / bit47=1）
- **免打灯确认变道**：`FEATURE_dasNoConfirmULCEnabled=true` + `GUI_ulcStalkConfirm=false`  
  （对应 P4can 打灯变道 / EAP 增强的 0x293 注入）
- **自动泊车**：`FEATURE_teslaAutoparkDisabled=false` + `FEATURE_parkAssistEnabled=true` + `GUI_useAutopark2=true`，随 EAP 基础开关自动生效
- **限速标志识别**（原 eap.conf 可选开关，顺手做成按钮）：`FEATURE_enableSpeedLimitFromSigns=true`

改动内容：
- `eap300.py`：新增 `EAP_ENHANCE` 与 `set_option()`；keepalive 支持 `summon_unlock / no_confirm_ulc / autopark` 三个新 conf 键；`status()` 返回 `options` 与 `enh_*` 标志；`original.properties` 记录新增 4 个 GUI 键，`revert()` 会一并还原。
- `app.py`：新增 `POST /api/rootssh/eap/option {key, enabled}`。
- `ui/index.html`：「③ 应用与快捷开关」与「⑥ Mark 优化」两处 EAP 区块各加一排可点开关（召唤解锁 / 免打灯确认变道 / 限速标志识别），状态随读取现状同步刷新；泊车一行说明随 EAP 生效。
- 启用 EAP 时 eap.conf 默认写入 `summon_unlock=true / no_confirm_ulc=true / autopark=true`。

实测（2026.26.200.11 实车）：三个等价位均可写且保持；开关切换回读正常；keepalive 周期后仍为开启状态。

**下载**
- Windows：`Tesla-Mark-Panel-Windows-v1.0.16.zip`
- macOS：`Tesla-Mark-Panel-Mac-v1.0.16.dmg`
- 可选资源：`Tesla-Mark-Panel-Assets-v1.0.16.zip`（ARC10 离线包 / 预览图 / 编译工具链）
