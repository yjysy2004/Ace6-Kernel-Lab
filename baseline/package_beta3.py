"""One-shot release: pin the complete installer, build artifact and kernel separately."""
import hashlib
import json
from pathlib import Path
import sys
import zipfile

from features import embedded, report
from gki_policy import audit

COMMIT = 'b2316d204c371fc5c32d246d68f19df34bbd81cf'
IMAGE = 'c1959b62846f8023a24ae27f008246dbf4e44b092d0c7952847dd16b775607bf'
INSTALLER = 'f591309d1c1165ad334adde176f5e5599f7f8d62807a8f0428af4619c11e466f'
BUILD = 'ad7d1d69328a66d3804d09b301fed1fc7ccdc1d05e0a6ab166fb35a19b1afd5e'
NAME = 'Ace6-R2-daily-root-beta3-AnyKernel3.zip'
NOTES = f'''一加 Ace 6（PLQ110 / ossi / SM8750）· R2 daily-root Beta3

**实验预发布，未实机验证 Beta3 的 Wi-Fi、开机或恢复功能。非通用包，安装脚本不自动校验机型。**

- 仅针对原厂 ge10635625ae9 固件。恢复原厂模块公开证书及 GKI 访问、保护名单，针对 Beta2 的 Wi-Fi 无法开启问题；保留签名保护和 CRC 检查。
- BTF 去重，补回 USER_NS、tmpfs ACL/xattr、netfilter recent 与日志支持。FinaSU 2.2.1（33463 / UAPI 7）内建、SUSFS 2.4.0 Inline、Droidspaces、NTSYNC、NTFS3、SquashFS。
- 第 9 轮离线检查：9116 项原厂导出、3272 项驱动依赖、任务布局、90 项配置及模块策略均通过。不能替代实际驱动加载和联网测试。
- 沿用 Beta2 的 ARM64 AnyKernel3 安装工具，只替换当前活动槽 boot 内核。先备份可恢复的 boot，确认恢复途径；异常时还原备份。管理器 APK 不包含在内，确认 Built-In，不要重复注入 FinaSU LKM。

内核提交：`{COMMIT}`

Image SHA-256：`{IMAGE}`
'''


def require(ok, message):
    if not ok:
        raise ValueError(message)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def repack(template, image, output):
    replacements = {'Image': image, 'image.sha256': f'{IMAGE}  Image\n'.encode(),
                    'README-刷机须知.txt': NOTES.encode(),
                    'anykernel.sh': template.read('anykernel.sh').replace(b'beta2', b'beta3')}
    fields = dict(line.split('=', 1) for line in template.read('build-info.txt').decode().splitlines())
    fields.update(KERNEL_COMMIT=COMMIT, KERNEL_IMAGE_SHA256=IMAGE, BUILD_RUN='9', PACKAGE_BETA='3',
                  USER_NS='1', GKI_POLICY='PLQ110-ge10635625ae9')
    replacements['build-info.txt'] = ''.join(f'{k}={v}\n' for k, v in fields.items()).encode()
    with zipfile.ZipFile(output, 'x') as out:
        for original in template.infolist():
            name = original.filename
            info = zipfile.ZipInfo(name, (2026, 12, 28, 3, 0, 0))
            info.external_attr = original.external_attr
            out.writestr(info, replacements[name] if name in replacements else template.read(name),
                         compress_type=zipfile.ZIP_DEFLATED, compresslevel=9)
    with zipfile.ZipFile(output) as out:
        require(out.namelist() == template.namelist() and out.testzip() is None, 'ZIP integrity')
        require(digest(out.read('Image')) == IMAGE, 'packed Image mismatch')
        require(out.read('anykernel.sh').replace(b'beta3', b'beta2') == template.read('anykernel.sh'), 'installer changed')
        tools = [n for n in out.namelist() if n.startswith('tools/') and not n.endswith('.sh')]
        require(len(tools) == 7, 'unexpected tools')
        for name in tools:
            data = out.read(name)
            require(data == template.read(name) and data[:6] == b'\x7fELF\x02\x01' and
                    data[18:20] == b'\xb7\0' and (out.getinfo(name).external_attr >> 16) & 0o111, name)


def main(folder):
    template, artifact = folder / 'installer.zip', folder / 'build.zip'
    require(digest(template.read_bytes()) == INSTALLER, 'Beta2 digest')
    require(digest(artifact.read_bytes()) == BUILD, 'artifact digest')
    output = folder / NAME
    with zipfile.ZipFile(artifact) as z, zipfile.ZipFile(template) as installer:
        image = z.read('Image')
        require(digest(image) == IMAGE and z.read('image.sha256').split()[0].decode() == IMAGE, 'Image digest')
        require(COMMIT.encode() in z.read('DO-NOT-FLASH.txt'), 'wrong source')
        abi = json.loads(z.read('image-abi.json'))
        require(abi['stock']['equal'] == 9116 and abi['all_scanned']['equal'] == 3272, 'ABI')
        require(json.loads(z.read('task-layout.json'))['layout_match'], 'layout')
        require(json.loads(z.read('gki-policy.json'))['policy_match'] and audit(image)['policy_match'], 'policy')
        features = report('daily-root', embedded(image))
        require(features['feature_match'] and features['checked'] == 90, 'embedded configuration')
        repack(installer, image, output)
    checksum = digest(output.read_bytes())
    (folder / 'notes.md').write_text(NOTES + f'\nZIP SHA-256：`{checksum}`\n')
    print(NAME, checksum, output.stat().st_size)


if __name__ == '__main__':
    main(Path(sys.argv[1]))
