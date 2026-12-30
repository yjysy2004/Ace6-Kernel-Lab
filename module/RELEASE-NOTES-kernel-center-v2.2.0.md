# Ace6 内核功能中心 v2.2.0（KSM / ZSWAP / MPTCP 开关）

- 新增三个运行时开关（面板 + 控制台命令）：
  - `ksm on|off` → `/sys/kernel/mm/ksm/run` (1/0)
  - `zswap on|off` → `/sys/module/zswap/parameters/enabled` (Y/N)
  - `mptcp on|off` → `/proc/sys/net/mptcp/enabled` (1/0)
  写入后回读校验、保存 `*_SETTING`，`service.sh` 下次开机恢复；不可用/不可写时明确报 `*_UNAVAILABLE` / `*_FAILED`。
- 当前状态新增 KSM / ZSWAP / MPTCP；功能列表增加 roadmap 新增配置（KSM、ZSWAP、MPTCP、NFS、ISO9660、UDF、Btrfs、XFS、NBD、fanotify、CAKE、MACVLAN、IPVLAN、VXLAN、nftables、PIDs cgroup、vhost-net、virtio-net、USB/IP、CH341/CP210X/PL2303 串口、USB 串口/ACM/FTDI、Landlock、块 I/O 延迟控制）。
- 功能说明新增 MPTCP 一项（共 43 项）。
- 无运行时接口的功能（文件系统、nftables、PIDs cgroup、USB 串口等）只做编入/状态显示，不提供假开关。
- 仓库发布模拟通过后再转正式。
