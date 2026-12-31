#!/usr/bin/env python3
"""One-shot V1.0.0 release packaging: verified run 12 Image + module artifact."""
import argparse
import hashlib
import json
import re
import shutil
import zipfile
from pathlib import Path

from features import embedded, report
from gki_policy import audit

COMMIT = 'b5d9784719d7232c119144c32bdaf44b1be9ac40'
BUILD_RUN = 12
VERSION = 'v1.0.0'
BRAND = 'ace6-r2-daily-root-4k'
STOCK_RELEASE = '6.6.118-android15-8-ge10635625ae9-abogki577807702-4k'
_HERE = Path(__file__).resolve().parent
_FINASU = json.loads((_HERE / 'upstream.lock.json').read_text())['finasu']
_IDENTITY = json.loads((_HERE / 'plq110-identity.json').read_text())
def ksu_full(profile='daily-root'):
    return (f"v{_FINASU['tag'][1:]}-{_FINASU['ref'][:8]}@"
            f"{_IDENTITY['manager_name']}-{_IDENTITY['brand_prefix']}-{profile}-4k")
KSU_FULL = ksu_full()
IMAGE_NAME = f'Ace6-R2-daily-root-{VERSION}-AnyKernel3.zip'
MODULE_VERSION = 'v1.1.0'
MODULE_NAME = f'Ace6-Kernel-Center-{MODULE_VERSION}.zip'
TEMPLATE_SHA = 'a0167f9b85f9683071565f425f02dae946fcdcf23cfbfd1ae0e587acd36d4667'
MODULE_ID = 'ace6_kernel_center'

NOTES = f'''一加 Ace 6（PLQ110 / ossi / SM8750）· R2 daily-root {VERSION}

**正式发布包。刷前仍请先备份可恢复的 boot，并按验收单确认设备状态。**

- 真实内核版本：`{STOCK_RELEASE}`；构建时间对齐原厂 2026-10-23。
- 管理器 `Kernel build`：`{KSU_FULL}`；私有品牌 `{BRAND}` 保留在 `build-info.txt` 和包名。
- 内建 FinaSU {_FINASU['tag'][1:]}（{_FINASU['version_code']} / UAPI {_FINASU['uapi']}）、SUSFS 2.4.0 Inline、Droidspaces 基础容器、NTSYNC、NTFS3、SquashFS、原厂 GKI 模块证书/访问表/保护表，以及旧功能的 USER_NS/tmpfs/netfilter 配置。
- 第 12 轮离线检查：9116 项原厂导出、3272 项驱动依赖、任务布局、配置和 GKI 策略通过；BTF 重复警告已消除。离线通过不能替代驱动加载和联网实测。
- 内核 ZIP 只替换当前活动槽 `boot` 内核；模块 ZIP 是另一个文件，刷完重启后在 FinaSU 管理器安装，不塞进 AnyKernel3。
- SUSFS 的 `SPOOF_UNAME` 请设为 `default`，否则 `uname` 会显示旧伪装串。

内核提交：`{COMMIT}`

构建运行：`#{BUILD_RUN}`

管理器标识：`{KSU_FULL}`
'''


def require(ok, message):
    if not ok:
        raise ValueError(message)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def read_kernel_artifact(path, profile='daily-root'):
    with zipfile.ZipFile(path) as z:
        require(z.testzip() is None, 'kernel artifact ZIP corrupt')
        image = z.read('Image')
        require(digest(image) == z.read('image.sha256').split()[0].decode(), 'Image digest mismatch')
        require(COMMIT.encode() in z.read('DO-NOT-FLASH.txt'), 'kernel artifact commit mismatch')
        abi = json.loads(z.read('image-abi.json'))
        require(abi['stock']['equal'] == 9116 and abi['all_scanned']['equal'] == 3272
                and abi['stock']['missing'] == [] and abi['stock']['changed'] == {}, 'kernel ABI mismatch')
        require(json.loads(z.read('task-layout.json'))['layout_match'], 'task layout mismatch')
        require(json.loads(z.read('gki-policy.json'))['policy_match'], 'GKI policy mismatch')
        features = report(profile, embedded(image))
        require(features['feature_match'] and features['checked'] >= 90, 'embedded configuration mismatch')
        require(STOCK_RELEASE.encode() in image and ksu_full(profile).encode() in image, 'release identity missing')
        require(audit(image)['policy_match'], 'Image GKI policy mismatch')
        return image


