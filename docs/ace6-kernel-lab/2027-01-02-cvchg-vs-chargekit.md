> 本页是 Ace6 ChargeKit 仓库 `docs/cvchg-vs-chargekit.md` 的同步镜像（2027-01-02）；源文以 ChargeKit 仓库为准。
> 同日更新：ChargeKit 仓库整体 GPL-2.0-only，收编 cvchg v2.6.0-beta.1 为 `engine/` GPL 引擎（Ace 6 默认 PD/QC 27W 内核钩子，ko_abi=11；看守读 OPLUS battery_log，等待 ko/控制器锁并随生命周期清理）；Lite 已检测 cvchg 并拒绝同装。

# cvchg 与 Ace6 ChargeKit 深度对比

> 对比日期：2027-01-02（CST）。
> 对比对象：
> - **aapplle/op13-cvchg**：最新正式版 `v2.5.0`（`versionCode=157`、`ko_abi=10`，2026-12-27），最新预发布 `v2.6.0-beta.1`（`versionCode=158`、`ko_abi=10`，2026-12-31），`main` 提交 `91b9ae4`（2026-12-31），许可 GPL-2.0-only。
> - **Ace6 ChargeKit**：`v1.4.4-ace6.49`（全功能）与 `v1.4.4-lite-ace6.49`（Lite），`versionCode=53`，提交 `2c44367`；配套 Kernel Center `v2.6.20`（充电以外的内核功能模块，不在本文功能对比内）。
>
> 说明：cvchg 已按 **GPL-2.0-only** 收编为本仓库的独立 GPL 引擎（`engine/`，上游 `v2.6.0-beta.1` fork；见 [engine/ACE6-FORK.md](../engine/ACE6-FORK.md)），ChargeKit dtbo 模块本身仍不内嵌 cvchg；本文只做事实对照与场景建议。2027-01-02 晚更新：GPL 引擎 fork 新增 Ace 6 PD/QC 27W 内核钩子（默认仅 Ace 6）；Lite 增加 cvchg 检测（拒绝/停用）。cvchg 的数据来自其 README、Release 说明与配置文档；ChargeKit 的数据来自本仓库当前代码与 README。两边都仍有真机未验收项，不能把 Host 测试通过当作真机通过。

## 0. 先给结论

1. **两条路线二选一，不能叠加**：cvchg 是「内核引擎」（Rust 静态主控 + 运行期 `cvchg.ko` kprobe）；ChargeKit 是「dtbo 引擎」（`obk` 改 DTBO 规则 + unthrottle 运行时剥离投票）。全功能 ChargeKit 检测到 cvchg 会让位；**Lite 也会检测 cvchg 并拒绝安装/停止服务，仍不能与 cvchg 同装**。
2. **适用人群不同**：ChargeKit 要求 **BL 明确解锁**，Lite 还要求**永久 root**（越狱/临时 root 直接拒绝安装）；cvchg 不写分区，**原生支持伪回锁、越狱临时 root、Magisk/Kitsune**，但要求设备有 `oplus_chg_v2` + `/proc/oplus-votable`，且 KMI 匹配其内置 `.ko` 才有完整内核钩子能力。
3. **我们的强项是参数**：Ace 6 上保持 **PD/QC 27W、UFCS 120W / 10.95A、PPS 10.95A（120W 协议标签）**，只支持 PLQ110，规则与设备实测风险都由本仓库承担。
4. **cvchg 的强项是功能完整性与覆盖面**：连续恒压、30s 滑窗 PI 温控与壳温注入、夜间温控、系统旁路（PLC）让渡、关机截止电压解容（Mode A1）、55W PPS 解锁、4 协议握手详情、CSV 曲线、一键脱敏诊断包、零轮询 Netlink、在线更新、多机型自动标定。
5. **对 BL 锁定/伪回锁/越狱临时 root、没刷本项目内核的设备**：ChargeKit 全功能只会让位，Lite 拒绝安装；这类设备要加速，应走 **cvchg（建议 `v2.5.0` 正式版；Magisk 用户至少 `v2.4.1`；`v2.6.0-beta.1` 只建议测试）**。
6. **换引擎等于换参数**：cvchg 默认参数基线（`UFCS_CAP_MAX=9100`、`PPS_CAP_MAX=5000`、`FV_TARGET=4560`、`THERMAL_TARGET=450` 等）与 Ace 6 上我们调好的 120W/10.95A 不是同一套；不要期望 cvchg 直接复制 ChargeKit 的参数。

