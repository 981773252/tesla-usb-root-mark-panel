## 🆕 v1.0.10 · 车辆模型升级 ARC 10 V2（新车型）+ 分车型安装框 + 每款仅 3 张预览图

### 1. 换成全新的 ARC 10 V2 模型（旧版全部删除）
- 上架 ARC 10 V2 离线模型：**Model Y 10 款 + Model 3 10 款**（赤鲨 R9 碳翼仿赛、沙暴 MX 越野、黑爵 C8 长叉巡航、海鹞 FX、银隼 P4、玄翼 NX、熔岩 V12、极光 LM、海魂 GT、金锋 GP，版本 0.95）。
- 安装时会**自动清理旧版 ARC 10 残留**（旧的 20 款模型目录、旧清单、旧预览图、旧订阅占位），不会新旧混在一起。
- 删除也按车型走：删除 Model Y 不影响 Model 3，反之亦然。

### 2. 面板「⑦ 车辆模型」新增两个分车型安装框
- 顶部新增 **特斯拉 Model Y（10 款）** 与 **特斯拉 Model 3（10 款）** 两个独立安装框，各自「安装 / 删除」；点哪个就只往车机装哪个车型的 10 款，不再一次性装 20 款。
- 每个车型卡片下方同样按所属车型安装 / 删除；车机「车辆模型」里按 `MODEL_Y` / `MODEL_3` 分类，另一车型的模型照旧标注「不适配」不可选。

### 3. 每个车型只保留 3 张预览图，减小占用
- 每个车型只带 **3 张旋转预览图（0° / 120° / 240°）**，清单同步裁剪，不再带 72 张连拍和 7 张场景图。
- 体积大幅下降：**单车型包 6.4 MB、两车型合并 11.4 MB**（旧版 49.8 MB）；车机上每款只占 3 张图，加载更快、更省内存。
- 同时修复了「没有预览图」：预览图按管理器约定存到 `pictures/<pictures_id>/<sha前20位>.jpg`（旧包把图片平铺成了 `pictures/<hash>.jpg`，管理器会当垃圾清掉）。

### 4. 其他
- 面板预览缩略图来自 V2 渲染图（每个车型一张缩略图 + 名称/版本/体积已更新为 0.95 与 V2 名称）。
- 修复状态栏挂载层数多打印一行 `0` 的问题（CarPlay 车辆模型状态）。

### 5. 车辆模型管理器修复（车模不再一换档就变回原厂）
- 新增 `apviz-lock-model.sh` + `lockmodel/`：锁定 Godot apviz（自定义车模）常驻，换档 / 倒车 / 退出应用后不再被 `unreal-apviz` 切回原厂车模；`autorestore` 与保活守护每轮自动校验恢复。
- `apviz-keepalive.sh`：处于 SR 显示增强模式时不再拉起车模守护（两者共用 `ap_visualization.zip`，避免互相覆盖）；保活同时补 `apviz-lock-model`。
- `apviz-bin-patch.sh`：检测到「带车型选择栏的定制编译版」`apviz-modelsd` 时直接跳过字节补丁（编译版布局不同，避免写坏程序），并自动把新二进制同步到运行目录。
- 面板推送车机脚本（`CAR_KIT_FILES`）新增 `grok-persist.sh`、`apviz-lock-model.sh`、`lockmodel/*`、300.12 专用 AllPlay 包，首次打开或升级后自动同步到车机。

### 6. AllPlay 无线 CarPlay 修复（200.11 空白 + 300.12 不生效）
- 换用上游最新源码（含 300.12 专用构建配置）分别编译 **200.11 / 300.12 两套部署包**（布局/AppBox 偏移相同，仅 Build ID 不同），安装与 `autorestore` 时按 `/etc/customer-version` 自动选用。
- 修复 200.11 上「进程在跑但打开空白」（插件读 rootd 状态被 AppArmor 拒绝、插件刷新问题）；进程检测改为 `allplay-rootd`。
- 面板的 `autorestore.sh` 与 U 盘工具同步为同一份完整脚本。

### 7. Grok 修复（开启 Grok 后 Box 商店 / 网页应用全部打不开）
- 原因：旧版 `grok-persist.sh` / `autorestore.sh` 用 `mount --bind` 把 `car-assist.vars` 挂到 `/etc/sandbox.d/vars/car-assist.vars`；PlaidBox 同步沙箱配置时 `rm -rf` 遇到挂载点报 EBUSY 并因 `set -e` 中断，把 `/etc/sandbox.d/vars/` 里其余 260+ 个配置文件全删掉，chromium 找不到 profile 循环崩溃，商店和所有网页应用一直转圈。
- 修复：不再 bind 挂载，改为**拷贝覆盖** `car-assist.vars`；`grok-persist.sh` 启动时自动卸载遗留 bind 挂载并自愈；`autorestore.sh` 同步改为拷贝。面板 `CAR_KIT_FILES` 现已包含 `grok-persist.sh`。
- 若已出现商店/网页应用打不开：面板推送脚本后，在车机上执行 `umount -l /etc/sandbox.d/vars/car-assist.vars; bash /opt/games/usr/appstore/bin/appstore-ctl.sh sync` 即可恢复。

### 升级提示
退出旧版面板 → 下载 v1.0.10 覆盖 → 打开「⑦ 车辆模型」→ 点「安装 Model Y 模型」（Model Y 车）或「安装 Model 3 模型」。安装完退出重进车机的「车辆模型」应用即可看到 10 款 V2 模型与预览图。
已在用车机：升级后首次打开会自动重新推送车机脚本（`mark-kit.version` 变化），AllPlay 重新点一次「部署开启」即可换用对应固件版本的新包。
