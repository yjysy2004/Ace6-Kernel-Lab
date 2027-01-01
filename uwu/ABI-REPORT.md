# uwu 6.6.142 + FinaSU v2.3.0 ABI 强匹配记录

## 当前产物

- 内核基线：`s81830531-design/resukisu_gki_kernel_oneplus_ktm_uwu` @ `cb5ec4f03cafc358aabe1ccbd64dba8e1708bfb3`（2027-01-01 源码快照；in-tree HMBIRD）
- Root：FinaSU `v2.3.0`（`34e9932b`，UAPI 7，33493）+ SUSFS 2.4.0 Inline；HMBIRD 为作者 KTM 6.6.142 移植版（`CONFIG_HMBIRD_SCHED=y`，默认不接管；不再使用 3 个空兼容导出）
- 构建：run `53091508759`（`uwu-6.6.142` 分支），Ubuntu clang 22.1.8，Image + modules 成功；进入统一发布流程 `ace6-v1.1.6`
- 真实版本串：`6.6.142-android15-8-4k-uwu`（与 uwu 厂商模块 vermagic 一致）
- `Module.symvers`：19839 条 kernel symbols

## vendor 模块 ABI（991 个 .ko）

| 项目 | 数量 |
|---|---|
| 模块导入的唯一符号 | 5578 |
| 与内核导出 CRC 匹配 | 4871 |
| CRC 不匹配 | 0 |
| 不在内核 Module.symvers（由其他 vendor 模块提供） | 707 |
| 真正缺失（内核未导出、vendor 模块也未提供） | 0 |

结论：vendor 模块 4871/4871 导入符号 CRC 强匹配、0 不匹配、0 未知缺失。

## 本轮说明（2027-01-01）

- 源码从旧 `88c86f8`（ReSukiSU 旧快照）切到作者新 `cb5ec4f`：去掉远端 bundled ReSukiSU/旧镜像，内核源码与设备树更新为 20270101-102711 签名包对应快照。
- **HMBIRD**：作者在 6.6.142 中提供了 in-tree HMBIRD（Kconfig 标注为 OPLUS 6.6.89 HMBIRD core 的 KTM 实验移植；核心本身不含完整游戏策略栈）。`CONFIG_HMBIRD_SCHED=y`，`features.json` 为 `hmbird_expected=present`、`hmbird_sched=y`、`hmbird_ok=true`；System.map 出现 158 个 hmbird 符号（完整 `hmbird_sched_class` 调度类函数群）。旧的 `drivers/hmbird_compat.c` 不再生成。
- HMBIRD 默认不接管（`__hmbird_ops_enabled=0`）；`/proc/hmbird_sched/scx_enable` 节点由 DT `/soc/oplus,hmbird/version_type/type=HMBIRD_OGKI` 门控；启停写 1/0。真机行为尚未验收。
- 旧版 v0.1/v0.3 报告不再维护；当前数据以本文件与本次构建/统一发布为准。
