> v2.6.20：WebUI 支持左右滑动切页（总览/性能/网络/监控/内核能力；明显水平滑动才触发，控件/输入/横向滚动区/屏幕边缘返回手势不接管；点击标签切换不变）。测试：console、control 239 项、validate、build 校验通过；真机手势待验收。
> v2.6.19：锁改为原子 PID 发布并校验所有权（修并发丢更新：10 进程写入曾只剩 9 键）；无 PID 锁仅 mtime 超 30 秒回收；`binfmt register` 写 register 后短暂等待并回读（宿主用 FIFO 模拟内核创建条目测成功路径）；`diagnose` 补 `BINFMT_STATE`/`NTSYNC_STATE`/`DAMON_RECLAIM_STATE`/`DAMON_LRU_SORT_STATE`；测试加多进程配置/owner 压测、锁等待/超时、真实 nft 在隔离 netns 的建表/删表（control 239 项；x86 CI 跳过仅 aarch64 的真实 nft 用例，238 项）。
> v2.6.18：配置锁补“无 PID 僵锁短宽限回收”；`diagnose` 增加 `IP_FWD=on` 但无 owner 的 `abnormal` 检查。测试 control 210 项。
> v2.6.17：IP 转发 owner 文件加并发锁（`$IPFWD_OWNERS.lock`，stale PID 回收、`release_all` 统一清零并恢复）；修 `_ipfwd_drop_owner` 提前 `mv` 导致追加 owner 时丢掉已有 owner 的问题；`restore-all` 在 nft 不可用时把 `NETPRIO=on` 也计入 `nft_unavailable`（不再假成功并删配置）。测试补 owner 锁、`release_all`、nft 不可用+NETPRIO（control 208 项）。
> v2.6.16：失败路径/可测性再收口——`binfmt`/`ntsync`/`misc` 路径支持环境覆盖（设备默认不变）；`restore-all` 校验 binfmt/ntsync 移除结果并计入 `RESTORE_ERRORS`；`service.sh` 统一走 `restore_control` 恢复 NTSYNC/DAMON/NETPRIO/WEAKNET 并记录失败；`netprio` 改用 `nft_replace_own` 原子替换、配置先写失败回滚旧配置；辅助函数内部变量命名空间化，修掉 `set_conf` 覆盖调用者 `tmp`/`file` 的隐患（曾致 netprio 规则文件被覆盖、`feature_bool` 回滚写错文件）；配置写入加并发锁（stale PID 自动回收）；测试补 binfmt/ntsync/service/配置锁/netprio 回滚（control 204 项）。
> v2.6.15：深层失败路径收口——NAT 重放失败恢复旧 `NFT_NAT=on`；`netprio`/NTSYNC/binfmt 不再吞配置/删除失败，binfmt 只把 enabled 条目算已注册、移除后复查；netprio 临时文件改用 `$D`；NAT/FWD 关闭先写配置再删表/释放 owner，失败不假装成功；补 NAT 重放与 netprio 测试（control 157 项）。
> v2.6.14：P2 收口——`set_conf_many` 多键原子写（端口转发 5 键一次替换、失败恢复旧值）；`diagnose` 增加 `NFT_NAT_STATE/FWD_STATE/IP_FWD_OWNERS` 一致性检查；`uninstall.sh` 支持 `ACE6_DATA` 测试并在 restore 失败时保留重试状态；DAMON 路径用 `$S` 便于测试；开关输入改可聚焦（键盘/读屏可达）；操作提示滚动时置顶；端口转发显示“配置未保存/规则缺失”状态；测试补 DAMON、诊断、卸载与配置保留（control 148 项）。
> v2.6.13：按功能归位收口——网络页含 BBR/CAKE、低延迟/优先应用/弱网、容器 NAT/IP转发、端口转发、网络诊断；性能页 NTSYNC/DAMON；内核能力页 binfmt_misc+指南+配置+接入；监控页控制台/内核计数/进程/归因（`bridgePanel` 是内核计数，不是 veth 网桥；veth 只有 `scripts/veth-bridge.sh`）。去掉端口转发/binfmt 重复“恢复此项”；修正总览过期页面指引；后端 owner/回滚/clear/uninstall 稳健性修复；补文档与校验（版本↔versionCode、唯一ID、标签平衡）。
> v2.6.11：网络功能归位——低延迟优先/优先应用/容器 NAT/IP 转发/弱网优化移到「网络」页「网络开关」；性能页保留 BBR+CAKE/NTSYNC/DAMON；操作提示改为全页面可见；网络页“应用/清除/注册/移除/保存”按钮统一 COUI 样式；端口转发 `nft_forward` 也加入 `nft_forward` IP 转发 owner，清除时释放，与 IP 转发开关/容器 NAT 共享。
> v2.6.10：整体 UI 自适应——流式页面/卡片/标题/状态网格间距与字号（`clamp`）、状态网格自动列数、选择框/输入框可伸缩、按钮/终端/预格式化文本不横向溢出、窄屏 320–380 卡片与标签收紧、`viewport-fit=cover`；宽屏仍居中。
> v2.6.9：修正可切换选项的开关布局——标题/状态/恢复按钮与开关在卡片顶部同一行，说明/详情/选择框占满整行，不再把开关垂直居中挤在长段落旁边；开关尺寸调为 46×28、滑块 22，轨道/滑块更标准。
> v2.6.8：新增独立 IP 转发开关——`ip_forward on|off` 按 owner 与容器 NAT 共享，只加入/释放自己的 owner；关闭时仅在本模块与 NAT 都释放且接管前为 0 才恢复 0；`service.sh` 开机恢复、`restore-all`/卸载清理、状态详情（当前/接管前/Owner）与模拟测试齐全。
> v2.6.7：总览“当前状态”合理重排——保留全部 16 项状态并按「网络与队列 / 内核与内存 / 系统与验证」分组；低延迟、弱网、IP 转发、Wi-Fi、Droidspaces、BBR 回读都保留（Wi-Fi 标注为厂商自带只读；IP 转发无独立开关、只随容器 NAT）；MGLRU 只显示“已启用/未启用”，原始值放 title。
> v2.6.6：修复 FinaSU 2.3.0 下控制命令被误判“失败/已回滚”——`ksu.exec` 多行输出只回最后一行，控制命令改用 base64 单行协议并按行匹配；BBR 开关改按 `BBR_SETTING`（不再跟随当前 CC）；详情“原始CC/队列”改“接管前CC/队列”；总览“当前状态”只保留 6 项核心运行值，开关状态移到性能页对应项，移除 Wi-Fi/Droidspaces/BBR 回读验证等非运行时/重复卡；MGLRU 不再显示长串 0x0001；窄屏标题不再孤字换行；去掉点击方形黑框。
# Ace6 内核功能中心（R2 / uwuAOSP 通用版）

