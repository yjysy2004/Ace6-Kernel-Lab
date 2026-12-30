# Ace 6 · uwuAOSP 6.6.142 FinaSU v0.7（内核+模块单包）

**预发布。** 只替换当前活动槽 boot 内核，不改 vendor_boot/vendor_dlkm/dtbo/vbmeta；刷前备份 boot。

- 内核：uwuAOSP 6.6.142（`6.6.142-android15-8-4k-uwu`）；FinaSU 升级到 **v2.2.3**（33475 / UAPI 7 / 提交 b044a462），SUSFS 2.4.0 Inline；HMBIRD 仅 3 个兼容导出。
- FinaSU v2.2.3：管理器新增高级安装选项、自动安全模式、NoMount v2.4.1；上游修复 #128（`CONFIG_KSU_SUSFS_SUS_PATH=y` 时不再编译独立 path hide），仓库已删除 `finasu-compat.patch`，构建不再应用。
- 新增编入：NFS、ISO9660、UDF、Btrfs、XFS、NBD、CAKE、MACVLAN、VXLAN、nftables 核心 + inet/ipv4/ipv6（ABI 布局保护）+ ct/nat/masq/redir/log/limit/reject/compat/hash/socket/tproxy/xfrm/osf/quota/queue/numgen/connlimit/tunnel 表达式、IPVLAN（仅 L2/L3，L3S 关闭）、VETH/BRIDGE、vhost-net、virtio-net、USB/IP（core/vhci/host）、CH341/CP210X/PL2303/USB 串口/ACM/FTDI 内建、Landlock、块 I/O 延迟控制。
- 未编入（ABI）：KSM、ZSWAP、MPTCP、fanotify、CGROUP_PIDS；nft 的 flow offload/netdev/ARP/bridge/FIB/SYNPROXY 暂未开。
- 随内核单包附带模块：`ace6_kernel_center`（Kernel Center **v2.2.2**，含 `scripts/veth-bridge.sh` 与自带 nft 1.0.9 用户态 `bin/nft`）与 `ace6_charge_kit`（ChargeKit v1.1.19-ace6.30）；刷入自动安装到 `/data/adb/modules_update`（开机状态）或 `/data/adb/modules`（恢复环境）。
- 修复：FinaSU 的 AnyKernel3 校验拒绝包内 `module.prop`；本包随包模块的 `module.prop` 以 `module.prop.bundled` 存放，安装钩子会还原为 `module.prop`。
- ABI：vendor 991 个模块、4871 个导入符号 CRC 匹配 4871 / 不匹配 0 / 707 由其他 vendor 模块提供 / 0 未知缺失。
- 旧版本 v0.3/v0.4/v0.5/v0.6 已清理；正式 Latest R2 v1.0.2 未动。真机尚未验收。
