#!/usr/bin/env python3
"""Read-only tracking of reference-only upstream modules (no code is vendored).

Usage:
  python3 -B baseline/refs.py check
  python3 -B baseline/refs.py pins
  python3 -B baseline/refs.py update-<id> --out EXISTING_DIR

Reference upstreams are reviewed for ideas/parameters only; this script never
copies code or rewrites the repository. `update-<id>` only generates a candidate
lock patch after a release/branch change; review the upstream diff and decide
whether Kernel Center parameters need changes (see docs/ace6-kernel-lab/08-network-tuning.md).
"""
import argparse
import difflib
import json
import re
import subprocess
import sys
from pathlib import Path
from urllib.parse import quote

HERE = Path(__file__).resolve().parent
LOCK = 'refs.lock.json'
REQUIRED = ('id', 'name', 'repo', 'url', 'kind', 'license', 'tag', 'ref', 'branch', 'branch_head')


def api(repo, path):
    return json.loads(subprocess.check_output(
        ['gh', 'api', '--hostname', 'github.com', 'repos/' + repo + '/' + path], timeout=40))


def expect(test, msg):
    if not test:
        raise ValueError(msg)


def version(tag):
    expect(re.fullmatch(r'v\d+\.\d+\.\d+', tag), 'Only vX.Y.Z tags are tracked: ' + tag)
    return tuple(map(int, tag[1:].split('.')))


def load():
    lock = json.loads((HERE / LOCK).read_text())
    expect(lock.get('schema') == 1, 'Unsupported refs lock schema')
    refs = lock.get('references')
    expect(isinstance(refs, list) and refs, 'refs.lock.json has no references')
    ids = set()
    for item in refs:
        for key in REQUIRED:
            expect(item.get(key), f'{item.get("id", "?")}: missing {key}')
        expect(item['id'] not in ids, 'Duplicate reference id: ' + item['id'])
        ids.add(item['id'])
    return lock, refs


def latest(item):
    repo = item['repo']
    rel = api(repo, 'releases/latest')
    tag = rel['tag_name']
    expect(not rel.get('draft') and not rel.get('prerelease'), 'Latest release is not stable')
    ref = api(repo, 'commits/' + quote(tag, safe=''))['sha']
    branch = item.get('branch') or api(repo, '')['default_branch']
    head = api(repo, 'commits/' + quote(branch, safe=''))['sha']
    return tag, ref, branch, head


def diff(filename, new_text):
    old = (HERE / filename).read_text().splitlines(keepends=True)
    new = new_text.splitlines(keepends=True)
    return ''.join(difflib.unified_diff(old, new, fromfile='a/baseline/' + filename,
                                        tofile='b/baseline/' + filename))


def check(refs):
    print('### 参考模块上游检查（只读；不自动合入代码）\n')
    print('| 来源 | 锁定 | 上游 | 状态 |')
    print('|---|---|---|---|')
    failed = False
    for item in refs:
        repo = item['repo']
        try:
            tag, ref, branch, head = latest(item)
            notes = []
            if tag != item['tag'] or ref != item['ref']:
                notes.append(f'[release {item["tag"]} → {tag}](https://github.com/{repo}/compare/{item["ref"]}...{ref})')
            if head != item['branch_head']:
                notes.append(f'[{branch} 有新提交](https://github.com/{repo}/compare/{item["branch_head"]}...{head})')
            status = '一致' if not notes else (' · '.join(notes) + ' · 仅供人工评估')
            print(f"|{item['id']}|{item['tag']}/{item['ref'][:10]}|{tag}/{ref[:10]}|{status}|")
        except Exception as err:
            print(f"|{item['id']}|{item['tag']}|未知|检查失败：{type(err).__name__} {str(err)[:120]}|")
            failed = True
    print('\n参考模块仅用于参考思路/参数，未复制代码；更新后按 docs/ace6-kernel-lab/08-network-tuning.md 人工评估再改 Kernel Center。')
    return 1 if failed else 0


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('mode', choices=['check', 'pins'] + ['update-' + r['id'] for r in load()[1]])
    parser.add_argument('--out', type=Path)
    args = parser.parse_args()
    lock, refs = load()
    if args.mode == 'pins':
        for item in refs:
            print(item['id'], item['tag'], item['ref'], item['branch'], item['branch_head'])
        return 0
    if args.mode == 'check':
        return check(refs)
    target = args.mode.removeprefix('update-')
    expect(args.out and args.out.is_dir(), 'Specify --out EXISTING_DIRECTORY')
    item, = [r for r in refs if r['id'] == target]
    tag, ref, branch, head = latest(item)
    changed = (tag, ref, head) != (item['tag'], item['ref'], item['branch_head'])
    if not changed:
        print(f'{target}: 已是最新，无需更新')
        return 0
    expect(version(tag) >= version(item['tag']), 'Tag rollback rejected: ' + tag)
    updated = json.loads((HERE / LOCK).read_text())
    for entry in updated['references']:
        if entry['id'] == target:
            entry['tag'], entry['ref'] = tag, ref
            entry['branch'], entry['branch_head'] = branch, head
    text = diff(LOCK, json.dumps(updated, indent=2, ensure_ascii=False) + '\n')
    subprocess.run(['git', 'apply', '--check', '--whitespace=nowarn', '-'], cwd=HERE.parent,
                   input=text, text=True, check=True)
    (args.out / f'update-refs-{target}.patch').write_text(text)
    print(f'{target}: {item["tag"]} → {tag}；分支 {branch} {item["branch_head"][:10]} → {head[:10]}')
    print(f'请先审阅 https://github.com/{item["repo"]}/compare/{item["ref"]}...{ref} 与 release notes，'
          f'再决定是否更新 docs/ace6-kernel-lab/08-network-tuning.md 与 Kernel Center 参数。')
    print('候选补丁已生成，尚未应用。')
    return 0


if __name__ == '__main__':
    sys.exit(main())
