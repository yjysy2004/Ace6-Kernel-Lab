# P1 NFT ABI 评估与 R2 非 root ABI guard 修复（2026-12-31）

## R2 非 root profile ABI 修复
- 问题：`baseline/build.sh` 中 `fix_abi_layout.py` 只在 `WITH_FINASU`（root profile）分支执行；`control`/`storage` 等非 root profile 没套 guard，stock 仅 8064/9116。
- 修复：所有 profile 均执行 `fix_abi_layout.py`（commit `4d42bf4`）；待 `control` 构建验证，通过后串行 `storage`/`containers`/`games`。

## P1 NFT 结果（均未合入 main/未发布）
| 分支 | 配置 | stock ABI 结果 | 结论 |
|---|---|---|---|
| `p1-nft-bridge` (`d641cd1`) | `NF_TABLES_BRIDGE=y`, `NFT_BRIDGE_META=y` | 8137/9116，979 项变化 | `include/net/netns/netfilter.h` 的 `struct netns_nf` 在 `NETFILTER_FAMILY_BRIDGE` 下新增 `hooks_bridge[NF_INET_NUMHOOKS]`，位于 `struct net.nf` 内，会改变 `struct net` 后续字段布局；仅挪 hooks_bridge 仍会改变 `netns_nf` 大小并移动后续字段；需结构性重排，当前按 ABI 阻塞，不进日用。 |
| `p1-nft-flow` (`e7bcd1b`) | `NF_FLOW_TABLE=y`, `NFT_FLOW_OFFLOAD=y` | 8137/9116，979 项变化（与 bridge 改变集合相同） | 日志确认 `struct net.ft` 已移到尾部并从 genksyms 隐藏，但仍有同量级 ABI 变化；需继续定位 netns/flowtable 相关额外布局；当前阻塞。 |
| `p1-nft-synproxy` (`a1b88cb`) | `NFT_SYNPROXY=y` | 9106/9116，10 项变化 | `__skb_get_hash`、`__skb_flow_dissect*`、`nf_conntrack_find_get`/`nf_ct_*`；需结构级 guard 研究，当前阻塞。 |

结论：P1 不以“直接开配置”进日用；需要结构级 guard 且通过 9116/0 后才谈。当前只保留独立分支与评估记录。


## flow-core 后续突破（2026-12-31 晚间更新）
- bisect：关闭 `NFT_FLOW_OFFLOAD` 后仍 8137/9116、979；`SYN_COOKIES` 单独启用通过 9116。
- 定位：`NF_FLOW_TABLE` 除 `struct net.ft` 外，还在 `netns/conntrack.h` 给 `nf_tcp_net`/`nf_udp_net` 加入 `offload_timeout`，改变 `struct net` 布局。
- guard：把两个 `offload_timeout` 迁到隐藏尾部的 `struct netns_ft`（`offload_timeout_tcp`/`_udp`），改 `nf_flow_table_core.c`、`nf_conntrack_standalone.c`、`nf_conntrack_proto_tcp.c`、`nf_conntrack_proto_udp.c` 共 8 处引用；修 `(void)tn;` 编译警告。
- `p1-flow-core` run `52929260882`（commit `30509c5`）：**success，stock 9116/9116，changed 0，features 117，layout/GKI true**，Image SHA256 `8770b3a4d77e8253ef691664a62852ac8a5d9574f40b55f59ac2e5d3b09b5dbf`。
- 当前状态：flow core 可作候选；`NFT_FLOW_OFFLOAD` 仍关闭、未重新启用验证；bridge `hooks_bridge`、synproxy 10 项 CRC 仍阻塞；全部未合 main、未发布、未刷机。


## flow-full / syn-alias 结果（2026-12-31 晚）
- `p1-flow-full` `bbaf087`（run `52932095606`，`NF_FLOW_TABLE=y` + `NFT_FLOW_OFFLOAD=y`，带 offload_timeout 迁移）：**success，stock 9116/9116，all_scanned 3272/3272，features 117，layout/GKI true**；Image SHA256 `f4193c0dfe5065f70b6d8ea1154c78f6047f4d06d4929ecd07b8d5876df71785`。
- `p1-syn-alias` `2106917`（run `52932566381`，`NFT_SYNPROXY=y`，`NF_CT_EXT_SYNPROXY` 别名到 stock ACCT 槽位）：**success，stock 9116/9116，all_scanned 3272/3272，features 117，layout/GKI true**；Image SHA256 `d49dd832e88661fb99d9b59ed2fba0be1a3d7c699ecc4a88c29d375cfe26442c`。
- 两条均 `flash_approved:false`、DO-NOT-FLASH；需真机 boot/双 recovery 验证。
- 组合分支 `p1-flow-syn` `bc96a55`（flow-full + synproxy guard）：run `52934723392` 进行中，用于确认两个 guard 不互相干扰。
- 仅剩 bridge（`hooks_bridge` 结构）未解。


