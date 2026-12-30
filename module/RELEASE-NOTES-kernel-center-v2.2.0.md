# Ace6 内核功能中心 v2.2.0（新增内核配置与开关）

- 新增 KSM / ZSWAP / MPTCP 三个运行时开关（写 `/sys/kernel/mm/ksm/run`、`/sys/module/zswap/parameters/enabled`、`/proc/sys/net/mptcp/enabled`，回读、保存、开机恢复）。
  **注意：这三个会改变 `struct mm_struct` / `struct mem_cgroup` / `struct sock` 布局，导致 3000+ 个原厂模块符号 CRC 不匹配；当前内核构建为保原厂 ABI 未编入它们，页面会显示未编入/不可用。**
- 其余新增配置已随内核编入并显示：NFS、ISO9660、UDF、Btrfs、XFS、NBD、fanotify、CAKE 队列、MACVLAN、IPVLAN、VXLAN、nftables（inet/ipv4/ipv6）、PIDs cgroup、vhost-net、virtio-net、USB/IP（core/vhci/host）、CH341/CP210X/PL2303 串口、USB 串口/ACM/FTDI 内建、Landlock、块 I/O 延迟控制。
- 随内核 AK3 一起打包发布，不再单独发模块 ZIP。
- 仓库发布模拟通过后再转正式。