> v2.6.5：状态卡去重——只保留“当前拥塞控制/当前默认队列”（实时 /proc），删除误导的“原始/接管前”独立卡；接管前基准仅在 BBR/CAKE 详情与恢复逻辑中使用。
> v2.6.4：WebUI 性能优化（去掉 sticky backdrop-filter/卡片动画/重阴影、页面切换不重复刷新）；状态文案“原始拥塞控制/默认队列”改为“接管前…”并加恢复基准说明。
> v2.6.3：Kernel Center 增加 P1 只读模板 `nft_template flowtable|synproxy|bridge`、诊断检查与 3 条指南（66→69 项）；不自动应用规则。
> v2.6.2：WebUI 改为 COUI / ColorOS 风格（浅色卡片、绿色强调、圆角层叠、深浅自适应）；保留五页导航、逐项进度/恢复/诊断与全部功能，不改后端逻辑。
> v2.6.1：重写 BBR/CAKE 共享 default_qdisc 管理（保存原始 CC/qdisc、统一期望状态、写后回读、失败回滚、只按记录恢复）；weaknet 改为逐参数事务（缺失/失败/回读失败回滚，状态可 partial）；NAT/端口转发改为临时规则批处理 + 旧表恢复，IP 转发按 owner 共享并恢复；service/uninstall 只恢复模块拥有的设置。`control.sh diagnose`/`restore-all`/`ipfwd` 为只读诊断/恢复接口；旧输出行保留兼容。
> v2.6.1 已把现有卡片归入五页导航（总览/性能/网络/监控/内核能力）与每项独立进度/单项恢复按钮，总览加只读诊断入口；旧控件 ID 与操作保留。仍未做真机验证与完整故障注入矩阵；详见 `RELEASE-NOTES-kernel-center-v2.6.1.md`。

一加 Ace 6（PLQ110 / ossi / SM8750）的 **KernelSU / FinaSU 通用模块**，不是内核补丁，也不是另一套 Root。同一个 ZIP 面向 R2 6.6.118 与 uwuAOSP 6.6.142（原厂或我方 FinaSU 内核）；它不会修改 `boot`、`system` 或内核镜像，只读取状态并用固定命令切换运行时选项。

## 通用性说明

- 本模块不依赖某个内核构建：读取真实 `/proc/version`、`/proc/sys/kernel/osrelease` 与 `/proc/config.gz`，配置搜索和功能状态以当前内核实际返回为准。
- `bridge` 只读标准 `/proc/stat` + `/proc/vmstat` 的累计计数（可运行、上下文切换、换入/换出、主缺页、OOM、回收页数）；不再依赖 R2 专属 `/proc/ace6_health`、reader 或内核 pin。
- **HMBIRD 在 uwu 测试包中只有兼容导出**：功能清单会按 `CONFIG_HMBIRD_SCHED` 显示未编入；`sched-walt.ko` 可加载，但风驰调度和 boost 未实现，不等于完整风驰。
- uwu 上若 `/proc/config.gz` 不存在，配置搜索会缺项；当前 uwu 6.6.142 构建已启用 `CONFIG_IKCONFIG/IKCONFIG_PROC`。
- 折叠说明里标着“R2 构建”的条目，是 R2 日用构建的参考状态；uwu 或其他 Ace6 内核以 config 搜索和实际状态为准。模块不把不存在的功能“变成可用”。
- 它只保证兼容 R2 与 uwu 这两个已验证的 Ace6 内核接口；其他机型/内核需要按同样的运行时接口另验，不是全设备通用。

