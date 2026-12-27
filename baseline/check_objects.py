#!/usr/bin/env python3
"""Check the four compiled objects for hook definition, reference, export and CRC."""
from pathlib import Path
import hashlib, json, re, subprocess, sys
out=Path(sys.argv[1])
files=['drivers/android/vendor_hooks.o','mm/vmscan.o','kernel/sched/core.o','kernel/sched/build_policy.o']
sym='__tracepoint_android_vh_mm_get_zone_mark'
cmd=(out/'drivers/android/.vendor_hooks.o.cmd').read_text()
crc=re.search(r'^#SYMVER '+sym+r' (0x[0-9a-fA-F]+)$',cmd,re.M)
if not crc or int(crc[1],16)!=0xb74f2db0: sys.exit('Missing or incompatible zone watermark symbol CRC')

def nm(path):
    return {x[-1]:x[-2] for line in subprocess.check_output(['llvm-nm',out/path],text=True).splitlines() if len(x:=line.split())>=2}

defs=nm(files[0]); refs=nm(files[1]); sched=nm(files[3])
if defs.get(sym)!='D' or '__export_symbol_'+sym not in defs or refs.get(sym)!='U':
    sys.exit('Hook implementation, export or reference missing')
if not any('hmbird' in s for s in sched): sys.exit('HMBIRD not in build_policy.o')
print(json.dumps(dict(stage='object-only',hook=sym,crc=crc[1],exported=True,referenced=True,hmbird=True,
                      sha256={f:hashlib.sha256((out/f).read_bytes()).hexdigest() for f in files},flash_approved=False),indent=2))
