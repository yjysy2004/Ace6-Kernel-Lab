# ChargeKit 2027-01-01 适配蒸馏：双引擎门禁、审计修复、WebUI 性能与多机型/许可边界

> 范围：2027-01-01 的 ChargeKit / Kernel Center / 统一发布工作。只写有仓库、测试、发布或设备反馈证据的事实；主机模拟通过不等于真机通过。
> 证据入口：ChargeKit `v1.4.1-ace6.46`、Kernel Center `v2.6.19`、统一正式版 `ace6-v1.2.0`；工作输出目录同名报告（审查清单、两上游仓库参数表、三仓库致谢与许可清单）。

## 0. 一句话结论

- ChargeKit 现在是**双引擎门禁**：越狱/临时 root、BL 锁定或未知、检测到可用 cvchg → 走外部内核引擎 `cvchg` 并让位；BL 明确解锁且无 cvchg → 走自身 dtbo 引擎。
- **Ace 6 现有参数一个不动**：PD/QC 27W、UFCS 120W/10.95A、PPS 10.95A/120W 标签（`0x02 0x78`）。其他机型当前不写规则、维持原厂；以后扩展也只允许 QC/PD 与 PPS 55W，其余原厂。
- 双引擎/审计/性能修复版本线：`v1.3.0-ace6.42` → `v1.3.1-ace6.43`（误改，已撤回删除）→ `v1.3.2-ace6.44` → `v1.4.0-ace6.45` → **`v1.4.1-ace6.46`**。
- 统一发布：`v1.1.7`–`v1.1.9` 为预发布；**`ace6-v1.2.0` 为正式版**，ChargeKit 资产已从 `v1.4.0` 替换为 `v1.4.1`，Kernel Center 为 `v2.6.19`。
- 真机侧已确认的两条用户反馈：ChargeKit v1.4.0 WebUI 打开/轮询很卡；设备上的 Kernel Center v2.6.8 页面分类错位。前者在 v1.4.1 修（主机模拟验证，真机待验），后者在 v2.6.19 已归位（设备需安装新包）。

## 1. 双引擎门禁（v1.3.0）

### 1.1 规则

按顺序命中第一条：

1. 越狱临时 root（`KSU_LATE_LOAD=1` / `KSU_RUNTIME_MODE=late-load|late_load|jailbreak`）→ `ENGINE=kernel`。
2. `BL_STATE=locked` → kernel（`bl-locked`）。
3. `BL_STATE=unknown` → kernel（`bl-unknown`）。
4. 检测到 cvchg（running 或 installed）→ kernel（`cvchg-present`）。
5. 否则且 BL 明确解锁 → `ENGINE=dtbo`。

`KERNEL_ENGINE=cvchg|missing`；`DTBO_WRITE_ALLOWED=1` 仅在 dtbo 引擎。`ENGINE != dtbo` 时：安装不写 dtbo、不做 dtbo 环境校验；开机服务/ unthrottle 不启动、不投票、不改 module.prop；WebUI 禁用应用、还原、功能/运行时开关、恒压保存、温度保存；只读 `bin/engine-status.sh` 输出 11 键。

### 1.2 BL 检测：cmdline 权威 + keymint 伪装

- 本机 `/proc/cmdline` 有 `oplusboot.verifiedbootstate=orange`，无 `androidboot.flash.locked`。
- 设备装有 `oh_my_keymint`，会把 `ro.boot.verifiedbootstate` / `ro.boot.flash.locked`（另 `vendor.boot.verifiedbootstate`）resetprop 成 green/1。
- 因此 `bl_detect` 必须 cmdline 优先：cmdline vb 存在时权威；cmdline orange 且无 cmdline 锁定证据 → `unlocked`，即使属性 green/1，并输出 `PROPS_SPOOFED=1`。否则本机会被自己的门禁判成 locked→kernel，且本机无 cvchg，ChargeKit 会把自己停掉。
- `BL_SOURCE=cmdline|props|none`；`VB_STATE`/`FLASH_LOCKED` 输出有效值；`vendor.boot.verifiedbootstate` 不参与判定。
- `oplusboot`/`androidboot` 都非 green 且不一致 → unknown；任一为 green 优先 locked（实现与测试如此，旧 README 曾写成“不一致即 unknown”，v1.4.0 已修正）。
- 任何冲突/异常/读不到 → unknown，绝不写 dtbo；recovery 若连机型也读不到，会更早在机型校验中止。

