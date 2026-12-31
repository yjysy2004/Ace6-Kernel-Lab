# 2026-12-31 会话蒸馏：Ace6 内核、ABI 实验与 Kernel Center v2.6.1

> 全会话主线见 `2026-12-27_31-full-session-distillation.md`（含 AERA Recovery 与 ChargeKit）。
>
> 范围：本日 Ace6 R2/uwu 内核 P0、R2 非 root profile、P1 NFT 三功能 ABI 实验、Kernel Center v2.6.1 模块、真机只读/写冒烟、CI 与交付。所有数字来自本日 GitHub Actions 产物与本地测试；未做的明确标未做。

## 1. 环境与基线

- 设备：OnePlus Ace 6（PLQ110），Android 17 / ColorOS 17，当前运行内核 `6.6.118-android15-8-ge10635625ae9-abogki577807702-4k`（R2 系列），FinaSU 2.2.3 + SUSFS 2.4.0；uwu 线为 `6.6.142`。
- 仓库：`/root/ktm-klab`，GitHub `yjysy2004/Ace6-Kernel-Lab`，主线 `main`；内核 pin 源 `OnePlusOSS/android_kernel_common_oneplus_sm8750` commit `65b954a773b183a9999b06bb1b2f921f12eaaf11`（R2）。
- 模块成品工作副本：`/root/ktm-klab-work/kc-2.6.1/`（从仓库 `experiments/` 移出，保持 main 干净）；输出目录 `/storage/emulated/0/dsh工作站/03-输出/Ace6内核充电协议研究-20261228/`。
- 安全边界：本轮没有刷入任何新内核；真机写操作只做可控冒烟并恢复原值；原 `module/ace6_kernel_center` v2.6.0 保持未改（`v2.6.0-source.sha256` 全部 OK）；ChargeKit/PPS/APDO/11V/CP/ICL/IBAT 未改（历史最新 `v1.1.26-ace6.37` tag `154584a`，设备此前仍 v1.1.20，未刷入）。

## 2. R2 P0 基线（此前完成，今日继续沿用）

- P0 配置：NFSv4/ACL、nft XFRM/DUP/FIB/NETDEV/ARP、tc flower/actions/PIE/ETS、CIFS；`mount-share.sh nfs4` + ACL。
- 已知通过记录：
  - R2 daily-root run `52892275291`（`1340d91`）：features 116、stock 9116/9116、3272/3272、layout/GKI 通过。
  - R2 full-root run `52898802865`（`0f70729`）：features 117、9116/9116、3272/3272、layout/GKI 通过。
  - uwu run `52892336277`：P0 23/23 + deps 23/23、forbidden 0、HMBIRD absent、ABI 4871/0/707/0（详见既有 P0 执行报告）。
- 本日发现并修复的关键问题：`baseline/build.sh` 把 `baseline/fix_abi_layout.py` 放在 `WITH_FINASU`（root profile）分支内，非 root profile 完全没套 ABI 保护，导致 `control`/`storage` stock 仅 8064/9116。

### 2.1 非 root ABI guard 修复（commit `4d42bf4`）

- 将 `python3 "$HERE/fix_abi_layout.py" "$SRC"` 移到 `if [[ $WITH_FINASU == 1 ]] ... fi` 之外，所有 profile 执行。
- 结果（main `1d6424c`，全部 **success**）：

| profile | run | features | stock | all_scanned | layout/GKI | Image SHA256 |
|---|---|---|---|---|---|---|
| control | 52909085968 | 65 | 9116/9116 | 3272/3272 | true/true | e111f35eaacb79662574009c5abe60ab3f80e316451b7d48118c6aea8d5462d8 |
| storage | 52912174944 | 75 | 9116/9116 | 3272/3272 | true/true | c9388534c22a80f6b03983b3349c957bd3b1467daf8068325ad009d53c9703b6 |
| containers | 52913858422 | 78 | 9116/9116 | 3272/3272 | true/true | 6168f7b31edf7c4dbcaf7f49fa03339323378badc041fa27365e3b1f503826f1 |
| games | 52917503508 | 66 | 9116/9116 | 3272/3272 | true/true | 5b41299b97c761831f3c69f6d6ee9ac779b643a63d771712555fc4d57e29a660 |

- 证据：`docs/ace6-kernel-lab/r2-nonroot-control-20261231.md`；输出 `Ace6-Kernel-R2-control验证.md`。
- 注意：`containers`/`games` 的 main commit 分别为 `86abec8`/`d55c27b`（文档提交，内核配置与 `4d42bf4` 相同）。

## 3. P1 NFT 三功能 ABI 实验（未合 main、未发布）

目标：在保持 9116/9116 导出 CRC 的前提下启用更多 nft 能力。**当前三项均未通过 ABI 门禁。**

