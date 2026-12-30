#!/usr/bin/env python3
"""Source coverage, not a claim about linked symbols or ABI compatibility."""
import csv
import json
import re
import sys
from functools import lru_cache
from pathlib import Path

HERE = Path(__file__).resolve().parent


def coverage(root):
    @lru_cache(None)
    def source(location):
        path = location.split(':')[0]
        return (root / path).read_text()

    def require(pattern, location, count=1):
        found = len(re.findall(pattern, source(location), re.M))
        if found != count:
            raise ValueError(f'{location}: {pattern}, expected {count}, got {found}')

    stock = {s.split('\t')[0] for s in (HERE/'stock-exports.tsv').read_text().splitlines()}
    mapped = set()
    with (HERE/'ack-map.tsv').open() as handle:
        for row in csv.DictReader(handle, delimiter='\t'):
            name = row['name']
            if name == 'vendor_data_pad':
                decl = r'u64 vendor_data_pad\[CONFIG_GKI_TASK_STRUCT_VENDOR_SIZE_MAX / sizeof\(u64\)\];$'
                require('^extern ' + decl, row['declaration'])
                require('^' + decl, row['implementation'])
                require(r'^EXPORT_SYMBOL_GPL\(vendor_data_pad\);', row['export'])
                require(r'if \(p == &init_task\)\s+return &vendor_data_pad\[0\];\s+return p \+ 1;', row['declaration'])
                require(r'^\s+setup_arch_task_struct_size\(\);\s+#endif\s+early_security_init\(\);\s+setup_arch\(', 'init/main.c')
                require(r'^early_param\("android_arch_task_struct_size", task_struct_vendor_size_setup\);', 'init/main.c')
                require(r'kmem_cache_create_usercopy\("task_struct",\s+arch_task_struct_size,', 'kernel/fork.c')
                require(r'android_init_dynamic_vendor_data\(tsk\);\s+trace_android_vh_dup_task_struct\(tsk, orig\);', 'kernel/fork.c')
                require(r'ANDROID_KABI_USE\(1, struct task_dma_buf_info \*dmabuf_info\);\s+ANDROID_KABI_RESERVE\(2\);\s+ANDROID_KABI_RESERVE\(3\);', 'include/linux/sched.h')
                mapped.add(name)
            elif row['count'] == '2':
                require(r'^DECLARE_(?:RESTRICTED_)?HOOK\(' + name + ',', row['declaration'])
                require(r'^EXPORT_TRACEPOINT_SYMBOL_GPL\(' + name + r'\);', row['export'])
                paths = [s.split(':')[0] for s in row['implementation'].split(';')]
                if name == 'android_vh_mm_customize_longterm_pinnable':
                    require(r'^\s+_trace_' + name + r'\(', 'include/linux/mm.h')
                    paths = ['mm/gup.c']
                for path in set(paths):
                    require(r'^\s+trace_' + name + r'\(', path, paths.count(path))
                mapped.update(('__tracepoint_'+name, '__traceiter_'+name))
            else:
                require(r'^EXPORT_SYMBOL(?:_GPL)?\(' + name + r'\);', row['export'])
                require(r'^(?:unsigned long|struct mem_cgroup \*|void|bool) *' + name + r'\(', row['implementation'])
                mapped.add(name)
    if not mapped <= stock or len(mapped) != 110 or 'vendor_data_pad' not in mapped:
        raise ValueError('invalid mapping')
    require(r'^\s+trace_android_vh_mm_get_zone_mark\(', 'mm/vmscan.c')
    return dict(stage='source-only', candidate_symbols=len(mapped), deferred=[], flash_approved=False)


if __name__ == '__main__':
    print(json.dumps(coverage(Path(sys.argv[1])), indent=2))
