"""Offline PLQ110 rfkill signature and cfg80211 import check. Never loads modules."""
import argparse
import io
import json
import os
from pathlib import Path
import struct
import subprocess

from elftools.elf.elffile import ELFFile
from gki_policy import CERT, HERE, policy
from module_audit import versions


def verify_signed(raw):
    marker = b'~Module signature appended~\n'
    end = len(raw) - len(marker) - 12
    if not raw.endswith(marker) or end <= 0:
        raise ValueError('missing module signature')
    kind, size = struct.unpack_from('>2xB5xI', raw, end)
    if kind != 2 or not 0 < size < end:
        raise ValueError('invalid module signature trailer')
    # Exclude embedded signer certificates: only the pinned stock public key can verify.
    with os.fdopen(os.memfd_create('module-body'), 'wb') as body:
        body.write(raw[:end-size])
        body.flush()
        subprocess.run(['openssl', 'cms', '-verify', '-binary', '-inform', 'DER',
                        '-nointern', '-certfile', HERE / CERT, '-noverify',
                        '-content', f'/proc/self/fd/{body.fileno()}', '-out', os.devnull],
                       input=raw[end-size:end], pass_fds=(body.fileno(),), check=True)


def check(provider, consumer):
    _, access, protected = policy()
    name, _, imports = versions(provider)
    client, _, needs = versions(consumer)
    if (name, client) != ('rfkill', 'cfg80211'):
        raise ValueError('expected uncompressed rfkill.ko and cfg80211.ko')
    verify_signed(provider)
    elf = ELFFile(io.BytesIO(provider))
    exports = {s.name[len('__ksymtab_'):] for s in elf.get_section_by_name('.symtab').iter_symbols()
               if s.name.startswith('__ksymtab_rfkill_')}
    required = {s for s in needs if s.startswith('rfkill_')}
    if not required or not required <= exports & access & protected:
        raise ValueError(f'unresolved or unauthorized rfkill imports: {required - (exports & access & protected)}')
    stock = {k: int(v, 16) for k, v, *_ in (line.split('\t') for line in
             (HERE / 'stock-exports.tsv').read_text().splitlines())}
    if not imports or any(stock[k] != v for k, v in imports.items() if k in stock):
        raise ValueError('missing rfkill version data or incompatible base CRC')
    return dict(stock_rfkill_signature=True, cfg80211_rfkill_imports=sorted(required),
                base_crcs_checked=len(stock.keys() & imports.keys()),
                other_module_imports=sorted(imports.keys() - stock.keys()), flash_approved=False)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('rfkill', type=Path)
    parser.add_argument('cfg80211', type=Path)
    args = parser.parse_args()
    print(json.dumps(check(args.rfkill.read_bytes(), args.cfg80211.read_bytes()), indent=2))
