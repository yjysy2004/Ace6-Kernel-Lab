#!/system/bin/sh
# Restore opt-in runtime switches after boot. Never runs a kernel module.
MODDIR=${0%/*}
# FinaSU/KernelSU module extraction may leave bundled tools non-executable.
chmod 755 "$MODDIR/scripts/control.sh" "$MODDIR/scripts/veth-bridge.sh" "$MODDIR/scripts/mount-share.sh" 2>/dev/null || true
chmod 755 "$MODDIR/bin/nft" "$MODDIR/bin/nft.bin" "$MODDIR/lib/ld-musl-aarch64.so.1" 2>/dev/null || true
CONF=/data/adb/ace6_kernel_center.conf
MARK=/data/adb/ace6_kernel_center.ntsync

get_conf() {
    [ -f "$CONF" ] || return 0
    sed -n "s/^$1=//p" "$CONF" 2>/dev/null | tail -n 1
}

[ -f "$CONF" ] || exit 0

if [ "$(get_conf BBR)" = "on" ]; then
    ver="$(get_conf BBR_VERSION)"
    avail="$(cat /proc/sys/net/ipv4/tcp_available_congestion_control 2>/dev/null)"
    case "$ver" in
        bbr|bbr3) ;;
        *) case " $avail " in *" bbr3 "*) ver=bbr3 ;; *) ver=bbr ;; esac ;;
    esac
    case " $avail " in
        *" $ver "*) ;;
        *) ver=bbr ;;
    esac
    echo "$ver" > /proc/sys/net/ipv4/tcp_congestion_control 2>/dev/null || true
    echo fq > /proc/sys/net/core/default_qdisc 2>/dev/null || true
elif [ "$(get_conf BBR)" = "off" ]; then
    echo cubic > /proc/sys/net/ipv4/tcp_congestion_control 2>/dev/null || true
    echo pfifo_fast > /proc/sys/net/core/default_qdisc 2>/dev/null || true
fi

if [ "$(get_conf CAKE)" = "on" ]; then
    echo cake > /proc/sys/net/core/default_qdisc 2>/dev/null || true
fi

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
    sh "$MODDIR/scripts/control.sh" weaknet on >/dev/null 2>&1 || true
fi
