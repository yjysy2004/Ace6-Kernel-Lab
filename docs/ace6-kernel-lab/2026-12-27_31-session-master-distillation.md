# Ace6 项目会话总蒸馏（2026-12-27 → 12-31）：AERA Recovery、ChargeKit、内核与 Kernel Center

> 按用户要求合并整理：不再区分 Rec / 内核会话，统一成这一份总蒸馏。
>
> 来源：
> - 当前会话 `session-3a58bb5e-55a7-4e82-b4a7-e24d7fa96069`：12-27 14:53 → 12-31 16:30 CST；完整转录解压后 149 MiB、33,097 条事件、366 turn、3,831 条 assistant 消息、3,891 次工具调用、494 条真实用户消息。
> - 并行会话 `session-92fba729-d3fd-4c71-9ffc-36137041bfba`：12-27 19:41 → 12-28 21:23 CST；解压约 30 MiB、111 turn、806 条 assistant 消息、1,489 次工具调用、132 条真实用户消息；负责“旧 AK3 功能盘点 / R2 新内核起步 / Kernel Center 起源”。
>
> 原则：只写有仓库、构建、发布或测试证据的事实；构建通过≠真机通过；未验证项明确标注。细节证据见文末“证据文档”。

## 0. 四条工作线

| 工作线 | 仓库 | 最终产物 | 状态 |
|---|---|---|---|
| AERA Recovery 适配 | `yjysy2004/Ace6-AERA` | v1.0.0 / Test 6 R5i，`recovery.img` 100 MiB | 已发布；保留 4G/5G 跳动、运营商显示不符两项已知问题 |
| ChargeKit 充电模块 | `yjysy2004/Ace6-ChargeKit` | v1.1.19 → v1.1.26-ace6.37 | 已发布；PPS/APDO/11V/DTBO 真机项未全部验证（Release 标注 SKIPPED） |
| Ace6 内核实验室 | `yjysy2004/Ace6-Kernel-Lab` | R1/R2 6.6.118、uwu 6.6.142；R2 四 profile + P0 通过；P1 flow/synproxy 通过、bridge 阻塞；统一 Release `ace6-v1.0.9`、测试 `kernel-center-v2.6.1-test` | 构建验证通过；未刷入新内核 |
| Kernel Center 模块 | 同上 | v2.6.0 → v2.6.1 测试预发布 | **PARTIAL**：Host 94 项 + UI 点击测试 + 真机写冒烟通过；SELinux/NFS-CIFS 受限 |

设备：OnePlus Ace 6（PLQ110 / SM8750），Android 17 / ColorOS 17；R2 内核 6.6.118，uwu 6.6.142；FinaSU 2.3.0 + SUSFS 2.4.0。本会话结束时设备运行原 R2 内核与 Kernel Center v2.5.0（临时测试后恢复），未刷入新内核/新模块；ChargeKit 安装版本以设备实际为准（本会话末未重刷）。

## 1. AERA Recovery（12-27 ~ 12-28）

- 目标：为 Ace 6 适配 AERA Recovery，兼容 FinaSU/KSU 分支生态、GPU 驱动 nomount、多内核（原厂 boot、R2 AK3、uwu 原生 boot、uwu AK3）、中文默认界面、网络/蜂窝/SIM、解密与数据挂载、Rec 分区体积。
- 仓库 `Ace6-AERA`：AERA core 快照 `1cabc509…`、`device/oneplus/ktm`、FinaSU 2.2.1 资产、BakaSU pinned LKM、network pack、`tools/ktm` 镜像管线、docs。
- 发布：**v1.0.0 / Test 6 R5i**（2026-12-28），`recovery.img` 100 MiB，SHA256 `e9ef900ec1f9709c11f14c63ae9d7c4afd6fa3d3dbfe8cd90c6654b79e0ed69b`；刷当前槽 `recovery`，不擦数据。
- 实现/决策：
  - Root Manager provider 表：KernelSU、KernelSU Next、FinaSU、SukiSU Ultra、BakaSU；FinaSU 共存 guard；FinaSU 2.2.1（保留 2.2.0）；BakaSU 无上游 LKM，使用 pinned 构建 LKM；ksud 从官方 APK 提取。
  - 蜂窝：自动 APN、快速切卡 APN（PIE-safe 钩子）、`CM_UE_RAT_CHANGE` 自动重拨最多 3 次、PLMN 为空按 MCC/MNC 回退、默认 RAT `0x5c`、`NAS 0x34` 回读；复用原厂 ge106 Wi-Fi 加载清单 45 项，模块来自 `vendor_dlkm`。
  - 多内核/Rec：内核不打包进 recovery；R2 beta3 Wi-Fi 清单；manifest 驱动镜像管线（`a4e6355`）。
  - 界面/体积：默认中文与补齐翻译；精简/压缩（ksud-fina xz 5.89MB、bakasu 剥离符号 xz 2.79MB 等方案）；数据等待/启动顺序/解密弹出/触摸显示；TFLite 去重风险时恢复两份原始库。