## flow-syn / bridge 更新（2026-12-31 更晚）
- `p1-flow-syn` `bc96a55`（run `52934723392`）：**success，stock 9116/9116，all_scanned 3272/3272，features 117，layout/GKI true**；Image SHA256 `3447fdde6c410f928c4164ddcaecff2fa23f95dc3978ed5fa70da56e13e80bf3`；验证 flow offload_timeout guard 与 synproxy ACCT 槽别名互不干扰。
- `p1-bridge-abi` `d0f461f`（run `52934848752`）：编译失败，`nf_queue.c` 等仍引用 `net->nf.hooks_bridge`；全树自动替换后 `b2f5daf` 重跑 run `52938083627`，待结果。bridge 方案尚未被证伪。


## bridge-abi 结果（2026-12-31 更晚）
- `p1-bridge-abi` `b2f5daf`（run `52938083627`）：**success，stock 9116/9116，all_scanned 3272/3272，features 7/checked 120（含 3 项 bridge 断言），layout/GKI true**；Image SHA256 `43dd2fae748fc19925e597a4a169a2e49aa4453cff1c5982a3c48df5c530cfd9`。
- 首轮 `d0f461f` 编译失败是漏改 `nf_queue.c`/`br_input.c`/`nfnetlink_hook.c` 引用，非 ABI；改为全树替换 10 处后通过。
- 三功能合并分支 `p1-nft-all` `096e62c`：run `52942374952` 输入校验失败（漏更新 features.py 哈希，非 ABI）；补哈希 `de97044` 后 run `52943192257`：**success，stock 9116/9116，all_scanned 3272/3272，features 7/checked 120，layout/GKI true，Image `ae6d93f25446c4c6acd7861a9986edbb0b45585d718a92e2fc2d2351924a7987`**。


## 审计修复：synproxy 改用 KABI reserve（2026-12-31 晚）
- 审计指出 `NF_CT_EXT_SYNPROXY -> NF_CT_EXT_ACCT` 在运行时开启 conntrack accounting 时会冲突；旧方案不再推荐。
- 新分支 `p1-nft-kabi` `21db59a`：移除 synproxy enum/ext 长度项，把 `struct nf_conn_synproxy`（12B）+ 4B magic 放入 `struct nf_conn` 尾部两个 `ANDROID_KABI_RESERVE`（16B）；`nfct_synproxy` 用 magic 判断存在性；不占 ACCT、不改 `nf_ct_ext` 布局。
- `ANDROID_KABI_RESERVE` 按 `android_kabi.h` 是 LTS 回移预留 padding，不是 vendor 接口；`ANDROID_KABI_BACKPORT_OK` 未标，`ANDROID_OEM_DATA(1)` 未动。主要风险变为未来 LTS 回移/升级占用同字段；需评审并做运行时/真机验证。


## KABI run 结果与最终候选（2026-12-31 更晚）
- `p1-nft-kabi` `21db59a` run `52948457307`：**success，stock 9116/9116，all_scanned 3272/3272，features 7/checked 120，layout/GKI true**；Image `b2ee3010e54255d79588b43a489981cc64627b7a58d5146c828cef02ad5aa417`；ACCT 槽独立，KABI reserve 存状态+magic。
- `p1-nft-kabi` 合入 main（`ba9be87`，behind=0、模块 v2.6.0、CI 非 main 不打包旧模块），run `52952968165` 最终确认中。


## 最终候选（已同步 main）
- `p1-nft-kabi` `9774de5` run `52953768335`：**success，stock 9116/9116，3272/3272，features 7/checked 120，layout/GKI true**，Image `81dce57858a4c84595a152b50e76202fcbbc7e844cf9523764993acee40faac2`；module job 按预期 skipped（非 main 不打包旧模块）；双 recovery 已由用户确认此前测过，不再要求。


## 配置去重后续
- `d5d0cb8` run `52955382946`：**success 9116/9116**，Image `527bd3e7dee8954471c31bbffa49b9679651269acc62cdd28a023d5ec817aeb8`；override reassigning 42→5。
- 进一步把带尾注释的 `# CONFIG_X is not set # ABI...` 纳入去重/归一化，`a15fcfd` run `52957200608` 确认中。


## 最终候选通过（2026-12-31 晚）
- `p1-nft-kabi` `a15fcfd` run `52957200608`：**success，stock 9116/9116，all_scanned 3272/3272，features 7/checked 120，layout/GKI true**，Image `3a2111c052425eae75e0c31fbaf3c893f49f0403cf762531f19c420e47eda393`；override reassigning **0 条**（仅剩 1 条 DEFAULT_BBR3 choice warning）；module/upstream skipped（非 main）。
- 双 recovery 用户已确认此前测过，不再要求；仍未合 main、未发布、未刷机（flash_approved:false）。


## P1 合并 main（2026-12-31 晚）
- `p1-nft-kabi` 合入 main（merge `40941d8`，清理 `07a94d1`），main 同时包含 P0 + bridge + flow/offload + synproxy；main full-root run `52971852472` 验证中。
- 仍未发布/刷机；Kernel Center 仍 v2.6.0 main / v2.6.1 测试 pre-release。


## FinaSU 2.3.0 / 模块 COUI（追加）
- FinaSU pin 升级 v2.3.0（33493/UAPI7/同 signer）；R2 full-root run `52974419917` success 9116/features 120，Image `fde9dc47…`；uwu run `52977448700` 进行中。
- Kernel Center v2.6.2 与 ChargeKit v1.2.0 均改为 COUI 风格；Kernel Center 已合 main `a9e99b5`。