## 安装和维护

1. 先刷入对应 Ace 6 内核的 AnyKernel3 包并重启，确认 FinaSU 管理器显示 **Built-In**。
2. 在同一 Release 页面下载 `Ace6-Kernel-Center-vX.Y.Z.zip` 与 `Ace6-ChargeKit-*.zip`，在 FinaSU 管理器 → 模块 分别安装（顺序不限），再重启一次。
3. 打开模块卡片上的 **WebUI**。建议保留 WebUI 快捷方式。
4. 内核与模块同页发布、版本对应；内核更新后按需更新模块。卸载时 `uninstall.sh` 会清理本模块配置（`/data/adb/ace6_kernel_center.conf`、`/dev/ntsync` 标记）。

**模块不内嵌进 AK3**：FinaSU 的 AnyKernel3 校验会拒绝任何包含 `module.prop` 条目的 ZIP，因此内核包只含内核与 AK3 脚本，模块以同页独立 ZIP 提供。

## WebUI 显示什么

`usage` 采样挂载类型计数、ZRAM 交换/IO、wlan、USB gadget、MGLRU 掩码与默认 TCP/队列；`who` 查 `/dev/ntsync`、`/dev/kvm`、`/dev/net/tun`、`/dev/fuse`、`/dev/dri/card0`、`/dev/dri/renderD128` 的持有者（PID+进程名）；`modules` 列引用数与被依赖关系；`mounts` 列独立挂载命名空间与非系统挂载归因；`bpf` 读 BTF 头/模块 BTF/LSM/sysctl 与 bpffs pinned 条目；`perapp` 按 uid 读 memcg swap/anon 与 TCP/UDP 套接字；`attribution` 一次返回以上全部；`pid 1234` 查指定进程前 256 个句柄和命名空间，不读取文件内容。瞬时持有、挂载和计数不是业务成功证明；全局共享功能（BBR/PSI/MGLRU/ZRAM 等）无法归因到单个应用。`bridge` 读取调度和 VM 累计值。会话记录不持久化。

模块不再生成 reader，也不再依赖内核里的 `/proc/ace6_health` pin；`bridge` 全部走通用 `/proc`，模块与内核可以独立更新。没有增加写接口或改变 SELinux。

v1.3.1 打开页面时仅读一次基础状态。展开运行证据、内核计数、内核能力时分别读取一次；折叠重开会刷新。首次 config 查询也可加载能力，后续搜索使用页面缓存。只有 watch 主动开启后才定时采样，切后台即停，不自动恢复。之前明确开启的开机设置不受影响。可搜索所有返回的配置项，包括未启用项和参数。缺项、权限不足或数据不完整不推断为关闭。运行证据仅代表接口可见，不保证应用获授权。

- **真实内核身份**：读 `/proc/sys/kernel/osrelease` 和 `/proc/version`，不是可能被 SUSFS 伪装的 `uname`。
- **当前状态（总览，全部 16 项，分三组）**：网络与队列（当前 CC/队列、CAKE、低延迟、弱网、容器 NAT）、内核与内存（NTSYNC 驱动/节点、ZRAM、MGLRU、DAMON 回收/排序）、系统与验证（Wi-Fi 驱动、Droidspaces、IP 转发、BBR 回读验证）。网络开关（BBR/CAKE、低延迟/优先应用/弱网、容器 NAT、IP 转发）和端口转发在「网络」页；NTSYNC/DAMON 在「性能」页；binfmt 在「内核能力」页。Wi-Fi 是系统自带的厂商模块（vendor_dlkm），只读展示；IP 转发有独立开关，并与容器 NAT/端口转发按 owner 共享；低延迟、弱网、DAMON、CAKE、容器 NAT、IP 转发的开关与恢复在对应页面，BBR/CAKE 回读在详情。
- **功能清单**：FinaSU、SUSFS、Droidspaces、NTSYNC、NTFS3、SquashFS、USER_NS、Netfilter、BBR/FQ、ZRAM/MGLRU、KVM、USB gadget 等，并写明用什么软件接入。
- **功能模块说明**：v1.4.0 新增按功能分组的折叠说明，逐项写明用途、默认状态和限制。默认折叠，展开只显示本地说明，不读取内核、不触发健康接口核验，也不会启用任何功能。

本批日用构建新增编入 `DAMON_PADDR`、`DAMON_RECLAIM`、`DAMON_LRU_SORT`；DAMON 主动回收/冷热排序默认不运行。现有 ZRAM、ZRAM writeback 和厂商 hybridswap 均不改动。Perfetto 属于系统用户态工具，内核只提供 tracepoints，模块不自动启动采集。KSM、ZSWAP、OSNoise 和 Timerlat 都会改变原厂模块 CRC，暂不进入日用构建，保留为独立实验。

