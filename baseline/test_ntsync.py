#!/usr/bin/env python3
"""Offline source gate: python3 -B baseline/test_ntsync.py <patched kernel tree>.

This runs before olddefconfig. Check CONFIG_NTSYNC=y and CONFIG_COMPAT=y
separately in the final build config; this is not a device or runtime test.
"""
import argparse
from hashlib import sha256
from pathlib import Path
import re


# https://github.com/gregkh/linux/tree/68322516d3972657bbf338e17fd1dcad276aa2ad
# Linux v6.18.71. Compare with the original, not a locally generated patch.
DRIVER = '0a2d3494ed59783ea988a4b607db49e1413ab9815a5097440decb3c899e1dcb0'
UAPI = '006437ee52a3e04f921df77081eb5c21c44c71f598b10ac534c6ef9e78296262'


def check(tree):
    misc = tree / 'drivers/misc'
    kconfig = (misc / 'Kconfig').read_text(encoding='utf-8')
    make = (misc / 'Makefile').read_text(encoding='utf-8')
    if (len(re.findall(r'(?m)^\s*(?:menu)?config\s+NTSYNC\b', kconfig)) != 1 or
            'config NTSYNC\n\ttristate "NT synchronization primitive emulation"\n\thelp\n' not in kconfig):
        raise ValueError('missing or changed NTSYNC tristate in drivers/misc/Kconfig')
    rules = [line for line in make.splitlines() if 'CONFIG_NTSYNC' in line or 'ntsync.o' in line]
    if len(rules) != 1 or not re.fullmatch(r'obj-\$\(CONFIG_NTSYNC\)\s*\+=\s*ntsync\.o', rules[0]):
        raise ValueError('expected one CONFIG_NTSYNC -> ntsync.o rule in drivers/misc/Makefile')

    # The upstream header fixes all 14 ioctl numbers and uses identical
    # 8-byte object / 40-byte wait layouts on AArch64 and compat AArch32.
    header = (tree / 'include/uapi/linux/ntsync.h').read_bytes()
    if sha256(header).hexdigest() != UAPI:
        raise ValueError('ntsync.h differs from the pinned v6.18.71 UAPI')
    driver = (misc / 'ntsync.c').read_bytes()
    if driver.count(b'.compat_ioctl\t= compat_ptr_ioctl,') != 2:
        raise ValueError('both device and object fops must route compat ioctls')
    for name, following in (('kernel', 'linux/ktime.h'), ('uaccess', 'uapi/linux/ntsync.h')):
        line = f'#include <linux/{name}.h>\n'.encode()
        anchor = f'#include <{following}>\n'.encode()
        if driver.count(line + anchor) != 1:
            raise ValueError('missing or misplaced ACK include: ' + line.decode().strip())
        driver = driver.replace(line + anchor, anchor)
    if sha256(driver).hexdigest() != DRIVER:
        raise ValueError('ntsync.c differs from v6.18.71 beyond the two ACK includes')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('tree', type=Path)
    args = parser.parse_args()
    try:
        check(args.tree)
    except (OSError, ValueError) as exc:
        parser.exit(1, f'ntsync source check failed: {exc}\n')
    print('ntsync sources OK: Linux v6.18.71 + ACK includes, UAPI, compat and Kbuild')
