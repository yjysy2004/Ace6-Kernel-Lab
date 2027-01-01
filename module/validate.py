#!/usr/bin/env python3
"""Validate the Ace6 Kernel Center module without touching a device."""
from pathlib import Path
import re
import shutil
import subprocess
import sys

HERE = Path(__file__).resolve().parent
MODULE_ID = 'ace6_kernel_center'
SOURCE = HERE / MODULE_ID
EXECUTABLES = ('customize.sh', 'service.sh', 'uninstall.sh', 'scripts/control.sh', 'scripts/veth-bridge.sh', 'scripts/mount-share.sh',
               'bin/nft', 'bin/nft.bin', 'lib/ld-musl-aarch64.so.1')
PAYLOAD = ('NOTICE-nftables.txt', 'lib/libnftables.so.1', 'lib/libreadline.so.8',
           'lib/libncursesw.so.6', 'lib/libgmp.so.10', 'lib/libjansson.so.4',
           'lib/libmnl.so.0', 'lib/libnftnl.so.11')
FILES = ('module.prop', *EXECUTABLES, *PAYLOAD, 'webroot/index.html', 'webroot/style.css',
         'webroot/app.js', 'README.md')


def read_prop():
    values = {}
    for line in (SOURCE / 'module.prop').read_text(encoding='utf-8').splitlines():
        if not line or line.startswith('#'):
            continue
        if '=' not in line:
            raise ValueError('bad module.prop line: ' + line)
        key, value = line.split('=', 1)
        if key in values:
            raise ValueError('duplicate module.prop key: ' + key)
        values[key] = value
    return values


def validate_source():
    actual = {p.relative_to(SOURCE).as_posix() for p in SOURCE.rglob('*') if p.is_file()}
    if actual != set(FILES):
        raise ValueError(f'unexpected module files: missing={set(FILES)-actual} extra={actual-set(FILES)}')
    prop = read_prop()
    for key in ('id', 'name', 'version', 'versionCode', 'author', 'description'):
        if not prop.get(key):
            raise ValueError('missing module.prop key: ' + key)
    if prop['id'] != MODULE_ID or not re.fullmatch(r'v\d+\.\d+\.\d+', prop['version']):
        raise ValueError('unexpected module id or version')
    if not prop['versionCode'].isdigit():
        raise ValueError('versionCode must be numeric')
    ver = re.fullmatch(r'v(\d+)\.(\d+)\.(\d+)', prop['version'])
    expected_code = int(ver.group(1)) * 10000 + int(ver.group(2)) * 1000 + int(ver.group(3))
    if int(prop['versionCode']) != expected_code:
        raise ValueError(f"versionCode {prop['versionCode']} != {expected_code} for {prop['version']}")
    if any(part in {'system', 'zygisk', 'system.prop', 'sepolicy.rule'} for part in actual):
        raise ValueError('module must not inject system files or policy')
    for name in EXECUTABLES:
        if name.endswith('.sh') or name == 'bin/nft':
            subprocess.run(['sh', '-n', str(SOURCE / name)], check=True)
    for name in ('bin/nft.bin', 'lib/ld-musl-aarch64.so.1'):
        if not (SOURCE / name).read_bytes().startswith(b'\x7fELF'):
            raise ValueError('expected ELF binary: ' + name)
    for name in ('webroot/index.html', 'webroot/style.css', 'webroot/app.js'):
        text = (SOURCE / name).read_text(encoding='utf-8')
        if re.search(r'https?://', text):
            raise ValueError('WebUI must not load external resources: ' + name)
    html = (SOURCE / 'webroot/index.html').read_text(encoding='utf-8')
    ids = re.findall(r'\bid="([^"]+)"', html)
    if len(ids) != len(set(ids)):
        raise ValueError('duplicate HTML ids: ' + ','.join(sorted({x for x in ids if ids.count(x) > 1})))
    for tag in ('section', 'div', 'details', 'label', 'p', 'span'):
        opened = len(re.findall(r'<' + tag + r'(?:\s|>)', html))
        closed = len(re.findall(r'</' + tag + r'>', html))
        if opened != closed:
            raise ValueError(f'unbalanced <{tag}>: {opened} open, {closed} close')
    if 'style.css' not in html or 'app.js' not in html:
        raise ValueError('WebUI entry is missing local assets')
    js = (SOURCE / 'webroot/app.js').read_text(encoding='utf-8')
    if 'window.ksu' not in js or 'control.sh' not in js or 'status' not in js:
        raise ValueError('WebUI does not use the expected root bridge')
    if re.search(r'\b(eval|innerHTML)\b', js):
        raise ValueError('WebUI contains an unsafe DOM/eval pattern')
    control = (SOURCE / 'scripts/control.sh').read_text(encoding='utf-8')
    for token in ('bbr)', 'ntsync)', 'mknod', 'NTSYNC_DEV', '/proc/sys/net/ipv4/tcp_congestion_control'):
        if token not in control:
            raise ValueError('control helper is missing: ' + token)
    if re.search(r'\b(rm\s+-rf|mkfs|dd\s+if=|/dev/block)', control + (SOURCE / 'service.sh').read_text()):
        raise ValueError('module contains an unexpected destructive operation')
    node = shutil.which('node')
    if node:
        subprocess.run([node, '--check', str(SOURCE / 'webroot/app.js')], check=True)
    else:
        print('note: node not found; JavaScript syntax check skipped')
    print(f'{MODULE_ID}: source validation passed ({len(actual)} files)')
    return prop


if __name__ == '__main__':
    try:
        validate_source()
    except Exception as exc:
        print(f'module validation failed: {exc}', file=sys.stderr)
        raise SystemExit(1)
