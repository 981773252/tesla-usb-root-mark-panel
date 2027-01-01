# Tesla Mark Panel v1.0.13 · EAP 辅助 · 豆包语音控车（⑦ 页）

日期：2027-01-01

## 新增

- **EAP 辅助 · 豆包语音控车**：按参考库 `SZK01010101010101/tesla-rootssh` 的 ⑦ 页（`assistant_mod.py`）原样移植为 `assist300.py`，在「③ 应用与快捷开关」的 EAP 区块下方新增 **◆ EAP 辅助 · 豆包语音控车（参考库 ⑦ 页 · 官方开关 + 本地控车桥）**：
  - **状态芯片**：豆包已启用 / speechrec 特征 / car-assist / 语音识别 / 唤醒词 / TTS / sentry 链接 / 控车桥
  - **按钮**：「读取现状」「启用豆包控车」「禁用并还原 grok」
  - **启用流程**（与参考库逐字节一致）：
    1. `/var/etc/features/grok` 改名 `grok.bak_<ts>` 留备份 → `car-assist` 启动参数变 `--ass=doubao`（DV `GUI_assistant=doubao`）
    2. 建 `/var/etc/features/speechrec`，拉起 `wake-word / qtcar-speechrecognizer / tesla-tts-service`，重启 `car-assist`
    3. 补 `/run/appstore/run-modes/sentry/` 下 4 个语音服务软链（/run 是 tmpfs，重启后重做）
    4. 写本地控车桥 `/home/thirdparty/doubao-bridge/doubao_bridge.sh` 并常驻（CN 云端对豆包只回语音、不下发车控，桥自己监听 `com.tesla.CarAssist.updateUserRequest` 的 ASR 文本，调 `CarAssistHVAC / CarAssistControls / CarAssistMedia / CarAssistNavigationV2` 的 D-Bus 车控接口并用 `TextToSpeech.sayVoiceCommandAck` 播报；长按方向盘语音键 `STW_rightTop` ≥650ms 触发 `VoiceButtonPressed` + `GrokModeEngaged("doubao")`）
    5. 在 `/home/tesla/fixip.sh` 最后一个 `exit 0` 前插入 `# === doubao-bridge autostart (tesla-rootssh) ===` 开机自启钩子
  - **禁用并还原**：`grok.bak_*` 改回原名、删 `speechrec` 特征、重启 `car-assist`、按 `/proc` cmdline 精确停桥（不用 `pkill -f`，避免误杀 ssh 自己）、删钩子与 `doubao_bridge.sh`。
  - **状态回读**：`GUI_assistant / GUI_carAssistState / GUI_carAssistErrorCode / GUI_carAssistMicError / GUI_wakeWordEnabled` + 3 个 feature 文件 + 4 个服务的 `sv status` 与 sentry 软链 + 控车桥（已装 / 在跑 / 钩子）+ `bridge.log` 末行。
  - 注：CN 车上云端语音会话不通（按语音键只建会话 10 秒超时，`GUI_carAssistState` 停在 `Error/ClientDisconnected`）属参考库已记录的已知现象，不代表没启用，车控走本地桥。

## 接口

- 新增 `/api/rootssh/assistant/status`、`/api/rootssh/assistant/apply`、`/api/rootssh/assistant/revert`。
- 新模块 `assist300.py` 由参考库 `mac/assistant_mod.py` 机械替换 `mcu_mod.ssh_ok / tunnel_up` 为本面板 `rootssh_kit` 实现，其余代码（含 `BRIDGE_SH_TEXT` 车机侧脚本、`_KILL_BRIDGE`）逐字节保留。

## 兼容

- Windows 免 Python 包 / macOS dmg 同步升级到 v1.0.13；200.11 车机已只读实测 `assistant/status` 返回正常（当前 grok 状态、控车桥未安装）。
- 300.12 LVM 触发盘、EAP 无模块（sdv 开关法）等 v1.0.12 内容保持不变。
