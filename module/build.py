#!/usr/bin/env python3
"""Package the module and generate a fresh paired reader identity."""
import argparse
import hashlib
import secrets
import subprocess
import tempfile
import zipfile
from pathlib import Path

import validate


def build(out):
    prop = validate.validate_source()
    out = Path(out)
    out.mkdir(parents=True, exist_ok=True)
    filename = f"Ace6-Kernel-Center-{prop['version']}.zip"
    target = out / filename
    with tempfile.TemporaryDirectory(dir=out) as tmp:
        reader = Path(tmp) / 'ace6-reader'
        subprocess.run(['clang', '--target=aarch64-linux-gnu', '-fuse-ld=lld', '-nostdlib',
                        '-static', '-Wl,-z,max-page-size=4096,-z,noexecstack,--build-id=none,-s',
                        str(validate.HERE / 'reader.S'), '-o', str(reader)], check=True)
        # Public per-build salt, NOT a shared secret or protection from hostile root.
        binary = reader.read_bytes() + secrets.token_bytes(32)
    if binary[:6] != b'\x7fELF\x02\x01' or binary[18:20] != b'\xb7\0' or len(binary) > 65536:
        raise ValueError('bad reader ELF')
    pin = hashlib.sha256(binary).hexdigest()
    with zipfile.ZipFile(target, 'w', compression=zipfile.ZIP_DEFLATED, compresslevel=9) as archive:
        files = (*validate.FILES, 'scripts/ace6-reader')
        for rel in files:
            data = binary if rel == 'scripts/ace6-reader' else (validate.SOURCE / rel).read_bytes()
            info = zipfile.ZipInfo(rel, (2026, 12, 28, 0, 0, 0))
            info.create_system = 3
            mode = 0o755 if rel in validate.EXECUTABLES or rel == 'scripts/ace6-reader' else 0o644
            info.external_attr = (0o100000 | mode) << 16
            archive.writestr(info, data, compress_type=zipfile.ZIP_DEFLATED, compresslevel=9)
    with zipfile.ZipFile(target) as archive:
        if archive.testzip() is not None or archive.namelist() != list(files):
            raise ValueError('invalid packaged module ZIP')
        assert hashlib.sha256(archive.read('scripts/ace6-reader')).hexdigest() == pin
        (out / 'reader.sha256').write_text(pin + '\n')
        if archive.read('module.prop').decode('utf-8') != (validate.SOURCE / 'module.prop').read_text(encoding='utf-8'):
            raise ValueError('module.prop mismatch')
        if any(name.endswith(('.ko', '.so', '.img')) or name.startswith('system/') for name in archive.namelist()):
            raise ValueError('unexpected kernel or system payload')
        for rel in validate.EXECUTABLES:
            if not (archive.getinfo(rel).external_attr >> 16) & 0o111:
                raise ValueError('missing executable bit: ' + rel)
    digest = hashlib.sha256(target.read_bytes()).hexdigest()
    (out / 'module.sha256').write_text(f'{digest}  {target.name}\n', encoding='utf-8')
    print(target, digest, target.stat().st_size)
    return target


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--out', required=True, type=Path)
    build(parser.parse_args().out)
