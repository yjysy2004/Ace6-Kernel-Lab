# uwuAOSP / ReSukiSU 内核对比与后续适配

记录日期：2026-12-29。状态：**文档与后续计划，尚未适配 uwuAOSP**。

R2 daily-root、内核源码和 Release 不因本文档改变。

> **更新（2027-01-01）**：uwu 线已切换作者新提交 `cb5ec4f`（6.6.142 源码 + KTM 移植 HMBIRD，`CONFIG_HMBIRD_SCHED=y` + 内置 FinaSU v2.3.0 + 我们的 R2 功能补丁），构建 run `53091508759` 通过：P0 23/23、ABI 4871/0/707、System.map 158 个 HMBIRD 符号；旧占位兼容导出不再生成。HMBIRD 默认不接管，真机未验收。下文中的“未见 HMBIRD / ReSukiSU 快照 / FinaSU 2.2.3”等均保留为 2026-12-29 当时状态，不再代表当前构建。
>
> **2027-01-01 OTA 复核**：对 `uwuaosp-ktm-1798767580`（17.0.203）全量校验通过（Actions run `53123057516`）：45 分区、991 模块、5578 imports；ours vs OTA：4871 匹配 / 0 不匹配 / 707 vendor-provided / 0 未知缺失；官方 boot 与我们的导出 CRC 0 差异、HMBIRD 符号 98/98、DTBO 12/12 `HMBIRD_OGKI`、config 预期外差异 0。ABI 数据已更新到新 OTA（内容与旧 12-27 基线一致）。报告见 `uwu/OTA-VERIFY-20270101.md`。真机 HMBIRD 行为仍未验证；排查顺序与工具链（官方 Android clang 22.0.2 vs 我们的 Ubuntu 22.1.8）对照建议见 `uwu/ABI-REPORT.md` 末节。

