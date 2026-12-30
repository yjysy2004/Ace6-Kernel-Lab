# Ace6 内核功能中心 v2.2.5

- 修复状态读取全部失败 / 开关点不动：`status` 输出在 v2.2.0 加入 CAKE 字段后末行不再是 `NTSYNC_SETTING=`，而 WebUI `readState()` 仍按旧末行校验，导致每次 `status` 都被判“响应不完整”，基础状态显示“未读取到/未检测到/未知”，所有开关的回读也失败。
- 现在 `control.sh status` 以独立 `STATUS_END=yes` 结尾，WebUI 按该标记校验；`test-console.js` 用与真机一致的末行结构（含 CAKE/NTSYNC）测试。
- 包含 v2.2.4 的全部改动：移除 KSM/ZSWAP/MPTCP 无效开关/状态；LSM 回退 CONFIG_LSM；MGLRU 已启用/未启用；DAMON/NTSYNC/KVM/Landlock 指南徽标按配置更新。
- 模块与内核仍同页分开发布；guide 58 项不变。