## 1. 版本快照与发布状态

| 项目 | 版本 | 状态 | 关键变化 |
|---|---|---|---|
| cvchg | `v2.5.0`（157） | 最新正式版 | Mode A1 关机电压解容、`PPS_55W_UNLOCK`、夜间温控、`ADV_SIG` 握手详情、`stock_tail` 曲线、WebUI 模块化、`updateJson` |
| cvchg | `v2.6.0-beta.1`（158） | 预发布 | 充电算法全面重构：连续 CC/CV、统一最小值仲裁、`ActuatorPacer` 原厂节拍、SCS 入口兼容、WebUI 清理旧键 |
| cvchg | `v2.4.3`（153） | 历史 | 移除 59 款静态 `BUILTIN_PROFILES`，改为运行时 DT + sysfs 自动标定 |
| cvchg | `v2.4.1`（151） | 历史 | 修复 Magisk / Kitsune 刷入 `! Unzip error`（补齐 `META-INF`） |
| ChargeKit | `v1.4.4-ace6.49`（53） | 最新（全功能） | WebUI 滑页、切页降载/缓存、门禁可视化（承接 v1.4.3）；Ace 6 参数不变 |
| ChargeKit | `v1.4.4-lite-ace6.49`（53） | 最新（Lite） | 仅 dtbo、不绑定内核、保留 BL/越狱门禁、安装时拒绝不满足条件；与全功能同 ID 二选一 |

版本核对注意：
- `v2.4.3` 起 cvchg 的静态机型表已删除；文章里的「59 款内置 Profile」是 v2.4 的历史状态，不能当作当前版本的行为。
- `v2.5.0` 的 tag 内 README 有 `ko_abi=9` 的旧字样，但 `v2.5.0` Release 说明与 `main` README 均为 **`ko_abi=10`**；升级后需要重启一次。以 Release 说明/`main` 为准。
- cvchg 的「测试基线」随版本变化：v2.5.0 发布说明为 136/136 Rust 单测；v2.6.0-beta.1 为 156/156 Rust 单测 + 43 组闭环物理仿真 + 12/12 WebUI。不要混用数字。

## 2. 架构与工作方式

