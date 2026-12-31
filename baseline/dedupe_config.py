#!/usr/bin/env python3
"""Drop duplicate CONFIG_* assignments from a .config, keeping the LAST value.

Kernel config fragments (stock + features + roadmap + bbrv3) are concatenated;
olddefconfig warns on every later duplicate ("override: reassigning to symbol").
This keeps the final value and the last occurrence position, preserving comments.
"""
import re
import sys
from pathlib import Path

ASSIGN = re.compile(r'^(CONFIG_[A-Za-z0-9_]+)=')
NOTSET = re.compile(r'^# (CONFIG_[A-Za-z0-9_]+) is not set(?:\s+#.*)?\s*$')


def main(path):
    p = Path(path)
    lines = p.read_text().splitlines()
    last = {}
    parsed = []
    for i, line in enumerate(lines):
        m = ASSIGN.match(line) or NOTSET.match(line)
        if m:
            sym = m.group(1)
            last[sym] = i
            if NOTSET.match(line):
                line = f'# {sym} is not set'
        parsed.append((line, m.group(1) if m else None))
    out = [line for i, (line, sym) in enumerate(parsed) if sym is None or last[sym] == i]
    if len(out) != len(lines):
        p.write_text('\n'.join(out) + '\n')
    print(f'dedupe_config: {len(lines)} -> {len(out)} lines')


if __name__ == '__main__':
    main(sys.argv[1])
