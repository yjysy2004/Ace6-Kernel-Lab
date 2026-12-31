# 2026-12-27 → 12-31 全会话蒸馏：AERA Recovery、ChargeKit、Ace6 内核与 Kernel Center

> 本文件基于当前 DSH 会话完整转录解压后整理：`session.v4.jsonl.zstd` 解压 149 MiB、33,097 条事件、366 turn、3,831 条 assistant 消息、3,891 次工具调用、494 条真实用户消息（时间 12-27 14:53 → 12-31 16:30 CST）。此前 `2026-12-31-session-distillation.md` 只覆盖 12-31 内核/模块段，本文件是全会话主线；两文并存。
> **会话边界**：AERA Recovery 属于本会话（3a58bb5e）；“旧 AK3 功能盘点 / R2 新内核起步 / 60 组候选 / Kernel Center v1.x 起源”属于另一条并行会话 `92fba729`，已单独蒸馏为 `2026-12-27_28-kernel-feature-inventory-session.md`，不要把两者混写。
>
> 原则：只记录有仓库/构建/发布/测试证据的事实；未验证项明确标注；不把“已配置/已构建”说成“真机已生效”。

## 1. 四条工作线总览

| 工作线 | 仓库 | 产出 | 最终状态 |
|---|---|---|---|
| AERA Recovery 适配 | `yjysy2004/Ace6-AERA` | v1.0.0（Test 6 R5i）recovery.img，100 MiB | 已发布；最终已知问题：流量卡 4G/5G 跳动、运营商名与实际卡不符；部分真机项仍受限 |
| ChargeKit 充电模块 | `yjysy2004/Ace6-ChargeKit` | v1.1.19 → v1.1.26-ace6.37 | 已发布到 v1.1.26；真机 PPS/APDO/11V/DTBO 写入/还原仍未全部实测（发布说明明确 SKIPPED） |
| Ace6 内核实验室 | `yjysy2004/Ace6-Kernel-Lab` | R1/R2 6.6.118、uwu 6.6.142；P0 通过、P1 部分实验成功；统一 Release `ace6-v1.0.9` | R2 四非 root profile + P0 均通过 9116/9116；P1 仅 flow core 通过，bridge/synproxy 阻塞；未刷入新内核 |
| Kernel Center 模块 | 同上（模块放 Kernel Lab） | v2.6.0 → v2.6.1 测试预发布 | v2.6.1 **PARTIAL**：Host 94 项 + UI 点击测试 + 真机写冒烟通过；SELinux Disabled、NFS/CIFS 无服务器受限 |

设备：OnePlus Ace 6（PLQ110 / SM8750），Android 17 / ColorOS 17；R2 内核 6.6.118；uwu 6.6.142；FinaSU 2.2.3 + SUSFS 2.4.0。本会话结束时设备仍运行原 R2 内核与 Kernel Center v2.5.0（测试后恢复），没有刷入新内核/新模块。

## 2. 第一阶段（12-27 ~ 12-28）：AERA Recovery 适配

### 2.1 起点与目标
- 用户提供本机 recovery 分区与 AERA（`AERA-Recovery/android_bootable_recovery`）、FinaSU（`LyraVoid/FinaSU`）上游，要求为 Ace 6（PLQ110/ktm）适配 AERA Recovery，并兼容 FinaSU / KSU 分支生态、GPU 驱动 nomount、多内核（原厂 boot、R2 AK3、uwu 原生 boot、uwu AK3）、中文默认界面、网络/蜂窝、SIM、解密、数据挂载、Rec 分区大小等。
- 输出仓库：`Ace6-AERA`（monorepo：AERA core 快照 `1cabc509…`、`device/oneplus/ktm`、FinaSU 2.2.1 资产、BakaSU pinned LKM、network pack、`tools/ktm` 镜像管线、docs）。
- 最终 Release：**v1.0.0 / Test 6 R5i**（2026-12-28），`recovery.img` 100 MiB，SHA256 `e9ef900ec1f9709c11f14c63ae9d7c4afd6fa3d3dbfe8cd90c6654b79e0ed69b`；刷入当前槽 `recovery` 分区，不擦数据。

