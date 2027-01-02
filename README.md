# OnePlus Ace 6 · R2 / uwuAOSP 内核工程

> **许可（2027-01-02 起）**：本仓库整体按 **GPL-2.0-only** 发布（见 [LICENSE](LICENSE)）。上游内核、FinaSU/SUSFS、AK3 模板、Oplus 设备树与第三方补丁保留各自版权与许可；`ChargeKit` 仓库收编的 cvchg 引擎为 GPL-2.0-only 衍生。详见 ChargeKit 仓库 `NOTICE.md` 与 `engine/ACE6-FORK.md`。

PLQ110 / ossi / SM8750。产出两个内核线（Stock 6.6.118，原 R2；uwuAOSP 6.6.142）的可刷 AnyKernel3 内核包 + 配套 Kernel Center / ChargeKit 模块 ZIP（同页发布、分开安装）与离线 ABI/布局/配置门禁：R2（原厂 6.6.118 基线，root 档内建 FinaSU v2.3.0 与完整 SUSFS）和 uwuAOSP（6.6.142，FinaSU 兼容）。不修改 vendor_boot/vendor_dlkm/dtbo/vbmeta；正式版已发布；HMBIRD/ChargeKit 的真机未验收项见下，刷前备份 boot。

**分支**：`main` 已合并 R2 与 uwu 两条线（原 `r2-features` / `uwu-6.6.142` 分支已合并到 `main` 并删除）；两个内核共用同一份 Kernel Center 模块、veth-bridge 脚本、nft 1.0.9 工具和文档。

## 当前正式版（2027-01-01，统一页）

