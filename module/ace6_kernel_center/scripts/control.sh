#!/system/bin/sh
# Fixed-action control helper for the Ace6 Kernel Center WebUI.
CONF=/data/adb/ace6_kernel_center.conf
MARK=/data/adb/ace6_kernel_center.ntsync
WEAKNET_PREV=/data/adb/ace6_kernel_center.weaknet.prev
MODDIR=${0%/*}/..
NFT="$MODDIR/bin/nft"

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
    printf 'LOADED_COUNT=%s\n' "$(awk 'END {print NR}' /proc/modules 2>/dev/null)"
    printf 'LOADED=%s\n' "$(awk 'NR <= 80 {printf "%s ", $1}' /proc/modules 2>/dev/null)"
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
    for u in /sys/class/udc/*/state; do
        if [ -r "$u" ]; then printf 'USB gadget：%s\n' "$(cat "$u")"; fi
    done
    printf 'MGLRU 掩码：%s\n' "$(cat /sys/kernel/mm/lru_gen/enabled 2>/dev/null || echo 未知)"
    printf '默认 TCP / 队列：%s / %s\n' "$(cat /proc/sys/net/ipv4/tcp_congestion_control 2>/dev/null || echo 未知)" "$(cat /proc/sys/net/core/default_qdisc 2>/dev/null || echo 未知)"
    printf 'REPORT_END=yes\n'
}