v1.5.0 为 `DAMON_RECLAIM`、`DAMON_LRU_SORT` 提供受控运行开关：默认关闭，只在对应的 `/sys/module/*/parameters/enabled` 可写时开放；操作前确认，写入后回读，用户主动开启的设置由 `service.sh` 在下次开机恢复。KSM、ZSWAP、OSNoise 和 Timerlat 暂不提供开关，留作独立的 ABI 兼容待办。

v1.5.4：BBR 增加 V3/V1 互斥选择，默认 BBRv3；保留 BBRv1。关闭 BBR+FQ 仍恢复 `cubic` / `pfifo_fast`；开机恢复按保存的版本执行。

v2.0.0：Bridge 去掉 `/proc/ace6_health` 配对和 reader 生成，统一 `/proc`；模块与内核解耦。

v2.2.4：移除 KSM/ZSWAP/MPTCP 的无效开关与状态行（未编入项只在 guide 说明），MPTCP 等不再有开关；修复状态显示：`/sys/kernel/security/lsm` 不可读时回退到 CONFIG_LSM 并区分活动/默认，Landlock 状态单独显示；MGLRU 掩码显示为“已启用/未启用”；guide 徽标按实际 config 动态更新（DAMON/NTSYNC/KVM/Landlock）；

v2.2.3：模块与内核改为同页分开发布（不内嵌 AK3，避开 FinaSU 对 `module.prop` 的校验）；说明/WebUI 提示同步；

v2.2.2：文档/WebUI 提示同步“内核与模块单包”；自带 veth-bridge.sh 与 nft 1.0.9 说明修正；

v2.2.1：新增 veth+bridge 容器网络现成脚本（IPVLAN L3S 替代）；nftables 常用表达式说明更新；模块自带 nft 1.0.9 用户态（bin/nft + lib/ musl 库）；

v2.2.0：新增 CAKE 默认队列开关；（历史）KSM/ZSWAP/MPTCP 开关随后在 v2.2.4 移除；nftables 与 IPVLAN（L2/L3）通过 ABI 布局保护编入；FANOTIFY/CGROUP_PIDS 未编入；功能说明扩充到 94 项；不再单独发模块包（读 `/sys/kernel/mm/ksm/run`、`/sys/module/zswap/parameters/enabled`、`/proc/sys/net/mptcp/enabled`），确认后写入、回读、保存并开机恢复；当前状态与功能列表同步显示；`features` 增加 roadmap 新增配置项。

v2.1.4：功能列表徽标按已读取的 config 动态计算（已编入/未编入/模块化/部分编入，未读到配置时沿用内置说明）；抽出 `beginAction()` 复用 BBR/NTSYNC/DAMON 的禁用与占用流程；`snapshot` 的已加载模块列表改为计数 + 前 80 项；`mounts` 过滤 PID 1 与系统挂载点。

v2.1.3：归因面板合并为一次 `attribution` 调用（原先 5 次）；删除 `usage` 里与 `modules` 重复的模块引用行；清理过时“配对核验”和“ZRAM 已内建”文案。

v2.1.2：`bpf` 报告扩展：BTF 头（魔数/版本/大小）、`/sys/kernel/btf` 模块 BTF 数量与样例、活动 LSM、`unprivileged_bpf_disabled`/`bpf_stats_enabled` sysctl、bpffs pinned 条目。

v2.1.1：新增 `perapp` 读时快照：按 uid 汇总 per-app memcg 的 swap/anon（如 `/dev/memcg/apps` 或 `/sys/fs/cgroup/apps` 存在）和 TCP/UDP 套接字数量，并用 `/data/system/packages.list` 映射包名；路径不存在时明确提示。

v2.1.0：新增使用归因（who 扩展设备节点 + 进程名、modules 模块依赖与引用、mounts 独立挂载命名空间与非系统挂载归因、bpf pinned 条目）；新增“归因”面板与对应控制台命令。只做可观测的归因，全局功能（BBR/PSI/MGLRU/ZRAM 等）无法归因到单个应用。

v2.0.1：修复 BBRv1 切换失败：`control.sh bbr on <bbr3|bbr>` 之前丢掉版本参数，总是写回保存的 bbr3；现在正确传版本。BBR 关闭时选择 BBRv1 会通过 `bbr_version` 保存，不再被重置成 bbr3。

v1.5.5：BBR+FQ 开关改为**跟随当前实际内核状态**（内核默认 `bbr3`+`fq` 时会显示开启）；关闭后保存 `BBR=off`，重启仍保持 `cubic`/`pfifo_fast`，不会再被内核默认顶回。

## 可以切换的选项

以下开关都按 owner/回读/失败回滚管理，设置写入 `/data/adb/ace6_kernel_center.conf`，由 `service.sh` 开机恢复；WebUI 只执行固定动作。完整说明见页面内每项下方：