- 过程问题：黑屏/无法进 Rec（Test 2、部分 zstd 尝试）、紧急刷写；网络/Wi-Fi/流量卡、SIM1/2、APN；首次不弹解密、第二次才弹；默认语言；REC 体积与多内核；fastbootd 一度疑似分区丢失，后判断是 Rec 进不去。
- 发布时保留的已知问题（之后不再改功能）：① 流量卡在 4G/5G 间跳变/掉回 4G；② 界面运营商名可能与实际数据卡不符。自动化：主机逻辑 54/54、LVGL 55/55、镜像审计 9、切卡模拟 240/240；CI `actions/runs/52227684232`；UI 主程序仍预编译，源码中文词库未编入该镜像 UI。

## 2. ChargeKit（12-29 ~ 12-31）

- 目标：120W 基准下安全探索持续充电；不改温度/不绕硬件保护；UFCS/PPS/APDO/11V/CP/ICL/IBAT；开关与默认原厂温度；独立仓库/构建/发布；声明借鉴。
- 发布线（CST）：`v1.1.20-ace6.31`（PPS 输入/握手修复）→ `v1.1.21-ace6.32`（温控兜底）→ `v1.1.22-ace6.33`（第一阶段可靠性）→ `v1.1.23-ace6.34`（审计 M1-M3/L1-L3）→ `v1.1.24-ace6.35`（安全/WebUI/DTBO 提示）→ `v1.1.25-ace6.36`（PPS 6500→10950mA、PPS tag 85W→120W，保留温度/IBAT 保护）→ **`v1.1.26-ace6.37`**（DTBO 备份 SHA256/还原 guard、配置 schema v2 迁移、2S 功率估算标注）；最新 commit `154584a`。
- 关键边界：设备充电头标称 68W，实机观察到约 11V 6.2A 档位；PPS/APDO/11V 与 DTBO 写入/还原在 Release 中仍标 SKIPPED/未完整验证；不靠伪装温度、屏蔽保护或绕硬件过流提升功率；异常发烫后修复了温度异常兜底并保持安全默认。
- 产物：各版本模块 ZIP + source ZIP + 校验；最新 `v1.1.26-ace6.37`。

## 3. 旧 AK3 功能盘点和内核新功能（12-27 ~ 12-28 并行会话）

