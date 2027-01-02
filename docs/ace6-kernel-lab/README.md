# 一加 Ace 6 内核实验手册｜R1 → R2 Beta3

记录截至 2026-12-30（北京时间）。设备：PLQ110 / ossi / sun / SM8750，Android 17，4 KiB 页，虚拟 A/B。**对应仓库统一后的 `main`（原 `r2-features` / `uwu-6.6.142` 已合并）；R2 与 uwu 共用主文档与模块。**换 OTA 后先重建基线，不把旧证书、偏移、CRC 或槽位当常量。

**交接状态：** [Beta3 已预发布](https://github.com/yjysy2004/Ace6-Kernel-Lab/releases/tag/r2-daily-root-beta3)，使用第 9 轮的内核。先前 R2 能刷入、能进系统，用户反馈 REC 正常，确定的故障是 Wi-Fi 开关打不开；移动数据当时未确认。Beta3 的修复已通过离线检查，尚无本版实机结果。下一位接手者请先填[实机验收单](04-device.md)，不要把上一版的成功项直接勾上。

| 现在要做什么 | 从这里开始 |
|---|---|
| 换固件、更新源码、复现构建、看懂 CI 红灯 | [01 · 从基线到成品镜像](01-build.md) |
| Wi-Fi 打不开，或 CRC 全绿但驱动不工作 | [02 · 三分区与模块信任排查](02-wifi.md) |
| 修复安装错误、打包、低流量发布、处理 403 | [03 · AnyKernel3 和 Releases](03-release.md) |
| 刷前检查、故障取证、回退、记录下一版 | [04 · 实机验收与复盘模板](04-device.md) |
| 模块 WebUI、开关、CI 打包和双附件发布 | [05 · Ace6 内核功能中心模块](05-module.md) |
| 后续适配 uwuAOSP / ReSukiSU 的差异与路线 | [06 · uwuAOSP 对比与后续适配](06-uwu-aosp.md) |

## 哪次改了什么

轮次是 Actions 的运行号，**不是** Beta 版本号。下面的提交可在仓库根目录用 `git show --stat <短提交号>` 查看。报告附件设为 7 天留存，过期后运行页仍可作为索引。

| 运行 | 提交 | 结果与教训 |
|---|---|---|
| [#1](https://github.com/yjysy2004/Ace6-Kernel-Lab/actions/runs/52108957207) | `1d390c6` | R1 未过全表，缺 110 项。能链接不等于能承载原厂驱动。 |
| [#2](https://github.com/yjysy2004/Ace6-Kernel-Lab/actions/runs/52116210525) | `138b2e9` | R1.1 恢复 109 项，仍缺 `vendor_data_pad`，9115/9116。 |
| [#3](https://github.com/yjysy2004/Ace6-Kernel-Lab/actions/runs/52142995195) | `c7d3c71` | R1.2 通过。引入动态任务数据并对齐 DMA-BUF 字段，保留为非 Root 基线。 |
| [#4](https://github.com/yjysy2004/Ace6-Kernel-Lab/actions/runs/52151939419) | `d83276f` | R2 `daily` 通过。先独立验证容器、NTSYNC 和存储。 |
| [#5](https://github.com/yjysy2004/Ace6-Kernel-Lab/actions/runs/52155137854) | `ecd984c` | `daily-root` 链接失败：FinaSU 引用了锁定 SUSFS 未提供的函数。 |
| [#6](https://github.com/yjysy2004/Ace6-Kernel-Lab/actions/runs/52161173536) | `88bd1fb` | 修正接口后通过。Beta1、Beta2 内核相同，安装工具不同。Beta2 暴露 Wi-Fi 问题。 |
| [#7](https://github.com/yjysy2004/Ace6-Kernel-Lab/actions/runs/52190149944) | `00c7c7c` | 默认档补回 7 项旧功能，87 项检查通过。不是 Wi-Fi 修复证明。 |
| [#8](https://github.com/yjysy2004/Ace6-Kernel-Lab/actions/runs/52199214809) | `41f679c` | BTF 去重，14 条重复 ID 警告消失，保留冲突检查。 |
| [#9](https://github.com/yjysy2004/Ace6-Kernel-Lab/actions/runs/52210422696) | `b2316d2` | 恢复原厂模块证书和两张权限表；90 项配置、ABI、布局、策略通过。Beta3 的内核来源。 |
| [#10](https://github.com/yjysy2004/Ace6-Kernel-Lab/actions/runs/52214152544) | `3c5b859` | 两次打包摘要一致；创建 Release 都返回 403，预建标签也未解决。 |
| [#11](https://github.com/yjysy2004/Ace6-Kernel-Lab/actions/runs/52214536064) | `2fb5a92` | 云端上传至预建草稿成功。核验后由仓库账号发布；没有重新编译。 |

## 版本身份

- 原厂：`6.6.118-android15-8-ge10635625ae9-abogki577807702-4k`。镜像摘要指从 boot 提取的 **Image**，不是整个分区文件。
- Beta3：`6.6.118-android15-8-ace6-r2-daily-root-4k`。同档多轮共用此字符串，不能仅凭 `uname -r` 区分 Beta2 和 Beta3。保留安装包摘要和安装记录。
- Beta3 标签 `r2-daily-root-beta3` 指向 `b2316d204c371fc5c32d246d68f19df34bbd81cf`。打包脚本和本文档在后续提交中，请从 `main` 看，不要从标签寻找。

**2026-12-28 起的后续构建：** 真实内核改用原厂 release `6.6.118-android15-8-ge10635625ae9-abogki577807702-4k` 和原厂构建时间 `Fri Oct 23 14:59:05 UTC 2026`；管理器 `Kernel build` 改为 `v2.2.3-b044a462@云卷云舒意-ace6-r2-daily-root-4k`（老 AK3 的 `@三叶` 来自 FinaSU 本地分支名，这里用同名机制）。`ace6-r2-daily-root-4k` 作为构建品牌保留在 `build-info.txt`、包名和文档，不再出现在真实 `uname`。源数据和限制见 [01-build.md](01-build.md#版本串构建时间和管理器名字)。历史 Beta3 仍是旧字符串，不要混用。

| 对象 | SHA-256 |
|---|---|
| 原厂 Image | `0693d2b9ff61f95588507abd1deab39a4b63a530175f582445c2ca6de0e49fef` |
| Beta1 / Beta2 Image | `30a32ee7b5be8dad60fb4cba6ec6e7b1857899bb1c3aaf4bdbbd7bcaca7db95c` |
| Beta3 Image | `c1959b62846f8023a24ae27f008246dbf4e44b092d0c7952847dd16b775607bf` |
| Beta3 ZIP，18,439,301 字节 | `a0167f9b85f9683071565f425f02dae946fcdcf23cfbfd1ae0e587acd36d4667` |

本目录只收录可复核的结论和步骤。设备镜像、私钥、账号令牌、未脱敏日志和用户数据不入库。

## 2026-12-31 追加

- [**Ace6 项目会话总蒸馏（12-27→12-31）：AERA Recovery、ChargeKit、内核与 Kernel Center**](2026-12-27_31-session-master-distillation.md)（已合并 Rec/内核/模块全部内容）
- 证据报告：[R2 非 root ABI guard 与四 profile](r2-nonroot-control-20261231.md)、[P1 NFT ABI 评估](p1-nft-abi-evaluation-20261231.md)
- 设计档案：[60 组功能候选](ace6-candidates.md)、[运行时决定](runtime-decisions.md)

当日结果：R2 `control`/`storage`/`containers`/`games` 四个 profile 均通过 9116/9116 与 layout/GKI；P1 flow（含 offload）、synproxy（KABI reserve）、bridge 单功能及三功能合并均通过 9116；最终候选 `p1-nft-kabi` `a15fcfd` 已同步 main 并通过，override reassigning 0；所有 P1 分支独立、未合 `main`、未发布。


## 2027-01-01 追加

- [ChargeKit 2027-01-01 适配蒸馏：双引擎门禁、审计修复、WebUI 性能与多机型/许可边界](2027-01-01-chargekit-dual-engine-webui-distillation.md)
- 当日结果：ChargeKit `v1.4.1-ace6.46`（v1.3.0 双引擎 → v1.4.0 审计修复 → v1.4.1 WebUI 性能）；统一正式版 **`ace6-v1.2.0`**（Stock 6.6.118 + uwu 6.6.142 HMBIRD + Kernel Center v2.6.19 + ChargeKit v1.4.1）；旧正式 Latest `r2-daily-root-v1.0.2` 被正式版取代。`v1.3.1` 误改已撤回删除。
- 真机反馈：ChargeKit v1.4.0 WebUI 打开/轮询卡顿；设备 Kernel Center v2.6.8 分类旧。前者 v1.4.1 已优化（模拟 harness 126/126，真机待验）；后者 v2.6.19 已归位（需安装新模块）。
- uwu OTA 复核：`uwuaosp-ktm-1798767580`（17.0.203）在 Actions 全量校验通过；我们的 uwu 内核与 OTA 的 ABI/配置/DTBO/HMBIRD 符号完全兼容（详见 `uwu/OTA-VERIFY-20270101.md` 与 [uwu 文档](06-uwu-aosp.md)）。
- Ace 6 当前参数保持不变；其他机型不写规则、维持原厂；以后扩展只允许 QC/PD 与 PPS 55W。

## 2027-01-02 追加

- [cvchg 与 Ace6 ChargeKit 深度对比（v2.5.0 / v2.6.0-beta.1 对 v1.4.4 全功能/Lite）](2027-01-02-cvchg-vs-chargekit.md)（源文在 ChargeKit 仓库 `docs/cvchg-vs-chargekit.md`）
- 当日发布：ChargeKit `v1.4.4-ace6.49`（全功能 + Lite）加入左右滑动切页与切页降载；Kernel Center `v2.6.20` 加入 WebUI 左右滑动切页；正式版 `ace6-v1.2.0` 同页更新为 KC v2.6.20 + CK v1.4.4 全功能/Lite。
