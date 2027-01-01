#!/system/bin/sh
# Fixed-action control helper for the Ace6 Kernel Center WebUI.
D=${ACE6_DATA:-/data/adb}
P=${ACE6_PROC:-/proc}
S=${ACE6_SYS:-/sys}
CONF=${ACE6_CONF:-$D/ace6_kernel_center.conf}
STATE=${ACE6_STATE:-$D/ace6_kernel_center.state}
MARK=${ACE6_MARK:-$D/ace6_kernel_center.ntsync}
WEAKNET_PREV=${ACE6_WEAKNET_PREV:-$D/ace6_kernel_center.weaknet.prev}
IPFWD_OWNERS=${ACE6_IPFWD_OWNERS:-$D/ace6_kernel_center.ipfwd}
MODDIR=${0%/*}/..
NFT=${ACE6_NFT:-$MODDIR/bin/nft}
BINFMT_DIR=${ACE6_BINFMT_DIR:-$P/sys/fs/binfmt_misc}
MISC=${ACE6_MISC:-$P/misc}
NTSYNC_DEV=${ACE6_NTSYNC_DEV:-/dev/ntsync}

get_conf() {
    [ -f "$CONF" ] || return 0
    sed -n "s/^$1=//p" "$CONF" 2>/dev/null | tail -n 1
}
state_get() {
    [ -f "$STATE" ] || return 0
    sed -n "s/^$1=//p" "$STATE" 2>/dev/null | tail -n 1
}
_lock_acquire() {
    _lk_lock="$1.lock"; _lk_tries=0
    while [ "$_lk_tries" -lt 30 ]; do
        if mkdir "$_lk_lock" 2>/dev/null; then
            _lk_tmp="$_lk_lock/pid.tmp.$$"
            if printf '%s\n' "$$" > "$_lk_tmp" 2>/dev/null && mv -f "$_lk_tmp" "$_lk_lock/pid" 2>/dev/null && [ "$(cat "$_lk_lock/pid" 2>/dev/null)" = "$$" ]; then
                _last_lock=$_lk_lock
                trap '_lock_release "$_last_lock"' 0
                return 0
            fi
            rm -f "$_lk_tmp" 2>/dev/null
            [ -f "$_lk_lock/pid" ] || rmdir "$_lk_lock" 2>/dev/null
            return 1
        fi
        if [ -f "$_lk_lock/pid" ]; then
            _lk_op=$(cat "$_lk_lock/pid" 2>/dev/null)
            if [ -n "$_lk_op" ] && ! kill -0 "$_lk_op" 2>/dev/null; then
                # Re-check the PID file so a freshly replaced owner is not removed.
                if [ "$(cat "$_lk_lock/pid" 2>/dev/null)" = "$_lk_op" ]; then
                    rm -f "$_lk_lock/pid" 2>/dev/null; rmdir "$_lk_lock" 2>/dev/null; continue
                fi
            fi
        elif [ -d "$_lk_lock" ]; then
            # No PID file: only reclaim when the lock dir is old (avoid racing a just-created lock).
            _lk_now=$(date +%s 2>/dev/null || echo 0)
            _lk_mt=$(stat -c %Y "$_lk_lock" 2>/dev/null || echo 0)
            if [ "${_lk_now:-0}" -gt 0 ] && [ "${_lk_mt:-0}" -gt 0 ] && [ $((_lk_now - _lk_mt)) -ge 30 ]; then
                rm -f "$_lk_lock"/pid.tmp.* 2>/dev/null
                rmdir "$_lk_lock" 2>/dev/null; continue
            fi
        fi
        _lk_tries=$((_lk_tries + 1))
        sleep 0.05 2>/dev/null || sleep 1
    done
    return 1
}
_lock_release() {
    _lk_lock=$1
    if [ -n "$_lk_lock" ]; then rm -f "$_lk_lock/pid" 2>/dev/null; rmdir "$_lk_lock" 2>/dev/null; fi
    _last_lock=''
    return 0
}
_atomic_set() {
    _as_file=$1; _as_key=$2; _as_val=$3
    _as_dir=${_as_file%/*}; [ -d "$_as_dir" ] || mkdir -p "$_as_dir" 2>/dev/null || return 1
    _lock_acquire "$_as_file" || return 1
    _as_tmp=$_as_file.tmp.$$
    _as_rc=0
    if [ -f "$_as_file" ]; then
        awk -v k="$_as_key=" 'index($0, k) != 1' "$_as_file" > "$_as_tmp" 2>/dev/null || _as_rc=1
    else
        : 2>/dev/null > "$_as_tmp" || _as_rc=1
    fi
    if [ "$_as_rc" = 0 ]; then printf '%s=%s\n' "$_as_key" "$_as_val" >> "$_as_tmp" 2>/dev/null || _as_rc=1; fi
    if [ "$_as_rc" = 0 ]; then mv -f "$_as_tmp" "$_as_file" 2>/dev/null || _as_rc=1; fi
    if [ "$_as_rc" != 0 ]; then rm -f "$_as_tmp" 2>/dev/null; else chmod 0644 "$_as_file" 2>/dev/null || true; fi
    _lock_release "$_last_lock"
    return "$_as_rc"
}
set_conf() { _atomic_set "$CONF" "$1" "$2"; }
set_conf_many() {
    _sm_dir=${CONF%/*}; [ -d "$_sm_dir" ] || mkdir -p "$_sm_dir" 2>/dev/null || return 1
    _lock_acquire "$CONF" || return 1
    _sm_tmp=$CONF.tmp.$$
    _sm_rc=0
    : 2>/dev/null > "$_sm_tmp" || _sm_rc=1
    if [ "$_sm_rc" = 0 ] && [ -f "$CONF" ]; then
        _sm_keys=""; for _sm_pair in "$@"; do _sm_keys="$_sm_keys ${_sm_pair%%=*}"; done
        awk -v keys="$_sm_keys" 'BEGIN{n=split(keys,a," "); for(i=1;i<=n;i++) k[a[i]]=1} {for(key in k) if(index($0, key"=")==1) next; print}' "$CONF" > "$_sm_tmp" 2>/dev/null || _sm_rc=1
    fi
    if [ "$_sm_rc" = 0 ]; then
        for _sm_pair in "$@"; do printf '%s\n' "$_sm_pair" >> "$_sm_tmp" 2>/dev/null || { _sm_rc=1; break; }; done
    fi
    if [ "$_sm_rc" = 0 ]; then mv -f "$_sm_tmp" "$CONF" 2>/dev/null || _sm_rc=1; fi
    if [ "$_sm_rc" != 0 ]; then rm -f "$_sm_tmp" 2>/dev/null; else chmod 0644 "$CONF" 2>/dev/null || true; fi
    _lock_release "$_last_lock"
    return "$_sm_rc"
}
state_set() { _atomic_set "$STATE" "$1" "$2"; }
TX="$STATE.tx"
tx_recover() {
    [ -f "$TX" ] || return 0
    o_cc=$(sed -n 's/^OLD_CC=//p' "$TX" 2>/dev/null | tail -1)
    o_q=$(sed -n 's/^OLD_QDISC=//p' "$TX" 2>/dev/null | tail -1)
    [ -n "$o_cc" ] && [ "$o_cc" != UNKNOWN ] && write_verify "$P/sys/net/ipv4/tcp_congestion_control" "$o_cc" >/dev/null 2>&1 || true
    [ -n "$o_q" ] && [ "$o_q" != UNKNOWN ] && write_verify "$P/sys/net/core/default_qdisc" "$o_q" >/dev/null 2>&1 || true
    rm -f "$TX" 2>/dev/null || true
    echo 'TX_RECOVERED=yes'
}
tx_begin() {
    o_cc=$(read_cc); o_q=$(read_qdisc)
    [ -n "$o_cc" ] || o_cc=UNKNOWN; [ -n "$o_q" ] || o_q=UNKNOWN
    { printf 'OLD_CC=%s\nOLD_QDISC=%s\n' "$o_cc" "$o_q"; } > "$TX" 2>/dev/null || true
}
tx_commit() { rm -f "$TX" 2>/dev/null || true; }
# unified result protocol; old functional lines kept for backward compatibility
emit_result() {
    printf 'STATUS=%s\nSUPPORTED=%s\nENABLED=%s\nVERIFIED=%s\nEFFECTIVE=%s\nERROR_CODE=%s\nMESSAGE=%s\n' \
        "${1:-failed}" "${2:-unknown}" "${3:-no}" "${4:-no}" "${5:-unknown}" "${6:-none}" "${7:-}"
}
read_cc() { cat "$P/sys/net/ipv4/tcp_congestion_control" 2>/dev/null | tr -d ' \r\n'; }
read_qdisc() { cat "$P/sys/net/core/default_qdisc" 2>/dev/null | tr -d ' \r\n'; }
orig_ensure() {
    if [ "$(state_get ORIG_SAVED)" != "1" ]; then
        cc=$(read_cc); qd=$(read_qdisc)
        [ -n "$cc" ] || cc=UNKNOWN
        [ -n "$qd" ] || qd=UNKNOWN
        state_set ORIG_TCP_CC "$cc" || return 1
        state_set ORIG_QDISC "$qd" || return 1
        state_set ORIG_SAVED 1 || return 1
    fi
    return 0
}
# write value and read back; rollback to before on failure
write_verify() {
    _wv_file=$1; _wv_want=$2; _wv_before=$(cat "$_wv_file" 2>/dev/null | tr -d ' \r\n')
    printf '%s\n' "$_wv_want" > "$_wv_file" 2>/dev/null || return 1
    _wv_got=$(cat "$_wv_file" 2>/dev/null | tr -d ' \r\n')
    if [ "$_wv_got" != "$_wv_want" ]; then
        [ -n "$_wv_before" ] && printf '%s\n' "$_wv_before" > "$_wv_file" 2>/dev/null
        return 1
    fi
    return 0
}
desired_qdisc() {
    if [ "$(get_conf CAKE)" = "on" ]; then echo cake
    elif [ "$(get_conf BBR)" = "on" ]; then echo fq
    else state_get ORIG_QDISC | sed 's/^UNKNOWN$//'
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
    case "$value" in on|off) ;; *) emit_result failed yes no no unknown "INVALID_${label}_VALUE" "参数非法"; echo "INVALID_${label}_VALUE"; return 2 ;; esac
    [ -w "$file" ] || { emit_result failed no no no unknown "${label}_UNAVAILABLE" "接口不存在或只读"; echo "${label}_UNAVAILABLE"; return 1; }
    if [ "$value" = "on" ]; then want=Y; else want=N; fi
    before=$(cat "$file" 2>/dev/null | tr -d ' \r\n')
    printf '%s\n' "$want" > "$file" 2>/dev/null || { emit_result failed yes no no unknown "${label}_WRITE_FAILED" "写入失败"; echo "${label}_FAILED"; return 1; }
    got=$(feature_now "$file")
    if [ "$got" != "$value" ]; then
        [ -n "$before" ] && printf '%s\n' "$before" > "$file" 2>/dev/null || true
        emit_result failed yes no no unknown "${label}_VERIFY_FAILED" "回读不一致，已尝试回滚"; echo "${label}_FAILED"; return 1
    fi
    if ! set_conf "$label" "$value"; then
        [ -n "$before" ] && printf '%s\n' "$before" > "$file" 2>/dev/null || true
        emit_result failed yes no no unknown "${label}_CONFIG_FAILED" "配置写入失败，已回滚系统接口"; echo "${label}_FAILED"; return 1
    fi
    echo "$label=$value"; emit_result success yes yes yes unknown none "$label 设置并回读成功"
}

damon_reclaim() {
    feature_bool DAMON_RECLAIM "$S/module/damon_reclaim/parameters/enabled" "$1"
}

damon_lru_sort() {
    feature_bool DAMON_LRU_SORT "$S/module/damon_lru_sort/parameters/enabled" "$1"
}

metrics() {
    awk '{print "UPTIME_SEC=" int($1)}' $P/uptime 2>/dev/null
    awk '/^(MemAvailable|SwapTotal|SwapFree):/ {print toupper(substr($1,1,length($1)-1)) "=" int($2/1024)}' $P/meminfo 2>/dev/null
    awk '$1=="some" {print "PRESSURE=" $2 " " $3 " " $4}' $P/pressure/memory 2>/dev/null
    awk '$1=="oom_kill" {print "OOM_KILLS=" $2}' $P/vmstat 2>/dev/null
    awk '/^cpu / {print "CPU_TICKS=" $2+$3+$4+$5+$6+$7+$8+$9; print "IDLE_TICKS=" $5+$6; exit}' $P/stat 2>/dev/null
    printf 'SAMPLE_END=yes\n'
}

snapshot() {
    metrics
    printf 'ACTIVE_LSM=%s\n' "$(cat $S/kernel/security/lsm 2>/dev/null)"
    printf 'BTF_BYTES=%s\n' "$(stat -c %s $S/kernel/btf/vmlinux 2>/dev/null)"
    printf 'FILESYSTEMS=%s\n' "$(awk '{printf "%s ", $NF}' $P/filesystems 2>/dev/null)"
    printf 'LOADED_COUNT=%s\n' "$(awk 'END {print NR}' $P/modules 2>/dev/null)"
    printf 'LOADED=%s\n' "$(awk 'NR <= 80 {printf "%s ", $1}' $P/modules 2>/dev/null)"
    printf 'TCP_AVAILABLE=%s\n' "$(cat $P$S/net/ipv4/tcp_available_congestion_control 2>/dev/null)"
    if [ -r $P/config.gz ] && zcat $P/config.gz 2>/dev/null; then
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
    printf 'KERNEL_RELEASE=%s\n' "$(cat $P$S/kernel/osrelease 2>/dev/null)"
    printf 'KERNEL_LINE=%s\n' "$(cat $P/version 2>/dev/null)"
    printf 'TCP_CONGESTION=%s\n' "$(cat $P$S/net/ipv4/tcp_congestion_control 2>/dev/null)"
    printf 'TCP_AVAILABLE=%s\n' "$(cat $P$S/net/ipv4/tcp_available_congestion_control 2>/dev/null)"
    printf 'DEFAULT_QDISC=%s\n' "$(cat $P$S/net/core/default_qdisc 2>/dev/null)"
    printf 'ZRAM_COMP=%s\n' "$(cat $S/block/zram0/comp_algorithm 2>/dev/null | sed 's/.*\[\([^]]*\)\].*/\1/')"
    printf 'MGLRU=%s\n' "$(cat $S/kernel/mm/lru_gen/enabled 2>/dev/null)"
    printf 'DAMON_RECLAIM_NOW=%s\n' "$(feature_now $S/module/damon_reclaim/parameters/enabled)"
    printf 'DAMON_LRU_SORT_NOW=%s\n' "$(feature_now $S/module/damon_lru_sort/parameters/enabled)"
    [ -r $P/modules ] && printf 'WIFI_DRIVER=%s\n' "$(grep -q '^qca_cld3_kiwi_v2 ' $P/modules 2>/dev/null && echo yes || echo no)"
    printf 'DROIDSPACES_MODULE=%s\n' "$([ -d $D/modules/droidspaces ] && echo yes || echo no)"
    printf 'NTSYNC_DRIVER=%s\n' "$(awk '$2 == "ntsync" {found=1} END {print found ? "yes" : "no"}' "$MISC" 2>/dev/null)"
    printf 'NTSYNC_NODE=%s\n' "$([ -c "$NTSYNC_DEV" ] && echo yes || echo no)"
    printf 'DAMON_RECLAIM_SETTING=%s\n' "$(get_conf DAMON_RECLAIM)"
    printf 'DAMON_LRU_SORT_SETTING=%s\n' "$(get_conf DAMON_LRU_SORT)"
    printf 'BBR_SETTING=%s\n' "$(get_conf BBR)"
    printf 'ORIG_SAVED=%s\n' "$(state_get ORIG_SAVED)"
    printf 'ORIG_TCP_CC=%s\n' "$(state_get ORIG_TCP_CC)"
    printf 'ORIG_QDISC=%s\n' "$(state_get ORIG_QDISC)"
    printf 'ORIG_IP_FORWARD=%s\n' "$(state_get ORIG_IP_FORWARD)"
    printf 'BBR_SUPPORTED=%s\n' "$(case " $(cat "$P$S/net/ipv4/tcp_available_congestion_control" 2>/dev/null) " in *' bbr '*|*' bbr3 '*) echo yes ;; *) echo no ;; esac)"
    printf 'BBR_VERIFIED=%s\n' "$(case "$(read_cc)" in bbr|bbr3) echo yes ;; *) echo no ;; esac)"
    printf 'BBR_EFFECTIVE=unknown\nCAKE_EFFECTIVE=unknown\n'
    printf 'BBR_VERSION=%s\n' "$(get_conf BBR_VERSION)"
    printf 'NTSYNC_SETTING=%s\n' "$(get_conf NTSYNC)"
    case "$(cat $P$S/net/core/default_qdisc 2>/dev/null | tr -d ' \r\n')" in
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
    printf 'FWD_SETTING=%s\n' "$(get_conf FWD_ON)"
    printf 'FWD_PROTO=%s\n' "$(get_conf FWD_PROTO)"
    printf 'FWD_PORT=%s\n' "$(get_conf FWD_PORT)"
    printf 'FWD_TO_IP=%s\n' "$(get_conf FWD_TO_IP)"
    printf 'FWD_TO_PORT=%s\n' "$(get_conf FWD_TO_PORT)"
    printf 'BINFMT_NOW=%s\n' "$(binfmt_now)"
    printf 'BINFMT_QEMU_X86_64=%s\n' "$(get_conf BINFMT_QEMU_X86_64)"
    printf 'BINFMT_BOX64=%s\n' "$(get_conf BINFMT_BOX64)"
    printf 'ORIG_SAVED=%s\n' "$(state_get ORIG_SAVED)"
    printf 'ORIG_TCP_CC=%s\n' "$(state_get ORIG_TCP_CC)"
    printf 'ORIG_QDISC=%s\n' "$(state_get ORIG_QDISC)"
    printf 'ORIG_IP_FORWARD=%s\n' "$(state_get ORIG_IP_FORWARD)"
    printf 'IP_FORWARD=%s\n' "$(ipfwd_now)"
    printf 'IP_FWD_SETTING=%s\n' "$(get_conf IP_FWD)"
    printf 'IP_FWD_NOW=%s\n' "$(case "$(ipfwd_now)" in 1) echo on ;; 0) echo off ;; *) echo unknown ;; esac)"
    printf 'IPFWD_OWNERS=%s\n' "$(tr '\n' ',' < "$IPFWD_OWNERS" 2>/dev/null | sed 's/,$//')"
    printf 'BBR_SUPPORTED=%s\n' "$(case " $(cat "$P/sys/net/ipv4/tcp_available_congestion_control" 2>/dev/null) " in *' bbr '*|*' bbr3 '*) echo yes ;; *) echo no ;; esac)"
    printf 'BBR_VERIFIED=%s\n' "$(case "$(read_cc)" in bbr|bbr3) echo yes ;; *) echo no ;; esac)"
    printf 'BBR_EFFECTIVE=unknown\nCAKE_EFFECTIVE=unknown\nDAMON_RECLAIM_VERIFIED=%s\nDAMON_LRU_SORT_VERIFIED=%s\n' "$(feature_now "$S/module/damon_reclaim/parameters/enabled")" "$(feature_now "$S/module/damon_lru_sort/parameters/enabled")"
    printf 'STATUS_END=yes\n'
}