- 旧 AK3 提取 **6,207 项配置**，与原厂 **57 项差异**；旧包实际有：FinaSU v1.8.3（33245/UAPI6，需升级 2.2.x）、SUSFS 2.4.0 Inline、风驰 HMBIRD、Droidspaces、NTSYNC、KVM、BBR（默认 CUBIC）、WireGuard、ZRAM 多压缩/写回、BFQ/Kyber、MGLRU、USB HID；ADIOS 配成模块但包内无模块（不能补回）；ReKernel/TCP Brutal 未启用。刷机脚本/构建记录/实际内核版本号不一致（32960/33074/33245）。
- 新内核 R2：官方 6.6.118 源码 + SUSFS + FinaSU + 原厂 boot 身份对齐 + AnyKernel3；早期遇到 Rec 打不开、uip6/uip7、FinaSU 2.2.1 内建驱动、WiFi/网络异常、fastbootd 疑云、缓存慢等；旧 AK3 的 USER_NS、TMPFS ACL/XATTR、netfilter log/recent 等后来并入 R2 `daily`/`daily-root`。
- **60 组功能候选**：[ace6-candidates.md](ace6-candidates.md)（游戏续航、内存存储、文件系统/NAS、网络、容器/虚拟化、USB/音频、诊断/安全等）；运行时决定：[runtime-decisions.md](runtime-decisions.md)。
- 用户确认边界：ZSWAP 不进日用、保留编译候选且默认关；不改现有 ZRAM/ZRAM writeback/hybridswap；KSM 不进日用、后续独立实验，需私有记账改造；OSNoise/Timerlat 不进日用；**Scene 调度**继续由用户管理，内核/控制台不抢频率/绑核/性能模式/温控；Perfetto 是用户态工具，不是 Kconfig；不把删设备节点当驱动关闭；状态区分“编译支持/当前启用/真正工作/等待重启/失败”。
- **ABI 拒绝教训**：
  - 第 17 轮 KSM → 编译/链接成功但 **5844/9116 CRC 变化**（`mm_struct` 增加 KSM 统计字段）；
  - 第 18 轮 ZSWAP → 仍有 **2032 项**（`mem_cgroup.zswap_max`，`MEMCG_KMEM=y`）；
  - 第 20 轮 OSNoise/Timerlat → 仍有 **31 项** trace CRC（`TRACER_MAX_TRACE` → `struct trace_array`）；
  - 第 21 轮仅 DAMON 三项候选；后续通过/发布见 R2 Release。
  - 结论：编译成功≠ABI 通过；不能伪造 CRC；需不改变公共结构的实现改造或独立实验。
- Kernel Center 起源（另一会话）：12-28 13:00 决定独立模块，13:05 v1.0.0（`b5d9784`）：本地 WebUI、只读信息、BBR/FQ、NTSYNC 节点；随后 v1.2/v1.3 健康读取器配对与按需读取、v1.4.0 8 分组/42 条说明、v1.5.0 DAMON 开关（commit `72223ae`）；此时 NTSYNC 仍只是删节点，统一开关体系当时仍是设计。
- 早期关键 commit：`b5d9784`（Kernel Center v1.0.0）、`9388adf`、`48c3ae3`、`ab34acd`、`a9cb673`、`72223ae` 等（以 git log 为准）。

## 4. Ace6 内核：R2 / uwu P0 与 R2 四 profile

- P0 配置：NFSv4/ACL、CIFS、nft XFRM/DUP/FIB/NETDEV/ARP、tc flower/actions/PIE/ETS 等；保持 ABI/GKI/vendor/充电驱动。
- 通过记录（会话内证据）：
  - R2 daily-root run `52892275291`（`1340d91`）：features 116、stock 9116/9116、3272/3272、layout/GKI 通过。
  - R2 full-root run `52898802865`（`0f70729`）：features 117、9116/9116、3272/3272、layout/GKI 通过。
  - uwu run `52892336277`：P0 23/23 + deps 23/23、forbidden 0、HMBIRD absent、ABI 4871/0/707/0。
- 关键修复（`4d42bf4`）：`fix_abi_layout.py` 原来只在 `WITH_FINASU` 分支执行，非 root `control`/`storage` 仅 8064/9116；移到所有 profile 后四 profile 全部通过：

| profile | run | features | stock | all_scanned | layout/GKI | Image SHA256 |
|---|---|---|---|---|---|---|
| control | 52909085968 | 65 | 9116/9116 | 3272/3272 | true/true | e111f35eaacb79662574009c5abe60ab3f80e316451b7d48118c6aea8d5462d8 |
| storage | 52912174944 | 75 | 9116/9116 | 3272/3272 | true/true | c9388534c22a80f6b03983b3349c957bd3b1467daf8068325ad009d53c9703b6 |
| containers | 52913858422 | 78 | 9116/9116 | 3272/3272 | true/true | 6168f7b31edf7c4dbcaf7f49fa03339323378badc041fa27365e3b1f503826f1 |
| games | 52917503508 | 66 | 9116/9116 | 3272/3272 | true/true | 5b41299b97c761831f3c69f6d6ee9ac779b643a63d771712555fc4d57e29a660 |

- 统一 Release：`ace6-v1.0.9`（Pre-release，12-30）含 Stock 6.6.118 + uwuAOSP 6.6.142 + Kernel Center/ChargeKit；Kernel Center 测试预发布 `kernel-center-v2.6.1-test`。
- 以上是构建/ABI 验证，不是真机结果；未刷入、未做真机 AVB/NFSv4/ACL/nft/tc/CIFS/DAMON 专项。

