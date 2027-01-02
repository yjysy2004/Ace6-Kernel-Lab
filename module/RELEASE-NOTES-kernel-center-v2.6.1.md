# v2.6.20（WebUI 左右滑动切页）

- 总览/性能/网络/监控/内核能力五页支持左右滑动切换：左滑下一页、右滑上一页、首尾不循环。
- 只在明显水平滑动（≥60px、|dx|>1.5×|dy|、≤700ms）触发；排除按钮/链接/输入/选择/标签/pre/code/开关/横向滚动区，起点距屏幕边缘 24px 内不接管（留给系统返回手势）。
- 仅挂 touchstart/touchend/touchcancel（passive），不 preventDefault，纵向滚动与点击标签切换不变。
- 版本 v2.6.20 / versionCode 26020；console、control 239 项、validate、build 校验通过；真机手势待验收。

---

# Kernel Center v2.6.1

基于 v2.6.0 独立副本（原始 v2.6.0 未改动，校验清单 `v2.6.0-source.sha256`）。

## 已修复并通过 Host 测试
- **BBR/CAKE 共享队列**：首次修改记录原始 `tcp_congestion_control`/`default_qdisc` 到状态文件；BC 共用期望值（CAKE on → cake；否则 BBR on → fq；都关 → 原始 qdisc）；不再写死 cubic/pfifo_fast；写后回读、失败回滚、配置原子写入；`bbr off`/`cake off` 按原始值恢复。
- **weaknet**：逐参数检查存在性、备份、写入、回读；部分缺失支持并输出 `WEAKNET_MISSING`；写入/回读失败回滚所有已改参数且不保存 on；关闭恢复原值；`weaknet_now` 区分 on/partial/off/missing。
- **NAT/端口转发**：`nft -f` 批量替换自有表，失败恢复旧表；仅删除自有表 `ace6_nat/ace6_fwd`；IPv4 严格校验；IP 转发增加 owner 共享文件与原始值恢复，veth-bridge 的 NAT 共用 owner；NAT 关闭不误关其他依赖的 IP 转发。
- **service/uninstall**：移除无条件 cubic/fq/pfifo_fast；只恢复配置明确启用的功能并记录失败日志；uninstall 调用 `restore-all`，清理自有规则/节点/配置/临时文件，不碰其他模块规则和用户文件。
- **诊断/状态**：新增 `diagnose`（只读）与 `restore-all`；功能命令保留旧输出并追加 `STATUS/SUPPORTED/ENABLED/VERIFIED/EFFECTIVE/ERROR_CODE/MESSAGE` 协议行。
- **WebUI 五页整理**：新增总览/性能/网络/监控/内核能力页签，按页显隐现有卡片；总览含只读诊断按钮，`diagnose` 输出 `CHECK|RESULT|VALUE|EXPECTED|EVIDENCE|FIX`；所有旧控件 ID 保留，旧控制台/开关仍可用。
- **额外故障注入**：配置写失败回滚系统接口、qdisc 写失败回滚 CC、weaknet 重复开启不覆盖原始快照、veth-bridge NAT 共用 IP 转发 owner（mock iptables/ip）；DAMON/NTSYNC/binfmt 也追加统一结果协议行。
- **补充（续）**：`status()` 全部改为 `$P/$S` 可覆盖路径并追加 `ORIG_*`/`BBR_SUPPORTED/VERIFIED`/`IP_FORWARD`/DAMON 验证字段；WebUI 增加原始 CC/默认队列/BBR 验证/IP 转发展示，操作中提示进度、失败提示已回滚并建议诊断；新增 service 重复执行、配置损坏、恢复失败重试、只读 tcp 路径、只读 qdisc、veth NAT mock 测试。
- **中断恢复/只读矩阵**：操作写事务日志 `state.tx`，中断后下一次操作自动回滚到旧 CC/qdisc；snapshot/metrics/netdiag 改用可覆盖 `$P/$S`；新增全部 weaknet 参数只读矩阵、只读 ip_forward、nft 缺失、事务恢复测试。
- **真实 SIGKILL/恢复矩阵**：测试在 `bbr on` 中途 `kill -9`，靠 `state.tx` 事务日志在下次操作恢复原 CC/qdisc；恢复失败矩阵覆盖 CC、weaknet、ip_forward、nft 删除失败并保留状态；五页切换性能/网络会刷新状态。
- **真机写回归（2026-12-31，临时独立配置，已恢复 bbr3/cake/ipfwd=1/mtu=1）**：BBR on→bbr3/fq、CAKE on→cake、CAKE off→fq、BBR off→原始 cubic/fq_codel（非 fq_codel 原值保留逻辑成立）；weaknet on/off 回读恢复；nft_nat on/off、nft_forward set/clear 仅动自有表且 ip_forward 保持 1；tmpfs 真机挂载/卸载成功（mount write）；SELinux enforce 接口本容器不可读，未做策略专项。
- **组合故障矩阵**：CC+qdisc+weaknet+ipfwd+nft 同时失败，restore-all 汇总全部错误并保留状态；修复后重试成功。
- **UI 独立控件**：每个开关（BBR/CAKE/弱网/低延迟/NAT/NTSYNC/DAMON 两项/端口转发/binfmt）都带独立进度文本与“恢复此项”按钮，只发对应单项恢复命令；`test-console.js` 逐项模拟点击验证命令与进度/成功样式。
- **测试**：新增 `tests/test-control.sh`（94 项 mock：BBR/CAKE/原始非 fq 队列、weaknet 缺失/回滚/幂等、NAT/转发原子失败保留旧表、IP 转发 owner、restore-all、diagnose、qdisc 写失败回滚）；`validate.py`、`test-console.js` 通过。

