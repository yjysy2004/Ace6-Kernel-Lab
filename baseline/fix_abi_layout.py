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
    # P1 flowtable experiment: NF_FLOW_TABLE adds struct netns_ft ft in the middle
    # of struct net; move it to the tail and hide from genksyms as well.
    ft_re = re.compile(
        r'#if IS_ENABLED\(CONFIG_NF_FLOW_TABLE\)\n'
        r'\s*struct netns_ft\s+ft;\n#endif\n')
    if ft_re.search(text):
        text, n = ft_re.subn('', text, count=1)
        assert n == 1
        anchor = re.search(r'\n\} __randomize_layout;', text)
        if not anchor:
            raise SystemExit('abi guard: struct net closing brace not found (ft)')
        ft_tail = '''
	/* ABI guard (ace6/P1 flow): keep stock field offsets; append ft at tail
	 * and hide it from genksyms. */
#if IS_ENABLED(CONFIG_NF_FLOW_TABLE)
#ifndef __GENKSYMS__
	struct netns_ft		ft;
#endif
#endif
} __randomize_layout;'''
        text = text[:anchor.start()] + ft_tail + text[anchor.end():]
        print('abi guard: struct net ft field moved to tail (hidden from genksyms)')
    elif 'struct netns_ft\t\tft;' in text:
        print('abi guard: struct net ft field already moved')
    else:
        print('abi guard: struct net ft field not present; skipped')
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


    # P1 flow: NF_FLOW_TABLE also adds offload_timeout to nf_tcp_net/nf_udp_net
    # inside netns_ct, shifting struct net. Relocate those fields to the hidden
    # tail struct netns_ft and patch the few references.
    flow_header = src / 'include/net/netns/flow_table.h'
    conntrack_h = src / 'include/net/netns/conntrack.h'
    if flow_header.exists() and conntrack_h.exists():
        fh = flow_header.read_text()
        if 'offload_timeout_tcp' not in fh:
            fh = fh.replace(
                '\tstruct nf_flow_table_stat __percpu *stat;\n};',
                '\tstruct nf_flow_table_stat __percpu *stat;\n'
                '\t/* ABI guard (ace6/P1 flow): relocated from nf_tcp_net/nf_udp_net */\n'
                '\tunsigned int offload_timeout_tcp;\n'
                '\tunsigned int offload_timeout_udp;\n};', 1)
            flow_header.write_text(fh)
        ch = conntrack_h.read_text()
        ch = ch.replace(
            '#if IS_ENABLED(CONFIG_NF_FLOW_TABLE)\n\tunsigned int offload_timeout;\n#endif\n', '')
        conntrack_h.write_text(ch)
        def patch(rel, pairs):
            f = src / rel
            if not f.exists():
                raise SystemExit(f'abi guard flow: missing {rel}')
            t = f.read_text()
            for old, new, count in pairs:
                for _ in range(count):
                    if old not in t:
                        raise SystemExit(f'abi guard flow: pattern not found in {rel}: {old!r}')
                    t = t.replace(old, new, 1)
            f.write_text(t)
        patch('net/netfilter/nf_flow_table_core.c', [
            ('timeout -= tn->offload_timeout;', 'timeout -= net->ft.offload_timeout_tcp;', 1),
            ('timeout -= tn->offload_timeout;', 'timeout -= net->ft.offload_timeout_udp;', 1),
            ('timeout = tn->offload_timeout;', 'timeout = net->ft.offload_timeout_tcp;\n\t\t(void)tn;', 1),
            ('timeout = tn->offload_timeout;', 'timeout = net->ft.offload_timeout_udp;\n\t\t(void)tn;', 1),
        ])
        patch('net/netfilter/nf_conntrack_standalone.c', [
            ('&tn->offload_timeout', '&net->ft.offload_timeout_tcp', 1),
            ('&un->offload_timeout', '&net->ft.offload_timeout_udp', 1),
        ])
        patch('net/netfilter/nf_conntrack_proto_tcp.c', [
            ('tn->offload_timeout = 30 * HZ;', 'net->ft.offload_timeout_tcp = 30 * HZ;', 1),
        ])
        patch('net/netfilter/nf_conntrack_proto_udp.c', [
            ('un->offload_timeout = 30 * HZ;', 'net->ft.offload_timeout_udp = 30 * HZ;', 1),
        ])
        print('abi guard: flow offload_timeout fields moved to hidden netns_ft tail')


    # P1 synproxy: keep stock nf_ct_ext layout and do NOT reuse ACCT.
    # Store nf_conn_synproxy (12 bytes) + 4-byte magic in the two 8-byte
    # ANDROID_KABI_RESERVE slots at the end of struct nf_conn; struct layout
    # and enum nf_ct_ext_id stay unchanged, and ACCT remains independent.
    ext_h = src / 'include/net/netfilter/nf_conntrack_extend.h'
    if ext_h.exists():
        t = ext_h.read_text()
        blk = '#if IS_ENABLED(CONFIG_NETFILTER_SYNPROXY)\n\tNF_CT_EXT_SYNPROXY,\n#endif\n'
        if blk in t:
            t = t.replace(blk, '', 1)
            ext_h.write_text(t)
            print('abi guard: synproxy enum slot removed (KABI reserve storage)')
    ext_c = src / 'net/netfilter/nf_conntrack_extend.c'
    if ext_c.exists():
        t = ext_c.read_text()
        blk = '#if IS_ENABLED(CONFIG_NETFILTER_SYNPROXY)\n\t[NF_CT_EXT_SYNPROXY] = sizeof(struct nf_conn_synproxy),\n#endif\n'
        if blk in t:
            t = t.replace(blk, '', 1)
            ext_c.write_text(t)
            print('abi guard: synproxy ext length entry removed')
    sp = src / 'include/net/netfilter/nf_conntrack_synproxy.h'
    if sp.exists():
        sp.write_text('''/* SPDX-License-Identifier: GPL-2.0 */
#ifndef _NF_CONNTRACK_SYNPROXY_H
#define _NF_CONNTRACK_SYNPROXY_H

#include <net/netfilter/nf_conntrack_seqadj.h>
#include <net/netns/generic.h>

struct nf_conn_synproxy {
\tu32\tisn;
\tu32\tits;
\tu32\ttsoff;
};

/* ABI guard (ace6/P1 synproxy): keep stock struct nf_ct_ext / enum
 * nf_ct_ext_id layout. Store synproxy state + magic in the two existing
 * ANDROID_KABI_RESERVE slots at the end of struct nf_conn (16 bytes);
 * struct nf_conn layout is unchanged and ACCT stays independent. */
#define NF_SYNPROXY_KABI_MAGIC 0x53594e50u

static inline struct nf_conn_synproxy *__nfct_synproxy_slot(const struct nf_conn *ct)
{
\treturn (struct nf_conn_synproxy *)(void *)&ct->android_kabi_reserved1;
}

static inline u32 *__nfct_synproxy_magic(const struct nf_conn *ct)
{
\treturn (u32 *)((char *)&ct->android_kabi_reserved1 + sizeof(struct nf_conn_synproxy));
}

static inline struct nf_conn_synproxy *nfct_synproxy(const struct nf_conn *ct)
{
#if IS_ENABLED(CONFIG_NETFILTER_SYNPROXY)
\tif (*__nfct_synproxy_magic(ct) == NF_SYNPROXY_KABI_MAGIC)
\t\treturn __nfct_synproxy_slot(ct);
\treturn NULL;
#else
\treturn NULL;
#endif
}

static inline struct nf_conn_synproxy *nfct_synproxy_ext_add(struct nf_conn *ct)
{
#if IS_ENABLED(CONFIG_NETFILTER_SYNPROXY)
\tstruct nf_conn_synproxy *s = __nfct_synproxy_slot(ct);
\tif (*__nfct_synproxy_magic(ct) != NF_SYNPROXY_KABI_MAGIC) {
\t\tmemset(s, 0, sizeof(*s));
\t\t*__nfct_synproxy_magic(ct) = NF_SYNPROXY_KABI_MAGIC;
\t}
\treturn s;
#else
\treturn NULL;
#endif
}

static inline bool nf_ct_add_synproxy(struct nf_conn *ct,
\t\t\t\t      const struct nf_conn *tmpl)
{
#if IS_ENABLED(CONFIG_NETFILTER_SYNPROXY)
\tif (tmpl && nfct_synproxy(tmpl)) {
\t\tif (!nfct_seqadj_ext_add(ct))
\t\t\treturn false;

\t\tif (!nfct_synproxy_ext_add(ct))
\t\t\treturn false;
\t}
#endif

\treturn true;
}

#endif /* _NF_CONNTRACK_SYNPROXY_H */
''')
        print('abi guard: synproxy state moved to nf_conn KABI reserves')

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
