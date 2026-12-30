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

feature_now() {
    [ -r "$1" ] || { echo missing; return 0; }
    v=$(cat "$1" 2>/dev/null | tr -d ' \r\n')
    case "$v" in
        Y|y|1|on) echo on ;;
        N|n|0|off) echo off ;;
        *) echo unknown ;;
    esac
}

feature_bool() {
    label=$1
    file=$2
    value=$3
    case "$value" in
        on|off) ;;
        *) echo "INVALID_${label}_VALUE"; return 2 ;;
    esac
    [ -w "$file" ] || { echo "${label}_UNAVAILABLE"; return 1; }
    if [ "$value" = "on" ]; then want=Y; else want=N; fi
    printf '%s\n' "$want" > "$file" 2>/dev/null || { echo "${label}_FAILED"; return 1; }
    got=$(feature_now "$file")
    [ "$got" = "$value" ] || { echo "${label}_FAILED"; return 1; }
    set_conf "$label" "$value"
    echo "$label=$value"
}

damon_reclaim() {
    feature_bool DAMON_RECLAIM /sys/module/damon_reclaim/parameters/enabled "$1"
}

damon_lru_sort() {
    feature_bool DAMON_LRU_SORT /sys/module/damon_lru_sort/parameters/enabled "$1"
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

usage_report() {
    awk 'BEGIN {split("ntfs3 squashfs cifs overlay tmpfs ext4 f2fs erofs binfmt_misc",a); for(i in a) types[a[i]]=1}
         {for(i=7;i<NF;i++) if ($i=="-"){if($(i+1) in types) count[$(i+1)]++;break}}
         END {if(NR) for(t in types) print "挂载 " t "：" count[t]+0}' /proc/self/mountinfo 2>/dev/null || echo '挂载：未知'
    awk 'NR>1 && $1 ~ /zram/ {print "ZRAM 交换已启用 · 已用 " $4 " KiB"; found=1}
         END {if(!found) print "ZRAM 交换：未观察到"}' /proc/swaps 2>/dev/null || echo '交换：未知'
    awk '{print "ZRAM 失败读 / 失败写计数：" $1 " / " $2 "（0 表示正常）"}' /sys/block/zram0/io_stat 2>/dev/null || echo 'ZRAM I/O：未知'
    awk -F'[: ]+' '/^[ ]*wlan[0-9]+:/ {sub(/^ +/,"");print $1 " 收 / 发包：" $3 " / " $11 " · 错误 " $4 " / " $12}' /proc/net/dev 2>/dev/null
    awk '$1 ~ /^(veth|bridge|wireguard|kvm|ntsync|ntfs3|squashfs|cifs|qca_cld3_kiwi_v2)$/ {print "模块 " $1 " 引用数 " $3}' /proc/modules 2>/dev/null
    for u in /sys/class/udc/*/state; do
        if [ -r "$u" ]; then printf 'USB gadget：%s\n' "$(cat "$u")"; fi
    done
    printf 'MGLRU 掩码：%s\n' "$(cat /sys/kernel/mm/lru_gen/enabled 2>/dev/null || echo 未知)"
    printf '默认 TCP / 队列：%s / %s\n' "$(cat /proc/sys/net/ipv4/tcp_congestion_control 2>/dev/null || echo 未知)" "$(cat /proc/sys/net/core/default_qdisc 2>/dev/null || echo 未知)"
    printf 'REPORT_END=yes\n'
}

holders() {
    for dev in ntsync kvm tun; do
        if [ ! -c "/dev/$dev" ]; then echo "$dev：节点不可见"; continue; fi
        if ! command -v fuser >/dev/null || ! command -v timeout >/dev/null; then
            echo "$dev：缺少查询工具，请用 pid 进程号"; continue
        fi
        ids=$(timeout 1 fuser "/dev/$dev" 2>/dev/null) || ids=''
        printf '%s：' "$dev"
        printf '%s\n' "$ids" | awk '{for(i=1;i<=NF && n<24;i++) if($i~/^[0-9]+$/){printf " PID %s",$i;n++}} END {print n ? "" : "未观察到或权限不足"}'
    done
    printf 'REPORT_END=yes\n'
}

pid_report() {
    case "$1" in ''|0*|*[!0-9]*|????????*) return 2;; esac
    # Pin the proc directory for this sample; never open application data.
    cd "/proc/$1" 2>/dev/null || return 1
    [ -r status ] && [ -r fd ] && [ -x fd ] || return 1
    awk '/^Name:/ {gsub(/[^a-zA-Z0-9_.:-]/,"?",$2); print "进程 " $2} /^Uid:/ {print "UID " $2}' status 2>/dev/null || return 1
    for ns in pid net mnt user ipc; do
        if [ -e "ns/$ns" ] && [ -e "/proc/1/ns/$ns" ] && ! [ "ns/$ns" -ef "/proc/1/ns/$ns" ]; then
            echo "$ns 命名空间与 PID 1 不同"
        fi
    done
    n=0; set --
    for f in fd/[0-9]*; do
        [ -L "$f" ] || continue
        if [ "$n" -ge 256 ]; then echo '仅采样前 256 个句柄'; break; fi
        n=$((n+1))
        for dev in ntsync kvm tun; do
            if [ -c "/dev/$dev" ] && [ "$f" -ef "/dev/$dev" ]; then echo "持有 /dev/$dev · $f"; fi
        done
        set -- "$@" "fdinfo/${f#fd/}"
    done
    echo "采样句柄 $n · 未命中不代表未使用"
    awk 'FILENAME=="mountinfo" {for(i=7;i<NF;i++) if($i=="-"){fs[$1]=$(i+1);break}; next}
         $1=="mnt_id:" && fs[$2] ~ /^(ntfs3|squashfs|cifs|overlay|tmpfs|ext4|f2fs|erofs|bpf)$/ {hits[fs[$2]]++}
         $1=="prog_id:" {hits["BPF program"]++} $1=="map_id:" {hits["BPF map"]++}
         END {for(t in hits) print t " 句柄 " hits[t]}' mountinfo "$@" 2>/dev/null || echo '部分句柄已关闭或不可读'
    printf 'REPORT_END=yes\n'
}

status() {
    printf 'KERNEL_RELEASE=%s\n' "$(cat /proc/sys/kernel/osrelease 2>/dev/null)"
    printf 'KERNEL_LINE=%s\n' "$(cat /proc/version 2>/dev/null)"
    printf 'TCP_CONGESTION=%s\n' "$(cat /proc/sys/net/ipv4/tcp_congestion_control 2>/dev/null)"
    printf 'TCP_AVAILABLE=%s\n' "$(cat /proc/sys/net/ipv4/tcp_available_congestion_control 2>/dev/null)"
    printf 'DEFAULT_QDISC=%s\n' "$(cat /proc/sys/net/core/default_qdisc 2>/dev/null)"
    printf 'ZRAM_COMP=%s\n' "$(cat /sys/block/zram0/comp_algorithm 2>/dev/null | sed 's/.*\[\([^]]*\)\].*/\1/')"
    printf 'MGLRU=%s\n' "$(cat /sys/kernel/mm/lru_gen/enabled 2>/dev/null)"
    printf 'DAMON_RECLAIM_NOW=%s\n' "$(feature_now /sys/module/damon_reclaim/parameters/enabled)"
    printf 'DAMON_LRU_SORT_NOW=%s\n' "$(feature_now /sys/module/damon_lru_sort/parameters/enabled)"
    [ -r /proc/modules ] && printf 'WIFI_DRIVER=%s\n' "$(grep -q '^qca_cld3_kiwi_v2 ' /proc/modules 2>/dev/null && echo yes || echo no)"
    printf 'DROIDSPACES_MODULE=%s\n' "$([ -d /data/adb/modules/droidspaces ] && echo yes || echo no)"
    printf 'NTSYNC_DRIVER=%s\n' "$(awk '$2 == "ntsync" {found=1} END {print found ? "yes" : "no"}' /proc/misc 2>/dev/null)"
    printf 'NTSYNC_NODE=%s\n' "$([ -c /dev/ntsync ] && echo yes || echo no)"
    printf 'DAMON_RECLAIM_SETTING=%s\n' "$(get_conf DAMON_RECLAIM)"
    printf 'DAMON_LRU_SORT_SETTING=%s\n' "$(get_conf DAMON_LRU_SORT)"
    printf 'BBR_SETTING=%s\n' "$(get_conf BBR)"
    printf 'BBR_VERSION=%s\n' "$(get_conf BBR_VERSION)"
    printf 'NTSYNC_SETTING=%s\n' "$(get_conf NTSYNC)"
}

bbr() {
    avail="$(cat /proc/sys/net/ipv4/tcp_available_congestion_control 2>/dev/null)"
    case "$1" in
        on)
            want="${2:-$(get_conf BBR_VERSION)}"
            [ -n "$want" ] || want=auto
            case "$want" in
                v3|bbr3) target=bbr3 ;;
                v1|bbr)  target=bbr ;;
                auto)
                    case " $avail " in
                        *" bbr3 "*) target=bbr3 ;;
                        *" bbr "*)  target=bbr ;;
                        *) echo 'BBR_UNAVAILABLE'; exit 1 ;;
                    esac
                    ;;
                *) echo 'INVALID_BBR_VERSION'; exit 2 ;;
            esac
            case " $avail " in
                *" $target "*) ;;
                *) echo "${target}_UNAVAILABLE"; exit 1 ;;
            esac
            echo "$target" > /proc/sys/net/ipv4/tcp_congestion_control || {
                echo 'BBR_FAILED'; exit 1; }
            echo fq > /proc/sys/net/core/default_qdisc || {
                echo 'FQ_FAILED'; exit 1; }
            set_conf BBR on
            set_conf BBR_VERSION "$target"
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