### 2.2 关键实现/决策
- Root Manager provider 表：KernelSU、KernelSU Next、FinaSU、SukiSU Ultra、BakaSU；保留 FinaSU 共存 guard（检测到 FinaSU 时锁定其他 provider，FinaSU 自身可管理）；FinaSU 资产 2.2.1（保留 2.2.0）；BakaSU 无上游 LKM，使用 `build-bakasu-lkm.yml` 构建的 pinned LKM；ksud 从官方 APK 提取。
- 网络包：蜂窝/APN/运营商 UTF-16LE 解码、R5b 自动 APN、R5f 快速切卡 APN（PIE-safe 钩子）、`CM_UE_RAT_CHANGE` 自动重拨（最多 3 次）、PLMN 为空按 MCC/MNC 回退、默认 RAT 模式 `0x5c` 与 `NAS 0x34` 回读日志；复用原厂 ge106 Wi-Fi 加载清单 45 项，模块来自设备 `vendor_dlkm`。
- 多内核：R2 beta3 的 Wi-Fi 加载清单；内核不打包进 recovery 镜像（避免 boot 风险）；AERA 构建/镜像管线改为 manifest 驱动（`a4e6355`）。
- 界面/体积：默认中文与未翻译项补齐；精简/压缩（ksud-fina xz 5.89MB、bakasu 剥离符号 xz 2.79MB 等方案）；数据等待与启动顺序、解密弹出、触摸/显示/缩放等调优；TFLite 去重存在兼容性风险时恢复两份原始库优先触摸。
- 构建：AOSP 16 源码构建成本高，改为基于 pinned base 的镜像管线；GitHub Actions 兼容；输出镜像不入 git；已知镜像/CI 记录见 Release。

### 2.3 过程问题与最终状态
- 实机反复出现：黑屏/无法进 Rec（Test 2、某些 zstd 尝试）、紧急刷写恢复；网络/Wi-Fi/流量卡不可用；SIM1/2 与 APN 切换；Rec 首次不弹解密第二次才弹；默认语言/翻译；Rec 体积压缩；多内核兼容。
- 最终 v1.0.0 发布时明确保留的已知问题（未再改功能）：
  1. 流量卡网络会在 4G/5G 间跳变或掉回 4G；
  2. 界面显示的运营商名可能不是实际数据卡（不要只凭界面判断）。
- 自动化证据：主机逻辑 54/54、LVGL 模拟界面 55/55、镜像审计 9 项、切卡模拟 240/240；CI run `https://github.com/yjysy2004/Ace6-AERA/actions/runs/52227684232`。UI 主程序仍为预编译版本，源码中文词库修复未编入该镜像 UI。
- 后续：AERA 官方设备适配已在文档记录（`779d626`），Rec 工作截至 12-28 正式版收束。

## 3. 第二阶段（12-29 ~ 12-30）：ChargeKit 充电模块

- 仓库 `Ace6-ChargeKit`；用户要求：不改伪装温度/不绕过硬件保护；探索 120W 基准与持续功率；PPS/UFCS/APDO/11V/CP/ICL/IBAT 相关；单独开关、默认原厂温度、最高可调；UI 中文/说明；单独构建测试与发布；声明借鉴来源。
- 版本线（Release 时间 UTC；本地 CST +8）：
  - `v1.1.20-ace6.31`（12-30）：PPS 输入/握手修复；
  - `v1.1.21-ace6.32`（12-31 07:46 CST）：温控兜底修复（温度传感器异常/越界安全保护，避免把异常温度当 0℃）；
  - `v1.1.22-ace6.33`（12-31 08:21 CST）：第一阶段可靠性修复（Voter 所有权、温度异常、卸载、配置原子写入、WebUI 保存）；
  - `v1.1.23-ace6.34`（12-31 09:32 CST）：审计修复 M1 状态回滚、M2 strict env skip、M3 horae retry、L1/L2 去重、L3 customize warning、service tests；
  - `v1.1.24-ace6.35`（12-31 10:18 CST）：安全优化与协议审计（默认 relax off、WebUI 温度/limit source/CP 占位/运行日志、DTBO 卸载提示）；
  - `v1.1.25-ace6.36`（12-31 10:58 CST）：PPS 软件入口 6500→10950mA、PPS tag 85W→120W，保留温度/IBAT 保护；PPS/APDO 监控；
  - `v1.1.26-ace6.37`（12-31 11:03 CST）：DTBO 备份 SHA256/还原 guard、配置 schema v2 迁移、2S 功率估算标注；`bin/dtbo-guard.sh` pre/post/status。