### 1.3 cvchg 是外部引擎

- **没有并入 cvchg 代码/ko**；只做检测与让位。cvchg 是 GPL-2.0-only，单独从其 Releases 安装。
- 检测：`/sys/module/cvchg` 存在 → running；模块目录无 `disable`/`remove` 且有 `bin/cvchg` 或 `bin/ko` → installed；带 `disable`/`remove` 且未加载 → missing（v1.4.0 修复；旧版会一直卡在 kernel 引擎）。
- 不要同时运行 ChargeKit unthrottle 与 cvchg。临时 root 没有开机自启/手动加载入口，按 master 要求不做。
- 显示优先级：只要装了且启用的 cvchg，即使 BL 解锁也走 kernel 引擎；想用 dtbo 引擎就别让 cvchg 接管。

## 2. 参数边界：Ace 6 不动，其他机型原厂

这是一次明确纠正，不要再犯：

- **Ace 6**：当前设定全部保留（PD/QC 27W、UFCS 120W/10.95A、PPS 10.95A、`0x78` 标签）。**不要**把 PPS 压回 55W。
- **其他机型**：当前运行期不支持、不写规则、维持原厂；以后扩展也只允许 **QC/PD 与 PPS 55W**，其余（UFCS、PPS 大电流、满电电压、温控、策略表等）维持原厂。未逐机验证前不要照搬 battery-kit target 或 cvchg 历史表。
- `v1.3.1-ace6.43` 是误把 Ace6 PPS 压回 55W 的版本：已回退，GitHub Release 与 tag 已删除，输出目录标 `WITHDRAWN.md`；以 `v1.3.2-ace6.44` 恢复。教训：参数语义变更先跟 master 确认边界，再动 dtbo 规则。
- 规则 ID `ufcs120_pps65` 沿用旧名以兼容已有配置；标题/说明与实际一致（UFCS 120W + PPS 10.95A）。

### 2.1 参数表来源

- `SkyBlue997/oplus-battery-kit v1.0.2`（`main@4a2b6e5`）：8 个 `.rule`、17 个设备 ID（8 规则名 + 9 别名），加 `common.rule`、`nodes.conf`、`cv.conf`、`chg_boost` target。已整理为参考：ChargeKit `docs/device-matrix-battery-kit-reference.md`；**不参与运行期**。Ace6 的 current 与上游 PLQ110 target 逐项冲突，不能覆盖。
- `benbaobaoshigemi/oplus-charge-unthrottle v2.1`（`main@6b7d9dd`）：没有机型表，只有通用 voter 节点/默认值；仅 PMA110 声明实机验证。
- `aapplle/op13-cvchg`：v2.4.2 历史 tag 有 59 SKU 静态表（含 PLQ110 行）；v2.4.3 起移除，现行 HEAD 是 DT/sysfs 自标定。参考表已在 ChargeKit `docs/device-matrix-cvchg-v2.4.2-reference.md`，标 `reference_unverified`，**不是运行时数据库**。
- 别名坑：battery-kit 把 `PKU110` 映射到 `PKR110`（Ace 5 Pro），与公开资料（PKU110=Find X8 Ultra 卫星版）及 cvchg 分组不一致；未采用。
- 两上游都没有现成的“其他机型只做 QC/PD + PPS55”运行期规则；battery-kit 的 `chg_boost` 是整段解锁，不能拆用。

## 3. 审计修复（v1.4.0）

