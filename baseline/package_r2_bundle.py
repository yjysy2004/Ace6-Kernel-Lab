#!/usr/bin/env python3
"""Package an R2 daily-root build + bundled Kernel Center / ChargeKit modules into one AK3 ZIP."""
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
    image = base.read_kernel_artifact(args.kernel_artifact)
    with zipfile.ZipFile(args.template) as tz:
        anykernel = base.transform_anykernel(tz.read('anykernel.sh')).decode('utf-8').replace('FinaSU 2.2.1', 'FinaSU 2.2.2')
        build_info = base.build_info(tz, image).decode('utf-8')
    build_info = re.sub(r'(?m)^MODULE_PACKAGE=.*$', 'MODULE_PACKAGE=bundled:ace6_kernel_center,ace6_charge_kit', build_info)
    modules = {}
    for mz in args.module_zip:
        with zipfile.ZipFile(mz) as mzf:
            for line in mzf.read('module.prop').decode('utf-8', 'replace').splitlines():
                if line.startswith('id='):
                    mid = line.split('=', 1)[1].strip()
                elif line.startswith('version='):
                    modules[mid] = line.split('=', 1)[1].strip()
    if args.notes_file:
        notes = Path(args.notes_file).read_text(encoding='utf-8')
    else:
        notes = f'''一加 Ace 6（PLQ110 / ossi / SM8750）· R2 daily-root {args.version}

**测试包，刷前先备份 boot，刷后重启验收。**

- 内核提交：`{args.commit}`；构建运行：`#{args.build_run}`。
- 随内核一起刷入模块：`ace6_kernel_center`（Kernel Center {modules.get('ace6_kernel_center','?')}：含 veth+bridge 容器网络脚本 `scripts/veth-bridge.sh`、自带 nft 1.0.9 用户态 `bin/nft`）与 `ace6_charge_kit`（ChargeKit {modules.get('ace6_charge_kit','?')}）。
  刷入时自动写入 `/data/adb/modules_update`（开机状态下）或 `/data/adb/modules`（恢复环境），重启后由 FinaSU/KernelSU 加载。
- 仅替换当前活动槽 boot 内核；不改 vendor_boot / vendor_dlkm / dtbo / vbmeta。
- FinaSU 的 AnyKernel3 校验不接受包内出现 `module.prop` 路径；随包模块在 ZIP 内以 `module.prop.bundled` 保存，刷入钩子会还原为 `module.prop` 并安装。
- FinaSU {base._FINASU['tag'][1:]}（{base._FINASU['version_code']} / UAPI {base._FINASU['uapi']}）+ SUSFS 2.4.0 Inline；`Kernel build`：{base.KSU_FULL}。
- 新增内核功能：NFS/ISO9660/UDF/Btrfs/XFS/NBD、CAKE、MACVLAN、VXLAN、nftables 核心 + inet/ipv4/ipv6（ABI 布局保护）+ ct/nat/masq/redir/log/limit/reject/compat/hash/socket/tproxy/xfrm/osf/quota/queue/numgen/connlimit/tunnel 表达式（未开 flow offload/netdev/ARP/bridge/FIB/SYNPROXY）、IPVLAN（L2/L3；L3S 关闭，用 veth+bridge 替代）、VETH/BRIDGE、vhost-net、virtio-net、USB/IP、CH341/CP210X/PL2303、USB 串口/ACM/FTDI 内建、Landlock；KSM/ZSWAP/MPTCP/fanotify/CGROUP_PIDS 因原厂 ABI 未编入。
- 离线门禁通过不代表真机通过；请先备份并自行验收充电、Wi-Fi、基带、存储。
'''
    zip_name = f'Ace6-R2-daily-root-{args.version}-AnyKernel3.zip'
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
    main(ap.parse_args())
