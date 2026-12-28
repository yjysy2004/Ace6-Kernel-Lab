# Ace 6 · Android 15 / Linux 6.6.118 功能候选表

2026-12-28。基于运行中设备的 6,227 项配置，不代表第 15 轮镜像或运行时状态。y 内建，m 模块化（不保证模块已提供），n 未选，— 未出现在配置中。组合按顺序对应。配置名省略 CONFIG_。建议不等于已集成；除单独的风驰心跳补丁外，本表不改变任何配置。

建议先测日用基线，再按使用场景单项构建。游戏对照同场景帧时间 P95/P99、温升和功耗；息屏对照相同网络下的深睡驻留、唤醒次数和耗电。新增配置必须通过原厂 ABI、驱动依赖、任务布局、GKI 策略和真机验收。

## 游戏与续航

| 功能 | 配置 | 状态 | 建议 | 价值和验证 |
|---|---|---|---|---|
| 风驰 HMBIRD | `HMBIRD_SCHED` | y | 先测 | 独立心跳补丁已接入源码。保持游戏检查周期，测退出后回调和游戏长帧 |
| 调度约束 uclamp | `UCLAMP_TASK` `UCLAMP_TASK_GROUP` | y / y | 复用 | 观察前台任务约束；避免和 Power HAL 重复提频 |
| 能耗模型与调频 | `ENERGY_MODEL` `CPU_FREQ_GOV_SCHEDUTIL` | y / y | 复用 | 检查当前 governor、频点驻留与温升，编入不等于正在使用 |
| CPU 空闲与停滴答 | `CPU_IDLE` `NO_HZ_IDLE` | y / y | 先测 | 熄屏前后读驻留时间、休眠时长和唤醒源，不做后台轮询 |
| 空闲预测器 | `CPU_IDLE_GOV_MENU` `CPU_IDLE_GOV_TEO` | y / y | 复用 | 查看选中的 governor，不能把两者都编入当成同时使用 |
| 调度延迟 | `SCHEDSTATS` `TASK_DELAY_ACCT` | y / y | 先测 | 按需查任务等待、I/O 延迟；确认运行时统计开关 |
| 温控 | `THERMAL` `THERMAL_GOV_POWER_ALLOCATOR` | y / y | 复用 | 对齐降频、温度和帧时间；不改保护阈值 |
| 帧时间与调度关联 | `FTRACE` `PERF_EVENTS` | y / y | 先测 | Perfetto 结合 Android 帧轨迹，先验证目标游戏能否提供可用帧数据 |

## 内存与存储调度

| 功能 | 配置 | 状态 | 建议 | 价值和验证 |
|---|---|---|---|---|
| 压力告警 | `PSI` | y | 先测 | 比较 CPU、内存、I/O 压力增量；不要将压力当成故障 |
| 多代 LRU | `LRU_GEN` `LRU_GEN_ENABLED` | y / y | 复用 | 观察回收、主缺页和应用重载，避免另加常驻扫描器 |
| 压缩交换 | `ZRAM` `ZRAM_MULTI_COMP` `ZRAM_WRITEBACK` | m / y / y | 先测 | 测实际压缩比、失败、写回页；不默认启用写回 |
| 内存热度采样 | `DAMON` `DAMON_VADDR` `DAMON_SYSFS` | y / y / y | 复用 | 限定进程、时间和采样频率，结束即停 |
| 主动回收与冷热排序 | `DAMON_PADDR` `DAMON_RECLAIM` `DAMON_LRU_SORT` | n / — / — | 本批日用配置，默认关闭 | 已加入 `memory-diagnostics.config`；设置压力水位和时间预算后再和 MGLRU 对照 |
| 同页合并 | `KSM` | n | 本批日用配置，默认停止 | 编入后需应用配合 `MADV_MERGEABLE`，先验证 ABI、mm_struct 布局与周期扫描成本 |
| 第二层压缩缓存 | `ZSWAP` | n | 本批日用配置，默认关闭 | 配置用 `ZSWAP_DEFAULT_ON=n`；不改现有 ZRAM、ZRAM writeback 或厂商 hybridswap |
| 块设备调度 | `IOSCHED_BFQ` `MQ_IOSCHED_KYBER` `MQ_IOSCHED_DEADLINE` | y / y / y | 复用 | 先查 UFS 实际提供和选中项，比较加载时延，不全局切换 |
| I/O 延迟控制 | `BLK_CGROUP_IOLATENCY` | n | 实验 | 需要 cgroup 和服务策略，测后台下载对前台加载的干扰 |

## 文件系统与 NAS