审计范围：引擎门禁、规则、安装/升级、unthrottle、WebUI、测试、文档/致谢。**P0 无**；5 个 P1 全修：

| # | 问题 | 修复 |
|---|---|---|
| 1 | cvchg 带 `disable`/`remove` 仍判 installed | 见 1.3；sysfs 仍优先 running |
| 2 | 内核引擎下 `#revert` 禁用后用户看不到恢复路径 | WebUI 恒压/系统区常显恢复指引；README 补步骤；仍禁写 |
| 3 | 旧版 `1/0/1` 默认迁移每次安装都重置用户选择 | 用 `/data/obk/.ace6_ut_defaults_v1` 做一次性迁移；非旧默认也写标记；失败不写标记可重试 |
| 4 | 恒压 `cfg get/defaults` 读取失败后保存会清空用户配置 | `obkJsonStrict` + `cfgLoaded/defLoaded`；失败保留上次成功值并禁用保存；保存入口/排队内二次校验 |
| 5 | 运行中加载 cvchg 后 unthrottle 仍继续投票；门禁退出不释放本 boot 所有权 | 主循环每 5 秒重检；转 kernel/未知即释放 voters/horae、停 cv_daemon、退出；退出前先拿锁避免与在跑实例抢 |

其他要点：

- 开机等待 `sys.boot_completed` 加 300 秒上限（60×5s）；超时只写日志退出，不写设备状态。
- `tests/profiles.sha256` 纳入 `check.sh` 真实校验并加负向自检；修掉恒真断言 `or True`；`test-engine` 新增 cvchg 标记场景；`test-service` 增加超时、运行中切换、SIGKILL 释放；`test-unthrottle` 增加幂等释放。
- WebUI 11 键全部显示（`PROPS_SPOOFED`/`BL_SOURCE`）；`#revert` 仍由门禁控制；`#cv-save` 的引擎门禁与配置读取门禁统一协调。
- 未修/限制：直接 root 调 `obk` / `ui-config.sh set` 仍可绕过前端（服务层门禁仍阻止实际强制/写 dtbo；`ui-config` 未加引擎拒绝，避免内核分支迁移误伤）；cvchg 标记只认 Magisk 风格 `disable`/`remove`；假回锁若连 cmdline 一起伪装，用户态无法分辨；真机未验。
- `tests/check.sh`、`test-engine 372`、`test-service 66`、`test-unthrottle 107`、`test-dtbo 19`、`test-pps 2` 全过。

## 4. WebUI 性能（v1.4.1）：用户实测 v1.4.0 打开巨卡

**根因（两处叠加）**：

1. **首屏阻塞**：`boot()` 顺序执行 engine、`obk version`、`sed module.prop`、`prof list`、`cfg get/defaults` + `tail`/`daemon status`、`unthrottle get`、`tick`（3 次 exec）约 12 次 root shell；隐藏页也全加载。
2. **每 2 秒轮询过重**：`tick` 里 `obk batt status` + `portInfo()` 两次 shell，合计 3 次 exec；`portInfo` 调 **4 次 `dmesg`**（容器实测 17k 行约 255ms，设备更慢）；`setInterval` 没有重入保护，单次超过 2s 会叠请求，越开越卡。

**修复（只改 app.js）**：

- 一个 tick 一次 shell：`obk --json batt status` + USB/oplus 节点 + `obk_rc`；dmesg 单独段，**每 5 轮才读一次**（约 10 秒），缓存并保留 PPS 日志；PPS 首次首屏后异步补。
- 首屏只等引擎门禁 + 第一帧监控（2 次 exec）；`sections` 首屏后 120ms 后台补；功能/恒压/解限/关于首次进页加载；`loadCfg` 不再附带读守护日志；`#refresh` 只刷当前页 + 引擎。
- `tick` 单飞（同一次不叠加）；仅监控页轮询，切页/隐藏停表，切回立即补一帧；可见性/焦点逻辑保留。
- 指标格、电池信息、横幅、刻度复用节点只改变化；`dmesg` 仍整份抓入 shell 变量后多次 grep；SVG 曲线仍每轮重画。
- 保留：所有门禁、恒压失败保护、`#revert` 指引、11 键、运行状态面板。
- 验证：`check.sh` 与全部 host 测试通过；模拟 harness 126/126（首屏 exec 2、每轮 1、dmesg 每 5 次、懒加载、单飞、停启轮询、门禁拒绝写入）；**真机 WebView 渲染与设备侧 dmesg 耗时未实测**。