| 选项 | 在哪一页 | 作用 / 注意 |
|---|---|---|
| BBR 拥塞控制 | 网络 | 只切 `bbr3`/`bbr`；CAKE 关闭时同时写 `fq`；关闭按接管前 CC/队列恢复，不写死 cubic/pfifo_fast。 |
| CAKE 默认队列 | 网络 | 把 `default_qdisc` 设为 `cake`；可与 BBR 叠加；关闭按 BBR 依赖/接管前队列恢复；无记录不猜。 |
| 低延迟优先 / 优先应用 | 网络 | nft DSCP 标记（DNS/游戏/语音 UDP），可只给指定 UID 标 EF；实验性，不替代 CAKE/BBR。 |
| 弱网优化 | 网络 | 批量写 TCP 恢复参数（MTU 探测/重传/PLB 等）；逐参数回读，失败整理回滚，不改善信号。 |
| 容器 NAT（nft） | 网络 | 给 `br-ace6` 做 MASQUERADE/FORWARD，获取 `nft_nat` IP 转发 owner；只动自有 `ace6_nat` 表。 |
| IP 转发 | 网络 | 独立开关，与容器 NAT/端口转发按 owner 共享；关闭只释放本模块 owner，接管前为 1 时保持 1。 |
| 端口转发（DNAT） | 网络 | 外部端口 → 内网 IPv4:端口；获取 `nft_forward` IP 转发 owner；清除删表并释放 owner；`恢复此项` 已去掉，用“清除”。 |
| NTSYNC 设备节点 | 性能 | 给 Wine/Proton 等使用；只建 `/dev/ntsync`（0666），不加载驱动；默认关闭。 |
| DAMON 主动回收 / 冷热排序 | 性能 | 写对应 sysfs 参数；默认关闭；只在内核编入且可写时开放。 |
| binfmt_misc（QEMU/Box64） | 内核能力 | 注册 x86_64 ELF 解释器；错误路径会阻止 x86_64 程序运行，用“移除”或重启恢复；不涉及网络。 |

## 为什么有些功能不能关

| 功能 | 能做什么 | 模块内为什么不能切换 |
|---|---|---|
| FinaSU / SUSFS | 在 FinaSU 管理器里管理 Root、模块、SUSFS 规则 | 这是内核和 FinaSU 管理器的能力，重复接管会冲突；模块只展示状态 |
| NTFS3 / SquashFS | Root 下用 `mount -t ntfs3` / `mount -t squashfs` | 文件系统支持编译进内核；不用某个文件系统不需要“关闭”配置 |
| USER_NS / HMBIRD / KVM / Binfmt | 容器、调度或兼容层按需使用 | 编译期功能，运行时没有统一的安全关闭接口 |
| Netfilter `recent` / `LOG` | 用 `iptables` / `ip6tables` 写规则 | 规则可以按需增删，但一键关闭容易影响现有网络；本模块只显示已支持 |
| ZRAM / MGLRU | 查看当前值；由系统自动使用 | 重置 ZRAM 或改回收策略有风险，不提供一键切换 |
| SMB/CIFS | 查看 CONFIG_CIFS | 模块不安装文件系统驱动 |

## 内核功能与软件对应

- **FinaSU**：FinaSU 管理器 APK；Root、模块、内置 FolkZygisk、Sui、NoMount、SUSFS 控件都在管理器里。
- **SUSFS**：FinaSU 管理器中的 SUSFS 页面；不需要另装 SUSFS 模块。
- **Droidspaces**：Droidspaces App + Linux rootfs；本模块不负责启动或停止容器。
- **NTSYNC**：支持 NTSYNC 后端的 Wine/Proton，且需要可访问的 `/dev/ntsync`。
- **NTFS3 / SquashFS**：Root shell 或支持 Root 挂载的文件管理器，用 `mount` 使用；普通文件管理器不一定自动识别。
- **Netfilter recent/LOG**：`iptables` / `ip6tables`；图形化可用基于 iptables 的防火墙，但 VPN 类防火墙不一定会调用这些模块。
- **BBR/FQ**：本模块 WebUI 或 Root 下 `sysctl`；默认仍可能是 `cubic`/`pfifo_fast`。
- **WireGuard**：Linux 容器/Root 工具里的 `wg` 才会用内核实现；Android 官方客户端一般使用用户态实现。
- **ZRAM/MGLRU**：系统自动使用，不需要 App；本模块只读当前值。
- **KVM / binfmt_misc / USB gadget**：需要 QEMU、容器/QEMU 用户态或 USB gadget 配置工具；设备节点权限另算。

## 仓库内构建和验证

模块源码位于 `module/ace6_kernel_center/`。在本仓库根目录运行：

```sh
python3 -B module/validate.py
python3 -B module/build.py --out /path/to/new/output
(cd /path/to/new/output && sha256sum -c module.sha256)
```

