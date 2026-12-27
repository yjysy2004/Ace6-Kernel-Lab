#!/usr/bin/env python3
"""PLQ110 1796446010005: compare named BTF fields, including the anonymous KABI union."""
import json
import os
import re
import subprocess
import sys
from features import PROFILES

EXPECTED = {
    'sizeof': 4800, 'sched_class': [832, 8], 'android_vendor_data1': [3008, 512],
    'android_oem_data1': [3520, 48], 'dmabuf_info': [3576, 8],
    'android_kabi_reserved1': [3576, 8], 'android_kabi_reserved2': [3584, 8],
    'android_kabi_reserved3': [3592, 8], 'thread': [3648, 1120],
    'mm': [1440, 8], 'pid': [1560, 4], 'thread_pid': [1664, 8], 'cred': [2080, 8],
    'comm': [2096, 16], 'files': [2144, 8], 'nsproxy': [2160, 8], 'signal': [2168, 8],
    'nameidata': [2112, 8], 'last_switch_count': [2120, 8],
    'android_kabi_reserved6': [3616, 8], 'android_kabi_reserved7': [3624, 8],
    'android_kabi_reserved8': [3632, 8],
}


def check(text, profile='control'):
    expected = EXPECTED.copy()
    if 'droidspaces' in PROFILES[profile]:
        expected.update(sysvsem=[3616, 8], sysvshm=[3624, 16])
    sizes = re.findall(r'/\*\s*size:\s*(\d+),\s*cachelines:', text)
    actual = {'sizeof': int(sizes[0]) if len(sizes) == 1 else None}
    for field in expected.keys() - {'sizeof'}:
        values = re.findall(r'\b' + field + r'(?:\[\d+\])?;\s*/\*\s*(\d+)\s+(\d+)\s*\*/', text)
        actual[field] = list(map(int, values[0])) if len(values) == 1 else None
    diff = {k: {'expected': v, 'got': actual[k]} for k, v in expected.items() if actual[k] != v}
    return dict(layout_match=not diff, task_struct=actual, differences=diff, flash_approved=False)


if __name__ == '__main__':
    dump = subprocess.check_output(['pahole', '-F', 'btf', '-C', 'task_struct', sys.argv[1]],
                                   text=True, env=dict(os.environ, LC_ALL='C'))
    result = check(dump, sys.argv[2] if len(sys.argv) > 2 else 'control')
    print(json.dumps(result, sort_keys=True, indent=2))
    sys.exit(0 if result['layout_match'] else 1)
