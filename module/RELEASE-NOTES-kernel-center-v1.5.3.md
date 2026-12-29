# Ace6 内核功能中心 v1.5.3（R2 / uwuAOSP 通用正式版）

> 独立 KernelSU/FinaSU 模块 ZIP；面向 R2 6.6.118 与 uwuAOSP 6.6.142（原厂或我方 FinaSU 内核）。

## 本版修复

- **Bridge 不再依赖单一配对**：R2 内核 `/proc/ace6_health` 需要 CAP_SYS_ADMIN 且读取器 SHA 与内核 pin 完全一致；通用模块重新打包后的 reader 会与旧内核配对不符。v1.5.3 在配对不符、权限不足或 uwu 没有该节点时，自动回退到 `/proc/stat` + `/proc/vmstat` 通用计数（`BRIDGE_SOURCE=proc`），不再显示成“权限不足”。
- **ZRAM 文案修正**：`io_stat` 前两列是失败读/失败写计数，`0 / 0` 表示正常，不是 ZRAM 读失败；输出改为“ZRAM 失败读 / 失败写计数：0 / 0（0 表示正常）”，并修正“已用 KiB”换行/顺序。
- 保留 R2 配对读取路径；HMBIRD 在 uwu 仍只是兼容导出，不等于完整风驰。

## 验证

- 仓库内测试：`node module/test-console.js`、`python3 -B module/validate.py`、`python3 -B module/build.py`、ZIP 校验。
- 通用 Bridge 回退在本机 R2 上实测输出完整计数（reader 配对失败时自动回退）。
- 发布模拟已通过：run `52495765916`（`REHEARSAL_OK`）；随后发正式。
