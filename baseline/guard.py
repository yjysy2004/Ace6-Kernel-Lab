#!/usr/bin/env python3
"""Bound Make's process group on phones; never changes device policy."""
import os, shutil, signal, subprocess, sys
from pathlib import Path
base=Path('/sys/class/power_supply/battery')
mobile=base.exists() or Path('/storage/emulated/0').is_dir()

def check(first=False):
    free=shutil.disk_usage(os.environ['WORK']).free//1048576
    if free < 2600: raise SystemExit('Build stopped: less than 2600 MiB available')
    if mobile:
        temp=int((base/'temp').read_text())
        capacity=int((base/'capacity').read_text())
        if not 0 < temp < (375 if first else 395) or capacity < 35:
            raise SystemExit(f'Build blocked: {temp/10:.1f} C, battery {capacity}%. Resume manually after cooling.')

if __name__=='__main__':
    check(first=True)
    if sys.argv[1:]==['--check']: sys.exit(0)
    if not mobile: os.execvp(sys.argv[1], sys.argv[1:])
    def stop(*args): raise SystemExit(130)
    signal.signal(signal.SIGTERM, stop)
    job=subprocess.Popen(sys.argv[1:],start_new_session=True)
    try:
        while True:
            try: code=job.wait(timeout=8); break
            except subprocess.TimeoutExpired: check()
    finally:
        if job.poll() is None:
            os.killpg(job.pid,signal.SIGTERM)
            try: job.wait(timeout=10)
            except subprocess.TimeoutExpired:
                os.killpg(job.pid,signal.SIGKILL); job.wait()
    sys.exit(code)