## 5. Kernel Center 页面分类

- 设备实际运行 `v2.6.8`；截图里“性能”页塞了 BBR/CAKE、低延迟、优先应用、容器 NAT、IP 转发、弱网、NTSYNC、DAMON，“网络”页塞了端口转发和 `binfmt_misc`。**旧版分类确实有问题**。
- `v2.6.19`（v2.6.12 起归位）：
  - 网络页：BBR/CAKE、低延迟优先、优先应用（按 UID）、弱网优化、容器 NAT、IP 转发、端口转发、网络诊断；
  - 性能页：NTSYNC 设备节点、DAMON 主动回收、DAMON 冷热排序；
  - 内核能力页：`binfmt_misc`（QEMU x86_64 / Box64）、功能指南、内核配置、接入说明；
  - 监控页：控制台、内核计数、进程占用、归因。
- 解决方式：安装正式版里的 `Ace6-Kernel-Center-v2.6.19.zip`（旧 v2.6.8 不重新发布）。不要把它误归因到 ChargeKit。

## 6. 三仓库致谢与许可（已更新并推仓库）

- 代码基础：battery-kit（`obk`、规则、安装/AVB/WebUI）与 charge-unthrottle（voter 剥离，基于「石板上回荡的」fkhorae v1.0）。两者**当前都没有 LICENSE 文件**（HEAD 核对）；没有取得明示再分发许可，README/NOTICE 已如实说明；应联系原作者取得许可/署名要求，对方要求时可下架。**不要**给整个 ChargeKit 补 MIT/Apache。
- aapplle/op13-cvchg：**GPL-2.0-only**；未并入代码，仅外部引擎检测/让位与参考数据。`docs/device-matrix-cvchg-v2.4.2-reference.md` 收录 59-SKU 表（带 SPDX、Copyright 2025-2026 aapplle、来源与修改说明），GPL 全文在 `docs/licenses/GPL-2.0.txt`；模块 ZIP 带 `NOTICE.md` 与许可文件。
- 已更新位置：ChargeKit README/NOTICE/WebUI 关于页/安装器/module.prop/GitHub About；Kernel Lab README 与统一发布说明；模块构建 `build.sh` 打包 NOTICE 与 GPL；`check.sh` 加入致谢/许可断言。
- Kernel Center 本身未改代码；其 v2.6.19 页面归位已在发布说明中注明。

## 7. 发布与版本

| 对象 | 版本 | 说明 |
|---|---|---|
| ChargeKit | `v1.3.0-ace6.42` | 双引擎门禁 |
| ChargeKit | `v1.3.1-ace6.43` | **误改、已撤回**；Release/tag 删除，输出目录标 WITHDRAWN |
| ChargeKit | `v1.3.2-ace6.44` | 恢复 Ace6 参数、写多机型策略 |
| ChargeKit | `v1.4.0-ace6.45` | 审计修复 + 三仓库致谢/许可 + 参数参考 |
| ChargeKit | `v1.4.1-ace6.46` | WebUI 性能修复 |
| 统一预发布 | `ace6-v1.1.6`–`v1.1.9` | v1.1.6 HMBIRD 首版；v1.1.7 CK v1.3.0；v1.1.8 CK v1.3.2；v1.1.9 CK v1.4.0 |
| 统一正式版 | **`ace6-v1.2.0`** | Stock + uwu HMBIRD + KC v2.6.19 + CK v1.4.1；Latest；旧 CK v1.4.0 资产已删 |
| Kernel Center | `v2.6.19` | 页面归位、并发锁/诊断修复；随正式版发布 |

