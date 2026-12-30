# Ace6 内核功能中心 v2.2.4

- 移除未编入功能的无效开关与状态行：KSM、ZSWAP、MPTCP 不再出现在「可切换选项」与「当前状态」；只在功能说明（guide）里保留“未编入 + ABI 原因”的说明。`control.sh` / `service.sh` 同步移除对应命令与开机恢复行。
- 运行状态修复：
  - `/sys/kernel/security/lsm` 不可读时（部分 Android 环境 securityfs 未挂载），回退到内核配置里的 `CONFIG_LSM`，并明确标注“默认 LSM（活动列表未读取）”；BPF LSM 与 Landlock 分开显示，不再笼统显示“未知”。
  - MGLRU 从原始掩码改为“0x0001（已启用）/未启用”。
  - DAMON_RECLAIM / DAMON_LRU_SORT / DAMON_PADDR / NTSYNC / KVM / Landlock 的 guide 徽标按实际 config 动态更新。
- 可切换开关仍为：BBR+FQ（V3/V1）、CAKE 默认队列、NTSYNC 设备节点、DAMON 主动回收 / 冷热排序。
- 模块与内核仍同页分开发布（不内嵌 AK3）；guide 58 项不变。
