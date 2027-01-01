#!/usr/bin/env python3
"""uwuAOSP OTA 校验器（在 GitHub Actions 跑，不在手机解包）。

输入：
  --ota-dir    含 ktm-stable.json 与 `*signed-ota.zip.partNN` 的目录
  --kernel-dir 我们的 uwu 内核构建构建产物目录（Module.symvers / Image / config.txt / System.map / features.json）
  --out        输出目录

做什么：
  1. 按 ktm-stable.json 校验分片与整包 SHA-256（流式，不额外落整包）。
  2. 从分片 zip 的中央目录直接读取元数据/payload_properties/otacert，并流式抽出 payload.bin。
  3. 校验 payload 的 FILE_HASH / METADATA_HASH，按需逐分区解包校验（payload-dumper-go 负责分区 SHA 校验）。
  4. 抽出 vendor_boot ramdisk / vendor_dlkm / system_dlkm 的全部 .ko，生成 imports/exports，
     与 uwu/vendor-imports.json 旧基线比较，并用我们的 Module.symvers 做 CRC 强校验。
  5. 从 OTA boot.img 抽官方内核 Image/config/DTBO，比较官方 OTA 与我们的内核（UTS、config、导出符号、
     HMBIRD 符号），检查 DTBO 的 HMBIRD_OGKI 节点与 sched-walt.ko 的 hmbird/walt 导入符号。
  6. 输出 ota-verify-report.md / ota-verify.json（+ 新 ABI JSON 数据）；硬失败时退出 1。

只读校验；不刷机、不改 OTA。
"""
import argparse
import base64
import gzip
import hashlib
import io
import json
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import zlib
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parent
sys.path.insert(0, str(REPO / 'baseline'))
try:
    from module_audit import exports as image_exports, ramdisk as vboot_ramdisk, versions as ko_versions
    from elftools.elf.elffile import ELFFile
except Exception as exc:  # pragma: no cover
    print('missing python deps:', exc, file=sys.stderr)
    print('install: python3-pyelftools python3-lz4 python3-numpy', file=sys.stderr)
    raise SystemExit(2)

KEY_PARTITIONS = ['boot', 'dtbo', 'vendor_boot', 'vendor_dlkm', 'system_dlkm',
                  'vbmeta', 'vbmeta_system', 'vbmeta_vendor']
# 这些 config 键允许与官方 OTA 不同（工具链、我们有意改的默认/串口驱动）
ALLOWED_OFFICIAL_ONLY = {
    'CONFIG_CC_VERSION_TEXT', 'CONFIG_CLANG_VERSION', 'CONFIG_AS_VERSION', 'CONFIG_LLD_VERSION',
    'CONFIG_DEFAULT_CUBIC', 'CONFIG_DEFAULT_TCP_CONG',
    'CONFIG_USB_ACM', 'CONFIG_USB_SERIAL', 'CONFIG_USB_SERIAL_FTDI_SIO',
}
SCHED_KEYS = ['CONFIG_HMBIRD_SCHED', 'CONFIG_SCHED_WALT', 'CONFIG_HZ', 'CONFIG_PREEMPT',
              'CONFIG_PREEMPT_DYNAMIC', 'CONFIG_SCHED_CLASS_EXT', 'CONFIG_ANDROID_VENDOR_HOOKS']

FAILS = []
WARNS = []
NOTES = []


def fail(msg):
    FAILS.append(msg)
    print('FAIL:', msg, file=sys.stderr)


def warn(msg):
    WARNS.append(msg)
    print('WARN:', msg, file=sys.stderr)


def note(msg):
    NOTES.append(msg)
    print(msg)


def sha256_bytes(data):
    return hashlib.sha256(data).hexdigest()


def sha256_file(path, chunksz=8 << 20):
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        while True:
            b = f.read(chunksz)
            if not b:
                break
            h.update(b)
    return h.hexdigest()


# ---------------------------------------------------------------- split zip

