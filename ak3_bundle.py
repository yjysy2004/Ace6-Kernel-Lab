#!/usr/bin/env python3
"""Bundle kernel Image + root modules into a single boot-only AnyKernel3 ZIP.

Module ZIPs are extracted under modules/<module-id>/; the appended
install_bundled_modules hook copies them to /data/adb/modules_update when
flashed while Android is running (KernelSU/FinaSU manager) or to
/data/adb/modules in recovery.

FinaSU/KernelSU rejects AnyKernel3 zips that contain any module.prop entry, so
the bundled module.prop is stored as module.prop.bundled and restored by the
install hook after copying.
"""
import argparse
import hashlib
import json
import zipfile
from pathlib import Path

HOOK = r'''
# ---- bundled root modules (Kernel Center / ChargeKit) ----
install_bundled_modules() {
    target=
    [ -d "$AKHOME/modules" ] || return 0
    if [ ! -d /data/adb ]; then
        ui_print "[!] 未挂载 /data/adb：随包模块未安装，请重启后在 FinaSU 管理器手动安装"
        return 0
    fi
    booted=0
    [ "$(getprop sys.boot_completed 2>/dev/null)" = "1" ] && booted=1
    ps 2>/dev/null | grep -q zygote && booted=1
    if [ "$booted" = "1" ]; then target=/data/adb/modules_update; else target=/data/adb/modules; fi
    mkdir -p "$target" 2>/dev/null
    if [ ! -w "$target" ]; then
        ui_print "[!] $target 不可写：随包模块未安装"
        return 0
    fi
    for md in "$AKHOME"/modules/*; do
        [ -d "$md" ] || continue
        [ -f "$md/module.prop.bundled" ] || continue
        mid=$(basename "$md")
        rm -rf "$target/$mid" 2>/dev/null
        if cp -a "$md" "$target/$mid" 2>/dev/null; then
            mv -f "$target/$mid/module.prop.bundled" "$target/$mid/module.prop" 2>/dev/null
            chmod 644 "$target/$mid/module.prop" 2>/dev/null
            rm -f "$target/$mid/disable" "$target/$mid/remove" 2>/dev/null
            find "$target/$mid" -type f \( -name '*.sh' -o -path '*/bin/*' -o -name 'ld-musl-*' \) -exec chmod 755 {} + 2>/dev/null
            [ -f "$target/$mid/scripts/control.sh" ] && chmod 755 "$target/$mid/scripts/control.sh" 2>/dev/null
            [ -f "$target/$mid/bin/obk" ] && chmod 755 "$target/$mid/bin/obk" 2>/dev/null
            [ -d "$target/$mid/webroot" ] && chmod 644 "$target/$mid"/webroot/* 2>/dev/null
            if command -v chcon >/dev/null 2>&1; then chcon -R u:object_r:system_file:s0 "$target/$mid" 2>/dev/null || true; fi
            if command -v restorecon >/dev/null 2>&1; then restorecon -R "$target/$mid" >/dev/null 2>&1 || true; fi
            : > "$target/$mid/installed" 2>/dev/null
            ui_print "[i] 随包模块已安装: $mid -> $target/$mid"
        else
            ui_print "[!] 随包模块写入失败: $mid"
        fi
    done
    ui_print "[i] 随内核附带模块已写入；重启后由 FinaSU/KernelSU 加载"
}
install_bundled_modules
'''


def digest(data):
    return hashlib.sha256(data).hexdigest()


def module_id(zf):
    try:
        prop = zf.read('module.prop').decode('utf-8')
    except KeyError:
        raise SystemExit('module zip has no module.prop')
    for line in prop.splitlines():
        if line.startswith('id='):
            value = line.split('=', 1)[1].strip()
            if value:
                return value
    raise SystemExit('module.prop has no id=')