## 未完成 / 未验证
- WebUI 五页已做**导航级整理**（卡片分组显隐 + 总览诊断入口），但未逐项重写所有交互/进度条/自动刷新；前端仍主要使用旧字段，新协议字段未全面绑定。
- 完整故障注入矩阵（只读接口、损坏配置、服务重复执行、进程中断）未全部覆盖；当前测试覆盖核心路径。
- 真机未安装/验证；SELinux/厂商内核接口/实际 nft/tc/挂载需人工回归。
- 原始 v2.6.0 的 ZIP 保持不变；v2.6.1 为独立源码/构建。

---

# v2.6.2（COUI 界面）

- WebUI 改为 COUI / ColorOS 风格：浅色卡片、绿色强调、圆角层叠、深浅自适应、移动端优先；保留五页导航、逐项状态/进度/恢复/诊断和全部功能，不改后端行为。
- 版本 v2.6.2 / versionCode 26002。

---

# v2.6.3（P1 模板/指南/诊断）

- 新增只读模板 `nft_template flowtable|synproxy|bridge`；不自动应用规则。
- 诊断新增 `NFT_FLOW_TABLE/NFT_FLOW_OFFLOAD/NFT_SYNPROXY/NFT_BRIDGE` 检查：只在 IKCONFIG 明确为 y 时标 normal，读不到时标 unverifiable，不把“未验证”当正常。
- 功能指南 66→69 项（flow offload / SYNPROXY / bridge 族），并修正 P0 说明中“P1 未编入”的旧文案。
- 测试：validate 通过、console 通过（69 项）、test-control **101 passed**（新增 7 项 P1 模板/诊断断言）；版本 v2.6.3 / versionCode 26003。

---

# v2.6.4（性能与文案修正）

- 性能：移除 sticky 导航 `backdrop-filter` 模糊、卡片入场动画、卡片/状态格/按钮重阴影及切页重复刷新，改善 Android WebView 滚动掉帧。
- 文案：状态“原始拥塞控制 / 原始默认队列”改为“接管前拥塞控制 / 接管前默认队列”，并注明是首次修改前保存的恢复基准、不是当前运行值。
- 版本 v2.6.4 / versionCode 26004；test-control 101 passed。

---

# v2.6.5（状态卡去重/当前值）

- 移除状态卡里重复的“原始/接管前拥塞控制、默认队列”；只保留“当前拥塞控制 / 当前默认队列”（实时 /proc），原始基准仅保留在 BBR/CAKE 详情与恢复逻辑。版本 v2.6.5 / 26005。


# v2.6.6（FinaSU 2.3.0 控制误判修复）