- **统一 Release [`ace6-v1.2.0`](https://github.com/yjysy2004/Ace6-Kernel-Lab/releases/tag/ace6-v1.2.0)**（正式版，Latest）同一页放两种内核与配套模块：
  - `Ace6-Stock-6.6.118-FinaSU-v1.2.0-AnyKernel3.zip`（原厂 6.6.118 基线，R2 full-root；FinaSU v2.3.0；原厂导出 9116/9116、驱动依赖 3272/3272）
  - `Ace6-uwuAOSP-6.6.142-FinaSU-v1.2.0-AnyKernel3.zip`（uwuAOSP 6.6.142；FinaSU v2.3.0；源码 `cb5ec4f`；**真 HMBIRD 调度类已编入**，`CONFIG_HMBIRD_SCHED=y`，默认不接管；vendor 导入 4871 匹配 / 0 不匹配 / 707 vendor-provided）
  - `Ace6-Kernel-Center-v2.6.20.zip`、`Ace6-ChargeKit-v1.5.0-ace6.63.zip`（全功能）、`Ace6-ChargeKit-Lite-v1.5.0-lite-ace6.63.zip`（Lite）、`Ace6-ChargeKit-Engine-v2.6.0-beta.1-ace6.1.zip`（GPL 引擎，cvchg fork，5 KMI：6.6/6.12-5/6.12-6 正式 + 6.1/6.18 实验性）、`SHA256SUMS`、`RELEASE-NOTES.md`
- **ChargeKit v1.5.0-ace6.63**：**完整版内置 GPL 引擎**（Rust + 5 KMI + 曲线/温控/诊断 UI，WebUI 顶部「引擎」入口）；三种模式（默认 coexist：分区优先写全量静态规则 + 内核只做动态辅助；纯 dtbo；纯引擎，临时越狱/BL 未解锁用），`engine_policy` 开关与 `engine-policy.sh status|auto|set`；PD/QC 27W 内核钩子目标动态读取原厂 SPEC_VOTER（<3000→3000，3000–5000 保持，>5000→5000，缺失→3000）；Ace 6 当前静态参数不变（**PD/QC 27W、UFCS 120W/10.95A、PPS 10.95A/120W 标签**）；v1.4.0 审计修复 + v1.4.1–v1.4.4 WebUI 性能/可视化修复（轮询 4 秒、首屏降载、切页先切 DOM 再延迟加载并缓存/合并 root shell、五页左右滑动切页；门禁禁用开关灰阶+「门禁禁用」标签、功能页顶部常显原因、应用条/恒压提示明确）。Host 测试 check/engine 372/service 66/unthrottle 107/dtbo 19/pps 2 全过；真机未验收。
- **ChargeKit Lite v1.5.0-ace6.63**：同页另发，仅 dtbo、保留 BL 解锁与越狱/临时 root 检测，不绑定内核版本/环境，不包含 cvchg/内核引擎；适合已解锁 BL + 永久 root、但不刷本项目内核的机器；与全功能版同一模块 ID，二选一安装。Lite 安装时对 BL 未解锁/越狱直接拒绝安装；检测到 cvchg/引擎时拒绝安装/停止服务；界面已清理 full 版“假回锁/内核引擎接管/cvchg”残留；真机未验收。2027-01-02：Ace 6 不再参与评估；真机验收暂缓，改为 GitHub Actions 主机模拟（`acceptance-sim.yml` 通过）；形式化模型 61 checks / 0 counterexample。
- **GPL 引擎 v2.6.0-beta.1-ace6.1**：`aapplle/op13-cvchg v2.6.0-beta.1` 的 GPL-2.0-only 整合 fork（模块 ID 仍为 `cvchg`；Rust 主控 + 5 KMI `.ko` 由本仓库 `engine/` 源码构建）；多机型、运行时设备树/机型自动标定、最新连续 CC/CV 算法；Ace 6 额外接入我们的 **PD/QC 27W**（`WIRED_ICL`/`SPEC_VOTER` 钩子，默认仅 Ace 6 开启；看守读 OPLUS `battery_log`、等 ko 参数+控制器锁、随引擎停止清理；`ko_abi=11`）；不写分区；与 ChargeKit dtbo 二选一。ChargeKit 全功能检测到它会让位，Lite 禁止同装。
- **多机型策略**：ChargeKit dtbo 规则只支持 PLQ110；多机型/运行时自动标定由纯 GPL 引擎提供（cvchg fork，保留给越狱/临时 root），Ace 6 另加 PD/QC 27W 内核钩子；dtbo 路线仍以 Ace 6 静态参数为主。将来扩展只允许 **QC/PD 与 PPS 55W** 两项通用调整，其余保持原厂。参考数据（不参与运行期）：ChargeKit `docs/device-matrix-cvchg-v2.4.2-reference.md`（59 SKU，GPL-2.0-only）与 `docs/device-matrix-battery-kit-reference.md`（battery-kit 8 机型/17 设备 ID，上游无 LICENSE）；unthrottle 无机型表。
- **ChargeKit 来源与许可**：ChargeKit 仓库自 2027-01-02 起整体 GPL-2.0-only；`engine/` 收编 aapplle/op13-cvchg v2.6.0-beta.1 的 GPL-2.0-only 源码；代码基础来自 SkyBlue997/oplus-battery-kit v1.0.2 与 benbaobaoshigemi/oplus-charge-unthrottle v2.1（两者上游无 LICENSE，保留署名）。详见 ChargeKit NOTICE.md 与 engine/ACE6-FORK.md。
- **Kernel Center 页面归位**：v2.6.19 起网络页只放网络项（BBR/CAKE、低延迟、优先应用、弱网、容器 NAT/IP 转发、端口转发、网络诊断），性能页放 NTSYNC/DAMON，内核能力页放 binfmt_misc；设备上的旧 v2.6.8 截图分类问题安装同页 v2.6.20 即可解决；v2.6.20 另加 WebUI 左右滑动切页（总览/性能/网络/监控/内核能力）。
- **cvchg / GPL 引擎**：已收编在 ChargeKit 仓库 `engine/` 并随本页发布为 GPL 引擎 ZIP；原上游 cvchg 仍可从其 [Releases](https://github.com/aapplle/op13-cvchg/releases) 获取；不要在 ChargeKit unthrottle 运行时同时使用。
- **cvchg 与 ChargeKit 深度对比（2027-01-02 版）**：[docs/ace6-kernel-lab/2027-01-02-cvchg-vs-chargekit.md](docs/ace6-kernel-lab/2027-01-02-cvchg-vs-chargekit.md)（对照 cvchg `v2.5.0`/`v2.6.0-beta.1` 与 ChargeKit `v1.5.0` 全功能/Lite/GPL 引擎；含功能矩阵、Ace 6 参数、互斥切换、安全与验证状态；源文在 ChargeKit 仓库）。
- **审核与形式化验证（2027-01-02）**：[交叉审核与修复状态](https://github.com/yjysy2004/Ace6-ChargeKit/blob/main/docs/audit-and-formal-verification-20270102.md)、[形式化报告](https://github.com/yjysy2004/Ace6-ChargeKit/blob/main/docs/reviews/formal-invariants-pdqc-20270102.md)、[可运行模型](https://github.com/yjysy2004/Ace6-ChargeKit/blob/main/docs/formal-model/README.md)（P0/P1 已修复；残余假设与真机清单见文档）。
- **HMBIRD（uwu 线）**：作者 6.6.89 HMBIRD core 到 6.6.142 的 KTM 移植；默认不启用；启用前确认 `/proc/hmbird_sched/scx_enable` 存在（取决于 DT `oplus,hmbird/version_type=HMBIRD_OGKI`），写 `1`/`0` 启停。该核心不含完整游戏策略栈，实机未验收。
- **内核 AK3 不内嵌模块**；刷完内核重启后，在 FinaSU 管理器 → 模块 安装 Kernel Center 与 ChargeKit（dtbo）或 GPL 引擎（cvchg fork），再重启一次。
- **R2 与 uwu 共用 Kernel Center v2.6.20**；本次发布 CI 用 root 跑完整 Kernel Center 测试（238 项通过；x86 runner 跳过仅 aarch64 的真实 nft 用例，本地 aarch64 239 项）。v2.6.20 的 console/validate/control 239 项与构建校验通过，真机手势待验收。
- 正式 Latest 为 `ace6-v1.2.0`；旧正式 Latest `r2-daily-root-v1.0.2` 与预发布 `ace6-v1.1.5..v1.1.9` 保留作回退。**HMBIRD 与 ChargeKit 真机未验收项仍在**，刷前备份 boot。
- 正式版页面中的 ChargeKit 已更新为 v1.4.5（全功能/Lite + 纯 GPL 引擎同批构建），并新增 GPL 引擎（cvchg fork）；GPL 引擎含 Ace 6 PD/QC 27W 内核钩子（历史预发布 `ace6-v1.1.9` 仍是 v1.4.0；`ace6-v1.1.8` 为 v1.3.2）。`v1.3.1-ace6.43` 为误改（PPS 压回 55W），该 ChargeKit Release 已删除；Ace6 参数已在 v1.3.2 恢复。

## PLQ110 模块信任与无线检查

仅适配 `ge10635625ae9` 固件。`baseline/plq110-stock.pem` 仅含原厂 Image 内的公开 X.509 证书。用 `SYSTEM_TRUSTED_KEYS` 加入该证书，不关闭模块签名、符号保护或 CRC 检查。保留 9116 项内核导出裁剪名单，独立传入原厂 9312 项访问表与 509 项保护表。原始 Image 和排序定长表的 SHA-256 记录在 `baseline/plq110-kmi.json`。固件变更时必须重新核对。

成品 `gki-policy.json` 只证明镜像包含预期证书和表，不能证明具体模块验签成功。另用 `python3 -B baseline/check_wifi_modules.py rfkill.ko cfg80211.ko` 在 Linux 离线核查同一固件解压后的原厂模块，核对 rfkill 签名、基础 CRC 和 cfg80211 所需的 rfkill 导出名及访问权限；不代替模块间 CRC、加载顺序、HAL 或开关实测。

## 版本身份与管理器显示

自 2026-12-28 的后续构建起，`baseline/build.sh` 从 [plq110-identity.json](baseline/plq110-identity.json) 读取原厂身份：真实 `uname -r` 为 `6.6.118-android15-8-ge10635625ae9-abogki577807702-4k`，`uname -v` 为 `#1 SMP PREEMPT Fri Oct 23 14:59:05 UTC 2026`。构建用户、主机和 timestamp 也按原厂设置；编译器仍是 Ubuntu clang 18.1.3，所以 `/proc/version` 的编译器字段不会与原厂逐字一致。原厂 boot Image 的 SHA-256 固定在同一个文件，换固件必须先核对。

管理器显示的 `Kernel build` 来自 FinaSU 的 `KSU_VERSION_FULL`。构建时把该 clone 的本地分支名设为 `云卷云舒意-ace6-r2-<profile>-4k`，因此 `daily-root` 显示 `v2.3.0-34e9932b@云卷云舒意-ace6-r2-daily-root-4k`；版本号 `33493` 和 UAPI `7` 不变。该分支只是本地命名，不改锁定提交或上游源码。原 `ace6-r2-daily-root-4k` 品牌继续保留在 `build-info.txt`、包名和文档中，不再出现在真实内核 release 中。

刷入后要把 FinaSU 管理器的 SUSFS `SPOOF_UNAME` 设为 `default`/恢复真实值；否则 `uname` 仍会显示旧的伪装串，前面的真实版本和构建时间会被覆盖。内核 `SPOOF_UNAME` 能力本身保留。

[`baseline/package_beta3.py`](baseline/package_beta3.py) 是一次性 Beta3 发布脚本，锁定了旧 Image、旧 `uname` 串和旧 ZIP 摘要，**不能用于新内核打包**。新版本由统一工作流 `ace6-release.yml` 打包：同一页放 R2 内核、uwu 内核、Kernel Center ZIP、ChargeKit ZIP；内核包固定使用 beta3 模板（校验 SHA-256），不再手工另建锁定模板。

## Ace6 内核功能中心模块（Kernel Center v2.6.20（同页或独立预发布均可））

[`module/ace6_kernel_center/`](module/ace6_kernel_center/) 是 KernelSU/FinaSU 模块；**与内核在同一个 Release 页发布，但分开安装**：内核 AnyKernel3 不内嵌模块（FinaSU 的 AnyKernel3 校验拒绝任何包含 `module.prop` 的 ZIP，内嵌会被判成模块 ZIP）。R2 与 uwu 共用同一份模块（同一版本、同一脚本/工具）；刷完内核重启后，在 FinaSU 管理器 → 模块 安装 `Ace6-Kernel-Center-v2.6.20.zip`（及同页 ChargeKit ZIP），再重启。不改系统分区。

- **可切换开关**：BBR+FQ（V3/V1）、CAKE 默认队列（可单独开启，也可在 BBR+FQ 开启后叠加：开启 CAKE 会替换 fq）、低延迟优先（nft DSCP，可按应用 UID，配合 CAKE）、弱网优化（TCP 参数，可还原）、NTSYNC 节点、DAMON 主动回收 / 冷热排序。
- **网络诊断与挂载**：只读诊断面板（tc/ip/ss/nft/节点/binfmt/文件系统）；`scripts/mount-share.sh` 挂载 SMB/NFS/ISO/Btrfs/XFS 等。
- **nft 模板 / binfmt**：容器 NAT（`inet ace6_nat`）、端口转发 DNAT（`inet ace6_fwd`）、binfmt_misc 注册（QEMU x86_64/Box64）。KSM / ZSWAP / MPTCP 未编入且不提供开关，只在功能说明里标注未编入与原因。
- **只读说明/无模块开关**：文件系统与存储、nftables + 表达式、IPVLAN(L2/L3)/MACVLAN/VXLAN、vhost/virtio、USB/IP、USB 串口、Landlock 等；guide 69 项 + 模块 README 说明。
- **自带工具**：`scripts/veth-bridge.sh`（IPVLAN L3S 替代，veth+bridge 容器网络；`up <容器PID>` / `nat on|off` / `down` / `status`，默认网桥 `br-ace6`）；`bin/nft` + `lib/`（Alpine aarch64 nftables 1.0.9 musl 用户态，见 `NOTICE-nftables.txt`）。
- 本地校验和打包：

```sh
python3 -B module/validate.py
python3 -B module/build.py --out /path/to/new/output
```

发布只用 `ace6-release.yml`（R2 + uwu 内核 + KC + ChargeKit 同页）；`mode=build` 上传的模块 artifact 仅供检查。详见[模块说明](module/ace6_kernel_center/README.md)。

## 选择功能

[功能对照和实机验收](<R2-FEATURES.md>)。R1.2 以 `c7d3c71` 单独保留。选择 `build` 后指定 `profile`，或在本地指定同名 `PROFILE`。默认 `daily-root`，仅提供内核支持，不附带应用、rootfs 或固件。每次切换配置使用新的 WORK。

自 2026-12-30 起，所有 profile 在配置阶段都会追加 `baseline/roadmap.config`（NFS/ISO9660/UDF/Btrfs/XFS/NBD、CAKE、MACVLAN/VLAN、nftables 核心+表达式、vhost-net/virtio-net、USB/IP、USB 串口内建、Landlock、块 I/O 延迟控制等）；`daily-root` 已包含 CIFS/SMB 客户端（`full-root` 保留额外 `nas.config` 差异）。

| profile | 编译目标 |
|---|---|
| `daily-root` | Droidspaces 基础容器、NTSYNC、NTFS3、SquashFS、旧 AK3 的 USER_NS/tmpfs/netfilter 配置、CIFS/SMB，加 FinaSU 2.3.0 与 SUSFS Inline 全功能 |
| `full-root` | daily-root 加 `nas.config` 的 SMB 差异项 |
| `daily` / `daily-nas` | 对应的非 root 对照档（不含 FinaSU） |
| `containers` / `games` / `storage` | 只加基础容器 / NTSYNC / NTFS3 与 SquashFS |
| `control` | 不启用新功能，用于排查 R2 构建流程 |

构建检查 `olddefconfig` 与最终 Image 中的 IKCONFIG，另查任务布局。root 档把锁定的 FinaSU v2.3.0 完整 Git 历史克隆到 `$WORK/FinaSU`（不是浅克隆），核对提交后软链为 `drivers/kernelsu`；同时应用仓库内锁定的 SUSFS 2.4.0 内核补丁、`fs/susfs.c` 与头文件。Kbuild 使用 `KSU_REQUIRE_PREINIT=1`，预初始化 runner 依赖 `CONFIG_HEADERS_INSTALL=y`。管理器证书使用已验签官方 APK 的签名证书 DER（长度与摘要记录在 `baseline/upstream.lock.json`，v2.2.3 仍为 716 字节 / 2d89…8458）注入。SUSFS 的全部子功能启用，后端为 SUSFS Inline。预编译通用 LKM、容器外置补丁模块、用户态工具均不会自动装入。

旧 AK3 相比此前 R2 实际开启的 7 项配置现在已并入默认 `daily`/`daily-root`：`USER_NS`、`TMPFS_POSIX_ACL`、`TMPFS_XATTR`、`NETFILTER_XT_MATCH_RECENT`、`NETFILTER_XT_TARGET_LOG`、`NF_LOG_IPV6`、`NF_LOG_SYSLOG`；原来重复的 `desktop` 及独立 compat 档不再单独列出。旧包的 `MQ_IOSCHED_ADIOS=m` 在源码树没有实现且包内没有模块，不加入。

构建不会自动装入管理器 APK，也不改系统分区；测试者需自行安装已验签官方 `FinaSU_v2.2.3_33493-release.apk`（不在仓库内）。root 档的内建驱动会改变 KSU 专属 SELinux 域的行为并包含隐藏组件，这是上游内建路径，已按 master 的要求启用；详见 [功能对照](<R2-FEATURES.md>)。不要同时加载旧的外置 `kernelsu`、`droidspaces_core` 或旧 SUSFS 模块。若更新 FinaSU，签名变更需重新核查管理器证书摘要与长度；SUSFS 需按 FinaSU 的合同重新校验。

FinaSU v2.3.0 已在上游修复 issue #128：开启 `CONFIG_KSU_SUSFS_SUS_PATH=y` 时不再编译独立路径隐藏后端（由 SUSFS 负责路径隐藏），因此仓库不再需要 `finasu-compat.patch`，构建也不再应用它。锁定 SUSFS 仍为 2.4.0；FinaSU 的 UAPI 仍为 7、签名证书仍为原 FolkSU 证书（716 字节 DER / 2d89…8458），管理器版本 33493。

## 查更新与维护版本

Actions 选择本分支的 `r1.yml`，默认 `check`。旧版 main 未合并时请指定分支，避免误跑旧流程。也可在仓库根目录用 Python 3.11+、Git、gh 和 curl：

```sh
python3 -B baseline/upstream.py check      # 内核/FinaSU 上游
python3 -B baseline/refs.py check          # 网络参考模块上游（只读）
mkdir -p review
python3 -B baseline/upstream.py update-finasu --out review
python3 -B baseline/refs.py update-vinnet --out review   # 参考模块更新（只生成候选锁）
```

| mode | 行为 |
|---|---|
| `upstream.py check` | 只读比较一加 Ace 6 的固定维护分支、ACK android15-6.6、风驰 finasu-ace6 与 FinaSU 最新正式版；不自动换分支。 |
| `upstream.py update-finasu` | 只生成版本锁候选，检查新正式版、源码 UAPI、APK 摘要与同一签名（需 apksigner）；接口跨代要人工审核。 |
| `upstream.py update-fengchi` | 比对补丁 Git blob，必要时在同一候选中更新补丁及 SHA-256。 |
| `upstream.py update-oneplus` | 新提交按固定 SHA 下载对应内核源码归档并重算 SHA-256。 |
| `refs.py check` | 只读比较参考模块（VANTA TCP / VinNet）的 release 与分支；只跟踪思路/参数，不合入代码。 |
| `refs.py update-<id>` | 生成参考模块的锁候选补丁（`--out`）；审核上游差异后再决定是否改 Kernel Center 参数。 |
| `build` | 仅编译已提交的锁定输入与选定功能。不会先拉最新分支或自动应用候选。 |

更新上游请按[上游更新手册](docs/ace6-kernel-lab/07-upstream-update.md)与[网络调优评估](docs/ace6-kernel-lab/08-network-tuning.md)操作；脚本已把 FinaSU 版本/证书长度从锁文件读入构建与打包。

生成候选不会写仓库、推送、建 PR 或合并。相同版本只出报告。遇到错误应查看日志，不能当作“已是最新版”。每次只选一个来源，下载 `ace6-upstream-review-*`，检查差异并在独立分支用 `git apply --check` 验证再决定是否应用。各补丁都基于生成时的锁文件，不要叠用旧补丁。应用后从新 WORK 试贴并跑四项检查。ACK、NTSYNC 和容器移植必须人工审核，不能自动替换。

`baseline/upstream.lock.json` 记录 [FinaSU](https://github.com/LyraVoid/FinaSU/releases) 的目标版本。R1.2 是无 Root 基线；R2 root 档内建锁定的官方 v2.3.0 / 33493 / UAPI 7 源码（`b044a462`）。官方 6.6 预编译 LKM 的版本节为空，不能凭文件名或 APK 验签放行；这里不使用该预编译模块。

## 构建和判读

手动选择 `build`。工作流使用 Ubuntu 24.04 和 LLVM 18，从固定的官方源码归档开始。先编译四个关键对象，检查回收路径对 `android_vh_mm_get_zone_mark` 的引用、导出和 CRC `0xb74f2db0`，然后链接 Image。使用新 WORK，不复用旧树或输出目录。云端只缓存 ccache（2G 上限，按编译器内容检查），不缓存内核源码树、密钥或最终镜像。

离线检查覆盖普通启动、原厂 Recovery、Aera Recovery、vendor_boot 和 vendor_dlkm。最终还对照原厂 9116 个导出。`check_abi.py` 返回 2 表示扫描到的模块仍有缺口，1 表示更广的原厂接口有差异，0 只表示符号与 CRC 检查通过。两种 Recovery 都要真机测试；不能用单侧结果代替另一侧。没有完整的 system_dlkm 验证，也没有真机放行。

构建报告和诊断镜像分别保留 7 天。`mode=build` 只产出分析镜像/诊断包（**不是刷机包**）；双 REC 和已扫描依赖、全表、BTF 布局、成品功能四项任一失败仍为红灯。可刷的内核 AK3 与配套模块 ZIP 由统一工作流 `ace6-release.yml` 在构建门禁通过后生成并发布为**预发布**（`publish=true`），真机验收前不要当稳定版；两种 REC 均需实测启动、存储、返回系统、Fastbootd 枚举及当前槽动态分区查询。

## R1.2 候选补丁

首轮缺失的 110 个符号已按 [Android common 6.6.165](https://android.googlesource.com/kernel/common/+/c0a5051a72853684b8d1badb447b68bed00a3f92/) 对照，行号见 `baseline/ack-map.tsv`。在一加 6.6.118 上逐项回移 51 组钩子的声明、调用、导出（102 个符号），以及 7 个函数，包括保留原 UFS 入口的有界 CQ 轮询。保留一加 EROFS 检查和原有回收条件。源码检查不等于已编译通过，更不等于运行时兼容。

R1.1 为 9115/9116。本轮 `ack-task-data.patch` 引入动态任务大小、早期参数、初始任务专用 `vendor_data_pad` 和 fork 时的尾部清零。1024 是上限，非默认追加值。`plq110-task-layout.patch` 单独将 dmabuf_info 从槽 3 对齐至原厂槽 1；保留槽 2、3，不移植其他版本的额外字段。`check_layout.py` 核对最终 vmlinux BTF 与固件 1796446010005 的关键偏移，和 CRC 检查相互独立。Oplus 栈映射、system_dlkm 和实机行为仍须独立核对。

## 来源

- [OnePlusOSS Ace 6 common](https://github.com/OnePlusOSS/android_kernel_common_oneplus_sm8750/tree/65b954a773b183a9999b06bb1b2f921f12eaaf11)（不假定与实际 OTA 完全一致）
- [Ace 6 HMBIRD patch](https://github.com/zy071114-design/ace6-gki-6.6-fengchi-folksu/blob/31a29dcb174a89bbfb0eb88d9aa71b2bf4458c61/patches/fengchi-ace6.patch)
- [Android common 6.6 内存水位钩子](https://android.googlesource.com/kernel/common/+/c0a5051a72853684b8d1badb447b68bed00a3f92/mm/vmscan.c)

## 后续系统适配

- [uwuAOSP / ReSukiSU 内核对比与后续适配](docs/ace6-kernel-lab/06-uwu-aosp.md)
  记录与 `resukisu_gki_kernel_oneplus_ktm_uwu` 的基线、Root、功能和构建验证差异，以及后续独立适配路线。当前 R2 不因该文档改变；R2 功能基线是后续 uwuAOSP 适配的同步清单。

## 2026-12-30 新增内核选项与 ABI 排除项

已编入（内建 `=y`，随 boot-only AK3 一起生效）：NFS_FS、ISO9660_FS、UDF_FS、BTRFS_FS、XFS_FS、BLK_DEV_NBD、NET_SCH_CAKE、MACVLAN、VXLAN、VHOST_NET、VIRTIO_NET、SECURITY_LANDLOCK、BLK_CGROUP_IOLATENCY、USB_SERIAL（内建）+ FTDI_SIO/CH341/CP210X/PL2303、USB_ACM、USBIP_CORE/USBIP_VHCI_HCD/USBIP_HOST；详见 `baseline/roadmap.config`。

**NF_TABLES（nftables，inet/ipv4/ipv6）与 IPVLAN（L2/L3）通过 ABI 布局保护保留：**
- `NF_TABLES`：`struct net` 的 `nft` 字段后移到结构末尾（既有字段偏移不变）并在 `__GENKSYMS__` 视角隐藏，MODVERSIONS CRC 与原厂一致；`sk_buff.nf_trace` 原厂已有，nftrace 可用。补丁见 `baseline/fix_abi_layout.py`。
- `NF_TABLES` 表达式已编入（内建）：ct、nat、masq、redir、log、limit、reject、reject_inet、compat、hash、socket、tproxy、xfrm、osf、quota、queue、numgen、connlimit、tunnel；未开 flow offload、netdev/ARP/bridge 族、FIB、SYNPROXY。Android 默认没有 `nft` 用户态命令；Kernel Center 模块已自带 nft 1.0.9（`bin/nft` + musl 运行库），可直接使用，或继续用 iptables。
- `IPVLAN`：`IPVLAN_L3S` 从 `select NET_L3_MASTER_DEV` 改为 `depends on NET_L3_MASTER_DEV`，L3S 关闭、`NET_L3_MASTER_DEV` 不启用，`struct net_device`/`netns_ipv4` 保持原样；IPVLAN L2/L3 照常可用。
- `VETH`/`BRIDGE` 原厂已内建并在 roadmap 显式固定为 `=y`，作为 IPVLAN L3S 的替代：Kernel Center v2.2.1 自带 `scripts/veth-bridge.sh`（`up <容器PID>` / `nat on|off` / `down` / `status`），默认网桥 `br-ace6`、宿主 192.168.66.1/24、容器 192.168.66.2/24；宿主 conntrack/NAT 通过桥接后的 veth 流量正常工作。
- `BTRFS_FS` 会选中 `BLK_CGROUP_PUNT_BIO`，给 `block/blk-cgroup.h` 内部 `struct blkcg_gq` 加两个字段；该私有头厂商模块不可见，已在 `__GENKSYMS__` 视角隐藏字段，内核仍保留 async bio punt，block 导出 CRC 保持原厂。
- 实测开启 `FANOTIFY + NF_TABLES + IPVLAN`（其余关闭）时 vendor ABI 为 3196 匹配 / 1675 不匹配；三者分别改 `fsnotify_group`+`ucounts` / `struct net` / `net_device`+`netns_ipv4`。

**保持关闭（ABI 原因）：**
- `CGROUP_PIDS`：会给 `CGROUP_SUBSYS_COUNT` 加一个控制器，使 `struct css_set` / `struct cgroup` 内数组变长，实测与其余新配置一起会令 vendor ABI 大面积不匹配；容器场景用现有 cgroup 控制器即可，故不编入。
- `FANOTIFY`：`fsnotify_group` 私有 union 撑大 + `ucount_type` 加项，影响面大；手机基本用不到，不编入。
- `KSM`（`mm_struct` +3 字段）、`ZSWAP`（`mem_cgroup` + `zswap_max`）、`MPTCP`（`proto` + `forward_alloc_get`）：同时开启时 vendor ABI 从 **4871/0** 退化为 **1727/3144**，原厂 991 个 vendor 模块会因 CRC 不符加载失败，R2 的 9116 项门禁也会失败。替代：ZSWAP ↔ ZRAM+ZRAM writeback+hybridswap；KSM ↔ ZRAM/MGLRU/Scene 增强 LMK；MPTCP 手机无场景。
