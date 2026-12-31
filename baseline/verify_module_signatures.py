#!/usr/bin/env python3
"""Verify Linux kernel module PKCS#7 signatures against a PEM certificate.

Usage:
  verify_module_signatures.py --cert plq110-stock.pem --modules-dir DIR
  verify_module_signatures.py --self-test

A module is content | PKCS#7 signature | 12-byte module_signature | marker.
This is a capability check; the build only has the certificate blob unless
vendor .ko files are supplied explicitly.
"""
import argparse
import os
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

MARKER = b'~Module signature appended~\n'
SIG_STRUCT = 12


def split_signed_module(data):
    if not data.endswith(MARKER):
        raise ValueError('missing module signature marker')
    body = data[:-len(MARKER)]
    if len(body) <= SIG_STRUCT:
        raise ValueError('module too short')
    msig = body[-SIG_STRUCT:]
    sig_len = struct.unpack('>I', msig[8:12])[0]
    if sig_len == 0 or sig_len > len(body) - SIG_STRUCT:
        raise ValueError('bad signature length')
    sig = body[-SIG_STRUCT - sig_len:-SIG_STRUCT]
    content = body[:-SIG_STRUCT - sig_len]
    return content, sig


def verify_bytes(content, sig, cert):
    with tempfile.TemporaryDirectory() as d:
        cf = Path(d) / 'content'; sf = Path(d) / 'sig'
        cf.write_bytes(content); sf.write_bytes(sig)
        r = subprocess.run([
            'openssl', 'cms', '-verify', '-binary', '-inform', 'DER',
            '-in', str(sf), '-content', str(cf), '-certfile', str(cert),
            '-nointern', '-noverify', '-out', os.devnull,
        ], capture_output=True, text=True)
        return r.returncode == 0, (r.stderr or r.stdout).strip()


def self_test():
    with tempfile.TemporaryDirectory() as d:
        d = Path(d); key = d / 'key.pem'; cert = d / 'cert.pem'
        subprocess.run(['openssl', 'req', '-x509', '-newkey', 'rsa:2048', '-nodes',
                        '-keyout', str(key), '-out', str(cert), '-subj', '/CN=ace6-test',
                        '-days', '1'], check=True, capture_output=True)
        content = b'fake-kernel-module-content\n'
        cf = d / 'module.ko'; sigf = d / 'sig.der'
        cf.write_bytes(content)
        subprocess.run(['openssl', 'cms', '-sign', '-binary', '-in', str(cf),
                        '-signer', str(cert), '-inkey', str(key), '-outform', 'DER',
                        '-out', str(sigf), '-md', 'sha256', '-noattr'],
                       check=True, capture_output=True)
        sig = sigf.read_bytes()
        msig = b'\0' * 8 + struct.pack('>I', len(sig))
        signed = content + sig + msig + MARKER
        c2, s2 = split_signed_module(signed)
        ok, err = verify_bytes(c2, s2, cert)
        if not ok:
            raise SystemExit('self-test failed: ' + err)
        bad, _ = verify_bytes(c2 + b'x', s2, cert)
        if bad:
            raise SystemExit('self-test failed: tampered content accepted')
        print('module signature verifier self-test: OK')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--cert', type=Path, default=Path(__file__).resolve().parent / 'plq110-stock.pem')
    ap.add_argument('--modules-dir', type=Path)
    ap.add_argument('--self-test', action='store_true')
    args = ap.parse_args()
    if args.self_test:
        self_test(); return 0
    if not args.modules_dir or not args.modules_dir.is_dir():
        print('module signatures: not_performed (no --modules-dir supplied)', file=sys.stderr)
        return 3
    modules = sorted(args.modules_dir.rglob('*.ko'))
    if not modules:
        print('module signatures: not_performed (no .ko found)', file=sys.stderr); return 3
    bad = 0
    for m in modules:
        try:
            c, s = split_signed_module(m.read_bytes())
            ok, err = verify_bytes(c, s, args.cert)
        except Exception as e:
            ok, err = False, str(e)
        print(('OK   ' if ok else 'FAIL ') + str(m) + ('' if ok else ': ' + err))
        bad += 0 if ok else 1
    print(f'module signatures: {len(modules) - bad}/{len(modules)} verified')
    return 0 if bad == 0 else 1


if __name__ == '__main__':
    raise SystemExit(main())