bbr() {
    tx_recover || true
    avail="$(cat "$P/sys/net/ipv4/tcp_available_congestion_control" 2>/dev/null)"
    case "$1" in
        on)
            want="${2:-$(get_conf BBR_VERSION)}"; [ -n "$want" ] || want=auto
            case "$want" in
                v3|bbr3) target=bbr3 ;;
                v1|bbr) target=bbr ;;
                auto) case " $avail " in *" bbr3 "*) target=bbr3 ;; *" bbr "*) target=bbr ;; *) emit_result failed no no no unknown BBR_UNAVAILABLE "内核未提供 bbr/bbr3"; echo 'BBR_UNAVAILABLE'; exit 1 ;; esac ;;
                *) emit_result failed no no no unknown INVALID_BBR_VERSION "版本参数非法"; echo 'INVALID_BBR_VERSION'; exit 2 ;;
            esac
            case " $avail " in *" $target "*) ;; *) emit_result failed no no no unknown BBR_UNAVAILABLE "$target 不可用"; echo "${target}_UNAVAILABLE"; exit 1 ;; esac
            orig_ensure || { emit_result failed yes no no unknown STATE_WRITE_FAILED "无法保存原始状态"; exit 1; }
            tx_begin; trap 'tx_recover; exit 130' INT TERM HUP
            old_cc=$(read_cc); old_q=$(read_qdisc)
            write_verify "$P/sys/net/ipv4/tcp_congestion_control" "$target" || { emit_result failed yes no no unknown WRITE_FAILED "拥塞控制写入/回读失败"; echo 'BBR_FAILED'; exit 1; }
            if [ "$(get_conf CAKE)" != "on" ]; then
                if ! write_verify "$P/sys/net/core/default_qdisc" fq; then
                    [ -n "$old_cc" ] && printf '%s\n' "$old_cc" > "$P/sys/net/ipv4/tcp_congestion_control" 2>/dev/null
                    emit_result failed yes no no unknown QDISC_WRITE_FAILED "fq 写入/回读失败，已回滚"; echo 'FQ_FAILED'; exit 1
                fi
            fi
            if [ -n "${ACE6_TEST_PAUSE:-}" ]; then sleep "$ACE6_TEST_PAUSE"; fi
            if ! { set_conf BBR on && set_conf BBR_VERSION "$target"; }; then
                [ -n "$old_cc" ] && printf '%s\n' "$old_cc" > "$P/sys/net/ipv4/tcp_congestion_control" 2>/dev/null
                [ -n "$old_q" ] && printf '%s\n' "$old_q" > "$P/sys/net/core/default_qdisc" 2>/dev/null
                emit_result failed yes no no unknown CONFIG_WRITE_FAILED "配置写入失败，系统接口已回滚"; echo 'BBR_FAILED'; exit 1
            fi
            [ -n "$old_q" ] || old_q=UNKNOWN
            state_set LAST_BBR "$target" || true
            tx_commit; trap - INT TERM HUP
            echo 'BBR=on'; emit_result success yes yes yes unknown none "BBR 已设置并回读；实际延迟改善无法验证"
            ;;
        off)
            if [ "$(state_get ORIG_SAVED)" = "1" ]; then
                o_cc=$(state_get ORIG_TCP_CC); o_q=$(state_get ORIG_QDISC)
                old_cc=$(read_cc); old_q=$(read_qdisc)
                [ -n "$o_cc" ] && [ "$o_cc" != UNKNOWN ] && case " $avail " in *" $o_cc "*) write_verify "$P/sys/net/ipv4/tcp_congestion_control" "$o_cc" || { emit_result failed yes no no unknown RESTORE_FAILED "原始拥塞控制恢复失败"; echo 'CUBIC_FAILED'; exit 1; } ;; *) ;; esac
                if [ "$(get_conf CAKE)" = "on" ]; then
                    write_verify "$P/sys/net/core/default_qdisc" cake || { emit_result failed yes no no unknown QDISC_RESTORE_FAILED "CAKE 队列保持失败"; exit 1; }
                elif [ -n "$o_q" ] && [ "$o_q" != UNKNOWN ]; then
                    if ! write_verify "$P/sys/net/core/default_qdisc" "$o_q"; then
                        [ -n "$old_cc" ] && printf '%s\n' "$old_cc" > "$P/sys/net/ipv4/tcp_congestion_control" 2>/dev/null
                        emit_result failed yes no no unknown QDISC_RESTORE_FAILED "原始队列恢复失败，已回滚"; echo 'QDISC_FAILED'; exit 1
                    fi
                fi
            else
                # never modified by module: do not overwrite unknown original values
                echo 'BBR=off'; emit_result success yes no yes unknown none "未记录模块原始值，未改写当前参数"; exit 0
            fi
            set_conf BBR off || { emit_result failed yes no no unknown CONFIG_WRITE_FAILED "配置写入失败"; exit 1; }
            tx_commit; trap - INT TERM HUP
            echo 'BBR=off'; emit_result success yes no yes unknown none "BBR 已关闭；拥塞控制/队列按原始值恢复并回读"
            ;;
        *) emit_result failed yes no no unknown INVALID_BBR_VALUE "参数非法"; echo 'INVALID_BBR_VALUE'; exit 2 ;;
    esac
}