| 维度 | cvchg | ChargeKit 全功能 | ChargeKit Lite |
|---|---|---|---|
| 引擎 | 内核引擎：零依赖 Rust 静态主控 `bin/cvchg` + 运行期可逆 `cvchg.ko`（kprobe）；本仓库已收编为 GPL 引擎 fork（`engine/`），新增 Ace 6 PD/QC 27W 内核钩子 | 双引擎门禁：当前 PLQ110 走 dtbo 引擎（`obk` 改 DTBO + unthrottle 投票）；检测到 cvchg/越狱/BL 异常时转 kernel 并让位 | 仅 dtbo 引擎；检测到 cvchg 拒绝安装/停用；不绑定内核 |
| 分区写入 | **不写任何分区**、不改 dtbo、不替换 `oplus_chg_v2.ko`；`.ko` 仅内存挂钩 | 写 **dtbo 分区**（安装/应用时）；不写 boot/vendor_boot/vbmeta；有原厂快照/救砖备份 | 写 dtbo；其余同全功能 |
| 运行期控制 | kprobe 拦截 voter、改写协议/温度表；`/proc/oplus-votable` 强控；`/sys` 读写 | unthrottle 读 `/proc/oplus-votable` 投票并剥离指定投票者；`cv_daemon` 是可选闭环恒压守护（默认关）；`obk` 控制配置 | 同全功能 |
| 启动/保活 | KSU/APatch/Magisk 模块服务；`/proc/<pid>` 校验、锁、`.ko_insmod_pending` 防崩溃循环、`updateJson` 在线更新 | 模块 `service.sh` 等 `sys.boot_completed` 后启动；watchdog 守护 unthrottle；无在线更新 | 同全功能 |
| 资源占用 | Rust 静态主控；Netlink `NETLINK_KOBJECT_UEVENT` 阻塞等待、未插电近零轮询；`sql`/轮询更少 | shell 脚本轮询（unthrottle `POLL_SEC=1`）；WebUI 轮询 4s、tick 1 次 root exec；无 Netlink | 同全功能 |
| 机型 | 欧加系 Qualcomm（8 Gen 3–8 Extreme Gen 6）与 MediaTek（9300–9600）；运行时 DT + sysfs 自动标定；不绑定静态表 | 仅 PLQ110（一加 Ace 6） | 仅 PLQ110，但不校验内核环境白名单 |
| 内核依赖 | 5 世代 KMI：正式 `6.6-android15-8-4k`、`6.12-android16-5-4k`、`6.12-android16-6-4k`；实验 `6.1-android14-11-4k`、`6.18-android17-5-4k`；按 `osrelease` 自动路由，缺失时降级纯用户态 | 全功能校验内核与 dtbo 环境（stock/r2/uwu）；不要求刷本项目内核，但 dtbo 必须与内核匹配；BL 解锁 + root | **不绑定内核版本/环境**，任意 PLQ110 内核只要 dtbo 可读 |

## 3. 功能逐项对比