def read_module_artifact(path, out):
    with zipfile.ZipFile(path) as z:
        require(z.testzip() is None, 'module artifact ZIP corrupt')
        names = [n for n in z.namelist() if not n.endswith('/')]
        require(MODULE_NAME in names and 'module.sha256' in names, 'module artifact contents missing')
        module = z.read(MODULE_NAME)
        expected = next(line.split()[0] for line in z.read('module.sha256').decode().splitlines()
                        if line.strip().endswith(MODULE_NAME))
        require(digest(module) == expected, 'module digest mismatch')
        with zipfile.ZipFile(__import__('io').BytesIO(module)) as m:
            require(m.testzip() is None and len(m.namelist()) >= 9, 'module ZIP structure mismatch')
            prop = dict(line.split('=', 1) for line in m.read('module.prop').decode('utf-8').splitlines()
                        if line and not line.startswith('#') and '=' in line)
            require(prop.get('id') == MODULE_ID and prop.get('version') == MODULE_VERSION, 'module.prop mismatch')
            require(not any(n.endswith(('.ko', '.so', '.img')) or n.startswith('system/') for n in m.namelist()),
                    'module contains kernel or system payload')
        (out / MODULE_NAME).write_bytes(module)
        return module


def transform_anykernel(data):
    text = data.decode('utf-8').replace('beta3', VERSION).replace(
        '6.6.118-android15-8-ace6-r2-daily-root-4k', STOCK_RELEASE)
    require('beta3' not in text and 'split_boot' in text and 'flash_boot' in text
            and not re.search(r'(?m)^\s*write_boot\b', text), 'unexpected installer content')
    return text.encode('utf-8')


def build_info(template, image, profile='daily-root'):
    fields = dict(line.split('=', 1) for line in template.read('build-info.txt').decode().splitlines())
    fields.update(UTS_RELEASE=STOCK_RELEASE, KERNEL_COMMIT=COMMIT, KERNEL_IMAGE_SHA256=digest(image),
                  BUILD_RUN=str(BUILD_RUN), PROFILE=profile, PACKAGE_VERSION=VERSION,
                  KERNEL_BRAND=BRAND, KSU_VERSION_FULL=ksu_full(profile),
                  MODULE_PACKAGE=MODULE_NAME, MANAGER_SUFFIX='云卷云舒意')
    fields.pop('PACKAGE_BETA', None)
    return ''.join(f'{k}={v}\n' for k, v in fields.items()).encode('utf-8')


def repack(template_path, image, output):
    with zipfile.ZipFile(template_path) as template:
        replacements = {
            'Image': image,
            'image.sha256': f'{digest(image)}  Image\n'.encode(),
            'anykernel.sh': transform_anykernel(template.read('anykernel.sh')),
            'README-刷机须知.txt': NOTES.encode('utf-8'),
            'build-info.txt': build_info(template, image),
        }
        with zipfile.ZipFile(output, 'w', compression=zipfile.ZIP_DEFLATED, compresslevel=9) as out:
            for original in template.infolist():
                info = zipfile.ZipInfo(original.filename, original.date_time)
                info.external_attr = original.external_attr
                data = replacements.get(original.filename, template.read(original.filename))
                out.writestr(info, data, compress_type=zipfile.ZIP_DEFLATED, compresslevel=9)
        with zipfile.ZipFile(output) as check:
            require(check.namelist() == template.namelist() and check.testzip() is None, 'released ZIP structure mismatch')
            require(digest(check.read('Image')) == digest(image), 'released Image mismatch')
            require(b'beta3' not in check.read('anykernel.sh'), 'old beta marker remains')
            tools = [n for n in check.namelist() if n.startswith('tools/') and not n.endswith('.sh')]
            require(len(tools) == 7, 'unexpected installer tools')
            for name in tools:
                data = check.read(name)
                require(data == template.read(name) and data[:6] == b'\x7fELF\x02\x01'
                        and data[18:20] == b'\xb7\0' and (check.getinfo(name).external_attr >> 16) & 0o111,
                        'non-ARM64 installer tool: ' + name)


def main(args):
    out = args.out
    out.mkdir(parents=True, exist_ok=True)
    require(digest(args.template.read_bytes()) == TEMPLATE_SHA, 'Beta3 template digest mismatch')
    image = read_kernel_artifact(args.kernel_artifact)
    module = read_module_artifact(args.module_artifact, out)
    kernel_zip = out / IMAGE_NAME
    repack(args.template, image, kernel_zip)
    checksums = (f'{digest(kernel_zip.read_bytes())}  {IMAGE_NAME}\n'
                 f'{digest(module)}  {MODULE_NAME}\n')
    (out / 'SHA256SUMS').write_text(checksums, encoding='utf-8')
    print(f'{IMAGE_NAME} {digest(kernel_zip.read_bytes())} {kernel_zip.stat().st_size}')
    print(f'{MODULE_NAME} {digest(module)} {len(module)}')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--kernel-artifact', required=True, type=Path)
    parser.add_argument('--module-artifact', required=True, type=Path)
    parser.add_argument('--template', required=True, type=Path)
    parser.add_argument('--out', required=True, type=Path)
    main(parser.parse_args())
