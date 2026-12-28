#!/system/bin/sh
# Restore the two opt-in runtime switches after boot. Never runs a kernel module.
CONF=/data/adb/ace6_kernel_center.conf
MARK=/data/adb/ace6_kernel_center.ntsync

get_conf() {
    [ -f "$CONF" ] || return 0
    sed -n "s/^$1=//p" "$CONF" 2>/dev/null | tail -n 1
}

[ -f "$CONF" ] || exit 0

if [ "$(get_conf BBR)" = "on" ]; then
    echo bbr > /proc/sys/net/ipv4/tcp_congestion_control 2>/dev/null || true
    echo fq > /proc/sys/net/core/default_qdisc 2>/dev/null || true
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
