# Ace6 内核功能中心 v2.2.0（新增内核配置与开关）

- 新增 KSM / ZSWAP / MPTCP 三个运行时开关（写 `/sys/kernel/mm/ksm/run`、`/sys/module/zswap/parameters/enabled`、`/proc/sys/net/mptcp/enabled`，回读、保存、开机恢复）。
  **注意：这三个会改变 `struct mm_struct` / `struct mem_cgroup` / `struct sock` 布局，导致 3000+ 个原厂模块符号 CRC 不匹配；当前内核构建为保原厂 ABI 未编入它们，页面会显示未编入/不可用。**
- 其余新增配置已随内核编入并显示：NFS、ISO9660、UDF、Btrfs、XFS、NBD、CAKE 队列、MACVLAN、VXLAN、vhost-net、virtio-net、USB/IP（core/vhci/host）、CH341/CP210X/PL2303 串口、USB 串口/ACM/FTDI 内建、Landlock、块 I/O 延迟控制。
- nftables（inet/ipv4/ipv6）与 IPVLAN（L2/L3，L3S 关闭）通过 ABI 布局保护保留：nftables 的 pernet 字段后移到 `struct net` 末尾并隐藏于 genksyms，IPVLAN_L3S 不再 select `NET_L3_MASTER_DEV`。
- PIDs cgroup、fanotify 未编入（CGROUP_PIDS 会改变 css_set/cgroup 布局，fanotify 会改 fsnotify_group/ucounts 枚举）（会改 `fsnotify_group` 与 `ucounts` 枚举，破坏原厂 ABI）。
- 随内核 AK3 一起打包发布，不再单独发模块 ZIP。
- 仓库发布模拟通过后再转正式。
