#!/usr/bin/env python3
"""Let CONFIG_FANOTIFY compile with SUSFS: fanotify_fdinfo must take 3 args
when SUSFS_SUS_MOUNT/SUS_KSTAT switch show_fdinfo to a 3-arg callback."""
import sys
from pathlib import Path

p = Path(sys.argv[1])
s = p.read_text()
old = 'static void fanotify_fdinfo(struct seq_file *m, struct fsnotify_mark *mark)\n{'
new = '''#if defined(CONFIG_KSU_SUSFS_SUS_MOUNT) || defined(CONFIG_KSU_SUSFS_SUS_KSTAT)
static void fanotify_fdinfo(struct seq_file *m, struct fsnotify_mark *mark, struct file *file)
#else
static void fanotify_fdinfo(struct seq_file *m, struct fsnotify_mark *mark)
#endif
{'''
if old not in s:
    raise SystemExit('fanotify_fdinfo definition not found; SUSFS layout changed?')
if 'fanotify_fdinfo(struct seq_file *m, struct fsnotify_mark *mark, struct file *file)' not in s:
    p.write_text(s.replace(old, new, 1))
print('patched', p, 'fanotify_fdinfo for SUSFS 3-arg callback')
