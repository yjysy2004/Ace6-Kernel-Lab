# 2026-12-27 ~ 12-28 另一会话蒸馏：旧 AK3 功能盘点、R2 内核起步与 Kernel Center 起源

> 会话：`session-92fba729-d3fd-4c71-9ffc-36137041bfba`（12-27 19:41 → 12-28 21:23 CST）；解压转录约 30 MiB，111 turn、806 条 assistant 消息、1,489 次工具调用、132 条真实用户消息。
> 这是与 Rec/后续主线**并行的另一条会话**：本会话负责“这个内核拥有的所有功能”盘点、旧 AK3 对比、R2 新内核起步、60 组功能候选、ABI 拒绝教训与 Kernel Center v1.x 起源；AERA Recovery 属于当前会话，ChargeKit/后续 R2 P0/P1/Kernel Center v2.6.1 也属于当前会话。两者不要混写。
> 同期当前会话蒸馏：`2026-12-27_31-full-session-distillation.md`。Recovery 见该文 §2；ChargeKit 见 §3；P0/P1 见 §4~§6。

## 1. 起点：盘点旧 AK3 / 原厂内核功能（12-27 19:41 起）

用户给出旧 Ace6 AK3、一加官方内核源码、susfs4ksu、AnyKernel3、FinaSU 等仓库，要求“看看这个内核拥有的所有功能”，并准备基于旧 AK3/官方源码构建新内核；同时要求兼容原厂/第三方 Rec、当前槽位、后续方便更新上游。

从旧 AK3 二进制提取完整配置（6,207 项），与手机当前原厂内核对比，**57 项配置差异**；旧 AK3 实际内建/集成的情况：

| 功能 | 旧 AK3 情况 | 新内核建议 |
|---|---|---|
| FinaSU | v1.8.3（33245），UAPI 6 | 升级 v2.2.0（后续跟进 v2.2.1/v2.2.3） |
| SUSFS | v2.4.0，Inline Hook | 单独验证兼容性；后要求全部子功能 |
| 风驰调度 HMBIRD | 有 | 保留原厂实现 |
| Droidspaces | 容器相关支持 | 保留并补原生配置 |
| NTSYNC | 内置，面向 Wine/Proton | 保留 |
| KVM | 已支持 | 保留 |
| BBR | 已支持，默认 CUBIC | 保留；配置支持≠默认使用 |
| WireGuard | 已支持 | 保留 |
| ZRAM | 多压缩算法、写回 | 保留厂商策略 |
| ADIOS | 配成模块，但包内没有模块 | 不启用 |
| BFQ / Kyber | 已支持 | 保留 |
| MGLRU | 已开启 | 保留 |
| USB HID | 已支持 | 保留 |
| ReKernel | 未开启 | 按需考虑 |
| TCP Brutal | 未开启 | 暂不考虑 |

- 发现旧包“反复重构建但说明文件未同步”：刷机脚本写 32960、构建记录 33074、实际内核 33245（二进制版本标识交叉确认）。UAPI 7 的 FinaSU 是当时最新方向。
- 关键结论：旧包功能可作参照，但 FinaSU/SUSFS/UAPI 已落后；新内核以原厂为适配基准、复刻旧包能力并升级组件；只考虑当前活动槽位。
- 旧 AK3 的核心能力（USER_NS、TMPFS ACL/XATTR、netfilter log/recent 等）后续并入 R2 `daily`/`daily-root`；ADIOS 因无源码/无模块不能补回。

## 2. R2 新内核起步与踩坑（12-27 ~ 12-28）

- 新仓库 `Ace6-Kernel-Lab`；构建链：一加官方 6.6.118 源码 + SUSFS + FinaSU + 原厂 boot 身份对齐 + AnyKernel3；CI `r1.yml`；早期 R1/R2 构建。
- 过程中问题：
  - 旧 Rec / 第三方 Rec 打不开、uip6→uip7 适配；用户还原原厂 boot 后第三方与原厂 Rec 均可进；fastbootd 分区丢失一度疑似，后判断是 Rec 进不去导致。
  - FinaSU 2.2.1 官方内建驱动一度因安全/兼容性被阻断；用户要求接入、SUSFS 全功能；后续采用官方内建 + SUSFS Inline。
  - **Wi-Fi/网络问题**：R2 初版刷入后 WiFi/流量异常，用户还原原厂；后续对比旧 AK3 网络配置、补 netfilter log/recent 等；网络主路径（Wi-Fi/rmnet）没有减少配置，3272 驱动依赖匹配。
  - 构建时间/缓存：连续改配置导致 ccache 命中低（第 17 轮 425/3477）；后续把模块打包与内核构建尽量解耦、同轮配对。
