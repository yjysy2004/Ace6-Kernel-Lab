#!/usr/bin/env python3
"""Read upstream metadata; emit one reviewable diff, never execute or apply downloads."""
import argparse
import base64
import copy
import difflib
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
LOCK = 'upstream.lock.json'
PATCH = 'fengchi-ace6.patch'
OP = 'OnePlusOSS/android_kernel_common_oneplus_sm8750'
FC = 'zy071114-design/ace6-gki-6.6-fengchi-folksu'
FS = 'LyraVoid/FinaSU'
ACK = 'https://android.googlesource.com/kernel/common'
SOURCES = ('oneplus', 'ack', 'fengchi', 'finasu')
TARGETS = ('oneplus', 'fengchi', 'finasu')


def expect(test, msg):
    if not test:
        raise ValueError(msg)


def oid(text, n=40):
    expect(re.fullmatch('[0-9a-f]{%d}' % n, text), 'Invalid object digest')
    return text


def blob(data):
    return hashlib.sha1(b'blob %d\0' % len(data) + data).hexdigest()


def validate(lock):
    expect(set(lock) == set(SOURCES), 'Missing or unexpected source')
    for src in SOURCES:
        oid(lock[src]['ref'])
    oid(lock['oneplus']['sha256'], 64)
    oid(lock['finasu']['signer_sha256'], 64)
    oid(lock['finasu']['sha256'], 64)
    expect(blob((HERE/PATCH).read_bytes()) == lock['fengchi']['blob'], 'Fengchi patch changed')
    expect(lock['finasu']['uapi'] == 7, 'Review the new FinaSU UAPI first')
    expect(isinstance(lock['finasu'].get('version_code'), int) and lock['finasu']['version_code'] > 0,
           'Missing FinaSU version_code')
    expect(isinstance(lock['finasu'].get('signer_size'), int) and lock['finasu']['signer_size'] > 0,
           'Missing FinaSU signer_size')


def api(repo, path):
    return json.loads(subprocess.check_output(['gh', 'api', '--hostname', 'github.com',
                      'repos/'+repo+'/'+path], timeout=40))


def fetch(url, limit, target=None):
    args = ['curl', '-q', '-fsSL', '--proto', '=https', '--retry', '2', '--max-time', '300',
            '--max-filesize', str(limit), url]
    if target:
        args.extend(['-o', str(target)])
    return subprocess.check_output(args, timeout=960)


def version(tag):
    expect(re.fullmatch(r'v\d+\.\d+\.\d+', tag), 'Only stable vX.Y.Z releases supported')
    return tuple(map(int, tag[1:].split('.')))


def finasu():
    rel = api(FS, 'releases/latest')
    tag = rel['tag_name']
    version(tag)
    expect(not rel['draft'] and not rel['prerelease'], 'Not a stable release')
    ref = oid(api(FS, 'commits/'+tag)['sha'])
    header = api(FS, 'contents/uapi/supercall.h?ref='+ref)
    uapi, = re.findall(rb'\bKERNEL_SU_UAPI_VERSION\s*=\s*(\d+)\s*;', base64.b64decode(header['content']))
    apk, = [a for a in rel['assets'] if re.fullmatch('FinaSU_'+re.escape(tag)+r'_\d+-release\.apk', a['name'])]
    version_code = int(re.fullmatch(r'FinaSU_.*_(\d+)-release\.apk', apk['name'])[1])
    return dict(ref=ref, tag=tag, uapi=int(uapi), version_code=version_code, apk=apk['name'],
                sha256=oid(apk['digest'].removeprefix('sha256:'), 64))