- 关键事实/边界：
  - 设备充电头最高标称 68W；实机观察到约 11V 6.2A 档位；PPS/APDO 握手与 11V/UFCS 数据在本会话中有真机抓取/观察，但各版本发布说明仍把 PPS/APDO/11V 真机与 DTBO 写入/还原标为 SKIPPED/未完整验证。
  - 用户遇到异常发烫后排查：与容器/新模块相关，修复了温度异常兜底；最终版本仍不宣称所有充电协议档位都已真机验证。
  - 充电模块未在本会话最后阶段继续改；当前设备安装版本需以设备实际 `/data/adb/modules` 为准（本会话未最终重刷 ChargeKit）。
- 产物：各版本模块 ZIP + source ZIP + 校验；最新 `v1.1.26-ace6.37`，commit `154584a`。

## 4. 第三阶段（12-29 ~ 12-31）：Ace6 内核 R2 / uwu / P0

- 目标：R2 6.6.118 补全 P0（NFSv4/ACL、CIFS、nft XFRM/DUP/FIB/NETDEV/ARP、tc flower/actions/PIE/ETS 等），uwu 6.6.142 除风驰/HMBIRD 外对齐；保持 ABI 9116/9116、GKI、vendor 模块、充电驱动不破坏。
- 基线/已通过（本会话前段证据）：
  - R2 daily-root run `52892275291`（`1340d91`）：features 116、stock 9116/9116、3272/3272、layout/GKI 通过。
  - R2 full-root run `52898802865`（`0f70729`）：features 117、9116/9116、3272/3272、layout/GKI 通过。
  - uwu run `52892336277`：P0 23/23 + deps 23/23、forbidden 0、HMBIRD absent、ABI 4871/0/707/0。
- 统一 Release：`ace6-v1.0.9`（Pre-release，12-30 16:38 CST）包含 Stock 6.6.118 + uwuAOSP 6.6.142 + Kernel Center/ChargeKit；Kernel Center 最新测试预发布 `kernel-center-v2.6.1-test`。
- 本会话发现的 R2 非 root ABI 问题：`fix_abi_layout.py` 只在 `WITH_FINASU` 分支执行，`control`/`storage` stock 8064/9116；修复 commit `4d42bf4` 后四 profile 全部通过（见 §6）。
- 未做：真机刷入新内核/AVB/启动测试、NFSv4/ACL 真机挂载、nft/tc/CIFS/DAMON 真机专项；R2/uwu 新 BTF/镜像仍是构建验证，不是真机证明。

## 5. 第四阶段（12-31）：Kernel Center v2.6.0 → v2.6.1

- 原 v2.6.0 保持不动；v2.6.1 工作副本 `/root/ktm-klab-work/kc-2.6.1`；源码/测试/报告在输出目录与 pre-release。
- 修复与实现（详见 `kernel-center-v2.6.1-implementation-notes.md`）：
  - BBR/CAKE 共享 `default_qdisc`：保存原始 CC/qdisc、统一期望、写后回读、失败回滚、按原值恢复、不猜 cubic/pfifo_fast；
  - weaknet 逐参数事务、partial/幂等/回滚；NAT/FWD 原子替换+旧表恢复；IP 转发 owner 共享；service 只恢复启用项；uninstall restore-all；配置/状态原子写与 `state.tx` 中断恢复；
  - 统一协议行 + 旧输出兼容；DAMON/NTSYNC/binfmt 覆盖；
  - 五页 UI（总览/性能/网络/监控/内核能力）、每项独立进度/“恢复此项”、诊断摘要、原始值/验证/IP 转发显示、恢复按钮；
  - 测试 94 项 Host（含真实 SIGKILL、恢复失败组合矩阵、只读矩阵、weaknet 幂等、veth NAT mock）；UI 10 个恢复按钮点击测试；真机写冒烟 + 恢复原值。
