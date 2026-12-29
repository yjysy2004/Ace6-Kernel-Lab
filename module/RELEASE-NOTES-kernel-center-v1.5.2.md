# Ace6 内核功能中心 v1.5.2（R2 / uwuAOSP 通用正式版）

> 一个独立 KernelSU/FinaSU 模块 ZIP，同时面向 R2 6.6.118 与 uwuAOSP 6.6.142（原厂或我方 FinaSU 内核）。
> 不是内核补丁、不修改 boot/system、不安装内核模块。

## 本版通用化改动

- 不再依赖 R2 专属的 `/proc/ace6_health`：R2 有该节点时 `bridge` 使用配对读取器；uwu 没有时 `bridge` 返回不可用并自动退回标准诊断。
- 功能状态以 `/proc/config.gz` 和运行时接口为准；折叠说明中标“R2 构建”的条目是参考状态，uwu 以实际 config 为准。
- 明确标注：uwu 测试内核的 HMBIRD 只有 3 个兼容导出，不是完整风驰；`CONFIG_HMBIRD_SCHED` 未编入时不会显示为已编入。
- 保留 R2 既有能力：BBR/FQ、NTSYNC 节点、DAMON 主动回收/冷热排序开关、运行诊断、config 搜索、WebUI。

## 兼容范围

- 已验证接口：R2 6.6.118、uwuAOSP 6.6.142（含我方 FinaSU 内核）。
- 其他 Ace6 内核只要提供相同的 `/proc/config.gz`、sysfs、`/proc/oplus-votable` 等接口，理论上可读取；但未逐一验证。
- 不适用于其他机型；不是“全设备通用”。

## 验证

- 仓库内测试：`node module/test-console.js`、`python3 -B module/validate.py`、`python3 -B module/build.py`、ZIP 校验。
- 发布模拟通过后才发正式（见仓库 Actions 的 Kernel Center Release 工作流）。
- 未做真机 WebUI 交互/uwu 实机验收；管理器与内核侧接口仍以实机为准。

## 安装

1. 先刷入对应 Ace 6 内核并重启，确认 FinaSU 管理器显示 Built-In；
2. 在 FinaSU 管理器中安装本 ZIP；
3. 重启后打开 WebUI。内核无需重刷。