`validate.py` 检查 `module.prop`、Shell 语法、WebUI 入口、本地资源和固定动作约束；可用 Node 时还会执行 `node --check`。不会编译 C 代码或修改手机。

GitHub Actions 的 `build` 模式会额外运行 `module` job，产出 `Ace6-Kernel-Center-vX.Y.Z.zip` 和校验文件，作为独立检查 artifact 保留 7 天。发布走统一 `ace6-release.yml`：同一个 Release 页同时放 R2 内核、uwu 内核、Kernel Center ZIP 与 ChargeKit ZIP；模块版本独立但与该页内核配套。

## 边界

本模块面向已刷入 Ace 6 自定义内核的 Root 环境，不提供 Root、不安装内核模块、不改分区、不改 SELinux。WebUI 以 Root 执行固定命令，输入仍应视为不受信任；不要安装来源不明的修改版。NTSYNC 节点和 BBR/FQ 只是运行时选项，不能据此推断网络或性能问题已解决。

## 功能同步规则

内核增加或删除功能时，本模块必须同步更新，不能只改内核：

- **编译支持**、**当前启用**、**实际使用**三种状态要分开显示；没有运行时接口的功能只读展示，不提供假开关；
- 只有存在明确内核接口的功能才允许增加运行时开关，并带读回、失败提示和恢复路径；
- 内核配置、CI 门禁、`R2-FEATURES.md` 与本模块的状态/文案要一起修改；
- 涉及 OPLUS 充电节点、voter 或 DTBO 时，也要同步检查独立的 `Ace6-ChargeKit` 模块；
- 大量构建、ABI/布局检查、回归和打包交给 GitHub Actions，本地结果不替代仓库门禁。


## 发布方式

- 内核与模块仍可在 `ace6-<version>` 预发布同页获取、分开安装；Kernel Center 也单独发布 `kernel-center-v2.6.x-test` 预发布（ZIP、source ZIP、SHA256SUMS、RELEASE-NOTES）。
- 安装顺序：刷内核 AK3 → 重启 → FinaSU 管理器 → 模块安装 Kernel Center ZIP（ChargeKit 同页/独立发）→ 重启。
- 本版 Kernel Center 独立预发布为 `kernel-center-v2.6.14-test`；`module.sha256` 对模块 ZIP，`SHA256SUMS` 同时含模块与 source ZIP。历史 Release 保留作回退记录。

## 开关与功能说明（v2.2.0）

- **有模块开关**：BBR+FQ、CAKE 默认队列（可单独开启，也可在 BBR+FQ 上叠加：开启 CAKE 会把 fq 替换为 cake，关闭按 BBR 状态恢复 fq/pfifo_fast）、低延迟优先（nft DSCP；可按应用包名→UID 优先，需配合 CAKE 才有本机队列效果）、弱网优化（TCP 参数，可还原）、NTSYNC 节点、DAMON 回收/排序。
- **nft 受控模板**：容器 NAT（`inet ace6_nat`，br-ace6/192.168.66.0/24；不要与 veth-bridge.sh 的 iptables nat on 同时用）；端口转发 DNAT（`inet ace6_fwd`，单条 IPv4 规则，可清除）；P0/P1 模板 `nft_template ingress|arp|fib|flowtable|synproxy|bridge` 只打印，不自动应用；不触碰 Android netd 表。
- **binfmt_misc 注册**：WebUI 选 QEMU x86_64/Box64 并填解释器绝对路径（如 Termux），写 `ace6-qemu-x86_64`/`ace6-box64`；固定 x86_64 ELF 魔数；重启由 service.sh 恢复；错误路径会阻止 x86_64 ELF 运行，重启可清除。
- **网络诊断**：WebUI 展开「网络诊断」看 tc 队列、路由、ss、nft 表/规则、弱网参数、设备节点、binfmt_misc 与可挂载文件系统（只读）；`tools` 查看 nbd-client/usbip/mount.nfs4/setfacl/tc/nft 是否存在；`tc_template` 只读查看 flower 示例。
- **可靠性（v2.6.1）**：`STATE` 记录 `ORIG_TCP_CC`/`ORIG_QDISC`/`ORIG_IP_FORWARD`；`control.sh bbr|cake` 共享期望队列（CAKE 优先，其次 BBR 的 fq，关闭时回原始值），写入失败回滚；`weaknet` 单参数备份/回读/回滚；`nft_nat`/`nft_forward` 通过 `nft -f` 批量替换并在失败时恢复旧表；`restore-all` 供卸载恢复；`diagnose` 只读输出 CHECK|RESULT|VALUE|EXPECTED|EVIDENCE|FIX。
- **挂载助手**：`scripts/mount-share.sh`（SMB/NFS/NFSv4/ISO/Btrfs/XFS/ext4/exfat/ntfs3；`nfs4` 支持 4.1/4.2，`fs` 支持 `ACL=1`；手动 CLI，需 root，SELinux 可能拒绝，失败看 dmesg）。KSM/ZSWAP/MPTCP 未编入且不提供开关，只在说明中标注原因。
- **状态读取**：`/sys/kernel/security/lsm` 不可读时用 `CONFIG_LSM` 作为默认列表并明确标注“活动列表未读取”；MGLRU 显示“已启用/未启用”；DAMON/NTSYNC/KVM/Landlock 的 guide 徽标按实际 config 更新。
- **编入但无模块开关**（由 mount / ip / nft / tc / usbip / 插入设备使用）：NFS、CIFS/SMB、Btrfs、XFS、ISO9660、UDF、NBD、io.latency、MACVLAN、IPVLAN（仅 L2/L3）、VXLAN、vhost-net、virtio-net、USB/IP、USB 串口（FTDI/CH341/CP210X/PL2303）、USB ACM、nftables 核心 + inet/ipv4/ipv6、Landlock。
- **未编入 / P1 独立实验**：KSM、ZSWAP、MPTCP、FANOTIFY、CGROUP_PIDS；IPVLAN L3S 关闭；nftables 的 bridge 族、flow offload、SYNPROXY 仍不在日用构建，独立实验分支验证中；P0 的 XFRM/DUP/FIB/netdev/ARP 与 tc P0 已编入。