- FinaSU 2.3.0 的 `ksu.exec` 对多行输出只返回最后一行，旧控制命令用 `firstLine()` 匹配 `BBR=off`/`CAKE=on` 等，实际命令成功却显示“失败/已回滚”。所有控制命令改为 `| base64 | tr -d '\r\n'` 单行协议，解码完整输出后按行匹配（兼容旧管理器完整输出与 2.3.0 只回最后一行）。
- BBR 开关改按 `BBR_SETTING`，不再按当前 CC；原厂默认 CC=bbr3 时关闭模块不会再被强制显示成开启。
- BBR 详情“原始CC/原始队列”改为“接管前CC/接管前队列”；标题在窄屏使用 `clamp` + 平衡换行，不再出现单字“心”换行。
- 去掉 Android WebView 点击按钮/开关/折叠项的方形黑框（`-webkit-tap-highlight-color: transparent`，触摸屏禁用 focus-visible 轮廓；仅桌面键盘保留绿色轮廓）。
- 总览重排：“当前状态”只留 6 项核心运行值（当前 CC/队列、NTSYNC 合并、ZRAM、MGLRU、IP 转发）；DAMON/CAKE/低延迟/弱网/容器 NAT 当前状态移到性能页各自开关下；移除 Wi-Fi 驱动（系统自带厂商模块，不归本模块）、Droidspaces 静态安装卡、BBR 回读验证卡；MGLRU 只显示“已启用/未启用”，原始掩码放 title。
- 新增模拟：`ksu.exec` 未包 base64 时只返回最后一行；控制输出首行带 `TX_RECOVERED=yes`；验证 framing、按行匹配、开关与标签。`test-console`、`test-control`（101 项）、`validate` 全过。
- 版本 v2.6.6 / versionCode 26006。



# v2.6.7（总览重排/保留全部状态）

- 总览“当前状态”保留全部 16 项，按「网络与队列 / 内核与内存 / 系统与验证」三组展示，不再把状态卡堆在一起；低延迟、弱网、IP 转发、Wi-Fi、Droidspaces、BBR 回读均保留。
- Wi-Fi 驱动保留但标注为系统自带厂商模块（vendor_dlkm 加载），只读展示、不归本模块控制；IP 转发保留但标注“无独立开关，只随容器 NAT 按 owner 共享”，当前值可能来自系统/其它应用。
- MGLRU 只显示“已启用/未启用”，原始掩码放 title；BBR 详情“接管前CC/队列”、开关按 `BBR_SETTING`、FinaSU 2.3.0 控制 framing、触摸点击黑框等修复继续保留。
- 低延迟优先/弱网优化的功能、开关、单独恢复、详情与测试不变。
- 版本 v2.6.7 / versionCode 26007；test-console / test-control 101 / validate 通过。


# v2.6.8（IP 转发独立开关）

- 新增独立 IP 转发开关：`performance` 页“IP 转发”，`control.sh ip_forward on|off`；按 owner 与容器 NAT 共享 `/proc/sys/net/ipv4/ip_forward`，只加入/释放 `ip_forward` owner，不动 NAT owner。
- 关闭时仅在本模块与 NAT 都释放、且接管前为 0 时恢复 0；接管前为 1 时保持 1（开关只代表本模块接管，详情显示 `当前/接管前/Owner`）。
- `service.sh` 开机恢复 `IP_FWD`；`restore-all`/卸载清理 owner 并按原值恢复；`diagnose` 增加 `IP_FWD` 检查；`status` 增加 `IP_FWD_SETTING/IP_FWD_NOW/IPFWD_OWNERS`。
- 修复 `_atomic_set` 在配置只剩单个键时删除该键被 grep 返回 1 误判为写入失败的问题（否则关闭 IP_FWD 时配置写失败）。
- 模拟：`test-control` 120 项（新增 owner 共享、原值 0/1、restore-all、非法参数）；`test-console` 验证开关/详情/恢复与 FinaSU 2.3.0 单行输出。
- 版本 v2.6.8 / versionCode 26008。


# v2.6.9（开关行 UI 修正）

- 可切换选项：`.toggle-row` 由旧的 `flex + align-items:center` 改为顶部标题行（`toggle-head`：标题/进度/恢复按钮 + 开关）+ 全宽正文；长说明不再被右侧开关列挤窄，开关不再垂直居中漂到段落中间或 BBR 版本选择旁。
- 开关样式：46×28 轨道、22px 白色滑块、18px 行程、轨道内描边；触摸点击无黑框规则保留。
- 覆盖 9 个开关行（BBR/CAKE/低延迟/容器 NAT/IP 转发/弱网/NTSYNC/DAMON 回收/DAMON 排序）；端口转发、binfmt、优先应用等无开关行不受影响。
- 版本 v2.6.9 / versionCode 26009；test-console / test-control 120 / validate 通过。