参考仓库：
[s81830531-design/resukisu_gki_kernel_oneplus_ktm_uwu](https://github.com/s81830531-design/resukisu_gki_kernel_oneplus_ktm_uwu)
（2026-10-17 快照，main `88c86f8`；设备：OnePlus Ace 6 / KTM）。

## 结论

- 这是**另一条产品线**：uwuAOSP + 6.6.142 + ReSukiSU；我们的 R2 是原厂方向 + 6.6.118 + FinaSU/SUSFS。
- 当前不能直接合并，也不能把它当作可刷包：它没有 Release、没有 CI、没有独立重建记录，README 也说明构建流程待核实。
- R2 继续作为原厂日常主线；uwuAOSP 后面单独开构建目标，不把两套 Root/SUSFS 或两套设备树混在一起。
- **Root 固定保留 FinaSU 2.2.2 + SUSFS 2.4.0 Inline，不切换 ReSukiSU。** uwuAOSP 当前的 ReSukiSU 是后续适配的待替换项，不是目标方案。
- **功能同步原则**：本文档的“R2 功能基线”是后续 uwuAOSP 适配的对照表；R2 现在有的功能不能因为适配而丢，uwuAOSP 目前没有的功能在后续分支逐项补齐并验证。

## 基线与 Root

| 项目 | R2 daily-root（当前） | uwuAOSP / ReSukiSU |
|---|---|---|
| 内核版本 | Linux 6.6.118 | **Linux 6.6.142** |
| 目标系统 | 一加原厂方向（ColorOS/OxygenOS） | **uwuAOSP** |
| 源码基线 | OnePlusOSS common + ACK + 风驰补丁 | nullcode1337 内核/设备树快照 |
| Root | **FinaSU 2.2.3**（33475/UAPI 7） | **ReSukiSU v4.2.0-rc3**（`239e1e8`）；后续替换为 FinaSU |
| KSU hook | FinaSU / SUSFS Inline 方案 | `KSU_TRACEPOINT_HOOK=y`；后续改为 FinaSU/SUSFS |
| KSU 多管理器 | 按 FinaSU 方案 | `KSU_MULTI_MANAGER_SUPPORT=y` |
| SUSFS | **2.4.0 Inline 全功能启用** | `CONFIG_KSU_SUSFS` 未设置 |
| 模块签名信任 | 原厂 `plq110-stock.pem` | 自定义 `certs/ktm-baseline-public.pem` |
| 工具链 | Ubuntu clang 18.1.3 | 配置记录 clang 22.0.2 |
| 构建验证 | CI、9116 原厂导出、3272 驱动依赖、布局/配置/GKI 门禁 | 无 CI、无 Release、未独立重建 |
| 可刷产物 | Release/AnyKernel3 流程 | 当前只有源码快照 |

## 功能对比

“R2”列指当前 `daily-root`；uwuAOSP 列只依据其 `configs/ktm-resukisu.config`，不把源码里看不到的功能算作已启用。

| 功能/配置 | R2 daily-root | uwuAOSP 当前配置 |
|---|---|---|
| 风驰 HMBIRD | `CONFIG_HMBIRD_SCHED=y` | 配置中未见 HMBIRD |
| Droidspaces 基础容器 | USER_NS、PID_NS、IPC_NS、NET_NS、UTS_NS、SysV IPC、POSIX MQ、devtmpfs、cgroups、overlay、veth/bridge、binfmt、loop 等 | `USER_NS`、`PID_NS`、`SYSVIPC`、`POSIX_MQUEUE`、`TMPFS_POSIX_ACL`、`TMPFS_XATTR` 关闭；仅见 `NET_NS`、`CGROUPS`、`OVERLAY_FS`、`BINFMT_MISC` 等 |
| NTSYNC | 已编入 | 未见 |
| NTFS3 | 已编入，含 LZX/XPRESS | `NTFS3_FS` 关闭 |
| SquashFS | 已编入，含 zlib/XZ/LZ4/LZO/Zstd/xattr | `SQUASHFS` 关闭 |
| Netfilter recent / LOG | 已编入 | 关闭 |
| USER_NS + tmpfs ACL/xattr | 已编入 | 关闭 |
| BBR / FQ / FQ-CoDel | 已编入 | 已编入 |
| WireGuard | 已编入 | 已编入 |
| KVM | 已编入 | 已编入 |
| BinderFS | 已编入 | 已编入 |
| DAMON / LRU_GEN | 已编入，DAMON 主动回收/排序为可选运行开关 | 配置可见 DAMON、LRU_GEN |
| ZRAM 多压缩/写回、MGLRU | 保留厂商策略/功能 | 配置可见 ZRAM、LRU_GEN；策略不同 |
| OPLUS 充电栈 | 原厂 OPLUS 充电 + FinaSU/SUSFS | `OPLUS_CHG_V2=m`、ADSP、UFCS、SC8547A 等可见；DTB/内核基线不同 |
| 内核功能中心 | Ace6 Kernel Center 独立 FinaSU 模块 | 需重新验证模块体系/WebUI 兼容性 |
| 充电模块 | Ace6 ChargeKit（dtbo + unthrottle） | 依赖 `/proc/oplus-votable` 和 PLQ110 DTB，需真机验证 |

> 结论：**R2 的功能集是超集**。uwuAOSP 当前主要优势是 6.6.142 较新、ReSukiSU 栈和 uwuAOSP 适配；它的容器、文件系统、SUSFS 和风驰功能明显更少。

## R2 功能基线（后续同步清单）

以下功能在 R2 `daily-root` 中已存在，后续 uwuAOSP 适配时逐项确认，不得在迁移中悄悄丢失：

- **Root/隐藏**：FinaSU 2.2.2、SUSFS 2.4.0 Inline 全子功能、原厂模块证书/权限表/保护表。
- **调度**：风驰 HMBIRD（含心跳/空闲补丁）、HMBIRD 调度类。
- **容器**：Droidspaces 基础能力——USER_NS、PID_NS、IPC_NS、NET_NS、UTS_NS、SysV IPC、POSIX 消息队列、devtmpfs、cgroups、tmpfs、overlay、veth/bridge、NF_NAT、binfmt_misc、loop。
- **兼容层**：NTSYNC、`COMPAT`、BinderFS。
- **文件系统**：NTFS3（LZX/XPRESS）、SquashFS（zlib/XZ/LZ4/LZO/Zstd/xattr）、F2FS 压缩、EROFS、exFAT。
- **存储/内存**：DAMON（含 PADDR/Reclaim/LRU_SORT 可选）、MGLRU、ZRAM 多压缩/写回、F2FS。
- **网络**：BBR、FQ、FQ-CoDel、WireGuard、netfilter recent/LOG、NF_NAT。
- **虚拟化**：KVM、BinderFS、binfmt_misc。
- **OPLUS 侧**：原厂充电模块/证书/权限表、充电数据接口与 `/proc/oplus-votable` 支持。
- **发布与验证**：CI 编译、9116 原厂导出/CRC、3272 驱动依赖、任务布局、嵌入式配置、GKI 策略、AK3 打包与 SHA256。

## 添加/删除功能时的同步规则

- **内核侧**：增删配置、补丁或驱动时，必须同步更新 `baseline/features.py`、对应 profile 片段、CI 门禁和 `R2-FEATURES.md`/本文档。
- **模块侧**：Kernel Center 必须同步更新“编译支持 / 当前启用 / 实际使用”三类状态；只有内核提供明确运行时接口的功能才给开关，并有读回、失败提示、恢复路径。
- **充电侧**：若涉及 OPLUS 充电节点、voter 或 DTBO，`Ace6 ChargeKit` 仓库也要同步检查，不在内核仓库里塞假开关。
- **验证**：大量构建、ABI/布局检查、回归和打包仍交给 GitHub Actions；本地只做代码/文档修改，不以本地结果替代仓库门禁。

## 内核级关闭能力边界

“编入内核”不等于“模块里能一键关闭”。目前分三类：

| 类型 | 例子 | 能否在模块里关 |
|---|---|---|
| 有明确运行时接口 | BBR/FQ（sysctl）、NTSYNC（设备节点/接口）、DAMON reclaim/lru_sort（模块参数） | 可以，且要读回/恢复；Kernel Center 只开放这些真实开关 |
| 使用即生效、无全局开关 | NTFS3、SquashFS、WireGuard、BinderFS、KVM、netfilter 规则 | 不用/不挂载/不建规则就不生效，但驱动仍在；不能假装已关闭 |
| 纯编译期能力 | FinaSU/SUSFS、HMBIRD、USER_NS/PID_NS/IPC_NS/SYSVIPC/POSIX_MQUEUE、KVM 支持等 | 不能运行时关；要真正禁用需另建 lean/control profile 重编内核 |

因此：

- “内核级别关闭”如果指**运行时不使用**，可以；如果指**从内核里移除**，多数功能只能改配置重新编；
- 模块必须如实显示编译支持、运行状态和实际使用状态，不能提供假开关；
- R2 的 `daily-root` 保留完整功能；需要更精简时可新增独立 profile，不把日常档悄悄删功能。

## 后续适配路线（尚未执行）

### 阶段 0：先拿到可复现的 uwuAOSP 构建

- 确认 nullcode1337 的原始仓库、提交和构建命令；
- 补齐 6.6.142 的工具链（配置记录为 clang 22.0.2）和 uwuAOSP 的 AnyKernel3/安装方式；
- 在独立分支/仓库跑通未经修改的基线构建，保留 Image/配置/哈希；
- 不把 R2 的 9116/3272 门禁直接套到 uwuAOSP，先建立它自己的原厂/目标系统基线。

### 阶段 1：Root 固定为 FinaSU

- **保留 FinaSU 2.2.2 + SUSFS 2.4.0 Inline**；不切换、不并行保留 ReSukiSU；
- 在 uwuAOSP 内核中移除/关闭 ReSukiSU 的 KSU/tracepoint 配置，移植 FinaSU 驱动、SUSFS 合同、原厂证书/权限表与预初始化 runner；
- 验收项：管理器识别 Built-In、Root 授权、SUSFS 子功能、模块挂载、证书摘要与接口合同；
- 不把两套 Root 同时装入同一个内核。

### 阶段 2：按 R2 功能基线逐项移植

- 先低风险：USER_NS/PID_NS/IPC_NS/SYSVIPC/POSIX_MQUEUE/tmpfs ACL/xattr、NTSYNC、NTFS3、SquashFS、netfilter recent/LOG；
- 再评估风驰 HMBIRD 到 6.6.142 的移植；它当前配置里没有 HMBIRD，移植前先做 ABI/布局/任务结构检查；
- 保留 BBR/FQ、DAMON、KVM、BinderFS、ZRAM/MGLRU 等已有能力，逐项确认没有被关掉。

### 阶段 3：模块与充电兼容

- Kernel Center 在 uwuAOSP + FinaSU 下的模块加载、WebUI、Root 执行路径要重新测；
- Ace6 ChargeKit 的 dtbo 规则、unthrottle、`/proc/oplus-votable`、OPLUS 充电栈与 uwuAOSP DTB 是否兼容要真机验证；
- 不把原厂 R2 的 DTB/证书/门禁直接当成 uwuAOSP 的验证结果。

### 阶段 4：独立发布

- 为 uwuAOSP 单独产出内核包、模块包和 SHA256；
- 选独立 Release/标签，不改动 R2 daily-root 的 `r2-daily-root-v1.0.x`；
- 实机验证前只保留 draft/分析包。

## 当前不做的事

- 不把 uwuAOSP 快照直接并入 R2 内核构建（统一仓库只是文件/工作流合并，两个内核配置与 ABI 门禁独立）；
- 不把 6.6.142 与 6.6.118 的补丁直接互相覆盖；
- 不把 R2 或 uwuAOSP 的 Root 换成 ReSukiSU；不在 uwuAOSP 上启用 ReSukiSU + FinaSU/SUSFS 双 Root；
- 不把当前源码快照当可刷包，也不发布尚无构建证据的 uwuAOSP Release。