- 结果线：R2 daily-root 逐步迭代（v1.0.0 → v1.0.1 → v1.0.2；Beta3 等，见 Kernel Lab Release）；旧 AK3 对照功能并入默认档；`daily`/`daily-root`、`daily-nas`/`full-root` 等 profile 成形。
- 该会话末（12-28 21:23）仍在跑 R2 第 21 轮 DAMON-only 候选构建；R2 后续收尾/统一发布由当前会话继续（见全会话蒸馏）。

## 3. 60 组功能候选与运行时边界

- 12-28 15:05 输出 **60 组功能候选**，仓库文档：[ace6-candidates.md](ace6-candidates.md)（游戏与续航、内存与存储调度、文件系统与 NAS、网络与连接、容器/虚拟化/兼容层、USB/音频/外设、诊断与安全、上游资料）。
- 用户/助手确认的边界（[runtime-decisions.md](runtime-decisions.md)）：
  - ZSWAP 不进日用，默认关闭；保留编译候选，不改现有 ZRAM/ZRAM writeback/hybridswap，不新增自动落盘交换；
  - KSM 不进日用，后续只能独立实验；若进日用需做“不改公共结构布局”的私有记账改造；
  - OSNoise/Timerlat 不进日用，保留独立实验；
  - **Scene 调度**继续由用户管理，内核/控制台默认不抢频率、绑核、性能模式、温控；冲突要显示或由用户选择；
  - Perfetto 是用户态工具（`/system/bin/perfetto`、`atrace`、`/sys/kernel/tracing` 存在），不是 Kconfig；控制台只做限时用户态调用；
  - 不把删设备节点当作驱动能力已关闭；状态要区分编译支持/当前启用/真正工作/等待重启/失败。

## 4. 功能加入与 ABI 拒绝教训（重要）

用户要求 1234 先做、把 DAMON/KSM/ZSWAP/诊断器/统一开关都纳入；实际落地前经历多轮 ABI 拒绝：

| 轮次 | 配置 | 结果 | 根因 |
|---|---|---|---|
| 第 17 轮 | 加入 KSM | 编译/链接成功，**5844/9116 导出 CRC 变化** | KSM 给 `mm_struct` 增加 `ksm_merging_pages`/`ksm_rmap_items`/`ksm_zero_pages` 等字段，移动公共结构布局 |
| 第 18 轮 | 移除 KSM，保留 ZSWAP 等 | 仍有 **2032 项 CRC 变化** | `CONFIG_MEMCG_KMEM=y` 下 ZSWAP 给 `mem_cgroup` 增加 `zswap_max` |
| 第 20 轮 | 移除 KSM/ZSWAP，保留 OSNoise/Timerlat | 仍有 **31 项 trace 符号 CRC 变化** | OSNoise/Timerlat 选中 `CONFIG_TRACER_MAX_TRACE`，给 `struct trace_array` 增加字段 |
| 第 21 轮 | 只保留 DAMON 三项 | 候选中（会话末编译中；后续通过/发布见当前会话） | DAMON 不改变公共结构 |

- 教训：**编译成功≠ABI 通过**；不能伪造 CRC 或忽略检查，否则原厂 Wi-Fi/显示模块会按错位结构加载。
- KSM 正确路线：把统计移到 KSM 私有结构、改 `mm/ksm.c` + `include/linux/ksm.h`，保持 `mm_struct` 布局，再跑 9116/布局/真机；风险包括热路径性能、fork/exit/exec 生命周期、同步、记账正确性。
- ZSWAP 正确路线：处理 `mem_cgroup.zswap_max` 的布局影响；当前只作为独立实验。
- OSNoise/Timerlat：避免 `TRACER_MAX_TRACE` 改变 `trace_array`；默认关闭/限时运行，不长期后台。
- 这些教训直接延续到 12-31 的 P1：bridge `hooks_bridge`、flow `offload_timeout`、synproxy `nf_ct_ext` 都是同类的“公共结构布局”问题。