# v2.6.10（整体 UI 自适应）

- 流式布局：`.page` 宽度 100% / max 760（≥900px 居中 820），左右/上下 padding 与卡片圆角、标题字号、状态网格间距全部用 `clamp()`。
- 组件自适应：状态网格 `auto-fit minmax(120px,1fr)`（窄屏 380 以下强制 2 列）、开关标题行 flex-wrap、选择框/输入框 `flex:1 1 140px; min-width:0`、按钮可换行、终端表单可换行、pre 不横向溢出、KV 标签窄屏可换行。
- `viewport-fit=cover` 适配安全区；触摸点击无黑框与 46×28 开关保留。
- 版本 v2.6.10 / versionCode 26010；test-console / test-control 120 / validate 通过。


# v2.6.11（网络功能归位/端口转发接 IP 转发 owner）

- 页面分组：低延迟优先、优先应用、容器 NAT、IP 转发、弱网优化从「性能」页移到「网络」页新增的“网络开关”卡片；性能页保留 BBR+CAKE、NTSYNC、DAMON 回收/排序；`PAGE_GROUPS` 更新。
- 操作提示 `#actionMessage` 移到页面顶部（导航下方），任一页操作都能看到；空时隐藏。
- 网络页按钮统一 COUI 样式：应用/清除/注册/移除/保存并应用（绿色主按钮/灰色次按钮，40px 高，圆角 12px）。
- 端口转发 `nft_forward set/clear` 接入 IP 转发 owner：`set` 获取 `nft_forward` owner，失败/配置写入失败回滚释放；`clear` 释放；与独立 IP 转发开关、容器 NAT 共享；`service.sh` 恢复的端口转发同样获取 owner。
- 版本 v2.6.11 / versionCode 26011；test-console / test-control / validate 通过。


# v2.6.12（页面按功能归位）

- 网络页：BBR/CAKE、低延迟优先、优先应用、弱网优化、容器 NAT、IP 转发、端口转发、网络诊断（`networkCard` / `netToolsCard` / `netPanel`）；`bridgePanel` 是内核计数，归监控页（veth 只有 `scripts/veth-bridge.sh`）。
- 性能页：NTSYNC 设备节点、DAMON 主动回收、DAMON 冷热排序（`switchesCard`）。
- 内核能力页：新增 `kernelToolsCard`（binfmt_misc QEMU/Box64），后接功能指南、内核配置、接入说明。
- 监控页：内核控制台、内核计数、进程占用、归因（`terminalCard` / `bridgePanel` / `usagePanel` / `attributionPanel`）。
- 端口转发卡片改为“端口转发（DNAT，IPv4）”，与 binfmt 拆开；所有功能保留，只调整归属；测试覆盖页面切换可见性。
- 版本 v2.6.12 / versionCode 26012；test-console / test-control 124 / validate 通过。



# v2.6.13（整体审计后的归位、稳健性与文案清理）

- 页面归位：网络页含 BBR/CAKE、低延迟/优先应用/弱网、容器 NAT/IP转发、端口转发、网络诊断；性能页含 NTSYNC/DAMON（标题“性能与同步开关”）；内核能力页含 binfmt_misc+指南+配置+接入；监控页含控制台、内核计数（`bridgePanel`，不是 veth）、进程占用、归因。veth 只有 `scripts/veth-bridge.sh`。
- 后端稳健性：`ipfwd_acquire` 先校验 owner 目录并先写 owner 再改 `ip_forward`，失败回滚只删本轮 owner；NAT/端口转发重放失败只释放本轮新增 owner，配置先写后应用表、失败保留旧表；`nft_forward clear` 校验 nft 并检查 `FWD_ON off` 写入，`nft_nat off` 同样不再吞配置失败；`restore-all` 在 nft 不可用时记 `nft_unavailable`、owner 清理失败记 `ipfwd`；`uninstall.sh` 只在 restore-all 成功时删配置/状态（含 `.state.tx`），失败保留重试；`veth-bridge.sh` 不再绕过 owner 直接写 `ip_forward`；`_atomic_set` 用 awk 区分读错，避免把多键配置写成单键；状态补 `FWD_SETTING`、`IP_FWD_NOW=unknown`。
- 交互/文案：去掉端口转发/binfmt 重复“恢复此项”（清除/移除均确认）；“应用”前确认覆盖单条规则；报错从 `STATUS=...` 压成 `MESSAGE=`/错误码；BBR 标题与说明改“BBR 拥塞控制”，明确 CAKE 管队列；IP 转发说明含容器 NAT/端口转发三 owner；NTSYNC/DAMON/binfmt/端口转发补适用场景/副作用/撤销；详情中文化（开关/回读/实际效果/接管前/当前）；总览修正页面指引；页面切换清空操作提示；监控提示/诊断标题/长 pre 滚动/恢复按钮热区/子项样式/如何接入补 Termux 前置。
- 文档/校验：清理 README 过期段；`validate.py` 新增 version↔versionCode、HTML 唯一 ID、标签平衡；修复 index 多余 `</section>`；console/control/validate 全过（control 137 项）。
- 版本 v2.6.13 / versionCode 26013。