## 5. P1 NFT 实验（最终进展）

| 分支 | commit | 配置 | run | 结果 |
|---|---|---|---|---|
| p1-nft-bridge | d641cd1 | NF_TABLES_BRIDGE + NFT_BRIDGE_META | 52902558959 | failure 8137/9116，979 changed；`netns_nf.hooks_bridge` 改 `struct net` 布局 |
| p1-nft-flow | e7bcd1b | NF_FLOW_TABLE + NFT_FLOW_OFFLOAD | 52900576423 | failure 8137/9116，979；还含 `nf_tcp_net/nf_udp_net.offload_timeout` |
| p1-nft-synproxy | a1b88cb | NFT_SYNPROXY | 52900591463 | failure 9106/9116，10 changed；`struct nf_ct_ext` enum/offset 变化 |
| p1-syn-cookie | 94c9be7 | 仅 SYN_COOKIES=y | 52924808982 | success 9116/9116（隔离实验） |
| p1-flow-core | 30509c5 | NF_FLOW_TABLE，无 offload；offload_timeout 迁尾部 + `(void)tn` | 52929260882 | **success 9116/9116**，Image `8770b3a4…` |
| p1-flow-full | bbaf087 | NF_FLOW_TABLE + NFT_FLOW_OFFLOAD，带完整 guard | 52932095606 | **success 9116/9116，3272/3272，features 117，layout/GKI true**，Image `f4193c0dfe5065f70b6d8ea1154c78f6047f4d06d4929ecd07b8d5876df71785` |
| p1-syn-alias | 2106917 | NFT_SYNPROXY；NF_CT_EXT_SYNPROXY 别名到 stock ACCT 槽 | 52932566381 | **success 9116/9116，3272/3272，features 117，layout/GKI true**，Image `d49dd832e88661fb99d9b59ed2fba0be1a3d7c699ecc4a88c29d375cfe26442c` |
| p1-flow-syn | bc96a55 | flow-full + synproxy guard 合并 | 52934723392 | **success 9116/9116，3272/3272，features 117，layout/GKI true**，Image `3447fdde6c410f928c4164ddcaecff2fa23f95dc3978ed5fa70da56e13e80bf3`；两 guard 互不干扰 |
| p1-bridge-abi | d0f461f → b2f5daf | bridge：hooks_bridge 迁到隐藏 struct net 尾部；全树替换 10 处引用 | 52934848752 (d0f461f) / 52938083627 (b2f5daf) | 首轮编译失败（漏引用，非 ABI）；修复后 **success 9116/9116，3272/3272，features 7/checked 120，layout/GKI true**，Image `43dd2fae748fc19925e597a4a169a2e49aa4453cff1c5982a3c48df5c530cfd9` |
| p1-nft-all | 096e62c → de97044 | bridge + flow + synproxy 三功能合并（synproxy 旧 ACCT 槽别名） | 52942374952 (096e62c) / 52943192257 (de97044) | 首轮输入校验失败（漏更新 features.py 哈希，非方案问题）；补哈希后 **success 9116/9116，3272/3272，features 7/checked 120，layout/GKI true**，Image `ae6d93f25446c4c6acd7861a9986edbb0b45585d718a92e2fc2d2351924a7987`；旧方案因 ACCT 运行时冲突风险不再推荐 |
| p1-nft-kabi | 21db59a → ba9be87 | 三功能合并；synproxy 用 `struct nf_conn` KABI reserve 存状态+magic，不占 ACCT；`ba9be87` 合入 main 并修 CI 依赖 | 52948457307 (21db59a) / 52952968165 (ba9be87) | **21db59a success 9116/9116，3272/3272，features 7/checked 120，layout/GKI true**，Image `b2ee3010e54255d79588b43a489981cc64627b7a58d5146c828cef02ad5aa417`；`ba9be87` 正在最终确认（已同步 main、模块 v2.6.0、无旧模块打包） |

