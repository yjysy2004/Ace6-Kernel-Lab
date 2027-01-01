#!/usr/bin/env python3
"""Package the uwu 6.6.142 kernel Image into a boot-only AnyKernel3 zip."""
import argparse
import hashlib
import json
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import ak3_bundle

TEMPLATE_SHA = 'a0167f9b85f9683071565f425f02dae946fcdcf23cfbfd1ae0e587acd36d4667'
_LOCK = json.loads((Path(__file__).resolve().parent.parent / 'baseline' / 'upstream.lock.json').read_text())['finasu']
_FS = lambda key: _LOCK[key]


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def anykernel(version, image_sha):
    return f'''#!/bin/bash
# Ace 6 (PLQ110 / ktm / OP6113L1 / SM8750) — uwuAOSP 6.6.142 FinaSU compat build
# Kernel: uwu 6.6.142 + FinaSU {_LOCK['tag'][1:]} + SUSFS 2.4.0 Inline + R2 features + BBRv3 default
# HMBIRD: in-tree KTM 6.6.142 port of the OPLUS 6.6.89 HMBIRD core (CONFIG_HMBIRD_SCHED=y; not engaged by default).
# Boot-only: replaces the current slot boot kernel, preserves ramdisk and all other partitions.

properties() {{ '
kernel.string=一加 Ace 6 uwuAOSP 6.6.142 FinaSU 兼容测试包 ({version})
do.devicecheck=0
do.modules=0
do.systemless=0
do.cleanup=1
do.cleanuponabort=0
device.name1=
device.name2=
device.name3=
device.name4=
device.name5=
supported.versions=
supported.patchlevels=
supported.vendorpatchlevels=
'; }}

### AnyKernel install
BLOCK=boot
IS_SLOT_DEVICE=1
RAMDISK_COMPRESSION=auto
PATCH_VBMETA_FLAG=0
NO_MAGISK_CHECK=1
NO_VBMETA_PARTITION_PATCH=1

. tools/ak3-core.sh

ui_print " "
ui_print "*******************************"
ui_print " 一加 Ace 6 uwuAOSP 6.6.142"
ui_print " FinaSU 兼容测试包 {version}"
ui_print "*******************************"
ui_print " "
ui_print "!! 仅限 PLQ110 / OP6113L1 / SM8750 / uwuAOSP 6.6.142 !!"
ui_print "!! 测试包：刷前请备份当前 boot，并确认可回滚 !!"
ui_print " "
ui_print "[i] Kernel : uwu 6.6.142-android15-8-4k-uwu"
ui_print "[i] Root   : FinaSU {_LOCK['tag'][1:]} (UAPI {_LOCK['uapi']}, built-in)"
ui_print "[i] SUSFS  : 2.4.0, all features, Inline"
ui_print "[i] Features: Droidspaces/NTSYNC/NTFS3/SquashFS/USER_NS/netfilter/SMB-CIFS"
ui_print "[i] Network : BBRv3 + FQ default (BBRv1 kept)"
ui_print "[i] HMBIRD : in-tree HMBIRD scheduler (CONFIG_HMBIRD_SCHED=y; off by default)"
ui_print "[i] Target : current active boot slot only"
ui_print "[i] Other  : init_boot / vendor_boot / vendor_dlkm / dtbo / vbmeta unchanged"
ui_print " "
ui_print "[!] 这是只换 boot 内核的测试包；HMBIRD 已编入但默认不接管；"
ui_print "[!] 若当前系统要求 owner-AVB 签名，可能出现启动校验失败，需自行回滚。"
ui_print " "

sync
sleep 0.5
chmod -R 755 $AKHOME/tools
split_boot
flash_boot

ui_print " "
ui_print "[OK] 刷入完成。重启后内核应为 6.6.142-android15-8-4k-uwu"
ui_print "[OK] FinaSU 管理器应显示 Built-In / {_LOCK['version_code']} / UAPI {_LOCK['uapi']}"
ui_print "[OK] HMBIRD 已编入；默认不接管；启用与节点检查见 README-刷机须知"
ui_print "[OK] 请先备份 boot，并准备回滚；刷后自检 Wi-Fi/基带/充电/存储"
ui_print " "
'''