## veth + bridge（IPVLAN L3S 替代，v2.2.1）

- 原厂内核已内建 `VETH` / `BRIDGE` / `NET_NS`，无需再改配置；IPVLAN 保留 L2/L3，L3S 关闭。
- 需要宿主机 conntrack/NAT 的容器场景，直接用模块自带脚本（root 下执行）：
  ```
  sh /data/adb/modules/ace6_kernel_center/scripts/veth-bridge.sh up <容器PID>
  sh /data/adb/modules/ace6_kernel_center/scripts/veth-bridge.sh nat on
  sh /data/adb/modules/ace6_kernel_center/scripts/veth-bridge.sh status
  sh /data/adb/modules/ace6_kernel_center/scripts/veth-bridge.sh nat off
  sh /data/adb/modules/ace6_kernel_center/scripts/veth-bridge.sh down <容器PID>
  ```
- 默认：网桥 `br-ace6`，宿主 `192.168.66.1/24`，容器 `192.168.66.2/24`；多容器用第二个参数指定容器 IP（如 `192.168.66.3/24`）。
- `up` 会创建网桥、veth 对（`vh<PID>` / `vc<PID>`），把容器端移入 `/proc/<PID>/ns/net` 并配置地址与默认路由；`nat on` 开启 `ip_forward` 并添加 MASQUERADE / FORWARD 放行规则（`nat off` 移除规则，`ip_forward` 保持原值）；`down` 删除宿主侧 veth（网桥保留）。
- 容器 DNS、`/etc/resolv.conf`、rootfs 由容器运行时负责；脚本依赖原厂 `/system/bin/ip`、`nsenter`、`iptables`，未实机验证，SELinux/路由表异常时看报错。


## 自带 nft 用户态（v2.2.1）

- Android 默认没有 `nft` 命令；模块已打包 Alpine 3.20 aarch64 的 `nftables 1.0.9`（`bin/nft.bin`）及 musl 运行库（`lib/`），由 `bin/nft` 包装脚本调用。
- 用法（root）：
  ```
  NFT=/data/adb/modules/ace6_kernel_center/bin/nft
  $NFT list ruleset
  $NFT add table inet test
  $NFT add chain inet test input '{ type filter hook input priority 0; policy accept; }'
  ```
  或临时把模块 `bin` 加入 PATH：`export PATH=/data/adb/modules/ace6_kernel_center/bin:$PATH`。
- 支持的表达式：ct/nat/masq/redir/log/limit/reject/compat/hash/socket/tproxy/xfrm/osf/quota/queue/numgen/connlimit/tunnel 等（flow offload、netdev/ARP/bridge 族、FIB、SYNPROXY 未开）。
- 第三方二进制说明见 `NOTICE-nftables.txt`；未在真机验证，若 SELinux/内核接口报错请反馈。


## 推荐工具 / 接入方式（按功能）