- 根因/解法：
  - flow：`NF_FLOW_TABLE` 加 `struct net.ft`（尾部隐藏）且给 `nf_tcp_net`/`nf_udp_net` 加 `offload_timeout`；把这些字段迁到隐藏 `struct netns_ft`（`offload_timeout_tcp/_udp`），改 `nf_flow_table_core.c`、`nf_conntrack_standalone.c`、`nf_conntrack_proto_tcp.c`、`nf_conntrack_proto_udp.c` 8 处引用；修 `(void)tn`；flow-full 通过。
  - synproxy：`NF_CT_EXT_SYNPROXY` 新增 enum 槽，`struct nf_ct_ext.offset[]` 变大；别名到 stock 未用的 `NF_CT_EXT_ACCT` 槽位（ACCT 默认关闭），保持 enum/struct 不变；通过。注意 ACCT 扩展开启时存在槽位冲突风险，属实验方案。
  - bridge：`netns_nf.hooks_bridge` 位于 `struct net.nf` 前部，改为 `struct net` 尾部隐藏 `kabi_hooks_bridge`（5 处引用）；待构建结果。
- 全部为实验分支：**未合 main、未发布、未刷机（flash_approved:false / DO-NOT-FLASH）**；`p1-nft-kabi`（KABI reserve 方案）已通过 9116/9116，ACCT 保持独立，作为最终候选；`p1-nft-all`（ACCT 别名）仅历史实验；最终候选已通过，可进入打包/真机 boot 验证与评审；**双 recovery 已由用户确认此前测过可用，不再作为本轮待验证项**。
- 证据：[p1-nft-abi-evaluation-20261231.md](p1-nft-abi-evaluation-20261231.md)、输出 `P1-NFT-ABI研究报告.md`、`P1-NFT-bisect-20261231.md`、`Ace6-Kernel-P1-flow-full-syn-alias-构建结果.md`。

## 5.1 P1 合并 main（全功能同包）
- 2026-12-31 晚：`p1-nft-kabi`（flow offload + bridge + synproxy KABI reserve，含 flow offload_timeout / bridge hooks_bridge 迁移 guard）整体合入 main（merge commit `40941d8`，随后清理实验注释/旧 p1 片段 `07a94d1`）。
- main 现同时包含 P0 与 P1 全部功能；`baseline/features.py` 断言 7 项/checked 120；`p1-nft-flow.config` 历史片段移除。
- main full-root run `52971852472`（`07a94d1`）正在验证 9116/120/override 0/模块 v2.6.0 打包；通过后“全功能内核”即成立。仍未刷机/发布。
- 说明：P1 分支 `p1-nft-kabi` 保留作历史；Kernel Center 仍 main v2.6.0、v2.6.1 在测试 pre-release（未合 main）；ChargeKit v1.2.0 COUI 在独立仓库。

## 5.3 v1.1.0 整套包（2026-12-31 23:01 CST）
- 统一打包 run `52986156819`（main `4270a79`, `publish=false`）**success**，产物在 `Ace6-Kernel-Release-v1.1.0/`：
  - `Ace6-Stock-6.6.118-FinaSU-v1.1.0-AnyKernel3.zip`（R2 full-root，run `52974419917`，FinaSU 2.3.0/33493，P0+P1 全功能）
  - `Ace6-uwuAOSP-6.6.142-FinaSU-v1.1.0-AnyKernel3.zip`（uwu run `52977448700`，FinaSU 2.3.0，ABI matched 4871/0 mismatched/707 vendor-provided，P0 23/23、HMBIRD absent）
  - `Ace6-Kernel-Center-v2.6.3.zip`（COUI，P1 模板/指南 69/诊断；versionCode 26003）
  - `Ace6-ChargeKit-v1.2.0-ace6.38.zip`（COUI；versionCode 41）
  - `RELEASE-NOTES.md`、`SHA256SUMS`
- 校验：SHA256SUMS 4 项全部 OK；AK3 内 module.prop 计数 0；模块 ZIP 内 module.prop 版本匹配 v2.6.3/v1.2.0-ace6.38；R2 9116/9116、features 120、uwu ABI 0 mismatch，均由发布工作流硬校验。
- 未发布到 GitHub Release（`publish=false`）、未刷机；下一步：真机 boot/网络/充电/功能验收后再决定发布（双 Rec 按用户确认跳过）。
- 仍待 P0：AERA FinaSU 2.3 资产/KriZygisk；GKI vendor .ko 真实验签（脚本/自测已有）；`DEFAULT_BBR3` choice 警告 1 条；真机验收。