| 功能 | cvchg（v2.5.0 / v2.6.0-beta.1） | ChargeKit v1.4.4 | 评价 |
|---|---|---|---|
| PD / QC | 上游默认**交还原厂**；本仓库 GPL 引擎 fork 在 Ace 6 上默认加 `pdqc_27w`（`WIRED_ICL`/`SPEC_VOTER` 2000→3000mA，等价 27W），其他机型默认关 | 默认 `pdqc_27w`：PD/QC 3A（约 27W），`input-power-mw=27000` | 我们要 PD/QC 27W；上游 cvchg 不提供，本仓库 fork 已补 |
| UFCS | 连续 CC/CV；`UFCS_CAP_MAX` 默认 9100mA（自动按机型标定）；200ms 步进，PR 模式 10mA 精度 | 默认 `ufcs120_pps65`：UFCS 120W 上限，规则值 10.95A（120W 标签）；受 APDO/CP/温控限制 | 我们更激进；cvchg 更偏向闭环安全 |
| PPS | 连续 CC/CV；`PPS_CAP_MAX` 默认 5000mA；500ms 周期、50/25mA 细步进；可选 `PPS_55W_UNLOCK=1` 运行期解锁 55W | 默认 PPS 软件上限 10.95A、协议标签 120W；受 APDO/CP/温控限制 | 我们的软件上限更高；cvchg 有 55W 解锁与更细步进 |
| SVOOC / VOOC | 默认纳入加速体系；AP 100mA 去阶梯恒压 / ADSP `VOOC_CURR` 温控协同；`SVOOC_CAP_MAX` 独立 | 保留原厂 VOOC；`lock_votes`/`rm_lcf`/温度伪装默认关 | cvchg 覆盖更完整 |
| 恒压（CV） | Rust 闭环连续恒压（UFCS/SVOOC/PPS）；`FV_TARGET`/`SETPOINT` 可配；`stock_tail` 尾段继续记录 | 可选 `cv_daemon`（默认关；`cv.conf` 基线 9100/5000、PLQ110 `cv_ufcs_max_ma=10950`、2000ms 循环；`rm_lcf` 可选） | cvchg 默认开启且是闭环；我们默认关闭 |
| 闭环温控 | 30s 滑窗速度型 PI，默认目标 45.0°C；门控 `shell_back` 壳温注入；`T_FG` 72–78.5°C 只读阶梯保护；高/低温自动交还（<15°C / ≥49.5°C） | 默认原厂温控（`THERMAL_RELAX=0`）；可选剥离温控票并将上限抬到 48/53°C；unthrottle 有温度兜底（关闭时固定 48/53°C）；无壳温注入/PI | cvchg 完整性与安全性明显更强 |
| 系统旁路（PLC） | 检测到系统旁路立即释放全部强控并恢复壳温；可选 `BYPASS_FORCE_BUCK=1` 强制 5V Buck 0W | 无 PLC 让渡逻辑 | cvchg 独有，是我们 P0 借鉴项 |
| 关机截止电压解容 | Mode A1：纯用户态覆盖 `GAUGE_SHUTDOWN_VOLTAGE`/`TARGET_SHUTDOWN_VOLTAGE`；自动解析 DDRC；可选禁止 1% 超级省电；`.ko` 无关 | 无等价功能；`ddrc` 是保留/解除深放策略（默认关），不是关机电压解容 | cvchg 独有 |
| 夜间温控 | 支持 `NIGHT_THERMAL_*`（默认关闭，23:00–07:00 / 38°C 模板） | 无 | cvchg 独有 |
| 协议握手/曲线 | 4 协议握手详情 `ADV_SIG`；CSV 曲线（含 `stock_tail`）与 WebUI 实时刷新 | WebUI 监控曲线（150 点）；无握手详情/CSV/诊断包 | cvchg 更强 |
| 诊断包 | WebUI 一键导出脱敏 ZIP（`recon`/日志/CSV/状态） | 无；只能看 `service.log`/日志页 | cvchg 独有 |
| 在线更新 | `updateJson`（正式版与预发布都会提示，用户自选） | 手动从 GitHub Releases 下载 | cvchg 更方便，但跟自动分发相关 |
| WebUI | 三页（总览/调参/诊断），`index.html + style.css + 10 个 js/*.js`，模块化 | 五页（监控/功能/恒压/系统/关于），v1.4.4 左右滑动 + 切页降载 + 门禁可视化 | 各有侧重：cvchg 信息/诊断更全，我们更贴近刷写/开关场景 |
| Root 管理器 | KernelSU / APatch / Magisk / Kitsune Mask（`v2.4.1` 起修好 Magisk） | README 以 FinaSU/KernelSU 管理器为准；未声明 APatch/Magisk 支持 | 设备侧选择 root 管理器时要看清 |
| BL / 越狱门禁 | 无 BL 门禁；不写分区，因此支持伪回锁与越狱临时 root | 全功能：BL 锁定/未知/越狱 → kernel 让位；Lite：BL 未解锁/未知/越狱 → **拒绝安装** | 对 BL 锁定设备，cvchg 是唯一路线 |

## 4. Ace 6（PLQ110）上的参数取舍

- **ChargeKit**（v1.4.4，默认）：
  - PD/QC 27W（3A、27000mW）；
  - UFCS 上限 120W / 10.95A（`ufcs_strategy_* = 10950`、`curr_max_ma=10950`）；
  - PPS 软件上限 10.95A、协议标签 120W（`0x78`）；实际受 APDO、CP、CPA 与温控/IBAT 限制；
  - 默认原厂温控与开屏限流（`SCREEN_RELAX=0`、`THERMAL_RELAX=0`、`STOP_HORAE=0`），`cv_daemon`/`fake_temp` 默认关；
  - 规则仅 PLQ110，不向其他机型写规则；以后扩展只允许 QC/PD 与 PPS 55W。
- **cvchg**：
  - v2.4 历史静态表里 PLQ110：Qcom / 2S / FV 4560 / PPS clamp 4480 / UFCS cap 10950 / PPS cap 5000 / VOOC 120W / OVER_HIGH 510（仅历史参考）；
  - v2.4.3+ 已无静态表，Ace 6 走运行时 DT + sysfs 自动标定；当前配置文档的普通基线为 `UFCS_CAP_MAX=9100`、`PPS_CAP_MAX=5000`、`FV_TARGET=4560`、`SETPOINT=4560`、`THERMAL_TARGET=450`（一加 13 参考基线，其他机型首启自动按本机安全压限标定）；
  - PD/QC 默认交还原厂；SVOOC 默认加速；可选 `PPS_55W_UNLOCK`（针对原厂锁 33W PPS 且具备 ≥5A 电荷泵的机型）；
  - **在 Ace 6 上实际标定出来的值，需要装后跑 `cvchg recon` 和 WebUI/诊断页确认，不能直接拿一加 13 基线或 v2.4 旧表当结论**。

