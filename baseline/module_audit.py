#!/usr/bin/env python3
"""Offline checks for Ace6 raw boot v4 Images and LZ4-legacy vendor ramdisks. Read only."""
from pathlib import Path
import argparse, collections, hashlib, io, json, re, struct
import lz4.block
import numpy as np
from elftools.elf.elffile import ELFFile


def u32(b, i):
    return struct.unpack_from('<I', b, i)[0]


def ramdisk(path):
    b = path.read_bytes()
    if b[:8] == b'VNDRBOOT' and u32(b, 8) == 4 and u32(b, 12) == 4096:
        size = u32(b, 24)
    elif b[:8] == b'ANDROID!' and u32(b, 40) == 4 and not u32(b, 8):
        size = u32(b, 12)
    else:
        raise ValueError('unsupported ramdisk header')
    blob = b[4096:4096+size]
    if blob[:4] != b'\x02\x21\x4c\x18':
        raise ValueError('expected LZ4 legacy')
    a = bytearray()
    pos = 4
    while pos + 4 <= len(blob):
        n = u32(blob, pos); pos += 4
        if not n or pos == len(blob):
            break
        if n > 8500000 or pos+n > len(blob) or len(a) > 400*1024**2:
            raise ValueError('bad LZ4 block')
        a.extend(lz4.block.decompress(blob[pos:pos+n], uncompressed_size=8388608)); pos += n
    i = 0
    while i+110 <= len(a):
        if a[i:i+6] not in (b'070701', b'070702'):
            raise ValueError(f'invalid cpio at {i}')
        length = int(a[i+54:i+62], 16)
        namelen = int(a[i+94:i+102], 16)
        name = a[i+110:i+109+namelen].decode()
        start = (i + 110 + namelen + 3) & ~3
        if start+length > len(a) or namelen < 1:
            raise ValueError('truncated cpio')
        if name == 'TRAILER!!!':
            break
        if name.endswith('.ko') or 'modules.load' in name:
            yield name, bytes(a[start:start+length])
        i = (start + length + 3) & ~3


def versions(m):
    elf = ELFFile(io.BytesIO(m))
    sec = elf.get_section_by_name('__versions')
    vers = {}
    if sec:
        for crc, name in struct.iter_unpack('<Q56s', sec.data()):
            vers[name.split(b'\0')[0].decode()] = crc
    note = elf.get_section_by_name('.note.gnu.build-id')
    info = elf.get_section_by_name('.modinfo').data().split(b'\0')
    key = next((x[5:].decode() for x in info if x.startswith(b'name=')), '')
    return key, note.data() if note else b'', vers


def image(path):
    raw = path.read_bytes()
    if raw.startswith(b'ANDROID!') and u32(raw, 40)==4:
        raw = raw[4096:4096+u32(raw,8)]
    if raw[56:60] != b'ARMd':
        raise ValueError('need raw arm64 Image')
    return raw


def exports(raw):
    # GKI 6.6 PREL32 __ksymtab entries are 12 bytes; CRC arrays follow both tables.
    arr = np.frombuffer(raw, '<i4', count=len(raw)//4)
    ptr = 4*np.arange(len(arr), dtype=np.int32) + arr
    def sym(off):
        k = int(ptr[off//4]); s = raw[k:k+160].split(b'\0')[0]
        return s.decode('ascii') if 0 < k < len(raw) and re.fullmatch(rb'[A-Za-z0-9_.$]+', s) else None
    for match in re.finditer(b'\x00module_layout\x00', raw):
        for idx in np.flatnonzero(ptr == match.start()+1):
            lo = hi = int(idx)*4
            while lo >= 12 and sym(lo-12): lo -= 12
            while hi+12 < len(raw) and sym(hi+12): hi += 12
            names = [sym(x) for x in range(lo,hi+1,12)]
            if len(names)<3000 or len(set(names)) != len(names): continue
            crc_start = hi+8
            return dict(zip(names, struct.unpack_from(f'<{len(names)}I', raw, crc_start)))
    raise ValueError('unsupported ksymtab layout')


def audit(path, kernels):
    mods = {}; lists = {}; matched = []; other = []; unknown = []
    for f, b in ramdisk(path):
        if 'modules.load' in f:
            lists[f.split('/')[-1]] = {x.split('/')[-1] for x in b.decode().split() if x.endswith('.ko')}
        elif f.endswith('.ko') and b.startswith(b'\x7fELF'):
            n, note, v = versions(b)
            name = f.split('/')[-1] if f.startswith('lib/modules/') else f
            if name in mods: raise ValueError('duplicate module: '+name)
            mods[name] = v
            if not re.fullmatch('[a-zA-Z0-9_]+', n):
                unknown.append(name); continue
            live = Path('/sys/module') / n / 'notes/.note.gnu.build-id'
            try: bid = live.read_bytes()
            except OSError: unknown.append(name); continue
            (matched if note and note == bid else other).append(name)
    normal = lists.get('modules.load', set()); rec = lists.get('modules.load.recovery',set())
    out = dict(sha256=hashlib.sha256(path.read_bytes()).hexdigest(), modules=len(mods), live_equal=len(matched), live_different=len(other), live_unavailable=len(unknown), normal=len(normal), recovery=len(rec), recovery_only=len(rec-normal), missing_files=sorted((normal|rec)-mods.keys()), unversioned=sorted(k for k,v in mods.items() if not v), kernels={})
    for label, syms in kernels.items():
        known = set(); ok = set(); mismatch = collections.defaultdict(list); unknown_syms = set()
        for name, ver in mods.items():
            for sym, value in ver.items():
                if sym not in syms:
                    unknown_syms.add(sym); continue
                known.add(sym)
                if syms[sym] == value: ok.add(sym)
                else: mismatch[sym].append(name)
        affected = set().union(*mismatch.values()); extra = rec-normal
        out['kernels'][label]=dict(exports=len(syms), checked=len(known), equal=len(ok), crc_different=len(mismatch), mismatch_symbols=sorted(mismatch), normal_affected=sorted(affected&normal), rec_only_affected=sorted(affected&extra), unresolved_in_image=len(unknown_syms), unresolved_names=sorted(unknown_syms))
    return out


if __name__ == '__main__':
    ap=argparse.ArgumentParser(); ap.add_argument('--boot', action='append', required=True, type=Path); ap.add_argument('ramdisks',nargs='+',type=Path); args=ap.parse_args()
    kernels={k.name:exports(image(k)) for k in args.boot}
    print(json.dumps({x.name:audit(x,kernels) for x in args.ramdisks},indent=2))