## 6. Kernel Center v2.6.0 → v2.6.3

- 原 v2.6.0 未改；工作副本 `/root/ktm-klab-work/kc-2.6.1`；输出目录 `KernelCenter-v2.6.1/`；pre-release `kernel-center-v2.6.1-test`（模块 `e2577db3…`、源码 `a213b760…`）。
- 实现：BBR/CAKE 共享 `default_qdisc`（保存原始 CC/qdisc、统一期望、回读、回滚、按原值恢复、不猜 cubic/pfifo_fast）；weaknet 逐参数事务/partial/幂等/回滚；NAT/FWD 原子替换+旧表恢复；IP 转发 owner 共享；service 只恢复启用项并写失败日志；uninstall `restore-all`；配置/状态原子写与 `state.tx` 中断恢复；统一结果协议（BBR/CAKE/weaknet/NAT/FWD/DAMON/NTSYNC/binfmt，旧行兼容）；五页 UI（总览/性能/网络/监控/内核能力）、每项独立进度/“恢复此项”、诊断摘要、原始值/验证/IP 转发、恢复按钮。
- 测试：`validate.py` 22 文件通过；`test-console.js` 通过（含 10 个控件恢复点击）；`test-control.sh` **94 passed**（真实 SIGKILL、恢复失败组合矩阵、全只读 weaknet 矩阵、幂等、veth NAT mock 等）；真机写冒烟（临时独立 conf/state）：BBR/CAKE 切换并恢复、weaknet、NAT/FWD 自有表、tmpfs 挂载；最终 `bbr3/cake/ip_forward=1/tcp_mtu_probing=1`，模块仍 v2.5.0。
- 限制：SELinux `Disabled`（无 enforce 节点）；NFS/CIFS 无服务端；UI 是导航+逐项状态/进度/恢复，不是每项彻底重写；`EFFECTIVE=unknown`；升级自 v2.6.0 首次记录的是升级后当前值。
- 细节/证据：旧实现记录已并入本文；另见输出 `KernelCenter-v2.6.1-执行报告.md` 与测试脚本。

## 7. 真机与安全边界

- 只读：内核/模块/网络/队列/SELinux/NFS 能力/内核参数检查；AERA/ChargeKit 真机结果见各自 Release/测试记录。
- Kernel Center 真机写冒烟使用临时独立 conf/state，未修改模块原配置；测试后恢复原值；未刷内核。
- SELinux `getenforce=Disabled`、`/sys/fs/selinux/enforce` 不存在；策略回归未做。NFS/CIFS 无 nfsd/exportfs/smbd，真机挂载未做。
- 未刷入任何新内核/新模块；ChargeKit 刷机/最新安装版本本会话末未重刷；不伪造温度/不绕充电安全；不把删设备节点当驱动关闭。

## 8. 交付物、提交与入口

- 仓库：`Ace6-AERA`、`Ace6-ChargeKit`、`Ace6-Kernel-Lab`。
- 发布：AERA v1.0.0（`v1.0.0`）；ChargeKit v1.1.26-ace6.37（`v1.1.26-ace6.37`）；Kernel Lab `ace6-v1.0.9`（Pre-release）、`kernel-center-v2.6.1-test`（Pre-release）。
- 仓库文档：本总蒸馏、`01-build.md`~`08-network-tuning.md`、`ace6-candidates.md`、`runtime-decisions.md`、`R2-FEATURES.md`、`r2-nonroot-control-20261231.md`、`p1-nft-abi-evaluation-20261231.md`、`p0-uwu-alignment-20261231.md`。
- 输出目录：`/storage/emulated/0/dsh工作站/03-输出/Ace6内核充电协议研究-20261228/`（KernelCenter-v2.6.0/2.6.1、R2/P1 报告、AERA/ChargeKit 报告与包）；`Ace6内核构建-20261227/`、`Ace6内核核查-20261227/`。
- 本总蒸馏替代此前拆分文件：`2026-12-27_31-full-session-distillation.md`、`2026-12-27_28-kernel-feature-inventory-session.md`、`2026-12-31-session-distillation.md`、`kernel-center-v2.6.1-implementation-notes.md`（已合并删除，旧副本仍在输出目录/历史提交中）。
- 复现：`gh workflow run r1.yml --repo yjysy2004/Ace6-Kernel-Lab --ref <branch> -f mode=build -f profile=<...>`；`gh run view <id> --json status,conclusion,jobs`；下载 `ace6-r2-<profile>-diagnostics-1` 查看 features/image-abi/task-layout/gki-policy。

