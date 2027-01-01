#!/usr/bin/env python3
"""Assert uwu P0 feature alignment and forbidden-feature policy in final .config."""
import argparse
import json
import sys
from pathlib import Path

P0 = ("NFS_V4 NFS_V4_1 NFS_V4_2 NTFS3_FS_POSIX_ACL BTRFS_FS_POSIX_ACL XFS_POSIX_ACL "
      "NFT_XFRM NFT_DUP_IPV4 NFT_DUP_IPV6 NFT_FIB_IPV4 NFT_FIB_IPV6 NF_TABLES_NETDEV "
      "NF_TABLES_ARP NET_CLS_FLOWER NET_ACT_CTINFO NET_ACT_TUNNEL_KEY NET_ACT_VLAN "
      "NET_SCH_PIE NET_SCH_ETS CIFS DAMON_PADDR DAMON_RECLAIM DAMON_LRU_SORT").split()
DEPS = ("NFS_FS BTRFS_FS XFS_FS NTFS3_FS NF_TABLES NF_TABLES_INET NF_TABLES_IPV4 "
        "NF_TABLES_IPV6 XFRM NF_CONNTRACK NF_CONNTRACK_MARK NETFILTER NET_CLS_ACT "
        "NET_CLS NET_SCHED SUNRPC_BACKCHANNEL NF_DUP_IPV4 NF_DUP_IPV6 NFT_FIB "
        "NETFILTER_FAMILY_ARP KEYS FS_POSIX_ACL DAMON").split()
FORBIDDEN = ("NF_TABLES_BRIDGE NFT_FLOW_OFFLOAD NF_FLOW_TABLE NFT_SYNPROXY "
             "NETFILTER_SYNPROXY SYN_COOKIES BRIDGE_NETFILTER KSM ZSWAP MPTCP "
             "FANOTIFY CGROUP_PIDS HMBIRD_SCHED").split()


def parse(path):
    out = {}
    for line in Path(path).read_text(errors='replace').splitlines():
        line = line.strip()
        if line.startswith('CONFIG_') and '=' in line:
            k, v = line[7:].split('=', 1)
            out[k] = v
        elif line.startswith('# CONFIG_') and line.endswith(' is not set'):
            out[line[len('# CONFIG_'):-len(' is not set')]] = 'n'
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('config')
    ap.add_argument('--json-out')
    ap.add_argument('--hmbird', choices=('absent', 'present'), default='absent')
    a = ap.parse_args()
    cfg = parse(a.config)
    missing = [k for k in P0 + DEPS if cfg.get(k) != 'y']
    forbidden = [k for k in FORBIDDEN if cfg.get(k) in ('y', 'm')]
    hmbird_val = cfg.get('HMBIRD_SCHED', 'absent')
    if a.hmbird == 'present':
        forbidden = [k for k in forbidden if k != 'HMBIRD_SCHED']
        hmbird_ok = hmbird_val == 'y'
    else:
        hmbird_ok = hmbird_val not in ('y', 'm')
    report = {'p0_total': len(P0), 'deps_total': len(DEPS),
              'missing': missing, 'forbidden_present': forbidden,
              'hmbird_sched': hmbird_val, 'hmbird_expected': a.hmbird,
              'hmbird_ok': hmbird_ok,
              'feature_match': not missing and not forbidden and hmbird_ok}
    text = json.dumps(report, ensure_ascii=False, indent=2)
    print(text)
    if a.json_out:
        Path(a.json_out).write_text(text)
    return 0 if report['feature_match'] else 1


if __name__ == '__main__':
    sys.exit(main())