class SplitZip:
    """读取被切成多个 part 的 zip（不合并成整包）。"""

    def __init__(self, parts):
        self.parts = [Path(p) for p in parts]
        self.sizes = [p.stat().st_size for p in self.parts]
        self.total = sum(self.sizes)
        last = self.parts[-1]
        tail_len = min(self.sizes[-1], 70000)
        with open(last, 'rb') as f:
            f.seek(self.sizes[-1] - tail_len)
            tail = f.read(tail_len)
        rel = tail.rfind(b'PK\x05\x06')
        if rel < 0:
            raise ValueError('EOCD not found in last part')
        self.eocd_abs = self.total - tail_len + rel
        (_sig, _disk, _cd_disk, _n_disk, _n_total, cd_size, cd_off, clen) = struct.unpack_from(
            '<4s4H2IH', tail, rel)
        self.comment = self.read(self.eocd_abs + 22, clen)
        cd = self.read(cd_off, cd_size)
        self.entries = {}
        pos = 0
        while pos + 46 <= len(cd):
            fields = struct.unpack_from('<4s6H3I5H2I', cd, pos)
            if fields[0] != b'PK\x01\x02':
                break
            (_s, _vm, _vn, flags, method, _mt, _md, _crc, csize, usize,
             nlen, elen, clen2, _disk, _iattr, _eattr, loff) = fields
            name = cd[pos + 46:pos + 46 + nlen].decode('utf-8', 'replace')
            extra = cd[pos + 46 + nlen:pos + 46 + nlen + elen]
            if csize == 0xffffffff or usize == 0xffffffff or loff == 0xffffffff:
                csize, usize, loff = self._zip64(extra, csize, usize, loff)
            self.entries[name] = {'name': name, 'method': method, 'flags': flags,
                                  'csize': csize, 'usize': usize, 'loff': loff}
            pos += 46 + nlen + elen + clen2

    @staticmethod
    def _zip64(extra, csize, usize, loff):
        i = 0
        while i + 4 <= len(extra):
            tag, ln = struct.unpack_from('<HH', extra, i)
            body = extra[i + 4:i + 4 + ln]
            if tag == 1:
                j = 0
                if usize == 0xffffffff:
                    usize = struct.unpack_from('<Q', body, j)[0]; j += 8
                if csize == 0xffffffff:
                    csize = struct.unpack_from('<Q', body, j)[0]; j += 8
                if loff == 0xffffffff:
                    loff = struct.unpack_from('<Q', body, j)[0]; j += 8
            i += 4 + ln
        return csize, usize, loff

    def read(self, off, n, chunksz=8 << 20):
        """按全局偏移读 n 字节（支持跨 part）。"""
        out = bytearray()
        cur = 0
        for p, sz in zip(self.parts, self.sizes):
            pstart, pend = cur, cur + sz
            cur = pend
            a = max(off, pstart)
            b = min(off + n, pend)
            if a >= b:
                continue
            with open(p, 'rb') as f:
                f.seek(a - pstart)
                while a < b:
                    take = min(chunksz, b - a)
                    out.extend(f.read(take))
                    a += take
        return bytes(out)

    def iter_range(self, off, n, chunksz=8 << 20, unlink_consumed=False):
        cur = 0
        for idx, (p, sz) in enumerate(zip(self.parts, self.sizes)):
            pstart, pend = cur, cur + sz
            cur = pend
            a = max(off, pstart)
            b = min(off + n, pend)
            if a >= b:
                continue
            with open(p, 'rb') as f:
                f.seek(a - pstart)
                while a < b:
                    take = min(chunksz, b - a)
                    yield f.read(take)
                    a += take
            # 范围覆盖到该 part 末尾时，后续不再需要它（用于流式抽取 payload 降峰值）
            if unlink_consumed and b >= pend:
                try:
                    p.unlink(missing_ok=True)
                except OSError:
                    pass

    def entry_info(self, name):
        e = self.entries.get(name)
        if not e:
            raise KeyError(name)
        lh = self.read(e['loff'], 30)
        (_s, _vn, _fl, _m, _mt, _md, _crc, _cs, _us, nlen, elen) = struct.unpack_from(
            '<4s5H3I2H', lh, 0)
        e = dict(e)
        e['data_off'] = e['loff'] + 30 + nlen + elen
        return e

    def read_entry(self, name, limit=None):
        e = self.entry_info(name)
        n = e['csize'] if limit is None else min(limit, e['csize'])
        raw = self.read(e['data_off'], n)
        if e['method'] == 0:
            return raw
        if e['method'] == 8:
            return zlib.decompress(raw, -15)
        raise ValueError(f'unsupported zip method {e["method"]} for {name}')

    def write_entry(self, name, dest, unlink_consumed=False):
        e = self.entry_info(name)
        if e['method'] != 0:
            Path(dest).write_bytes(self.read_entry(name))
            return e
        h = hashlib.sha256()
        with open(dest, 'wb') as out:
            for chunk in self.iter_range(e['data_off'], e['csize'], unlink_consumed=unlink_consumed):
                h.update(chunk)
                out.write(chunk)
        e = dict(e)
        e['sha256'] = h.hexdigest()
        return e


# ---------------------------------------------------------------- helpers

def find_ota(ota_dir, tag):
    ota_dir = Path(ota_dir)
    stable = json.loads((ota_dir / 'ktm-stable.json').read_text())
    entries = stable if isinstance(stable, list) else [stable]
    chosen = None
    for ent in entries:
        files = ent.get('files') or []
        for f in files:
            if tag and tag in f.get('filename', '') or tag and tag in json.dumps(f.get('parts', [])):
                chosen = (ent, f)
        if chosen:
            break
    if not chosen and entries:
        ent = entries[-1]
        chosen = (ent, ent['files'][0])
    if not chosen:
        raise SystemExit('no OTA entry in ktm-stable.json')
    ent, f = chosen
    parts = []
    for p in f.get('parts') or []:
        name = Path(p['url']).name
        path = ota_dir / name
        if not path.exists():
            # 支持只下载了 pattern 的情况
            cands = sorted(ota_dir.glob('*' + name.split('.')[-1]))
            if cands:
                path = cands[0]
        parts.append((path, p))
    return ent, f, parts