cake() {
    tx_recover || true
    qdisc="$P/sys/net/core/default_qdisc"
    [ -w "$qdisc" ] || { emit_result failed no no no unknown CAKE_UNAVAILABLE "default_qdisc 不可写"; echo 'CAKE_UNAVAILABLE'; exit 1; }
    case "$1" in
        on)
            orig_ensure || { emit_result failed yes no no unknown STATE_WRITE_FAILED "无法保存原始状态"; exit 1; }
            tx_begin; trap 'tx_recover; exit 130' INT TERM HUP
            old=$(read_qdisc)
            write_verify "$qdisc" cake || { emit_result failed yes no no unknown WRITE_FAILED "cake 写入/回读失败"; echo 'CAKE_FAILED'; exit 1; }
            if [ -n "${ACE6_TEST_PAUSE:-}" ]; then sleep "$ACE6_TEST_PAUSE"; fi
            set_conf CAKE on || { write_verify "$qdisc" "$old" || true; tx_commit; emit_result failed yes no no unknown CONFIG_WRITE_FAILED "配置写入失败，已回滚"; exit 1; }
            tx_commit; trap - INT TERM HUP
            echo 'CAKE=on'; emit_result success yes yes yes unknown none "default_qdisc=cake 已回读；各网卡实际队列需 tc 确认"
            ;;
        off)
            o_q=$(state_get ORIG_QDISC)
            if [ "$(get_conf BBR)" = "on" ]; then want=fq
            elif [ -n "$o_q" ] && [ "$o_q" != UNKNOWN ]; then want=$o_q
            else emit_result failed yes no no unknown ORIGINAL_QDISC_UNKNOWN "无原始队列记录，拒绝猜测 fq/pfifo_fast"; echo 'CAKE_FAILED'; exit 1
            fi
            old=$(read_qdisc)
            write_verify "$qdisc" "$want" || { emit_result failed yes no no unknown WRITE_FAILED "恢复队列 $want 失败"; echo 'CAKE_FAILED'; exit 1; }
            set_conf CAKE off || { write_verify "$qdisc" "$old" || true; emit_result failed yes no no unknown CONFIG_WRITE_FAILED "配置写入失败，已回滚"; exit 1; }
            echo 'CAKE=off'; emit_result success yes no yes unknown none "队列按原值/BBR 依赖恢复为 $want 并回读"
            ;;
        *) emit_result failed yes no no unknown INVALID_CAKE_VALUE "参数非法"; echo 'INVALID_CAKE_VALUE'; exit 2 ;;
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
    if [ ! -x "$NFT" ]; then chmod 755 "$NFT" "$MODDIR/bin/nft.bin" "$MODDIR/lib/ld-musl-aarch64.so.1" 2>/dev/null || true; fi
    [ -x "$NFT" ] || { echo 'NETPRIO_NFT_MISSING'; exit 1; }
    if [ "$1" = "off" ]; then
        nft_delete_own inet ace6_prio || { echo 'NETPRIO_DELETE_FAILED'; exit 1; }
        set_conf NETPRIO off || { echo 'NETPRIO_FAILED'; exit 1; }
        echo 'NETPRIO=off'; emit_result success yes no yes unknown none "已移除 ace6_prio 并关闭低延迟"
        return 0
    fi
    uids=$(netprio_uids)
    nprio_rules="$D/ace6_kernel_center.nft.tmp"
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
    } > "$nprio_rules" 2>/dev/null || { echo 'NETPRIO_TMP_FAILED'; exit 1; }
    old_conf=$(get_conf NETPRIO)
    set_conf NETPRIO on || { rm -f "$nprio_rules"; echo 'NETPRIO_FAILED'; exit 1; }
    if ! nft_replace_own inet ace6_prio "$nprio_rules"; then
        rm -f "$nprio_rules"; set_conf NETPRIO "${old_conf:-off}" >/dev/null 2>&1 || true
        echo 'NETPRIO_FAILED'; exit 1
    fi
    rm -f "$nprio_rules" 2>/dev/null || true
    "$NFT" list table inet ace6_prio >/dev/null 2>&1 || { echo 'NETPRIO_VERIFY_FAILED'; exit 1; }
    echo 'NETPRIO=on'; emit_result success yes yes yes unknown none "已应用 ace6_prio 并回读"
}

netprio_apps() {
    apps="$1"
    case "$apps" in *[!A-Za-z0-9._,]*) echo 'INVALID_NETPRIO_APPS'; exit 2 ;; esac
    set_conf NETPRIO_APPS "$apps" || { echo 'NETPRIO_APPS_FAILED'; exit 1; }
    if [ "$(get_conf NETPRIO)" = "on" ]; then
        netprio on >/dev/null 2>&1 || { echo 'NETPRIO_APPS_REAPPLY_FAILED'; exit 1; }
    fi
    echo "NETPRIO_APPS=$apps"
}