# v2.6.14（P2 收口：配置原子性/诊断/卸载/可达性）

- 配置：新增 `set_conf_many`，端口转发 5 个配置键一次原子替换；失败恢复旧值；`_atomic_set` 保持单键原子；测试验证写 FWD 时保留 `BBR_VERSION` 等无关键。
- 诊断：新增 `NFT_NAT_STATE`、`FWD_STATE`、`IP_FWD_OWNERS` 一致性检查（配置 on 但表缺=abnormal、表存在配置未存=warning、owner 与 ip_forward 不一致=abnormal/ warning）。
- 卸载：`uninstall.sh` 尊重 `ACE6_DATA`（便于测试/自定义数据目录）；`restore-all` 失败时保留 conf/state/ipfwd/state.tx 并返回非 0；成功才清理（含 `.state.tx`）。
- DAMON：参数路径改用 `$S/module/...`，可用 `ACE6_SYS` 做宿主模拟，设备行为不变。
- UI/可达性：开关输入从 `display:none` 改为覆盖式透明可聚焦控件（键盘 focus 可见、读屏可达）；`actionMessage` 非空时滚动置顶；端口转发显示“配置未保存（重启丢失）/规则缺失（重启会尝试恢复）”；补前轮提到的提示/标题/确认与中文详情。
- 模拟：DAMON on/off/missing、FWD/NAT 配置-表不一致、owner 不一致、uninstall 失败保留/成功清理、FWD 配置保留无关键；control 148 项、console、validate 全过。
- 版本 v2.6.14 / versionCode 26014。


# v2.6.15（深层失败路径）

- NAT 重放：保存旧 `NFT_NAT`，表应用失败时恢复旧值（不再把旧 on 改成 off）；测试覆盖。
- `netprio`：先校验 nft，关闭时用 `nft_delete_own` 并检查删除/配置结果；开启时删除旧表失败/配置写入失败都返回失败；临时文件用 `$D` 而不是写死 `/data/adb`；`netprio_apps` 配置写入检查。
- NTSYNC：`on` 配置失败回滚本轮创建的节点/MARK；`off` 不再吞配置失败。
- binfmt：`binfmt_now` 只把 `enabled` 条目算注册；注册后检查 enabled；移除后复查并检查配置写入，不再吞错。
- NAT/FWD 关闭顺序：先写配置 off，再删表/释放 owner；配置写失败不改表/owner；删表失败返回失败并提示“配置已 off，表仍在”，不再出现“假成功/重启复活”。
- 测试：NAT 重放旧配置、netprio on/off、netprio 删除失败保留配置/表；control 157 项、console、validate 全过。
- 版本 v2.6.15 / versionCode 26015。


# v2.6.16（失败路径与可测性收口）