def config_dict(text):
    out = {}
    for ln in text.splitlines():
        ln = ln.strip()
        m = re.match(r'^CONFIG_([A-Z0-9_]+)=(.*)$', ln)
        if m:
            out['CONFIG_' + m.group(1)] = m.group(2)
            continue
        m = re.match(r'^# CONFIG_([A-Z0-9_]+) is not set$', ln)
        if m:
            out['CONFIG_' + m.group(1)] = 'n'
    return out


def extract_ikconfig(image_bytes):
    i = image_bytes.find(b'IKCFG_ST')
    if i < 0:
        return None
    j = image_bytes.find(b'IKCFG_ED', i)
    raw = image_bytes[i + 8:j] if j > i else image_bytes[i + 8:]
    try:
        return gzip.decompress(raw).decode('utf-8', 'replace')
    except Exception:
        try:
            return zlib.decompress(raw, -15).decode('utf-8', 'replace')
        except Exception:
            return None


def boot_v4_kernel(boot_bytes):
    if boot_bytes[:8] != b'ANDROID!':
        raise ValueError('not ANDROID! boot image')
    ver = struct.unpack_from('<I', boot_bytes, 40)[0]
    ksize = struct.unpack_from('<I', boot_bytes, 8)[0]
    if ver == 4:
        off = 4096
    elif ver == 3:
        off = 4096
    else:
        pagesz = struct.unpack_from('<I', boot_bytes, 36)[0]
        off = pagesz
    return boot_bytes[off:off + ksize], ver, ksize


def dtbo_overlays(dtbo):
    if len(dtbo) < 32:
        return []
    magic, total, hdr, esz, count, eoff, page, ver = struct.unpack_from('>8I', dtbo, 0)
    if magic != 0xd7b7ab1e:
        raise ValueError('bad dtbo magic %#x' % magic)
    out = []
    for i in range(count):
        off = eoff + i * esz
        if off + 32 > len(dtbo):
            break
        size, doff, idv, rev = struct.unpack_from('>4I', dtbo, off)
        out.append({'i': i, 'size': size, 'offset': doff, 'id': idv, 'rev': rev,
                    'data': dtbo[doff:doff + size]})
    return out


def collect_kos(vboot_img, vendor_dlkm_img, sysdlkm_img, work):
    """解出三个来源的 ko，返回 [模块记录]。"""
    mods = []
    work = Path(work)
    vdir = work / 'vendor_boot'
    vdir.mkdir(parents=True, exist_ok=True)
    entries = list(vboot_ramdisk(Path(vboot_img)))
    for name, data in entries:
        if name.endswith('.ko') or 'modules.load' in name:
            p = vdir / Path(name).name
            p.write_bytes(data)
            if name.endswith('.ko'):
                mods.append({'origin': 'vendor_boot', 'file': Path(name).name, 'bytes': data})
    for origin, img in (('vendor_dlkm', vendor_dlkm_img), ('system_dlkm', sysdlkm_img)):
        d = work / origin
        d.mkdir(parents=True, exist_ok=True)
        r = subprocess.run(['fsck.erofs', f'--extract={d}', str(img)], capture_output=True, text=True)
        if r.returncode != 0:
            fail(f'fsck.erofs failed for {origin}: rc={r.returncode} {r.stderr[-200:]}')
        for p in sorted(d.rglob('*.ko')):
            mods.append({'origin': origin, 'file': str(p.relative_to(d)), 'bytes': p.read_bytes()})
    return mods


def parse_modules(mods):
    imports = {}
    exports = set()
    vermagic = {}
    records = []
    for m in mods:
        raw = m['bytes']
        try:
            name, note_, vers = ko_versions(raw)
            elf = ELFFile(io.BytesIO(raw))
            mi = {}
            sec = elf.get_section_by_name('.modinfo')
            if sec:
                for x in sec.data().split(b'\0'):
                    if b'=' in x:
                        k, v = x.split(b'=', 1)
                        mi[k.decode(errors='replace')] = v.decode(errors='replace')
            symtab = elf.get_section_by_name('.symtab')
            for s in symtab.iter_symbols():
                if s.name.startswith('__ksymtab_'):
                    exports.add(s.name[len('__ksymtab_'):])
        except Exception as exc:
            warn(f'parse ko failed {m["file"]}: {exc}')
            continue
        vm = mi.get('vermagic', '')
        vermagic[vm] = vermagic.get(vm, 0) + 1
        records.append({'name': name, 'origin': m['origin'], 'file': m['file'],
                        'vermagic': vm, 'import_count': len(vers)})
        for sym, crc in vers.items():
            imports.setdefault(sym, set()).add(f'0x{(crc & 0xffffffff):08x}')
    exports.discard('gpl')
    exports.discard('strings')
    return records, {k: sorted(v) for k, v in imports.items()}, sorted(exports), vermagic


def read_symvers(path):
    out = {}
    for line in Path(path).read_text(errors='replace').splitlines():
        p = line.split('\t')
        if len(p) >= 2 and p[0].startswith('0x'):
            out[p[1]] = p[0].lower()
    return out


