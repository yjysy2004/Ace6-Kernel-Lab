#!/usr/bin/env python3
"""PLQ110 stock GKI policy: keep symbol trimming separate from module access."""
import argparse
import hashlib
import json
from pathlib import Path
import ssl

from features import embedded, parse

HERE = Path(__file__).resolve().parent
CERT = 'plq110-stock.pem'


def table(names):
    width = max(map(len, names)) + 1
    return b''.join(n.encode('ascii').ljust(width, b'\0') for n in sorted(names))


def policy():
    spec = json.loads((HERE / 'plq110-kmi.json').read_text())
    cert = ssl.PEM_cert_to_DER_cert((HERE / CERT).read_text())
    stock = {line.split('\t')[0] for line in (HERE / 'stock-exports.tsv').read_text().splitlines()}
    allowed = (stock - set(spec['access_remove'])) | set(spec['access_add'])
    protected = set(spec['protected'])
    for key, blob in [('cert', cert), ('access', table(allowed)), ('protected', table(protected))]:
        if hashlib.sha256(blob).hexdigest() != spec[key + '_sha256']:
            raise ValueError('stock policy mismatch: ' + key)
    if (len(stock), len(allowed), len(protected)) != (9116, 9312, 509):
        raise ValueError('unexpected PLQ110 table size')
    return cert, allowed, protected


def prepare(out):
    _, allowed, protected = policy()
    for filename, names in [('plq110-access.raw', allowed), ('plq110-protected.raw', protected)]:
        data = ''.join(s + '\n' for s in sorted(names))
        path = out / filename
        if path.exists():
            if path.read_text() != data:
                raise ValueError(f'stale KMI input {path}; use a fresh WORK')
        else:
            path.write_text(data)
    cert = out / CERT
    if not cert.exists():
        cert.write_bytes((HERE / CERT).read_bytes())
    if cert.read_bytes() != (HERE / CERT).read_bytes():
        raise ValueError('unexpected certificate in build directory')


def audit(raw):
    cert, allowed, protected = policy()
    cfg = parse(embedded(raw))
    required = dict(MODULE_SIG='y', MODULE_SIG_PROTECT='y', MODVERSIONS='y',
                    SYSTEM_TRUSTED_KEYRING='y', RFKILL='m')
    rfkill = {n for n in protected if n.startswith('rfkill_')}
    vendor = {line.split('\t')[0] for name in ('vendor-required.tsv', 'vendor-boot.tsv')
              for line in (HERE / name).read_text().splitlines()}
    access_ok = table(allowed) in raw
    protected_ok = table(protected) in raw
    checks = dict(stock_module_certificate=cert in raw,
                  access_table=access_ok, protected_table=protected_ok,
                  rfkill_policy=access_ok and protected_ok and len(rfkill) == 15 and rfkill <= allowed,
                  vendor_access=access_ok and len(vendor) == 3272 and vendor <= allowed,
                  config=all(cfg.get(k) == v for k, v in required.items()))
    return dict(checks=checks, policy_match=all(checks.values()), vendor_symbols=len(vendor),
                protected_module_access=len(allowed & protected),
                module_signatures_verified=False, signature_verification='not_performed',
                policy_scope='certificate blob/access/protected/rfkill/vendor/config only; module signatures not cryptographically verified',
                flash_approved=False)


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('mode', choices=('prepare', 'audit'))
    parser.add_argument('path', type=Path)
    args = parser.parse_args()
    if args.mode == 'prepare':
        prepare(args.path)
    else:
        result = audit(args.path.read_bytes())
        print(json.dumps(result, indent=2))
        raise SystemExit(0 if result['policy_match'] else 1)
