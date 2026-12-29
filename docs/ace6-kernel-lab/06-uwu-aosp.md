# uwuAOSP / ReSukiSU 内核对比与后续适配

记录日期：2026-12-29。状态：**文档与后续计划，尚未适配 uwuAOSP**。
R2 daily-root、内核源码和 Release 不因本文档改变。

参考仓库：
[s81830531-design/resukisu_gki_kernel_oneplus_ktm_uwu](https://github.com/s81830531-design/resukisu_gki_kernel_oneplus_ktm_uwu)
（2026-10-17 快照，main `88c86f8`；设备：OnePlus Ace 6 / KTM）。

## 结论

- 这是**另一条产品线**：uwuAOSP + 6.6.142 + ReSukiSU；我们的 R2 是原厂方向 + 6.6.118 + FinaSU/SUSFS。
- 当前不能直接合并，也不能把它当作可刷包：它没有 Release、没有 CI、没有独立重建记录，README 也说明构建流程待核实。
- R2 继续作为原厂日常主线；uwuAOSP 后面单独开构建目标，不把两套 Root/SUSFS 或两套设备树混在一起。
- **功能同步原则**：本文档的“R2 功能基线”是后续 uwuAOSP 适配的对照表；R2 现在有的功能不能因为适配而丢，uwuAOSP 目前没有的功能在后续分支逐项补齐并验证。

## 基线与 Root

| 项目 | R2 daily-root（当前） | uwuAOSP / ReSukiSU |
|---|---|---|
| 内核版本 | Linux 6.6.118 | **Linux 6.6.142** |
| 目标系统 | 一加原厂方向（ColorOS/OxygenOS） | **uwuAOSP** |
| 源码基线 | OnePlusOSS common + ACK + 风驰补丁 | nullcode1337 内核/设备树快照 |
| Root | **FinaSU 2.2.1**（33463/UAPI 7） | **ReSukiSU v4.2.0-rc3**（`239e1e8`） |
| KSU hook | FinaSU / SUSFS Inline 方案 | `KSU_TRACEPOINT_HOOK=y` |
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

- **Root/隐藏**：FinaSU 2.2.1、SUSFS 2.4.0 Inline 全子功能、原厂模块证书/权限表/保护表。
- **调度**：风驰 HMBIRD（含心跳/空闲补丁）、HMBIRD 调度类。
- **容器**：Droidspaces 基础能力——USER_NS、PID_NS、IPC_NS、NET_NS、UTS_NS、SysV IPC、POSIX 消息队列、devtmpfs、cgroups、tmpfs、overlay、veth/bridge、NF_NAT、binfmt_misc、loop。
- **兼容层**：NTSYNC、`COMPAT`、BinderFS。
- **文件系统**：NTFS3（LZX/XPRESS）、SquashFS（zlib/XZ/LZ4/LZO/Zstd/xattr）、F2FS 压缩、EROFS、exFAT。
- **存储/内存**：DAMON（含 PADDR/Reclaim/LRU_SORT 可选）、MGLRU、ZRAM 多压缩/写回、F2FS。
- **网络**：BBR、FQ、FQ-CoDel、WireGuard、netfilter recent/LOG、NF_NAT。
- **虚拟化**：KVM、BinderFS、binfmt_misc。
- **OPLUS 侧**：原厂充电模块/证书/权限表、充电数据接口与 `/proc/oplus-votable` 支持。
- **发布与验证**：CI 编译、9116 原厂导出/CRC、3272 驱动依赖、任务布局、嵌入式配置、GKI 策略、AK3 打包与 SHA256。

## 后续适配路线（尚未执行）

### 阶段 0：先拿到可复现的 uwuAOSP 构建

- 确认 nullcode1337 的原始仓库、提交和构建命令；
- 补齐 6.6.142 的工具链（配置记录为 clang 22.0.2）和 uwuAOSP 的 AnyKernel3/安装方式；
- 在独立分支/仓库跑通未经修改的基线构建，保留 Image/配置/哈希；
- 不把 R2 的 9116/3272 门禁直接套到 uwuAOSP，先建立它自己的原厂/目标系统基线。

### 阶段 1：Root 方案决策

- 保持 uwuAOSP 现有 **ReSukiSU v4.2.0-rc3** 作为候选主线；
- 如果改成 FinaSU + SUSFS，需单独验证 ReSukiSU 与 FinaSU/SUSFS 不共存，并重新做 SUSFS 合同/证书检查；
- 不把两套 Root 同时装入同一个内核。

### 阶段 2：按 R2 功能基线逐项移植

- 先低风险：USER_NS/PID_NS/IPC_NS/SYSVIPC/POSIX_MQUEUE/tmpfs ACL/xattr、NTSYNC、NTFS3、SquashFS、netfilter recent/LOG；
- 再评估风驰 HMBIRD 到 6.6.142 的移植；它当前配置里没有 HMBIRD，移植前先做 ABI/布局/任务结构检查；
- 保留 BBR/FQ、DAMON、KVM、BinderFS、ZRAM/MGLRU 等已有能力，逐项确认没有被关掉。

### 阶段 3：模块与充电兼容

- Kernel Center 在 ReSukiSU 下的模块加载、WebUI、Root 执行路径要重新测；
- Ace6 ChargeKit 的 dtbo 规则、unthrottle、`/proc/oplus-votable`、OPLUS 充电栈与 uwuAOSP DTB 是否兼容要真机验证；
- 不把原厂 R2 的 DTB/证书/门禁直接当成 uwuAOSP 的验证结果。

### 阶段 4：独立发布

- 为 uwuAOSP 单独产出内核包、模块包和 SHA256；
- 选独立 Release/标签，不改动 R2 daily-root 的 `r2-daily-root-v1.0.x`；
- 实机验证前只保留 draft/分析包。

## 当前不做的事

- 不把 uwuAOSP 快照直接合并进 R2 `r2-features`；
- 不把 6.6.142 与 6.6.118 的补丁直接互相覆盖；
- 不在 uwuAOSP 上启用 ReSukiSU + FinaSU/SUSFS 双 Root；
- 不把当前源码快照当可刷包，也不发布尚无构建证据的 uwuAOSP Release。
