#!/system/bin/sh
# Ace6 Kernel Center - mount helper for compiled filesystems (manual CLI).
# Tested commands must be run from root shell; SELinux/ROM may reject some mounts.
set -u
PATH=/system/bin:/system/xbin:/vendor/bin:$PATH
export PATH

die() { echo "mount-share: $*" >&2; exit 1; }
usage() {
    cat <<'USAGE'
用法:
  mount-share.sh smb <//host/share> <挂载点> [用户名]        # 密码放环境变量 SMB_PASS；可选 SMB_VERS=3.0
  mount-share.sh nfs <host:/path> <挂载点> [选项]           # 默认 vers=3,ro,nolock；可用 NFS_OPTS 覆盖
  mount-share.sh iso <image.iso> <挂载点>                   # 只读；使用 losetup + iso9660
  mount-share.sh fs <btrfs|xfs|ext4|exfat|ntfs3> <设备> <挂载点> [选项]  # 默认 ro
  mount-share.sh umount <挂载点>
  mount-share.sh list                                       # 列出 /proc/mounts 中常见网络/镜像挂载
示例:
  SMB_PASS='pw' sh mount-share.sh smb //192.168.1.10/share /mnt/ace6/nas user
  sh mount-share.sh nfs 192.168.1.10:/volume1/share /mnt/ace6/nas
  sh mount-share.sh iso /sdcard/test.iso /mnt/ace6/iso
提示: 挂载点会 mkdir -p；失败请先看 SELinux/内核日志（dmesg）。Android 没有图形挂载界面，
也可用 MiXplorer / Solid Explorer / Termux 等工具；本脚本只依赖系统 mount/losetup。
USAGE
}

cmd=${1:-help}; shift 2>/dev/null || true
case "$cmd" in
    smb)
        src=${1:-}; dst=${2:-}; user=${3:-}
        [ -n "$src" ] && [ -n "$dst" ] || die "用法: mount-share.sh smb <//host/share> <挂载点> [用户名]"
        exist=$(awk -v d="$dst" '$2 == d {print 1}' /proc/mounts 2>/dev/null)
        [ -z "$exist" ] || die "$dst 已挂载"
        mkdir -p "$dst" || die "无法创建挂载点 $dst"
        opts="vers=${SMB_VERS:-3.0},iocharset=utf8,file_mode=0777,dir_mode=0777"
        if [ -n "$user" ]; then
            [ -n "${SMB_PASS:-}" ] || die "需要 SMB_PASS 环境变量（密码不要写在命令行）"
            opts="$opts,username=$user,password=${SMB_PASS}"
        fi
        mount -t cifs "$src" "$dst" -o "$opts" || die "cifs 挂载失败（看 dmesg/SELinux）"
        echo "已挂载 SMB: $src -> $dst"
        ;;
    nfs)
        src=${1:-}; dst=${2:-}; opts=${3:-${NFS_OPTS:-vers=3,ro,nolock}}
        [ -n "$src" ] && [ -n "$dst" ] || die "用法: mount-share.sh nfs <host:/path> <挂载点> [选项]"
        mkdir -p "$dst" || die "无法创建挂载点 $dst"
        mount -t nfs -o "$opts" "$src" "$dst" || die "nfs 挂载失败（看 dmesg/SELinux）"
        echo "已挂载 NFS: $src -> $dst"
        ;;
    iso)
        src=${1:-}; dst=${2:-}
        [ -n "$src" ] && [ -n "$dst" ] || die "用法: mount-share.sh iso <image.iso> <挂载点>"
        [ -f "$src" ] || die "找不到镜像 $src"
        mkdir -p "$dst" || die "无法创建挂载点 $dst"
        command -v losetup >/dev/null 2>&1 || die "缺少 losetup"
        loop=$(losetup -f 2>/dev/null) || die "没有空闲 loop 设备"
        losetup "$loop" "$src" || die "losetup 失败"
        if ! mount -t iso9660 -o ro "$loop" "$dst"; then
            losetup -d "$loop" 2>/dev/null; die "iso9660 挂载失败"
        fi
        echo "已挂载 ISO: $src ($loop) -> $dst"
        ;;
    fs)
        type=${1:-}; dev=${2:-}; dst=${3:-}; opts=${4:-ro}
        case "$type" in btrfs|xfs|ext4|exfat|ntfs3) ;; *) die "fs 类型只支持 btrfs|xfs|ext4|exfat|ntfs3" ;; esac
        [ -n "$dev" ] && [ -n "$dst" ] || die "用法: mount-share.sh fs <类型> <设备> <挂载点> [选项]"
        mkdir -p "$dst" || die "无法创建挂载点 $dst"
        mount -t "$type" -o "$opts" "$dev" "$dst" || die "$type 挂载失败（看 dmesg/SELinux）"
        echo "已挂载 $type: $dev -> $dst（$opts）"
        ;;
    umount)
        dst=${1:-}; [ -n "$dst" ] || die "用法: mount-share.sh umount <挂载点>"
        umount "$dst" || die "卸载失败（是否占用？）"
        echo "已卸载 $dst"
        ;;
    list)
        awk '$3 ~ /^(cifs|nfs|nfs4|iso9660|udf|btrfs|xfs|ntfs3|exfat|f2fs|ext4|squashfs)$/ {print $1 " -> " $2 " (" $3 ")"}' /proc/mounts 2>/dev/null
        ;;
    help|-h|--help) usage ;;
    *) usage; exit 2 ;;
esac
