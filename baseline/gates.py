#!/usr/bin/env python3
"""Keep compilation, offline analysis, and the two mandatory verdicts separate."""
import json
from pathlib import Path
import sys
from check_abi import exports, image, report

COUNTS = {'normal_early': 1541, 'stock_rec': 2862, 'aera_rec': 2897,
          'vendor_boot': 2955, 'vendor_dlkm': 2696, 'all_scanned': 3272, 'stock': 9116}


def passed(doc, group):
    if doc['flash_approved'] is not False:
        raise ValueError('Unexpected flash approval')
    keys = ['stock'] if group == 'stock' else [k for k in COUNTS if k != 'stock']
    ok = True
    for key in keys:
        row = doc[key]
        good = (row['equal'] == row['total'] == COUNTS[key] and
                row['missing'] == [] and row['changed'] == {})
        print(f"{key}: {row['equal']}/{row['total']} {'PASS' if good else 'FAIL'}")
        ok &= good
    return ok and doc['stock_match' if group == 'stock' else 'early_match'] is True


if __name__ == '__main__':
    if len(sys.argv) == 4 and sys.argv[1] == 'audit':
        doc = report(exports(image(Path(sys.argv[2]))))
        Path(sys.argv[3]).write_text(json.dumps(doc, indent=2)+'\n')
        print('### Offline checks only — NOT FOR FLASHING\n')
        print('|Profile|Matched|Missing|CRC mismatch|\n|---|---:|---:|---:|')
        for k in COUNTS:
            row = doc[k]
            print(f"|{k}|{row['equal']}/{row['total']}|{len(row['missing'])}|{len(row['changed'])}|")
        print('\nPhysical boot and both recovery tests are still required.')
    elif len(sys.argv) == 3 and sys.argv[1] in ('stock', 'devices'):
        sys.exit(0 if passed(json.loads(Path(sys.argv[2]).read_text()), sys.argv[1]) else 1)
    else:
        sys.exit('Usage: gates.py audit IMAGE REPORT | devices REPORT | stock REPORT')