bridge_proc() {
    awk '
        /^procs_running / { run = $2 }
        /^ctxt / { ctxt = $2 }
        /^pswpin / { swin = $2 }
        /^pswpout / { sout = $2 }
        /^pgmajfault / { maj = $2 }
        /^oom_kill / { oom = $2 }
        /^pgsteal_kswapd / { recl += $2 }
        /^pgsteal_direct / { recl += $2 }
        END {
            printf "BRIDGE_ABI=1\n"
            printf "BRIDGE_SOURCE=proc\n"
            printf "RUNNABLE=%.0f\nSWITCHES=%.0f\n", run, ctxt
            printf "SWAP_IN=%.0f\nSWAP_OUT=%.0f\n", swin, sout
            printf "MAJOR_FAULTS=%.0f\nOOM_EVENTS=%.0f\n", maj, oom
            printf "RECLAIMED=%.0f\n", recl
            printf "BRIDGE_END=1\n"
        }
    ' /proc/stat /proc/vmstat 2>/dev/null
}

case "$1" in
    usage) usage_report ;;
    who) holders ;;
    pid) pid_report "$2" ;;
    bridge) bridge_proc ;;
    metrics) metrics ;;
    status) status ;;
    snapshot) snapshot ;;
    bbr) bbr "$2" "${3:-}" ;;
    bbr_version)
        want="$2"
        avail="$(cat /proc/sys/net/ipv4/tcp_available_congestion_control 2>/dev/null)"
        case "$want" in
            v3|bbr3) target=bbr3 ;;
            v1|bbr) target=bbr ;;
            *) echo 'INVALID_BBR_VERSION'; exit 2 ;;
        esac
        case " $avail " in
            *" $target "*) ;;
            *) echo "${target}_UNAVAILABLE"; exit 1 ;;
        esac
        set_conf BBR_VERSION "$target"
        echo "BBR_VERSION=$target"
        ;;
    ntsync) ntsync "$2" ;;
    damon_reclaim) damon_reclaim "$2" ;;
    damon_lru_sort) damon_lru_sort "$2" ;;
    *) echo 'usage: control.sh status|snapshot|bbr on [bbr3|bbr]|bbr off|bbr_version bbr3|bbr|ntsync on|off|damon_reclaim on|off|damon_lru_sort on|off'; exit 2 ;;
esac