| 功能 | 配置 | 状态 | 建议 | 价值和验证 |
|---|---|---|---|---|
| 闪存压缩 | `F2FS_FS_COMPRESSION` `F2FS_FS_LZ4` `F2FS_FS_ZSTD` | y / y / y | 复用 | 核对分区特性和文件策略，不能仅靠内核开关让现有数据压缩 |
| 只读镜像 | `EROFS_FS` `SQUASHFS` | y / y | 复用 | 用测试镜像测只读挂载、校验与卸载 |
| 移动硬盘 | `EXFAT_FS` `NTFS3_FS` | y / y | 复用 | 测 OTG 重连与大文件校验，自动挂载还依赖 Android 用户态 |
| Windows / NAS 共享 | `CIFS` | n | 优先选装 | 仓库 full-root 已有候选配置，测 SMB3 大文件、息屏断网及重连 |
| Linux NAS | `NFS_FS` | n | 选装 | 配合 NFS 客户端和服务器；优先测试只读共享与掉线恢复 |
| 光盘镜像 | `ISO9660_FS` `UDF_FS` | n / n | 优先选装 | 按需只读挂载 ISO/UDF，验证文件校验和与卸载 |
| 快照文件系统 | `BTRFS_FS` | n | 实验 | 只在独立测试盘验证，不迁移 data |
| 大容量数据盘 | `XFS_FS` | n | 选装 | 有 Linux 外置盘需求才值得加，需维护工具 |
| 网络块设备 | `BLK_DEV_NBD` | n | 实验 | 需要远端服务，断线可阻塞 I/O，勿承载关键数据 |
| 文件变化通知 | `FANOTIFY` | n | 选装 | 备份或同步工具按需订阅，限制作用范围和队列 |

## 网络与连接

| 功能 | 配置 | 状态 | 建议 | 价值和验证 |
|---|---|---|---|---|
| BBR 与 FQ | `TCP_CONG_BBR` `NET_SCH_FQ` | y / y | 复用 | 观察实际 TCP 套接字和网卡队列，不能直接加速 UDP 游戏 |
| FQ-CoDel | `NET_SCH_FQ_CODEL` | y | 先测 | 比较上传打满时的 P95 延迟与吞吐，先测再决定是否加 CAKE |
| CAKE 整形 | `NET_SCH_CAKE` | n | 实验 | 适合可控瓶颈和热点，需 tc、带宽配置与 CPU 成本测试 |
| 多路径 TCP | `MPTCP` | n | 实验 | 需应用、对端和路由配合；双链路可能更费电 |
| WireGuard | `WIREGUARD` `TUN` | y / y | 复用 | 确认客户端确实使用内核后端，测重连及待机 |
| 弱网测试 | `NET_SCH_NETEM` `IFB` | y / y | 复用 | 仅隔离测试环境模拟延迟丢包，不作用于日用网络 |
| 流量分类 | `NET_SCH_HTB` `NET_CLS_BPF` | y / y | 复用 | 需流量策略和用户态工具，检查是否与系统冲突 |
| 容器独立网络 | `MACVLAN` `IPVLAN` | n / n | 实验 | 受 Wi-Fi 驱动与网络策略限制，先测现有 veth |
| 跨主机容器网络 | `VXLAN` | n | 选装 | 仅多主机容器场景有用，测 MTU 和额外封装开销 |
| 新规则引擎 | `NF_TABLES` | n | 暂缓 | 不直接替代 Android netd 管理的规则 |

## 容器、虚拟化与兼容层

| 功能 | 配置 | 状态 | 建议 | 价值和验证 |
|---|---|---|---|---|
| 容器基础 | `PID_NS` `USER_NS` `NET_NS` `VETH` `BRIDGE` `OVERLAY_FS` | y / y / y / y / y / y | 复用 | 测 Droidspaces 启停、挂载、网络与退出后残留 |
| 容器任务数上限 | `CGROUP_PIDS` | n | 优先选装 | 在专属 cgroup 设置限额；不限制系统进程，核对 pids.current 和拒绝计数 |
| 跨架构程序 | `BINFMT_MISC` | y | 复用 | 仍需用户态解释器，检查注册项与退出清理 |
| Windows 同步原语 | `NTSYNC` | y | 复用 | 用支持该后端的 Wine 验证同步操作，不只看设备节点 |
| 虚拟机加速 | `KVM` | y | 复用 | 核对固件、EL2、设备访问权和虚拟机创建结果 |
| 虚拟机共享目录与通信 | `VIRTIO_FS` `VHOST_VSOCK` `VSOCKETS` | y / y / y | 复用 | 确认宿主和来宾角色、共享目录与通道能连通 |
| 虚拟网络后端 | `VHOST_NET` | n | 实验 | 适合明确的宿主机需求，先验证虚拟机能启动 |
| 虚拟网络前端 | `VIRTIO_NET` | n | 选装 | 主要是来宾驱动，不等于宿主网络加速 |

## USB、音频与外设

