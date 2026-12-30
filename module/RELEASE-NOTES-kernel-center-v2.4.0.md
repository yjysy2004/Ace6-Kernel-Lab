# Ace6 内核功能中心 v2.4.0

- 低延迟优先支持**按应用 UID**：WebUI「优先应用（按 UID）」填包名（逗号分隔），读取 `/data/system/packages.list` 解析 UID，nft `meta skuid` 给这些应用标 EF（优先于 UDP 端口规则）；保存时若低延迟优先已开启会重建规则。真机验证 `com.tencent.mm,com.tencent.tmgp.sgame` → UID 10500/10471 规则生成正确。
- 新增只读**网络诊断**面板：tc 队列（wlan0/rmnet）、ip 地址/路由、ss 摘要、nft 表与 `ace6_prio` 规则、弱网 sysctl、设备节点（ntsync/kvm/tun/fuse/ttyUSB/ttyACM）、binfmt_misc、可挂载文件系统。
- 新增 `scripts/mount-share.sh` 挂载助手：SMB/NFS/ISO（losetup+iso9660）/Btrfs/XFS/ext4/exfat/ntfs3、umount、list；密码用 `SMB_PASS` 环境变量；需 root，SELinux/ROM 可能拒绝（看 dmesg）；未做真机远端挂载测试。
- 每个功能说明（guide 60 项）都追加“推荐工具/接入”，比如 nft 用模块自带二进制、SMB/NFS 用 mount-share.sh 或 MiXplorer、USB 串口用 Serial USB Terminal、binfmt_misc 用 Box64/QEMU、NBD 需自备 nbd-client 等；README 同步生成完整表格。
- 包含 v2.3.0 的低延迟优先/弱网优化、v2.2.7 权限修复、v2.2.6 BBR+CAKE、v2.2.5 状态修复。
- 与内核仍同页分开发布（AK3 不内嵌模块）。
