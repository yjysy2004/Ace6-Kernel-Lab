"""Canonicalize pahole's base BTF before linking, never a finished kernel."""
import ctypes as c
from pathlib import Path
import subprocess
import sys
import tempfile

LIB = c.CDLL('libbpf.so.1')
PTR, U32 = c.c_void_p, c.c_uint32


def bind(name, result, *args):
    fn = getattr(LIB, name)
    fn.restype, fn.argtypes = result, args
    return fn


parse = bind('btf__new', PTR, c.c_char_p, U32)
error = bind('libbpf_get_error', c.c_long, PTR)
release = bind('btf__free', None, PTR)
count = bind('btf__type_cnt', U32, PTR)
dedup = bind('btf__dedup', c.c_int, PTR, PTR)
raw = bind('btf__raw_data', PTR, PTR, c.POINTER(U32))
type_at = bind('btf__type_by_id', c.POINTER(U32), PTR, U32)
name_at = bind('btf__name_by_offset', c.c_char_p, PTR, U32)
WATCH = b'seq_file file inode task_struct cgroup vm_area_struct path'.split()


def normalize(data):
    btf = parse(data, len(data))
    if not btf or error(btf):
        raise ValueError('invalid base BTF')
    try:
        before = count(btf)
        rc = dedup(btf, None)
        if rc:
            raise ValueError(f'libbpf dedup failed: {rc}')
        ids = {key: [] for key in WATCH}
        for i in range(1, count(btf)):
            t = type_at(btf, i)
            if (t[1] >> 24) & 31 == 4:  # BTF_KIND_STRUCT, not a forward declaration
                name = name_at(btf, t[0])
                if name in ids:
                    ids[name].append(i)
        if any(len(v) != 1 for v in ids.values()):
            raise ValueError(f'missing or ambiguous BTF structures: {ids}')
        size = U32()
        buf = raw(btf, c.byref(size))
        if not buf or not 0 < size.value <= len(data):
            raise ValueError('invalid serialized BTF size')
        print(f'BTF types: {before-1} -> {count(btf)-1}; {ids}')
        return c.string_at(buf, size.value)
    finally:
        release(btf)


def update(objcopy, image):
    if image != '.tmp_vmlinux.btf':
        raise ValueError('expected the pre-link scratch ELF')
    with tempfile.TemporaryDirectory(dir='.') as tmp:
        path = Path(tmp) / 'base.btf'
        section = f'.BTF={path}'
        subprocess.run([objcopy, '--dump-section', section, image, '/dev/null'], check=True)
        data = normalize(path.read_bytes())
        path.write_bytes(data)
        subprocess.run([objcopy, '--update-section', section, image], check=True)


if __name__ == '__main__':
    update(*sys.argv[1:])
