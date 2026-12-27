# OnePlus Ace 6 · R1.1 双 Recovery 实验基线

PLQ110 / ossi / SM8750。诊断工程，不是可刷内核。只构建 ARM64 Image，保留 HMBIRD、模块版本检查、CFI 和签名保护；不增加第三方 Root 或修改厂商分区。

## 构建和判读

在 Actions 中手动运行 **Ace6 R1.1 — kernel and dual Recovery ABI**。工作流使用 Ubuntu 24.04 和 LLVM 18，从固定的官方源码归档开始。先编译四个关键对象，检查回收路径对 `android_vh_mm_get_zone_mark` 的引用、导出和 CRC `0xb74f2db0`，然后链接 Image。使用新 WORK，不复用 R1 的源码或输出目录。云端只缓存 ccache（2G 上限，按编译器内容检查），不缓存内核源码树、密钥或最终镜像。首轮没有热缓存，实际命中率以日志为准。

离线检查覆盖普通启动、原厂 Recovery、Aera Recovery、vendor_boot 和 vendor_dlkm。最终还对照原厂 9116 个导出。`check_abi.py` 返回 2 表示扫描到的模块仍有缺口，1 表示更广的原厂接口有差异，0 只表示符号与 CRC 检查通过。两种 Recovery 都要真机测试；不能用单侧结果代替另一侧。没有完整的 system_dlkm 验证，也没有真机放行。

构建报告和诊断镜像分别保留 7 天。只要成功生成 Image，就在私有 Actions 中留存带 SHA-256、提交号、检查状态的分析包。即使有产物，两项检查任一失败仍为红灯。无 AK3、无发布、不允许据此刷机。仓库不含手机原始分区、驱动二进制、私钥或凭据。

## R1.1 候选补丁

首轮缺失的 110 个符号已按 [Android common 6.6.165](https://android.googlesource.com/kernel/common/+/c0a5051a72853684b8d1badb447b68bed00a3f92/) 对照，行号见 `baseline/ack-map.tsv`。在一加 6.6.118 上逐项回移 51 组钩子的声明、调用、导出（102 个符号），以及 7 个函数，包括保留原 UFS 入口的有界 CQ 轮询。保留一加 EROFS 检查和原有回收条件。源码检查不等于已编译通过，更不等于运行时兼容。

`vendor_data_pad` 依赖 `CONFIG_GKI_DYNAMIC_TASK_STRUCT_SIZE` 和实际任务结构体分配、访问语义。本轮不单独补数组、不绕过全表检查。若它仍缺失，原厂全表步骤应当失败。任务结构体、Oplus 栈映射、system_dlkm 和实机行为仍须独立核对。

## 来源

- [OnePlusOSS Ace 6 common](https://github.com/OnePlusOSS/android_kernel_common_oneplus_sm8750/tree/65b954a773b183a9999b06bb1b2f921f12eaaf11)（不假定与实际 OTA 完全一致）
- [Ace 6 HMBIRD patch](https://github.com/zy071114-design/ace6-gki-6.6-fengchi-folksu/blob/31a29dcb174a89bbfb0eb88d9aa71b2bf4458c61/patches/fengchi-ace6.patch)
- [Android common 6.6 内存水位钩子](https://android.googlesource.com/kernel/common/+/c0a5051a72853684b8d1badb447b68bed00a3f92/mm/vmscan.c)