| 功能 | 配置 | 状态 | 建议 | 价值和验证 |
|---|---|---|---|---|
| 手柄 | `HID_PLAYSTATION` `HID_NINTENDO` `JOYSTICK_XPAD` `HID_STEAM` | y / y / y / y | 复用 | 验证具体型号的按键、震动、蓝牙重连和休眠 |
| USB 摄像头 | `USB_VIDEO_CLASS` `USB_CONFIGFS_F_UVC` | y / y | 复用 | 接入相机和手机充当相机是两种角色；后者需系统视频服务 |
| USB 音频与 MIDI | `SND_USB_AUDIO` `USB_CONFIGFS_F_UAC2` `USB_CONFIGFS_F_MIDI` | y / y / y | 复用 | 核对 USB 角色、采样率与系统音频路由 |
| USB 网络共享 | `USB_CONFIGFS_ECM` `USB_CONFIGFS_NCM` | y / y | 复用 | 核对 USB HAL、主机系统识别及断开恢复 |
| USB 只读镜像盘 | `USB_CONFIGFS_MASS_STORAGE` | y | 复用 | 仅使用独立只读镜像，不能暴露正在使用的分区 |
| USB 串口基础 | `USB_SERIAL` `USB_SERIAL_FTDI_SIO` `USB_ACM` | m / m / m | 核实模块 | 核对对应 ko 是否发货、能否加载和枚举 |
| 开发板串口 | `USB_SERIAL_CH341` `USB_SERIAL_CP210X` `USB_SERIAL_PL2303` | n / n / n | 优先选装 | 按手头转接芯片选择；需匹配 USB_SERIAL 模块与 Android 访问权限 |
| USB 有线网卡 | `USB_RTL8152` `USB_NET_AX88179_178A` | m / m | 核实模块 | 插拔测试、 DHCP、休眠重连；不能仅凭 m 判断可用 |
| 网络共享 USB | `USBIP_CORE` | n | 实验 | 需要对端软件和可信传输，不常驻开放服务 |

## 诊断与安全

| 功能 | 配置 | 状态 | 建议 | 价值和验证 |
|---|---|---|---|---|
| 崩溃留痕 | `PSTORE` `PSTORE_RAM` `PSTORE_CONSOLE` | y / y / y | 先测 | 检查设备树保留区和上次启动记录可见性；仅本地脱敏摘要 |
| 事件直方图 | `FTRACE` `HIST_TRIGGERS` | y / y | 先测 | 按需汇总延迟分布，测完清理，避免持续写日志 |
| BPF 与类型信息 | `BPF_LSM` `DEBUG_INFO_BTF` `BPF_SYSCALL` | y / y / y | 复用 | 核对运行时 LSM、BTF 和合法程序实际加载结果 |
| 调度噪声与计时延迟 | `OSNOISE_TRACER` `TIMERLAT_TRACER` | n / n | 本批日用配置，默认不运行 | 已加入 `memory-diagnostics.config`；启用测量线程会改变待机行为，必须限时 |
| 应用自限沙箱 | `SECURITY_LANDLOCK` | n | 选装 | 应用主动采用文件访问限制；以本树 ABI 为准，不替代 SELinux |
| 文件真实性与存储加密 | `FS_VERITY` `FS_ENCRYPTION` `DM_VERITY` | y / y / y | 复用 | 保持现有安全链；编入并不说明所有文件都已启用 |

## 上游资料（新版本文档仅供理解机制，支持情况以本树为准）

[Android 游戏模式](https://source.android.com/docs/core/perf/boost?hl=zh-cn) · [Perfetto 帧轨迹](https://perfetto.dev/docs/data-sources/frametimeline) · [uclamp](https://docs.kernel.org/scheduler/sched-util-clamp.html) · [GKI 稳定 KMI](https://source.android.com/docs/core/architecture/kernel/stable-kmi)

[ZRAM](https://docs.kernel.org/admin-guide/blockdev/zram.html) · [KSM](https://docs.kernel.org/admin-guide/mm/ksm.html) · [DAMON 回收](https://docs.kernel.org/admin-guide/mm/damon/reclaim.html) · [cgroup v2](https://docs.kernel.org/6.5/admin-guide/cgroup-v2.html) · [KVM](https://docs.kernel.org/6.16/virt/kvm/)

[文件系统](https://docs.kernel.org/filesystems/index.html) · [CIFS](https://docs.kernel.org/admin-guide/cifs/usage.html) · [CAKE](https://manpages.debian.org/unstable/iproute2/tc-cake.8.en.html) · [MPTCP](https://docs.kernel.org/networking/mptcp.html) · [USB](https://docs.kernel.org/6.13/usb/) · [timerlat](https://docs.kernel.org/tools/rtla/rtla-timerlat-top.html) · [Landlock](https://docs.kernel.org/7.0/userspace-api/landlock.html)