valid_ipv4() {
    case "$1" in ''|*[!0-9.]*|.*|*.|*..*) return 1 ;; esac
    oldifs=$IFS; IFS=.; set -- $1; IFS=$oldifs
    [ $# -eq 4 ] || return 1
    for o in "$@"; do case "$o" in ''|*[!0-9]*) return 1 ;; esac; [ "$o" -ge 0 ] && [ "$o" -le 255 ] || return 1; done
    return 0
}
ipfwd_now() { cat "$P/sys/net/ipv4/ip_forward" 2>/dev/null | tr -d ' \r\n'; }
ipfwd_has_owner() { [ -f "$IPFWD_OWNERS" ] && grep -qx "$1" "$IPFWD_OWNERS" 2>/dev/null; }
_ipfwd_drop_owner() {
    grep -v "^$1\$" "$IPFWD_OWNERS" > "$2" 2>/dev/null
    _ido_rc=$?
    if [ "$_ido_rc" -gt 1 ]; then rm -f "$2"; return 1; fi
    return 0
}
ipfwd_remove_owner() {
    owner=$1
    [ -f "$IPFWD_OWNERS" ] || return 0
    case "$IPFWD_OWNERS" in */*) [ -d "${IPFWD_OWNERS%/*}" ] || return 1 ;; esac
    _lock_acquire "$IPFWD_OWNERS" || return 1
    _ipw_rc=0
    if ! _ipfwd_drop_owner "$owner" "$IPFWD_OWNERS.tmp.$$"; then _ipw_rc=1
    elif ! mv -f "$IPFWD_OWNERS.tmp.$$" "$IPFWD_OWNERS" 2>/dev/null; then rm -f "$IPFWD_OWNERS.tmp.$$" 2>/dev/null; _ipw_rc=1; fi
    _lock_release "$IPFWD_OWNERS.lock"
    return "$_ipw_rc"
}
ipfwd_acquire() {
    owner=$1; f="$P/sys/net/ipv4/ip_forward"
    [ -w "$f" ] || return 1
    case "$IPFWD_OWNERS" in */*) [ -d "${IPFWD_OWNERS%/*}" ] || return 1 ;; esac
    _lock_acquire "$IPFWD_OWNERS" || return 1
    _ipw_rc=0
    if [ -z "$(state_get ORIG_IP_FORWARD)" ]; then
        state_set ORIG_IP_FORWARD "$(cat "$f" 2>/dev/null | tr -d ' \r\n')" || _ipw_rc=1
    fi
    if [ "$_ipw_rc" = 0 ]; then
        _ipw_tmp="$IPFWD_OWNERS.tmp.$$"
        : 2>/dev/null > "$_ipw_tmp" || _ipw_rc=1
        if [ "$_ipw_rc" = 0 ]; then
            if [ -f "$IPFWD_OWNERS" ]; then
                _ipfwd_drop_owner "$owner" "$_ipw_tmp" || _ipw_rc=1
            fi
        fi
        if [ "$_ipw_rc" = 0 ]; then printf '%s\n' "$owner" >> "$_ipw_tmp" 2>/dev/null || _ipw_rc=1; fi
        if [ "$_ipw_rc" = 0 ]; then mv -f "$_ipw_tmp" "$IPFWD_OWNERS" 2>/dev/null || _ipw_rc=1; fi
        if [ "$_ipw_rc" != 0 ]; then rm -f "$_ipw_tmp" 2>/dev/null; fi
    fi
    if [ "$_ipw_rc" = 0 ] && [ "$(ipfwd_now)" != "1" ]; then
        if ! write_verify "$f" 1; then
            _ipw_tmp="$IPFWD_OWNERS.tmp.$$"
            if _ipfwd_drop_owner "$owner" "$_ipw_tmp"; then mv -f "$_ipw_tmp" "$IPFWD_OWNERS" 2>/dev/null || rm -f "$_ipw_tmp" 2>/dev/null; else rm -f "$_ipw_tmp" 2>/dev/null; fi
            [ -s "$IPFWD_OWNERS" ] || rm -f "$IPFWD_OWNERS" 2>/dev/null
            _ipw_rc=1
        fi
    fi
    _lock_release "$IPFWD_OWNERS.lock"
    return "$_ipw_rc"
}
ipfwd_release() {
    owner=$1
    case "$IPFWD_OWNERS" in */*) [ -d "${IPFWD_OWNERS%/*}" ] || return 1 ;; esac
    _lock_acquire "$IPFWD_OWNERS" || return 1
    _ipw_rc=0
    if [ -f "$IPFWD_OWNERS" ]; then
        if _ipfwd_drop_owner "$owner" "$IPFWD_OWNERS.tmp.$$"; then mv -f "$IPFWD_OWNERS.tmp.$$" "$IPFWD_OWNERS" 2>/dev/null || _ipw_rc=1; else _ipw_rc=1; fi
    fi
    if [ "$_ipw_rc" = 0 ] && [ ! -s "$IPFWD_OWNERS" ]; then
        orig=$(state_get ORIG_IP_FORWARD)
        if [ "$orig" = "0" ]; then write_verify "$P/sys/net/ipv4/ip_forward" 0 || _ipw_rc=1; fi
        rm -f "$IPFWD_OWNERS" 2>/dev/null || _ipw_rc=1
    fi
    _lock_release "$IPFWD_OWNERS.lock"
    return "$_ipw_rc"
}
ipfwd_release_all() {
    case "$IPFWD_OWNERS" in */*) [ -d "${IPFWD_OWNERS%/*}" ] || return 1 ;; esac
    _lock_acquire "$IPFWD_OWNERS" || return 1
    _ipw_rc=0
    : 2>/dev/null > "$IPFWD_OWNERS" || _ipw_rc=1
    if [ "$_ipw_rc" = 0 ]; then
        orig=$(state_get ORIG_IP_FORWARD)
        if [ "$orig" = "0" ]; then write_verify "$P/sys/net/ipv4/ip_forward" 0 || _ipw_rc=1; fi
        rm -f "$IPFWD_OWNERS" 2>/dev/null || _ipw_rc=1
    fi
    _lock_release "$IPFWD_OWNERS.lock"
    return "$_ipw_rc"
}