def readme(version, image_sha):
    return f'''一加 Ace 6（PLQ110 / ktm / OP6113L1）· uwuAOSP 6.6.142 FinaSU 兼容测试包 {version}

**测试包，非正式版。** 只替换当前活动槽 boot 内核，保留原 ramdisk；不写 vendor_boot / vendor_dlkm / system_dlkm / dtbo / vbmeta。

- 内核：uwuAOSP 6.6.142（`6.6.142-android15-8-4k-uwu`）
- Root：FinaSU {_LOCK['tag'][1:]}（{_LOCK['version_code']} / UAPI {_LOCK['uapi']}）+ SUSFS 2.4.0 Inline
- 功能：Droidspaces、NTSYNC、NTFS3、SquashFS、USER_NS、TMPFS、netfilter recent/LOG、CIFS/SMB、BBRv3+FQ
- 新增编入：NFS、ISO9660、UDF、Btrfs、XFS、NBD、CAKE、MACVLAN、VXLAN、nftables 核心 + inet/ipv4/ipv6（ABI 布局保护：`struct net` 的 nft 字段后置并隐藏于 genksyms）+ ct/nat/masq/redir/log/limit/reject/compat/hash/socket/tproxy/xfrm/osf/quota/queue/numgen/connlimit/tunnel 表达式（未开 flow offload/netdev/ARP/bridge/FIB/SYNPROXY）、IPVLAN（仅 L2/L3；L3S 关闭以避开 `NET_L3_MASTER_DEV`，用 veth+bridge 替代）、VETH/BRIDGE（L3S 替代）、vhost-net、virtio-net、USB/IP（core/vhci/host）、CH341/CP210X/PL2303 USB 串口、USB 串口/ACM/FTDI 内建、Landlock、块 I/O 延迟控制
- 未编入（ABI 原因）：KSM、ZSWAP、MPTCP、fanotify、CGROUP_PIDS（会改原厂公共结构/数组计数导致 vendor CRC 不匹配）
- {('**本包只含内核**（AK3）；模块同页分开发布，不内嵌（FinaSU 的 AnyKernel3 校验拒绝任何含 module.prop 的 ZIP）。同页模块：`Ace6-Kernel-Center-' + str(RUNTIME.get('kc','?')) + '.zip`（Kernel Center ' + str(RUNTIME.get('kc','?')) + '：veth-bridge 脚本 + 自带 nft 1.0.9）与 `Ace6-ChargeKit-' + str(RUNTIME.get('ck','?')) + '.zip`（ChargeKit ' + str(RUNTIME.get('ck','?')) + '）；刷完内核重启后在 FinaSU 管理器 → 模块 分别安装，再重启一次。') if RUNTIME.get('split') else ('**随内核附带模块**：`ace6_kernel_center`（Kernel Center ' + str(RUNTIME.get('kc','?')) + '：含 veth+bridge 容器网络脚本 `scripts/veth-bridge.sh`、自带 nft 1.0.9 用户态 `bin/nft`）与 `ace6_charge_kit`（ChargeKit ' + str(RUNTIME.get('ck','?')) + '）；刷入时自动安装到 `/data/adb/modules_update`（开机状态）或 `/data/adb/modules`（恢复环境），重启后由 FinaSU/KernelSU 加载')}
- **HMBIRD：真调度类已编入**（`CONFIG_HMBIRD_SCHED=y`，作者 KTM 6.6.142 移植版；默认不接管）。启用前确认 `/proc/hmbird_sched/scx_enable` 存在（依赖 DT `/soc/oplus,hmbird/version_type/type=HMBIRD_OGKI`），写 `1` 启用、写 `0` 停用；该核心是 OPLUS 6.6.89 HMBIRD core 的移植，核心本身不含完整游戏策略栈，实机效果未验收
- ABI：vendor 模块 4871 个导入符号 CRC 匹配、0 不匹配、707 模块间、0 缺失
- 构建：run `{RUNTIME['run']}`；Image SHA-256：`{image_sha}`

**安装前**
1. 备份当前 `boot`（AK3 备份/recovery 均可），确认能回滚；
2. 本包不是 owner-AVB 签名包；若系统强制校验，可能无法启动；
3. HMBIRD 默认不接管，且为实验移植；节点不存在或启用失败时不要反复强写，先查 DT 与 dmesg；
4. 刷后先检查 Wi-Fi、基带、充电、存储和 FinaSU 管理器。

**FinaSU**：刷完内核后，用官方 `FinaSU_v{_LOCK['tag'][1:]}_{_LOCK['version_code']}-release.apk` 覆盖安装；不要同时加载旧 BakaSU/ReSukiSU 外置模块。
'''


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--image', required=True, type=Path)
    ap.add_argument('--template', required=True, type=Path)
    ap.add_argument('--out', required=True, type=Path)
    ap.add_argument('--version', default='v0.1')
    ap.add_argument('--run', default='')
    ap.add_argument('--module-zip', action='append', default=[], type=Path)
    ap.add_argument('--split-modules', action='store_true', help='put module ZIPs beside the AK3 instead of embedding')
    args = ap.parse_args()
    image = args.image.read_bytes()
    image_sha = hashlib.sha256(image).hexdigest()
    RUNTIME.update(run=args.run, split=bool(args.split_modules))
    for mz in args.module_zip:
        with zipfile.ZipFile(mz) as mzf:
            mid = ver = None
            for line in mzf.read('module.prop').decode('utf-8', 'replace').splitlines():
                if line.startswith('id='): mid = line.split('=', 1)[1].strip()
                elif line.startswith('version='): ver = line.split('=', 1)[1].strip()
            if mid == 'ace6_kernel_center': RUNTIME['kc'] = ver
            elif mid == 'ace6_charge_kit': RUNTIME['ck'] = ver
    tsha = sha(args.template)
    if tsha != TEMPLATE_SHA:
        raise SystemExit(f'template digest mismatch: {tsha}')
    out = args.out
    out.mkdir(parents=True, exist_ok=True)
    zip_name = f'Ace6-uwuAOSP-6.6.142-FinaSU-{args.version}-AnyKernel3.zip'
    zip_path = out / zip_name
    readme_text = readme(args.version, image_sha)
    build_info_text = f'''UTS_RELEASE=6.6.142-android15-8-4k-uwu
KERNEL_IMAGE_SHA256={image_sha}
KERNEL_REPO=https://github.com/s81830531-design/resukisu_gki_kernel_oneplus_ktm_uwu.git
KERNEL_COMMIT=cb5ec4f03cafc358aabe1ccbd64dba8e1708bfb3
FINASU_TAG={_LOCK['tag']}
FINASU_REF={_LOCK['ref']}
KSU_VERSION={_LOCK['version_code']}
KSU_UAPI={_LOCK['uapi']}
FINASU_SIGNER={_LOCK['signer_sha256']}
FINASU_CERT_SIZE={_LOCK['signer_size']}
SUSFS_VERSION=v2.4.0
BBR3=1
BBR3_DEFAULT=1
FQ_DEFAULT=1
CIFS=1
HMBIRD=in-tree-ktm-port
HMBIRD_V2_SCHEDULER=1
HMBIRD_CONFIG=CONFIG_HMBIRD_SCHED=y
HMBIRD_DEFAULT_ENABLED=0
HMBIRD_ENABLE_NODE=/proc/hmbird_sched/scx_enable
R2_FEATURES=Droidspaces,NTSYNC,NTFS3,SQUASHFS,USER_NS,TMPFS,NETFILTER_RECENT,NETFILTER_LOG
BUILD_RUN={args.run}
AK3_TEMPLATE_SHA256={TEMPLATE_SHA}
BUNDLED_MODULES={'' if RUNTIME.get('split') else 'ace6_kernel_center,ace6_charge_kit'}
MODULES_SEPARATE={'ace6_kernel_center,ace6_charge_kit' if RUNTIME.get('split') else ''}
'''
    if args.module_zip and not args.split_modules:
        result = ak3_bundle.build(args.template, image, zip_name, anykernel(args.version, image_sha),
                                  readme_text, build_info_text, args.module_zip, out)
        (out / 'README-刷机须知.txt').write_text(readme_text)
        print(json.dumps(result, ensure_ascii=False, indent=2))
        return
    readme_bytes = readme_text.encode()
    replacements = {
        'Image': image,
        'image.sha256': (image_sha + '  Image\n').encode(),
        'anykernel.sh': anykernel(args.version, image_sha).encode(),
        'build-info.txt': build_info_text.encode(),
        'README-刷机须知.txt': readme_bytes,
    }
    with zipfile.ZipFile(args.template) as zin, zipfile.ZipFile(zip_path, 'w', zipfile.ZIP_DEFLATED) as zout:
        for info in zin.infolist():
            data = replacements.pop(info.filename, None)
            if data is None:
                data = zin.read(info.filename)
            elif info.filename == 'Image':
                info.file_size = len(data)
            zout.writestr(info, data)
        if replacements:
            raise SystemExit(f'missing template entries: {list(replacements)}')
    with zipfile.ZipFile(zip_path) as z:
        assert z.testzip() is None
        assert z.read('Image') == image
        assert z.read('image.sha256').split()[0].decode() == image_sha
        names = z.namelist()
        for required in ('anykernel.sh', 'META-INF/com/google/android/update-binary', 'tools/ak3-core.sh'):
            assert required in names, required
    digest = sha(zip_path)
    (out / (zip_name + '.sha256')).write_text(f'{digest}  {zip_name}\n')
    (out / 'README-刷机须知.txt').write_bytes(readme_bytes)
    if args.split_modules and args.module_zip:
        copied = []
        for mz in args.module_zip:
            target = out / Path(mz).name
            target.write_bytes(Path(mz).read_bytes())
            copied.append(target)
        sums = [f'{digest}  {zip_name}'] + [f'{sha(p)}  {p.name}' for p in copied]
        (out / 'SHA256SUMS').write_text('\n'.join(sums) + '\n', encoding='utf-8')
        print(json.dumps({'zip': str(zip_path), 'sha256': digest, 'image_sha256': image_sha, 'size': zip_path.stat().st_size,
                          'module_zips': [p.name for p in copied]}, ensure_ascii=False, indent=2))
        return
    print(json.dumps({'zip': str(zip_path), 'sha256': digest, 'image_sha256': image_sha, 'size': zip_path.stat().st_size}, ensure_ascii=False, indent=2))


RUNTIME = {'run': '', 'kc': '?', 'ck': '?'}
if __name__ == '__main__':
    main()
