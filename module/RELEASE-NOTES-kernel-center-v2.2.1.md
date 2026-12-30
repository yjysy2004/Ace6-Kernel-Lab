# Ace6 内核功能中心 v2.2.1（veth+bridge L3S 替代 + nft 表达式）

- 新增 `scripts/veth-bridge.sh`：现成的 veth + bridge 容器网络脚本，作为 IPVLAN L3S 替代（宿主 conntrack/NAT 可用）；`up <容器PID>` / `nat on|off` / `down` / `status`，默认网桥 `br-ace6`、宿主 192.168.66.1/24、容器 192.168.66.2/24。
- Kernel Center 说明（guide 58 项）与 README 写明 veth+bridge 作为 L3S 替代的用法；IPVLAN 保留 L2/L3。
- 模块自带 nft 1.0.9 用户态（`bin/nft` + `lib/` musl 运行库，Alpine 3.20 aarch64 原包；见 `NOTICE-nftables.txt`），可直接 `/data/adb/modules/ace6_kernel_center/bin/nft` 使用。
- nftables 常用表达式随内核编入：ct/nat/masq/redir/log/limit/reject/compat/hash/socket/tproxy/xfrm/osf/quota/queue/numgen/connlimit/tunnel；未开 flow offload、netdev/ARP/bridge 族、FIB、SYNPROXY。模块内已带 nft，无需另装。
- 随内核 AK3 单包发布（KC + ChargeKit），不再单独发模块包。
