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