| 分支 | commit | 配置 | run | 结果 |
|---|---|---|---|---|
| p1-nft-bridge | d641cd1 | NF_TABLES_BRIDGE + NFT_BRIDGE_META | 52902558959 | failure，stock 8137/9116，979 changed |
| p1-nft-flow | e7bcd1b | NF_FLOW_TABLE + NFT_FLOW_OFFLOAD | 52900576423 | failure，8137/9116，979 |
| p1-nft-synproxy | a1b88cb | NFT_SYNPROXY | 52900591463 | failure，9106/9116，10 changed |
| p1-flow-core | 30509c5（最新；前 b75229a/3a31481） | NF_FLOW_TABLE，关闭 NFT_FLOW_OFFLOAD | 52924801976（无 offload）→ 8137/979；52929260882（字段迁移后）**success**：stock 9116/9116，changed 0，features 117，layout/GKI true，Image `8770b3a4d77e8253ef691664a62852ac8a5d9574f40b55f59ac2e5d3b09b5dbf` | bisect + 修复尝试 |
| p1-syn-cookie | 94c9be7 | 仅 SYN_COOKIES=y | 52924808982 | **success** 9116/9116，features 117 |
| p1-bridge-family | d2e1cc7 | 仅写 NETFILTER_FAMILY_BRIDGE=y | 52924816080 | success 但 config-delta 无该符号（无提示 bool，单独写无效） |

### 3.1 根因（已确认部分）

1. **bridge**：`include/net/netns/netfilter.h` 的 `struct netns_nf` 在 `CONFIG_NETFILTER_FAMILY_BRIDGE` 下插入 `hooks_bridge[NF_INET_NUMHOOKS]`（约 40 字节），`struct net.nf` 位于 `struct net` 前部，顶掉后续 `ct/nft/ft` 偏移 → 大量导出 CRC 变化（979）。简单把 `hooks_bridge` 挪到 `netns_nf` 尾部仍会移动 `defrag_*`/KABI 字段；需要整体重排 `struct net`/`netns_nf` 或把所有受影响字段尾部化，属结构级改动。
2. **flow**：`NF_FLOW_TABLE` 改两处布局：
   - `struct net.ft`（`netns_ft`）——已由 `fix_abi_layout.py` 移到 `struct net` 尾部并 `__GENKSYMS__` 隐藏；
   - **`include/net/netns/conntrack.h` 的 `nf_tcp_net`/`nf_udp_net` 增加 `offload_timeout`**——此前未 guard，是 979 的另一个来源。
   - `p1-flow-core` 把 `offload_timeout` 字段迁移到尾部隐藏的 `struct netns_ft`，并改 `nf_flow_table_core.c`、`nf_conntrack_standalone.c`、`nf_conntrack_proto_tcp.c`、`nf_conntrack_proto_udp.c` 的 8 处引用；第一次构建因 `get_timeout` 的 `tn` 未使用触发 `-Werror`，已补 `(void)tn;` 并重跑 `run 52929260882`；**已 success：stock 9116/9116，changed 0，features 117，layout/GKI true**，Image SHA256 `8770b3a4d77e8253ef691664a62852ac8a5d9574f40b55f59ac2e5d3b09b5dbf`。flown core 可作候选；`NFT_FLOW_OFFLOAD` 尚未重新启用验证。
3. **synproxy**：`SYN_COOKIES` 单独开启通过 9116，说明 10 项 CRC 来自 `NETFILTER_SYNPROXY`/`NFT_SYNPROXY` 分支本身；10 项为：
   `__skb_flow_dissect`、`__skb_flow_get_ports`、`__skb_get_hash`、`nf_conntrack_find_get`、`nf_ct_delete`、`nf_ct_get_tuplepr`、`skb_flow_dissect_ct`、`skb_flow_dissect_hash`、`skb_flow_dissect_meta`、`skb_flow_dissect_tunnel_info`。
   还需源码级字段/结构定位；当前阻塞。
4. **bridge-family 实验的教训**：`NETFILTER_FAMILY_BRIDGE` 是无提示 bool，直接写 `.config` 不生效（config-delta 无符号）；它由 `NF_TABLES_BRIDGE`/`BRIDGE_NETFILTER` 等 select。

### 3.2 报告与证据

- `docs/ace6-kernel-lab/p1-nft-abi-evaluation-20261231.md`（整体评估）
- 输出 `P1-NFT-ABI研究报告.md`、`P1-NFT-bisect-20261231.md`
- 诊断产物目录（临时）：`/tmp/diag-bridge`、`/tmp/diag-flow`、`/tmp/diag-syn`、`/tmp/diag-flowcore`、`/tmp/flow-analysis`、`/tmp/diag-syncookie`；不作为仓库依赖。
- 分支：`p1-nft-bridge`、`p1-nft-flow`、`p1-nft-synproxy`、`p1-flow-core`、`p1-syn-cookie`、`p1-bridge-family` 均已推远端，保持独立；main 未合入。

## 4. Kernel Center v2.6.1（模块）

