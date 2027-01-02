(function () {
  'use strict';

  var MODULE_DIR = '/data/adb/modules/ace6_kernel_center';
  var CONTROL = 'sh ' + MODULE_DIR + '/scripts/control.sh';
  var unavailable = !window.ksu || typeof window.ksu.exec !== 'function';
  var busy = false;
  function firstLine(out) { return String(out || '').trim().split(/\r?\n/)[0].trim(); }

  var config = Object.create(null), limit = 80;
  var features = {
    KSU: 'KernelSU / FinaSU 驱动', KSU_SUSFS: 'SUSFS', BPF_LSM: 'BPF LSM', DEBUG_INFO_BTF: 'BTF',
    BPF_SYSCALL: 'BPF 系统调用', BPF_JIT: 'BPF JIT', SECURITY_SELINUX: 'SELinux',
    NTSYNC: 'NTSYNC', TCP_CONG_BBR3: 'BBRv3', TCP_CONG_BBR: 'BBRv1', NET_SCH_FQ: 'FQ', WIREGUARD: 'WireGuard',
    NTFS3_FS: 'NTFS3', SQUASHFS: 'SquashFS', CIFS: 'SMB / CIFS', OVERLAY_FS: 'OverlayFS',
    USER_NS: '用户命名空间', PID_NS: '容器 PID 隔离', IPC_NS: '容器 IPC 隔离', VETH: '虚拟网卡',
    TMPFS_POSIX_ACL: 'tmpfs ACL', TMPFS_XATTR: 'tmpfs 扩展属性', NETFILTER_XT_MATCH_RECENT: 'Netfilter recent',
    NETFILTER_XT_TARGET_LOG: 'Netfilter LOG', ZRAM: 'ZRAM', LRU_GEN: 'MGLRU', KVM: 'KVM',
    BINFMT_MISC: 'binfmt_misc', USB_GADGET: 'USB Gadget', HMBIRD_SCHED: 'HMBIRD 调度',
    KSM: 'KSM', ZSWAP: 'ZSWAP', MPTCP: 'MPTCP', BLK_CGROUP_IOLATENCY: '块 I/O 延迟控制',
    NFS_FS: 'NFS 客户端', NFS_V4: 'NFSv4', NFS_V4_1: 'NFSv4.1', NFS_V4_2: 'NFSv4.2',
    NTFS3_FS_POSIX_ACL: 'NTFS3 ACL', BTRFS_FS_POSIX_ACL: 'Btrfs ACL', XFS_POSIX_ACL: 'XFS ACL',
    NFT_XFRM: 'nft XFRM', NFT_DUP_IPV4: 'nft DUP IPv4', NFT_DUP_IPV6: 'nft DUP IPv6',
    NFT_FIB_IPV4: 'nft FIB IPv4', NFT_FIB_IPV6: 'nft FIB IPv6', NF_TABLES_NETDEV: 'nft netdev', NF_TABLES_ARP: 'nft ARP',
    NET_CLS_FLOWER: 'tc flower', NET_ACT_CTINFO: 'tc CTINFO', NET_ACT_TUNNEL_KEY: 'tc tunnel_key',
    NET_ACT_VLAN: 'tc VLAN', NET_SCH_PIE: 'PIE 队列', NET_SCH_ETS: 'ETS 队列',
    ISO9660_FS: 'ISO9660', UDF_FS: 'UDF', BTRFS_FS: 'Btrfs', XFS_FS: 'XFS',
    BLK_DEV_NBD: '网络块设备 NBD', FANOTIFY: 'fanotify', NET_SCH_CAKE: 'CAKE 队列',
    MACVLAN: 'MACVLAN', IPVLAN: 'IPVLAN', VXLAN: 'VXLAN', NF_TABLES: 'nftables',
    CGROUP_PIDS: 'PIDs cgroup', VHOST_NET: 'vhost-net', VIRTIO_NET: 'virtio-net',
    USBIP_CORE: 'USB/IP', USB_SERIAL_CH341: 'CH341 串口', USB_SERIAL_CP210X: 'CP210X 串口',
    USB_SERIAL_PL2303: 'PL2303 串口', USB_SERIAL: 'USB 串口', USB_ACM: 'USB ACM', USB_SERIAL_FTDI_SIO: 'FTDI 串口',
    SECURITY_LANDLOCK: 'Landlock LSM', NF_TABLES_INET: 'nftables inet', NF_TABLES_IPV4: 'nftables ipv4', NF_TABLES_IPV6: 'nftables ipv6', BRIDGE: 'Bridge', USBIP_VHCI_HCD: 'USB/IP vhci', USBIP_HOST: 'USB/IP host'
  };
  var guideGroups = [
    ['游戏与调度', [
      ['风驰 HMBIRD', 'R2 已编入 / uwu 兼容导出', 'compiled', 'R2 内核编入完整 HMBIRD；uwu 6.6.142 内核只提供 3 个兼容导出给 sched-walt.ko，不含调度器和 boost 行为。心跳每秒检查、2.5 秒无响应则退出；关闭检查后不再保留心跳定时器，空闲停 tick 会取消影子计时器。'],
      ['高精度影子 tick', '已编入', 'compiled', '风驰下按条件插入 1ms 高精度回调，在空闲或 NO_HZ 停 tick 时取消，不是把全系统 HZ 改成 1000。'],
      ['UCLAMP', '已内建', 'compiled', '向调度器提供任务的最小/最大性能需求，影响选核和调频，不是直接锁频。'],
      ['EAS / Schedutil', '已内建', 'compiled', '结合任务利用率和平台能耗模型调频。如果使用 Scene 等调度工具，其策略由外部管理，本模块不覆盖。'],
      ['Scene 调度', '外部管理', 'manager', '可选的调度工具。频率、绑核、性能和温控策略由 Scene 管理；本模块默认不抢占，需要改策略时由你在 Scene 中操作。']
    ]],
    ['内存与回收', [
      ['MGLRU', '已内建', 'compiled', '多代 LRU，按页面访问历史分级回收，减少扫描和重载；系统自动使用，本模块只读。'],
      ['ZRAM', '已支持', 'compiled', 'RAM 内压缩交换（模块或内建，以实际 config 为准）；保持现有配置，本模块不重置或切换。'],
      ['PSI', '已内建', 'compiled', 'CPU、内存和 I/O 压力等待统计，用来观察是否卡在资源等待，不等同于故障。'],
      ['DAMON 热度采样', '按需', 'runtime', '基于 VADDR 和 sysfs 的内存访问热度观察；限定进程、时间和采样频率，不是常驻服务。'],
      ['DAMON_PADDR', 'R2 构建编入', 'compiled', '物理地址访问监测基础，为主动回收和冷热排序提供数据；默认不启动采样。是否编入以实际 config 为准。'],
      ['DAMON_RECLAIM', '可切换 · 默认关闭', 'manager', '按内存压力水位和 CPU 时间预算主动回收冷页，可与 MGLRU 对照；默认关闭，控制台可开启并保存开机设置。'],
      ['DAMON_LRU_SORT', '可切换 · 默认关闭', 'manager', '按冷热访问给 LRU 排序，优先保护频繁访问的页；默认关闭，开启前先做对照测试。'],
      ['KSM', '未编入 · ABI 限制', 'absent', '合并内容相同的匿名页。R2 与 uwu 均未编入：启用 KSM 会给 struct mm_struct 加 3 个字段，导致原厂 991 个 vendor 模块的大量符号 CRC 不匹配；当前构建不编入，模块也不提供开关，仅在此说明。'],
      ['ZSWAP', '未编入 · ABI 限制', 'absent', '交换路径前端的压缩缓存。R2 与 uwu 均未编入：启用 ZSWAP 会给 struct mem_cgroup 加 zswap_max 字段并改变原厂导出 CRC；现有 ZRAM、ZRAM writeback 和厂商 hybridswap 保持原样；模块不提供开关，仅在此说明。']
    ]],
    ['性能诊断', [
      ['Perfetto / FrameTimeline', '系统用户态', 'runtime', '系统已有 /system/bin/perfetto 与内核 Ftrace 事件。需手动限时采集；帧时间还需要 SurfaceFlinger 的 FrameTimeline，内核不负责启动。'],
      ['OSNoise', 'R2 构建未编入 · 独立实验', 'absent', '观察 IRQ、软中断、线程和硬件噪声。R2 日用构建未编入：启用 OSNOISE_TRACER 会改变 trace 导出符号 CRC；UWU 以实际 config 为准，采集时必须限时。'],
      ['Timerlat', 'R2 构建未编入 · 独立实验', 'absent', '每 CPU 高精度定时器延迟测量。依赖 OSNOISE_TRACER，同样会影响 trace 符号 CRC；R2 日用构建未编入，独立实验启用时会创建实时测量线程，只能限时使用。'],
      ['Bridge 内核计数', '通用 /proc', 'runtime', '读取 /proc/stat 与 /proc/vmstat 的累计值：可运行、上下文切换、换入/换出、主缺页、OOM、回收页数。通用 /proc 计数，无内核专属接口。'],
      ['watch / status', '手动按需', 'runtime', 'watch 每 3 秒采样一次、最多 20 次，切后台立即停止；status 刷新只读取基础状态，不触发额外检查。'],
      ['KVM / Gunyah', '按构建 · 需 /dev/kvm', 'absent', 'KVM 配置因内核构建而异；即使编入，没有 /dev/kvm 也不能当作硬件加速可用；Gunyah 兼容性另项研究。']
    ]],
    ['网络与连接', [
      ['BBR + FQ', '可切换 · V3/V1 互斥', 'runtime', 'BBR 是 TCP 拥塞控制，FQ/CAKE 是队列规则：可在 BBRv3 与 BBRv1 间切换，也可在 BBR+FQ 开启后再开 CAKE，此时 cake 会直接替换 fq（BBR 保持不变）；CAKE 关闭时开启 BBR 用 fq、关闭回 cubic / pfifo_fast。CAKE 开启期间切换 BBR 不会覆盖 cake。已建立的连接不一定立刻换算法，也不保证 UDP 游戏加速。'],
      ['FQ-CoDel', '已内建', 'compiled', '公平队列加 CoDel 排队管理，用于降低拥塞延迟；不在模块中提供一键切换，是否启用看系统或手动 tc 配置。'],
      ['CAKE 队列', '已编入 · 可切换', 'compiled', '可把默认队列设为 cake（对之后新建的网络接口生效）；可单独开启（拥塞控制保持 cubic/当前值），也可在 BBR+FQ 已开启时叠加——会把 fq 替换为 cake，BBR 保持不变；关闭 CAKE 恢复 fq（BBR 开启时）或 pfifo_fast。也可手动用 tc qdisc 配置。'],
      ['nftables', '已编入 · 核心+常用表达式', 'compiled', 'nf_tables 核心 + inet/ipv4/ipv6 表（ABI 布局保护：struct net 的 nft 字段后置并隐藏于 genksyms），nftrace 沿用原厂 sk_buff.nf_trace；已编入 ct/nat/masq/redir/log/limit/reject/compat/hash/socket/tproxy/xfrm/osf/quota/queue/numgen/connlimit/tunnel；flow offload/netdev/ARP/bridge 族/FIB/SYNPROXY（P1）已合并进主线（见下方 P1 条目）。无模块开关；Android 默认没有 nft 命令，模块已自带 nft 1.0.9 用户态（`/data/adb/modules/ace6_kernel_center/bin/nft`，含 musl 运行库），可直接用它配置，或继续用 iptables。'],
      ['IPVLAN', '已编入 · 仅 L2/L3', 'compiled', '虚拟网卡驱动（类似 MACVLAN），保留 L2/L3 模式；L3S 模式关闭（会拉入 NET_L3_MASTER_DEV，改变 net_device/netns_ipv4 布局）。需要宿主机 conntrack/NAT 时改用 veth + bridge（见容器组「veth+bridge（L3S 替代）」与 veth-bridge.sh）。无模块开关，用 ip link 创建。'],
      ['MACVLAN / VXLAN', '已编入', 'compiled', 'MACVLAN 虚拟网卡与 VXLAN 隧道；用 ip link 创建，无模块开关。'],
      ['vhost-net / virtio-net', '已编入', 'compiled', '虚拟化网络后端/前端支持；供虚拟机或容器工具使用，无模块开关。'],
      ['USB/IP', '已编入', 'compiled', 'USB/IP core/vhci/host 已编入；用 usbip 工具导出/连接 USB 设备，无模块开关。'],
      ['MPTCP', '未编入 · ABI 限制', 'absent', '多路径 TCP，把一条连接分散到多条路径。当前构建为保持原厂模块 ABI 未编入（会改 struct proto）；模块不提供开关，仅在此说明。'],
      ['WireGuard / TUN', '已内建', 'compiled', '内核 WireGuard 和 TUN 设备，只有创建隧道或虚拟网卡时才参与；Android 官方客户端通常走用户态实现。'],
      ['Netfilter recent / LOG', '已内建 · 现有规则', 'compiled', '供 iptables / ip6tables 规则使用。模块只显示支持，不提供全局关闭，避免影响现有防火墙、VPN 或网络共享。'],
      ['nft 扩展（P0）', '已编入 · P0', 'compiled', '内核 P0 编入 nft XFRM、IPv4/IPv6 DUP、IPv4/IPv6 FIB、netdev 族与 ARP 族；P1 的 bridge 族/flow offload/SYNPROXY 已合并进主线，见下面三条。用模块自带 nft 手动配置，或 control.sh nft_template ingress|arp|fib|flowtable|synproxy|bridge 查看只读模板。'],
      ['nft flow offload（P1）', '已编入 · P1（需 nft 规则）', 'compiled', 'NF_FLOW_TABLE + NFT_FLOW_OFFLOAD 已编入（offload_timeout ABI guard）；需要自己写 flowtable/forward 规则，模块不自动应用；只对新建/匹配连接生效，硬件卸载取决于驱动。nft_template flowtable 查看只读模板。'],
      ['NFT_SYNPROXY（P1）', '已编入 · P1（需 nft 规则）', 'compiled', 'NFT_SYNPROXY + NETFILTER_SYNPROXY + SYN_COOKIES 已编入；用于 TCP SYN 泛洪防护，需要 nft synproxy 规则；synproxy 状态存 nf_conn KABI reserve，ACCT 保持独立；不自动启用；nft_template synproxy 查看模板。'],
      ['nft bridge 族（P1）', '已编入 · P1（需 nft 规则）', 'compiled', 'NF_TABLES_BRIDGE + NFT_BRIDGE_META 已编入（hooks_bridge 迁到 struct net 尾部 ABI guard）；可写 bridge 族规则按 MAC/VLAN/网桥过滤；BRIDGE_NETFILTER 未启用；nft_template bridge 查看模板。'],
      ['tc 分类与 QoS（P0）', '已编入 · P0', 'compiled', '编入 NET_CLS_FLOWER、NET_ACT_CTINFO/TUNNEL_KEY/VLAN、NET_SCH_PIE/ETS；模块只读展示/模板，不自动替换 wlan0/rmnet 厂商队列。用 tc 命令配置；control.sh tc_template 可查看只读模板。'],
      ['低延迟优先（DSCP）', '可切换 · 默认关闭', 'manager', '用模块自带 nft 在 output 链给 DNS 与 UDP 游戏/语音标 DSCP：DNS、常见游戏/语音端口（3074、3478-3480、4380、27015-27030）标 EF，其他非 QUIC（UDP 443/80）UDP 标 AF41；不替换 wlan0 厂商 HTB/WMM 队列。建议同时开启 CAKE（diffserv 模式）让本机队列识别优先级；对路由器/AP/运营商不保证，不能控制其他设备。'],
      ['端口转发（nft DNAT）', '可切换 · 手动', 'manager', '把本机某端口的入站 IPv4 流量 DNAT 到指定 IP:端口（如 2222 → 192.168.66.2:22）；写入独立表 inet ace6_fwd，可一键清除；只支持 IPv4，不碰厂商/netd 表。'],
      ['弱网优化', '可切换 · 默认关闭', 'manager', '信号差/丢包时设置 tcp_mtu_probing=1、tcp_syn_retries=4、tcp_retries2=12、tcp_fastopen=3、tcp_slow_start_after_idle=0，以及内核支持的 tcp_plb_*=1/2/3；关闭恢复开启前原值。只改善传输层恢复/排队，不改善射频信号，不替代 Wi-Fi 驱动/漫游/基站。']
    ]],
    ['文件系统与存储', [
      ['F2FS 压缩', '已内建', 'compiled', 'LZ4 / ZSTD 压缩支持；需要文件和挂载策略，已有数据不会因编译支持自动压缩。'],
      ['NTFS3 / exFAT', '已内建', 'compiled', '移动硬盘和 U 盘读写支持；实际挂载由 Root 工具或文件管理器完成。'],
      ['SquashFS / EROFS', '已内建', 'compiled', '只读压缩文件系统，适合镜像、容器或只读内容；不启动后台服务。'],
      ['OverlayFS', '已内建', 'compiled', '容器和分层挂载使用的联合文件系统；缺少统一的安全运行时关闭接口，模块不提供强制开关。'],
      ['EXT4 / F2FS / UFS', '已内建', 'compiled', '内置存储基础文件系统和 UFS 驱动；当前 UFS 队列为 mq-deadline，重置或切换不在本批计划内。'],
      ['NFS / CIFS', '已编入', 'compiled', 'NFS 客户端（NFSv2/v3/v4/v4.1/v4.2；v4 为 P0 新增）与 CIFS/SMB 客户端；用 mount 挂载，无模块开关。'],
      ['NFSv4 / POSIX ACL（P0）', '已编入 · P0', 'compiled', 'NFS_V4/NFS_V4_1/NFS_V4_2 与 NTFS3/Btrfs/XFS 的 POSIX ACL 编入；用 mount-share.sh nfs4（默认 vers=4.2，NFS_VERS=4.1 可切）或 fs ... 配合 ACL=1；只读默认不自动改挂载。'],
      ['Btrfs / XFS', '已编入', 'compiled', '额外本地/外置文件系统支持；用 mount 挂载，无模块开关。'],
      ['ISO9660 / UDF', '已编入', 'compiled', '光盘镜像与 UDF 介质读取；用 mount 挂载，无模块开关。'],
      ['NBD 网络块设备', '已编入', 'compiled', '网络块设备支持；用 nbd-client 接入，无模块开关。'],
      ['块 I/O 延迟控制', '已编入', 'compiled', 'cgroup v2 的 io.latency 控制器支持；通过 cgroup 文件按设备设置，无模块开关。']
    ]],
    ['容器、虚拟化与兼容', [
      ['Droidspaces', '已支持', 'runtime', 'Android 上的 Linux 容器，需要 Droidspaces 模块和 rootfs；控制台只检查安装目录，不负责启动或停止容器。'],
      ['命名空间 / VETH / Bridge', '已内建', 'compiled', 'PID、用户、网络等隔离和虚拟网络，容器运行时按需使用；本模块不全局关闭。原厂已内建 VETH/BRIDGE，作为 IPVLAN L3S 的替代，配合模块自带 veth-bridge.sh 使用。'],
      ['veth+bridge（L3S 替代）', '已内建 · 现成脚本', 'compiled', 'IPVLAN L3S 已关闭；需要宿主机 conntrack/NAT 的容器场景改用 veth + bridge（原厂 VETH/BRIDGE 已内建）。模块自带脚本：sh /data/adb/modules/ace6_kernel_center/scripts/veth-bridge.sh up <容器PID>（默认网桥 br-ace6，宿主 192.168.66.1/24，容器 192.168.66.2/24；多容器可传不同容器 IP），需要外网再 nat on；用 down/nat off 清理。脚本未实机验证，先确认容器 PID 与路由。'],
      ['容器 NAT（nft）', '可切换 · 默认关闭', 'manager', '用 nft 为 br-ace6 网段 192.168.66.0/24 做 MASQUERADE 与 FORWARD 放行，替代 veth-bridge.sh 的 iptables NAT；与 veth-bridge.sh nat on 不要同时开。固定网桥/suplent，不触碰 Android netd 表。'],
      ['PIDs cgroup', '未编入 · ABI 限制', 'absent', '限制 cgroup 内进程数量。当前未编入：开启会给 CGROUP_SUBSYS_COUNT 加一个控制器，使 struct css_set / struct cgroup 内数组变长，导致 vendor 模块 CRC 大面积不匹配。'],
      ['BINFMT_MISC', '已内建', 'compiled', '注册跨架构解释器，让 ARM64 内核运行其他架构程序；仍需用户态 QEMU、Box64 等解释器。'],
      ['binfmt_misc 注册助手', '可切换 · 手动', 'manager', '用固定 x86_64 ELF 魔数注册 QEMU x86_64 或 Box64 解释器（BINFMT_MISC 已编入）；解释器路径需可执行（如 Termux 的 qemu-x86_64/box64）；重启后由 service.sh 重新注册，错误路径会阻止 x86_64 ELF 运行（重启可清除）。'],
      ['NTSYNC 设备节点', '可切换 · 默认关闭', 'manager', '为 Wine / Proton 的 NTSYNC 后端创建或删除 /dev/ntsync。驱动仍在内核中，SELinux 仍可能阻止应用访问。'],
      ['KVM', '按构建 · 需 /dev/kvm', 'absent', '内核含 CONFIG_KVM 时也只代表编译支持；没有可用 /dev/kvm 时不能判断 QEMU 硬件加速已就绪。']
    ]],
    ['USB、音频与外设', [
      ['USB Gadget', '已内建', 'compiled', '手机作为 USB 摄像头、键鼠、镜像盘、MIDI、音频或 USB 网络设备；还需要 Android USB 服务或 gadget 配置启用对应功能。'],
      ['USB 主机视频 / 音频', '已内建', 'compiled', '连接外接 UVC 摄像头、USB 声卡或解码器；这与手机作为 USB 设备是两个方向。'],
      ['游戏手柄 HID', '已内建', 'compiled', 'PlayStation、Xbox、Switch、Steam 手柄支持；实际按键映射和震动取决于型号及 Android 输入栈。'],
      ['USB 串口 / CH341 / CP210X / PL2303', '已编入', 'compiled', 'USB 串口核心、FTDI、CH341、CP210X、PL2303 与 USB ACM 均内建；插入对应设备即用，无模块开关。']
    ]],
    ['安全、Root 与系统', [
      ['FinaSU / SUSFS', '外部管理', 'manager', 'Root、模块、SUSFS 等由 FinaSU 管理器管理；本模块不重复接管，也不提供关闭 SUSFS 的按钮。'],
      ['SELinux', '保持启用', 'compiled', 'Android 强制访问控制，不提供关闭开关；应用访问设备节点仍受策略限制。'],
      ['BPF LSM / BTF', '已内建', 'compiled', '内核 BPF 安全钩子与类型信息；是否实际启用取决于程序加载和运行时状态。'],
      ['FS-verity / 存储加密', '保持启用', 'compiled', '文件真实性与存储加密相关支持，保留现有安全链，不通过本模块关闭。'],
      ['Landlock LSM', '已编入 · 需 LSM 激活', 'compiled', 'Landlock 沙箱 LSM 已编入；是否在 LSM 栈中取决于启动参数/默认 LSM（可查 /sys/kernel/security/lsm），无模块开关。'],
      ['fanotify', '未编入 · ABI 限制', 'absent', '文件系统事件通知与权限拦截接口。当前未编入：会撑大 fsnotify_group 私有 union 并给 ucounts 枚举加项，破坏原厂模块 ABI；普通用户一般用 inotify。']
    ]]
  ];

  var guideTools = {
    '风驰 HMBIRD': "无需 App；Scene 等调度工具可看负载（sched-walt.ko 由原厂/系统加载）",
    '高精度影子 tick': "无需 App（风驰内核自动）",
    'UCLAMP': "无需 App（调度器自动）",
    'EAS / Schedutil': "无需 App；Scene/系统性能模式可干预调频",
    'Scene 调度': "Scene（第三方调度 App）",
    'MGLRU': "无需 App（内核自动）；可看 /sys/kernel/mm/lru_gen/enabled",
    'ZRAM': "无需 App；可看 /proc/swaps、/sys/block/zram0",
    'PSI': "无需 App；读 /proc/pressure/*",
    'DAMON 热度采样': "无需 App；DAMON sysfs/自备 damon 工具",
    'DAMON_PADDR': "无需 App（DAMON 基础）",
    'DAMON_RECLAIM': "模块开关（性能与同步开关）",
    'DAMON_LRU_SORT': "模块开关（性能与同步开关）",
    'KSM': "未编入、无开关；无需 App",
    'ZSWAP': "未编入、无开关；无需 App",
    'Perfetto / FrameTimeline': "perfetto 命令行 + Perfetto App / Android Studio Profiler",
    'OSNoise': "trace-cmd / ftrace（需自备；本构建未编入）",
    'Timerlat': "trace-cmd / ftrace（需自备；本构建未编入）",
    'Bridge 内核计数': "模块「内核计数」面板",
    'watch / status': "模块 WebUI / 控制台",
    'KVM / Gunyah': "QEMU（Termux 等）需 /dev/kvm；模块只读状态",
    'BBR + FQ': "模块开关；测速用 Speedtest/云测速；排查看模块「网络诊断」",
    'FQ-CoDel': "`tc qdisc` 手动；模块「网络诊断」可看当前队列",
    'CAKE 队列': "模块开关（可配合 BBR）；网络诊断看 qdisc；进阶用 `tc qdisc`（不默认改 wlan0）",
    'nftables': "模块自带 nft：/data/adb/modules/ace6_kernel_center/bin/nft（Android 无内置 nft）",
    'IPVLAN': "`ip link add ... type ipvlan`（iproute2）；容器用 Droidspaces",
    'MACVLAN / VXLAN': "`ip link add ... type macvlan|vxlan`（ip 命令）",
    'vhost-net / virtio-net': "QEMU/虚拟机工具（如 Termux QEMU）",
    'USB/IP': "电脑端 usbip 工具；Android 无内置 usbip 命令",
    'MPTCP': "未编入、无开关；无需 App",
    'WireGuard / TUN': "WireGuard 官方 App / 第三方 VPN",
    'Netfilter recent / LOG': "iptables/ip6tables + dmesg/logcat 查看日志",
    '低延迟优先（DSCP）': "模块开关（自带 nft）+ 建议开 CAKE；网络诊断看规则",
    '弱网优化': "模块开关；网络诊断或 cat /proc/sys/net/ipv4/tcp_* 查看",
    'F2FS 压缩': "无需 App；由系统/文件属性与挂载策略管理",
    'NTFS3 / exFAT': "系统文件管理器 / MiXplorer / Solid Explorer；或模块 mount-share.sh",
    'SquashFS / EROFS': "只读挂载（mount）；镜像工具",
    'OverlayFS': "容器运行时 / Droidspaces",
    'EXT4 / F2FS / UFS': "系统自身；无需 App",
    'NFS / CIFS': "模块 mount-share.sh；MiXplorer / Solid Explorer / Termux",
    'NFSv4 / POSIX ACL（P0）': "模块 mount-share.sh nfs4 / fs（ACL=1）；Android 无 setfacl 时由内核/文件系统处理",
    'nft 扩展（P0）': "模块自带 nft；control.sh nft_template ingress|arp|fib 查看模板",
    'tc 分类与 QoS（P0）': "tc 命令手动配置；control.sh tc_template 查看模板",
    'Btrfs / XFS': "模块 mount-share.sh fs；Android 无 btrfs-progs/xfsprogs",
    'ISO9660 / UDF': "模块 mount-share.sh iso 或 fs；MiXplorer / Solid Explorer",
    'NBD 网络块设备': "nbd-client（Android 未内置；需 Termux/静态二进制）",
    '块 I/O 延迟控制': "cgroup v2 io.latency（容器/脚本设置）",
    'Droidspaces': "Droidspaces App",
    '命名空间 / VETH / Bridge': "Droidspaces；ip 命令",
    'veth+bridge（L3S 替代）': "模块 scripts/veth-bridge.sh",
    '容器 NAT（nft）': "模块开关（nft 表 inet ace6_nat）+ veth-bridge.sh；不要与 veth-bridge.sh nat on 同时用",
    '端口转发（nft DNAT）': "网络页「端口转发（DNAT，IPv4）」卡片（独立表 inet ace6_fwd；与 IP 转发 owner 共享）",
    'PIDs cgroup': "未编入、无开关；无需 App",
    'BINFMT_MISC': "Box64 / QEMU user（如 Termux 安装）+ binfmt_misc 注册；模块诊断可看",
    'binfmt_misc 注册助手': "内核能力页「binfmt_misc 注册」卡片；解释器用 Termux 的 qemu-x86_64 / box64",
    'NTSYNC 设备节点': "模块开关；Wine/Proton 类前端（如 Winlator/GameHub）",
    'KVM': "QEMU（Termux 等）；无 /dev/kvm 则不可用",
    'USB Gadget': "Android USB 网络共享/文件传输或 gadget 配置工具",
    'USB 主机视频 / 音频': "外接 UVC 摄像头/USB 声卡 + 支持该设备的 App",
    '游戏手柄 HID': "手柄直连，Android 输入栈",
    'USB 串口 / CH341 / CP210X / PL2303': "Serial USB Terminal / USB Serial Terminal / Termux + screen",
    'FinaSU / SUSFS': "FinaSU 管理器",
    'SELinux': "系统；无模块开关",
    'BPF LSM / BTF': "bpftool（自备）/ Perfetto；模块诊断只看 BTF",
    'FS-verity / 存储加密': "系统设置；无需 App",
    'Landlock LSM': "应用沙箱/系统；无模块开关",
    'fanotify': "未编入、无开关；普通应用用 inotify",
  };

  function searchConfig() {
    var q = $('search').value.trim().toUpperCase(), filter = $('filter').value;
    var rows = Object.keys(config).filter(function (k) {
      var v = config[k], kind = /^[ymn]$/.test(v) ? v : 'param';
      return (!filter || filter === kind) && ('CONFIG_' + k + '=' + v).toUpperCase().includes(q);
    });
    setText('matches', '匹配 ' + rows.length + ' 项');
    setText('results', rows.slice(0, limit).map(function (k) { return 'CONFIG_' + k + '=' + config[k]; }).join('\n') || '没有可显示的配置');
    $('more').hidden = rows.length <= limit;
  }

  function snapshot(text) {
    config = Object.create(null);
    var data = parseStatus(text);
    if (data.SNAPSHOT_END !== 'yes') data = {};
    if (data.IKCFG_DONE === 'yes') text.split(/\r?\n/).forEach(function (line) {
      var m = line.match(/^CONFIG_([A-Za-z0-9_]+)=(.*)$/);
      if (m) config[m[1]] = m[2];
      m = line.match(/^# CONFIG_([A-Za-z0-9_]+) is not set$/);
      if (m) config[m[1]] = 'n';
    });
    var n = Object.keys(config).length;
    setText('configCount', n ? '全部配置 · ' + n + ' 项 · 搜索与筛选' : '配置不可读或不完整 · 编译状态未知');
    setText('health', '运行秒数：' + (data.UPTIME_SEC || '未知') + '\n可用内存 MiB：' + (data.MEMAVAILABLE || '未知') +
      '\n交换空间剩余 / 总量 MiB：' + (data.SWAPFREE || '?') + ' / ' + (data.SWAPTOTAL || '?') +
      '\n内存压力 some (%)：' + (data.PRESSURE || '未知') + '\nOOM 终止计数：' + (data.OOM_KILLS || '未知'));
    var activeLsm = data.ACTIVE_LSM || '';
    var defaultLsm = config.LSM ? String(config.LSM).replace(/^"|"$/g, '') : '';
    var lsm = activeLsm || defaultLsm;
    var lsmList = lsm ? lsm.split(',').map(function (x) { return x.trim(); }) : [];
    var bpfs = lsmList.indexOf('bpf') >= 0;
    var landlock = lsmList.indexOf('landlock') >= 0;
    setText('evidence',
      'BPF LSM：' + (!lsm ? '运行状态未知' : bpfs ? (activeLsm ? '已激活' : '配置包含 bpf（活动列表未读取）') : (activeLsm ? '未列入活动列表' : '配置未包含 bpf')) +
      '\nLandlock：' + (activeLsm ? (landlock ? '已激活' : '未列入活动列表') : (config.SECURITY_LANDLOCK === 'y' ? '配置已编入（活动列表未读取）' : '未编入')) +
      '\n' + (activeLsm ? '活动 LSM：' : '默认 LSM（CONFIG_LSM，活动列表未读取）：') + (lsm || '未知') +
      '\nBTF：' + (Number(data.BTF_BYTES) > 0 ? data.BTF_BYTES + ' 字节可见' : '未知') +
      '\n可用 TCP 算法：' + (data.TCP_AVAILABLE || '未知'));
    setText('drivers', '已注册文件系统：' + (data.FILESYSTEMS || '未知') + '。已加载模块 ' + (data.LOADED_COUNT || '?') + ' 个（仅列前 80）：' + (data.LOADED || '未读到记录'));
    limit = 80;
    searchConfig();
    renderFeatures();
    renderGuide();
  }

  function $(id) {
    return document.getElementById(id);
  }

  function setText(id, text) {
    var node = $(id);
    if (node) node.textContent = text || '—';
  }

  function toast(message) {
    if (window.ksu && typeof window.ksu.toast === 'function') {
      window.ksu.toast(message);
    } else {
      window.alert(message);
    }
  }

  function run(command) {
    if (unavailable) throw new Error('请从 FinaSU 管理器打开本模块的 WebUI');
    var result = window.ksu.exec(command);
    return result === null || result === undefined ? '' : String(result);
  }

  function decodeFrame(frame) {
    var bytes = Uint8Array.from(atob(frame), function (c) { return c.charCodeAt(0); });
    return new TextDecoder().decode(bytes);
  }

  // FinaSU 2.3.0 的 ksu.exec 对多行输出只回最后一行；所有控制命令都用 base64 单行协议，
  // 这样不管管理器返回完整输出还是最后一行，都能拿到 control.sh 的完整结果。
  function runControl(command) {
    var frame = run(command + " | base64 | tr -d '\\r\\n'").trim();
    if (!frame) return '';
    try { return decodeFrame(frame); }
    catch (e) { throw new Error('控制输出解码失败：' + frame.slice(0, 80)); }
  }

  function hasLine(out, expected) {
    return String(out || '').split(/\r?\n/).some(function (line) { return line.trim() === expected; });
  }

  function conciseError(out) {
    var s = String(out || '');
    var m = s.match(/^MESSAGE=(.*)$/m);
    if (m && m[1].trim()) return m[1].trim();
    m = s.match(/^ERROR_CODE=(.*)$/m);
    if (m && m[1].trim() && m[1].trim() !== 'none') return m[1].trim();
    return firstLine(s) || '未收到确认';
  }

  // fastCmd may return only the final line. Frame read-only replies on one line.
  function readState(action) {
    if (!['status', 'snapshot', 'metrics', 'usage', 'bridge', 'netdiag', 'who', 'modules', 'mounts', 'bpf', 'perapp', 'attribution'].includes(action) && !/^pid [1-9][0-9]{0,6}$/.test(action)) throw new Error('未知查询');
    var frame = run(CONTROL + ' ' + action + " | base64 | tr -d '\\r\\n'").trim();
    if (!frame) throw new Error('未收到数据');
    var text = decodeFrame(frame);
    var end = {status:'STATUS_END=yes', metrics:'SAMPLE_END=yes', snapshot:'SNAPSHOT_END=yes', bridge:'BRIDGE_END=1', netdiag:'NETDIAG_END=yes'}[action] || 'REPORT_END=yes';
    if (!text.trimEnd().split('\n').pop().startsWith(end)) throw new Error('响应不完整');
    return text;
  }

  var timer, previous, remaining, historyLines = [];
  function log(message) {
    historyLines.push(new Date().toLocaleTimeString() + '  ' + message);
    historyLines = historyLines.slice(-60);
    var node = $('history');
    node.textContent = historyLines.join('\n');
    node.scrollTop = node.scrollHeight;
  }

  function stop() {
    clearInterval(timer);
    if (timer) log('监测结束');
    timer = previous = null;
  }

  function sample() {
    if (!timer || document.hidden) return stop();
    try {
      var m = parseStatus(readState('metrics'));
      var delta = previous && m.CPU_TICKS - previous.CPU_TICKS;
      var usage = delta > 0 ? 100 * (1 - (m.IDLE_TICKS - previous.IDLE_TICKS) / delta) : NaN;
      log('CPU ' + (usage >= 0 && usage <= 100 ? usage.toFixed(1) + '%' : '—') +
          ' · 可用 ' + (m.MEMAVAILABLE || '?') + ' MiB · OOM ' + (m.OOM_KILLS || '?'));
      previous = m;
      if (timer && --remaining <= 0) stop();
    } catch (err) { log(err.message); stop(); }
  }

  function netdiag() {
    var text;
    try { text = readState('netdiag').trimEnd(); }
    catch (err) { text = '诊断不可用：' + err.message; }
    setText('netReport', text);
    return text;
  }

  function attribution() {
    var text;
    try { text = readState('attribution').trimEnd(); }
    catch (err) { text = '归因不可用：' + err.message; }
    setText('attributionReport', text);
    return text;
  }

  function evidence(action) {
    var key = action === 'bridge' ? 'bridgeReport' : 'useReport';
    var text;
    try {
      text = readState(action);
      if (action === 'bridge') {
        var b = parseStatus(text);
        if (b.BRIDGE_ABI !== '1' || !['RUNNABLE','SWITCHES','SWAP_IN','SWAP_OUT','MAJOR_FAULTS','OOM_EVENTS','RECLAIMED'].every(function(k){return /^\d+$/.test(b[k]);})) throw new Error('协议不匹配');
        text = 'Bridge v1 · 已响应\n可运行任务 ' + b.RUNNABLE + ' · 上下文切换 ' + b.SWITCHES + '\n换入 / 换出页 ' + b.SWAP_IN + ' / ' + b.SWAP_OUT + '\n主缺页 ' + b.MAJOR_FAULTS + ' · OOM ' + b.OOM_EVENTS + '\n直接回收 + kswapd 页数 ' + b.RECLAIMED;
      } else text = text.trimEnd().split('\n').slice(0,-1).join('\n');
    } catch (err) {
      text = action === 'bridge' ? 'Bridge 不可用 · /proc/stat 与 /proc/vmstat 不可读' : '采样不可用 · 检查进程及读取权限';
    }
    setText(key, action + ' · ' + new Date().toLocaleTimeString() + '\n' + text);
    return text;
  }

  function loadCapabilities() {
    try { snapshot(readState('snapshot')); }
    catch (err) { snapshot(''); log(err.message); }
    var b3 = config.TCP_CONG_BBR3 === 'y', b1 = config.TCP_CONG_BBR === 'y';
    var sel = $('bbrVersion');
    if (sel && sel.options) {
      Array.prototype.forEach.call(sel.options, function (opt) {
        opt.disabled = (opt.value === 'bbr3' && !b3) || (opt.value === 'bbr' && !b1);
      });
      if (!b3 && sel.value === 'bbr3') sel.value = 'bbr';
      if (!b1 && sel.value === 'bbr') sel.value = 'bbr3';
    }
    if (!$('bbrToggle').checked) {
      var pick = savedBBRVersion;
      if (pick !== 'bbr' && pick !== 'bbr3') pick = b3 ? 'bbr3' : 'bbr';
      if (pick === 'bbr3' && !b3) pick = b1 ? 'bbr' : pick;
      if (pick === 'bbr' && !b1) pick = b3 ? 'bbr3' : pick;
      sel.value = pick;
    }
    if (!$('bbrToggle').checked && ((config.TCP_CONG_BBR === 'n' && config.TCP_CONG_BBR3 === 'n') || (config.NET_SCH_FQ === 'n' && config.NET_SCH_CAKE !== 'y'))) $('bbrToggle').disabled = true;
  }

  function onOpen(id, read) {
    var panel = $(id);
    panel.addEventListener('toggle', function () {
      if (panel.open && !document.hidden) read();
    });
  }

  function dispatch(input) {
    var cmd = input.trim().toLowerCase();
    try {
      if (cmd === 'help') return log('usage 使用情况 · who 设备持有者 · modules 模块依赖 · mounts 挂载归因 · bpf BPF/BTF 条目 · perapp 应用占用 · attribution 全部归因\npid 1234 进程句柄 · bridge 内核计数 · status 状态 · mem 内存 · config BPF_LSM 查配置\nwatch 每 3 秒采样，最多 20 次 · stop 停止 · clear 清屏\n控制台可切 bbr on [v3|v1]/off、ntsync on/off（需确认）；CAKE/低延迟/弱网/容器 NAT/IP 转发/端口转发/DAMON 在对应页面操作');
      if (['usage','who','bridge','modules','mounts','bpf','perapp','attribution'].includes(cmd) || /^pid [1-9][0-9]{0,6}$/.test(cmd)) return log(cmd + '\n' + evidence(cmd));
      if (cmd === 'clear') { historyLines = []; $('history').textContent = ''; return; }
      if (cmd === 'stop') return stop();
      if (cmd === 'watch') {
        if (document.hidden) return;
        stop(); remaining = 20; timer = setInterval(sample, 3000); sample(); return;
      }
      if (cmd === 'mem') { var m = parseStatus(readState('metrics')); return log('可用 ' + (m.MEMAVAILABLE || '?') + ' MiB · Swap 剩余 ' + (m.SWAPFREE || '?') + ' MiB\n压力 ' + (m.PRESSURE || '未知') + ' · OOM ' + (m.OOM_KILLS || '?')); }
      if (cmd === 'status') {
        var s = parseStatus(readState('status')); applyStatus(s);
        return log((s.KERNEL_RELEASE || '未知内核') + '\nTCP ' + (s.TCP_CONGESTION || '?') + ' / ' + (s.DEFAULT_QDISC || '?') + ' · NTSYNC 节点 ' + (s.NTSYNC_NODE || '?'));
      }
      var key = input.trim().match(/^config\s+(?:CONFIG_)?([a-z0-9_]+)$/i);
      if (key) {
        if (!Object.keys(config).length) loadCapabilities();
        var k = config[key[1]] ? key[1] : key[1].toUpperCase();
        return log('CONFIG_' + k + ' = ' + (config[k] || '未知，请刷新配置'));
      }
      var change = cmd.match(/^(bbr|ntsync) (on|off)(?: (bbr3|bbr|v3|v1|auto))?$/);
      if (change) {
        if (change[1] === 'bbr' && change[2] === 'on') {
          var ver = change[3] === 'v3' ? 'bbr3' : change[3] === 'v1' ? 'bbr' : (change[3] || $('bbrVersion').value || 'bbr3');
          $('bbrVersion').value = ver;
        }
        return toggle(change[1], change[2] === 'on');
      }
      log('不支持此指令，请输入 help');
    } catch (err) { log(err.message); }
  }

  function parseStatus(text) {
    var result = {};
    String(text || '').split(/\r?\n/).forEach(function (line) {
      var match = line.match(/^([A-Z0-9_]+)=(.*)$/);
      if (match) result[match[1]] = match[2].trim();
    });
    return result;
  }

  function display(value, yesText, noText) {
    if (value === 'yes') return yesText;
    if (value === 'no') return noText;
    return value || '未检测到';
  }

  function renderFeatures() {
    var container = $('featureList');
    if (!container) return;
    container.textContent = '';
    Object.keys(features).forEach(function (key) {
      var v = config[key];
      var item = [features[key], ({y:'已内建',m:'模块化',n:'未编入'})[v] || '未知', 'CONFIG_' + key + '=' + (v || '?')];
      var row = document.createElement('div');
      row.className = 'feature-item';
      var title = document.createElement('div');
      title.className = 'feature-title';
      title.textContent = item[0];
      var badge = document.createElement('span');
      badge.className = 'badge';
      if (item[1] === '可切换') badge.className += ' runtime';
      if (item[1] === '已内建' || item[1] === '已保留') badge.className += ' manager';
      if (item[1] === '未编入') badge.className += ' absent';
      badge.textContent = item[1];
      title.appendChild(badge);
      var description = document.createElement('p');
      description.textContent = item[2];
      row.appendChild(title);
      row.appendChild(description);
      container.appendChild(row);
    });
  }

  var guideCfg = {
    '风驰 HMBIRD': ['HMBIRD_SCHED'],
    'MGLRU': ['LRU_GEN'], 'ZRAM': ['ZRAM'], 'PSI': ['PSI'],
    'KSM': ['KSM'], 'ZSWAP': ['ZSWAP'], 'DAMON_RECLAIM': ['DAMON_RECLAIM'], 'DAMON_LRU_SORT': ['DAMON_LRU_SORT'], 'DAMON_PADDR': ['DAMON_PADDR'], 'NTSYNC 设备节点': ['NTSYNC'],
    'OSNoise': ['OSNOISE_TRACER'], 'Timerlat': ['TIMERLAT_TRACER'],
    'FQ-CoDel': ['NET_SCH_FQ_CODEL'],
    'WireGuard / TUN': ['WIREGUARD', 'TUN'],
    'Netfilter recent / LOG': ['NETFILTER_XT_MATCH_RECENT', 'NETFILTER_XT_TARGET_LOG'],
    'F2FS 压缩': ['F2FS_FS_COMPRESSION'],
    'NTFS3 / exFAT': ['NTFS3_FS', 'EXFAT_FS'],
    'SquashFS / EROFS': ['SQUASHFS', 'EROFS_FS'],
    'OverlayFS': ['OVERLAY_FS'],
    'EXT4 / F2FS / UFS': ['EXT4_FS', 'F2FS_FS', 'SCSI_UFSHCD'],
    'BINFMT_MISC': ['BINFMT_MISC'], 'USB Gadget': ['USB_GADGET'],
    'KVM': ['KVM'], 'KVM / Gunyah': ['KVM'],
    'MPTCP': ['MPTCP'],
    'CAKE 队列': ['NET_SCH_CAKE'],
    'nftables': ['NF_TABLES', 'NF_TABLES_INET', 'NF_TABLES_IPV4', 'NF_TABLES_IPV6'],
    'IPVLAN': ['IPVLAN'], 'MACVLAN / VXLAN': ['MACVLAN', 'VXLAN'],
    'vhost-net / virtio-net': ['VHOST_NET', 'VIRTIO_NET'], 'USB/IP': ['USBIP_CORE', 'USBIP_VHCI_HCD', 'USBIP_HOST'],
    'NFS / CIFS': ['NFS_FS', 'CIFS'], 'Btrfs / XFS': ['BTRFS_FS', 'XFS_FS'],
    'NFSv4 / POSIX ACL（P0）': ['NFS_V4', 'NFS_V4_1', 'NFS_V4_2', 'NTFS3_FS_POSIX_ACL', 'BTRFS_FS_POSIX_ACL', 'XFS_POSIX_ACL'],
    'nft 扩展（P0）': ['NFT_XFRM', 'NFT_DUP_IPV4', 'NFT_DUP_IPV6', 'NFT_FIB_IPV4', 'NFT_FIB_IPV6', 'NF_TABLES_NETDEV', 'NF_TABLES_ARP'],
    'nft flow offload（P1）': ['NF_FLOW_TABLE', 'NFT_FLOW_OFFLOAD'],
    'NFT_SYNPROXY（P1）': ['NFT_SYNPROXY', 'NETFILTER_SYNPROXY', 'SYN_COOKIES'],
    'nft bridge 族（P1）': ['NF_TABLES_BRIDGE', 'NFT_BRIDGE_META'],
    'tc 分类与 QoS（P0）': ['NET_CLS_FLOWER', 'NET_ACT_CTINFO', 'NET_ACT_TUNNEL_KEY', 'NET_ACT_VLAN', 'NET_SCH_PIE', 'NET_SCH_ETS'],
    'ISO9660 / UDF': ['ISO9660_FS', 'UDF_FS'], 'NBD 网络块设备': ['BLK_DEV_NBD'],
    '块 I/O 延迟控制': ['BLK_CGROUP_IOLATENCY'], 'PIDs cgroup': ['CGROUP_PIDS'],
    'USB 串口 / CH341 / CP210X / PL2303': ['USB_SERIAL', 'USB_SERIAL_CH341', 'USB_SERIAL_CP210X', 'USB_SERIAL_PL2303', 'USB_ACM'],
    'veth+bridge（L3S 替代）': ['VETH', 'BRIDGE'],
    'Landlock LSM': ['SECURITY_LANDLOCK'], 'fanotify': ['FANOTIFY'],
    'SELinux': ['SECURITY_SELINUX'],
    'BPF LSM / BTF': ['BPF_LSM', 'DEBUG_INFO_BTF']
  };

  function guideBadge(item) {
    var keys = guideCfg[item[0]];
    if (!keys || (item[2] !== 'compiled' && item[2] !== 'absent' && item[2] !== 'manager')) return item[1];
    var vals = keys.map(function (k) { return config[k]; });
    if (vals.every(function (v) { return v === undefined; })) return item[1];
    var y = vals.some(function (v) { return v === 'y'; });
    var m = vals.some(function (v) { return v === 'm'; });
    var allY = vals.every(function (v) { return v === 'y'; });
    var allN = vals.every(function (v) { return v === 'n'; });
    if (item[2] === 'manager') return allN ? '未编入' : item[1];
    if (allY) {
      if (item[0] === 'KVM' || item[0] === 'KVM / Gunyah') return '已编入 · 需 /dev/kvm';
      if (item[0] === 'Landlock LSM') return '已编入 · 激活以实际 LSM 为准';
      return '已编入';
    }
    if (allN) return '未编入';
    if (y && m) return '已编入 + 模块';
    if (y) return '部分编入';
    if (m) return '模块化';
    return item[1];
  }

  function renderGuide() {
    var container = $('guideList');
    if (!container) return;
    container.textContent = '';
    var count = 0;
    guideGroups.forEach(function (group) {
      var details = document.createElement('details');
      details.className = 'guide-group';
      var summary = document.createElement('summary');
      summary.textContent = group[0];
      var items = document.createElement('div');
      items.className = 'guide-items';
      group[1].forEach(function (item) {
        count++;
        var row = document.createElement('div');
        row.className = 'guide-item';
        var copy = document.createElement('div');
        copy.className = 'guide-copy';
        var head = document.createElement('div');
        head.className = 'guide-head';
        var title = document.createElement('strong');
        title.textContent = item[0];
        var badge = document.createElement('span');
        var text = guideBadge(item);
        badge.className = 'badge ' + (item[2] || '') + ((text === '未编入') ? ' absent' : '');
        badge.textContent = text;
        var description = document.createElement('p');
        description.textContent = item[3] + (guideTools[item[0]] ? ' 推荐工具/接入：' + guideTools[item[0]] : '');
        head.appendChild(title);
        head.appendChild(badge);
        copy.appendChild(head);
        copy.appendChild(description);
        row.appendChild(copy);
        items.appendChild(row);
      });
      details.appendChild(summary);
      details.appendChild(items);
      container.appendChild(details);
    });
    setText('guideCount', '共 ' + count + ' 项 · 默认折叠，展开不读取内核');
  }

  var savedBBR = false, savedBBRVersion = 'bbr3', savedNtsync = false;
  var savedReclaim = false, savedLruSort = false;
  var memorySwitches = {
    reclaim: {id: 'reclaimToggle', command: 'damon_reclaim', key: 'DAMON_RECLAIM', label: 'DAMON 主动回收', on: '开启 DAMON 主动回收', off: '关闭 DAMON 主动回收'},
    lruSort: {id: 'lruSortToggle', command: 'damon_lru_sort', key: 'DAMON_LRU_SORT', label: 'DAMON 冷热排序', on: '开启 DAMON 冷热排序', off: '关闭 DAMON 冷热排序'},
    cake: {id: 'cakeToggle', command: 'cake', key: 'CAKE', label: 'CAKE 默认队列', on: '把默认队列设为 cake（可单独或配合 BBR）', off: '恢复默认队列 fq/pfifo_fast'},
    netprio: {id: 'netprioToggle', command: 'netprio', key: 'NETPRIO', label: '低延迟优先', on: '开启低延迟优先（nft DSCP 标记）', off: '关闭低延迟优先'},
    weaknet: {id: 'weaknetToggle', command: 'weaknet', key: 'WEAKNET', label: '弱网优化', on: '开启弱网优化（TCP 参数）', off: '关闭弱网优化并恢复原值'},
    nftnat: {id: 'nftNatToggle', command: 'nft_nat', key: 'NFT_NAT', label: '容器 NAT（nft）', on: '开启容器 NAT（br-ace6）', off: '关闭容器 NAT'},
    ipfwd: {id: 'ipfwdToggle', command: 'ip_forward', key: 'IP_FWD', label: 'IP 转发', on: '独立开启 IP 转发（与容器 NAT/端口转发按 owner 共享）', off: '释放本模块 IP 转发 owner（其它 owner/系统原值保留）'}
  };
  function memoryState(value) {
    if (value === 'partial') return '部分生效（部分参数缺失）';
    if (value === 'failed') return '失败/已回滚';
    if (value === 'on') return '运行中';
    if (value === 'off') return '已关闭';
    if (value === 'missing') return '未编入或未注册';
    return value || '未知';
  }
  function setMemoryDisabled(disabled) {
    Object.keys(memorySwitches).forEach(function (kind) {
      $(memorySwitches[kind].id).disabled = disabled;
    });
  }
  function applyStatus(state) {
    setText('kernelRelease', state.KERNEL_RELEASE || '未读取到');
    setText('kernelLine', state.KERNEL_LINE || '未读取到');
    setText('tcpNow', state.TCP_CONGESTION || '未读取到');
    setText('qdiscNow', state.DEFAULT_QDISC || '未读取到');
    setText('wifiNow', display(state.WIFI_DRIVER, '已加载', '未加载'));
    setText('droidspacesNow', display(state.DROIDSPACES_MODULE, '已安装', '未安装'));
    setText('ntsyncDriverNow', display(state.NTSYNC_DRIVER, '已注册', '未注册'));
    setText('ntsyncNodeNow', display(state.NTSYNC_NODE, '存在', '不存在'));
    setText('zramNow', state.ZRAM_COMP || '未读取到');
    var mg = state.MGLRU;
    setText('mglruNow', !mg ? '未读取到' : /^(0x)?0+$/.test(mg) ? '未启用' : '已启用');
    if ($('mglruNow')) $('mglruNow').title = 'MGLRU=' + (mg || '未读取到');
    setText('reclaimNow', memoryState(state.DAMON_RECLAIM_NOW));
    setText('lruSortNow', memoryState(state.DAMON_LRU_SORT_NOW));
    setText('cakeNow', memoryState(state.CAKE_NOW));
    setText('netprioNow', memoryState(state.NETPRIO_NOW));
    setText('weaknetNow', memoryState(state.WEAKNET_NOW));
    if ($('bbrVerifiedNow')) setText('bbrVerifiedNow', state.BBR_SETTING === 'on' ? (state.BBR_VERIFIED === 'yes' ? '已回读' : '未验证') : '未开启');
    if ($('ipfwdNow')) setText('ipfwdNow', state.IP_FORWARD === '1' ? '已开启' : (state.IP_FORWARD === '0' ? '关闭' : '未知'));
    if ($('netprioApps')) $('netprioApps').value = state.NETPRIO_APPS || '';
    if ($('nftnatNow')) setText('nftnatNow', memoryState(state.NFT_NAT_NOW));
    if ($('bbrDetail')) setText('bbrDetail', '支持=' + (state.BBR_SUPPORTED || '未知') + ' · 开关=' + (state.BBR_SETTING || '未设置') + ' · 回读=' + (state.BBR_VERIFIED || '未知') + ' · 实际效果=未测（无延迟实测） · 接管前CC=' + (state.ORIG_TCP_CC || '未记录') + ' · 接管前队列=' + (state.ORIG_QDISC || '未记录'));
    if ($('cakeDetail')) setText('cakeDetail', '开关=' + (state.CAKE_SETTING || '未设置') + ' · 回读=' + (state.CAKE_NOW === 'on' ? 'yes' : 'no') + ' · 实际效果=未测（仅默认队列，各接口需 tc 确认） · 当前默认队列=' + (state.DEFAULT_QDISC || '未知'));
    if ($('weaknetDetail')) setText('weaknetDetail', '开关=' + (state.WEAKNET_SETTING || '未设置') + ' · 回读=' + (state.WEAKNET_NOW || '未知') + ' · 实际效果=未测（无业务实测） · 异常时运行诊断或恢复模块改动');
    if ($('nftnatDetail')) setText('nftnatDetail', '开关=' + (state.NFT_NAT_SETTING || '未设置') + ' · 回读=' + (state.NFT_NAT_NOW || '未知') + ' · 实际效果=未测（需真机转发生效验证） · IP转发=' + (state.IP_FORWARD === '1' ? '开启' : '关闭') + ' · 接管前IP转发=' + (state.ORIG_IP_FORWARD || '未记录'));
    if ($('fwdNow')) {
      var fnow = state.FWD_NOW, fset = state.FWD_SETTING;
      if (fnow === 'on') setText('fwdNow', '当前规则：' + (state.FWD_PROTO || '?').toUpperCase() + ' ' + (state.FWD_PORT || '?') + ' → ' + (state.FWD_TO_IP || '?') + ':' + (state.FWD_TO_PORT || '?') + (fset === 'on' ? '' : '（配置未保存；重启会丢失）'));
      else if (fnow === 'missing') setText('fwdNow', 'nft 不可用');
      else if (fset === 'on') setText('fwdNow', '规则缺失，但配置 FWD_ON=on（重启会尝试恢复）；请重新应用或清除');
      else setText('fwdNow', '当前规则：未设置（不转发）');
    }
    if ($('fwdProto') && state.FWD_PROTO) $('fwdProto').value = state.FWD_PROTO;
    if ($('fwdPort') && state.FWD_PORT) $('fwdPort').value = state.FWD_PORT;
    if ($('fwdIp') && state.FWD_TO_IP) $('fwdIp').value = state.FWD_TO_IP;
    if ($('fwdDport') && state.FWD_TO_PORT) $('fwdDport').value = state.FWD_TO_PORT;
    if ($('binfmtNow')) setText('binfmtNow', state.BINFMT_NOW === 'on' ? ('已注册：' + [state.BINFMT_QEMU_X86_64 ? 'QEMU x86_64' : '', state.BINFMT_BOX64 ? 'Box64' : ''].filter(Boolean).join(' / ')) : '未注册');
    var version = state.TCP_CONGESTION === 'bbr3' ? 'bbr3' : state.TCP_CONGESTION === 'bbr' ? 'bbr' : (state.BBR_VERSION === 'bbr' ? 'bbr' : 'bbr3');
    var avail = state.TCP_AVAILABLE || '';
    if (avail) {
      if (version === 'bbr3' && avail.indexOf('bbr3') < 0) version = 'bbr';
      if (version === 'bbr' && avail.indexOf('bbr') < 0) version = 'bbr3';
    }
    $('bbrVersion').value = savedBBRVersion = version;
    var actualBBR = state.BBR_SETTING === 'on';
    $('bbrToggle').checked = savedBBR = actualBBR;
    $('ntsyncToggle').checked = savedNtsync = state.NTSYNC_SETTING === 'on';
    Object.keys(memorySwitches).forEach(function (kind) {
      var meta = memorySwitches[kind];
      var node = $(meta.id);
      if (!node) return;
      var setting = state[meta.key + '_SETTING'];
      var now = state[meta.key + '_NOW'];
      var on = meta.key === 'IP_FWD' ? setting === 'on' : (setting === 'on' || (setting !== 'off' && now === 'on'));
      node.checked = meta.saved = on;
    });
    if ($('ipfwdDetail')) setText('ipfwdDetail', '开关=' + (state.IP_FWD_SETTING || '未设置') + ' · 当前=' + (state.IP_FORWARD === '1' ? '开' : (state.IP_FORWARD === '0' ? '关' : '未知')) + ' · 接管前=' + (state.ORIG_IP_FORWARD || '未记录') + ' · Owner=' + (state.IPFWD_OWNERS || '无') + '（与容器 NAT/端口转发共享）');
  }

  function refresh(known) {
    if (unavailable) {
      setText('kernelRelease', '请在 FinaSU 管理器打开');
      setText('kernelLine', 'WebUI 需要 FinaSU 的 ksu.exec 桥接');
      $('bbrToggle').disabled = true;
      $('ntsyncToggle').disabled = true;
      setMemoryDisabled(true);
      return;
    }
    try {
      var state = known || parseStatus(readState('status'));
      applyStatus(state);
      $('ntsyncToggle').disabled = state.NTSYNC_SETTING !== 'on' && state.NTSYNC_DRIVER !== 'yes';
      var noBBR = config.TCP_CONG_BBR === 'n' && config.TCP_CONG_BBR3 === 'n';
      $('bbrToggle').disabled = state.BBR_SETTING !== 'on' && (noBBR || (config.NET_SCH_FQ === 'n' && config.NET_SCH_CAKE !== 'y') || !state.TCP_CONGESTION || !state.DEFAULT_QDISC);
      Object.keys(memorySwitches).forEach(function (kind) {
        var meta = memorySwitches[kind];
        var now = state[meta.key + '_NOW'];
        $(meta.id).disabled = !(now === 'on' || now === 'off' || state[meta.key + '_SETTING'] === 'on');
      });
      // CAKE 与 BBR+FQ 共用默认队列槽位：BBR 开着时先关 BBR 再开 CAKE
      if (state.CAKE_SETTING !== 'on') $('cakeToggle').disabled = $('cakeToggle').disabled || config.NET_SCH_CAKE === 'n';
    } catch (error) {
      applyStatus({});
      $('bbrToggle').disabled = $('ntsyncToggle').disabled = true;
      setMemoryDisabled(true);
      setText('actionMessage', '读取失败：' + error.message);
    }
  }

  function beginAction() {
    setText('actionMessage', '正在执行，请稍候…（失败会自动回滚并刷新状态）');
    busy = true;
    $('bbrToggle').disabled = true;
    $('ntsyncToggle').disabled = true;
    setMemoryDisabled(true);
  }

  function applyBBR(enabled, version) {
    if (busy || unavailable) return log('当前不可操作');
    beginAction();
    var actual = null;
    try {
      setControlProgress('bbr', '执行中…', 'busy');
      var command = CONTROL + ' bbr ' + (enabled ? 'on ' + version : 'off');
      var output = runControl(command).trim();
      var expected = enabled ? 'on' : 'off';
      if (!hasLine(output, 'BBR=' + expected)) throw new Error(conciseError(output));
      actual = parseStatus(readState('status'));
      var cakeOn = actual.CAKE_NOW === 'on' || actual.CAKE_SETTING === 'on';
      var origCC = actual.ORIG_TCP_CC && actual.ORIG_TCP_CC !== 'UNKNOWN' ? actual.ORIG_TCP_CC : actual.TCP_CONGESTION;
      var origQ = actual.ORIG_QDISC && actual.ORIG_QDISC !== 'UNKNOWN' ? actual.ORIG_QDISC : actual.DEFAULT_QDISC;
      var wantCC = enabled ? version : origCC;
      var wantQ = cakeOn ? 'cake' : (enabled ? 'fq' : origQ);
      var ok = actual.TCP_CONGESTION === wantCC && actual.DEFAULT_QDISC === wantQ && actual.BBR_SETTING === expected;
      if (!ok) throw new Error('回读不一致，请核对当前状态');
      setControlProgress('bbr', '已回读确认', 'ok');
      log('bbr ' + (enabled ? 'on ' + version : 'off') + ' 已回读确认' + (cakeOn ? '（CAKE 保持开启）' : ''));
      setText('actionMessage', 'bbr ' + (enabled ? version : 'off') + ' 已确认' + (cakeOn ? '（CAKE 保持开启）' : ''));
      toast(enabled ? (version === 'bbr3' ? 'BBRv3 已开启' : 'BBRv1 已开启') + (cakeOn ? '（配合 CAKE）' : ' / FQ') : ('BBR 已关闭' + (cakeOn ? '（CAKE 保持开启）' : '')));
    } catch (error) {
      setControlProgress('bbr', '失败/已回滚', 'bad');
      log('bbr ' + (enabled ? 'on ' + version : 'off') + ' 未确认：' + error.message);
      setText('actionMessage', '操作失败：' + error.message + '；已尝试回滚，可运行只读诊断确认');
      toast('操作失败，请查看页面提示');
    } finally {
      busy = false;
      refresh(actual || undefined);
    }
  }

  function toggle(kind, enabled) {
    if (busy || unavailable || $(kind + 'Toggle').disabled) return log('当前不可操作');
    if (kind === 'bbr') {
      var version = $('bbrVersion').value || 'bbr3';
      var prior = savedBBR;
      var effect = enabled ? ('切换为 ' + version + (memorySwitches.cake.saved ? ' / CAKE' : ' / fq')) : ('恢复原始拥塞控制/队列' + (memorySwitches.cake.saved ? '（CAKE 保持）' : ''));
      if (!window.confirm(effect + '，并保存开机设置？')) {
        $('bbrToggle').checked = prior;
        log('bbr ' + (enabled ? 'on' : 'off') + ' 已取消'); return;
      }
      return applyBBR(enabled, version);
    }
    var prior = savedNtsync;
    var label = 'ntsync ' + (enabled ? 'on' : 'off');
    var effect = enabled ? '创建或调整 /dev/ntsync，权限 0666' : '移除模块创建的节点';
    if (!window.confirm(effect + '，并保存开机设置？')) {
      $('ntsyncToggle').checked = prior;
      log(label + ' 已取消'); return;
    }
    beginAction();
    var actual = null;
    try {
      setControlProgress('ntsync', '执行中…', 'busy');
      var command = CONTROL + ' ntsync ' + (enabled ? 'on' : 'off');
      var output = runControl(command).trim();
      var expected = enabled ? 'on' : 'off';
      if (!hasLine(output, 'NTSYNC=' + expected)) throw new Error(conciseError(output));
      actual = parseStatus(readState('status'));
      var ok = actual.NTSYNC_NODE === (enabled ? 'yes' : 'no') && actual.NTSYNC_SETTING === expected;
      if (!ok) throw new Error('回读不一致，请核对当前状态');
      setControlProgress('ntsync', '已回读确认', 'ok');
      log(label + ' 已回读确认');
      setText('actionMessage', label + ' 已确认');
      toast(enabled ? 'NTSYNC 节点已创建' : 'NTSYNC 节点已关闭');
    } catch (error) {
      setControlProgress('ntsync', '失败/已回滚', 'bad');
      setControlProgress(kind, '失败/已回滚', 'bad');
      log(label + ' 未确认：' + error.message);
      setText('actionMessage', '操作失败：' + error.message + '；已尝试回滚，可运行只读诊断确认');
      toast('操作失败，请查看页面提示');
    } finally {
      busy = false;
      refresh(actual || undefined);
    }
  }

  function toggleMemory(kind, enabled) {
    var meta = memorySwitches[kind];
    if (!meta) return;
    if (busy || unavailable || $(meta.id).disabled) return log('当前不可操作');
    var prior = meta.saved;
    var label = meta.command + (enabled ? ' on' : ' off');
    if (!window.confirm((enabled ? meta.on : meta.off) + '，并保存开机设置？')) {
      $(meta.id).checked = prior;
      log(label + ' 已取消');
      return;
    }
    beginAction();
    var actual = null;
    try {
      setControlProgress(kind, '执行中…', 'busy');
      var command = CONTROL + ' ' + meta.command + ' ' + (enabled ? 'on' : 'off');
      var output = runControl(command).trim();
      var expected = enabled ? 'on' : 'off';
      if (!hasLine(output, meta.key + '=' + expected)) throw new Error(conciseError(output));
      actual = parseStatus(readState('status'));
      var nowVal = actual[meta.key + '_NOW'];
      var settingOk = actual[meta.key + '_SETTING'] === expected;
      var nowOk = meta.key === 'IP_FWD'
        ? (expected === 'on' ? nowVal === 'on' : true)
        : (nowVal === expected || (meta.key === 'WEAKNET' && expected === 'on' && nowVal === 'partial'));
      if (!settingOk || !nowOk) throw new Error('回读不一致，请核对当前状态');
      if (meta.key === 'WEAKNET' && expected === 'on' && nowVal === 'partial') log('弱网部分参数生效（内核缺失部分参数），状态为部分生效');
      setControlProgress(kind, '已回读确认', 'ok');
      log(label + ' 已回读确认');
      setText('actionMessage', meta.key === 'IP_FWD' && !enabled ? 'IP 转发 owner 已释放（当前值可能由系统/其它 owner 保留）' : (meta.label + (enabled ? ' 已开启' : ' 已关闭')));
      toast(meta.key === 'IP_FWD' && !enabled ? 'IP 转发 owner 已释放' : (meta.label + (enabled ? ' 已开启' : ' 已关闭')));
    } catch (error) {
      setControlProgress('ntsync', '失败/已回滚', 'bad');
      setControlProgress(kind, '失败/已回滚', 'bad');
      log(label + ' 未确认：' + error.message);
      setText('actionMessage', '操作失败：' + error.message + '；已尝试回滚，可运行只读诊断确认');
      toast('操作失败，请查看页面提示');
    } finally {
      busy = false;
      refresh(actual || undefined);
    }
  }


  var PAGE_GROUPS = {
    overview: ['kernelCard', 'overviewCard', 'diagCard', 'statusCard'],
    performance: ['switchesCard'],
    network: ['networkCard', 'netToolsCard', 'netPanel'],
    monitor: ['terminalCard', 'bridgePanel', 'usagePanel', 'attributionPanel'],
    kernel: ['kernelToolsCard', 'moduleGuide', 'configPanel', 'howtoCard']
  };
  var PAGE_ORDER = ['overview', 'performance', 'network', 'monitor', 'kernel'];
  var SWIPE_MIN = 60, SWIPE_EDGE = 24, SWIPE_MAX_MS = 700;
  var currentPage = 'overview';
  var swipeStart = null, swipeBound = false;
  function showPage(name) {
    if (!PAGE_GROUPS[name]) name = 'overview';
    currentPage = name;
    setText('actionMessage', '');
    Object.keys(PAGE_GROUPS).forEach(function (p) {
      var on = p === name;
      PAGE_GROUPS[p].forEach(function (id) { var el = $(id); if (el) el.hidden = !on; });
      var tab = $('page' + p.charAt(0).toUpperCase() + p.slice(1));
      if (tab) tab.className = 'page-tab' + (on ? ' on' : '');
    });
  }
  // 左右滑动切页：只在明显、短促的水平滑动时触发；控件、文字区和横向滚动区不接管。
  function swipeBlocked(node) {
    var el = node;
    while (el && el.nodeType === 1) {
      if (el.isContentEditable) return true;
      var tag = el.tagName || '';
      if (/^(BUTTON|A|INPUT|TEXTAREA|SELECT|OPTION|LABEL|SUMMARY|PRE|CODE)$/.test(tag)) return true;
      var cls = ' ' + (typeof el.className === 'string' ? el.className : '') + ' ';
      if (cls.indexOf(' pager ') >= 0 || cls.indexOf(' page-tab ') >= 0 || cls.indexOf(' switch ') >= 0) return true;
      if (el.getAttribute && el.getAttribute('role') === 'button') return true;
      if (el.hasAttribute && el.hasAttribute('data-no-swipe')) return true;
      if (el !== document.body && el !== document.documentElement && el.scrollWidth > el.clientWidth + 4 && window.getComputedStyle) {
        var ox = window.getComputedStyle(el).overflowX;
        if (ox === 'auto' || ox === 'scroll') return true;
      }
      el = el.parentNode;
    }
    return false;
  }
  function swipePage(step) {
    var idx = PAGE_ORDER.indexOf(currentPage);
    if (idx < 0) return;
    var next = idx + step;
    if (next < 0 || next >= PAGE_ORDER.length) return;
    showPage(PAGE_ORDER[next]);
  }
  function onSwipeStart(e) {
    swipeStart = null;
    if (!e || !e.touches || e.touches.length !== 1) return;
    var t = e.touches[0];
    var w = window.innerWidth || 0;
    if (w && (t.clientX < SWIPE_EDGE || t.clientX > w - SWIPE_EDGE)) return;
    if (swipeBlocked(e.target)) return;
    swipeStart = { x: t.clientX, y: t.clientY, at: Date.now() };
  }
  function onSwipeEnd(e) {
    var g = swipeStart; swipeStart = null;
    if (!g || !e || !e.changedTouches || !e.changedTouches.length) return;
    var t = e.changedTouches[0];
    var dx = t.clientX - g.x, dy = t.clientY - g.y, dt = Date.now() - g.at;
    if (dt < 0 || dt > SWIPE_MAX_MS) return;
    if (Math.abs(dx) < SWIPE_MIN) return;
    if (Math.abs(dx) <= Math.abs(dy) * 1.5) return;
    swipePage(dx < 0 ? 1 : -1);
  }
  function initSwipe() {
    if (swipeBound) return;
    swipeBound = true;
    var opts = { passive: true };
    document.addEventListener('touchstart', onSwipeStart, opts);
    document.addEventListener('touchend', onSwipeEnd, opts);
    document.addEventListener('touchcancel', function () { swipeStart = null; }, opts);
  }
  function initPages() {
    var map = { pageOverview: 'overview', pagePerformance: 'performance', pageNetwork: 'network', pageMonitor: 'monitor', pageKernel: 'kernel' };
    Object.keys(map).forEach(function (id) {
      var el = $(id);
      if (el) el.addEventListener('click', function () { showPage(map[id]); });
    });
    initSwipe();
    showPage('overview');
  }
  function runDiagnose() {
    var r = runControl(CONTROL + ' diagnose');
    var text = (r || '').trim();
    setText('diagReport', text || '诊断无输出');
    var bad = 0, warn = 0, unk = 0, total = 0;
    text.split(/\r?\n/).forEach(function (ln) {
      if (/^CHECK\|/.test(ln) || !ln || ln.indexOf('|') < 0) return;
      var p = ln.split('|'); if (p.length < 2) return;
      total++; if (p[1] === 'abnormal') bad++; else if (p[1] === 'warning') warn++; else if (p[1] === 'unverifiable' || p[1] === 'unsupported') unk++;
    });
    setText('overviewSummary', '诊断摘要：' + (bad ? '异常 ' + bad : '无异常') + ' · 警告 ' + warn + ' · 不支持/无法验证 ' + unk + '（共 ' + total + ' 项；只读）');
    log('只读诊断完成（未修改任何系统参数）');
    var m = $('actionMessage'); if (m) setText('actionMessage', '只读诊断完成');
  }


  var recoverSpec = {
    bbr: {cmd: 'bbr off', expect: 'BBR=off', label: 'BBR'},
    cake: {cmd: 'cake off', expect: 'CAKE=off', label: 'CAKE'},
    netprio: {cmd: 'netprio off', expect: 'NETPRIO=off', label: '低延迟优先'},
    weaknet: {cmd: 'weaknet off', expect: 'WEAKNET=off', label: '弱网优化'},
    nftnat: {cmd: 'nft_nat off', expect: 'NFT_NAT=off', label: '容器 NAT'},
    ipfwd: {cmd: 'ip_forward off', expect: 'IP_FWD=off', label: 'IP 转发'},
    ntsync: {cmd: 'ntsync off', expect: 'NTSYNC=off', label: 'NTSYNC'},
    reclaim: {cmd: 'damon_reclaim off', expect: 'DAMON_RECLAIM=off', label: 'DAMON 主动回收'},
    lruSort: {cmd: 'damon_lru_sort off', expect: 'DAMON_LRU_SORT=off', label: 'DAMON 冷热排序'},
  };
  var recovering = {};
  function setControlProgress(kind, text, cls) {
    var el = $(kind + 'Progress'); if (!el) return;
    el.textContent = text || '';
    el.className = 'control-progress' + (cls ? ' ' + cls : '');
  }
  function recoverControl(kind) {
    var spec = recoverSpec[kind]; if (!spec || busy || unavailable || recovering[kind]) return;
    if (!window.confirm('仅恢复“' + spec.label + '”这一项到模块记录的原始值/关闭状态；其他功能不动。继续？')) return;
    recovering[kind] = true; setControlProgress(kind, '恢复中…', 'busy');
    var btn = $(kind + 'Recover'); if (btn) btn.disabled = true;
    try {
      var out;
      out = runControl(CONTROL + ' ' + spec.cmd);
      if (!hasLine(out, spec.expect)) throw new Error(firstLine(out) || '未收到确认');
      setControlProgress(kind, '已恢复/关闭', 'ok'); log(spec.label + ' 单项恢复完成');
    } catch (e) {
      setControlProgress(kind, '恢复失败', 'bad'); log(spec.label + ' 单项恢复失败：' + e.message);
    } finally {
      recovering[kind] = false; if (btn) btn.disabled = false; refresh();
    }
  }

  function boot() {
    initPages();
    if ($('diagnoseButton')) $('diagnoseButton').addEventListener('click', runDiagnose);
    if ($('overviewDiag')) $('overviewDiag').addEventListener('click', runDiagnose);
    if ($('overviewRefresh')) $('overviewRefresh').addEventListener('click', function () { refresh(); });
    Object.keys(recoverSpec).forEach(function (kind) { var b = $(kind + 'Recover'); if (b) b.addEventListener('click', function () { recoverControl(kind); }); });
    if ($('restoreButton')) $('restoreButton').addEventListener('click', function () {
      if (!window.confirm('全部还原并清理：CC/qdisc、weaknet 参数、容器 NAT/端口转发/低延迟规则、IP 转发 owner、NTSYNC 节点、binfmt 注册，并删除模块配置。其他模块规则不删。继续？')) return;
      try { var out = runControl(CONTROL + ' restore-all').trim(); if (out.indexOf('RESTORED=yes') < 0) throw new Error(conciseError(out)); log('已恢复模块改动'); setText('actionMessage', '已恢复模块记录的原始值'); } catch (e) { log('恢复失败：' + e.message); setText('actionMessage', '恢复失败：' + e.message); }
      refresh();
    });
    renderGuide();
    onOpen('bridgePanel', function () { evidence('bridge'); });
    onOpen('netPanel', netdiag);
    onOpen('attributionPanel', attribution);
    onOpen('usagePanel', function () { evidence('usage'); });
    onOpen('configPanel', loadCapabilities);
    $('consoleForm').addEventListener('submit', function (e) {
      e.preventDefault(); dispatch($('command').value); $('command').value = '';
    });
    $('shortcuts').addEventListener('click', function (e) {
      if (e.target.tagName === 'BUTTON') dispatch(e.target.textContent);
    });
    document.addEventListener('visibilitychange', function () { if (document.hidden) stop(); });
    window.addEventListener('pagehide', stop);
    dispatch('help');
    ['search', 'filter'].forEach(function (id) {
      $(id).addEventListener('input', function () { limit = 80; searchConfig(); });
    });
    $('more').addEventListener('click', function () { limit += 80; searchConfig(); });
    if (!document.hidden) refresh();
    else {
      $('bbrToggle').disabled = $('ntsyncToggle').disabled = true;
      setMemoryDisabled(true);
    }
    $('refreshButton').addEventListener('click', function () { refresh(); });
    $('applyFwd').addEventListener('click', function () {
      if (busy || unavailable) return;
      var proto = $('fwdProto').value, port = $('fwdPort').value.trim(), ip = $('fwdIp').value.trim(), dport = $('fwdDport').value.trim();
      var ipOk = /^[0-9]{1,3}(\.[0-9]{1,3}){3}$/.test(ip) && ip.split('.').every(function (x) { return Number(x) <= 255; });
      if (!/^(tcp|udp)$/.test(proto) || !/^[0-9]{1,5}$/.test(port) || !ipOk || !/^[0-9]{1,5}$/.test(dport)) { toast('端口转发参数不合法（端口 1-65535，IPv4 每段 0-255）'); return; }
      if (Number(port) < 1 || Number(port) > 65535 || Number(dport) < 1 || Number(dport) > 65535) { toast('端口需在 1-65535'); return; }
      if (!window.confirm('应用后会重建 ace6_fwd，只保留这一条规则（覆盖旧规则），并加入 IP 转发 owner。继续？')) return;
      busy = true;
      setControlProgress('fwd', '执行中…', 'busy'); try { var out = runControl(CONTROL + ' nft_forward set ' + proto + ' ' + port + ' ' + ip + ' ' + dport).trim(); if (!hasLine(out, 'FWD=set')) throw new Error(conciseError(out)); setControlProgress('fwd', '已应用', 'ok'); log('端口转发已应用：' + proto + ' ' + port + ' → ' + ip + ':' + dport); setText('actionMessage', '端口转发已应用'); toast('端口转发已应用'); }
      catch (error) { setControlProgress('fwd', '失败', 'bad'); log('端口转发失败：' + error.message); setText('actionMessage', '操作失败：' + error.message); toast('操作失败，请查看页面提示'); }
      finally { busy = false; refresh(); }
    });
    $('clearFwd').addEventListener('click', function () {
      if (busy || unavailable) return;
      if (!window.confirm('清除端口转发规则并释放 nft_forward 的 IP 转发 owner？')) return;
      busy = true;
      try { var out = runControl(CONTROL + ' nft_forward clear').trim(); if (!hasLine(out, 'FWD=cleared')) throw new Error(conciseError(out)); setControlProgress('fwd', '已清除', 'ok'); log('端口转发已清除'); setText('actionMessage', '端口转发已清除'); toast('端口转发已清除'); }
      catch (error) { setControlProgress('fwd', '失败', 'bad'); log('清除端口转发失败：' + error.message); setText('actionMessage', '操作失败：' + error.message); toast('操作失败，请查看页面提示'); }
      finally { busy = false; refresh(); }
    });
    $('applyBinfmt').addEventListener('click', function () {
      if (busy || unavailable) return;
      var kind = $('binfmtType').value, path = $('binfmtPath').value.trim();
      if (!/^(qemu-x86_64|box64)$/.test(kind) || !/^\/[A-Za-z0-9._\/-]+$/.test(path)) { toast('请填写可执行解释器的绝对路径（不含空格）'); return; }
      if (!window.confirm('注册 binfmt_misc（' + kind + ' → ' + path + '）？错误的解释器路径会导致 x86_64 ELF 无法运行，重启可清除。')) return;
      busy = true;
      try { var out = runControl(CONTROL + ' binfmt register ' + kind + ' ' + path).trim(); if (!hasLine(out, 'BINFMT=' + kind)) throw new Error(conciseError(out)); setControlProgress('binfmt', '已注册', 'ok'); log('binfmt_misc 已注册：' + kind + ' → ' + path); setText('actionMessage', 'binfmt_misc 已注册'); toast('binfmt_misc 已注册'); }
      catch (error) { setControlProgress('binfmt', '失败', 'bad'); log('binfmt_misc 注册失败：' + error.message); setText('actionMessage', '操作失败：' + error.message); toast('操作失败，请查看页面提示'); }
      finally { busy = false; refresh(); }
    });
    $('removeBinfmt').addEventListener('click', function () {
      if (busy || unavailable) return;
      if (!window.confirm('移除 binfmt_misc 注册（只影响 x86_64 ELF）？')) return;
      var kind = $('binfmtType').value;
      busy = true;
      try { var out = runControl(CONTROL + ' binfmt remove ' + kind + ' x').trim(); if (!hasLine(out, 'BINFMT=off')) throw new Error(conciseError(out)); setControlProgress('binfmt', '已移除', 'ok'); log('binfmt_misc 已移除：' + kind); setText('actionMessage', 'binfmt_misc 已移除'); toast('binfmt_misc 已移除'); }
      catch (error) { setControlProgress('binfmt', '失败', 'bad'); log('移除 binfmt_misc 失败：' + error.message); setText('actionMessage', '操作失败：' + error.message); toast('操作失败，请查看页面提示'); }
      finally { busy = false; refresh(); }
    });
    $('saveNetprioApps').addEventListener('click', function () {
      if (busy || unavailable) return;
      var apps = $('netprioApps').value.trim();
      if (!/^[A-Za-z0-9._,]*$/.test(apps)) { toast('包名只允许字母、数字、点、下划线、逗号'); return; }
      busy = true;
      try {
        var out = runControl(CONTROL + ' netprio_apps ' + apps).trim();
        if (!hasLine(out, 'NETPRIO_APPS=' + apps)) throw new Error(conciseError(out));
        log('优先应用已保存：' + (apps || '（清空）'));
        setText('actionMessage', '优先应用已保存');
        toast('优先应用已保存');
      } catch (error) {
        log('保存优先应用失败：' + error.message);
        setText('actionMessage', '操作失败：' + error.message + '；已尝试回滚，可运行只读诊断确认');
        toast('操作失败，请查看页面提示');
      } finally { busy = false; refresh(); }
    });
    $('bbrToggle').addEventListener('change', function (event) {
      toggle('bbr', event.target.checked);
    });
    $('bbrVersion').addEventListener('change', function (event) {
      var version = event.target.value;
      if (busy || unavailable) return;
      var prior = savedBBRVersion;
      if (!$('bbrToggle').checked) {
        try {
          var saved = runControl(CONTROL + ' bbr_version ' + version).trim();
          if (!hasLine(saved, 'BBR_VERSION=' + version)) throw new Error(saved || '未收到确认');
          savedBBRVersion = version;
          log('已选择 ' + version + '，开启 BBR+FQ 时生效');
          setText('actionMessage', '已选择 ' + version + '（开启 BBR+FQ 时生效）');
        } catch (error) {
          event.target.value = prior;
          log('选择 ' + version + ' 失败：' + error.message);
          toast('操作失败，请查看页面提示');
        }
        return;
      }
      if (!window.confirm('切换 BBR 版本为 ' + version + ' / fq，并保存开机设置？')) {
        event.target.value = prior;
        return;
      }
      savedBBRVersion = version;
      applyBBR(true, version);
    });
    $('ntsyncToggle').addEventListener('change', function (event) {
      toggle('ntsync', event.target.checked);
    });
    $('reclaimToggle').addEventListener('change', function (event) {
      toggleMemory('reclaim', event.target.checked);
    });
    $('lruSortToggle').addEventListener('change', function (event) {
      toggleMemory('lruSort', event.target.checked);
    });
    ['cake', 'netprio', 'weaknet', 'nftnat', 'ipfwd'].forEach(function (kind) {
      $(memorySwitches[kind].id).addEventListener('change', function (event) {
        toggleMemory(kind, event.target.checked);
      });
    });
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', boot);
  } else {
    boot();
  }
})();
