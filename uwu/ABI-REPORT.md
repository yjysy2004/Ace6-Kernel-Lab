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


## 2027-01-01 OTA 全量复核（ktm-1798767580 / 17.0.203）

- 触发：master 要求对 `s81830531-design/uwuaosp-for-ace6-ktm-OTA` 最新 OTA 做全量校验。实现：`uwu/ota_verify.py` + `.github/workflows/uwu-ota-verify.yml`；**在工作流 ubuntu runner 上执行**，手机只收小报告。
- 运行：https://github.com/yjysy2004/Ace6-Kernel-Lab/actions/runs/53123057516 （success）；报告：`uwu/OTA-VERIFY-20270101.md`。
- 结果：
  - 分片/整包 SHA-256、payload `FILE_HASH`/`METADATA_HASH` 通过；45 个分区全部解包校验通过。
  - 模块 991（vendor_boot 399 + vendor_dlkm 497 + system_dlkm 95），imports 5578，exports 5374，vermagic 全为 `6.6.142-android15-8-4k-uwu SMP preempt mod_unload modversions aarch64`。
  - 用我们的 `Module.symvers`（19839 symbols）校验：matched 4871 / mismatched 0 / missing_vendor_provided 707 / missing_unexplained 0。
  - 与新 OTA 对比旧 ABI 基线：imports 新增 0、删除 0、CRC 变化 0；exports 仅旧数据误提取的 `gpl`/`strings` 两项被清理。**新数据已更新到 `uwu/vendor-imports.json` / `vendor-exports.json`**。
  - 官方 OTA boot 内核（`6.6.142-android15-8-4k-uwu`，Android clang 22.0.2，2027-01-01 09:03:17 CST） vs 我们（Ubuntu clang 22.1.8，13:22:00 CST）：导出符号 16701 vs 17477；官方独有 0；CRC 变化 0；我们多 776（R2 功能）；HMBIRD 唯一符号名 98/98；`HMBIRD` 导出 4/4；`HMBIRD_SCHED`/`SCHED_WALT`/`HZ`/`PREEMPT` 等 config 一致。
  - DTBO 12/12 overlay 含 `oplus,hmbird` + `HMBIRD_OGKI`；`sched-walt.ko` 在 `modules.load` 中，`ktm_hmbird_*` 导入 CRC 全匹配。
  - 官方 config 与我们的差异：官方独有/变化 9 项（均工具链/默认 cubic/USB 串口，全部在允许表）；我们多 167 项 R2 功能；预期外差异 0。
- 结论：**新 OTA 与我们的 uwu 内核在 ABI、配置、DTBO、HMBIRD/sched-walt 符号层面完全兼容；没有“用老系统 ABI 校验导致新系统风驰坏”的证据。** ABI 数据此前来源日期是 2026-12-27，但内容与新 OTA 完全一致；现已更新为新 OTA 数据。
- 仍不能证明 HMBIRD 运行时行为：HMBIRD 默认不接管（`scx_enable=0`）；真机问题请查 `scx_enable`、`sched-walt.ko` 加载、`dmesg` 中 hmbird/walt/sched 报错、是否被 Scene 等接管；另本内核用 Ubuntu clang 22.1.8（官方用 Android clang 22.0.2），虽 ABI/符号完全一致，若要排除编译器代码生成差异，可用 `uwu-build.yml` 的 `android-22.0.2` 重编做对照。