- 产物：`Ace6-Kernel-Center-v2.6.1.zip` `e2577db3…`、source `a213b760…`；pre-release `kernel-center-v2.6.1-test`；原 v2.6.0 校验未变。
- 受限：SELinux 当前 `Disabled`（无 enforce 节点）；NFS/CIFS 无服务端；UI 是导航+逐项状态/进度/恢复，不是每项独立重写；未刷机。

## 6. 内核 P1 NFT 实验（12-31，持续到本文件写入）

- 三个功能：`NF_TABLES_BRIDGE`、`NF_FLOW_OFFLOAD`、`NFT_SYNPROXY`；目标 ABI 9116/9116。
- 结果矩阵：
  - `p1-nft-bridge` (`d641cd1`)：8137/9116，979 changed；原因 `netns_nf.hooks_bridge` 改变 `struct net` 布局；需结构级重排，阻塞。
  - `p1-nft-flow` (`e7bcd1b`)：8137/9116，979；`ft` guard 已执行但还有 `nf_tcp_net/nf_udp_net.offload_timeout` 字段。
  - `p1-nft-synproxy` (`a1b88cb`)：9106/9116，10 changed；`SYN_COOKIES` 单独安全（`p1-syn-cookie` success），10 项来自 `NETFILTER_SYNPROXY`/`NFT_SYNPROXY`；阻塞。
  - `p1-flow-core`：先去掉 `NFT_FLOW_OFFLOAD` 仍 8137/979；随后把 `offload_timeout` 迁到隐藏尾部的 `struct netns_ft` 并改 8 处引用（`b75229a`），修编译 `(void)tn`（`30509c5`）；run `52929260882` **success**：stock **9116/9116**、all_scanned 3272/3272、features 117、layout/GKI true、Image SHA256 `8770b3a4d77e8253ef691664a62852ac8a5d9574f40b55f59ac2e5d3b09b5dbf`。
  - `p1-bridge-family`：仅写 `NETFILTER_FAMILY_BRIDGE=y` 不生效（无提示 bool），success 但无符号；说明它由 `NF_TABLES_BRIDGE` select。
- **后续突破**：`p1-flow-full`（`bbaf087`，重新启用 `NFT_FLOW_OFFLOAD=y`）run `52932095606` **success 9116/9116**，Image SHA256 `f4193c0dfe5065f70b6d8ea1154c78f6047f4d06d4929ecd07b8d5876df71785`；`p1-syn-alias`（`2106917`，`NF_CT_EXT_SYNPROXY` 别名到 stock ACCT 槽）run `52932566381` **success 9116/9116**，Image SHA256 `d49dd832e88661fb99d9b59ed2fba0be1a3d7c699ecc4a88c29d375cfe26442c`；组合 `p1-flow-syn`（`bc96a55`）run `52934723392` 进行中。
- 结论：flow（含 offload）与 synproxy 的 ABI guard 均已通过 9116；仅 bridge 的 `hooks_bridge` 结构阻塞；全部未合 main、未发布、未刷机（flash_approved: false）。
- 报告：`P1-NFT-ABI研究报告.md`、`P1-NFT-bisect-20261231.md`、`Ace6-Kernel-P1-flow-core-构建结果.md`、`docs/ace6-kernel-lab/p1-nft-abi-evaluation-20261231.md`。

## 7. R2 非 root profile 最终验证（本会话结果）

