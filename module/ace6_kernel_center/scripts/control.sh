#!/system/bin/sh
# Fixed-action control helper for the Ace6 Kernel Center WebUI.
CONF=/data/adb/ace6_kernel_center.conf
MARK=/data/adb/ace6_kernel_center.ntsync

get_conf() {
    [ -f "$CONF" ] || return 0
    sed -n "s/^$1=//p" "$CONF" 2>/dev/null | tail -n 1
}

set_conf() {
    key=$1
    value=$2
    if [ -f "$CONF" ] && grep -q "^$key=" "$CONF" 2>/dev/null; then
        sed -i "s/^$key=.*/$key=$value/" "$CONF"
    else
        printf '%s=%s\n' "$key" "$value" >> "$CONF"
    fi
}

metrics() {
    awk '{print "UPTIME_SEC=" int($1)}' /proc/uptime 2>/dev/null
    awk '/^(MemAvailable|SwapTotal|SwapFree):/ {print toupper(substr($1,1,length($1)-1)) "=" int($2/1024)}' /proc/meminfo 2>/dev/null
    awk '$1=="some" {print "PRESSURE=" $2 " " $3 " " $4}' /proc/pressure/memory 2>/dev/null
    awk '$1=="oom_kill" {print "OOM_KILLS=" $2}' /proc/vmstat 2>/dev/null
    awk '/^cpu / {print "CPU_TICKS=" $2+$3+$4+$5+$6+$7+$8+$9; print "IDLE_TICKS=" $5+$6; exit}' /proc/stat 2>/dev/null
    printf 'SAMPLE_END=yes\n'
}

snapshot() {
    metrics
    printf 'ACTIVE_LSM=%s\n' "$(cat /sys/kernel/security/lsm 2>/dev/null)"
    printf 'BTF_BYTES=%s\n' "$(stat -c %s /sys/kernel/btf/vmlinux 2>/dev/null)"
    printf 'FILESYSTEMS=%s\n' "$(awk '{printf "%s ", $NF}' /proc/filesystems 2>/dev/null)"
    printf 'LOADED=%s\n' "$(awk '{printf "%s ", $1}' /proc/modules 2>/dev/null)"
    printf 'TCP_AVAILABLE=%s\n' "$(cat /proc/sys/net/ipv4/tcp_available_congestion_control 2>/dev/null)"
    if [ -r /proc/config.gz ] && zcat /proc/config.gz 2>/dev/null; then
        printf '\nIKCFG_DONE=yes\n'
    fi
    printf 'SNAPSHOT_END=yes\n'
}

status() {
    printf 'KERNEL_RELEASE=%s\n' "$(cat /proc/sys/kernel/osrelease 2>/dev/null)"
    printf 'KERNEL_LINE=%s\n' "$(cat /proc/version 2>/dev/null)"
    printf 'TCP_CONGESTION=%s\n' "$(cat /proc/sys/net/ipv4/tcp_congestion_control 2>/dev/null)"
    printf 'DEFAULT_QDISC=%s\n' "$(cat /proc/sys/net/core/default_qdisc 2>/dev/null)"
    printf 'ZRAM_COMP=%s\n' "$(cat /sys/block/zram0/comp_algorithm 2>/dev/null | sed 's/.*\[\([^]]*\)\].*/\1/')"
    printf 'MGLRU=%s\n' "$(cat /sys/kernel/mm/lru_gen/enabled 2>/dev/null)"
    [ -r /proc/modules ] && printf 'WIFI_DRIVER=%s\n' "$(grep -q '^qca_cld3_kiwi_v2 ' /proc/modules 2>/dev/null && echo yes || echo no)"
    printf 'DROIDSPACES_MODULE=%s\n' "$([ -d /data/adb/modules/droidspaces ] && echo yes || echo no)"
    printf 'NTSYNC_DRIVER=%s\n' "$(awk '$2 == "ntsync" {found=1} END {print found ? "yes" : "no"}' /proc/misc 2>/dev/null)"
    printf 'NTSYNC_NODE=%s\n' "$([ -c /dev/ntsync ] && echo yes || echo no)"
    printf 'BBR_SETTING=%s\n' "$(get_conf BBR)"
    printf 'NTSYNC_SETTING=%s\n' "$(get_conf NTSYNC)"
}

bbr() {
    case "$1" in
        on)
            echo bbr > /proc/sys/net/ipv4/tcp_congestion_control || {
                echo 'BBR_FAILED'; exit 1; }
            echo fq > /proc/sys/net/core/default_qdisc || {
                echo 'FQ_FAILED'; exit 1; }
            set_conf BBR on
            echo 'BBR=on'
            ;;
        off)
            echo cubic > /proc/sys/net/ipv4/tcp_congestion_control || {
                echo 'CUBIC_FAILED'; exit 1; }
            echo pfifo_fast > /proc/sys/net/core/default_qdisc || {
                echo 'QDISC_FAILED'; exit 1; }
            set_conf BBR off
            echo 'BBR=off'
            ;;
        *) echo 'INVALID_BBR_VALUE'; exit 2 ;;
    esac
}

ntsync() {
    case "$1" in
        on)
            minor=$(awk '$2 == "ntsync" {print $1; exit}' /proc/misc 2>/dev/null)
            [ -n "$minor" ] || { echo 'NTSYNC_DRIVER_MISSING'; exit 1; }
            if [ ! -c /dev/ntsync ]; then
                mknod /dev/ntsync c 10 "$minor" || { echo 'NTSYNC_NODE_FAILED'; exit 1; }
                : > "$MARK"
            fi
            chmod 0666 /dev/ntsync 2>/dev/null || true
            set_conf NTSYNC on
            echo 'NTSYNC=on'
            ;;
        off)
            if [ -f "$MARK" ] && [ -c /dev/ntsync ]; then
                rm -f /dev/ntsync
            fi
            rm -f "$MARK"
            set_conf NTSYNC off
            echo 'NTSYNC=off'
            ;;
        *) echo 'INVALID_NTSYNC_VALUE'; exit 2 ;;
    esac
}

case "$1" in
    metrics) metrics ;;
    status) status ;;
    snapshot) snapshot ;;
    bbr) bbr "$2" ;;
    ntsync) ntsync "$2" ;;
    *) echo 'usage: control.sh status|snapshot|bbr on|off|ntsync on|off'; exit 2 ;;
esac
