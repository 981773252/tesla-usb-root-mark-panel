# Tesla Mark Panel v1.0.17 · EU 解锁 / TLSSC / 变道 MadMax + 自动泊车增强

参考 **06066060606060/Advanced-eap-eu-unlock**（CAN 注入固件 V2.6.0）和 **baicyber/P4can-No-Reboot**，
把「无注入硬件、纯软件 sdv 开关法」能实现的功能全部做成 EAP 增强开关，随 keepalive 持续保持。

> 该参考库是通过 CAN A（Body）/ CAN B（Chassis）向 `0x3FD`、`0x3F8`、`0x331`、`0x249`、`0x3C2`、`0x247` 注入改写帧实现的；
> 没有注入模块时，我们改用**车机侧 sdv DataValue 等价项**达到同样效果（不写 /usr 文件，不碰 CAN）。

## 新增开关（面板「EAP 增强」区，两处入口都有）

- **EU 解锁（R79 + 打灯即变道）**
  `FEATURE_disableR79Restrictions=true` · `GUI_applyEceR79=false` · `GUI_autoLaneChangeOnRequest=true` ·
  `FEATURE_dasNoConfirmULCEnabled=true` · `GUI_ulcStalkConfirm=false` · `GUI_ulcOffHighway=false`
  → 对应参考库 `0x3FD bit19 UI_applyEceR79=0`（EU R79 限制绕过）+ `0x293 UI_autoLaneChangeEnable`（打灯即请求变道）
- **TLSSC 交通灯控制**
  `GUI_fsdStopsControlEnable=true`
  → 对应 `0x3FD bit38 UI_fsdStopsControlEnabled` / `bit39 UI_fsdContinueOnGreenWithCIPV`
- **变道 MadMax**
  `GUI_ulcBlindSpotConfig=MadMax` · `GUI_ulcSpeedConfig=MadMax`
  → 对应 `0x3F8 bit50-51 UI_ulcSpeedConfig`、`bit52-53 UI_ulcBlindSpotConfig` 的 STANDARD / AGGRESSIVE / MAD_MAX 注入
  （开关关闭时还原为 Aggressive / Average）

## 自动泊车增强（解决「识别不到车位」）

在 v1.0.16 的 `FEATURE_teslaAutoparkDisabled=false` + `FEATURE_parkAssistEnabled=true` + `GUI_useAutopark2=true`
基础上补充 AP 包级别：

- `VAPI_apeSettingsAutopilot=ENHANCED`
- `VAPI_apeSettingsAutopilotEffective=ENHANCED`

（实测写入后 `DAS_alcState / DAS_autoLaneChangeState / DAS_laneChangeState` 由 Unavailable 变为 AvailableBoth）

## 未移植（无注入模块做不到 / 用户明确不需要）

- **无限距离召唤 ±85m**：需要注入 `0x3DB` 手机坐标 / `0x3FD` 召唤位，纯 sdv 无对应项（且用户明确不要）
- **Auto Blinker 自动打灯**：参考库靠注入 `0x249`（左拨杆）/ `0x3C2`（无拨杆按键）模拟打灯，车机没有对应 DataValue
- **TLSSC 封禁车恢复（0x331 → DAS_autopilotConfig）**：只在被封车辆上需要；本车 AP 已为 Enhanced，无需改写 0x331

## 改动

- `eap300.py`：`EAP_ENHANCE` 新增 `eu_unlock / tlscc / lc_madmax`；`autopark` 补 AP 包级别 2 个键；
  keepalive 新 conf 键；`status()` 增加 `alcreq / tlscc / ulcbs / ape` 回读与 `enh_eu_unlock / enh_tlscc / enh_lc_madmax` 标志、`options` 增加 `autopark` 等；
  `apply()` 默认 conf 增加 `eu_unlock=true / tlscc=false / lc_madmax=false`。
- `ui/index.html`：两处 EAP 区块各加 3 个按钮（EU 解锁 / TLSSC 交通灯控制 / 变道 MadMax），状态行显示对应回读值。
- 版本 1.0.17。

**下载**
- Windows：`Tesla-Mark-Panel-Windows-v1.0.17.zip`
- macOS：`Tesla-Mark-Panel-Mac-v1.0.17.dmg`
- 可选资源：`Tesla-Mark-Panel-Assets-v1.0.17.zip`（ARC10 离线包 / 预览图 / 编译工具链）