| profile | run | features | stock | all_scanned | layout/GKI | Image SHA256 |
|---|---|---|---|---|---|---|
| control | 52909085968 | 65 | 9116/9116 | 3272/3272 | true/true | e111f35e… |
| storage | 52912174944 | 75 | 9116/9116 | 3272/3272 | true/true | c9388534… |
| containers | 52913858422 | 78 | 9116/9116 | 3272/3272 | true/true | 6168f7b3… |
| games | 52917503508 | 66 | 9116/9116 | 3272/3272 | true/true | 5b41299b… |

- 修复 commit `4d42bf4`；文档 `r2-nonroot-control-20261231.md`。
- 这些是构建/ABI 验证，不是真机结果。

## 8. 真机与安全边界（本会话实际做过）

- 真机只读：内核/模块/网络/队列/SELinux/NFS 能力/内核参数检查；AERA/ChargeKit 的实机结果见各自 Release/测试记录。
- Kernel Center v2.6.1 真机写冒烟（临时独立 conf/state，不写模块原配置）：BBR/CAKE 实际切换并恢复 `bbr3/cake`；weaknet on/off；NAT/FWD 自有 nft 表；tmpfs 挂载/卸载；最终恢复 `bbr3/cake/ip_forward=1/tcp_mtu_probing=1`，模块仍 v2.5.0。
- 真机 SELinux `getenforce` 返回 `Disabled`；`/sys/fs/selinux/enforce` 不存在；策略回归未做（不是“宽严切换”能替代策略测试）。
- NFS/CIFS：设备/容器无 nfsd/exportfs/smbd，真机挂载未做；`mount-share nfs4` 无服务器正确拒绝。
- 未刷入任何新内核/新模块到设备（除临时模块目录 smoke 后恢复）；ChargeKit/内核刷机均未在本会话末执行。

## 9. 交付物与入口

- 仓库：`Ace6-Kernel-Lab`（内核/模块/统一 Release）、`Ace6-AERA`（Recovery）、`Ace6-ChargeKit`（充电）。
- 内核/模块文档：`docs/ace6-kernel-lab/`（含本文件、`2026-12-31-session-distillation.md`、`r2-nonroot-control-20261231.md`、`p1-nft-abi-evaluation-20261231.md`、`kernel-center-v2.6.1-implementation-notes.md`、01–08 维护手册）。
- Kernel Center v2.6.1：输出 `KernelCenter-v2.6.1/`；pre-release `kernel-center-v2.6.1-test`；工作副本 `/root/ktm-klab-work/kc-2.6.1`。
- 内核构建报告：`Ace6-Kernel-R2-control验证.md`、`Ace6-Kernel-P1-flow-core-构建结果.md`、`P1-NFT-ABI研究报告.md`、`P1-NFT-bisect-20261231.md`、`Ace6-Kernel-P0-uwu对齐执行报告.md` 等（输出目录 `Ace6内核充电协议研究-20261228/`）。
- 主要版本：AERA v1.0.0（Test 6 R5i）；ChargeKit v1.1.26-ace6.37；Kernel Lab `ace6-v1.0.9` + `kernel-center-v2.6.1-test`。

## 10. 未完成/未验证清单

1. P1 bridge：`hooks_bridge` 结构级重排；flow：`NFT_FLOW_OFFLOAD` 重新启用后的 ABI；synproxy：10 项 CRC 的字段定位；均未合 main、未发布。
2. 真机：新内核刷入/启动/AVB、NFSv4/ACL、nft/tc/CIFS/DAMON、SELinux 策略、NFS/CIFS 服务端挂载、充电 DTBO/PPS/APDO/11V 完整回归。
3. Kernel Center UI：五页导航/逐项状态/独立进度/恢复按钮/诊断摘要已有，仍未逐项彻底重写全部交互；`EFFECTIVE=unknown` 是诚实状态（无业务实测）。
4. R2 四 profile 与 uwu 新构建均为 ABI/配置验证，不是真机证明。
5. ChargeKit 最新版本真机充电项仍按 Release 标注 SKIPPED，不当已通过。