## 8.0 后续增量（2026-12-31 晚）
- Kernel Center **v2.6.3**：P1 只读模板/诊断/指南 69 项；test-control 101 passed；已合 main（`1ba4908`）。
- ABI guard 回归：新增 `baseline/test_abi_guards.py`（6 项静态回归）并进 CI；`baseline/verify_module_signatures.py` 实现 PKCS#7 模块签名校验与 `--self-test`，CI 跑自测；真实 vendor .ko 校验需提供模块目录（尚未做）。
- ChargeKit **v1.2.0-ace6.38** COUI 新 UI 已推 ChargeKit `55f1e96`，未发 Release。
- 待做：uwu FinaSU 2.3 构建（`52977448700` 进行中）→ 统一打包；AERA FinaSU 2.3 资产/KriZygisk；Perfetto 限时采集；USB/IP/NBD 用户态工具；KSM 按用户要求暂缓。

## 8.1 审计修复进展（2026-12-31 晚）

- **SYNPROXY ACCT 槽冲突（P0）**：新增 `p1-nft-kabi`（`21db59a`）——移除 `NF_CT_EXT_SYNPROXY` enum/ext 长度项，把 `struct nf_conn_synproxy`（12B）+ 4B magic 存入 `struct nf_conn` 尾部两个 `ANDROID_KABI_RESERVE`（16B），不占 ACCT、不改 `nf_ct_ext`/`nf_conn` 布局；`nfct_synproxy` 用 magic 判断是否存在，避免未初始化连接误判。run `52948457307` 构建中。旧 ACCT 别名方案（`p1-nft-all`）保留为历史实验，不再推荐。**注意：按 `android_kabi.h`，`ANDROID_KABI_RESERVE` 是给 LTS 回移预留的 padding（非 vendor 接口；partner 回移需 `ANDROID_KABI_BACKPORT_OK` 标记，`nf_conn` 这两个未标）；`ANDROID_OEM_DATA(1)` 未使用。主要风险是未来 LTS 回移/升级若也要用这两个字段会冲突，vendor 不应使用；仍需真机/并发验证。**
- **实验分支与 main 分叉（P1）**：`p1-nft-kabi` 已 `git merge main`（`ba9be87`），当前相对 main 的 behind=0，模块随 main 为 v2.6.0；`r1.yml` 去掉 `build` 对 `module` 的 `needs` 依赖（否则非 main 跳过 module 会连带跳过 build）；`r1.yml` 新增 `build_module`（默认 false）；非 main 分支不再自动打包 Kernel Center 模块（main 始终打包），避免实验构建产出旧 v2.5.0 模块；`r1` 文案由不存在的 `r2-package.yml` 改为 `ace6-release.yml`。P1 分支与 main 的合并/重基（17/10 分叉）待 KABI 验证后做，不直接整分支合 main。
- **Release 工作流（P1）**：`ace6-release.yml` 默认 R2 run 从旧 `52707919896` 改为 `52898802865`（full-root），新增 `r2_profile`（默认 full-root），artifact 名按 profile 生成；uwu 默认 run 改为 `52892336277`（artifact `ace6-uwu-finasu-1` 已验证存在）；Kernel Center 版本从 `module.prop` 动态读取，移除硬编码 v2.5.0；发布说明提醒 GKI 签名未做密码学验证。
- **GKI 签名标记（P1/P2）**：`gki_policy.py` 保留 `module_signatures_verified=False`，新增 `signature_verification='not_performed'`、`policy_scope=...`，明确 policy_match 只覆盖证书 blob/表/rfkill/vendor/config，不等于模块签名已验；真正密码学验证仍待补。
- **配置覆盖警告（P2）**：`dedupe_config.py` 去重（含带尾注释的 not-set 行）后，`override: reassigning` 从 42 条降至 **0 条**；仅剩 1 条 `DEFAULT_BBR3 changes choice state`（choice 联动，非重复赋值）。最终候选 `a15fcfd` run `52957200608` success。`baseline/test_gki_policy.py` 2 tests 通过；workflow YAML 解析通过。`gki_policy.py` 改签名状态后 main/P1 的 `inputs.sha256` 曾漏同步（导致最终 run 输入校验失败），已补；随后发现清单重复 `gki_policy.py`、漏 `test_gki_policy.py`，也已修正；`p1-nft-kabi` `9774de5` run `52953768335` **success 9116/9116**（Image `81dce57858a4c84595a152b50e76202fcbbc7e844cf9523764993acee40faac2`），module job 正确 skipped；新增 `dedupe_config.py` 在 olddefconfig 前按“同名最后值”去重 `.config`，`d5d0cb8` run `52955382946` **success 9116/9116**（Image `527bd3e7dee8954471c31bbffa49b9679651269acc62cdd28a023d5ec817aeb8`），`override: reassigning` 42→5；随后将带尾注释的 `# CONFIG_X is not set # ABI...` 也纳入去重/归一化（`baseline/dedupe_config.py`），`a15fcfd` run `52957200608` **success 9116/9116**（Image `3a2111c052425eae75e0c31fbaf3c893f49f0403cf762531f19c420e47eda393`），`override: reassigning` **0 条**；`DEFAULT_BBR3 changes choice state` 仍 1 条（choice 联动，非重复赋值）。
- 以上改动提交 `d58fa9f`（main），P1 KABI 结果出来后再做分支合并/重基与最终评审。