- 环境路径：`BINFMT_DIR`（默认 `$P/sys/fs/binfmt_misc`）、`MISC`（默认 `$P/misc`）、`NTSYNC_DEV`（默认 `/dev/ntsync`）可用 `ACE6_BINFMT_DIR/ACE6_MISC/ACE6_NTSYNC_DEV` 覆盖；设备默认行为不变。
- 全局变量串扰：`_lock_*`/`_atomic_set`/`set_conf_many`/`nft_replace_own`/`write_verify` 内部变量全部加前缀；修掉 `set_conf` 覆盖调用者 `tmp`/`file` 的隐患（曾使 netprio 规则文件被写错、`feature_bool` 配置写失败时把旧值写进配置文件）。
- 配置写入加锁：`$CONF.lock`/`$STATE.lock` 目录锁（PID 文件、死锁 PID 自动回收、超时返回失败）；正常写入后不残留锁。
- `netprio`：开启改为 `nft_replace_own` 原子替换并保留旧规则回滚；配置先写、失败恢复旧配置；删除失败不再吞错。
- `restore-all`：校验 `binfmt` 条目不再 enabled、`ntsync` 节点已移除，失败计入 `RESTORE_ERRORS` 并保留配置/状态；binfmt 目录缺失但配置有注册时记失败。
- `service.sh`：NTSYNC/DAMON_RECLAIM/DAMON_LRU_SORT/NETPRIO/WEAKNET 统一用 `restore_control`（失败写入日志）；binfmt 失败日志带输出摘要。
- 测试：fake binfmt_misc、fake misc+mknod、`restore-all` binfmt 成功/失败、netprio 重放失败保留旧表与配置、配置锁 stale 回收、`service.sh` 全量恢复+二次启动幂等；control 204 项、console、validate 全过。
- 版本 v2.6.16 / versionCode 26016。


# v2.6.17（IP 转发 owner 并发与 restore-all 漏判）

- owner 文件并发：`ipfwd_acquire`/`ipfwd_release`/`ipfwd_remove_owner`/`ipfwd_release_all` 用 `$IPFWD_OWNERS.lock` 串行化；stale PID 自动回收；`restore-all` 改用 `ipfwd_release_all` 原子清空并恢复原值。
- 修复 `_ipfwd_drop_owner` 提前 `mv` 造成 `nft_nat on` 时追加 owner 丢失 `ip_forward` 的 bug（`ip_forward + nft_nat` 仍为 2 个 owner）。
- `restore-all` 在 nft 工具不可用时把 `NETPRIO=on` 也计入 `nft_unavailable`，不再假成功并删配置。
- 测试：owner 锁 stale 回收、nft 不可用 + NETPRIO、owner 共存/释放；control 208 项、console、validate 全过。
- 版本 v2.6.17 / versionCode 26017。


# v2.6.18（僵锁回收与诊断补全）

- 配置/owner 锁：若锁目录存在但没有 PID 文件（进程在写 PID 前被杀死），宽限 10 次后自动回收，避免后续写入永久失败；有 PID 时仍按 PID 存活判断。
- `diagnose`：`IP_FWD_OWNERS` 增加“配置 IP_FWD=on 但 owner 缺失”判为 `abnormal`。
- 测试：无 PID 锁回收、IP_FWD 配置 on 无 owner 诊断；control 210 项、console、validate 全过。
- 版本 v2.6.18 / versionCode 26018。


# v2.6.19（并发压测/锁修复、binfmt 成功路径与诊断补全）

- 锁实现：`_lock_acquire` 先在锁目录写 `pid.tmp.$$` 再原子 mv 成 `pid`，并回读确认归属；失败即返回不再裸写。PID 失效仅当仍指向同一 PID 才回收；无 PID 锁改为目录 mtime 超过 30 秒才回收（避免刚创建锁被误判僵锁）。修复 10 进程并发 `set_conf` 丢键问题（实测 9/10）。
- 并发测试：10 进程并发写 10 个键（全部存在、无重键、无锁/临时残留）；等待存活锁持有者后成功；锁被占用超时失败且不写键；8 进程并发 owner on/off（owner 唯一、ip_forward 正确、无锁残留）。
- binfmt：`register` 写入 `register` 后最多等待 1 秒回读 enabled（兼容 FIFO 模拟内核创建条目），仍失败则 `BINFMT_VERIFY_FAILED`；测试覆盖成功路径（FIFO 模拟）与内核实测失败路径。
- 诊断：`diagnose` 新增 `BINFMT_STATE`、`NTSYNC_STATE`、`DAMON_RECLAIM_STATE`、`DAMON_LRU_SORT_STATE`，检查配置与运行时/条目一致性（abnormal/warning/unsupported/normal）；测试覆盖。
- 真实环境（当前容器，非恢复系统）：隔离 netns 中用模块自带 nft 1.0.9 实测 `ace6_nat`/`ace6_fwd`/`ace6_prio` 建表、列出、删除通过；用真实 `/proc/misc`（ntsync 258）实测 mknod 临时节点/删除通过。SELinux 未挂载、FinaSU WebUI/触控与真实网络流量仍需实机验证。
- 版本 v2.6.19 / versionCode 26019；test-control 239 项、console、validate 全过。
