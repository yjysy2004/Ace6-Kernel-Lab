# Ace 6：选哪组功能，怎么判断有用

> **2026-12-30 现状更新**：发布文件名已对齐为 `Ace6-Stock-6.6.118-FinaSU-*`（原 R2 daily-root）与 `Ace6-uwuAOSP-6.6.142-FinaSU-*`，不再用 R2 作文件名；R2 仅作为内部线名保留在文档与内核品牌 `ace6-r2-daily-root-4k` 里。`daily-root` 现默认包含 CIFS/SMB；所有 profile 追加 `baseline/roadmap.config`（NFS/ISO9660/UDF/Btrfs/XFS/NBD、CAKE、MACVLAN/VXLAN/IPVLAN(L2/L3)、nftables 核心+常用表达式、vhost-net/virtio-net、USB/IP、USB 串口内建、Landlock、块 I/O 延迟控制、VETH/BRIDGE）；KSM/ZSWAP/MPTCP/FANOTIFY/CGROUP_PIDS 因原厂 ABI 不编入（模块不提供这些无效开关，只在说明中标注）；NF_TABLES/IPVLAN/Btrfs 通过 ABI 布局保护保留；IPVLAN L3S 用 veth+bridge 替代（Kernel Center v2.4.0 自带 `scripts/veth-bridge.sh`，nft 1.0.9 也随模块提供）；Kernel Center + ChargeKit 与两种内核在统一 Release 页 `ace6-v1.0.9` 同页发布、分开安装（AK3 不内嵌模块，FinaSU 的 AnyKernel3 校验拒绝含 module.prop 的 ZIP）；正式 Latest 仍为 v1.0.2。下方 2026-12-28 的对照表保留为历史参考，以本节与 README 的 2026-12-30 节为准。


推荐测 `daily-root`：它补足容器和 Windows 兼容层所需的内核能力，新增文件系统与网络功能，并内建 FinaSU 2.2.3 与完整 SUSFS，同时包含旧 AK3 的 USER_NS、tmpfs 权限元数据和 netfilter 日志/recent 配置。CIFS/SMB 客户端现已并入 `daily-root`；`full-root` 保留额外 `nas.config` 差异用于对照，`daily`/`daily-nas` 作为非 root 对照档保留。

