# Tesla Mark Panel v1.0.15 · EAP 启用/豆包启用加二次确认（在线工具同步更新）

## 更新内容
- **「启用 EAP」加二次确认弹窗**（③ 应用与快捷开关 / ⑥ Mark 优化 两处共用）：点「启用 EAP」先弹确认框，说明会写 sdv 开关、起 eap-keepalive 常驻（每 5 秒核对 VAPI_autopilot 被抹回会自动重写）、在 `/home/tesla/fixip.sh` 挂开机自启钩子，AMD 300.12 还会给 libQtCarUtils 打重启补丁；确认后才真正执行。
- **「启用豆包控车」加二次确认弹窗**：说明会把 `/var/etc/features/grok` 改名备份（`--ass=doubao`）、开 `speechrec` 特征、补 sentry 4 个语音服务软链、装并启动本地控车桥 `doubao_bridge.sh`、写 fixip.sh 自启钩子。
- 版本号升到 **v1.0.15**，Windows 免 Python 包 / macOS dmg / 资源包全部重新打包。

## 本次一并保留（v1.0.12 ~ v1.0.14）
- 300.12 车机 · LVM 触发盘（2b 区）：芯片 AMD/Atom、SSH 反连 / 扇区邮箱 / 扇区邮箱+预埋触发命令、制作（整盘写 128 MiB）、LVM 盘检查、扇区邮箱发命令。
- EAP 无模块（sdv 开关法）：读取现状 / 启用 EAP / 停用并还原，状态芯片（keepalive 运行中、VAPI Enhanced、开机自启、召唤就绪、自动泊车、VAPI 被抹回停写）。
- EAP 辅助 · 豆包语音控车（参考库 ⑦ 页）：读取现状 / 启用豆包控车 / 禁用并还原 grok。
- ⑥ Mark 优化页已加入 EAP 无模块与豆包语音控车两张卡片，与 ③ 应用与快捷开关同一套接口、状态互通。
- 200.11 实车状态已验证：EAP 无模块已写入生效（eap_running=true、VAPI_autopilot=Enhanced、fixip.sh 自启钩子已写、召唤就绪、自动泊车）。

## 下载
- Windows：`Tesla-Mark-Panel-Windows-v1.0.15.zip`
- macOS：`Tesla-Mark-Panel-Mac-v1.0.15.dmg`
- 覆盖安装即可，配置与密钥（rootssh_runtime）保留在本地。
