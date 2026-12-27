#!/usr/bin/env python3
"""Compare required exports, not just the kernel release. Never modifies an image."""
from pathlib import Path
import sys, json
from module_audit import exports, image

ROOT = Path(__file__).resolve().parent

def load(path):
    out={}
    for line in (ROOT/path).read_text().splitlines():
        name, crc, *_ = line.split('\t')
        if name in out: raise ValueError('duplicate key')
        out[name]=int(crc,16)
    return out


def compare(ref, got):
    missing=sorted(ref.keys()-got.keys())
    changed={k:f'{ref[k]:08x} -> {got[k]:08x}' for k in sorted(ref.keys() & got.keys()) if got[k]!=ref[k]}
    return dict(total=len(ref), equal=len(ref)-len(missing)-len(changed), missing=missing, changed=changed)


def report(got):
    early=load('early-required.tsv'); stock=load('stock-exports.tsv')
    hook='__tracepoint_android_vh_mm_get_zone_mark'
    if len(early)!=2993 or len(stock)!=9116 or early.get(hook)!=0xb74f2db0 or not early.items()<=stock.items():
        raise ValueError('reference data failed integrity checks')
    base=load('recovery-list.tsv')
    paths={'normal_early':load('normal-list.tsv'), 'stock_rec':base | load('stock-rec.tsv'),
           'aera_rec':base | load('aera-rec.tsv'), 'vendor_boot':load('vendor-boot.tsv'),
           'vendor_dlkm':load('vendor-required.tsv')}
    combined={}
    for key, values in paths.items():
        if not values.items() <= stock.items(): raise ValueError('inconsistent stock: '+key)
        combined.update(values)
    if [len(v) for v in paths.values()] != [1541,2862,2897,2955,2696] or len(combined)!=3272:
        raise ValueError('incomplete module inventory')
    paths['all_scanned']=combined
    paths['stock']=stock
    results={key:compare(ref,got) for key,ref in paths.items()}
    return dict(**results,early_match=results['all_scanned']['equal']==len(combined),
                stock_match=results['stock']['equal']==len(stock),flash_approved=False)


if __name__=='__main__':
    if len(sys.argv)!=2:sys.exit('Usage: check_abi.py boot.img|Image')
    result=report(exports(image(Path(sys.argv[1]))))
    print(json.dumps(result,indent=2))
    sys.exit(0 if result['stock_match'] else 1 if result['early_match'] else 2)