ip_forward() {
    case "$1" in on|off) ;; *) emit_result failed yes no no unknown INVALID_IP_FWD_VALUE "参数非法"; echo 'INVALID_IP_FWD_VALUE'; exit 2 ;; esac
    if [ "$1" = on ]; then
        ipfwd_acquire ip_forward || { emit_result failed yes no no unknown IPFWD_FAILED "IP 转发开启/保存失败"; echo 'IP_FWD_FAILED'; exit 1; }
        if ! set_conf IP_FWD on; then ipfwd_release ip_forward >/dev/null 2>&1 || true; emit_result failed yes no no unknown CONFIG_WRITE_FAILED "配置写入失败，已释放 owner"; echo 'IP_FWD_FAILED'; exit 1; fi
        echo 'IP_FWD=on'; emit_result success yes yes yes unknown none "IP 转发已开启并加入 owner；实际值=$(ipfwd_now)"
    else
        if ! ipfwd_release ip_forward; then emit_result failed yes no no unknown IPFWD_RESTORE_FAILED "IP 转发恢复失败"; echo 'IP_FWD_FAILED'; exit 1; fi
        if ! set_conf IP_FWD off; then emit_result failed yes no no unknown CONFIG_WRITE_FAILED "配置写入失败"; echo 'IP_FWD_FAILED'; exit 1; fi
        echo 'IP_FWD=off'; emit_result success yes no yes unknown none "已释放 IP 转发 owner；实际值=$(ipfwd_now)"
    fi
}
nft_delete_own() {
    fam=$1; table=$2
    if [ -x "$NFT" ] && "$NFT" list table "$fam" "$table" >/dev/null 2>&1; then
        "$NFT" delete table "$fam" "$table" >/dev/null 2>&1 || return 1
    fi
    ! "$NFT" list table "$fam" "$table" >/dev/null 2>&1
}
nft_replace_own() {
    _nr_fam=$1; _nr_table=$2; _nr_rules=$3
    _nr_old="$D/ace6_kernel_center.nft.old.$$"; _nr_new="$D/ace6_kernel_center.nft.new.$$"
    _nr_had=0
    if "$NFT" list table "$_nr_fam" "$_nr_table" >/dev/null 2>&1; then
        _nr_had=1; "$NFT" list table "$_nr_fam" "$_nr_table" > "$_nr_old" 2>/dev/null || { rm -f "$_nr_old" "$_nr_new"; return 1; }
    fi
    { [ "$_nr_had" = 1 ] && echo "delete table $_nr_fam $_nr_table"; cat "$_nr_rules"; } > "$_nr_new" 2>/dev/null || { rm -f "$_nr_old" "$_nr_new"; return 1; }
    if "$NFT" -f "$_nr_new" >/dev/null 2>&1 && "$NFT" list table "$_nr_fam" "$_nr_table" >/dev/null 2>&1; then
        rm -f "$_nr_old" "$_nr_new" 2>/dev/null; return 0
    fi
    if [ "$_nr_had" = 1 ]; then "$NFT" -f "$_nr_old" >/dev/null 2>&1 || true; else "$NFT" delete table "$_nr_fam" "$_nr_table" >/dev/null 2>&1 || true; fi
    rm -f "$_nr_old" "$_nr_new" 2>/dev/null; return 1
}
nft_nat_now() {
    if [ ! -x "$NFT" ]; then chmod 755 "$NFT" "$MODDIR/bin/nft.bin" "$MODDIR/lib/ld-musl-aarch64.so.1" 2>/dev/null || true; fi
    [ -x "$NFT" ] || { echo missing; return 0; }
    "$NFT" list table inet ace6_nat >/dev/null 2>&1 && echo on || echo off
}
nft_nat() {
    case "$1" in on|off) ;; *) emit_result failed yes no no unknown INVALID_NFT_NAT_VALUE "参数非法"; echo 'INVALID_NFT_NAT_VALUE'; exit 2 ;; esac
    if [ ! -x "$NFT" ]; then chmod 755 "$NFT" "$MODDIR/bin/nft.bin" "$MODDIR/lib/ld-musl-aarch64.so.1" 2>/dev/null || true; fi
    [ -x "$NFT" ] || { emit_result failed no no no unknown NFT_UNAVAILABLE "nft 工具不可用"; echo 'NFT_NAT_NFT_MISSING'; exit 1; }
    if [ "$1" = "off" ]; then
        set_conf NFT_NAT off || { emit_result failed yes no no unknown CONFIG_WRITE_FAILED "配置写入失败"; echo 'NFT_NAT_FAILED'; exit 1; }
        nft_delete_own inet ace6_nat || { emit_result failed yes no no unknown NFT_DELETE_FAILED "删除 ace6_nat 失败（配置已 off，表仍在）"; echo 'NFT_NAT_DELETE_FAILED'; exit 1; }
        ipfwd_release nft_nat || { emit_result failed yes no no unknown IPFWD_RESTORE_FAILED "IP 转发恢复失败"; echo 'IPFWD_RESTORE_FAILED'; exit 1; }
        echo 'NFT_NAT=off'; emit_result success yes no yes unknown none "已删除本模块 ace6_nat 并释放 IP 转发依赖"
        return 0
    fi
    rules="$D/ace6_kernel_center.nat.rules.$$"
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
    } > "$rules" 2>/dev/null || { emit_result failed yes no no unknown STATE_WRITE_FAILED "规则临时文件失败"; echo 'NFT_NAT_TMP_FAILED'; exit 1; }
    had_owner=0; ipfwd_has_owner nft_nat && had_owner=1
    old_nat=$(get_conf NFT_NAT)
    if ! ipfwd_acquire nft_nat; then rm -f "$rules"; emit_result failed yes no no unknown IPFWD_FAILED "IP 转发开启/保存失败"; echo 'NFT_NAT_IPFWD_FAILED'; exit 1; fi
    if ! set_conf NFT_NAT on; then
        rm -f "$rules"; [ "$had_owner" = 1 ] || ipfwd_release nft_nat >/dev/null 2>&1 || true
        emit_result failed yes yes no unknown CONFIG_WRITE_FAILED "配置写入失败，未改规则"; echo 'NFT_NAT_FAILED'; exit 1
    fi
    if ! nft_replace_own inet ace6_nat "$rules"; then
        rm -f "$rules"; set_conf NFT_NAT "${old_nat:-off}" >/dev/null 2>&1 || true
        [ "$had_owner" = 1 ] || ipfwd_release nft_nat >/dev/null 2>&1 || true
        emit_result failed yes no no unknown NFT_APPLY_FAILED "ace6_nat 应用失败，旧表已保留/回滚"; echo 'NFT_NAT_FAILED'; exit 1
    fi
    rm -f "$rules" 2>/dev/null || true
    echo 'NFT_NAT=on'; emit_result success yes yes yes unknown none "已原子替换 ace6_nat 并回读；不触碰 netd 表"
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
            [ -x "$NFT" ] || { emit_result failed yes no no unknown NFT_UNAVAILABLE "nft 工具不可用，无法删除 ace6_fwd"; echo 'FWD_FAILED'; exit 1; }
            set_conf FWD_ON off || { emit_result failed yes no no unknown CONFIG_WRITE_FAILED "配置写入失败"; echo 'FWD_FAILED'; exit 1; }
            nft_delete_own inet ace6_fwd || { emit_result failed yes no no unknown NFT_DELETE_FAILED "删除 ace6_fwd 失败（配置已 off，表仍在）"; echo 'FWD_DELETE_FAILED'; exit 1; }
            ipfwd_release nft_forward || { emit_result failed yes no no unknown IPFWD_RESTORE_FAILED "IP 转发恢复失败"; echo 'FWD_FAILED'; exit 1; }
            echo 'FWD=cleared'; emit_result success yes no yes unknown none "已删除本模块 ace6_fwd 并释放 IP 转发 owner，不触碰其他表"
            return 0
            ;;
        set)
            proto="$2"; port="$3"; ip="$4"; dport="$5"
            case "$proto" in tcp|udp) ;; *) emit_result failed yes no no unknown INVALID_FWD_PROTO "协议仅 tcp/udp"; echo 'INVALID_FWD_PROTO'; exit 2 ;; esac
            case "$port" in ''|*[!0-9]*) emit_result failed yes no no unknown INVALID_FWD_PORT "端口非法"; echo 'INVALID_FWD_PORT'; exit 2 ;; esac
            { [ "$port" -ge 1 ] && [ "$port" -le 65535 ]; } 2>/dev/null || { emit_result failed yes no no unknown INVALID_FWD_PORT "端口范围"; echo 'INVALID_FWD_PORT'; exit 2; }
            valid_ipv4 "$ip" || { emit_result failed yes no no unknown INVALID_FWD_IP "IPv4 地址非法"; echo 'INVALID_FWD_IP'; exit 2; }
            case "$dport" in ''|*[!0-9]*) emit_result failed yes no no unknown INVALID_FWD_TO_PORT "目标端口非法"; echo 'INVALID_FWD_TO_PORT'; exit 2 ;; esac
            { [ "$dport" -ge 1 ] && [ "$dport" -le 65535 ]; } 2>/dev/null || { emit_result failed yes no no unknown INVALID_FWD_TO_PORT "目标端口范围"; echo 'INVALID_FWD_TO_PORT'; exit 2; }
            if [ ! -x "$NFT" ]; then chmod 755 "$NFT" "$MODDIR/bin/nft.bin" "$MODDIR/lib/ld-musl-aarch64.so.1" 2>/dev/null || true; fi
            [ -x "$NFT" ] || { emit_result failed no no no unknown NFT_UNAVAILABLE "nft 工具不可用"; echo 'NFT_UNAVAILABLE'; exit 1; }
            rules="$D/ace6_kernel_center.fwd.rules.$$"
            {
                echo 'table inet ace6_fwd {'
                echo '    chain prerouting {'
                echo '        type nat hook prerouting priority dstnat; policy accept;'
                echo "        $proto dport $port dnat ip to $ip:$dport"
                echo '    }'
                echo '}'
            } > "$rules" 2>/dev/null || { emit_result failed yes no no unknown STATE_WRITE_FAILED "规则临时文件失败"; echo 'FWD_TMP_FAILED'; exit 1; }
            had_owner=0; ipfwd_has_owner nft_forward && had_owner=1
            old_on=$(get_conf FWD_ON); old_proto=$(get_conf FWD_PROTO); old_port=$(get_conf FWD_PORT); old_ip=$(get_conf FWD_TO_IP); old_dport=$(get_conf FWD_TO_PORT)
            restore_fwd_conf() { set_conf_many FWD_ON="${old_on:-off}" FWD_PROTO="${old_proto:-}" FWD_PORT="${old_port:-}" FWD_TO_IP="${old_ip:-}" FWD_TO_PORT="${old_dport:-}" >/dev/null 2>&1 || true; }
            if ! ipfwd_acquire nft_forward; then rm -f "$rules"; emit_result failed yes no no unknown IPFWD_FAILED "IP 转发开启/保存失败"; echo 'FWD_FAILED'; exit 1; fi
            if ! set_conf_many FWD_ON=on FWD_PROTO="$proto" FWD_PORT="$port" FWD_TO_IP="$ip" FWD_TO_PORT="$dport"; then restore_fwd_conf; rm -f "$rules"; [ "$had_owner" = 1 ] || ipfwd_release nft_forward >/dev/null 2>&1 || true; emit_result failed yes yes no unknown CONFIG_WRITE_FAILED "配置写入失败，未改规则"; echo 'FWD_FAILED'; exit 1; fi
            if ! nft_replace_own inet ace6_fwd "$rules"; then restore_fwd_conf; rm -f "$rules"; [ "$had_owner" = 1 ] || ipfwd_release nft_forward >/dev/null 2>&1 || true; emit_result failed yes no no unknown NFT_APPLY_FAILED "端口转发应用失败，旧规则已保留/回滚"; echo 'FWD_FAILED'; exit 1; fi
            rm -f "$rules" 2>/dev/null || true
            echo 'FWD=set'; emit_result success yes yes yes unknown none "已原子替换 ace6_fwd 并加入 IP 转发 owner；不触碰其他表"
            ;;
        *) emit_result failed yes no no unknown INVALID_FWD_OP "参数非法"; echo 'INVALID_FWD_OP'; exit 2 ;;
    esac
}
binfmt_key() {
    case "$1" in qemu-x86_64) echo BINFMT_QEMU_X86_64 ;; box64) echo BINFMT_BOX64 ;; *) echo '' ;; esac
}
binfmt_now() {
    [ -e "$BINFMT_DIR/register" ] || { echo missing; return 0; }
    found=0
    for n in ace6-box64 ace6-qemu-x86_64; do
        [ -e "$BINFMT_DIR/$n" ] || continue
        grep -q '^enabled' "$BINFMT_DIR/$n" 2>/dev/null && found=1
    done
    [ "$found" = 1 ] && echo on || echo off
}
binfmt() {
    op="$1"; kind="$2"; path="$3"
    case "$kind" in qemu-x86_64|box64) ;; *) echo 'INVALID_BINFMT_KIND'; exit 2 ;; esac
    name="ace6-$kind"
    key=$(binfmt_key "$kind")
    [ -n "$key" ] || { echo 'INVALID_BINFMT_KIND'; exit 2; }
    if [ "$op" = "register" ]; then
        [ -e "$BINFMT_DIR/register" ] || { echo 'BINFMT_MISC_UNAVAILABLE'; exit 1; }
        case "$path" in /*) ;; *) echo 'INVALID_BINFMT_PATH'; exit 2 ;; esac
        [ -x "$path" ] || { echo 'BINFMT_INTERPRETER_NOT_EXECUTABLE'; exit 1; }
        magic='\x7f\x45\x4c\x46\x02\x01\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x02\x00\x3e\x00'
        mask='\xff\xff\xff\xff\xff\xff\xff\x00\xff\xff\xff\xff\xff\xff\xff\xff\xfe\xff\xff\xff'
        if [ -e "$BINFMT_DIR/$name" ]; then
            printf '%s\n' '-1' > "$BINFMT_DIR/$name" 2>/dev/null || true
        fi
        printf '%s\n' ":${name}:M:0:${magic}:${mask}:${path}:F" > "$BINFMT_DIR/register" 2>/dev/null || { echo 'BINFMT_REGISTER_FAILED'; exit 1; }
        _bf_try=0
        while [ "$_bf_try" -lt 20 ]; do
            grep -q '^enabled' "$BINFMT_DIR/$name" 2>/dev/null && break
            _bf_try=$((_bf_try + 1))
            sleep 0.05 2>/dev/null || sleep 1
        done
        grep -q '^enabled' "$BINFMT_DIR/$name" 2>/dev/null || { echo 'BINFMT_VERIFY_FAILED'; exit 1; }
        set_conf "$key" "$path" || { emit_result failed yes no no unknown BINFMT_FAILED "配置写入失败"; echo 'BINFMT_FAILED'; exit 1; }
        echo "BINFMT=$kind"; emit_result success yes yes yes unknown none "binfmt 注册并回读"
        return 0
    fi
    if [ "$op" = "remove" ]; then
        if [ -e "$BINFMT_DIR/$name" ]; then
            printf '%s\n' '-1' > "$BINFMT_DIR/$name" 2>/dev/null || { echo 'BINFMT_REMOVE_FAILED'; exit 1; }
            grep -q '^enabled' "$BINFMT_DIR/$name" 2>/dev/null && { echo 'BINFMT_REMOVE_FAILED'; exit 1; }
        fi
        set_conf "$key" "" || { emit_result failed yes no no unknown BINFMT_FAILED "配置写入失败"; echo 'BINFMT_FAILED'; exit 1; }
        echo 'BINFMT=off'; emit_result success yes no yes unknown none "已移除本模块 binfmt 条目"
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
weaknet_path() { echo "$P/sys/net/ipv4/$1"; }
weaknet_now() {
    any=0; match=1; matched=0
    for k in $WEAKNET_KEYS; do
        f=$(weaknet_path "$k"); [ -e "$f" ] || continue
        any=1
        if [ "$(cat "$f" 2>/dev/null | tr -d ' \r\n')" = "$(weaknet_target "$k")" ]; then matched=$((matched+1)); else match=0; fi
    done
    [ "$any" = 1 ] || { echo missing; return 0; }
    if [ "$match" = 1 ]; then echo on
    elif [ "$(get_conf WEAKNET)" = "on" ] && [ "$matched" -gt 0 ]; then echo partial
    else echo off; fi
}
weaknet() {
    case "$1" in on|off) ;; *) emit_result failed yes no no unknown INVALID_WEAKNET_VALUE "参数非法"; echo 'INVALID_WEAKNET_VALUE'; exit 2 ;; esac
    if [ "$1" = "on" ]; then
        avail=0; missing=''
        for k in $WEAKNET_KEYS; do [ -e "$(weaknet_path "$k")" ] && avail=$((avail+1)) || missing="$missing $k"; done
        [ "$avail" -gt 0 ] || { emit_result failed no no no unknown WEAKNET_UNSUPPORTED "内核没有弱网相关 sysctl"; echo 'WEAKNET_UNSUPPORTED'; exit 1; }
        if [ ! -f "$WEAKNET_PREV" ]; then
            tmp=$WEAKNET_PREV.tmp.$$
            : > "$tmp" 2>/dev/null || { emit_result failed yes no no unknown STATE_WRITE_FAILED "无法创建备份"; exit 1; }
            for k in $WEAKNET_KEYS; do
                f=$(weaknet_path "$k"); [ -e "$f" ] || continue
                printf '%s=%s\n' "$k" "$(cat "$f" 2>/dev/null | tr -d ' \r\n')" >> "$tmp" 2>/dev/null || { rm -f "$tmp"; emit_result failed yes no no unknown STATE_WRITE_FAILED "备份写入失败"; exit 1; }
            done
            mv -f "$tmp" "$WEAKNET_PREV" 2>/dev/null || { rm -f "$tmp"; emit_result failed yes no no unknown STATE_WRITE_FAILED "备份替换失败"; exit 1; }
        fi
        applied=0; failed=''
        for k in $WEAKNET_KEYS; do
            f=$(weaknet_path "$k"); [ -e "$f" ] || continue
            want=$(weaknet_target "$k")
            if write_verify "$f" "$want"; then applied=$((applied+1)); else failed="$failed $k"; fi
        done
        if [ -n "$failed" ]; then
            while IFS='=' read -r k v; do [ -n "$k" ] || continue; f=$(weaknet_path "$k"); [ -e "$f" ] && [ -n "$v" ] && printf '%s\n' "$v" > "$f" 2>/dev/null; done < "$WEAKNET_PREV"
            set_conf WEAKNET off || true
            emit_result failed yes no no unknown WEAKNET_PARTIAL_FAILED "写入/回读失败并已回滚：$failed"
            echo 'WEAKNET=off'; exit 1
        fi
        set_conf WEAKNET on || { emit_result failed yes no no unknown CONFIG_WRITE_FAILED "配置写入失败"; exit 1; }
        echo 'WEAKNET=on'
        if [ -n "$missing" ]; then emit_result success yes yes yes unknown none "已应用 $applied 项；内核缺失:$missing"; echo "WEAKNET_MISSING=$missing"
        else emit_result success yes yes yes unknown none "全部 $applied 项已写入并回读"; fi
    else
        failed=''
        if [ -f "$WEAKNET_PREV" ]; then
            while IFS='=' read -r k v; do
                [ -n "$k" ] || continue
                f=$(weaknet_path "$k"); [ -e "$f" ] || continue
                [ -n "$v" ] || continue
                write_verify "$f" "$v" || failed="$failed $k"
            done < "$WEAKNET_PREV"
        fi
        set_conf WEAKNET off || true
        echo 'WEAKNET=off'
        if [ -n "$failed" ]; then emit_result failed yes no no unknown WEAKNET_RESTORE_FAILED "恢复失败，保留原值备份以便重试：$failed"; exit 1; fi
        rm -f "$WEAKNET_PREV" 2>/dev/null || true
        emit_result success yes no yes unknown none "弱网参数已恢复原始值并回读"
    fi
}

ntsync() {
    case "$1" in
        on)
            minor=$(awk '$2 == "ntsync" {print $1; exit}' "$MISC" 2>/dev/null)
            [ -n "$minor" ] || { echo 'NTSYNC_DRIVER_MISSING'; exit 1; }
            created=0
            if [ ! -c "$NTSYNC_DEV" ]; then
                mknod "$NTSYNC_DEV" c 10 "$minor" || { echo 'NTSYNC_NODE_FAILED'; exit 1; }
                created=1
                : > "$MARK" 2>/dev/null || { rm -f "$NTSYNC_DEV"; echo 'NTSYNC_NODE_FAILED'; exit 1; }
            fi
            chmod 0666 "$NTSYNC_DEV" 2>/dev/null || true
            if ! set_conf NTSYNC on; then
                if [ "$created" = 1 ]; then rm -f "$NTSYNC_DEV" "$MARK" 2>/dev/null || true; fi
                emit_result failed yes no no unknown NTSYNC_FAILED "配置写入失败"; echo 'NTSYNC_FAILED'; exit 1
            fi
            echo 'NTSYNC=on'; emit_result success yes yes yes unknown none "NTsync 节点创建/权限已回读"
            ;;
        off)
            if [ -f "$MARK" ] && [ -c "$NTSYNC_DEV" ]; then
                rm -f "$NTSYNC_DEV" || { echo 'NTSYNC_REMOVE_FAILED'; exit 1; }
                [ -c "$NTSYNC_DEV" ] && { echo 'NTSYNC_REMOVE_FAILED'; exit 1; }
            fi
            rm -f "$MARK"
            if ! set_conf NTSYNC off; then emit_result failed yes no no unknown NTSYNC_FAILED "配置写入失败"; echo 'NTSYNC_FAILED'; exit 1; fi
            echo 'NTSYNC=off'; emit_result success yes no yes unknown none "仅移除本模块创建/标记的节点"
            ;;
        *) echo 'INVALID_NTSYNC_VALUE'; exit 2 ;;
    esac
}

netdiag() {
    echo '== TCP / 默认队列 =='
    printf 'cc=%s qdisc=%s\n' "$(cat $P$S/net/ipv4/tcp_congestion_control 2>/dev/null)" "$(cat $P$S/net/core/default_qdisc 2>/dev/null)"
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
        printf '%s=%s\n' "$k" "$(cat $P$S/net/ipv4/$k 2>/dev/null)"
    done
    echo '== 设备节点 =='
    for d in /dev/ntsync /dev/kvm /dev/net/tun /dev/fuse /dev/ttyUSB0 /dev/ttyACM0; do
        [ -e "$d" ] && echo "$d 存在" || echo "$d 不存在"
    done
    echo '== binfmt_misc =='
    ls $P$S/fs/binfmt_misc 2>/dev/null | tr '\n' ' '; echo
    echo '== 可挂载文件系统 =='
    grep -E 'cifs|nfs|iso9660|udf|btrfs|xfs|ntfs3|exfat|f2fs|ext4|squashfs|overlay' $P/filesystems 2>/dev/null | awk '{print $NF}' | tr '\n' ' '; echo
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
        flowtable)
            cat <<'EOF'
# nft flowtable/offload 模板（需 CONFIG_NF_FLOW_TABLE=y + CONFIG_NFT_FLOW_OFFLOAD=y）
# 只打印，不自动应用；devices 必须改成实际存在的网桥/网卡（示例 br-ace6）。
# 仅对已建立连接生效；是否真正硬件卸载取决于驱动与设备。
table inet ace6_flow {
    flowtable ft {
        hook ingress priority 0;
        devices = { br-ace6 };
    }
    chain forward {
        type filter hook forward priority filter; policy accept;
        ip protocol { tcp, udp } flow add @ft
    }
}
EOF
            ;;
        synproxy)
            cat <<'EOF'
# nft SYNPROXY 模板（需 CONFIG_NFT_SYNPROXY=y + CONFIG_NETFILTER_SYNPROXY=y + CONFIG_SYN_COOKIES=y）
# 只打印，不自动应用；dport/接口按实际修改；仅用于需要抗 SYN 泛洪的对外 TCP 服务。
table inet ace6_syn {
    chain input {
        type filter hook input priority filter; policy accept;
        ct state invalid drop
        tcp flags syn tcp option maxseg size set rt mtu
        tcp flags syn tcp dport 22 synproxy mss 1460 wscale 7 timestamp sack-perm
    }
}
EOF
            ;;
        bridge)
            cat <<'EOF'
# nft bridge 族模板（需 CONFIG_NF_TABLES_BRIDGE=y + CONFIG_NFT_BRIDGE_META=y；BRIDGE_NETFILTER 未启用）
# 只打印，不自动应用；按实际网桥/MAC/VLAN 修改；bridge 族是二层规则，普通 NAT 不依赖它。
table bridge ace6_bridge {
    chain input {
        type filter hook input priority filter; policy accept;
        # 示例：仅允许 br-ace6 上指定源 MAC 的以太帧
        # meta iifname "br-ace6" ether saddr 02:00:00:00:00:01 accept
    }
}
EOF
            ;;
        *) echo 'usage: control.sh nft_template ingress|arp|fib|flowtable|synproxy|bridge'; exit 2 ;;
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

restore_all() {
    rfail=''
    avail=$(cat "$P/sys/net/ipv4/tcp_available_congestion_control" 2>/dev/null)
    if [ "$(state_get ORIG_SAVED)" = "1" ]; then
        o_cc=$(state_get ORIG_TCP_CC); o_q=$(state_get ORIG_QDISC)
        if [ -n "$o_cc" ] && [ "$o_cc" != UNKNOWN ]; then
            case " $avail " in *" $o_cc "*) write_verify "$P/sys/net/ipv4/tcp_congestion_control" "$o_cc" || rfail="$rfail cc" ;; esac
        fi
        if [ -n "$o_q" ] && [ "$o_q" != UNKNOWN ]; then write_verify "$P/sys/net/core/default_qdisc" "$o_q" || rfail="$rfail qdisc"; fi
    fi
    if [ -f "$WEAKNET_PREV" ]; then ( weaknet off ) >/dev/null 2>&1 || rfail="$rfail weaknet"; fi
    if [ -x "$NFT" ]; then
        nft_delete_own inet ace6_nat >/dev/null 2>&1 || rfail="$rfail nft_nat"
        nft_delete_own inet ace6_fwd >/dev/null 2>&1 || rfail="$rfail nft_fwd"
        nft_delete_own inet ace6_prio >/dev/null 2>&1 || rfail="$rfail nft_prio"
    else
        case "$(get_conf NFT_NAT)$(get_conf FWD_ON)$(get_conf NETPRIO)" in *on*) rfail="$rfail nft_unavailable" ;; esac
    fi
    if [ -f "$IPFWD_OWNERS" ]; then
        ipfwd_release_all >/dev/null 2>&1 || rfail="$rfail ipfwd"
    fi
    if [ -f "$MARK" ] && [ -c "$NTSYNC_DEV" ]; then
        rm -f "$NTSYNC_DEV" 2>/dev/null || rfail="$rfail ntsync"
        [ -c "$NTSYNC_DEV" ] && rfail="$rfail ntsync"
    fi
    if [ -d "$BINFMT_DIR" ]; then
        for n in ace6-box64 ace6-qemu-x86_64; do
            [ -e "$BINFMT_DIR/$n" ] || continue
            printf '%s\n' '-1' > "$BINFMT_DIR/$n" 2>/dev/null || { rfail="$rfail binfmt"; continue; }
            grep -q '^enabled' "$BINFMT_DIR/$n" 2>/dev/null && rfail="$rfail binfmt"
        done
    else
        case "$(get_conf BINFMT_BOX64)$(get_conf BINFMT_QEMU_X86_64)" in */*) rfail="$rfail binfmt" ;; esac
    fi
    if [ -n "$rfail" ]; then
        echo "RESTORE_ERRORS=$rfail"
        emit_result failed yes no no unknown RESTORE_FAILED "恢复原始值失败，保留状态/配置以便重试：$rfail"
        echo 'RESTORED=no'
        return 1
    fi
    if [ -n "${ACE6_TEST_PAUSE:-}" ]; then sleep "$ACE6_TEST_PAUSE"; fi
    rm -f "$CONF" "$STATE" "$MARK" "$WEAKNET_PREV" "$IPFWD_OWNERS" 2>/dev/null || true
    echo 'RESTORED=yes'; emit_result success yes no yes unknown none "已按记录恢复并清理模块自有项"
}
cfg_symbol() {
    # read-only kernel config check; never guess normal when unavailable
    if [ -r "$P/config.gz" ]; then
        v=$(zcat "$P/config.gz" 2>/dev/null | grep -m1 "^CONFIG_$1=" | sed 's/.*=//')
        if [ -n "$v" ]; then echo "$v"; return 0; fi
        if zcat "$P/config.gz" 2>/dev/null | grep -q "^# CONFIG_$1 is not set"; then echo n; return 0; fi
        echo missing; return 0
    fi
    echo unknown
}
diagnose() {
    cc=$(read_cc); qd=$(read_qdisc); avail=$(cat "$P/sys/net/ipv4/tcp_available_congestion_control" 2>/dev/null)
    printf 'CHECK|RESULT|VALUE|EXPECTED|EVIDENCE|FIX\n'
    case " $avail " in *" bbr "*|*" bbr3 "*) printf 'BBR|normal|%s|可用|%s|无\n' "$cc" "$P/sys/net/ipv4/tcp_available_congestion_control" ;; *) printf 'BBR|unsupported|%s|内核需 bbr/bbr3|%s|换内核或不用\n' "$cc" "$P/sys/net/ipv4/tcp_available_congestion_control" ;; esac
    case "$(get_conf BBR)" in on) [ "$cc" = bbr ] || [ "$cc" = bbr3 ] && printf 'BBR_CONFIG|normal|%s|on/回读匹配|config+sysfs|无\n' "$cc" || printf 'BBR_CONFIG|abnormal|%s|期望 bbr/bbr3|config+sysfs|重新开启或检查写入\n' "$cc" ;; off) printf 'BBR_CONFIG|normal|off|off|config|无\n' ;; '') printf 'BBR_CONFIG|unverifiable|未设置|未设置|config|未管理\n' ;; esac
    if [ "$(get_conf CAKE)" = on ] && [ "$qd" != cake ]; then printf 'CAKE|abnormal|%s|cake|config+default_qdisc|重新开启 CAKE\n' "$qd"; else printf 'CAKE|normal|%s|cake=on 或未启用|default_qdisc|无\n' "$qd"; fi
    wn=$(weaknet_now); printf 'WEAKNET|%s|%s|on/partial/off/missing|sysctl|重新应用/检查内核参数\n' "$([ "$wn" = on ] && echo normal || ([ "$wn" = missing ] && echo unsupported || echo warning))" "$wn"
    nat=$(nft_nat_now); printf 'NFT_NAT|%s|%s|on/off/missing|nft table|检查 nft/规则\n' "$([ "$nat" = missing ] && echo unsupported || echo normal)" "$nat"
    printf 'IP_FORWARD|normal|%s|0/1|%s|由 NAT/独立 IP_FWD 开关按 owner 开启时保存/恢复\n' "$(ipfwd_now)" "$P/sys/net/ipv4/ip_forward"
    if [ "$(get_conf IP_FWD)" = on ] && [ "$(ipfwd_now)" != 1 ]; then printf 'IP_FWD|abnormal|%s|期望 1|config+sysfs|重新开启 IP 转发开关\n' "$(ipfwd_now)"; elif [ "$(get_conf IP_FWD)" = on ]; then printf 'IP_FWD|normal|%s|on/回读匹配|config+sysfs|无\n' "$(ipfwd_now)"; else printf 'IP_FWD|normal|%s|off/未设置|config+sysfs|无\n' "$(get_conf IP_FWD)"; fi
    # NAT/FWD config-vs-table consistency and IP_FORWARD owner consistency (read-only).
    natnow=$(nft_nat_now); natset=$(get_conf NFT_NAT)
    case "$natnow:$natset" in
        on:on) printf 'NFT_NAT_STATE|normal|on|on|nft+config|无\n' ;;
        off:off|off:'') printf 'NFT_NAT_STATE|normal|off|off/未设置|nft+config|无\n' ;;
        on:off|on:'') printf 'NFT_NAT_STATE|warning|on|配置未保存|nft+config|重新开启 NAT 或清除\n' ;;
        off:on) printf 'NFT_NAT_STATE|abnormal|off|期望 on|nft+config|重启会恢复；重新开启或检查 nft\n' ;;
        missing:on) printf 'NFT_NAT_STATE|unsupported|missing|nft 不可用|nft+config|检查模块 nft 工具\n' ;;
        missing:off|missing:'') printf 'NFT_NAT_STATE|normal|missing|off/未设置|nft+config|无\n' ;;
        *) printf 'NFT_NAT_STATE|warning|%s|on/off|nft+config|检查配置\n' "$natnow" ;;
    esac
    fnow=$(nft_forward_now); fset=$(get_conf FWD_ON)
    case "$fnow:$fset" in
        on:on) printf 'FWD_STATE|normal|on|on|nft+config|无\n' ;;
        off:off|off:'') printf 'FWD_STATE|normal|off|off/未设置|nft+config|无\n' ;;
        on:off|on:'') printf 'FWD_STATE|warning|on|配置未保存|nft+config|重新应用端口转发或清除\n' ;;
        off:on) printf 'FWD_STATE|abnormal|off|期望 on|nft+config|重启会恢复；重新应用或清除\n' ;;
        missing:on) printf 'FWD_STATE|unsupported|missing|nft 不可用|nft+config|检查模块 nft 工具\n' ;;
        missing:off|missing:'') printf 'FWD_STATE|normal|missing|off/未设置|nft+config|无\n' ;;
        *) printf 'FWD_STATE|warning|%s|on/off|nft+config|检查配置\n' "$fnow" ;;
    esac
    owners=$(tr '\n' ',' < "$IPFWD_OWNERS" 2>/dev/null | sed 's/,$//')
    if [ -n "$owners" ] && [ "$(ipfwd_now)" != 1 ]; then printf 'IP_FWD_OWNERS|abnormal|%s|1/owner 存在但未开启|owner+sysfs|重新应用 owner 或恢复\n' "$owners"
    elif [ -n "$owners" ]; then printf 'IP_FWD_OWNERS|normal|%s|owner 存在且 ip_forward=1|owner+sysfs|无\n' "$owners"
    elif [ "$(get_conf IP_FWD)" = on ]; then printf 'IP_FWD_OWNERS|abnormal|none|配置 on 应有 ip_forward owner|config+owner|重新开启 IP 转发开关\n'
    elif [ "$(ipfwd_now)" = 1 ] && [ "$(state_get ORIG_IP_FORWARD)" = 0 ]; then printf 'IP_FWD_OWNERS|warning|%s|ip_forward=1 但无 owner|sysfs+state|可能被系统/其它应用开启；本模块不拥有\n' "$(ipfwd_now)"
    else printf 'IP_FWD_OWNERS|normal|%s|无 owner|owner+sysfs|无\n' "${owners:-none}"; fi
    # binfmt / ntsync / DAMON config-vs-runtime consistency (read-only).
    _bf_cfg=""; _bf_en=""
    [ -n "$(get_conf BINFMT_QEMU_X86_64)" ] && _bf_cfg="qemu"
    [ -n "$(get_conf BINFMT_BOX64)" ] && _bf_cfg="${_bf_cfg:+$_bf_cfg,}box64"
    grep -q '^enabled' "$BINFMT_DIR/ace6-qemu-x86_64" 2>/dev/null && _bf_en="qemu"
    grep -q '^enabled' "$BINFMT_DIR/ace6-box64" 2>/dev/null && _bf_en="${_bf_en:+$_bf_en,}box64"
    if [ ! -e "$BINFMT_DIR/register" ]; then
        if [ -n "$_bf_cfg" ]; then printf 'BINFMT_STATE|unsupported|missing|已配置:%s|binfmt+config|检查内核 binfmt_misc 挂载\n' "$_bf_cfg"
        else printf 'BINFMT_STATE|normal|missing|未配置|binfmt+config|无\n'; fi
    elif [ "$_bf_cfg" = "$_bf_en" ]; then
        printf 'BINFMT_STATE|normal|%s|配置与启用条目一致|binfmt+config|无\n' "${_bf_en:-none}"
    elif [ -n "$_bf_cfg" ] && [ -z "$_bf_en" ]; then
        printf 'BINFMT_STATE|abnormal|none|配置:%s|binfmt+config|重新注册或清除配置\n' "$_bf_cfg"
    elif [ -z "$_bf_cfg" ] && [ -n "$_bf_en" ]; then
        printf 'BINFMT_STATE|warning|%s|条目启用但配置无记录|binfmt+config|确认是否本模块注册\n' "$_bf_en"
    else
        printf 'BINFMT_STATE|abnormal|cfg=%s en=%s|部分一致|binfmt+config|重新注册或清除配置\n' "$_bf_cfg" "$_bf_en"
    fi
    _nset=$(get_conf NTSYNC)
    _ndrv=$(awk '$2 == "ntsync" {f=1} END {print f ? "yes" : "no"}' "$MISC" 2>/dev/null)
    _nnode=no; [ -c "$NTSYNC_DEV" ] && _nnode=yes
    if [ "$_ndrv" != yes ]; then
        if [ "$_nset" = on ]; then printf 'NTSYNC_STATE|unsupported|driver=no node=%s|驱动未注册|misc+dev|内核未编入或未注册 ntsync\n' "$_nnode"
        else printf 'NTSYNC_STATE|normal|driver=no node=%s|未配置|misc+dev|无\n' "$_nnode"; fi
    else
        case "$_nset:$_nnode" in
            on:yes) printf 'NTSYNC_STATE|normal|node=yes|开关 on 且节点存在|config+dev|无\n' ;;
            on:no) printf 'NTSYNC_STATE|abnormal|node=no|开关 on 应创建节点|config+dev|重新开启 NTSYNC 或检查 /dev 权限\n' ;;
            off:yes) printf 'NTSYNC_STATE|warning|node=yes|设置 off 但节点存在|config+dev|模块外创建或上次残留；确认归属\n' ;;
            off:no|'':no) printf 'NTSYNC_STATE|normal|node=no|未启用|config+dev|无\n' ;;
            '':yes) printf 'NTSYNC_STATE|warning|node=yes|节点存在但配置无记录|config+dev|确认是否本模块创建\n' ;;
            *) printf 'NTSYNC_STATE|warning|setting=%s node=%s|on/off|config+dev|检查状态\n' "${_nset:-未设置}" "$_nnode" ;;
        esac
    fi
    for pair in "DAMON_RECLAIM:damon_reclaim" "DAMON_LRU_SORT:damon_lru_sort"; do
        _dk=${pair%%:*}; _dm=${pair#*:}
        _ds=$(get_conf "$_dk"); _dn=$(feature_now "$S/module/$_dm/parameters/enabled")
        case "$_ds:$_dn" in
            on:on) printf '%s_STATE|normal|on|开关 on 且运行 on|config+sysfs|无\n' "$_dk" ;;
            on:off) printf '%s_STATE|abnormal|off|开关 on 但运行 off|config+sysfs|重新开启或检查参数写入\n' "$_dk" ;;
            on:missing) printf '%s_STATE|unsupported|missing|开关 on 但参数不存在|config+sysfs|内核未编入或节点缺失\n' "$_dk" ;;
            off:on|'':on) printf '%s_STATE|warning|on|运行 on 但配置 %s|config+sysfs|系统/外部开启；确认归属\n' "$_dk" "${_ds:-未记录}" ;;
            off:off|'':off|off:missing|'':missing) printf '%s_STATE|normal|%s|未启用|config+sysfs|无\n' "$_dk" "${_dn}" ;;
            *) printf '%s_STATE|warning|setting=%s runtime=%s|on/off/missing|config+sysfs|检查状态\n' "$_dk" "${_ds:-未设置}" "$_dn" ;;
        esac
    done
    for pair in "NFT_FLOW_TABLE:NF_FLOW_TABLE" "NFT_FLOW_OFFLOAD:NFT_FLOW_OFFLOAD" "NFT_SYNPROXY:NFT_SYNPROXY" "NFT_BRIDGE:NF_TABLES_BRIDGE"; do
        label=${pair%%:*}; sym=${pair#*:}; val=$(cfg_symbol "$sym")
        case "$val" in
            y) printf '%s|normal|%s|y|%s/config.gz|无\n' "$label" "$val" "$P" ;;
            n) printf '%s|unsupported|%s|y|%s/config.gz|内核未编入该 P1 能力\n' "$label" "$val" "$P" ;;
            unknown) printf '%s|unverifiable|未知|y|%s/config.gz 不可读|检查内核 IKCONFIG 或换用带该能力的内核\n' "$label" "$P" ;;
            *) printf '%s|unverifiable|%s|y|%s/config.gz|配置项缺失，无法验证\n' "$label" "$val" "$P" ;;
        esac
    done
    printf 'DIAG_END=yes\n'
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
    ipfwd)
        case "$2" in acquire) ipfwd_acquire "$3" && echo 'IPFWD=acquired' ;; release) ipfwd_release "$3" && echo 'IPFWD=released' ;; *) echo 'INVALID_IPFWD_OP'; exit 2 ;; esac ;;
    ip_forward) ip_forward "$2" ;;
    restore-all) restore_all ;;
    diagnose) diagnose ;;
    weaknet) weaknet "$2" ;;
    weaknet_now) weaknet_now ;;
    *) echo 'usage: control.sh status|snapshot|metrics|usage|who|modules|mounts|bpf|perapp|attribution|pid N|bridge|bbr on [bbr3|bbr]|bbr off|bbr_version bbr3|bbr|cake|ntsync|damon_reclaim|damon_lru_sort|netprio|weaknet on|off|netprio_apps PKGS|netdiag|nft_nat on|off|nft_forward set|clear|nft_template ingress|arp|fib|flowtable|synproxy|bridge|tc_template|tools|ipfwd acquire|release <owner>|ip_forward on|off|restore-all|diagnose|binfmt register|remove <kind> <path>'; exit 2 ;;
esac
