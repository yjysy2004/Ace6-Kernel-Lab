# OnePlus Ace 6 · R1 双 Recovery 基线

> **main 分支是历史快照**：最新开发在 `r2-features`（R2）与 `uwu-6.6.142`（uwu）分支。当前预发布：R2 `r2-daily-root-v1.0.6`、uwu `uwu-6.6.142-finasu-v0.5`，均为单一 AK3 单包（内核 + Kernel Center v2.2.1 + ChargeKit v1.1.19）；正式 Latest 为 `r2-daily-root-v1.0.2`。2026-12-30 起不再单独发模块包；KSM/ZSWAP/MPTCP/FANOTIFY/CGROUP_PIDS 因 ABI 不编入；IPVLAN 保留 L2/L3，L3S 用 veth+bridge（模块自带脚本）替代。详见 r2-features/uwu 分支的 README 与 Releases。


PLQ110 / ossi / SM8750。诊断工程，不是可刷内核。只构建 ARM64 Image，保留 HMBIRD、模块版本检查、CFI 和签名保护；不增加第三方 Root 或修改厂商分区。

## 构建和判读

在 Actions 中手动运行 **Ace6 R1 — kernel and dual Recovery ABI**。工作流使用 Ubuntu 24.04 和 LLVM 18，从固定的官方源码归档开始。先编译四个关键对象，检查回收路径对 `android_vh_mm_get_zone_mark` 的引用、导出和 CRC `0xb74f2db0`，然后链接 Image。

离线检查覆盖普通启动、原厂 Recovery、Aera Recovery、vendor_boot 和 vendor_dlkm。最终还对照原厂 9116 个导出。`check_abi.py` 返回 2 表示扫描到的模块仍有缺口，1 表示更广的原厂接口有差异，0 只表示符号与 CRC 检查通过。两种 Recovery 都要真机测试；不能用单侧结果代替另一侧。没有完整的 system_dlkm 验证，也没有真机放行。

构建报告保留 7 天。仅全表通过后保留实验 Image，不自动生成 AK3。仓库只含补丁、脚本、内核配置和接口表，不含手机原始分区、驱动二进制、私钥或凭据。

## 来源

- [OnePlusOSS Ace 6 common](https://github.com/OnePlusOSS/android_kernel_common_oneplus_sm8750/tree/65b954a773b183a9999b06bb1b2f921f12eaaf11)（不假定与实际 OTA 完全一致）
- [Ace 6 HMBIRD patch](https://github.com/zy071114-design/ace6-gki-6.6-fengchi-folksu/blob/31a29dcb174a89bbfb0eb88d9aa71b2bf4458c61/patches/fengchi-ace6.patch)
- [Android common 6.6 内存水位钩子](https://android.googlesource.com/kernel/common/+/c0a5051a72853684b8d1badb447b68bed00a3f92/mm/vmscan.c)
