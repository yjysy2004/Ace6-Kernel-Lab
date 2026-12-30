#!/usr/bin/env python3
"""Keep vendor module ABI intact while enabling NF_TABLES and IPVLAN.

NF_TABLES: upstream embeds `struct netns_nftables nft` in the middle of
`struct net`, which changes offsets of later fields for every vendor module.
Move it to the tail of `struct net` (all existing offsets stay identical)
and hide the appended field from genksyms via `__GENKSYMS__` so MODVERSIONS
CRCs stay at stock values. (Stock already enables NETFILTER_XT_TARGET_TRACE,
so `sk_buff.nf_trace` already exists and nftrace still works.)

IPVLAN: `IPVLAN_L3S` selects `NET_L3_MASTER_DEV`, which adds fields to
`struct net_device` and `struct netns_ipv4`. Change it to depend on
`NET_L3_MASTER_DEV` instead of selecting it: IPVLAN keeps L2/L3 modes,
L3S mode is disabled (ipvlan.h already provides ENOTSUPP stubs).
"""
import re
import sys
from pathlib import Path


def main(src_root):
    src = Path(src_root)

    ns_path = src / 'include/net/net_namespace.h'
    text = ns_path.read_text()
    field_re = re.compile(
        r'#if defined\(CONFIG_NF_TABLES\) \|\| defined\(CONFIG_NF_TABLES_MODULE\)\n'
        r'\s*struct netns_nftables\s+nft;\n#endif\n')
    if field_re.search(text):
        text, n = field_re.subn('', text, count=1)
        assert n == 1
    elif '#ifndef __GENKSYMS__' not in text:
        raise SystemExit('abi guard: struct net nft field not found')
    if 'ABI guard (ace6): keep every stock field offset' not in text:
        anchor = re.search(r'\n\} __randomize_layout;', text)
        if not anchor:
            raise SystemExit('abi guard: struct net closing brace not found')
        tail = '''
	/* ABI guard (ace6): keep every stock field offset intact; append the
	 * nftables pernet field at the tail and hide it from genksyms so the
	 * MODVERSIONS CRC of struct net stays identical to the stock kernel. */
#if defined(CONFIG_NF_TABLES) || defined(CONFIG_NF_TABLES_MODULE)
#ifndef __GENKSYMS__
	struct netns_nftables	nft;
#endif
#endif
} __randomize_layout;'''
        text = text[:anchor.start()] + tail + text[anchor.end():]
    ns_path.write_text(text)
    print('abi guard: struct net nft field moved to tail (hidden from genksyms)')

    kc_path = src / 'drivers/net/Kconfig'
    kc = kc_path.read_text()
    block_re = re.compile(r'config IPVLAN_L3S\n(?:\tdepends on [^\n]+\n|\tdef_bool [^\n]+\n|\tselect [^\n]+\n)+')
    match = block_re.search(kc)
    if not match:
        raise SystemExit('abi guard: IPVLAN_L3S Kconfig block not found')
    block = match.group(0)
    if '\tdepends on NET_L3_MASTER_DEV\n' not in block:
        if '\tselect NET_L3_MASTER_DEV\n' not in block:
            raise SystemExit('abi guard: IPVLAN_L3S select line not found')
        block = block.replace('\tselect NET_L3_MASTER_DEV\n', '\tdepends on NET_L3_MASTER_DEV\n', 1)
        kc = kc[:match.start()] + block + kc[match.end():]
    kc_path.write_text(kc)
    print('abi guard: IPVLAN_L3S now depends on NET_L3_MASTER_DEV (L3S disabled, L2/L3 kept)')


if __name__ == '__main__':
    if len(sys.argv) != 2:
        raise SystemExit('usage: fix_abi_layout.py <kernel-src-root>')
    main(sys.argv[1])
