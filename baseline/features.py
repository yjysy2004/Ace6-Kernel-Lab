#!/usr/bin/env python3
"""Deterministic R2 profiles. Verify the embedded configuration, not only the desired one."""
import argparse
import gzip
import json
from pathlib import Path
import re
import sys

HERE = Path(__file__).resolve().parent
IDENTITY = json.loads((HERE/'plq110-identity.json').read_text())
DAILY = ('droidspaces', 'ntsync', 'storage', 'legacy', 'memory-diagnostics')
ROOT = ('finasu',)
PROFILES = {'control': (), 'containers': ('droidspaces',), 'games': ('ntsync',),
            'storage': ('storage',), 'daily': DAILY, 'daily-nas': DAILY + ('nas',),
            'daily-root': DAILY + ROOT, 'full-root': DAILY + ('nas',) + ROOT,
            'p1-nft-bridge': DAILY + ROOT + ('p1-nft-bridge',)}
REQUIRED = ('HMBIRD_SCHED ARM64_4K_PAGES IKCONFIG MODULE_SIG MODULE_SIG_PROTECT MODVERSIONS '
            'CFI_CLANG TRIM_UNUSED_KSYMS SECURITY_SELINUX GKI_DYNAMIC_TASK_STRUCT_SIZE '
            'USB_CONFIGFS_F_FS USB_F_FS USB_DWC3 BLK_DEV_DM DM_USER DM_SNAPSHOT DM_VERITY '
            'SCSI_UFSHCD F2FS_FS EXT4_FS EROFS_FS DEBUG_INFO_BTF').split()
CONTAINER = ('NAMESPACES NET_NS PID_NS UTS_NS IPC_NS SYSVIPC POSIX_MQUEUE DEVTMPFS CGROUPS '
             'TMPFS OVERLAY_FS VETH BRIDGE NF_NAT BINFMT_MISC BLK_DEV_LOOP').split()
FINASU = ('KSU KSU_SUSFS KSU_HOOK_SUSFS_INLINE KPROBES KALLSYMS_ALL EXT4_FS HEADERS_INSTALL '
          'THREAD_INFO_IN_TASK COMPAT').split()
P0_COMMON = ('NFS_V4 NFS_V4_1 NFS_V4_2 BTRFS_FS_POSIX_ACL XFS_POSIX_ACL NFT_XFRM '
             'NFT_DUP_IPV4 NFT_DUP_IPV6 NFT_FIB_IPV4 NFT_FIB_IPV6 NF_TABLES_NETDEV '
             'NF_TABLES_ARP NET_CLS_FLOWER NET_ACT_CTINFO NET_ACT_TUNNEL_KEY '
             'NET_ACT_VLAN NET_SCH_PIE NET_SCH_ETS').split()
P0_DEPS = ('SUNRPC_BACKCHANNEL NF_DUP_IPV4 NF_DUP_IPV6 NFT_FIB').split()


def parse(text):
    result = {}
    for line in text.splitlines():
        m = re.fullmatch(r'CONFIG_(\w+)=(.*)', line)
        off = re.fullmatch(r'# CONFIG_(\w+) is not set', line)
        if not (m or off):
            if line.startswith('CONFIG_'):
                raise ValueError('Bad option: '+line)
            continue
        name = (m or off)[1]
        if name in result:
            raise ValueError('Duplicate option: '+name)
        result[name] = m[2] if m else 'n'
    return result


def requested(profile):
    options = {}
    for item in PROFILES[profile]:
        part = parse((HERE/(item+'.config')).read_text())
        if not part or options.keys() & part.keys() or not set(part.values()) <= {'y','n'}:
            raise ValueError('Invalid or conflicting config fragment: '+item)
        options.update(part)
    return options


def apply(profile, path):
    # The caller creates a fresh .config from stock.config, never edit stock itself.
    if path.name != '.config' or path.is_symlink() or path.read_bytes() != (HERE/'stock.config').read_bytes():
        raise ValueError('Expected a new byte-identical stock .config')
    options = requested(profile)
    lines = []
    for line in path.read_text().splitlines():
        var = re.match(r'^(?:# )?CONFIG_(\w+)(?:=| is not set$)', line)
        if not var or var[1] not in options:
            lines.append(line)
    for k, v in options.items():
        lines.append(f'CONFIG_{k}=y' if v == 'y' else f'# CONFIG_{k} is not set')
    path.write_text('\n'.join(lines)+'\n')


def report(profile, text):
    actual = parse(text)
    features = PROFILES[profile]
    expected = dict.fromkeys(REQUIRED, 'y')
    if 'droidspaces' in features:
        expected.update(dict.fromkeys(CONTAINER, 'y'))
    if 'ntsync' in features:
        expected['COMPAT'] = 'y'
    if 'finasu' in features:
        expected.update(dict.fromkeys(FINASU, 'y'))
    req = requested(profile)
    expected.update(req)
    expected.update(dict.fromkeys(P0_COMMON, 'y'))
    expected.update(dict.fromkeys(P0_DEPS, 'y'))
    if req.get('NTFS3_FS') == 'y':
        expected['NTFS3_FS_POSIX_ACL'] = 'y'
    # P1 experiment branch: assert experimental option in final config
    expected.update(NF_TABLES_BRIDGE='y', NFT_BRIDGE_META='y', BRIDGE_NETFILTER='n')
    if 'p1-nft-bridge' in features:
        expected.update(NF_TABLES_BRIDGE='y', NFT_BRIDGE_META='y', BRIDGE_NETFILTER='n')
    for option in ('SYSVIPC','PID_NS','IPC_NS','POSIX_MQUEUE','NTSYNC','NTFS3_FS','SQUASHFS','USER_NS'):
        expected.setdefault(option, 'n')
    if 'finasu' not in features:
        expected.update(KSU='n', KSU_SUSFS='n', KSU_HOOK_SUSFS_INLINE='n')
    expected['CIFS'] = 'y'
    expected.update(SYSTEM_TRUSTED_KEYS='"plq110-stock.pem"', SYSTEM_TRUSTED_KEYRING='y', RFKILL='m',
                    CFI_PERMISSIVE='n', DEVTMPFS_MOUNT='n', KSU_HOOK_TRACEPOINT='n',
                    GKI_TASK_STRUCT_VENDOR_SIZE_MAX='1024', LOCALVERSION_AUTO='n',
                    LOCALVERSION=f'"{IDENTITY["localversion"]}"')
    diff = {k: [v, actual.get(k, 'n')] for k,v in expected.items() if actual.get(k,'n') != v}
    return dict(profile=profile, features=features, checked=len(expected), differences=diff,
                feature_match=not diff, flash_approved=False)


def embedded(raw):
    if raw[56:60] != b'ARMd':
        raise ValueError('Not an ARM64 Image')
    start = raw.index(b'IKCFG_ST\x1f\x8b') + 8
    return gzip.decompress(raw[start:raw.index(b'IKCFG_ED', start)]).decode()


if __name__ == '__main__':
    p = argparse.ArgumentParser()
    p.add_argument('action', choices=['list','apply','config','image'])
    p.add_argument('profile', choices=PROFILES)
    p.add_argument('file', nargs='?', type=Path)
    a = p.parse_args()
    if a.action == 'list':
        print(' '.join(PROFILES[a.profile]))
    elif a.action == 'apply':
        apply(a.profile, a.file)
    else:
        text = embedded(a.file.read_bytes()) if a.action == 'image' else a.file.read_text()
        result = report(a.profile, text)
        print(json.dumps(result, indent=2))
        sys.exit(0 if result['feature_match'] else 1)