一句话：**要我们这套 PD/QC 27W + UFCS 120W + PPS 10.95A 调参，就留 ChargeKit；要闭环温控、旁路让渡、关机电压解容、诊断包，就换 cvchg，但要接受它的默认参数与行为。**

## 5. 兼容、互斥与切换

### 5.1 门禁与共存矩阵

| 设备状态 | ChargeKit 全功能 | ChargeKit Lite | cvchg |
|---|---|---|---|
| BL 已解锁 + 永久 root + 未装 cvchg | dtbo 引擎可用 | 可用（目标用户） | 可装（需要有 oplus_chg_v2/votable 与匹配 KMI 才有完整能力） |
| BL 已解锁 + 永久 root + 已装 cvchg | 检测到 cvchg → kernel 模式，只让位不加速 | **检测到 cvchg → 拒绝安装/停止服务，禁止同装** | 接管加速 |
| BL 锁定 / 伪回锁 / 越狱临时 root | kernel 模式，只让位 | **安装时直接拒绝** | 可用（不写分区） |
| 未刷本项目内核 | 全功能按环境校验（stock/r2/uwu）；Lite 不校验内核白名单 | 不限内核（PLQ110 + dtbo 可读） | 不依赖本项目内核；看 KMI 与设备条件 |

- 全功能 ChargeKit 的让位链路：`engine_select` 依次判断 `jailbreak → bl-locked → bl-unknown → cvchg-present`，任一命中即 `ENGINE=kernel`、`DTBO_WRITE_ALLOWED=0`，不写 dtbo、不启动 unthrottle/cv_daemon、不做环境刷新。
- **隐形坑**：ChargeKit 之前写入 dtbo 的规则不会因为让位/卸载自动还原；改走 cvchg 前必须先把 dtbo 还原为原厂，否则原厂充电驱动仍会读旧 dtbo 规则，与 cvchg 的恒压/温控叠加。
- **Lite + cvchg 同装**：Lite 现会检测 cvchg（安装拒绝、运行跳过），但代码仍禁止同装；cvchg 同时用内核钩子 + 投票时不要与 ChargeKit unthrottle 并行。
- **cvchg 已安装但 `.ko` 没加载**：全功能 ChargeKit 的 `cvchg_detect` 只要发现模块目录有 `bin/cvchg` 或 `bin/ko`（且无 disable/remove）就会判 `installed` 并让位；如果 cvchg 的内核模块因 KMI/权限失败未加载，结果可能是「两套都不加速」。装完 cvchg 务必看 `/sys/module/cvchg`、`dmesg` 与诊断页；确认 `CVCHG_STATE=running`。

### 5.2 切换步骤（ChargeKit → cvchg）

1. 打开 ChargeKit WebUI，先把 dtbo 还原为原厂（或刷回本机 `dtbo_stock.img`/官方包）；确认 `obk` 报告已还原、校验通过。
2. 停用并卸载 ChargeKit 模块，重启；确认 unthrottle 不再运行、投票所有权已释放。
3. 安装 cvchg：日常建议最新正式版 `v2.5.0`；Magisk/Kitsune 至少 `v2.4.1`；`v2.6.0-beta.1` 只建议参与测试。安装后**完整重启**。
4. 检查：`uname -r` 是否在 KMI 支持矩阵（Ace 6 的 stock `6.6.118-android15-8` 对应 `6.6-android15-8-4k`，4k 页）；`/sys/module/cvchg` 是否出现；`dmesg`/WebUI 诊断页是否报 `insmod` 失败；运行 `cvchg recon` 看自动标定结果。
5. 需要让 cvchg 接管的同时保留 ChargeKit 的门禁/告警，可重新安装**全功能** ChargeKit（它会自动让位）；**绝对不要装 Lite**。
6. 想从 cvchg 回 ChargeKit：先卸载 cvchg 并重启（确认 `/sys/module/cvchg` 消失、无残留），再装 ChargeKit 并重新应用 dtbo 规则；确认 BL 已解锁、非越狱临时 root。

