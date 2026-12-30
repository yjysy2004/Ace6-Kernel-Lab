# 网络优先（抢网）与弱网优化：评估与实现

## 参考模块与源码仓库

- **VANTA TCP / tcp_optimiser v2.5**（上传包内 `author=CANGUE`，上游为 [fatalcoder524/TCP_Optimiser_Module](https://github.com/fatalcoder524/TCP_Optimiser_Module)，无 LICENSE 文件）：
  - 可取思路：按当前出口接口（Wi-Fi / 蜂窝）切换拥塞算法与 qdisc；用本地 `tc` 二进制探测并设置 qdisc；qdisc watchdog 防 netd 回改；去掉 `system.prop` 里过于激进的参数。
  - 未采纳：替换 wlan0 根队列（本机 wlan0 是厂商 HTB + ppq WMM，还有 netd clsact BPF，直接换会破坏 WMM/网络共享）、`initcwnd/initrwnd` 路由改写、16MB 级 TCP 缓冲、tcp_ecn、keepalive 300/15/5、rto_max 8–15s、过时的 `tcp_fack/tcp_thin_*/tcp_collapse_max_bytes` 等；PLB 仅在内核存在节点时写入 `tcp_plb_enabled=1`（其余子项本机缺失则跳过）。
  - 因上游无 LICENSE，不复制其脚本/代码，只参考参数与设计。
- **VinNet / VinNetPlus**（[Vinzz1234567890/VinNet](https://github.com/Vinzz1234567890/VinNet)，Apache-2.0；上传包是 CANGUE 的汉化/适配版）：
  - 可取思路：每个开关写后回读；`tcp_slow_start_after_idle=0`、`tcp_mtu_probing`、`tcp_fastopen`；Wi-Fi 低延迟/扫描/双网待命等属于 Android 框架设置或原生采集器/守护，不属于内核模块职责。
  - 未采纳：`wifi_force_low_latency_mode`、`network_avoid_bad_wifi`、`mobile_data_always_on`、BLE/Wi-Fi 扫描节流、5G-A 驻留、双网 boost、下载加速、原生采集器——依赖具体 ROM/驱动与用户态服务，跨设备不一致，且部分有副作用。
- 结论：内核侧只做**可回读、可还原、可解释**的两档：低延迟优先（nft DSCP 标记，配合 CAKE）、弱网优化（少量 TCP sysctl）。

## 已实现（Kernel Center v2.3.0）

### 低延迟优先（默认关闭）
- 用模块自带 nft 在 `inet ace6_prio` 的 output 链（priority mangle）标记 DSCP：
  - UDP/TCP 53（DNS）：EF；
  - UDP 3074、3478-3480、4380、27015-27030（常见游戏/语音/STUN）：EF；
  - 其余 UDP 除 443/80（QUIC）：AF41。
- **不替换** wlan0/rmnet 的根队列；wlan0 目前是厂商 HTB+ppq WMM 与 netd BPF，不能动。
- 需要 CAKE 才会在本机队列生效（CAKE diffserv 按 DSCP 分类；建议同时开启 CAKE）；对路由器/AP/运营商是否尊重 DSCP 不保证，不能控制其他设备。
- 真机验证：nft 建表成功；`nft list table inet ace6_prio` 规则正确；关闭可删除表。

### 弱网优化（默认关闭）
- 开启时保存原值到 `/data/adb/ace6_kernel_center.weaknet.prev`，写入：
  `tcp_mtu_probing=1`、`tcp_syn_retries=4`、`tcp_retries2=12`、`tcp_fastopen=3`、`tcp_slow_start_after_idle=0`；若存在再写 `tcp_plb_enabled=1`（本机存在），`tcp_plb_idle_retransmit_rounds=2`、`tcp_plb_retransmit_threshold=3`（本机缺失则跳过）。
- 关闭时按 prev 文件恢复原值并删除 prev；service.sh 开机按配置恢复。
- 真机验证（R2 6.6.118）：开启后 `tcp_retries2 8→12`、`tcp_fastopen 0→3`、`tcp_slow_start_after_idle 1→0`、`tcp_plb_enabled 0→1`；关闭后全部回到原值（mtu 1、syn 4、retries2 8、fastopen 0、slow 1、plb 0）。
- 局限：只改善传输层重传/恢复/排队；射频、Wi-Fi 省电/漫游/聚合、基带与运营商调度不在这里，改不了信号；`tcp_retries2=12` 比本机原值 8 更“耐心”，断网时失败更慢，关掉即恢复。

## 后续可评估（未做）
- 按应用 UID 标记 DSCP（读 packages.list，WebUI 勾选游戏/语音 App），比端口/协议更精准；需 UI 与 UID 变化处理。
- 接口级 `tc qdisc` 与 watchdog：只对可控接口（如新建 veth/容器网卡）做；不默认碰 wlan0/rmnet。
- 框架侧设置（Wi-Fi 低延迟、避免坏 Wi-Fi、扫描节流）做成单独开关并注明 ROM 依赖，不与内核模块混在一起。


## 上游跟踪（v2.3.0 起）

- `baseline/refs.lock.json` 锁定两个参考模块的 release tag、commit、分支与当时分支头：
  - `tcp-optimiser`：`fatalcoder524/TCP_Optimiser_Module` `v2.5` / `f707d2bd` / main `775ad1e7`（无 LICENSE，仅参考思路/参数，不复制代码）。
  - `vinnet`：`Vinzz1234567890/VinNet` `v1.2.8` / `3feca876` / Release `e601e51d`（Apache-2.0；VinNetPlus 是 CANGUE 第三方适配版）。
- 检查：`python3 -B baseline/refs.py check`（只读；release 或分支变化会给出 compare 链接）。
- 更新：`python3 -B baseline/refs.py update-<id> --out review` 生成 `baseline/refs.lock.json` 候选补丁；审核上游差异后再决定是否：
  - 在 `module/.../scripts/control.sh` 的 `netprio` 调整端口/协议/DSCP 规则；
  - 在 `weaknet` 调整 sysctl 清单/目标值（保持“保存原值可还原”）；
  - 更新本文件与 `module/RELEASE-NOTES-*`，重建 KC 并重发统一 Release 页。
- 自动检查：Actions `r1.yml` 的 `check` 模式跑 `upstream.py check` + `refs.py check`，产物 `ace6-upstream-review-*`。


## v2.4.0 扩充：UID 优先级、诊断、挂载助手、推荐工具

- **按应用 UID 优先**：低延迟优先新增「优先应用（按 UID）」输入（包名逗号分隔）；从 `/data/system/packages.list` 解析 UID，nft `meta skuid` 标 EF（IPv4/IPv6），优先于 UDP 端口规则；保存后若已开启则重建表。真机验证 `com.tencent.mm,com.tencent.tmgp.sgame` → `meta skuid { 10500, 10471 }` 规则正确。
- **网络诊断**：`control.sh netdiag` + WebUI 面板，只读 tc（wlan0/rmnet）、ip 地址/路由、ss、nft 表与 `ace6_prio` 规则、弱网参数、设备节点、binfmt_misc、可挂载文件系统。
- **挂载助手 `scripts/mount-share.sh`**：SMB（`SMB_PASS` 环境变量）、NFS、ISO（losetup + iso9660）、btrfs/xfs/ext4/exfat/ntfs3、umount、list；需 root，SELinux/ROM 可能拒绝；未做真机远端挂载验证（仅语法/CLI 验证）。
- **推荐工具/接入**：每条 guide 说明与 README 表格都补了工具建议（nft 用模块自带二进制、SMB/NFS 用 mount-share.sh/MiXplorer/Solid Explorer、USB 串口用 Serial USB Terminal/Termux、binfmt_misc 用 Box64/QEMU、NBD 需自备 nbd-client、KVM 用 QEMU 等）；未打包的第三方工具不自动安装。
- 参考仓库与许可仍按 `baseline/refs.lock.json` 跟踪；UID 优先级受 VinNet 按应用 profile 启发，nft 规则/诊断属于本模块自有实现。


## v2.5.0：nft 受控模板与 binfmt 注册

- **容器 NAT（nft）**：开关写 `inet ace6_nat`（`ip saddr 192.168.66.0/24 oifname != "br-ace6" masquerade` + forward 放行）；对应 veth-bridge.sh 的 br-ace6/192.168.66.0/24；不要与 veth-bridge.sh `nat on` 的 iptables 规则同时开。真机建表/清除验证正常。
- **端口转发（DNAT，IPv4）**：表单写 `inet ace6_fwd`（`tcp|udp dport <port> dnat ip to <ip>:<dport>`），严格校验参数，可清除；真机 set/clear 验证正常。
- **binfmt_misc 注册**：QEMU x86_64 / Box64 两个固定 x86_64 ELF 魔数模板，解释器路径需可执行；命名 `ace6-qemu-x86_64` / `ace6-box64`；service.sh 开机恢复；错误路径会阻止 x86_64 ELF 执行（重启清除）。真机只验证非法路径拦截与脚本语法，未真实注册。
- **USB/IP、NBD**：设备无 usbip/nbd-client；Linux usbip 通常需电脑端，NBD 需自备 nbd-client/Termux；诊断面板列出节点/文件系统与工具建议，不打包二进制。
- guide 60→63 项，全部附推荐工具/接入；`baseline/refs.lock.json` 继续跟踪两个参考模块上游。