def build(template_path, image, zip_name, anykernel, readme, buildinfo, module_zips, out_dir):
    template = Path(template_path)
    out = Path(out_dir)
    out.mkdir(parents=True, exist_ok=True)
    zip_path = out / zip_name
    image_sha = digest(image)
    text = anykernel if (not module_zips or 'install_bundled_modules' in anykernel) else anykernel.rstrip('\n') + '\n' + HOOK
    replacements = {
        'Image': image,
        'image.sha256': f'{image_sha}  Image\n'.encode(),
        'anykernel.sh': text.encode('utf-8'),
        'README-刷机须知.txt': readme.encode('utf-8'),
        'build-info.txt': buildinfo.encode('utf-8'),
    }
    module_entries = []
    for mz in module_zips:
        with zipfile.ZipFile(mz) as z:
            mid = module_id(z)
            for info in z.infolist():
                name = info.filename
                if not name or name.endswith('/'):
                    continue
                if name.startswith('META-INF/') or name == 'module.prop.bak':
                    continue
                mode = (info.external_attr >> 16) & 0o777
                bundled_name = name[:-len('module.prop')] + 'module.prop.bundled' if name.endswith('module.prop') else name
                module_entries.append((f'modules/{mid}/{bundled_name}', z.read(info), mode or 0o644))
    if module_zips and not module_entries:
        raise SystemExit('no module files to bundle')
    with zipfile.ZipFile(template) as zin, zipfile.ZipFile(zip_path, 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as zout:
        for info in zin.infolist():
            data = replacements.get(info.filename)
            if data is None:
                data = zin.read(info.filename)
            ni = zipfile.ZipInfo(info.filename, info.date_time)
            ni.external_attr = info.external_attr
            ni.compress_type = info.compress_type
            zout.writestr(ni, data)
        for arc, data, mode in module_entries:
            zi = zipfile.ZipInfo(arc, (2026, 12, 30, 0, 0, 0))
            zi.external_attr = (0o100000 | (mode & 0o777)) << 16
            zi.compress_type = zipfile.ZIP_DEFLATED
            zout.writestr(zi, data)
    with zipfile.ZipFile(zip_path) as z:
        assert z.testzip() is None
        assert z.read('Image') == image
        assert z.read('image.sha256').split()[0].decode() == image_sha
        names = z.namelist()
        assert ('install_bundled_modules' in z.read('anykernel.sh').decode('utf-8')) if module_zips else ('install_bundled_modules' not in z.read('anykernel.sh').decode('utf-8'))
        assert any(n.startswith('modules/') for n in names) if module_zips else not any(n.startswith('modules/ace6_') for n in names)
        assert not any(n == 'module.prop' or n.endswith('/module.prop') for n in names), 'FinaSU rejects zips containing module.prop'
    result = {
        'zip': str(zip_path),
        'sha256': digest(zip_path.read_bytes()),
        'image_sha256': image_sha,
        'size': zip_path.stat().st_size,
        'modules': sorted({n.split('/')[1] for n in names if n.startswith('modules/') and n.endswith('/module.prop.bundled')}),
    }
    (out / (zip_name + '.sha256')).write_text(f"{result['sha256']}  {zip_name}\n")
    return result


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--template', required=True, type=Path)
    ap.add_argument('--image', required=True, type=Path)
    ap.add_argument('--zip-name', required=True)
    ap.add_argument('--anykernel', required=True, type=Path)
    ap.add_argument('--readme', required=True, type=Path)
    ap.add_argument('--build-info', required=True, type=Path)
    ap.add_argument('--module-zip', action='append', default=[], type=Path)
    ap.add_argument('--out', required=True, type=Path)
    args = ap.parse_args()
    result = build(args.template, args.image.read_bytes(), args.zip_name,
                   args.anykernel.read_text(encoding='utf-8'),
                   args.readme.read_text(encoding='utf-8'),
                   args.build_info.read_text(encoding='utf-8'),
                   args.module_zip, args.out)
    print(json.dumps(result, ensure_ascii=False, indent=2))


if __name__ == '__main__':
    main()