2026-12-28 起的后续构建把真实内核版本和构建时间对齐原厂 PLQ110 boot（`6.6.118-android15-8-ge10635625ae9-abogki577807702-4k`、`Fri Oct 23 14:59:05 UTC 2026`）。FinaSU 管理器 `Kernel build` 显示 `v2.2.3-b044a462@云卷云舒意-ace6-r2-daily-root-4k`，原品牌 `ace6-r2-daily-root-4k` 保留在 `build-info.txt`、包名和文档。具体配置与限制见仓库 [README 的版本身份说明](README.md#版本身份与管理器显示)。

旧 AK3 实际开启而此前 `daily-root` 没有的 7 项已直接并入默认 `daily`/`daily-root`：`USER_NS`、`TMPFS_POSIX_ACL`、`TMPFS_XATTR`、`NETFILTER_XT_MATCH_RECENT`、`NETFILTER_XT_TARGET_LOG`、`NF_LOG_IPV6`、`NF_LOG_SYSLOG`。原先重复的 `desktop` 档及独立 compat 档取消。旧 AK3 的 `MQ_IOSCHED_ADIOS=m` 在树里没有源码、旧 AK3 包内也没有模块，不能作为可用功能补回。

这里的“有”指静态配置或补丁，不等于运行中正在使用。R2 已完成多轮离线构建，R1.2 是已通过离线检查的无 Root 参照；实机结果需按版本单独记录。AK3 是安装载体，不是内核功能。

| 功能 | 原厂 / R1.2 | 旧 AK3 样本 | R2 建议与实际用处 |
|---|---|---|---|
| 原厂与第三方 REC | 原厂可进；R1.2 仅离线通过 | 两者均报告进不去 | 强制保留水位钩子、原厂全表和 BTF 检查，Fastbootd 另实测 |
| 风驰 HMBIRD | 有 | 有 | 保留。调度支持不等于所有场景都在运行风驰 |
| FinaSU 2.2.3 / 33475 | 无 | 旧版 KSU，部分功能 | root 档内建官方驱动：UAPI 7、33475、预初始化 runner；管理器按已验签 APK 的证书校验。v2.2.3 带来高级安装选项、自动安全模式、NoMount v2.4.1；上游修复 #128（SUSFS SUS_PATH 时不再编译独立 path hide），仓库不再需要 compat 补丁 |
| SUSFS 2.4.0 | 无 | 有旧版 SUSFS（部分功能） | root 档启用全部子功能与 SUSFS Inline 后端；旧 AK3 的隐藏范围不代表完整 |
| Droidspaces | 缺少若干原生配置 | 有 PID/IPC 等 | `daily`/`daily-root` 提供原生 PID、IPC、SysV IPC、POSIX 消息队列、devtmpfs 和网络地址类型匹配，减少对外置内核补丁的依赖 |
| USER_NS 与 tmpfs ACL/xattr | 无 | 有 | 已并入 `daily`/`daily-root`。支持用户映射和权限元数据；不保证 Docker 或完整桌面可用 |
| NTSYNC | 无 | 已启用 | `daily`/`daily-root` 加入事件、信号量、互斥量和多对象等待。仅支持此接口的 Wine/Proton 能用，不能替代 GPU 驱动，不保证提帧 |
| NTFS3 | 无 | 无 | `daily`/`daily-root` 新增 Windows 磁盘读写与 LZX/XPRESS 读取支持，文件管理器自动挂载取决于系统 |
| SquashFS | 无 | 无 | `daily`/`daily-root` 新增只读压缩镜像，支持 zlib、XZ、LZ4、LZO、Zstd 与扩展属性 |
| SMB 网络文件系统 | 无 | 无 | `daily-nas`/`full-root` 可选客户端，配合挂载工具访问 NAS，不开放服务器 |
| ADIOS | 无 | 配为模块，包内未带模块 | 暂不推荐。先与现有 mq-deadline、Kyber、BFQ 比较真实应用启动与后台写入延迟 |
| BBR / FQ / WireGuard | 有 | 有 | 无需重新集成；配置支持 BBR 不等于 TCP 默认使用 BBR，不会直接降低 UDP 游戏延迟 |
| ZRAM 多压缩、回写、MGLRU | 有 | 有 | 保留厂商策略。先比较内存压力、换入和游戏帧时间；不默认修改压缩算法或写回量 |
| exFAT、F2FS 压缩、OverlayFS、FUSE | 有 | 有 | 保留，不计入新增功能 |
| BinderFS、KVM、binfmt_misc | 有 | 有 | 保留。仅有内核配置不代表应用能访问虚拟化设备 |
| Xbox / PlayStation 手柄、USB 音频、USB HID 功能 | 有 | 有 | 已有内核支持，实际兼容性还依赖 USB 模式与 Android 用户空间 |
| 超频、停用温控、替换原厂调度 | 非目标 | 未验证 | 不纳入日用版。功耗与持续性能需实测，不用理论跑分代替 |

## 工程依据与限制

- [Droidspaces 官方说明](https://github.com/ravindu644/Droidspaces-OSS/blob/main/Documentation/Kernel-Configuration.md)：6.6 上新增 SysV 字段需保持原厂布局。使用空闲的第 6、7、8 个 Android KABI 保留位，内核保留大小与对齐断言。检查 `sysvsem=3616/8`、`sysvshm=3624/16`、`dmabuf_info=3576/8`、`thread=3648/1120` 和结构总长度 4800。默认配置现已启用 USER_NS；容器 root 与主机 root 的权限边界仍需按具体容器运行方式评估。
- [Linux stable NTSYNC](https://github.com/gregkh/linux/tree/68322516d3972657bbf338e17fd1dcad276aa2ad)：锁定 v6.18.71 的 UAPI 和实现，补 6.6 显式头文件。AArch32 compat ioctl 路由仅是内核能力，不保证设备可运行任意 32 位程序。设备节点仍受 ueventd 和 SELinux 控制。
- [FinaSU 2.2.3](https://github.com/LyraVoid/FinaSU/releases/tag/v2.2.3)：root 档内建官方驱动，源码锁定 `b044a4626e2877296747018138ed328c0006a7fa`（完整 Git 历史、`v2.2.3`），后端为 SUSFS Inline。构建传入 `KSU_REQUIRE_PREINIT=1`，并与已验签官方 APK 的单一 v2 证书 716 字节 DER、摘要 `2d89…8458` 匹配（长度与摘要记录在锁文件）；官方默认的 `c371…` 不是这个 APK 的证书。上游驱动会在普通启动阶段将 KSU 专属 SELinux 域设为宽松，并包含路径隐藏、挂载视图过滤、UTS 视图、ADB root 等组件；master 已明确要启用这些能力，因此它们不再作为阻断，但必须与双 REC、Fastbootd、存储和回系统一起实测。官方 6.6 预编译 LKM 的版本节为空、标记 6.6.127 且导入不匹配，不使用；不要叠加载现有外置 `kernelsu`。v2.2.3 已在上游修复 #128：`CONFIG_KSU_SUSFS_SUS_PATH=y` 时不再编译独立路径隐藏后端，由 SUSFS 负责路径隐藏；因此仓库删除了 `finasu-compat.patch`，构建也不再应用它。
- [SUSFS 2.4.0](https://gitlab.com/simonpunk/susfs4ksu)：内核侧源码固定到 `ec03d0c73b821afa1d5037d6d493216f59744fcb`，仓库保存 6.6 补丁和 `fs/susfs.c`、`include/linux/susfs{,_def}.h`。全部子功能启用：SUS_PATH、SUS_MOUNT、SUS_KSTAT、SPOOF_UNAME、ENABLE_LOG、HIDE_KSU_SUSFS_SYMBOLS、SPOOF_CMDLINE_OR_BOOTCONFIG、OPEN_REDIRECT、SUS_MAP、PRIORITY_UID_FILTER。SUSFS 与 FinaSU 有一一对应的接口合同，更新时必须按 FinaSU `docs/susfs-kernel-contract.md` 审查，不可混用其它版本。2026-12-24 的 SUSFS 6.6 分支已比锁定版更新，但仍没有 `susfs_is_fuse_dirent_sus_path`，并把 `susfs_is_inode_sus_path` 改成单参数；FinaSU 2.2.2 按双参数调用，所以这次不直接升级。
- 一加公开树的 `MODULE_SCMVERSION` 依赖 `LOCALVERSION_AUTO`，是模块来源标记，非性能功能。`OPLUS_KSTACK_LAZY_MAP`、`OPLUS_VMALLOC_PARTIAL_MAP` 未找到可验证的对应实现。`ARM64_ERRATUM_4118414` 属于 TLB 勘误处理，需核对支持的 CPU 型号和上游实现，不通过添加空选项补齐。以上均不是已解决项。
- 旧 AK3 与 R2 的配置对比中，网络主路径（Wi-Fi/rmnet 驱动）没有减少配置；R2 的 3272 个已扫描驱动依赖全部匹配。旧包相对 R2 多出的 netfilter 日志和 `recent` 匹配现在已并入 `daily`/`daily-root`；若实机仍出现 Wi-Fi/数据异常，需要内核日志与用户空间日志才能判断。

## 验收清单（离线通过不等于实机验收）

预发布包可在备份 boot 的前提下刷机验收；正式版需完成下列实机项。

1. 确认当前固件、当前槽、OTA 合并状态和已验证的恢复路径。检查现有容器补丁、授权模块的自动加载冲突。不得在本机直接叠装，也不假定切槽能回退。工程不附安装脚本。
2. 云端逐项查 3272 个去重依赖、9116 个原厂导出与 CRC、关键 BTF 字段、成品 IKCONFIG。通过这些检查也不等于完整 system_dlkm 兼容或签名加载通过。
3. 实机测试需另行确认。两套 REC 独立登记：启动、显示触控、存储与原有解密功能、Fastbootd 入口、电脑枚举、is-userspace、当前槽 17 个逻辑分区查询和回系统。无须执行写入命令。
4. 容器测 PID 1、SysV 与消息队列隔离、PTY、overlay、网络和正常退出。NTSYNC 检查设备注册和实际应用对 ioctl 的调用。存储先用可丢弃样本测试只读挂载，不对重要硬盘做首次写入测试。
5. 在具备 Python 的同一环境运行 `python3 -B baseline/device_check.py` 输出只读 JSON，开始与结束分别另存后，用 `python3 -B baseline/device_check.py START.json END.json` 比较同一次启动下的放电区间。只读 sysfs 不代表容器外进程的可见性。原厂和新内核分别取样，不能跨重启拼接。环境中已有外置模块不能当作纯净原厂。
6. 统一固件、信号、屏幕亮度、网络和起始温度；全程不充电，静置至少 2 小时，游戏固定场景至少 30 分钟，每项三轮取中位数。记录温度、平均电流、帧时间和后台进程；采样条件不一致时不报告节电比例。
7. Root 档另验：安装已验签官方 FinaSU APK 后管理器识别为内建、授予 root 成功、模块可挂载；逐项检查 SUSFS 控制读取和应用、Inline 后端与 hook ready，以及重启/退出后的规则状态。不得同时加载现有外置 `kernelsu`、`droidspaces_core` 或旧 SUSFS 模块，以免重复提供同一功能。