## 6. 安全设计对比

| 维度 | cvchg | ChargeKit |
|---|---|---|
| 电压/电流保护 | 电芯过压 `FAILSAFE` 锁存、11V 电荷泵压差余量、协议功率上限、`T_FG` 只读保护、`SVOOC`/`PPS` 档位与线缆约束 | 依赖原厂充电栈与硬件保护；`obk` 不绕过原厂 OCP/BTB/过温；unthrottle 温度兜底（最高 48/53°C）与释放逻辑 |
| 过温 | PI 闭环 + 壳温注入 + 高温 49.5°C 交还；夜间目标可调 | `THERMAL_RELAX=0` 时原厂温控；可选抬到 48/53°C（需用户主动开） |
| 低温 | <15°C 释放强控，≥17°C 恢复 | 依赖原厂低温策略；打开温控解限时仍受温度兜底 |
| 失败与退出 | RAII/Drop、`catch_unwind`、`.ko` 崩溃防循环、`insmod` 失败降级用户态、周期性对账 | 引擎门禁、服务 watchdog、配置损坏时 `ENABLE=0`、卸载按所有权释放、dtbo SHA/救砖备份 |
| 设备改动面 | 不改分区，风险集中在 kprobe 与运行期节点 | 改 dtbo（可还原/可救砖），风险集中在 BL/AVB 与分区写入 |
| 风险特征 | 内核钩子 ABI/OTA 兼容、kprobe 失败、模型自动标定偏差 | 锁 BL 写 dtbo 风险、内核/dtbo 版本不匹配、门禁被误绕过 |

两边都提示：高功率持续快充会增加发热/电池老化；需要正规 E-marker 线材与合规充电器，异常发烫立即停用。不能把「Host 测试通过」当成真机安全验证。

## 7. 验证状态（截至 2027-01-02）

- **cvchg**：`v2.5.0` 发布说明称 136/136 Rust 单测、12/12 WebUI；`v2.6.0-beta.1` 称 156/156 Rust 单测（含 43 组闭环物理仿真与 4 份脱敏合成回放样本）、12/12 WebUI、clippy 0 警告。**主机测试/仿真很多，但不是 Ace 6 真机测试**；文章说的「54 款实测」没有独立可复现报告。
- **ChargeKit**：Host 测试通过——`check` 全项、引擎门禁 372 项、service 66 项、unthrottle 107 项、dtbo 19 项、PPS 2 项、Lite 17 项；CI 通过；**Ace 6 真机的 PPS/APDO/11V/持续功率/DTBO、WebView 滑页手感仍未验收**。
- **双方共同未验证**：Ace 6 上各自的实际长期功率曲线、温控、OTA 后 KMI/ABI 变化、与系统充电/旁路同时开启的边界行为。评估时请把「文档声明」「Host 测试」「真机实测」三列分开。

## 8. 对 ChargeKit 的借鉴优先级（不照搬代码）

| 优先级 | 借鉴点 | 理由 | 约束 |
|---|---|---|---|
| P0 | 系统旁路（PLC）让渡 | 当前 ChargeKit 没有 PLC 逻辑，系统旁路时可能继续干预 | 需先确认 Ace 6 的 PLC 节点与状态；独立实现，不复制 cvchg 代码 |
| P1 | 一键脱敏诊断包 + 状态可视化 | 现在只有日志页，排障成本高 | 需要脱敏与固定 schema；注意隐私 |
| P1 | 只读安全护栏/异常交还 | 补 T_FG、电压余量、过压锁存等思路 | 按 Ace 6 原厂边界重新标定，不能直接套 cvchg 阈值 |
| P1 | 离线/插电状态事件驱动（减少轮询） | 降低 shell 轮询与电池消耗 | 可作为后续 WebUI/守护优化方向 |
| P2 | CSV 曲线/握手详情 | 便于真机验收 | 先补数据层与导出 |
| P3 | Rust 状态机/多机型/内核引擎 | 工程量大、跨路线风险 | 2027-01-02 起已按 GPL-2.0-only 收编为 `engine/` 独立引擎；ChargeKit dtbo 路线继续保留，按门禁二选一 |

