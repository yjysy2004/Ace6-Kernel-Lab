# Kernel Center v2.6.0

对齐 R2/uwu P0 内核功能（仅模块配套，不修改内核、P1、ABI 排除项或充电驱动）：

- 功能清单/配置徽标新增：NFS_V4/4.1/4.2、NTFS3/Btrfs/XFS POSIX ACL、NFT_XFRM、NFT_DUP_IPV4/6、NFT_FIB_IPV4/6、NF_TABLES_NETDEV、NF_TABLES_ARP、NET_CLS_FLOWER、NET_ACT_CTINFO/TUNNEL_KEY/VLAN、NET_SCH_PIE/ETS。
- `mount-share.sh`：新增 `nfs4`（默认 vers=4.2，`NFS_VERS=4.1` 切 4.1，`NFS4_OPTS`/位置参数可覆盖）；`fs` 增加 `ACL=1` 追加 `acl` 选项；不改变已有 NFSv3/SMB 默认行为。
- `control.sh` 新增只读/打印命令：`nft_template ingress|arp|fib`、`tc_template`、`tools`（nbd-client/usbip/mount.nfs4/setfacl/tc/nft 探测）；不自动应用规则、不触碰 Android netd/厂商队列。
- README 与功能说明同步 P0 状态；P1（NF_TABLES_BRIDGE/NFT_FLOW_OFFLOAD/NFT_SYNPROXY）仍为独立实验，不在日用模块中声称可用。
- 测试：`validate.py`、`test-console.js`（指南 66 项）、构建 ZIP。
- 真机未验证；mount/nft/tc 需 root 与内核实际支持，SELinux 可能拒绝。
