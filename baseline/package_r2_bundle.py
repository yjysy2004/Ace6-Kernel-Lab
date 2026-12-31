#!/usr/bin/env python3
"""Package an R2 daily-root build; split-mode puts Kernel Center / ChargeKit ZIPs beside the AK3 on the same release page."""
import argparse
import io
import json
import re
import sys
from pathlib import Path
import zipfile

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE.parent))
import package_release as base
import ak3_bundle


def main(args):
    base.COMMIT = args.commit
    base.BUILD_RUN = str(args.build_run)
    base.VERSION = args.version
    base.require(base.digest(args.template.read_bytes()) == base.TEMPLATE_SHA, 'Beta3 template digest mismatch')
    profile = getattr(args, 'profile', 'daily-root')
    base.KSU_FULL = base.ksu_full(profile)
    image = base.read_kernel_artifact(args.kernel_artifact, profile)
    with zipfile.ZipFile(args.template) as tz:
        anykernel = base.transform_anykernel(tz.read('anykernel.sh')).decode('utf-8')
        for old in ('FinaSU 2.2.1', 'FinaSU 2.2.2'):
            anykernel = anykernel.replace(old, 'FinaSU ' + base._FINASU['tag'][1:])
        build_info = base.build_info(tz, image, profile).decode('utf-8')
    split = getattr(args, 'split_modules', False)
    build_info = re.sub(r'(?m)^MODULE_PACKAGE=.*$', 'MODULE_PACKAGE=' + ('separate:ace6_kernel_center,ace6_charge_kit' if split else 'bundled:ace6_kernel_center,ace6_charge_kit'), build_info)
    modules = {}
    for mz in args.module_zip:
        with zipfile.ZipFile(mz) as mzf:
            for line in mzf.read('module.prop').decode('utf-8', 'replace').splitlines():
                if line.startswith('id='):
                    mid = line.split('=', 1)[1].strip()
                elif line.startswith('version='):
                    modules[mid] = line.split('=', 1)[1].strip()
    module_files = {mz.stem: Path(mz) for mz in args.module_zip}
    kc_name = next((Path(v).name for v in module_files.values() if 'Kernel-Center' in Path(v).name), 'Ace6-Kernel-Center.zip')
    ck_name = next((Path(v).name for v in module_files.values() if 'ChargeKit' in Path(v).name), 'Ace6-ChargeKit.zip')
    common_tail = f'''- 仅替换当前活动槽 boot 内核；不改 vendor_boot / vendor_dlkm / dtbo / vbmeta。
- FinaSU {base._FINASU['tag'][1:]}（{base._FINASU['version_code']} / UAPI {base._FINASU['uapi']}）+ SUSFS 2.4.0 Inline；`Kernel build`：{base.KSU_FULL}。
- 新增内核功能：NFS/ISO9660/UDF/Btrfs/XFS/NBD、CAKE、MACVLAN、VXLAN、nftables 核心 + inet/ipv4/ipv6 + P0（XFRM/DUP/FIB/NETDEV/ARP）+ P1（bridge 族/flow offload/SYNPROXY，已过 9116 ABI guard）、IPVLAN（L2/L3；L3S 关闭，用 veth+bridge 替代）、VETH/BRIDGE、vhost-net、virtio-net、USB/IP、CH341/CP210X/PL2303、USB 串口/ACM/FTDI 内建、Landlock；KSM/ZSWAP/MPTCP/fanotify/CGROUP_PIDS 因原厂 ABI 未编入。
- 离线门禁通过不代表真机通过；请先备份并自行验收充电、Wi-Fi、基带、存储。
'''
    if split:
        notes = f'''一加 Ace 6（PLQ110 / ossi / SM8750）· Stock 6.6.118（原 R2 daily-root）{args.version}

**测试包，刷前先备份 boot，刷后重启验收。**

- 内核提交：`{args.commit}`；构建运行：`#{args.build_run}`。
- **本包只含内核**（AK3）；模块不在 AK3 内嵌（FinaSU 的 AnyKernel3 校验拒绝任何含 `module.prop` 的 ZIP，内嵌会被判成模块 ZIP）。
- 同页模块：`{kc_name}`（Kernel Center {modules.get('ace6_kernel_center','?')}：veth-bridge 脚本 + 自带 nft 1.0.9）与 `{ck_name}`（ChargeKit {modules.get('ace6_charge_kit','?')}）。刷完内核重启后，在 FinaSU 管理器 → 模块 分别安装这两个 ZIP，再重启一次。
''' + common_tail
    else:
        notes = f'''一加 Ace 6（PLQ110 / ossi / SM8750）· Stock 6.6.118（原 R2 daily-root）{args.version}

**测试包，刷前先备份 boot，刷后重启验收。**

- 内核提交：`{args.commit}`；构建运行：`#{args.build_run}`。
- 随内核一起刷入模块：`ace6_kernel_center`（Kernel Center {modules.get('ace6_kernel_center','?')}）与 `ace6_charge_kit`（ChargeKit {modules.get('ace6_charge_kit','?')}）；刷入时写入 `/data/adb/modules_update`（开机状态）或 `/data/adb/modules`（恢复环境）。
''' + common_tail
    if args.notes_file:
        notes = Path(args.notes_file).read_text(encoding='utf-8')
    zip_name = f'Ace6-Stock-6.6.118-FinaSU-{args.version}-AnyKernel3.zip'
    if split:
        result = ak3_bundle.build(args.template, image, zip_name, anykernel, notes, build_info, [], args.out)
        out = Path(args.out)
        copied = []
        for mz in args.module_zip:
            target = out / Path(mz).name
            target.write_bytes(Path(mz).read_bytes())
            copied.append(target)
        sums = []
        for f in [out / zip_name] + copied:
            sums.append(f'{base.digest(f.read_bytes())}  {f.name}')
        (out / 'SHA256SUMS').write_text('\n'.join(sums) + '\n', encoding='utf-8')
        result['modules'] = sorted(modules)
        result['module_zips'] = [p.name for p in copied]
        (out / 'RELEASE-NOTES.md').write_text(notes, encoding='utf-8')
        print(json.dumps(result, ensure_ascii=False, indent=2))
        return
    result = ak3_bundle.build(args.template, image, zip_name, anykernel, notes, build_info, args.module_zip, args.out)
    (Path(args.out) / 'RELEASE-NOTES.md').write_text(notes, encoding='utf-8')
    print(json.dumps(result, ensure_ascii=False, indent=2))


if __name__ == '__main__':
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--kernel-artifact', required=True, type=Path)
    ap.add_argument('--template', required=True, type=Path)
    ap.add_argument('--out', required=True, type=Path)
    ap.add_argument('--version', required=True)
    ap.add_argument('--commit', required=True)
    ap.add_argument('--build-run', required=True)
    ap.add_argument('--module-zip', action='append', default=[], required=True, type=Path)
    ap.add_argument('--notes-file', type=Path)
    ap.add_argument('--split-modules', action='store_true', help='put module ZIPs beside the AK3 instead of embedding')
    ap.add_argument('--profile', default='daily-root', help='kernel profile for identity/feature checks')
    main(ap.parse_args())