## 9. 文章/上游声明核对

| 声明 | 核对结果 |
|---|---|
| 「不刷分区、不改 dtbo、kprobe 运行期、支持伪回锁与越狱临时 root」 | 与 cvchg `main` README 一致；这是其路线优势 |
| 「5 世代 GKI KMI」 | 正式 `6.6-android15-8` / `6.12-android16-5` / `6.12-android16-6`；`6.1-android14-11` / `6.18-android17-5` 为实验性 |
| 「v2.4 内置 59 款 Profile」 | 是 v2.4 状态；`v2.4.3` 起已移除静态表，现行走运行时自动标定，Ace 6 需实机 `recon` 确认 |
| 「适用 Magisk」 | 文章按 v2.4 说支持，但 `v2.4.0` 在 Magisk 会报 `! Unzip error`，`v2.4.1` 才修；装 Magisk 请用 `v2.4.1+` |
| 「v2.5.0 的 `ko_abi`」 | tag 内 README 残留 `ko_abi=9`；Release 说明与 `main` 为 `ko_abi=10`，升级要重启 |
| 「CPU 低约 34 倍 / 内存 1/3 / 先天免疫竞态 / 54 款实测 / 100% 无残留」 | 作者自述或营销性表达，没有独立基准与复现报告；只能作为方向参考 |
| 「v2.6.0-beta.1」 | 仍是预发布，充电算法大改；日常使用优先 v2.5.0，beta 用于验证 |
| 「Ace 6 可用」 | 硬件在 cvchg 支持面内（`oplus_chg_v2` + votable、6.6 KMI），但最新版是自动标定；我们**没有 Ace 6 真机实测证据**，装前备份并先看 `recon` |

## 10. 参考来源

- cvchg `v2.5.0` Release：<https://github.com/aapplle/op13-cvchg/releases/tag/v2.5.0>
- cvchg `v2.6.0-beta.1` Release：<https://github.com/aapplle/op13-cvchg/releases/tag/v2.6.0-beta.1>
- cvchg `v2.4.3`（移除静态表）Release：<https://github.com/aapplle/op13-cvchg/releases/tag/v2.4.3>
- cvchg `v2.4.1`（Magisk 修复）Release：<https://github.com/aapplle/op13-cvchg/releases/tag/v2.4.1>
- cvchg `main` README：<https://github.com/aapplle/op13-cvchg/blob/main/README.md>
- cvchg 配置说明（`产物/cvchg/README.md`）：<https://github.com/aapplle/op13-cvchg/blob/main/%E4%BA%A7%E7%89%A9/cvchg/README.md>
- cvchg v2.4.2 历史参考表（ChargeKit 仓库）：[device-matrix-cvchg-v2.4.2-reference.md](https://github.com/yjysy2004/Ace6-ChargeKit/blob/main/docs/device-matrix-cvchg-v2.4.2-reference.md)
- 酷安长文（v2.4 作者自述）：<https://www.coolapk.com/feed/75770444>
- Ace6 ChargeKit `v1.4.4-ace6.49` Release：<https://github.com/yjysy2004/Ace6-ChargeKit/releases/tag/v1.4.4-ace6.49>
- 正式版统一页 `ace6-v1.2.0`：<https://github.com/yjysy2004/Ace6-Kernel-Lab/releases/tag/ace6-v1.2.0>
- 本仓库 GPL 引擎 fork：`engine/ACE6-FORK.md`（cvchg v2.6.0-beta.1，GPL-2.0-only）

---

*本文是截至 2027-01-02 的版本快照。上游更新后结论可能变化；以各自最新 Release 与真机验收为准。*