- 统一发布工作流新增 `prerelease` 输入：不勾为正式版；正式版说明不再写“测试包”，标题带“正式版”。
- HMBIRD：uwu 6.6.142 已编入 in-tree HMBIRD，默认不接管；作者 Kconfig 标注为 6.6.89 core 的 KTM 移植，无完整游戏策略栈；真机未验收。
- 设备未刷机/未写 /data；用户自行安装了 ChargeKit v1.4.0 并反馈卡顿；Kernel Center 仍是 v2.6.8。

## 8. 坑清单（以后再碰先看）

1. **不要按“都是 OPPO 高功率”就统一压 PPS 55W**：Ace6 当前参数不能动；多机型只管 QC/PD + PPS55，其他原厂。
2. **BL 检测先信 cmdline**：`oh_my_keymint` 的 green/1 属性会反杀；输出 `PROPS_SPOOFED`/`BL_SOURCE` 方便排障。
3. **cvchg 的 disable/remove 不是 installed**；运行中的 sysfs 才是 running；运行中切引擎要释放 voter，不要只退出。
4. **一次性迁移要落标记**，否则用户以后手动设成旧默认组合会被反复重置。
5. **读配置失败禁止写配置**：`cfg get/defaults` 失败 ≠ 空配置；保存前校验，不要拿 `{}` 当默认。
6. **不要用 `dmesg` 做主轮询**：4 次 dmesg × 每 2s + 3 次 root exec 足以让 WebView 卡死；dmesg 降到每 5 轮一次，tick 单飞，隐藏页停表。
7. **首屏别串行加载全部 tab**；隐藏 tab 懒加载、`setInterval` 防重入。
8. **不要在 Windows/CRLF/文件缺失上猜**：`sh -n`/`bash check` 与 fake DOM 都要跑；`check.sh` 是 bash，别用 `sh -n` 误报。
9. **许可不能笼统写“上游无 LICENSE”**：前两上游没有；cvchg 是 GPL-2.0-only；数据要带 GPL 全文和来源。上游 target 不可当 stock，历史表不可当运行库。
10. **Kernel Center 旧版截图分类不代表最新**：先看设备 module.prop 版本；v2.6.19 已归位。
11. **不要把 `v1.3.1` 的错误发布当历史正式版**：已删；最新 ChargeKit 为 v1.4.1，正式统一版 `ace6-v1.2.0`。
12. **真机未验项别写成已验证**：WebUI 流畅度修复仅模拟；HMBIRD、PPS/APDO、BL 真环境、cvchg 内核引擎 A/B 仍未真机验收。

## 9. 未做/待办

- 真机验收：ChargeKit v1.4.1 WebUI 流畅度/门禁、Kernel Center v2.6.19 页面、cvchg 内核引擎 A/B。
- 可选增强：分级温控、用户态 UV 解锁、T_FG（需内核模块）、cvchg 同页/分包。
- 直接 root CLI 绕过前端门禁的限制未封；上游作者许可未取得；ChargeKit 整体 LICENSE 未定。
- 旧报告保留在输出目录，作为历史快照；以本蒸馏和 GitHub Release 为现行结论。

## 10. 证据

- ChargeKit: https://github.com/yjysy2004/Ace6-ChargeKit/releases/tag/v1.4.1-ace6.46
- 统一正式版: https://github.com/yjysy2004/Ace6-Kernel-Lab/releases/tag/ace6-v1.2.0
- 审计问题清单、两上游参数表、三仓库致谢/许可清单：见本次工作站输出目录（`Ace6内核充电协议研究-20261228/`）。
- 历史总蒸馏（2026-12-27→31）：[2026-12-27_31-session-master-distillation.md](2026-12-27_31-session-master-distillation.md)