- 状态：**PARTIAL**；原始 v2.6.0 未改；工作副本 `/root/ktm-klab-work/kc-2.6.1`；输出目录 `KernelCenter-v2.6.1/`；GitHub 测试预发布 [kernel-center-v2.6.1-test](https://github.com/yjysy2004/Ace6-Kernel-Lab/releases/tag/kernel-center-v2.6.1-test)（`isPrerelease: true`）。
- 产物：模块 `Ace6-Kernel-Center-v2.6.1.zip` SHA256 `e2577db325e222c7c977ca37def127ae983ccfdb8cf4b34b8666e84f11cabf1a`；源码 `Ace6-Kernel-Center-v2.6.1-source.zip` SHA256 `a213b760529504083d45d2d4c61165e445ef4cdfcce412ec1c268c6cf91d94ca`。
- Host 测试：`validate.py`（22 文件）通过；`node test-console.js` 通过（含 10 个控件“恢复此项”按钮点击测试）；`tests/test-control.sh` **94 passed, 0 failed**。
- 真机写冒烟（临时独立 conf/state，恢复原值）：BBR/CAKE 实际切换并回滚；weaknet on/off 回读恢复；NAT/FWD 自有表；tmpfs 挂载/卸载；最终设备 `bbr3/cake/ip_forward=1/tcp_mtu_probing=1`，模块仍 v2.5.0。
- 限制：SELinux 当前 `Disabled`（无 enforce 节点，策略回归未做）；NFS/CIFS 无服务端工具（真机实际挂载未做）；UI 五页为导航级+逐项状态/独立进度/恢复按钮/诊断摘要，未逐项彻底重写。

### 4.1 模块实现要点

- **状态/配置**：`/data/adb/ace6_kernel_center.conf`（原子写）与 `.state`（原始值/事务）；`state.tx` 中断恢复；路径可用 `ACE6_*` 环境变量覆盖以便 mock。
- **BBR/CAKE**：共享 `default_qdisc`；记录 `ORIG_TCP_CC`/`ORIG_QDISC`；CAKE on→cake、BBR on→fq、都关→原始 qdisc；写入回读、失败回滚；不写死 cubic/pfifo_fast；CAKE off 无原始记录拒绝猜测。
- **weaknet**：逐参数存在性/快照/写入/回读；部分缺失 `WEAKNET_MISSING`；失败整批回滚；重复开启不覆盖原始快照；`weaknet_now` 支持 partial。
- **NAT/端口转发**：`nft -f` 批量替换自有表 `ace6_nat`/`ace6_fwd`，失败恢复旧表；IPv4 四段严格校验；IP 转发按 owner（nft_nat/veth）共享并恢复原值；只删自有表。
- **service/uninstall**：只恢复配置启用的功能；失败写 `.service.log`；`restore-all` 汇总恢复失败并保留 state/config 供重试；uninstall 清理自有规则/节点/临时文件/配置。
- **协议**：BBR/CAKE/weaknet/NAT/FWD/DAMON/NTSYNC/binfmt 保留旧结果行并追加 `STATUS/SUPPORTED/ENABLED/VERIFIED/EFFECTIVE/ERROR_CODE/MESSAGE`；旧 WebUI 取首行兼容。
- **WebUI**：五页（总览/性能/网络/监控/内核能力）；每项独立进度与“恢复此项”；诊断摘要；`ORIG_*`/回读/IP 转发展示；恢复按钮；页面切换刷新。
- **诊断**：`control.sh diagnose` 只读输出 `CHECK|RESULT|VALUE|EXPECTED|EVIDENCE|FIX`；`restore-all` 支持失败汇总与重试。
- 模块详细实现记录随源码包 `RELEASE-NOTES-kernel-center-v2.6.1.md`、`README.md` 与执行报告。

## 5. 交付位置与复现

- 内核文档：`docs/ace6-kernel-lab/r2-nonroot-control-20261231.md`、`p1-nft-abi-evaluation-20261231.md`、本文件。
- 模块源码/测试：`/root/ktm-klab-work/kc-2.6.1/`；成品：输出目录 `KernelCenter-v2.6.1/`；pre-release：`kernel-center-v2.6.1-test`。
- 复现关键命令：
  - `python3 baseline/validate.py`（如适用）、`python3 module/validate.py`、`node module/test-console.js`、`sh tests/test-control.sh`
  - R2 构建：`gh workflow run r1.yml --repo yjysy2004/Ace6-Kernel-Lab --ref <branch> -f mode=build -f profile=<control|storage|containers|games|full-root>`
  - 读取某次结果：`gh run view <id> --repo yjysy2004/Ace6-Kernel-Lab --json status,conclusion,jobs`；下载 `ace6-r2-<profile>-diagnostics-1` 看 `features.json`/`image-abi.json`/`task-layout.json`/`gki-policy.json`。
- 注意：GitHub Actions 曾有短暂 API EOF；重试即可。P1 构建约 20–30 分钟；同 ref 并发会取消，需串行。

## 6. 未完成 / 需要决策

- `p1-flow-core` run `52929260882` 已 **success**（9116/9116）；下一步再验证 `NFT_FLOW_OFFLOAD` 重新启用，及 bridge/synproxy 结构 guard。
- bridge 的 `hooks_bridge` 结构级重排、synproxy 的 10 项 CRC 尚未修；当前不可合 main。
- 模块 v2.6.1 测试预发布不是正式发布；SELinux/NFS-CIFS 真机项受限。
- ChargeKit 与内核刷机均未在本轮进行；设备仍运行旧内核/旧模块。
