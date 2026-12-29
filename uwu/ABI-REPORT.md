# uwu 6.6.142 + FinaSU 2.2.2 ABI 强匹配记录

## 当前产物

- 内核基线：`s81830531-design/resukisu_gki_kernel_oneplus_ktm_uwu` @ `88c86f87`
- Root：FinaSU `v2.2.2-28f435b1`（UAPI 7，33467）+ SUSFS 2.4.0 Inline
- 构建：run `52457646954`，Ubuntu clang 22.1.8，`Image` + `modules` 成功
- 真实版本串：`6.6.142-android15-8-4k-uwu`（与 uwu 厂商模块 vermagic 一致）
- 模块产物：`Module.symvers` 19078 条、`System.map` 已归档

## vendor 模块 ABI（991 个 .ko）

| 项目 | 数量 |
|---|---|
| 模块导入的唯一符号 | 5578 |
| 与内核导出 CRC 匹配 | 4868 |
| CRC 不匹配 | 0 |
| 不在内核 Module.symvers（由其他 vendor 模块提供） | 707 |
| 真正缺失（内核未导出、vendor 模块也未提供） | 3 |

3 个缺失符号均为 HMBIRD：

- `ktm_hmbird_register_boost`
- `ktm_hmbird_unregister_boost`
- `ktm_hmbird_slim_util`

仅 `sched-walt.ko` 引用这 3 个符号。结论：**去掉 HMBIRD 时，其余 vendor 模块 CRC 强匹配通过**；但 `sched-walt` 无法加载，且“全功能”要求必须补 HMBIRD。

## HMBIRD 移植状态

- 来源：`baseline/fengchi-ace6.patch`（6.6.118，20,882 行 / 72 文件）
- 直接应用到 6.6.142：**失败**。`tick-sched.c`、`sched/core.c`、`sched.h`、`fork.c`、`init_task.c` 等约 19 个文件上下文冲突；补丁还包含对 `sched_ext` 和 `tools/sched_ext` 的删除块，而 uwu 源码本来就没有这些文件。
- 不能直接硬套；需要按 6.6.142 做 HMBIRD 移植，或拿到 uwu/HMBIRD 6.6.142 的来源补丁。

## 结论与下一步

1. 22.1.8 构建可用；ABI 强匹配除 HMBIRD 外通过，暂不需要换 22.0.2。
2. 下一步：拿到/移植 HMBIRD 6.6.142；然后加入 R2 的 Droidspaces、NTSYNC、NTFS3、SquashFS、USER_NS/tmpfs、netfilter 等。
3. 最后再做 AK3（优先只换 boot；boot/AVB 仍需按 uwu 的 owner 方案处理）。

## 2026-12-29 追加：新版风驰候选

- 来源：`Numbersf/SCHED_PATCH` 的 `fengchi_oneplus_ace_6.patch`（2026-08，19,895 行 / 67 文件）+ OnePlus 官方 `include/linux/sched/hmbird.h`
- 已保存为 `baseline/fengchi-ace6-uwu.patch` 与 `uwu/hmbird-official/`
- 结果：仍不能直接套用；`init/init_task.c`、`kernel/Kconfig.preempt`、`bpf_struct_ops_types.h`、`fork.c`、`sched/build_policy.c`、`sched/core.c`、`sched/debug.c`、`sched/idle.c`、`sched/sched.h`、`time/tick-sched.c` 等冲突。
- 结论：HMBIRD 需要按 6.6.142 做移植/冲突合并，不是换一个补丁就能解决；继续以官方头文件 + 新版补丁做移植基础。

## 2026-12-29 追加：GNU patch 模糊应用结果

- 使用 `patch -p1 --fuzz=3` 应用 `fengchi-ace6-uwu.patch`：多数文件成功（含 `tick-sched.c`），但仍残留 16 个 `.rej`。
- 残留位置：`sched/core.c`、`sched/sched.h`、`sched/debug.c`、`sched/build_policy.c`、`sched/idle.c`、`fork.c`、`init/init_task.c`、`init/Kconfig`、`kernel/Kconfig.preempt`、`bpf_struct_ops_types.h`、`include/linux/sched.h`、`include/linux/sched/task.h`、`include/uapi/linux/sched.h`、`vmlinux.lds.h`、`sysrq.c`。
- 主因不是 HMBIRD 逻辑本身，而是补丁基线带 `CONFIG_SCHED_CLASS_EXT`/sched_ext，而 uwu 6.6.142 没有 sched_ext；需要按“无 sched_ext + WALT/OPLUS”做人工合并。
- 下一步：以新版补丁为基准，构建 `hmbird-uwu-6.6.142.patch`；先处理 16 个冲突文件，再编译验证。

## 2026-12-29 追加：R2 功能已并入

