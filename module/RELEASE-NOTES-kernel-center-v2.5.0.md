# Ace6 内核功能中心 v2.5.0

- 新增 nft 受控模板：
  - 「容器 NAT（nft）」开关：`inet ace6_nat`，对 br-ace6/192.168.66.0/24 做 MASQUERADE + FORWARD 放行；配合 veth-bridge.sh，不要与 veth-bridge.sh 的 iptables nat on 同时开。
  - 「端口转发（DNAT，IPv4）」表单：`inet ace6_fwd` 单条规则（协议/外部端口/目标 IP/目标端口），可一键清除；参数严格校验，只写自有表。
  - 真机验证：建表/列出/状态回读/清除均正常；`nft list tables` 清除后无残留。
- 新增 binfmt_misc 注册助手：在 WebUI 选 QEMU x86_64 / Box64 并填解释器绝对路径，按固定 x86_64 ELF 魔数写 `ace6-qemu-x86_64`/`ace6-box64`；移除写 `-1`；service.sh 开机按配置恢复；非法路径被拒绝。真机仅验证参数校验，未真实注册（错误解释器路径会阻止 x86_64 ELF，重启可清除）。
- 网络诊断新增这些状态；guide 60→63 项并继续附推荐工具。
- USB/IP、NBD 用户态工具仍不内置（设备无 usbip/nbd-client；Linux usbip 需电脑端，NBD 需自备 nbd-client），诊断与工具建议已给出。
- 包含 v2.4.0（UID 优先级、诊断、挂载助手、推荐工具）、v2.3.0、v2.2.7/2.2.6/2.2.5 修复。
