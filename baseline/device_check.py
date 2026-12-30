#!/usr/bin/env python3
"""Read-only snapshots. Does not change settings or load, unload or open devices."""
import argparse
import json
import os
from pathlib import Path
import time


def read(path):
    try:
        return Path(path).read_text().strip()
    except OSError:
        return None


def number(path):
    try:
        return int(read(path))
    except (TypeError, ValueError):
        return None


def snapshot():
    battery = '/sys/class/power_supply/battery/'
    modules = read('/proc/modules')
    fs = read('/proc/filesystems')
    misc = read('/proc/misc')
    boot = read('/proc/stat') or ''
    return {
        'release': os.uname().release,
        'boot_epoch': next((int(l.split()[1]) for l in boot.splitlines() if l.startswith('btime ')), None),
        'uptime': time.clock_gettime(time.CLOCK_BOOTTIME),
        'status': read(battery+'status'),
        'charge_uah': number(battery+'charge_counter'),
        'temp_deci_c': number(battery+'temp'),
        'capacity_pct': number(battery+'capacity'),
        'suspends': number('/sys/power/suspend_stats/success'),
        'suspend_failures': number('/sys/power/suspend_stats/fail'),
        'modules_seen': None if modules is None else sorted({l.split()[0] for l in modules.splitlines()} &
                        {'kernelsu','droidspaces_core','ntsync','sched_walt','adios'}),
        'filesystems': None if fs is None else sorted({l.split()[-1] for l in fs.splitlines()} &
                       {'mqueue','devtmpfs','lkm4ctr','ntfs3','squashfs','cifs','smb3','overlay'}),
        'ntsync_registered': None if misc is None else any(l.split()[-1] == 'ntsync' for l in misc.splitlines()),
        'ntsync_node_visible': Path('/dev/ntsync').exists(),
        'scheduler': read('/sys/block/sda/queue/scheduler'),
        'zram': read('/sys/block/zram0/comp_algorithm'),
        'tcp': read('/proc/sys/net/ipv4/tcp_congestion_control'),
        'flash_approved': False,
    }


def compare(start, end):
    for field in ('release', 'boot_epoch'):
        if not start.get(field) or start[field] != end.get(field):
            raise ValueError('Missing or different kernel/boot: '+field)
    if any(s.get('status') != 'Discharging' for s in (start, end)):
        raise ValueError('Only compare unplugged samples')
    elapsed = end['uptime'] - start['uptime']
    if elapsed < 1800:
        raise ValueError('Sample at least 30 minutes; use 2+ hours for idle')
    if any(not s.get('charge_uah') or s['charge_uah'] < 0 for s in (start, end)):
        raise ValueError('No usable charge counter')
    used = start['charge_uah'] - end['charge_uah']
    if used <= 0:
        raise ValueError('Charge did not decrease; check power and gauge resolution')
    return dict(seconds=round(elapsed), gauge_delta_mah=round(used/1000, 3),
                gauge_average_ma=round(3.6*used/elapsed, 2),
                temperature_deci_c=[start['temp_deci_c'], end['temp_deci_c']],
                note='Gauge estimate only. Keep workload, ambient temperature, radio and display matched.')


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('samples', nargs='*', type=Path)
    a = parser.parse_args()
    if len(a.samples) not in (0,2):
        parser.error('Use no arguments for a snapshot or two JSON files for the interval')
    result = compare(*(json.loads(p.read_text()) for p in a.samples)) if a.samples else snapshot()
    print(json.dumps(result, indent=2))