def latest(src):
    if src == 'finasu':
        return finasu()
    if src == 'oneplus':
        return dict(ref=oid(api(OP, 'commits/oneplus%2Fsm8750_b_16.0.0_ace_6')['sha']))
    if src == 'ack':
        raw = fetch(ACK+'/+/refs/heads/android15-6.6?format=JSON', 2**20)
        expect(raw.startswith(b")]}'\n"), 'Bad Gitiles response')
        return dict(ref=oid(json.loads(raw[5:])['commit']))
    ref = oid(api(FC, 'commits/finasu-ace6')['sha'])
    obj = api(FC, 'contents/patches/'+PATCH+'?ref='+ref)
    return dict(ref=ref, blob=oid(obj['sha']))


def apk_signer_cert(path):
    """Return the first APK Signature Scheme v2 signer certificate DER."""
    data = Path(path).read_bytes()
    eocd = data.rfind(b'PK\x05\x06')
    expect(eocd > 0, 'EOCD not found')
    cd_off = struct.unpack_from('<I', data, eocd + 16)[0]
    expect(data[cd_off - 16:cd_off] == b'APK Sig Block 42', 'APK signing block missing')
    size2 = struct.unpack_from('<Q', data, cd_off - 24)[0]
    start = cd_off - size2 - 8
    expect(struct.unpack_from('<Q', data, start)[0] == size2, 'APK signing block size mismatch')
    pairs = data[start + 8:cd_off - 24]
    pos, v2 = 0, None
    while pos < len(pairs):
        plen = struct.unpack_from('<Q', pairs, pos)[0]
        pos += 8
        pid = struct.unpack_from('<I', pairs, pos)[0]
        pos += 4
        val = pairs[pos:pos + plen - 4]
        pos += plen - 4
        if pid == 0x7109871a:
            v2 = val
    expect(v2 is not None, 'APK v2 signature scheme missing')

    def lp(buf, off):
        length = struct.unpack_from('<I', buf, off)[0]
        return buf[off + 4:off + 4 + length], off + 4 + length

    signers, _ = lp(v2, 0)
    signer, _ = lp(signers, 0)
    signed, off = lp(signer, 0)
    _signatures, off = lp(signer, off)
    _public_key, off = lp(signer, off)
    _digests, off2 = lp(signed, 0)
    certs, _ = lp(signed, off2)
    cert, _ = lp(certs, 0)
    return cert


def verify_apk(new, signer):
    tool = shutil.which('apksigner')
    if not tool:
        sdk = Path(os.environ['ANDROID_HOME'])/'build-tools'
        tool = str(sorted(sdk.glob('*/apksigner'))[-1])
    with tempfile.TemporaryDirectory() as temp:
        apk = Path(temp)/new['apk']
        fetch(f"https://github.com/{FS}/releases/download/{new['tag']}/{new['apk']}", 128*2**20, apk)
        expect(hashlib.sha256(apk.read_bytes()).hexdigest() == new['sha256'], 'APK digest changed')
        result = subprocess.check_output([tool, 'verify', '--print-certs', str(apk)], text=True, timeout=90)
        signers = re.findall(r'^Signer #\d+ certificate SHA-256 digest: ([a-f0-9]{64})$', result, re.M)
        expect(signers == [signer], 'Signer changed: manual review required')
        cert = apk_signer_cert(apk)
        expect(hashlib.sha256(cert).hexdigest() == signer, 'APK signer cert mismatch')
        return len(cert)


def diff(filename, new_text):
    old = (HERE/filename).read_text()
    return ''.join(difflib.unified_diff(old.splitlines(True), new_text.splitlines(True),
                                        'a/baseline/'+filename, 'b/baseline/'+filename))


