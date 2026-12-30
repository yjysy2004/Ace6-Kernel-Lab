# uwu 6.6.142 + FinaSU v2.2.3 ABI 强匹配记录

## 当前产物

- 内核基线：`s81830531-design/resukisu_gki_kernel_oneplus_ktm_uwu` @ `88c86f87`
- Root：FinaSU `v2.2.3-b044a462`（UAPI 7，33475）+ SUSFS 2.4.0 Inline；HMBIRD 仅 3 个兼容导出（供 `sched-walt.ko`）
- 构建：run `52707929677`，Ubuntu clang 22.1.8，Image + modules 成功；随统一发布 `ace6-v1.0.9`（同页：R2 内核 + uwu 内核 + Kernel Center v2.2.3 + ChargeKit）
- 真实版本串：`6.6.142-android15-8-4k-uwu`（与 uwu 厂商模块 vermagic 一致）
- `Module.symvers`：19690 条

## vendor 模块 ABI（991 个 .ko）

| 项目 | 数量 |
|---|---|
| 模块导入的唯一符号 | 5578 |
| 与内核导出 CRC 匹配 | 4871 |
| CRC 不匹配 | 0 |
| 不在内核 Module.symvers（由其他 vendor 模块提供） | 707 |
| 真正缺失（内核未导出、vendor 模块也未提供） | 0 |

结论：vendor 模块 4871/4871 导入符号 CRC 强匹配、0 不匹配、0 未知缺失。

## 本轮说明（2026-12-30）

- FinaSU 升级到 v2.2.3：管理器高级安装选项、自动安全模式、NoMount v2.4.1；上游修复 #128（`CONFIG_KSU_SUSFS_SUS_PATH=y` 时不再编译独立 path hide），仓库已删除 `finasu-compat.patch`，构建不再应用；UAPI 仍为 7、签名证书仍为原 FolkSU 证书（716 字节，`2d89…8458`）。
- 新增内核功能与 ABI 排除项见根 README、`R2-FEATURES.md` 与 release notes：KSM/ZSWAP/MPTCP/FANOTIFY/CGROUP_PIDS 因原厂 ABI 不编入；NF_TABLES/IPVLAN/Btrfs 通过 ABI 布局保护保留；IPVLAN L3S 用 veth+bridge 替代。
- 旧版 v0.1/v0.3 报告不再维护；当前数据以本文件与统一发布 `ace6-v1.0.9` 为准。
