#!/system/bin/sh
# Restore opt-in runtime switches after boot. Never runs a kernel module.
MODDIR=${0%/*}
# FinaSU/KernelSU module extraction may leave bundled tools non-executable.
chmod 755 "$MODDIR/scripts/control.sh" "$MODDIR/scripts/veth-bridge.sh" "$MODDIR/scripts/mount-share.sh" 2>/dev/null || true
chmod 755 "$MODDIR/bin/nft" "$MODDIR/bin/nft.bin" "$MODDIR/lib/ld-musl-aarch64.so.1" 2>/dev/null || true
D=${ACE6_DATA:-/data/adb}
CONF=${ACE6_CONF:-$D/ace6_kernel_center.conf}
MARK=${ACE6_MARK:-$D/ace6_kernel_center.ntsync}
LOG=${ACE6_SERVICE_LOG:-$D/ace6_kernel_center.service.log}
log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG" 2>/dev/null; }

get_conf() {
    [ -f "$CONF" ] || return 0
    sed -n "s/^$1=//p" "$CONF" 2>/dev/null | tail -n 1
}

[ -f "$CONF" ] || exit 0

restore_control() {
    key=$1; shift
    [ "$(get_conf "$key")" = "on" ] || return 0
    out=$(sh "$MODDIR/scripts/control.sh" "$@" 2>&1)
    case "$out" in
        *STATUS=success*) log "restore $key: ok" ;;
        *) log "restore $key: FAILED: $(printf '%s' "$out" | tr '\n' ' ' | head -c 500)" ;;
    esac
}
# Only restore opt-in features; never write cubic/fq/pfifo_fast merely because config exists.
restore_control BBR bbr on "$(get_conf BBR_VERSION)"
restore_control CAKE cake on
restore_control IP_FWD ip_forward on

if [ "$(get_conf NTSYNC)" = "on" ]; then
    minor=$(awk '$2 == "ntsync" {print $1; exit}' /proc/misc 2>/dev/null)
    if [ -n "$minor" ] && [ ! -c /dev/ntsync ]; then
        if mknod /dev/ntsync c 10 "$minor" 2>/dev/null; then
            chmod 0666 /dev/ntsync 2>/dev/null || true
            : > "$MARK"
        fi
    elif [ -c /dev/ntsync ]; then
        chmod 0666 /dev/ntsync 2>/dev/null || true
    fi
fi

restore_memory_switch() {
    key=$1
    file=$2
    [ "$(get_conf "$key")" = "on" ] || return 0
    [ -w "$file" ] || return 0
    printf 'Y\n' > "$file" 2>/dev/null || true
}

restore_memory_switch DAMON_RECLAIM /sys/module/damon_reclaim/parameters/enabled
restore_memory_switch DAMON_LRU_SORT /sys/module/damon_lru_sort/parameters/enabled


if [ "$(get_conf NETPRIO)" = "on" ]; then
    sh "$MODDIR/scripts/control.sh" netprio on >/dev/null 2>&1 || true
fi
if [ "$(get_conf WEAKNET)" = "on" ]; then
    out=$(sh "$MODDIR/scripts/control.sh" weaknet on 2>&1)
    case "$out" in *STATUS=success*) log "restore WEAKNET: ok" ;; *) log "restore WEAKNET: FAILED: $(printf '%s' "$out" | tr '\n' ' ' | head -c 500)" ;; esac
fi

if [ "$(get_conf NFT_NAT)" = "on" ]; then
    out=$(sh "$MODDIR/scripts/control.sh" nft_nat on 2>&1)
    case "$out" in *STATUS=success*) log "restore NFT_NAT: ok" ;; *) log "restore NFT_NAT: FAILED: $(printf '%s' "$out" | tr '\n' ' ' | head -c 500)" ;; esac
fi
if [ "$(get_conf FWD_ON)" = "on" ]; then
    out=$(sh "$MODDIR/scripts/control.sh" nft_forward set "$(get_conf FWD_PROTO)" "$(get_conf FWD_PORT)" "$(get_conf FWD_TO_IP)" "$(get_conf FWD_TO_PORT)" 2>&1)
    case "$out" in *STATUS=success*) log "restore FWD: ok" ;; *) log "restore FWD: FAILED: $(printf '%s' "$out" | tr '\n' ' ' | head -c 500)" ;; esac
fi
for pair in "BINFMT_BOX64 box64" "BINFMT_QEMU_X86_64 qemu-x86_64"; do
    key=${pair% *}; kind=${pair#* }; pth=$(get_conf "$key")
    if [ -n "$pth" ]; then
        out=$(sh "$MODDIR/scripts/control.sh" binfmt register "$kind" "$pth" 2>&1)
        case "$out" in *BINFMT=*) log "restore binfmt $kind: ok" ;; *) log "restore binfmt $kind: FAILED" ;; esac
    fi
done