def candidate(lock, src, new):
    old = lock[src]
    expect(src in TARGETS and old['ref'] != new['ref'], 'Not an update target')
    updated = copy.deepcopy(lock)
    updated[src].update(new)
    extra = ''
    if src == 'finasu':
        expect(version(new['tag']) > version(old['tag']), 'Not a newer release or tag moved')
        expect(new['uapi'] == old['uapi'], 'UAPI changed; review required')
        updated['finasu']['signer_size'] = verify_apk(new, old['signer_sha256'])
    elif src == 'oneplus':
        with tempfile.TemporaryDirectory() as temp:
            archive = Path(temp)/'kernel.tar.gz'
            fetch(f"https://codeload.github.com/{OP}/tar.gz/{new['ref']}", 512*2**20, archive)
            with archive.open('rb') as data:
                expect(data.read(2) == b'\x1f\x8b', 'Not a gzip archive')
                data.seek(0)
                updated[src]['sha256'] = hashlib.file_digest(data, 'sha256').hexdigest()
    elif new['blob'] != old['blob']:
        data = fetch(f"https://raw.githubusercontent.com/{FC}/{new['ref']}/patches/{PATCH}", 4*2**20)
        expect(blob(data) == new['blob'] and data.endswith(b'\n'), 'Fengchi blob mismatch')
        manifest = (HERE/'inputs.sha256').read_text()
        updated_manifest, n = re.subn(r'^[a-f0-9]{64}  fengchi-ace6\.patch$',
                                      hashlib.sha256(data).hexdigest()+'  '+PATCH, manifest, flags=re.M)
        expect(n == 1, 'Invalid patch manifest')
        extra = diff(PATCH, data.decode()) + diff('inputs.sha256', updated_manifest)
    return diff(LOCK, json.dumps(updated, indent=2)+'\n') + extra


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('mode', choices=['pins','finasu-pins','check']+['update-'+s for s in TARGETS])
    parser.add_argument('--out', type=Path)
    args = parser.parse_args()
    lock = json.loads((HERE/LOCK).read_text())
    validate(lock)
    if args.mode == 'pins':
        print(lock['oneplus']['ref'], lock['oneplus']['sha256'])
        return 0
    if args.mode == 'finasu-pins':
        f = lock['finasu']
        print(f['ref'], f['tag'], f['signer_sha256'], hex(f['signer_size']))
        return 0
    target = args.mode.removeprefix('update-')
    if target != 'check':
        expect(args.out and args.out.is_dir(), 'Specify --out EXISTING_DIRECTORY')
    print('### Ace 6 上游检查（只读）\n\n|来源|锁定|上游|状态|\n|---|---|---|---|')
    failed = False
    for src in SOURCES if target == 'check' else [target]:
        old = lock[src]
        try:
            new = latest(src)
            changed = old['ref'] != new['ref']
            if not changed:
                expect(old.items() >= new.items(), 'Release metadata changed at the pinned commit')
            repo = {'oneplus': OP, 'finasu': FS, 'fengchi': FC}.get(src)
            link = (f"https://github.com/{repo}/compare/{old['ref']}...{new['ref']}" if repo
                    else f"{ACK}/+log/{old['ref']}..{new['ref']}")
            status = '一致' if not changed else f'[查看差异]({link})'
            if changed and src == 'ack':
                status += ' · 仅供人工回移'
            if changed and src == 'fengchi' and old['blob'] == new['blob']:
                status += ' · 补丁未变'
            if src == 'finasu':
                status += f" · UAPI {old['uapi']} → {new['uapi']}"
            print(f"|{src}|{old.get('tag', old['ref'][:10])}|{new.get('tag', new['ref'][:10])}|{status}|")
            if changed and src == target:
                text = candidate(lock, src, new)
                subprocess.run(['git','apply','--check','--whitespace=nowarn','-'], cwd=HERE.parent,
                               input=text, text=True, check=True)
                with (args.out/f'update-{src}.patch').open('x') as f:
                    f.write(text)
                print('\n候选补丁已生成，尚未应用。审核后重新构建并核对三项检查。')
        except Exception as err:
            print(f'|{src}|{old["ref"][:10]}|未知|检查失败，查看日志|')
            print(src, type(err).__name__, str(err)[:200], file=sys.stderr)
            failed = True
    return int(failed)


if __name__ == '__main__':
    sys.exit(main())