## 5. Kernel Center 的起源（v1.0 → v1.5）

- 12-28 13:00 用户提出把控制台做成独立 KernelSU 模块（不塞 AK3）；12-28 13:05 创建 `module/ace6_kernel_center`，**v1.0.0**（commit `b5d9784`）：
  - WebUI 本地 HTML/JS，无 CDN；只读查看真实内核版本、TCP/qdisc、Wi-Fi、Droidspaces、NTSYNC、ZRAM、MGLRU、功能清单；
  - 两个安全开关：BBR+FQ（当时关闭写 cubic/pfifo_fast）、NTSYNC `/dev/ntsync` 节点；
  - 其余编译期功能只读展示；SUSFS 由 FinaSU 管理；模块不进入 AK3、不改分区、不加载内核模块。
- 12-28 后续：
  - v1.2/v1.3：健康接口读取器配对、控制台按需读取、收起/展开不读内核、状态徽标等；
  - v1.4.0：8 个可折叠功能分组、42 条用途说明（默认折叠，展开不读内核）；
  - v1.5.0：新增 DAMON 主动回收/冷热排序运行时开关（写 sysfs、回读、保存、开机恢复）；此时 NTSYNC 仍是“删节点”的假关闭，`Scene` 调度不被覆盖；
  - 后续 v2.x 演进为 BBR/CAKE 共享队列、weaknet、NAT/FWD、五页 UI、统一协议与恢复（见当前会话蒸馏）。
- 统一功能控制体系（当时设计，尚未实现）：即时生效/重启生效/限时运行/只读；区分“编译支持/当前启用/真正工作”；NTSYNC/文件系统/容器等需要真正内核侧禁用与恢复，不能只删节点。
- 该会话明确：控制台功能清单/开关设计是 Kernel Center 的前身；`R2-FEATURES.md`、`ace6-candidates.md`、`runtime-decisions.md` 是当时的设计档案。

## 6. 产物与引用

- 本会话写入的关键产物：
  - `/storage/emulated/0/dsh工作站/03-输出/Ace6内核核查-20261227/`：镜像核查脚本与路线；
  - `/storage/emulated/0/dsh工作站/03-输出/Ace6内核构建-20261227/`：baseline 构建/ABI 校验/工作流、交接单；
  - 仓库 `Ace6-Kernel-Lab`：`R2-FEATURES.md`、`docs/ace6-kernel-lab/ace6-candidates.md`、`runtime-decisions.md`、`08-network-tuning.md`、`module/ace6_kernel_center`（v1.0.0 起）；
  - 早期 commit：`b5d9784`（Kernel Center v1.0.0）、`9388adf`（ZSWAP 决定）、`48c3ae3`（移 KSM）、`ab34acd`（移 ZSWAP）、`a9cb673`（移 OSNoise/Timerlat）、`72223ae`（Kernel Center v1.5.0）、`f516124`/`b2316d2` 等（以 git log 为准）。
- 与当前会话的边界：
  - **Recovery（AERA）** 是当前会话的 U 盘线，产出 `Ace6-AERA` v1.0.0；
  - **旧 AK3 功能盘点/R2 起步/Kernel Center 起源** 是本会话（`92fba729`）；
  - **ChargeKit、后续 R2 P0/P1、Kernel Center v2.6.x、统一发布** 在当前会话（`3a58bb5e`）收尾。
- 未完成：KSM 私有记账改造、ZSWAP memcg 布局、trace_array 布局、NTSYNC 真关闭、其他 60 组候选中的未实现项；全部未进日用或未验证。

## 7. 给后续接手者

1. 不要把 AERA Rec 的会话与本内核功能会话混在一起；Rec 的最终问题是流量卡 4G/5G 与运营商名（见 AERA release），不是内核 ABI。
2. 新增内核功能先过 9116/9116 + 布局/GKI；编译成功不算通过。
3. 任何改 `struct net`/`mm_struct`/`mem_cgroup`/`trace_array`/`nf_ct_ext` 的功能都必须做布局/guard 或独立实验；不能靠伪造 CRC。
4. Kernel Center 的功能说明/开关设计沿用 `runtime-decisions.md`：Scene 调度不被覆盖；不把删节点当关闭；状态区分支持/启用/工作/生效。
