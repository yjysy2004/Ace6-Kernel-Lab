# Ace6 内核功能中心 v2.3.0

- 新增「低延迟优先（实验，默认关闭）」：模块自带 nft 在 `inet ace6_prio` output 链标 DSCP——DNS 与常见游戏/语音 UDP 端口 EF，其余非 QUIC（UDP 443/80）UDP 为 AF41；不替换 wlan0/rmnet 厂商队列；建议配合 CAKE（diffserv）使用。真机验证建表/删表与规则正常。
- 新增「弱网优化（实验，默认关闭）」：保存原值后写 tcp_mtu_probing=1、tcp_syn_retries=4、tcp_retries2=12、tcp_fastopen=3、tcp_slow_start_after_idle=0，以及存在的 tcp_plb_enabled=1（本机另两个 PLB 子项缺失则跳过）；关闭恢复原值；service.sh 开机恢复。真机验证开启/恢复原值正确。
- 新增两个状态格与两个开关键，guide 58→60 项；参考 VANTA TCP（fatalcoder524/TCP_Optimiser_Module）与 VinNet（Vinzz1234567890/VinNet）的公开思路，未复制无许可证代码；评估与取舍见 docs/ace6-kernel-lab/08-network-tuning.md。
- 包含 v2.2.7 的权限修复、v2.2.6 的 BBR+CAKE/CAKE 单独开启、v2.2.5 的状态读取修复。