| 功能 | 推荐工具 / 接入方式 |
|---|---|
| 风驰 HMBIRD | 无需 App；Scene 等调度工具可看负载（sched-walt.ko 由原厂/系统加载） |
| 高精度影子 tick | 无需 App（风驰内核自动） |
| UCLAMP | 无需 App（调度器自动） |
| EAS / Schedutil | 无需 App；Scene/系统性能模式可干预调频 |
| Scene 调度 | Scene（第三方调度 App） |
| MGLRU | 无需 App（内核自动）；可看 /sys/kernel/mm/lru_gen/enabled |
| ZRAM | 无需 App；可看 /proc/swaps、/sys/block/zram0 |
| PSI | 无需 App；读 /proc/pressure/* |
| DAMON 热度采样 | 无需 App；DAMON sysfs/自备 damon 工具 |
| DAMON_PADDR | 无需 App（DAMON 基础） |
| DAMON_RECLAIM | 模块开关（可切换选项） |
| DAMON_LRU_SORT | 模块开关（可切换选项） |
| KSM | 未编入、无开关；无需 App |
| ZSWAP | 未编入、无开关；无需 App |
| Perfetto / FrameTimeline | perfetto 命令行 + Perfetto App / Android Studio Profiler |
| OSNoise | trace-cmd / ftrace（需自备；本构建未编入） |
| Timerlat | trace-cmd / ftrace（需自备；本构建未编入） |
| Bridge 内核计数 | 模块「内核计数」面板 |
| watch / status | 模块 WebUI / 控制台 |
| KVM / Gunyah | QEMU（Termux 等）需 /dev/kvm；模块只读状态 |
| BBR + FQ | 模块开关；测速用 Speedtest/云测速；排查看模块「网络诊断」 |
| FQ-CoDel | `tc qdisc` 手动；模块「网络诊断」可看当前队列 |
| CAKE 队列 | 模块开关（可配合 BBR）；网络诊断看 qdisc；进阶用 `tc qdisc`（不默认改 wlan0） |
| nftables | 模块自带 nft：/data/adb/modules/ace6_kernel_center/bin/nft（Android 无内置 nft） |
| IPVLAN | `ip link add ... type ipvlan`（iproute2）；容器用 Droidspaces |
| MACVLAN / VXLAN | `ip link add ... type macvlan|vxlan`（ip 命令） |
| vhost-net / virtio-net | QEMU/虚拟机工具（如 Termux QEMU） |
| USB/IP | 电脑端 usbip 工具；Android 无内置 usbip 命令 |
| MPTCP | 未编入、无开关；无需 App |
| WireGuard / TUN | WireGuard 官方 App / 第三方 VPN |
| Netfilter recent / LOG | iptables/ip6tables + dmesg/logcat 查看日志 |
| 低延迟优先（DSCP） | 模块开关（自带 nft）+ 建议开 CAKE；网络诊断看规则 |
| 弱网优化 | 模块开关；网络诊断或 cat /proc/sys/net/ipv4/tcp_* 查看 |
| 容器 NAT（nft） | 模块开关（inet ace6_nat）+ veth-bridge.sh；不要与 veth-bridge.sh nat on 同时用 |
| 端口转发（nft DNAT） | 模块「nft 端口转发 / binfmt_misc」卡片（inet ace6_fwd） |
| binfmt_misc 注册助手 | 模块「nft 端口转发 / binfmt_misc」卡片；解释器用 Termux 的 qemu-x86_64 / box64 |
| F2FS 压缩 | 无需 App；由系统/文件属性与挂载策略管理 |
| NTFS3 / exFAT | 系统文件管理器 / MiXplorer / Solid Explorer；或模块 mount-share.sh |
| SquashFS / EROFS | 只读挂载（mount）；镜像工具 |
| OverlayFS | 容器运行时 / Droidspaces |
| EXT4 / F2FS / UFS | 系统自身；无需 App |
| NFS / CIFS | 模块 mount-share.sh；MiXplorer / Solid Explorer / Termux |
| Btrfs / XFS | 模块 mount-share.sh fs；Android 无 btrfs-progs/xfsprogs |
| ISO9660 / UDF | 模块 mount-share.sh iso 或 fs；MiXplorer / Solid Explorer |
| NBD 网络块设备 | nbd-client（Android 未内置；需 Termux/静态二进制） |
| 块 I/O 延迟控制 | cgroup v2 io.latency（容器/脚本设置） |
| Droidspaces | Droidspaces App |
| 命名空间 / VETH / Bridge | Droidspaces；ip 命令 |
| veth+bridge（L3S 替代） | 模块 scripts/veth-bridge.sh |
| PIDs cgroup | 未编入、无开关；无需 App |
| BINFMT_MISC | Box64 / QEMU user（如 Termux 安装）+ binfmt_misc 注册；模块诊断可看 |
| NTSYNC 设备节点 | 模块开关；Wine/Proton 类前端（如 Winlator/GameHub） |
| KVM | QEMU（Termux 等）；无 /dev/kvm 则不可用 |
| USB Gadget | Android USB 网络共享/文件传输或 gadget 配置工具 |
| USB 主机视频 / 音频 | 外接 UVC 摄像头/USB 声卡 + 支持该设备的 App |
| 游戏手柄 HID | 手柄直连，Android 输入栈 |
| USB 串口 / CH341 / CP210X / PL2303 | Serial USB Terminal / USB Serial Terminal / Termux + screen |
| FinaSU / SUSFS | FinaSU 管理器 |
| SELinux | 系统；无模块开关 |
| BPF LSM / BTF | bpftool（自备）/ Perfetto；模块诊断只看 BTF |
| FS-verity / 存储加密 | 系统设置；无需 App |
| Landlock LSM | 应用沙箱/系统；无模块开关 |
| fanotify | 未编入、无开关；普通应用用 inotify |
