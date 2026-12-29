## 🆕 v1.0.3 · 今日凌晨更新总览（替换 v1.0.2 说明）

### 一、车辆模型管理器（重点修复）
- **修复安装后 Box 商店 / 工具箱 / 图标消失**：上游 `install.sh` 覆盖安全脚本、把同一 bind mount 当成两个目录；现改为 inode 判定 + 安全注册，绝不叠挂空目录，侧载图标自动备份补回。
- **重启 UI 不失效**：分类状态写入车机 `state.json` + 原厂过滤字节恢复持久化，守护进程自动维持图标 / 挂载层 / 分类状态。
- **保留「不适配」过滤**：不可选就是不可选，Cybertruck 等跨车型模型不会误放行；新增 **Model Y / Model 3 车型选择**，原厂模型拆分为「原厂 Tesla Model Y」「原厂 Tesla Model 3」两个选项。
- **车机 App 内也有车型选择栏**：定制版 `apviz-modelsd` 源码（`apviz-app-patch/`）支持 App 内切换 Model Y / Model 3、原厂双选项，保留 `requires.cars` 不适配过滤。
- **P 档限制解除**：`VAPI_shiftState` 包装 + `APVIZ_PARK_FREE=1`，驻车可自由切换模型；SR 显示增强与自定义模型共用挂载互斥已明确提示。

### 二、ARC 10 离线模型（新增 20 款）
- 本地化 **Model Y 10 款 + Model 3 10 款**（共 20 款、852 个资源文件、1580 张环绕预览图）。
- 网页端「⑦ 车辆模型」新增两条 ARC 10 车型栏、本地预览图与一键导入；车机端 `arc10-install.sh` 一键导入。
- 打包脚本 `build-arc10-bundle.py`、车机 App 编译脚本 `build-apviz-app.sh` + Ubuntu noble 工具链、`apply-arc10-and-app.sh` 明日实车一键部署脚本已就位。
- 大体积离线资源不再塞进基础安装包，改为网页端**首次使用时按需从本 Release 下载**（或点「下载离线模型预览资源」）。

### 三、功能与稳定性修复
- 回退 FSD，仅保留行车观影补丁；放弃官方 Grok（后端按 VIN / 区域拒绝 `grok access forbidden`）。
- 网页端所有安装 / 删除真实生效，恢复 Box 商店与工具箱；安装后图标不丢、U 盘插拔后图标自动补回。
- 恢复旧 SSH 配对与隧道（热点新 IP/MAC `172.20.10.3` / `12:3e:29:72:c2:a2`）、行车喇叭功能、桌面 App 超时、SR 显示增强持久化、Root Cockpit 去重、WiFi 热点可点、触摸映射（`event2` → `event1`）。
- 蓝牙恢复原厂栈（`restore-oem-bt.sh`），已连上后不再改动。

### 四、Windows 无法运行的修复（本次重点）
1. **单文件安装器不再依赖系统 Python**：旧版 `Tesla-Mark-Panel-Setup-Windows.bat` 只带源码，电脑没装 Python 3.9+ 会直接报「未找到 Python」，很多人误以为程序坏了。现在透明引导安装器会自动拉取**内嵌官方嵌入式 Python 3.12.9**的完整包，双击即用。
2. **移除易被 Defender 误报的 base64 + `-EncodedCommand` 自解压代码**：改为明文 PowerShell 下载解压，降低「Windows 已保护你的电脑 / 文件被隔离」概率。
3. **嵌入式 Python 环境隔离**：启动前清空外部 `PYTHONHOME` / `PYTHONPATH`，设置 `PYTHONUTF8=1`，避免与已装 Python 冲突导致闪退。
4. **批处理统一 UTF-8 BOM + CRLF**：修复中文 Windows 代码页导致的乱码与路径解析失败；安装失败写日志到 `%TEMP%\TeslaMarkPanel-launch.log`。
5. **安装包瘦身**：大体积资源（约 230 MB）拆为 Release 附件按需下载，Windows 免 Python 包保持约 13 MB，不再因解压超时 / 磁盘不足失败。

### 五、下载与安装
| 系统 | 推荐下载 | 说明 |
| --- | --- | --- |
| **Windows（推荐）** | `Tesla-Mark-Panel-Windows-NoPython.zip` | 解压后双击 `Tesla-Mark-Panel\INSTALL-Windows.bat`，**无需安装 Python**，自动创建桌面图标 |
| Windows（联网引导） | `Tesla-Mark-Panel-Setup-Windows.bat` | 双击自动下载上面的完整包并安装；若被 SmartScreen 拦截点「更多信息 → 仍要运行」 |
| **macOS** | `Tesla-Mark-Panel-Mac.dmg` | 拖进「应用程序」或双击 `INSTALL-Mac.command`；需系统 Python 3.9+ |
| 离线模型可选资源 | `arc10-bundle.tar.gz` / `arc10-preview.zip` / `apviz-toolchain.tar.gz` / `Tesla-Mark-Panel-Assets-v1.0.3.zip` | 网页端会自动按需下载；也可手动放到 `assets/` 对应目录 |

> 若 Windows 仍提示安全拦截：右键 `.bat` → 属性 → 解除锁定，或点「更多信息 → 仍要运行」；程序仅监听 `127.0.0.1`，不联网上传任何车辆数据。

### 六、实车验证范围
- ✅ **4.0 车机（INFOZ 2026.26.200.11）**：已实车通过。
- ⚠️ **阿童木等其他版本**：未测试，请勿直接照搬 `patches/sites.conf` 偏移，先按 README 第五节重定位。

### 七、图文与赞赏
- 面板第 4 个标签内置 5 张流程示意图；U 盘刷不进去点「AI 帮我刷」自动诊断权限 / MBR / 尾部空闲并修复。
- 面板首页有微信赞赏码，备注 **「赞助token持久更新开源」**，用于 token / 补丁持久更新与开源维护。