def abi_check(imports, vendor_exports, symvers):
    matched, mismatched, missing = [], [], []
    for sym, crcs in imports.items():
        want = [c.lower() for c in crcs]
        actual = symvers.get(sym)
        if actual is None:
            missing.append(sym)
        elif actual in want:
            matched.append(sym)
        else:
            mismatched.append({'symbol': sym, 'vendor': want, 'kernel': actual})
    vex = set(vendor_exports)
    unexplained = [s for s in missing if s not in vex]
    return {'vendor_import_symbols': len(imports), 'matched': len(matched),
            'mismatched': len(mismatched), 'mismatch_examples': mismatched[:20],
            'missing_from_kernel_symvers': len(missing),
            'missing_vendor_provided': len(missing) - len(unexplained),
            'missing_unexplained': len(unexplained), 'unexplained_examples': unexplained[:40]}


def hmbird_names(image_bytes):
    s = image_bytes.decode('latin-1', 'ignore')
    return sorted(set(re.findall(r'(?:ktm_)?hmbird[A-Za-z0-9_]*|hmbirdcore[A-Za-z0-9_]*', s)))


# ---------------------------------------------------------------- main

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--ota-dir', required=True)
    ap.add_argument('--kernel-dir', required=True)
    ap.add_argument('--out', required=True)
    ap.add_argument('--tag', default='')
    ap.add_argument('--payload-dumper', default='payload-dumper-go')
    ap.add_argument('--verify-all', action='store_true', help='逐个解出所有分区校验（受磁盘空间保护）')
    ap.add_argument('--delete-parts', action='store_true')
    ap.add_argument('--delete-payload', action='store_true')
    ap.add_argument('--min-free-gb', type=float, default=1.2)
    args = ap.parse_args()

    ota_dir = Path(args.ota_dir)
    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    work = Path(tempfile.mkdtemp(prefix='ota-verify-', dir=str(ota_dir.parent)))
    report = {'ota': {}, 'payload': {}, 'partitions': {}, 'modules': {}, 'abi': {},
              'config': {}, 'kernel': {}, 'dtbo': {}, 'sched': {}, 'checks': {}}
    try:
        ent, f, parts = find_ota(ota_dir, args.tag)
        tag = Path(f['filename']).name.replace('-signed-ota.zip', '')
        report['ota'] = {'tag': tag, 'version': ent.get('version'), 'datetime': ent.get('datetime'),
                         'os_patch_level': f.get('os_patch_level'), 'full_size': f.get('size'),
                         'full_sha256': f.get('sha256'), 'parts': []}
        note(f'OTA {tag} version={ent.get("version")} datetime={ent.get("datetime") }')

        # 1) parts & full hash
        for path, p in parts:
            if not path.exists():
                fail(f'part missing: {p["url"].split("/")[-1]}')
                continue
            sz = path.stat().st_size
            got = sha256_file(path)
            ok = (sz == p.get('size') and got == p.get('sha256'))
            report['ota']['parts'].append({'name': path.name, 'size': sz,
                                           'sha256': got, 'expected': p.get('sha256'),
                                           'ok': ok})
            note(f'part {path.name}: size={sz} sha_ok={got == p.get("sha256")}')
            if not ok:
                fail(f'part hash mismatch: {path.name}')
        full_h = hashlib.sha256()
        full_sz = 0
        for path, _p in parts:
            with open(path, 'rb') as fh:
                while True:
                    b = fh.read(8 << 20)
                    if not b:
                        break
                    full_h.update(b)
                    full_sz += len(b)
        report['ota']['full_actual'] = {'size': full_sz, 'sha256': full_h.hexdigest()}
        if full_sz != f.get('size') or full_h.hexdigest() != f.get('sha256'):
            fail('full OTA sha256/size mismatch vs ktm-stable.json')
        note(f'full zip: size={full_sz} sha_match={full_h.hexdigest() == f.get("sha256")}')

        # 2) split zip metadata
        z = SplitZip([p for p, _ in parts])
        report['ota']['zip_comment_sig_present'] = b'signed by SignApk' in z.comment
        report['ota']['entries'] = sorted(z.entries)
        meta_files = ['META-INF/com/android/metadata', 'payload_properties.txt',
                      'META-INF/com/android/otacert']
        for n in meta_files:
            if n in z.entries:
                data = z.read_entry(n)
                (out_dir / n.replace('/', '_')).write_bytes(data)
        props = {}
        for ln in (out_dir / 'payload_properties.txt').read_text().splitlines():
            if '=' in ln:
                k, v = ln.split('=', 1)
                props[k] = v
        metadata_txt = (out_dir / 'META-INF_com_android_metadata').read_text()
        report['ota']['metadata'] = dict(ln.split('=', 1) for ln in metadata_txt.splitlines() if '=' in ln)
        note('metadata: ' + '; '.join(f'{k}={v}' for k, v in report['ota']['metadata'].items()
                                      if k in ('post-build', 'post-sdk-level', 'post-security-patch-level', 'pre-device', 'post-timestamp')))
        # otacert fingerprint
        try:
            r = subprocess.run(['openssl', 'x509', '-inform', 'DER', '-noout', '-subject', '-fingerprint', '-sha256',
                                '-in', str(out_dir / 'META-INF_com_android_otacert')], capture_output=True, text=True)
            report['ota']['otacert'] = ' '.join(r.stdout.split())
            note('otacert: ' + report['ota']['otacert'])
        except Exception as exc:
            warn(f'otacert parse failed: {exc}')

        # 3) payload
        payload = work / 'payload.bin'
        pe = z.write_entry('payload.bin', payload, unlink_consumed=True)
        report['payload'] = {'size': payload.stat().st_size, 'sha256': pe.get('sha256'),
                             'expected_file_hash': base64.b64decode(props['FILE_HASH']).hex(),
                             'expected_size': int(props['FILE_SIZE'])}
        if report['payload']['size'] != int(props['FILE_SIZE']) or pe.get('sha256') != report['payload']['expected_file_hash']:
            fail('payload FILE_HASH/FILE_SIZE mismatch')
        msize = int(props['METADATA_SIZE'])
        with open(payload, 'rb') as fh:
            meta = fh.read(msize)
        mh = sha256_bytes(meta)
        report['payload']['metadata_sha256'] = mh
        report['payload']['expected_metadata_hash'] = base64.b64decode(props['METADATA_HASH']).hex()
        if mh != report['payload']['expected_metadata_hash']:
            fail('payload METADATA_HASH mismatch')
        note(f'payload: size={payload.stat().st_size} file_hash_ok={pe.get("sha256") == report["payload"]["expected_file_hash"]} metadata_hash_ok={mh == report["payload"]["expected_metadata_hash"]}')
        if args.delete_parts:
            for p, _ in parts:
                p.unlink(missing_ok=True)
            note('parts deleted after payload extraction')

        # 4) partitions
        pdg = args.payload_dumper
        lr = subprocess.run([pdg, '-l', str(payload)], capture_output=True, text=True)
        if lr.returncode != 0:
            fail(f'payload-dumper-go -l failed: {lr.stderr[-300:]}')
            plist = []
        else:
            plist = []
            for line in lr.stdout.splitlines():
                for m in re.finditer(r'([A-Za-z0-9_]+) \(([\d.]+) (kB|MB|GB)\)', line):
                    mult = {'kB': 1000, 'MB': 1000 ** 2, 'GB': 1000 ** 3}[m.group(3)]
                    plist.append((m.group(1), float(m.group(2)) * mult))
        report['partitions']['all'] = [{'name': n, 'size_est': int(s)} for n, s in plist]
        parts_dir = work / 'parts'
        parts_dir.mkdir(exist_ok=True)
        names = [n for n, _ in plist] if args.verify_all else [n for n in KEY_PARTITIONS if n in dict(plist)]
        est = dict(plist)
        for name in names:
            if name not in est and name not in KEY_PARTITIONS:
                warn(f'partition not in payload list: {name}')
                continue
            free = shutil.disk_usage(parts_dir).free
            need = int(est.get(name, 0)) + int(args.min_free_gb * 1e9)
            if name not in KEY_PARTITIONS and free < need:
                report['partitions'][name] = {'skipped': 'low disk', 'free': free, 'est': int(est.get(name, 0))}
                warn(f'skip partition {name}: low disk (free={free}, est={int(est.get(name,0))})')
                continue
            td = Path(tempfile.mkdtemp(prefix='pdg-', dir=str(work)))
            r = subprocess.run([pdg, '-o', str(td), '-p', name, str(payload)], capture_output=True, text=True)
            img = td / f'{name}.img'
            if r.returncode != 0 or not img.exists():
                fail(f'extract partition {name} failed: rc={r.returncode} {r.stderr[-300:]}')
                shutil.rmtree(td, ignore_errors=True)
                continue
            sz = img.stat().st_size
            sha = sha256_file(img)
            report['partitions'][name] = {'size': sz, 'sha256': sha, 'verified': True}
            if name in KEY_PARTITIONS:
                shutil.move(str(img), str(parts_dir / img.name))
            shutil.rmtree(td, ignore_errors=True)
            note(f'partition {name}: {sz} bytes verified')
        if args.delete_payload:
            payload.unlink(missing_ok=True)
            note('payload deleted')

        # 5) kernel artifact
        kd = Path(args.kernel_dir)
        images = list(kd.rglob('Image'))
        images = [p for p in images if p.parent.name == 'boot' and p.parent.parent.name == 'arm64']
        if not images:
            images = list(kd.rglob('Image'))
        if not images:
            raise SystemExit('kernel Image not found in ' + str(kd))
        our_image_path = images[0]
        our_image = our_image_path.read_bytes()
        our_symvers_path = next(kd.rglob('Module.symvers'))
        our_cfg_path = next(kd.rglob('config.txt'))
        our_symvers = read_symvers(our_symvers_path)
        our_cfg_text = our_cfg_path.read_text(errors='replace')
        our_cfg = config_dict(our_cfg_text)
        report['kernel']['ours'] = {'image': str(our_image_path), 'image_sha256': sha256_bytes(our_image),
                                    'kernel_symbols': len(our_symvers),
                                    'config': str(our_cfg_path)}
        note(f'our kernel: symbols={len(our_symvers)} image_sha={report["kernel"]["ours"]["image_sha256"][:16]}…')

        # 6) official boot / dtbo
        boot_img = parts_dir / 'boot.img'
        dtbo_img = parts_dir / 'dtbo.img'
        vboot_img = parts_dir / 'vendor_boot.img'
        vdlkm_img = parts_dir / 'vendor_dlkm.img'
        sdlkm_img = parts_dir / 'system_dlkm.img'
        off_kernel, bver, ksize = boot_v4_kernel(boot_img.read_bytes())
        off_cfg = extract_ikconfig(off_kernel)
        if off_cfg:
            (out_dir / 'official-ktm.config').write_text(off_cfg)
        else:
            fail('official boot has no IKCONFIG')
            off_cfg = ''
        off_cfg_d = config_dict(off_cfg)
        report['kernel']['official'] = {'boot_version': bver, 'kernel_size': ksize,
                                        'image_sha256': sha256_bytes(off_kernel),
                                        'config': str(out_dir / 'official-ktm.config')}
        mver = re.search(rb'Linux version (\S+)', off_kernel)
        mver_our = re.search(rb'Linux version (\S+)', our_image)
        off_rel = mver.group(1).decode() if mver else '?'
        our_rel = mver_our.group(1).decode() if mver_our else '?'
        report['kernel']['official']['release'] = off_rel
        report['kernel']['ours']['release'] = our_rel
        if off_rel != our_rel:
            fail(f'kernel release differs: official={off_rel} ours={our_rel}')
        note(f'kernel release: official={off_rel} ours={our_rel}')

        # config diff：缺失/未设置统一按 'n' 处理，避免把“官方关、我们开”的新功能误报成官方缺失
        all_keys = set(off_cfg_d) | set(our_cfg)
        off_all = {k: off_cfg_d.get(k, 'n') for k in all_keys}
        our_all = {k: our_cfg.get(k, 'n') for k in all_keys}
        o_only = {k: (off_all[k], our_all[k]) for k in all_keys
                  if off_all[k] != 'n' and off_all[k] != our_all[k]}
        u_only = {k: (our_all[k], off_all[k]) for k in all_keys
                  if our_all[k] != 'n' and off_all[k] != our_all[k]}
        unexp = {k: v for k, v in o_only.items() if k not in ALLOWED_OFFICIAL_ONLY}
        report['config'] = {'official_only': o_only, 'ours_only': u_only,
                            'allowed_official_only': sorted(ALLOWED_OFFICIAL_ONLY),
                            'unexpected_official_only': unexp,
                            'sched_equal': {k: {'official': off_all.get(k), 'ours': our_all.get(k)}
                                            for k in SCHED_KEYS}}
        if unexp:
            fail('official config has options missing/changed in ours: ' + ', '.join(sorted(unexp)))
        for k in SCHED_KEYS:
            if off_all.get(k) != our_all.get(k):
                fail(f'sched config differs for {k}: official={off_all.get(k)} ours={our_all.get(k)}')
        note(f'config: official_only={len(o_only)} (unexpected={len(unexp)}) ours_only={len(u_only)}')
        (out_dir / 'config-official-only.json').write_text(json.dumps(o_only, indent=1, ensure_ascii=False))
        (out_dir / 'config-ours-only.json').write_text(json.dumps(u_only, indent=1, ensure_ascii=False))

        # exports compare
        off_exports = image_exports(off_kernel)
        our_exports = image_exports(our_image)
        off_only = sorted(set(off_exports) - set(our_exports))
        our_only = sorted(set(our_exports) - set(off_exports))
        changed = {k: {'official': hex(off_exports[k]), 'ours': hex(our_exports[k])}
                   for k in set(off_exports) & set(our_exports) if off_exports[k] != our_exports[k]}
        report['kernel']['exports'] = {'official_count': len(off_exports), 'ours_count': len(our_exports),
                                       'official_only': off_only, 'ours_only_count': len(our_only),
                                       'ours_only_sample': our_only[:30], 'crc_changed': changed,
                                       'hmbird_official': sorted(k for k in off_exports if 'hmbird' in k.lower()),
                                       'hmbird_ours': sorted(k for k in our_exports if 'hmbird' in k.lower())}
        if off_only:
            fail(f'official exports missing in ours: {off_only[:10]}')
        if changed:
            fail(f'export CRC changed vs official: {list(changed)[:10]}')
        if sorted(k for k in off_exports if 'hmbird' in k.lower()) != sorted(k for k in our_exports if 'hmbird' in k.lower()):
            fail('HMBIRD export symbols differ vs official')
        note(f'exports: official={len(off_exports)} ours={len(our_exports)} official_only={len(off_only)} crc_changed={len(changed)}')

        # HMBIRD names
        hn_off = hmbird_names(off_kernel)
        hn_our = hmbird_names(our_image)
        report['kernel']['hmbird_names'] = {'official': len(hn_off), 'ours': len(hn_our),
                                            'official_only': sorted(set(hn_off) - set(hn_our)),
                                            'ours_only': sorted(set(hn_our) - set(hn_off))}
        if set(hn_off) != set(hn_our):
            warn('HMBIRD symbol name sets differ (official_only=%d ours_only=%d)' % (
                len(set(hn_off) - set(hn_our)), len(set(hn_our) - set(hn_off))))
        note(f'HMBIRD names: official={len(hn_off)} ours={len(hn_our)}')

        # dtbo
        overlays = dtbo_overlays(dtbo_img.read_bytes())
        dt = {'overlays': len(overlays), 'with_oplus_hmbird': 0, 'with_HMBIRD_OGKI': 0, 'bad': []}
        for o in overlays:
            has_node = b'oplus,hmbird' in o['data']
            has_type = b'HMBIRD_OGKI' in o['data']
            dt['with_oplus_hmbird'] += int(has_node)
            dt['with_HMBIRD_OGKI'] += int(has_type)
            if not (has_node and has_type):
                dt['bad'].append(o['i'])
        report['dtbo'] = dt
        if not overlays or dt['bad']:
            fail(f'dtbo HMBIRD_OGKI missing in overlays: {dt}')
        note(f'dtbo: overlays={dt["overlays"]} hmbird={dt["with_oplus_hmbird"]} HMBIRD_OGKI={dt["with_HMBIRD_OGKI"]}')

        # 7) modules & ABI
        mods = collect_kos(vboot_img, vdlkm_img, sdlkm_img, work / 'extract')
        records, imports, exports2, vermagic = parse_modules(mods)
        report['modules'] = {'count': len(records), 'by_origin': {}, 'vermagic': vermagic,
                             'import_symbols': len(imports), 'export_symbols': len(exports2)}
        for r in records:
            report['modules']['by_origin'][r['origin']] = report['modules']['by_origin'].get(r['origin'], 0) + 1
        note(f'modules: {len(records)} {report["modules"]["by_origin"]} imports={len(imports)} exports={len(exports2)}')
        (out_dir / 'ota-vendor-imports.json').write_text(json.dumps({
            'source': f'{tag} uwu KTM OTA ({ent.get("version")}, kernel {off_rel})',
            'module_count': len(records), 'vermagic': vermagic, 'symbols': imports}, ensure_ascii=False, indent=1))
        (out_dir / 'ota-vendor-exports.json').write_text(json.dumps({
            'source': f'{tag} {len(records)} .ko __ksymtab_* (gpl/strings filtered)',
            'count': len(exports2), 'symbols': exports2}, ensure_ascii=False, indent=1))
        (out_dir / 'ota-modules.json').write_text(json.dumps(records, ensure_ascii=False, indent=1))
        abi = abi_check(imports, exports2, our_symvers)
        report['abi'] = abi
        if abi['mismatched'] or abi['missing_unexplained']:
            fail(f'ABI mismatch: mismatched={abi["mismatched"]} unexplained={abi["missing_unexplained"]}')
        note(f'ABI vs our kernel: matched={abi["matched"]} mismatched={abi["mismatched"]} vendor_missing={abi["missing_vendor_provided"]} unexplained={abi["missing_unexplained"]}')

        # compare old ABI baseline
        old_i_path = REPO / 'uwu/vendor-imports.json'
        old_e_path = REPO / 'uwu/vendor-exports.json'
        if old_i_path.exists() and old_e_path.exists():
            old_i = json.loads(old_i_path.read_text())
            old_e = set(json.loads(old_e_path.read_text())['symbols']) - {'gpl', 'strings'}
            osym = old_i['symbols']
            added = sorted(set(imports) - set(osym))
            removed = sorted(set(osym) - set(imports))
            crc_changed = []
            for s in sorted(set(imports) & set(osym)):
                o = sorted(set(osym[s]))
                n = sorted(imports[s])
                if o != n:
                    crc_changed.append({'symbol': s, 'old': o, 'new': n})
            e_added = sorted(set(exports2) - old_e)
            e_removed = sorted(old_e - set(exports2))
            report['abi']['old_baseline'] = {'module_count': old_i.get('module_count'),
                                             'symbols': len(osym), 'imports_added': added,
                                             'imports_removed': removed,
                                             'imports_crc_changed': crc_changed,
                                             'exports_added': e_added, 'exports_removed': e_removed,
                                             'exports_old': len(old_e), 'exports_new': len(exports2)}
            note(f'vs old baseline: modules {old_i.get("module_count")}->{len(records)}, imports +{len(added)}/-{len(removed)}/crc{len(crc_changed)}, exports +{len(e_added)}/-{len(e_removed)}')
            if added or removed or crc_changed or e_added or e_removed:
                warn('ABI baseline differs from new OTA — update uwu/vendor-*.json after review')
        # sched-walt / HMBIRD
        sched_rows = []
        sw = next((m for m in mods if Path(m['file']).name == 'sched-walt.ko'), None)
        if not sw:
            fail('sched-walt.ko not found in OTA modules')
        else:
            _n, _b, vers = ko_versions(sw['bytes'])
            for sym in sorted(vers):
                if 'hmbird' in sym.lower() or 'walt' in sym.lower():
                    want = f'0x{(vers[sym] & 0xffffffff):08x}'
                    got = our_symvers.get(sym)
                    ok = got in (want, None) if got is None else got == want
                    status = 'match' if got == want else ('vendor' if (got is None and sym in set(exports2)) else 'MISMATCH')
                    sched_rows.append({'symbol': sym, 'want': want, 'ours': got, 'status': status})
                    if status == 'MISMATCH':
                        fail(f'sched-walt symbol mismatch {sym}: want {want} ours {got}')
            for line in [l for l in (work / 'extract/vendor_boot/modules.load').read_text().splitlines()
                         if l.strip() and not l.startswith('#')]:
                if 'sched-walt' in line:
                    report['sched']['modules_load'] = line.strip()
            if not report['sched'].get('modules_load'):
                warn('sched-walt not found in modules.load')
        report['sched']['sched_walt_imports'] = sched_rows
        note(f'sched-walt symbols: {len(sched_rows)} checked')

        # checks summary
        report['checks'] = {'failures': FAILS, 'warnings': WARNS, 'notes': NOTES}
        (out_dir / 'ota-verify.json').write_text(json.dumps(report, ensure_ascii=False, indent=1))
        # markdown
        md = []
        md.append(f'# uwu OTA 校验：{tag}\n')
        md.append(f'- 版本：{ent.get("version")}（datetime {ent.get("datetime")}），OTA 包 SHA-256 `{f.get("sha256")}`')
        md.append(f'- 校验对象内核：`{our_rel}`（Image SHA-256 `{report["kernel"]["ours"]["image_sha256"]}`）')
        md.append(f'- OTA boot 内核：`{off_rel}`（Image SHA-256 `{report["kernel"]["official"]["image_sha256"]}`），clang/构建时间见 boot 版本串')
        md.append('')
        md.append('## 结果\n')
        md.append(f'- 整包/分片 SHA-256：{"通过" if all(p["ok"] for p in report["ota"]["parts"]) and report["ota"]["full_actual"]["sha256"] == f.get("sha256") else "失败"}')
        md.append(f'- payload FILE_HASH/METADATA_HASH：{"通过" if report["payload"]["sha256"] == report["payload"]["expected_file_hash"] and report["payload"]["metadata_sha256"] == report["payload"]["expected_metadata_hash"] else "失败"}')
        md.append(f'- 分区解包校验：{len([k for k in report["partitions"] if k != "all" and isinstance(report["partitions"][k], dict) and report["partitions"][k].get("verified")])} 个通过；跳过 {[k for k in report["partitions"] if isinstance(report["partitions"][k], dict) and report["partitions"][k].get("skipped")]}')
        md.append(f'- 模块：{report["modules"]["count"]} 个（{report["modules"]["by_origin"]}）；imports {report["modules"]["import_symbols"]}，exports {report["modules"]["export_symbols"]}；vermagic {list(vermagic)}')
        md.append(f'- ABI（我们的 Module.symvers 对新 OTA）：matched {abi["matched"]} / mismatched {abi["mismatched"]} / missing-vendor {abi["missing_vendor_provided"]} / unexplained {abi["missing_unexplained"]}')
        md.append(f'- 官方导出符号：{len(off_exports)}；我们：{len(our_exports)}；官方独有：{len(off_only)}；CRC 变化：{len(changed)}；我们多：{len(our_only)}')
        md.append(f'- HMBIRD 唯一符号名：官方 {len(hn_off)} / 我们 {len(hn_our)}；官方独有 {len(report["kernel"]["hmbird_names"]["official_only"])} / 我们独有 {len(report["kernel"]["hmbird_names"]["ours_only"])}')
        md.append(f'- DTBO：{dt["overlays"]} 个 overlay，`oplus,hmbird` {dt["with_oplus_hmbird"]} 个，`HMBIRD_OGKI` {dt["with_HMBIRD_OGKI"]} 个')
        md.append(f'- sched-walt.ko 的 hmbird/walt 导入：{len(sched_rows)} 个；非 match：{[r for r in sched_rows if r["status"] != "match"]}')
        md.append(f'- config：官方独有/变化 {len(o_only)} 项（预期外 {len(unexp)}），我们多 {len(u_only)} 项；HMBIRD/SCHED_WALT/HZ/PREEMPT 等：{"一致" if all(v["official"] == v["ours"] for v in report["config"]["sched_equal"].values()) else "不一致"}')
        md.append('')
        md.append('## 失败 / 警告\n')
        md.append('- 失败：' + ('无' if not FAILS else '\n  - ' + '\n  - '.join(FAILS)))
        md.append('- 警告：' + ('无' if not WARNS else '\n  - ' + '\n  - '.join(WARNS)))
        md.append('')
        md.append('## 说明\n')
        md.append('- 本报告由 `uwu/ota_verify.py` 在 GitHub Actions 上生成；手机只接收小报告，不再下载/解包 OTA。')
        md.append('- ABI 对比使用我们的内核构建产物 `Module.symvers`；旧基线为 `uwu/vendor-imports.json`。')
        (out_dir / 'ota-verify-report.md').write_text('\n'.join(md) + '\n')
        # summary for workflow
        summary = out_dir / 'summary.txt'
        summary.write_text('\n'.join(md))
        print('\n'.join(md))
        if FAILS:
            print(f'FAILED: {len(FAILS)} check(s)', file=sys.stderr)
            return 1
        print('ALL OTA CHECKS PASSED')
        return 0
    finally:
        shutil.rmtree(work, ignore_errors=True)


if __name__ == '__main__':
    sys.exit(main())
