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
    mapped, deferred = set(), []
    with (HERE/'ack-map.tsv').open() as handle:
        for row in csv.DictReader(handle, delimiter='\t'):
            name = row['name']
            if row['change'] == 'dynamic-task-deferred':
                deferred.append(name)
                continue
            if row['count'] == '2':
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
    if not mapped <= stock or len(mapped) != 109 or deferred != ['vendor_data_pad']:
        raise ValueError('invalid mapping')
    require(r'^\s+trace_android_vh_mm_get_zone_mark\(', 'mm/vmscan.c')
    return dict(stage='source-only', candidate_symbols=len(mapped), deferred=deferred, flash_approved=False)


if __name__ == '__main__':
    print(json.dumps(coverage(Path(sys.argv[1])), indent=2))
