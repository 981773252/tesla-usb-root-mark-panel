## 🆕 v1.0.11 · 功能补丁 200.11 / 300.12 自动重定位与挂载自愈

### 修复内容
- **车机端补丁偏移自动重定位**：在线推送的 `mark-apps.sh` 新增 `sitesreloc` 子命令，在车机上用独立挂载命名空间读出本车 4 个原厂库，按 ELF 动态符号锚点 + 指令对齐上下文生成 `sites.conf`。200.11 与 300.12 均可用，不再依赖单一固件偏移表。
- **可靠 bind 挂载**：`ensure_patch_mounts` 用 `/proc/mounts` 校验挂载来源，挂载指向错误副本或缺失时自动 `umount -l` 后重新 bind 并 `remount,exec`，避免「补丁已刷但没挂载生效」。
- **失败组安全取消**：无法唯一定位的功能组写 `__NONE__`，`load_relocated_sites` 自动忽略并保留内嵌表，绝不猜测偏移、不刷坏车机。

### 使用方式
在线面板点「功能补丁」→ 一键推送即可；可在车机端执行 `sh /home/tesla/mark-apps.sh sitesreloc` 手动重算偏移，或 `sh /home/tesla/mark-apps.sh feature status` 查看各功能是否已刷入并挂载。