## 9. 未完成/未验证（不标通过）

1. P1 三功能合并 `p1-nft-all`（`de97044`）已通过 9116/9116；但审计指出 synproxy 的 ACCT 槽别名与 conntrack accounting 运行时冲突，**不再作为正式候选**；`p1-nft-kabi`（`21db59a`）改用 KABI reserve 方案，待构建/评审；尚未合 main/发布/刷机。
2. 真机：新内核刷入/启动/AVB、NFSv4/ACL、nft/tc/CIFS/DAMON、SELinux 策略、NFS/CIFS 服务器挂载；ChargeKit DTBO/PPS/APDO/11V 完整回归。**双 recovery 用户已确认此前测过可用，不再作为本轮待验证项。**
3. AERA：4G/5G 跳变、运营商显示两项已知问题；UI 主程序仍预编译。
4. Kernel Center UI 逐项彻底重写、`EFFECTIVE` 业务实测；SELinux/NFS-CIFS 环境项。
5. KSM 私有记账、ZSWAP memcg、trace_array、NTSYNC 真关闭、其余 60 组候选未实现项。
6. 所有 P1 分支未合 main、未发布；R2/uwu 新镜像未刷机。

## 5.4 v1.1.2（uwu 配置警告清理，2026-12-31 23:36 CST）

- uwu 接入 `dedupe_config.py` 并把 `uwu/bbrv3.config` 的 `DEFAULT_CUBIC/BBR/RENO` 显式关闭；run `52989756493`（main `e88f770`）**success**，configure `warning: override` **58→0**（含 `DEFAULT_BBR3 changes choice state`），配置仍 `DEFAULT_BBR3=y`/`DEFAULT_TCP_CONG="bbr3"`。
- uwu ABI：matched 4871 / mismatched 0 / missing_unexplained 0；P0 23/23、forbidden 0、HMBIRD absent；Image `1f8d718ee14c7b669f08d029d87131e4eb81c3a46df6687587356dca906fc33e`；build/modules warning 16/8 仍是 Makefile recipe 类，未动。
- 统一打包 run `52991471218` success：`Ace6-Kernel-Release-v1.1.2/`，R2 run `52987624914`（Image `c49d29da…`，choice 警告已清）、uwu run `52989756493`；模块 Kernel Center v2.6.3 / ChargeKit v1.2.0-ace6.38；SHA256SUMS 4 项全 OK、AK3 无 module.prop。
- 仍未发布、未刷机；剩余 P0：真机 boot/网络/充电回归、AERA FinaSU 2.3 资产、真实 vendor .ko 验签；双 Rec 按用户确认跳过；KSM 暂缓。
