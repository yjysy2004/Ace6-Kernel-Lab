#!/usr/bin/env python3
"""Compare uwu vendor module import CRCs against a built kernel's Module.symvers."""
import argparse
import json
import sys
from pathlib import Path


def read_symvers(path):
    out = {}
    for line in Path(path).read_text(errors='replace').splitlines():
        parts = line.split('\t')
        if len(parts) < 2:
            continue
        crc, sym = parts[0].strip(), parts[1].strip()
        if crc.startswith('0x'):
            out[sym] = crc.lower()
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--symvers', required=True)
    ap.add_argument('--imports', default='uwu/vendor-imports.json')
    ap.add_argument('--vendor-exports', default='uwu/vendor-exports.json')
    ap.add_argument('--json-out')
    args = ap.parse_args()

    imports = json.loads(Path(args.imports).read_text())
    vendor_exports = set(json.loads(Path(args.vendor_exports).read_text())['symbols'])
    symvers = read_symvers(args.symvers)
    matched, mismatched, missing, unexplained = [], [], [], []
    for sym, crcs in imports['symbols'].items():
        want = [c.lower() for c in crcs]
        actual = symvers.get(sym)
        if actual is None:
            missing.append(sym)
            if sym not in vendor_exports:
                unexplained.append(sym)
        elif actual in want:
            matched.append(sym)
        else:
            mismatched.append({'symbol': sym, 'vendor': want, 'kernel': actual})

    report = {
        'module_count': imports.get('module_count'),
        'vendor_vermagic': imports.get('vermagic'),
        'kernel_symbols': len(symvers),
        'vendor_import_symbols': len(imports['symbols']),
        'matched': len(matched),
        'mismatched': len(mismatched),
        'missing_from_kernel_symvers': len(missing),
        'missing_vendor_provided': len(missing) - len(unexplained),
        'missing_unexplained': len(unexplained),
        'mismatch_examples': mismatched[:40],
        'unexplained_examples': unexplained[:80],
    }
    text = json.dumps(report, ensure_ascii=False, indent=2)
    print(text)
    if args.json_out:
        Path(args.json_out).write_text(text)
    # Mismatch is a hard ABI failure. Missing symbols may be supplied by other
    # vendor modules, so they are reported separately for inspection.
    return 1 if (mismatched or unexplained) else 0


if __name__ == '__main__':
    sys.exit(main())
