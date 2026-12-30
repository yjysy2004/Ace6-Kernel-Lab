# Ace6 内核功能中心 v2.2.0（内核新选项 / 开关 / 单包绑定）

## 随内核单包
- 不再单独发布模块 ZIP；Kernel Center 与 ChargeKit 随内核 AnyKernel3 一起打包，刷内核时自动安装到 `/data/adb/modules_update`（开机状态）或 `/data/adb/modules`（恢复环境），重启后由 FinaSU/KernelSU 加载。

## 可切换开关（本模块提供）
- **BBR + FQ**：BBRv3/BBRv1 切换，关闭回 cubic / pfifo_fast。
- **CAKE 默认队列**（新增）：`cake on|off` 写 `/proc/sys/net/core/default_qdisc`（cake ↔ fq/pfifo_fast）。与 BBR+FQ 共用默认队列槽位，互斥；对之后新建接口生效。
- **NTSYNC 设备节点**：`/dev/ntsync` 创建/移除。
- **DAMON 主动回收 / 冷热排序**：sysfs 开关 + 开机恢复。
- **KSM / ZSWAP / MPTCP**：开关与开机恢复已实现，但当前内核为保原厂 ABI 未编入（见下），页面会显示未编入/不可用。

## 已编入但无模块开关（由挂载/工具/插设备使用）
- 文件系统/存储：NFS（v2/v3）、CIFS/SMB、Btrfs、XFS、ISO9660、UDF、NBD、块 I/O 延迟控制（cgroup io.latency）。
- 网络：nftables 核心 + inet/ipv4/ipv6 表（ABI 布局保护；nft 表达式下一轮补开）、MACVLAN、VXLAN、IPVLAN（仅 L2/L3；L3S 关闭）、VHOST_NET、VIRTIO_NET、USB/IP（core/vhci/host）、VETH/Bridge（stock）。
- 外设：USB 串口核心 + FTDI/CH341/CP210X/PL2303 内建，USB ACM。
- 安全：Landlock LSM（需 LSM 栈激活，可查 /sys/kernel/security/lsm）。

## 未编入（ABI 限制，均已实测）
- **KSM**：改 `struct mm_struct`（+3 字段）；**ZSWAP**：改 `struct mem_cgroup`（+zswap_max）；**MPTCP**：改 `struct proto`（+forward_alloc_get）——三项同开时 vendor ABI 从 4871/0 退化为 1727/3144。
- **FANOTIFY**：改 `struct fsnotify_group` 与 `ucounts` 枚举。
- **CGROUP_PIDS**：改 `CGROUP_SUBSYS_COUNT` → `struct css_set`/`struct cgroup` 内数组变长，引起大面积 CRC 不匹配。
- **IPVLAN L3S**：会 select `NET_L3_MASTER_DEV` 改 `net_device`/`netns_ipv4`；保留 L2/L3，宿主机 conntrack/NAT 场景改用 veth+bridge。
- nftables 附加表达式（ct/nat/log/limit/reject/compat 等）、flow offload、netdev 族、FIB、SYNPROXY：待后续轮次验证后补开。

## 说明
- KSM/ZSWAP/MPTCP 在此内核上不编入，模块中对应开关不会生效（显示未编入/不可用）。
- 本版本只在离线 ABI/配置/测试验证；真机刷入、Wi-Fi/基带/充电/存储与 nft/ipvlan/cake 实际使用尚未实测。