- 运行：`52466073307`（24m20s，成功）
- 产物：`Image` + `Module.symvers`（19089 条）+ `config.txt` + ABI 报告
- 已生效配置：`SYSVIPC`、`POSIX_MQUEUE`、`DEVTMPFS`、`USER_NS`、`TMPFS_POSIX_ACL/XATTR`、`NETFILTER_XT_MATCH_RECENT`、`NETFILTER_XT_TARGET_LOG`、`NF_LOG_IPV6/SYSLOG`、`NTFS3_FS`、`SQUASHFS`、`NTSYNC`；`droidspaces.patch`、`ntsync.patch` 已应用。
- ABI 复核：4868 匹配 / 0 不匹配 / 707 vendor 模块间提供 / 仅 3 个 HMBIRD 符号缺失；R2 功能没有破坏 vendor ABI。
- 当前唯一功能缺口：HMBIRD（`sched-walt.ko` 需要的 3 个导出符号）。

## 2026-12-29 追加：HMBIRD v2 符号来源确认

- `sched-walt.ko` 需要的 3 个符号：`ktm_hmbird_register_boost`、`ktm_hmbird_unregister_boost`、`ktm_hmbird_slim_util`。
- 已检查 `Numbersf/SCHED_PATCH` 的 `fengchi_oneplus_ace_6.patch`（HMBIRD v1）：**没有导出这 3 个符号**。
- 已检查 `LMQ00/build_realme_rmx5010` 的 `patch/sched_ext/`（HMBIRD II / hmbird_II）：**也没有 `ktm_hmbird_*` 导出**。
- 结论：这 3 个符号来自 BakaSU 那颗 `KTM-20261227-…-BakaSU-591cb528` 内核所带的更新 HMBIRD 源码；目前公开仓库里没有对应源。
- 要继续满足 **0 缺失 + sched-walt 可加载**，需要 BakaSU/HMBIRD v2 源码（或补丁）；否则只能做兼容导出（stub），HMBIRD 功能会缺失。

## 2026-12-29 阻塞结论

- 公开源（`Numbersf/SCHED_PATCH` HMBIRD v1、`LMQ00/build_realme_rmx5010` HMBIRD II）都不含 `ktm_hmbird_*` 这 3 个 HMBIRD v2 符号。
- 这 3 个符号只存在于 BakaSU `KTM-20261227-…-BakaSU-591cb528` 成品内核的私有 HMBIRD v2 源码中；没有源码就无法把它合入 FinaSU 内核，也无法只保留 FinaSU + R2 功能同时宣称 uwu 全功能。
- 当前可选：
  1. 从 BakaSU 打包作者获取 HMBIRD v2 源码/补丁（继续目标方案）；
  2. 直接使用 BakaSU 成品 `boot-owner.img`（uwu 全功能 + BakaSU + HMBIRD v2 + SUSFS；无 FinaSU、无 R2 功能）；
  3. 忽略 HMBIRD v2，用当前 FinaSU + R2 功能内核做测试包（`sched-walt.ko` 会缺 3 个符号，不能算全功能）。
- 在拿到 HMBIRD v2 源码或明确选择方案 2/3 前，目标无法按原定“全功能 + FinaSU + R2 + ABI 强匹配”完成。

## 2026-12-29 追加：HMBIRD v2 兼容导出（折中方案）

- 用户选择折中：保留 FinaSU + R2 功能，补 HMBIRD v2 的 3 个导出给 `sched-walt.ko` 用；不包含 HMBIRD 调度器本体。
- 从 OTA `boot.img` 的 BTF 反查原型：
  - `int ktm_hmbird_register_boost(struct notifier_block *nb)`
  - `int ktm_hmbird_unregister_boost(struct notifier_block *nb)`
  - `u32 ktm_hmbird_slim_util(unsigned int cpu)`
- 构建 `52474318259` 成功（7m2s）；新增 `drivers/hmbird_compat.c`，导出上述 3 个符号。
- ABI 复核：**4871 匹配 / 0 不匹配 / 707 vendor 模块间 / 0 缺失**；`sched-walt.ko` 所需符号齐全。
- 明确边界：HMBIRD 调度器本体、boost 行为、风驰策略没有实现；这只是加载兼容层，不是完整风驰。

## 2026-12-29 追加：折中测试 AK3 与 boot 替换验证

- 构建（HMBIRD 兼容导出）：`52474318259`（7m2s）→ ABI 4871 匹配 / 0 不匹配 / 707 模块间 / **0 缺失**
- AK3 打包：`52475907617`，预发布 `uwu-6.6.142-finasu-v0.1`
- 包：`Ace6-uwuAOSP-6.6.142-FinaSU-v0.1-AnyKernel3.zip`（18.6MB）
- 行为：只替换当前槽 boot 内核；`do.modules=0`；保留 ramdisk；不写 vendor_boot/vendor_dlkm/system_dlkm/dtbo/vbmeta
- 本地模拟：用 OTA `boot.img` 替换为本次 Image 后，`magiskboot repack` 成功生成 96MB boot，保留 header v4 + VBMETA，`Linux version` 为 `6.6.142-android15-8-4k-uwu`
- **限制**：HMBIRD 调度器本体未包含；`sched-walt.ko` 通过兼容导出加载，但风驰 boost/调度不工作。AK3 无 owner-AVB 签名，启动校验可能失败，需备份/回滚；真机未验证。
