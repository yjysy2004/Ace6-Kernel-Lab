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

    # Btrfs selects BLK_CGROUP_PUNT_BIO, which adds two fields to the private
    # struct blkcg_gq in block/blk-cgroup.h. Vendor modules never see this
    # private header; hide the fields from genksyms so block export CRCs stay
    # stock while the kernel still gets async bio punt support.
    bg_path = src / 'block/blk-cgroup.h'
    if bg_path.exists():
        bg = bg_path.read_text()
        old_block = ('#ifdef CONFIG_BLK_CGROUP_PUNT_BIO\n'
                     '\tspinlock_t\t\t\tasync_bio_lock;\n'
                     '\tstruct bio_list\t\t\tasync_bios;\n'
                     '#endif\n')
        new_block = ('#ifdef CONFIG_BLK_CGROUP_PUNT_BIO\n'
                     '#ifndef __GENKSYMS__\n'
                     '\tspinlock_t\t\t\tasync_bio_lock;\n'
                     '\tstruct bio_list\t\t\tasync_bios;\n'
                     '#endif\n'
                     '#endif\n')
        if old_block in bg:
            bg_path.write_text(bg.replace(old_block, new_block, 1))
            print('abi guard: hid blkcg_gq async fields from genksyms')
        elif 'struct bio_list\t\t\tasync_bios;' in bg and '#ifndef __GENKSYMS__' in bg:
            print('abi guard: blkcg_gq async fields already hidden')
        else:
            raise SystemExit('abi guard: blkcg_gq async fields pattern not found')
    else:
        print('abi guard: block/blk-cgroup.h not present; skipped')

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


    # P1 bridge: NETFILTER_FAMILY_BRIDGE adds hooks_bridge inside netns_nf
    # (net->nf), shifting struct net. Move it to a hidden tail field of
    # struct net and patch the few references; netns_nf stays stock.
    nf_h = src / 'include/net/netns/netfilter.h'
    ns_h = src / 'include/net/net_namespace.h'
    if nf_h.exists() and ns_h.exists():
        t = nf_h.read_text()
        blk = ('#ifdef CONFIG_NETFILTER_FAMILY_BRIDGE\n'
               '\tstruct nf_hook_entries __rcu *hooks_bridge[NF_INET_NUMHOOKS];\n'
               '#endif\n')
        if blk in t:
            nf_h.write_text(t.replace(blk, '', 1))
        ns = ns_h.read_text()
        if 'kabi_hooks_bridge' not in ns:
            anchor = re.search(r'\n\} __randomize_layout;', ns)
            if not anchor:
                raise SystemExit('abi guard bridge: struct net closing brace not found')
            tail = '''
	/* ABI guard (ace6/P1 bridge): hooks_bridge relocated from netns_nf;
	 * appended at tail and hidden from genksyms so struct net stays stock. */
#ifdef CONFIG_NETFILTER_FAMILY_BRIDGE
#ifndef __GENKSYMS__
	struct nf_hook_entries __rcu *kabi_hooks_bridge[NF_INET_NUMHOOKS];
#endif
#endif
} __randomize_layout;'''
            ns = ns[:anchor.start()] + tail + ns[anchor.end():]
            ns_h.write_text(ns)
        n = 0
        for pat in ('*.c', '*.h'):
            for f in src.rglob(pat):
                if not f.is_file() or '.git' in f.parts:
                    continue
                try:
                    ft = f.read_text(errors='ignore')
                except Exception:
                    continue
                c = ft.count('net->nf.hooks_bridge')
                if c:
                    f.write_text(ft.replace('net->nf.hooks_bridge', 'net->kabi_hooks_bridge'))
                    n += c
                    print(f'abi guard bridge: patched {f.relative_to(src)} ({c})')
        print(f'abi guard: bridge hooks_bridge moved to hidden net tail ({n} refs)')

if __name__ == '__main__':
    if len(sys.argv) != 2:
        raise SystemExit('usage: fix_abi_layout.py <kernel-src-root>')
    main(sys.argv[1])