who() {
    for dev in /dev/ntsync /dev/kvm /dev/net/tun /dev/fuse /dev/dri/card0 /dev/dri/renderD128; do
        if [ ! -c "$dev" ]; then echo "$dev：节点不可见"; continue; fi
        ids=''
        if command -v fuser >/dev/null 2>&1; then
            ids=$(timeout 1 fuser "$dev" 2>/dev/null | tr -s ' \t' ' ')
        else
            ids=$(ls -l /proc/[0-9]*/fd/* 2>/dev/null | awk -v t="$dev" '$NF==t {split($9,a,"/"); if (a[3] != "") print a[3]}' | sort -u | head -n 8 | tr '\n' ' ')
        fi
        seen=''; line=''
        for pid in $ids; do
            case "$seen" in *" $pid "*) continue ;; esac
            seen="$seen $pid "
            comm=$(cat "/proc/$pid/comm" 2>/dev/null | tr -d '\n')
            line="$line PID $pid(${comm:-?})"
        done
        if [ -n "$line" ]; then printf '%s：%s\n' "$dev" "${line# }"; else printf '%s：未观察到或权限不足\n' "$dev"; fi
    done
    printf 'REPORT_END=yes\n'
}

perapp_report() {
    MAP=/data/system/packages.list
    [ -r "$MAP" ] || echo '包名映射不可读：/data/system/packages.list（只显示 uid）'
    found=0
    for root in /dev/memcg/apps /sys/fs/cgroup/apps; do
        [ -d "$root" ] || continue
        found=1
        echo "per-app 内存（$root）：按 uid 聚合 swap / anon"
        for u in "$root"/uid_*; do
            [ -d "$u" ] || continue
            uid=${u##*uid_}
            if ls "$u"/pid_* >/dev/null 2>&1; then files="$u"/pid_*/memory.stat; else files="$u"/memory.stat; fi
            awk -v uid="$uid" '
                $1=="swap" { swap += $2; f=1 }
                $1=="zswap" { zswap += $2 }
                $1=="anon" { anon += $2; f=1 }
                END { if (f) printf "%s|%d|%d|%d\n", uid, swap, anon, zswap }
            ' $files 2>/dev/null
        done | sort -t'|' -k2,2nr | head -n 8 | while IFS='|' read -r uid swap anon zswap; do
            [ "${swap:-0}" -gt 0 ] || [ "${anon:-0}" -gt 0 ] || continue
            name=''
            [ -r "$MAP" ] && name=$(awk -v u="$uid" '$2 == u { print $1; exit }' "$MAP" 2>/dev/null)
            printf 'uid %s（%s）· swap %s MB · anon %s MB\n' "$uid" "${name:-未知}" "$((swap/1024))" "$((anon/1024))"
        done
    done
    [ "$found" = 1 ] || echo '未找到 per-app memcg 路径（/dev/memcg/apps、/sys/fs/cgroup/apps）；当前环境无法读取 per-app 内存/交换'
    echo 'per-app 套接字（UID 维度）：'
    {
        cat /proc/net/tcp /proc/net/tcp6 /proc/net/udp /proc/net/udp6 2>/dev/null | awk 'FNR>1 && NF>=10 { print $8 }'
    } | sort | uniq -c | sort -rn | head -n 8 | while read -r count uid; do
        name=''
        [ -r "$MAP" ] && name=$(awk -v u="$uid" '$2 == u { print $1; exit }' "$MAP" 2>/dev/null)
        printf 'uid %s（%s）· 套接字 %s 个\n' "$uid" "${name:-未知}" "$count"
    done
    echo '---'
    echo 'per-app 归因只读现有 memcg 与 socket uid；读时快照，无历史。内核全局功能（BBR/MGLRU/PSI/DAMON 等）仍无 per-app 计数。'
    printf 'REPORT_END=yes\n'
}

modules_report() {
    awk '
        NR > 1 {
            ref=$3; deps=$4
            if (ref > 0 || (deps != "" && deps != "-")) printf "%s|%s|%s\n", $1, ref, deps
        }
    ' /proc/modules 2>/dev/null | sort -t'|' -k2,2nr | head -n 24 | awk -F'|' '{
        if ($2 == "") $2 = "0";
        line = $1 " · 引用 " $2;
        if ($3 != "" && $3 != "-") line = line " · 被 " $3;
        print line;
    }'
    echo '---'
    echo '已加载且被引用/依赖的内核模块，按引用数排序（最多 24 条）；空表示没有这类模块。'
    printf 'REPORT_END=yes\n'
}

mounts_report() {
    ls -l /proc/[0-9]*/ns/mnt 2>/dev/null | awk -v p1="$(readlink /proc/1/ns/mnt 2>/dev/null)" '$NF!="" && $NF!=p1 {split($9,a,"/"); print a[3] "|" $NF}' | awk -F'|' '!seen[$2]++ && $1 != "" {print $1}' | head -n 10 | while read -r pid; do
        comm=$(cat "/proc/$pid/comm" 2>/dev/null | tr -d '\n')
        echo "独立挂载命名空间：PID $pid(${comm:-?})"
    done
    awk '
        {
            split($0, a, " - "); n=split(a[1], l, " "); m=split(a[2], r, " ");
            if (n < 5 || m < 2) next;
            mp=l[5]; fs=r[1]; src=r[2];
            if (mp == "" || fs == "") next;
            ok=0;
            if (fs ~ /^(ntfs3|cifs|squashfs|fuseblk|exfat|vfat|iso9660|udf|btrfs)$/) ok=1;
            else if (fs == "fuse" && !(mp ~ /^\/(storage\/emulated|mnt\/(user|runtime|pass_through|expand)|data|apex|system|vendor|product)\//)) ok=1;
            if (!ok) next;
            split(FILENAME, p, "/");
            if (p[3] == "1") next;
            if (mp ~ /^\/(vendor|vendor_dlkm|odm|system|system_ext|product|apex|data|firmware|bt_firmware|linkerconfig|second_stage_resources|debug_ramdisk|metadata|efs|persist|mnt\/vendor)(\/|$)/) next;
            print p[3] "|" mp "|" fs "|" src;
        }
    ' /proc/[0-9]*/mountinfo 2>/dev/null | awk -F'|' '!seen[$2 "|" $3]++' | head -n 20 | while IFS='|' read -r pid mp fs src; do
        comm=$(cat "/proc/$pid/comm" 2>/dev/null | tr -d '\n')
        echo "PID $pid(${comm:-?}) 挂载 $mp · $fs · 源 ${src:-未知}"
    done
    echo '---'
    if ! ls -l /proc/[0-9]*/ns/mnt >/dev/null 2>&1; then :; fi
    echo '独立挂载命名空间单独列出；挂载归因只列非 PID 1 进程看到的 ntfs3/cifs/squashfs/外置存储/非系统 FUSE 等（排除系统挂载点），按挂载点+类型去重，最多 20 条。'
    printf 'REPORT_END=yes\n'
}

attribution_report() {
    echo '【设备持有者 who】'
    who | grep -v '^REPORT_END=yes$'
    echo
    echo '【模块依赖 modules】'
    modules_report | grep -v '^REPORT_END=yes$'
    echo
    echo '【挂载 mounts】'
    mounts_report | grep -v '^REPORT_END=yes$'
    echo
    echo '【BPF / BTF】'
    bpf_report | grep -v '^REPORT_END=yes$'
    echo
    echo '【应用占用 perapp】'
    perapp_report | grep -v '^REPORT_END=yes$'
    printf 'REPORT_END=yes\n'
}

bpf_report() {
    if [ -r /sys/kernel/btf/vmlinux ]; then
        sz=$(stat -c %s /sys/kernel/btf/vmlinux 2>/dev/null || echo '?')
        hex=$(od -An -tx1 -N4 /sys/kernel/btf/vmlinux 2>/dev/null | tr -d ' \n')
        case "$hex" in
            9feb*)
                rest=${hex#9feb}
                ver=$((0x${rest%??}))
                printf 'BTF：/sys/kernel/btf/vmlinux 可读 · %s 字节 · 魔数 0xeb9f · 版本 %d\n' "$sz" "$ver";;
            *) printf 'BTF：/sys/kernel/btf/vmlinux 可读 · %s 字节 · 魔数头 %s（非 0xeb9f）\n' "$sz" "${hex:-?}";;
        esac
    else
        echo 'BTF：/sys/kernel/btf/vmlinux 不可读'
    fi
    if [ -d /sys/kernel/btf ]; then
        n=0; names=''
        for f in /sys/kernel/btf/*; do
            [ -e "$f" ] || continue
            bn=${f##*/}
            [ "$bn" = vmlinux ] && continue
            n=$((n+1))
            [ "$n" -le 8 ] && names="$names $bn"
        done
        printf 'BTF 模块条目：%s 个%s\n' "$n" "${names:+（前 8：$names）}"
    fi
    if [ -r /sys/kernel/security/lsm ]; then
        lsm=$(cat /sys/kernel/security/lsm 2>/dev/null)
        case ",$lsm," in
            *,bpf,*) echo "活动 LSM：$lsm（含 bpf）";;
            *) echo "活动 LSM：$lsm（不含 bpf）";;
        esac
    else
        echo '活动 LSM：/sys/kernel/security/lsm 不可读'
    fi
    for f in /proc/sys/kernel/unprivileged_bpf_disabled /proc/sys/kernel/bpf_stats_enabled; do
        [ -r "$f" ] && printf 'sysctl %s=%s\n' "${f##*/}" "$(cat "$f" 2>/dev/null)"
    done
    if [ -d /sys/fs/bpf ]; then
        n=0
        for p in /sys/fs/bpf/*; do
            [ -e "$p" ] || continue
            printf 'pinned：%s\n' "${p#/sys/fs/bpf/}"
            n=$((n+1)); [ "$n" -ge 20 ] && break
        done
        [ "$n" -eq 0 ] && echo 'bpffs 已挂载，但没有 pinned 程序/映射（或顶层为空）'
    else
        echo 'bpffs 未挂载（/sys/fs/bpf 不存在）'
    fi
    if command -v bpftool >/dev/null 2>&1; then
        echo 'bpftool 可用；本模块只读 BTF/pinned 条目，不调用 bpftool。'
    else
        echo '无 bpftool；未 pinned 的运行中 BPF 程序/映射无法用纯 shell 枚举（需 bpf() 或 bpftool）。'
    fi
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
    case "$(cat /proc/sys/net/core/default_qdisc 2>/dev/null | tr -d ' \r\n')" in
        cake) printf 'CAKE_NOW=on\n' ;;
        '') printf 'CAKE_NOW=missing\n' ;;
        *) printf 'CAKE_NOW=off\n' ;;
    esac
    printf 'CAKE_SETTING=%s\n' "$(get_conf CAKE)"
    printf 'NETPRIO_NOW=%s\n' "$(netprio_now)"
    printf 'NETPRIO_SETTING=%s\n' "$(get_conf NETPRIO)"
    printf 'NETPRIO_APPS=%s\n' "$(get_conf NETPRIO_APPS)"
    printf 'NETPRIO_UIDS=%s\n' "$(netprio_uids)"
    printf 'WEAKNET_NOW=%s\n' "$(weaknet_now)"
    printf 'WEAKNET_SETTING=%s\n' "$(get_conf WEAKNET)"
    printf 'NFT_NAT_NOW=%s\n' "$(nft_nat_now)"
    printf 'NFT_NAT_SETTING=%s\n' "$(get_conf NFT_NAT)"
    printf 'FWD_NOW=%s\n' "$(nft_forward_now)"
    printf 'FWD_PROTO=%s\n' "$(get_conf FWD_PROTO)"
    printf 'FWD_PORT=%s\n' "$(get_conf FWD_PORT)"
    printf 'FWD_TO_IP=%s\n' "$(get_conf FWD_TO_IP)"
    printf 'FWD_TO_PORT=%s\n' "$(get_conf FWD_TO_PORT)"
    printf 'BINFMT_NOW=%s\n' "$(binfmt_now)"
    printf 'BINFMT_QEMU_X86_64=%s\n' "$(get_conf BINFMT_QEMU_X86_64)"
    printf 'BINFMT_BOX64=%s\n' "$(get_conf BINFMT_BOX64)"
    printf 'STATUS_END=yes\n'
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
            # BBR and CAKE are independent: only set fq when CAKE is not active.
            if [ "$(cat /proc/sys/net/core/default_qdisc 2>/dev/null | tr -d ' \r\n')" != "cake" ]; then
                echo fq > /proc/sys/net/core/default_qdisc || {
                    echo 'FQ_FAILED'; exit 1; }
            fi
            set_conf BBR on
            set_conf BBR_VERSION "$target"
            echo 'BBR=on'
            ;;
        off)
            echo cubic > /proc/sys/net/ipv4/tcp_congestion_control || {
                echo 'CUBIC_FAILED'; exit 1; }
            # Keep cake if CAKE is active; otherwise restore pfifo_fast.
            if [ "$(cat /proc/sys/net/core/default_qdisc 2>/dev/null | tr -d ' \r\n')" != "cake" ]; then
                echo pfifo_fast > /proc/sys/net/core/default_qdisc || {
                    echo 'QDISC_FAILED'; exit 1; }
            fi
            set_conf BBR off
            echo 'BBR=off'
            ;;
        *) echo 'INVALID_BBR_VALUE'; exit 2 ;;
    esac
}

cake() {
    qdisc=/proc/sys/net/core/default_qdisc
    [ -w "$qdisc" ] || { echo 'CAKE_UNAVAILABLE'; exit 1; }
    case "$1" in
        on)
            echo cake > "$qdisc" 2>/dev/null || { echo 'CAKE_FAILED'; exit 1; }
            got=$(cat "$qdisc" 2>/dev/null | tr -d ' \r\n')
            [ "$got" = "cake" ] || { echo 'CAKE_FAILED'; exit 1; }
            set_conf CAKE on
            echo 'CAKE=on'
            ;;
        off)
            if [ "$(get_conf BBR)" = "on" ]; then want=fq; else want=pfifo_fast; fi
            echo "$want" > "$qdisc" 2>/dev/null || { echo 'CAKE_FAILED'; exit 1; }
            got=$(cat "$qdisc" 2>/dev/null | tr -d ' \r\n')
            [ "$got" = "$want" ] || { echo 'CAKE_FAILED'; exit 1; }
            set_conf CAKE off
            echo 'CAKE=off'
            ;;
        *) echo 'INVALID_CAKE_VALUE'; exit 2 ;;
    esac
}


netprio_now() {
    if [ ! -x "$NFT" ]; then
        chmod 755 "$NFT" "$MODDIR/bin/nft.bin" "$MODDIR/lib/ld-musl-aarch64.so.1" 2>/dev/null || true
    fi
    [ -x "$NFT" ] || { echo missing; return 0; }
    "$NFT" list table inet ace6_prio >/dev/null 2>&1 && echo on || echo off
}

netprio_uids() {
    apps=$(get_conf NETPRIO_APPS)
    [ -n "$apps" ] || { echo ''; return 0; }
    [ -r /data/system/packages.list ] || { echo ''; return 0; }
    oldifs=$IFS
    IFS=','
    out=''
    for pkg in $apps; do
        [ -n "$pkg" ] || continue
        uid=$(awk -v p="$pkg" '$1 == p {print $2; exit}' /data/system/packages.list 2>/dev/null)
        [ -n "$uid" ] || continue
        case ",$out," in *",$uid,"*) ;; *) out="${out:+$out,}$uid" ;; esac
    done
    IFS=$oldifs
    echo "$out"
}

netprio() {
    case "$1" in on|off) ;; *) echo 'INVALID_NETPRIO_VALUE'; exit 2 ;; esac
    if [ "$1" = "off" ]; then
        [ -x "$NFT" ] && "$NFT" delete table inet ace6_prio >/dev/null 2>&1 || true
        set_conf NETPRIO off
        echo 'NETPRIO=off'
        return 0
    fi
    if [ ! -x "$NFT" ]; then
        chmod 755 "$NFT" "$MODDIR/bin/nft.bin" "$MODDIR/lib/ld-musl-aarch64.so.1" 2>/dev/null || true
    fi
    [ -x "$NFT" ] || { echo 'NETPRIO_NFT_MISSING'; exit 1; }
    uids=$(netprio_uids)
    tmp=/data/adb/ace6_kernel_center.nft.tmp
    {
        echo 'table inet ace6_prio {'
        echo '    chain output {'
        echo '        type filter hook output priority mangle; policy accept;'
        if [ -n "$uids" ]; then
            echo "        meta skuid { $uids } ip dscp set ef accept"
            echo "        meta skuid { $uids } ip6 dscp set ef accept"
        fi
        echo '        udp dport 53 ip dscp set ef accept'
        echo '        udp dport 53 ip6 dscp set ef accept'
        echo '        udp dport { 3074, 3478-3480, 4380, 27015-27030 } ip dscp set ef accept'
        echo '        udp dport { 3074, 3478-3480, 4380, 27015-27030 } ip6 dscp set ef accept'
        echo '        udp dport != { 443, 80 } ip dscp set af41 accept'
        echo '        udp dport != { 443, 80 } ip6 dscp set af41 accept'
        echo '    }'
        echo '}'
    } > "$tmp" 2>/dev/null || { echo 'NETPRIO_TMP_FAILED'; exit 1; }
    "$NFT" list table inet ace6_prio >/dev/null 2>&1 && "$NFT" delete table inet ace6_prio >/dev/null 2>&1
    "$NFT" -f "$tmp" >/dev/null 2>&1 || { rm -f "$tmp"; echo 'NETPRIO_FAILED'; exit 1; }
    rm -f "$tmp" 2>/dev/null || true
    "$NFT" list table inet ace6_prio >/dev/null 2>&1 || { echo 'NETPRIO_VERIFY_FAILED'; exit 1; }
    set_conf NETPRIO on
    echo 'NETPRIO=on'
}

netprio_apps() {
    apps="$1"
    case "$apps" in *[!A-Za-z0-9._,]*) echo 'INVALID_NETPRIO_APPS'; exit 2 ;; esac
    set_conf NETPRIO_APPS "$apps"
    if [ "$(get_conf NETPRIO)" = "on" ]; then
        netprio on >/dev/null 2>&1 || { echo 'NETPRIO_APPS_REAPPLY_FAILED'; exit 1; }
    fi
    echo "NETPRIO_APPS=$apps"
}

nft_nat_now() {
    if [ ! -x "$NFT" ]; then chmod 755 "$NFT" "$MODDIR/bin/nft.bin" "$MODDIR/lib/ld-musl-aarch64.so.1" 2>/dev/null || true; fi
    [ -x "$NFT" ] || { echo missing; return 0; }
    "$NFT" list table inet ace6_nat >/dev/null 2>&1 && echo on || echo off
}
nft_nat() {
    case "$1" in on|off) ;; *) echo 'INVALID_NFT_NAT_VALUE'; exit 2 ;; esac
    if [ ! -x "$NFT" ]; then chmod 755 "$NFT" "$MODDIR/bin/nft.bin" "$MODDIR/lib/ld-musl-aarch64.so.1" 2>/dev/null || true; fi
    [ -x "$NFT" ] || { echo 'NFT_NAT_NFT_MISSING'; exit 1; }
    if [ "$1" = "off" ]; then
        "$NFT" delete table inet ace6_nat >/dev/null 2>&1 || true
        set_conf NFT_NAT off
        echo 'NFT_NAT=off'
        return 0
    fi
    tmp=/data/adb/ace6_kernel_center.nft.tmp
    "$NFT" list table inet ace6_nat >/dev/null 2>&1 && "$NFT" delete table inet ace6_nat >/dev/null 2>&1
    {
        echo 'table inet ace6_nat {'
        echo '    chain postrouting {'
        echo '        type nat hook postrouting priority srcnat; policy accept;'
        echo '        ip saddr 192.168.66.0/24 oifname != "br-ace6" masquerade'
        echo '    }'
        echo '    chain forward {'
        echo '        type filter hook forward priority filter; policy accept;'
        echo '        iifname "br-ace6" accept'
        echo '        oifname "br-ace6" accept'
        echo '    }'
        echo '}'
    } > "$tmp" 2>/dev/null || { echo 'NFT_NAT_TMP_FAILED'; exit 1; }
    "$NFT" -f "$tmp" >/dev/null 2>&1 || { rm -f "$tmp"; echo 'NFT_NAT_FAILED'; exit 1; }
    rm -f "$tmp" 2>/dev/null || true
    "$NFT" list table inet ace6_nat >/dev/null 2>&1 || { echo 'NFT_NAT_VERIFY_FAILED'; exit 1; }
    set_conf NFT_NAT on
    echo 'NFT_NAT=on'
}
nft_forward_now() {
    if [ ! -x "$NFT" ]; then chmod 755 "$NFT" "$MODDIR/bin/nft.bin" "$MODDIR/lib/ld-musl-aarch64.so.1" 2>/dev/null || true; fi
    [ -x "$NFT" ] || { echo missing; return 0; }
    "$NFT" list table inet ace6_fwd >/dev/null 2>&1 && echo on || echo off
}
nft_forward() {
    op="$1"
    case "$op" in
        clear)
            if [ ! -x "$NFT" ]; then chmod 755 "$NFT" "$MODDIR/bin/nft.bin" "$MODDIR/lib/ld-musl-aarch64.so.1" 2>/dev/null || true; fi
            [ -x "$NFT" ] && "$NFT" delete table inet ace6_fwd >/dev/null 2>&1 || true
            set_conf FWD_ON off
            echo 'FWD=cleared'
            return 0
            ;;
        set)
            proto="$2"; port="$3"; ip="$4"; dport="$5"
            case "$proto" in tcp|udp) ;; *) echo 'INVALID_FWD_PROTO'; exit 2 ;; esac
            case "$port" in ''|*[!0-9]*) echo 'INVALID_FWD_PORT'; exit 2 ;; esac
            { [ "$port" -ge 1 ] && [ "$port" -le 65535 ]; } 2>/dev/null || { echo 'INVALID_FWD_PORT'; exit 2; }
            case "$ip" in [0-9]*.[0-9]*.[0-9]*.[0-9]*) ;; *) echo 'INVALID_FWD_IP'; exit 2 ;; esac
            case "$dport" in ''|*[!0-9]*) echo 'INVALID_FWD_TO_PORT'; exit 2 ;; esac
            { [ "$dport" -ge 1 ] && [ "$dport" -le 65535 ]; } 2>/dev/null || { echo 'INVALID_FWD_TO_PORT'; exit 2; }
            if [ ! -x "$NFT" ]; then chmod 755 "$NFT" "$MODDIR/bin/nft.bin" "$MODDIR/lib/ld-musl-aarch64.so.1" 2>/dev/null || true; fi
            [ -x "$NFT" ] || { echo 'NFT_UNAVAILABLE'; exit 1; }
            tmp=/data/adb/ace6_kernel_center.nft.tmp
            "$NFT" list table inet ace6_fwd >/dev/null 2>&1 && "$NFT" delete table inet ace6_fwd >/dev/null 2>&1
            {
                echo 'table inet ace6_fwd {'
                echo '    chain prerouting {'
                echo '        type nat hook prerouting priority dstnat; policy accept;'
                echo "        $proto dport $port dnat ip to $ip:$dport"
                echo '    }'
                echo '}'
            } > "$tmp" 2>/dev/null || { echo 'FWD_TMP_FAILED'; exit 1; }
            "$NFT" -f "$tmp" >/dev/null 2>&1 || { rm -f "$tmp"; echo 'FWD_FAILED'; exit 1; }
            rm -f "$tmp" 2>/dev/null || true
            "$NFT" list table inet ace6_fwd >/dev/null 2>&1 || { echo 'FWD_VERIFY_FAILED'; exit 1; }
            set_conf FWD_ON on
            set_conf FWD_PROTO "$proto"
            set_conf FWD_PORT "$port"
            set_conf FWD_TO_IP "$ip"
            set_conf FWD_TO_PORT "$dport"
            echo 'FWD=set'
            ;;
        *) echo 'INVALID_FWD_OP'; exit 2 ;;
    esac
}
binfmt_key() {
    case "$1" in qemu-x86_64) echo BINFMT_QEMU_X86_64 ;; box64) echo BINFMT_BOX64 ;; *) echo '' ;; esac
}
binfmt_now() {
    [ -e /proc/sys/fs/binfmt_misc/register ] || { echo missing; return 0; }
    found=0
    [ -e /proc/sys/fs/binfmt_misc/ace6-box64 ] && found=1
    [ -e /proc/sys/fs/binfmt_misc/ace6-qemu-x86_64 ] && found=1
    [ "$found" = 1 ] && echo on || echo off
}
binfmt() {
    op="$1"; kind="$2"; path="$3"
    case "$kind" in qemu-x86_64|box64) ;; *) echo 'INVALID_BINFMT_KIND'; exit 2 ;; esac
    name="ace6-$kind"
    key=$(binfmt_key "$kind")
    [ -n "$key" ] || { echo 'INVALID_BINFMT_KIND'; exit 2; }
    if [ "$op" = "register" ]; then
        [ -e /proc/sys/fs/binfmt_misc/register ] || { echo 'BINFMT_MISC_UNAVAILABLE'; exit 1; }
        case "$path" in /*) ;; *) echo 'INVALID_BINFMT_PATH'; exit 2 ;; esac
        [ -x "$path" ] || { echo 'BINFMT_INTERPRETER_NOT_EXECUTABLE'; exit 1; }
        magic='\x7f\x45\x4c\x46\x02\x01\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x02\x00\x3e\x00'
        mask='\xff\xff\xff\xff\xff\xff\xff\x00\xff\xff\xff\xff\xff\xff\xff\xff\xfe\xff\xff\xff'
        if [ -e "/proc/sys/fs/binfmt_misc/$name" ]; then
            printf '%s\n' '-1' > "/proc/sys/fs/binfmt_misc/$name" 2>/dev/null || true
        fi
        printf '%s\n' ":${name}:M:0:${magic}:${mask}:${path}:F" > /proc/sys/fs/binfmt_misc/register 2>/dev/null || { echo 'BINFMT_REGISTER_FAILED'; exit 1; }
        [ -e "/proc/sys/fs/binfmt_misc/$name" ] || { echo 'BINFMT_VERIFY_FAILED'; exit 1; }
        set_conf "$key" "$path"
        echo "BINFMT=$kind"
        return 0
    fi
    if [ "$op" = "remove" ]; then
        if [ -e "/proc/sys/fs/binfmt_misc/$name" ]; then
            printf '%s\n' '-1' > "/proc/sys/fs/binfmt_misc/$name" 2>/dev/null || true
        fi
        set_conf "$key" ""
        echo 'BINFMT=off'
        return 0
    fi
    echo 'INVALID_BINFMT_OP'; exit 2
}

WEAKNET_KEYS='tcp_mtu_probing tcp_syn_retries tcp_retries2 tcp_fastopen tcp_slow_start_after_idle tcp_plb_enabled tcp_plb_idle_retransmit_rounds tcp_plb_retransmit_threshold'
weaknet_target() {
    case "$1" in
        tcp_mtu_probing) echo 1 ;;
        tcp_syn_retries) echo 4 ;;
        tcp_retries2) echo 12 ;;
        tcp_fastopen) echo 3 ;;
        tcp_slow_start_after_idle) echo 0 ;;
        tcp_plb_enabled) echo 1 ;;
        tcp_plb_idle_retransmit_rounds) echo 2 ;;
        tcp_plb_retransmit_threshold) echo 3 ;;
    esac
}
weaknet_path() { echo "/proc/sys/net/ipv4/$1"; }
weaknet_now() {
    any=0; match=1
    for k in $WEAKNET_KEYS; do
        f=$(weaknet_path "$k"); [ -e "$f" ] || continue
        any=1
        [ "$(cat "$f" 2>/dev/null | tr -d ' \r\n')" = "$(weaknet_target "$k")" ] || match=0
    done
    [ "$any" = 1 ] || { echo missing; return 0; }
    [ "$match" = 1 ] && echo on || echo off
}
weaknet() {
    case "$1" in on|off) ;; *) echo 'INVALID_WEAKNET_VALUE'; exit 2 ;; esac
    if [ "$1" = "on" ]; then
        if [ ! -f "$WEAKNET_PREV" ]; then
            : > "$WEAKNET_PREV"
            for k in $WEAKNET_KEYS; do
                f=$(weaknet_path "$k"); [ -e "$f" ] || continue
                printf '%s=%s\n' "$k" "$(cat "$f" 2>/dev/null | tr -d ' \r\n')" >> "$WEAKNET_PREV"
            done
        fi
        for k in $WEAKNET_KEYS; do
            f=$(weaknet_path "$k"); [ -e "$f" ] || continue
            echo "$(weaknet_target "$k")" > "$f" 2>/dev/null || true
        done
        set_conf WEAKNET on
        echo 'WEAKNET=on'
    else
        if [ -f "$WEAKNET_PREV" ]; then
            while IFS='=' read -r k v; do
                [ -n "$k" ] || continue
                f=$(weaknet_path "$k"); [ -e "$f" ] || continue
                [ -n "$v" ] && echo "$v" > "$f" 2>/dev/null || true
            done < "$WEAKNET_PREV"
            rm -f "$WEAKNET_PREV" 2>/dev/null || true
        fi
        set_conf WEAKNET off
        echo 'WEAKNET=off'
    fi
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

netdiag() {
    echo '== TCP / 默认队列 =='
    printf 'cc=%s qdisc=%s\n' "$(cat /proc/sys/net/ipv4/tcp_congestion_control 2>/dev/null)" "$(cat /proc/sys/net/core/default_qdisc 2>/dev/null)"
    echo '== 接口队列 (tc) =='
    for i in wlan0 rmnet_data0; do
        tc qdisc show dev "$i" 2>/dev/null | head -6
    done
    echo '== 地址 =='
    ip -4 addr show 2>/dev/null | grep -E '^[0-9]+:|inet ' | head -12
    echo '== 路由 =='
    ip route show 2>/dev/null | head -8
    ip -6 route show 2>/dev/null | head -4
    ip route get 1.1.1.1 2>/dev/null | head -2
    echo '== 套接字 =='
    ss -s 2>/dev/null | head -6
    echo '== nft 表 =='
    if [ -x "$NFT" ]; then "$NFT" list tables 2>/dev/null | head -12; else echo 'nft 不可用'; fi
    echo '== ace6_prio 规则 =='
    [ -x "$NFT" ] && "$NFT" list table inet ace6_prio 2>/dev/null | head -14
    echo '== 弱网参数 =='
    for k in tcp_mtu_probing tcp_syn_retries tcp_retries2 tcp_fastopen tcp_slow_start_after_idle tcp_plb_enabled; do
        printf '%s=%s\n' "$k" "$(cat /proc/sys/net/ipv4/$k 2>/dev/null)"
    done
    echo '== 设备节点 =='
    for d in /dev/ntsync /dev/kvm /dev/net/tun /dev/fuse /dev/ttyUSB0 /dev/ttyACM0; do
        [ -e "$d" ] && echo "$d 存在" || echo "$d 不存在"
    done
    echo '== binfmt_misc =='
    ls /proc/sys/fs/binfmt_misc 2>/dev/null | tr '\n' ' '; echo
    echo '== 可挂载文件系统 =='
    grep -E 'cifs|nfs|iso9660|udf|btrfs|xfs|ntfs3|exfat|f2fs|ext4|squashfs|overlay' /proc/filesystems 2>/dev/null | awk '{print $NF}' | tr '\n' ' '; echo
    echo 'NETDIAG_END=yes'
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


nft_template() {
    case "${1:-}" in
        ingress)
            cat <<'EOF'
# nft ingress 模板（需 CONFIG_NF_TABLES_NETDEV=y；网卡/网桥名请按实际修改）
# nft -f 模板文件；本模块不自动应用，不触碰 netd 表。
table inet ace6_ingress {
    chain ingress {
        type filter hook ingress device "br-ace6" priority filter; policy accept;
        # 示例：丢弃来自 192.168.66.2 的 22 端口 TCP 入站（按需修改）
        # ip saddr 192.168.66.2 tcp dport 22 drop
    }
}
EOF
            ;;
        arp)
            cat <<'EOF'
# nft ARP 模板（需 CONFIG_NF_TABLES_ARP=y）
table arp ace6_arp {
    chain input {
        type filter hook input priority filter; policy accept;
        # 示例：仅允许指定源 MAC 的 ARP 请求
        # arp saddr ether 02:00:00:00:00:01 accept
    }
}
EOF
            ;;
        fib)
            cat <<'EOF'
# nft FIB 模板（需 CONFIG_NFT_FIB_IPV4/6=y；示例仅作用于 inet）
table inet ace6_fib {
    chain prerouting {
        type filter hook prerouting priority mangle; policy accept;
        # 示例：反向路径过滤（按需启用）
        # fib saddr . iif oif missing drop
    }
}
EOF
            ;;
        *) echo 'usage: control.sh nft_template ingress|arp|fib'; exit 2 ;;
    esac
}
tc_template() {
    cat <<'EOF'
# tc flower 模板（需 CONFIG_NET_CLS_FLOWER 与所需 action；网卡按实际修改）
# 只打印，不自动应用；不要覆盖厂商 wlan0/rmnet 默认队列。
tc qdisc add dev wlan0 clsact
tc filter add dev wlan0 ingress protocol ip flower ip_proto udp dst_port 3074 action gact pass
tc filter add dev wlan0 egress protocol ip flower ip_proto tcp dst_port 443 action gact pass
# 查看：tc -s filter show dev wlan0 ingress
EOF
}
tools_report() {
    for t in nbd-client usbip mount.nfs4 setfacl tc nft; do
        if command -v "$t" >/dev/null 2>&1; then echo "$t=$(command -v "$t")"; else echo "$t=missing"; fi
    done
}

case "$1" in
    usage) usage_report ;;
    who) who ;;
    modules) modules_report ;;
    attribution) attribution_report ;;
    mounts) mounts_report ;;
    bpf) bpf_report ;;
    perapp) perapp_report ;;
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
    cake) cake "$2" ;;
    ntsync) ntsync "$2" ;;
    damon_reclaim) damon_reclaim "$2" ;;
    damon_lru_sort) damon_lru_sort "$2" ;;
    netprio) netprio "$2" ;;
    netprio_apps) netprio_apps "$2" ;;
    netdiag) netdiag ;;
    nft_nat) nft_nat "$2" ;;
    nft_forward) nft_forward "$2" "$3" "$4" "$5" "$6" ;;
    nft_template) nft_template "$2" ;;
    tc_template) tc_template ;;
    tools) tools_report ;;
    binfmt) binfmt "$2" "$3" "$4" ;;
    weaknet) weaknet "$2" ;;
    *) echo 'usage: control.sh status|snapshot|metrics|usage|who|modules|mounts|bpf|perapp|attribution|pid N|bridge|bbr on [bbr3|bbr]|bbr off|bbr_version bbr3|bbr|cake|ntsync|damon_reclaim|damon_lru_sort|netprio|weaknet on|off|netprio_apps PKGS|netdiag|nft_nat on|off|nft_forward set|clear|nft_template ingress|arp|fib|tc_template|tools|binfmt register|remove <kind> <path>'; exit 2 ;;
esac
