#!/bin/sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT HUP INT TERM
export ACE6_DATA="$T/data" ACE6_PROC="$T/proc" ACE6_SYS="$T/sys" ACE6_NFT="$T/bin/nft"
export ACE6_CONF="$T/data/ace6_kernel_center.conf" ACE6_STATE="$T/data/ace6_kernel_center.state"
export ACE6_WEAKNET_PREV="$T/data/ace6_kernel_center.weaknet.prev" ACE6_IPFWD_OWNERS="$T/data/ace6_kernel_center.ipfwd"
mkdir -p "$ACE6_DATA" "$T/proc/sys/net/ipv4" "$T/proc/sys/net/core" "$T/sys/net/ipv4" "$T/bin" "$T/tables"
MKNOD_OK=0
if mknod "$T/.mknod_test" c 1 3 2>/dev/null; then MKNOD_OK=1; rm -f "$T/.mknod_test"; fi
printf 'bbr3 bbr cubic\n' > "$T/proc/sys/net/ipv4/tcp_available_congestion_control"
printf 'cubic\n' > "$T/proc/sys/net/ipv4/tcp_congestion_control"
printf 'fq_codel\n' > "$T/proc/sys/net/core/default_qdisc"
printf '0\n' > "$T/proc/sys/net/ipv4/ip_forward"
for k in tcp_mtu_probing tcp_syn_retries tcp_retries2 tcp_fastopen tcp_slow_start_after_idle tcp_plb_enabled tcp_plb_idle_retransmit_rounds tcp_plb_retransmit_threshold; do printf '0\n' > "$T/proc/sys/net/ipv4/$k"; done
cat > "$T/bin/nft" <<'ST'
#!/bin/sh
TBL="$NFT_TABLEDIR"; mkdir -p "$TBL"
case "$1" in
 list) f="$TBL/$3.$4"; [ -f "$f" ] && { cat "$f"; exit 0; }; exit 1;;
 delete) [ "${NFT_DELETE_FAIL:-0}" = 1 ] && exit 1; rm -f "$TBL/$3.$4"; exit 0;;
 -f)
   [ "${NFT_FAIL:-0}" = 1 ] && exit 1
   file=$2
   awk '/^delete table /{print $3" "$4}' "$file" | while read a b; do rm -f "$TBL/$a.$b"; done
   awk '/^table [a-z]+ /{print $2" "$3}' "$file" | while read a b; do echo "table $a $b" > "$TBL/$a.$b"; done
   exit 0;;
 *) exit 2;;
esac
ST
chmod +x "$T/bin/nft"; export NFT_TABLEDIR="$T/tables"
CTRL="$ROOT/ace6_kernel_center/scripts/control.sh"
pass=0; fail=0; ok(){ pass=$((pass+1)); }; bad(){ echo "FAIL: $*" >&2; fail=$((fail+1)); }
assert_eq(){ [ "$1" = "$2" ] && ok || bad "${3:-assert}: expected [$2], got [$1]"; }
run(){ sh "$CTRL" "$@" 2>&1; }
state_get() { sed -n "s/^$1=//p" "$ACE6_STATE" 2>/dev/null | tail -n 1; }

# BBR on / CAKE on / CAKE off / BBR off restores original non-fq qdisc
out=$(run bbr on bbr3); echo "$out" | grep -q 'STATUS=success' && ok || bad "bbr on protocol: $out"
assert_eq "$(cat "$T/proc/sys/net/ipv4/tcp_congestion_control")" bbr3 "bbr on cc"
assert_eq "$(cat "$T/proc/sys/net/core/default_qdisc")" fq "bbr on qdisc fq"
assert_eq "$(cat "$ACE6_STATE" 2>/dev/null | grep '^ORIG_QDISC=' | cut -d= -f2)" fq_codel "orig qdisc saved"
run cake on >/dev/null; assert_eq "$(cat "$T/proc/sys/net/core/default_qdisc")" cake "cake on qdisc"
run cake off >/dev/null; assert_eq "$(cat "$T/proc/sys/net/core/default_qdisc")" fq "cake off keeps bbr fq"
run bbr off >/dev/null; assert_eq "$(cat "$T/proc/sys/net/ipv4/tcp_congestion_control")" cubic "bbr off restores original cc"; assert_eq "$(cat "$T/proc/sys/net/core/default_qdisc")" fq_codel "bbr off restores original qdisc (not pfifo_fast)"
# BBR off while CAKE on, then CAKE off
run bbr on bbr >/dev/null; run cake on >/dev/null; run bbr off >/dev/null
assert_eq "$(cat "$T/proc/sys/net/net/core/default_qdisc" 2>/dev/null || cat "$T/proc/sys/net/core/default_qdisc")" cake "bbr off keeps cake"
run cake off >/dev/null; assert_eq "$(cat "$T/proc/sys/net/core/default_qdisc")" fq_codel "cake off restores original"
# unsupported BBR
printf 'cubic\n' > "$T/proc/sys/net/ipv4/tcp_available_congestion_control"
out=$(run bbr on bbr); echo "$out" | grep -q 'BBR_UNAVAILABLE' && ok || bad "unsupported bbr"
printf 'bbr3 bbr cubic\n' > "$T/proc/sys/net/ipv4/tcp_available_congestion_control"
# weaknet full + restore
out=$(run weaknet on); echo "$out" | grep -q 'STATUS=success' && ok || bad "weaknet full: $out"
assert_eq "$(cat "$T/proc/sys/net/ipv4/tcp_mtu_probing")" 1 "weaknet mtu"; assert_eq "$(cat "$T/proc/sys/net/ipv4/tcp_retries2")" 12 "weaknet retries"
assert_eq "$(run weaknet_now)" on "weaknet_now on"
out=$(run weaknet off); assert_eq "$(cat "$T/proc/sys/net/ipv4/tcp_mtu_probing")" 0 "weaknet restore"; assert_eq "$(run weaknet_now)" off "weaknet_now off"
# weaknet partial + rollback on directory write failure
rm -f "$T/proc/sys/net/ipv4/tcp_plb_enabled"; out=$(run weaknet on); echo "$out" | grep -q 'WEAKNET_MISSING' && ok || bad "weaknet partial missing"
run weaknet off >/dev/null
rm -rf "$T/proc/sys/net/ipv4/tcp_retries2"; mkdir "$T/proc/sys/net/ipv4/tcp_retries2"
printf '0\n' > "$T/proc/sys/net/ipv4/tcp_mtu_probing"; printf '0\n' > "$T/proc/sys/net/ipv4/tcp_plb_idle_retransmit_rounds"
out=$(run weaknet on); echo "$out" | grep -q 'STATUS=failed' && ok || bad "weaknet rollback failed status: $out"
assert_eq "$(cat "$T/proc/sys/net/ipv4/tcp_mtu_probing")" 0 "weaknet rollback mtu"
rmdir "$T/proc/sys/net/ipv4/tcp_retries2"; printf '0\n' > "$T/proc/sys/net/ipv4/tcp_retries2"
# NAT: IP forward save/acquire/restore, refcount with veth
out=$(run nft_nat on); echo "$out" | grep -q 'NFT_NAT=on' && ok || bad "nat on: $out"
assert_eq "$(cat "$T/proc/sys/net/ipv4/ip_forward")" 1 "nat ip_forward"; [ -f "$T/tables/inet.ace6_nat" ] && ok || bad "nat table"
printf '1\n' > "$T/proc/sys/net/ipv4/ip_forward"; run ipfwd acquire veth >/dev/null
run nft_nat off >/dev/null; assert_eq "$(cat "$T/proc/sys/net/ipv4/ip_forward")" 1 "nat off keeps ipfwd for veth"; [ ! -f "$T/tables/inet.ace6_nat" ] && ok || bad "nat table removed"
run ipfwd release veth >/dev/null; assert_eq "$(cat "$T/proc/sys/net/ipv4/ip_forward")" 0 "veth release restores 0"
# forward validation + atomic failure retains old
out=$(run nft_forward set tcp 2222 999.1.1.1 22); echo "$out" | grep -q 'INVALID_FWD_IP' && ok || bad "invalid ipv4 accepted"
run nft_forward set tcp 2222 192.168.66.2 22 >/dev/null; [ -f "$T/tables/inet.ace6_fwd" ] && ok || bad "fwd set"
assert_eq "$(cat "$T/proc/sys/net/ipv4/ip_forward")" 1 "fwd set enables ip_forward"; grep -q '^nft_forward$' "$ACE6_IPFWD_OWNERS" && ok || bad "fwd owner missing"
old=$(cat "$T/tables/inet.ace6_fwd")
export NFT_FAIL=1; out=$(run nft_forward set tcp 2223 192.168.66.3 23); unset NFT_FAIL; echo "$out" | grep -q 'FWD_FAILED' && ok || bad "fwd fail status"
assert_eq "$(cat "$T/tables/inet.ace6_fwd")" "$old" "fwd old table preserved on failure"
run nft_forward clear >/dev/null; [ ! -f "$T/tables/inet.ace6_fwd" ] && ok || bad "fwd clear"
assert_eq "$(cat "$T/proc/sys/net/ipv4/ip_forward")" 0 "fwd clear restores ip_forward"; [ ! -s "$ACE6_IPFWD_OWNERS" ] || ! grep -q '^nft_forward$' "$ACE6_IPFWD_OWNERS" && ok || bad "fwd owner not released"
# restore-all restores cc/qdisc/weaknet and removes state/config
run weaknet on >/dev/null; run bbr on bbr3 >/dev/null; run nft_nat on >/dev/null
run restore-all >/dev/null; assert_eq "$(cat "$T/proc/sys/net/ipv4/tcp_congestion_control")" cubic "restore-all cc"; assert_eq "$(cat "$T/proc/sys/net/core/default_qdisc")" fq_codel "restore-all qdisc"; assert_eq "$(cat "$T/proc/sys/net/ipv4/tcp_mtu_probing")" 0 "restore-all weaknet"; assert_eq "$(cat "$T/proc/sys/net/ipv4/ip_forward")" 0 "restore-all ipfwd"; [ ! -f "$ACE6_CONF" ] && [ ! -f "$ACE6_STATE" ] && ok || bad "restore-all config/state removed"

# read-only/failed qdisc write rolls back congestion control
old_cc=$(cat "$T/proc/sys/net/ipv4/tcp_congestion_control")
rm -f "$T/proc/sys/net/core/default_qdisc"; mkdir "$T/proc/sys/net/core/default_qdisc"
out=$(run bbr on bbr3); echo "$out" | grep -q 'QDISC_WRITE_FAILED' && ok || bad "qdisc write failure not detected"
assert_eq "$(cat "$T/proc/sys/net/ipv4/tcp_congestion_control")" "$old_cc" "bbr failure rollback cc"
rmdir "$T/proc/sys/net/core/default_qdisc"; printf 'fq_codel\n' > "$T/proc/sys/net/core/default_qdisc"
# weaknet repeated enable must not overwrite original snapshot
run weaknet on >/dev/null
printf '9\n' > "$T/proc/sys/net/ipv4/tcp_mtu_probing"
run weaknet on >/dev/null
run weaknet off >/dev/null
assert_eq "$(cat "$T/proc/sys/net/ipv4/tcp_mtu_probing")" 0 "weaknet idempotent snapshot keeps original"

# config write failure rolls back system interface (parent is a regular file)
printf 'not-a-dir\n' > "$T/notdir"
printf 'cubic\n' > "$T/proc/sys/net/ipv4/tcp_congestion_control"; printf 'fq_codel\n' > "$T/proc/sys/net/core/default_qdisc"
oldconf=$ACE6_CONF; export ACE6_CONF="$T/notdir/conf"
out=$(run bbr on bbr3); rc=$?; export ACE6_CONF="$oldconf"
echo "$out" | grep -q 'CONFIG_WRITE_FAILED' && ok || bad "config write failure detected ($out)"
assert_eq "$(cat "$T/proc/sys/net/ipv4/tcp_congestion_control")" cubic "config failure rolled back cc"
assert_eq "$(cat "$T/proc/sys/net/core/default_qdisc")" fq_codel "config failure rolled back qdisc"
# veth-bridge NAT shares IP forwarding owner
mkdir -p "$T/vbin"; for c in iptables sysctl; do printf '#!/bin/sh\nexit 0\n' > "$T/vbin/$c"; chmod +x "$T/vbin/$c"; done
printf '#!/bin/sh\nexit 0\n' > "$T/vbin/ip"; chmod +x "$T/vbin/ip"
printf '0\n' > "$T/proc/sys/net/ipv4/ip_forward"; rm -f "$ACE6_IPFWD_OWNERS"
PATH="$T/vbin:$PATH" sh "$ROOT/ace6_kernel_center/scripts/veth-bridge.sh" nat on >/dev/null 2>&1
assert_eq "$(cat "$T/proc/sys/net/ipv4/ip_forward")" 1 "veth nat enable ip_forward"
grep -q '^veth$' "$ACE6_IPFWD_OWNERS" 2>/dev/null && ok || bad "veth owner missing"
PATH="$T/vbin:$PATH" sh "$ROOT/ace6_kernel_center/scripts/veth-bridge.sh" nat off >/dev/null 2>&1
assert_eq "$(cat "$T/proc/sys/net/ipv4/ip_forward")" 0 "veth nat disable restores ip_forward"

# read-only tcp_congestion_control path fails safely
rm -f "$T/proc/sys/net/ipv4/tcp_congestion_control"; mkdir "$T/proc/sys/net/ipv4/tcp_congestion_control"
out=$(run bbr on bbr3); echo "$out" | grep -q 'BBR_FAILED' && ok || bad "read-only cc not detected"
rmdir "$T/proc/sys/net/ipv4/tcp_congestion_control"; printf 'cubic\n' > "$T/proc/sys/net/ipv4/tcp_congestion_control"
# corrupt config does not crash status/diagnose
cp "$ACE6_CONF" "$T/conf.bak" 2>/dev/null || true
printf 'broken line without equals\nBBR=on\n' > "$ACE6_CONF"
out=$(run status); echo "$out" | grep -q 'STATUS_END=yes' && ok || bad "status crashed on corrupt config"
out=$(run diagnose); echo "$out" | grep -q 'DIAG_END=yes' && ok || bad "diagnose crashed on corrupt config"
[ -f "$T/conf.bak" ] && cp "$T/conf.bak" "$ACE6_CONF" || rm -f "$ACE6_CONF"
# service idempotent: two runs keep original state and weaknet snapshot
printf 'cubic\n' > "$T/proc/sys/net/ipv4/tcp_congestion_control"; printf 'fq_codel\n' > "$T/proc/sys/net/core/default_qdisc"
printf '0\n' > "$T/proc/sys/net/ipv4/tcp_mtu_probing"
printf 'BBR=on\nBBR_VERSION=bbr3\nCAKE=on\nWEAKNET=on\n' > "$ACE6_CONF"
rm -f "$ACE6_STATE" "$ACE6_WEAKNET_PREV"
sh "$ROOT/ace6_kernel_center/service.sh" >/dev/null 2>&1
sh "$ROOT/ace6_kernel_center/service.sh" >/dev/null 2>&1
assert_eq "$(state_get ORIG_TCP_CC)" cubic "service keeps original cc across duplicate runs"
assert_eq "$(state_get ORIG_QDISC)" fq_codel "service keeps original qdisc across duplicate runs"
assert_eq "$(cat "$T/proc/sys/net/ipv4/tcp_mtu_probing")" 1 "service applies weaknet"
assert_eq "$(grep '^tcp_mtu_probing=' "$ACE6_WEAKNET_PREV" | cut -d= -f2)" 0 "service keeps weaknet original"
# restore failure reports and keeps state/config; then repair and restore
rm -f "$T/proc/sys/net/core/default_qdisc"; mkdir "$T/proc/sys/net/core/default_qdisc"
out=$(run restore-all); echo "$out" | grep -q 'RESTORE_FAILED' && ok || bad "restore failure not reported"
[ -f "$ACE6_STATE" ] && ok || bad "restore failure dropped state"
rmdir "$T/proc/sys/net/core/default_qdisc"; printf 'fq_codel\n' > "$T/proc/sys/net/core/default_qdisc"
out=$(run restore-all); echo "$out" | grep -q 'RESTORED=yes' && ok || bad "restore retry failed"
[ ! -f "$ACE6_STATE" ] && [ ! -f "$ACE6_CONF" ] && ok || bad "restore retry did not clean state/config"

# stale transaction journal recovery (process interrupted mid-change)
printf 'cubic\n' > "$T/proc/sys/net/ipv4/tcp_congestion_control"; printf 'fq_codel\n' > "$T/proc/sys/net/core/default_qdisc"
printf 'OLD_CC=cubic\nOLD_QDISC=fq_codel\n' > "$ACE6_STATE.tx"
printf 'bbr3\n' > "$T/proc/sys/net/ipv4/tcp_congestion_control"; printf 'fq\n' > "$T/proc/sys/net/core/default_qdisc"
out=$(run bbr on bbr3); echo "$out" | grep -q 'TX_RECOVERED=yes' && ok || bad "stale tx recovery missing"
[ ! -f "$ACE6_STATE.tx" ] && ok || bad "tx journal not cleared"
# full read-only weaknet matrix: each present key as directory
for k in tcp_mtu_probing tcp_syn_retries tcp_retries2 tcp_fastopen tcp_slow_start_after_idle tcp_plb_enabled tcp_plb_idle_retransmit_rounds tcp_plb_retransmit_threshold; do
    f="$T/proc/sys/net/ipv4/$k"; v=$(cat "$f" 2>/dev/null); rm -f "$f"; mkdir "$f"
    out=$(run weaknet on); echo "$out" | grep -q 'WEAKNET_PARTIAL_FAILED' && ok || bad "read-only weaknet $k not detected"
    rmdir "$f"; printf '%s\n' "${v:-0}" > "$f"
done
# read-only ip_forward: NAT must fail and leave no table
rm -f "$T/proc/sys/net/ipv4/ip_forward"; mkdir "$T/proc/sys/net/ipv4/ip_forward"
rm -f "$T/tables/inet.ace6_nat"
out=$(run nft_nat on); echo "$out" | grep -q 'NFT_NAT_IPFWD_FAILED' && ok || bad "read-only ip_forward not detected"
[ ! -f "$T/tables/inet.ace6_nat" ] && ok || bad "nat table created despite ipfwd failure"
rmdir "$T/proc/sys/net/ipv4/ip_forward"; printf '0\n' > "$T/proc/sys/net/ipv4/ip_forward"
# nft tool missing: NAT/forward refuse without fallback
oldnft=$ACE6_NFT; export ACE6_NFT="$T/no-nft"
out=$(run nft_nat on); echo "$out" | grep -q 'NFT_NAT_NFT_MISSING' && ok || bad "missing nft not detected"
export ACE6_NFT="$oldnft"

# real SIGKILL during bbr on (test pause hook before config commit)
printf 'cubic\n' > "$T/proc/sys/net/ipv4/tcp_congestion_control"; printf 'fq_codel\n' > "$T/proc/sys/net/core/default_qdisc"
rm -f "$ACE6_CONF" "$ACE6_STATE" "$ACE6_STATE.tx"
ACE6_TEST_PAUSE=4 sh "$CTRL" bbr on bbr3 >/dev/null 2>&1 &
kpid=$!
n=0; while [ "$n" -lt 30 ]; do [ "$(cat "$T/proc/sys/net/core/default_qdisc" 2>/dev/null)" = fq ] && break; n=$((n+1)); sleep 0.1; done
kill -9 "$kpid" 2>/dev/null; wait "$kpid" 2>/dev/null
[ -f "$ACE6_STATE.tx" ] && ok || bad "SIGKILL left no tx journal"
out=$(run bbr off); echo "$out" | grep -q 'TX_RECOVERED=yes' && ok || bad "post-SIGKILL tx recovery missing: $out"
assert_eq "$(cat "$T/proc/sys/net/ipv4/tcp_congestion_control")" cubic "post-SIGKILL restored cc"
assert_eq "$(cat "$T/proc/sys/net/core/default_qdisc")" fq_codel "post-SIGKILL restored qdisc"
# restore failure matrix: cc, weaknet, nft delete, ip_forward
rm -f "$ACE6_CONF" "$ACE6_STATE" "$ACE6_STATE.tx" "$ACE6_WEAKNET_PREV" "$ACE6_IPFWD_OWNERS"
printf 'cubic\n' > "$T/proc/sys/net/ipv4/tcp_congestion_control"; printf 'fq_codel\n' > "$T/proc/sys/net/core/default_qdisc"; printf '0\n' > "$T/proc/sys/net/ipv4/ip_forward"
run bbr on bbr3 >/dev/null; run weaknet on >/dev/null; run nft_nat on >/dev/null
# fail cc restore
rm -f "$T/proc/sys/net/ipv4/tcp_congestion_control"; mkdir "$T/proc/sys/net/ipv4/tcp_congestion_control"
out=$(run restore-all); echo "$out" | grep -q 'RESTORE_FAILED' && ok || bad "restore cc failure not reported"; [ -f "$ACE6_STATE" ] && ok || bad "restore cc failure dropped state"
rmdir "$T/proc/sys/net/ipv4/tcp_congestion_control"; printf 'cubic\n' > "$T/proc/sys/net/ipv4/tcp_congestion_control"
# fail weaknet restore: arm weaknet then make one original restore target a dir
rm -f "$T/proc/sys/net/ipv4/tcp_mtu_probing"; printf '0\n' > "$T/proc/sys/net/ipv4/tcp_mtu_probing"
rm -f "$ACE6_WEAKNET_PREV"; run weaknet on >/dev/null
rm -f "$T/proc/sys/net/ipv4/tcp_mtu_probing"; mkdir "$T/proc/sys/net/ipv4/tcp_mtu_probing"
out=$(run restore-all); echo "$out" | grep -q 'RESTORE_FAILED' && ok || bad "restore weaknet failure not reported"; echo "$out" | grep -q 'weaknet' && ok || bad "restore weaknet failure not named"
rmdir "$T/proc/sys/net/ipv4/tcp_mtu_probing"; printf '0\n' > "$T/proc/sys/net/ipv4/tcp_mtu_probing"
# fail ip_forward restore: arm NAT owner, then dir
rm -f "$T/proc/sys/net/ipv4/ip_forward"; printf '0\n' > "$T/proc/sys/net/ipv4/ip_forward"
rm -f "$T/tables/inet.ace6_nat" "$ACE6_IPFWD_OWNERS"; run nft_nat on >/dev/null
rm -f "$T/proc/sys/net/ipv4/ip_forward"; mkdir "$T/proc/sys/net/ipv4/ip_forward"
out=$(run restore-all); echo "$out" | grep -q 'RESTORE_FAILED' && ok || bad "restore ipfwd failure not reported"; echo "$out" | grep -q 'ipfwd' && ok || bad "restore ipfwd failure not named"
rmdir "$T/proc/sys/net/ipv4/ip_forward"; printf '0\n' > "$T/proc/sys/net/ipv4/ip_forward"
# fail nft delete via mock flag: arm NAT table first
rm -f "$T/tables/inet.ace6_nat" "$ACE6_IPFWD_OWNERS"; printf '0\n' > "$T/proc/sys/net/ipv4/ip_forward"; run nft_nat on >/dev/null
export NFT_DELETE_FAIL=1
out=$(run restore-all); unset NFT_DELETE_FAIL; echo "$out" | grep -q 'RESTORE_FAILED' && ok || bad "restore nft failure not reported"; echo "$out" | grep -q 'nft_nat' && ok || bad "restore nft failure not named"
# cleanup remaining and final success restore
out=$(run restore-all); echo "$out" | grep -q 'RESTORED=yes' && ok || bad "restore final success"

# SIGKILL during cake on restores original qdisc
printf 'cubic\n' > "$T/proc/sys/net/ipv4/tcp_congestion_control"; printf 'fq_codel\n' > "$T/proc/sys/net/core/default_qdisc"
rm -f "$ACE6_CONF" "$ACE6_STATE" "$ACE6_STATE.tx"
ACE6_TEST_PAUSE=4 sh "$CTRL" cake on >/dev/null 2>&1 &
cpid=$!
n=0; while [ "$n" -lt 30 ]; do [ "$(cat "$T/proc/sys/net/core/default_qdisc" 2>/dev/null)" = cake ] && break; n=$((n+1)); sleep 0.1; done
kill -9 "$cpid" 2>/dev/null; wait "$cpid" 2>/dev/null
[ -f "$ACE6_STATE.tx" ] && ok || bad "cake SIGKILL journal missing"
out=$(run cake off); echo "$out" | grep -q 'TX_RECOVERED=yes' && ok || bad "cake SIGKILL recovery missing"
assert_eq "$(cat "$T/proc/sys/net/core/default_qdisc")" fq_codel "cake SIGKILL restored qdisc"
# interrupted restore-all leaves state; retry succeeds
printf 'cubic\n' > "$T/proc/sys/net/ipv4/tcp_congestion_control"; printf 'fq_codel\n' > "$T/proc/sys/net/core/default_qdisc"
run bbr on bbr3 >/dev/null 2>&1
ACE6_TEST_PAUSE=4 sh "$CTRL" restore-all >/dev/null 2>&1 &
rpid=$!; sleep 0.6; kill -9 "$rpid" 2>/dev/null; wait "$rpid" 2>/dev/null
[ -f "$ACE6_STATE" ] && ok || bad "interrupted restore dropped state"
out=$(run restore-all); echo "$out" | grep -q 'RESTORED=yes' && ok || bad "restore retry after kill failed"

# combined restore failure matrix (cc+qdisc+weaknet+ipfwd+nft at once)
rm -f "$ACE6_CONF" "$ACE6_STATE" "$ACE6_STATE.tx" "$ACE6_WEAKNET_PREV" "$ACE6_IPFWD_OWNERS" "$T/tables/inet.ace6_nat"
printf 'cubic\n' > "$T/proc/sys/net/ipv4/tcp_congestion_control"; printf 'fq_codel\n' > "$T/proc/sys/net/core/default_qdisc"; printf '0\n' > "$T/proc/sys/net/ipv4/ip_forward"; printf '0\n' > "$T/proc/sys/net/ipv4/tcp_mtu_probing"
run bbr on bbr3 >/dev/null; run weaknet on >/dev/null; run nft_nat on >/dev/null
rm -f "$T/proc/sys/net/ipv4/tcp_congestion_control"; mkdir "$T/proc/sys/net/ipv4/tcp_congestion_control"
rm -f "$T/proc/sys/net/core/default_qdisc"; mkdir "$T/proc/sys/net/core/default_qdisc"
rm -f "$T/proc/sys/net/ipv4/tcp_mtu_probing"; mkdir "$T/proc/sys/net/ipv4/tcp_mtu_probing"
rm -f "$T/proc/sys/net/ipv4/ip_forward"; mkdir "$T/proc/sys/net/ipv4/ip_forward"
export NFT_DELETE_FAIL=1
out=$(run restore-all); unset NFT_DELETE_FAIL
for x in cc qdisc weaknet ipfwd nft_nat; do echo "$out" | grep -q "$x" && ok || bad "combined restore missing $x"; done
rmdir "$T/proc/sys/net/ipv4/tcp_congestion_control"; printf 'cubic\n' > "$T/proc/sys/net/ipv4/tcp_congestion_control"
rmdir "$T/proc/sys/net/core/default_qdisc"; printf 'fq_codel\n' > "$T/proc/sys/net/core/default_qdisc"
rmdir "$T/proc/sys/net/ipv4/tcp_mtu_probing"; printf '0\n' > "$T/proc/sys/net/ipv4/tcp_mtu_probing"
rmdir "$T/proc/sys/net/ipv4/ip_forward"; printf '0\n' > "$T/proc/sys/net/ipv4/ip_forward"
out=$(run restore-all); echo "$out" | grep -q 'RESTORED=yes' && ok || bad "combined restore retry failed"

# standalone IP forwarding switch (v2.6.8): owner sharing with NAT, preserve original, restore-all
run restore-all >/dev/null 2>&1 || true
rm -f "$ACE6_CONF" "$ACE6_STATE" "$ACE6_STATE.tx" "$ACE6_IPFWD_OWNERS" "$T/tables/inet.ace6_nat"
printf '0\n' > "$T/proc/sys/net/ipv4/ip_forward"
out=$(run ip_forward on); echo "$out" | grep -q 'IP_FWD=on' && ok || bad "ip_forward on: $out"
assert_eq "$(cat "$T/proc/sys/net/ipv4/ip_forward")" 1 "ip_forward on value"
assert_eq "$(run ip_forward on 2>&1 | grep -c 'STATUS=success')" 1 "ip_forward idempotent on"
grep -q '^ip_forward$' "$ACE6_IPFWD_OWNERS" && ok || bad "ip_forward owner not added"
assert_eq "$(sed -n 's/^IP_FWD=//p' "$ACE6_CONF")" on "ip_forward config on"
run nft_nat on >/dev/null
assert_eq "$(grep -c . "$ACE6_IPFWD_OWNERS")" 2 "ip_forward + nft_nat owners"
run ip_forward off >/dev/null
assert_eq "$(cat "$T/proc/sys/net/ipv4/ip_forward")" 1 "ip_forward off keeps value while NAT owner"
grep -q '^nft_nat$' "$ACE6_IPFWD_OWNERS" && ok || bad "nft_nat owner lost after ip_forward off"
assert_eq "$(sed -n 's/^IP_FWD=//p' "$ACE6_CONF")" off "ip_forward config off"
run ip_forward on >/dev/null
run nft_nat off >/dev/null
assert_eq "$(cat "$T/proc/sys/net/ipv4/ip_forward")" 1 "nft_nat off keeps ip_forward owner"
grep -q '^ip_forward$' "$ACE6_IPFWD_OWNERS" && ok || bad "ip_forward owner lost after NAT off"
run ip_forward off >/dev/null
assert_eq "$(cat "$T/proc/sys/net/ipv4/ip_forward")" 0 "ip_forward off restores original 0"
[ ! -e "$ACE6_IPFWD_OWNERS" ] && ok || bad "ipfwd owners file left after both released"
# original 1 must remain 1 when module releases its owner
printf '1\n' > "$T/proc/sys/net/ipv4/ip_forward"
rm -f "$ACE6_CONF" "$ACE6_STATE" "$ACE6_IPFWD_OWNERS"
run ip_forward on >/dev/null; run ip_forward off >/dev/null
assert_eq "$(cat "$T/proc/sys/net/ipv4/ip_forward")" 1 "ip_forward off preserves system original 1"
assert_eq "$(sed -n 's/^IP_FWD=//p' "$ACE6_CONF")" off "ip_forward off setting"
# restore-all releases standalone owner and restores original 0
printf '0\n' > "$T/proc/sys/net/ipv4/ip_forward"; rm -f "$ACE6_CONF" "$ACE6_STATE" "$ACE6_IPFWD_OWNERS"
run ip_forward on >/dev/null
out=$(run restore-all); echo "$out" | grep -q 'RESTORED=yes' && ok || bad "restore-all ip_forward: $out"
assert_eq "$(cat "$T/proc/sys/net/ipv4/ip_forward")" 0 "restore-all ip_forward original 0"
[ ! -e "$ACE6_IPFWD_OWNERS" ] && ok || bad "restore-all ipfwd owners not cleared"
# invalid arg
out=$(run ip_forward maybe); echo "$out" | grep -q 'INVALID_IP_FWD_VALUE' && ok || bad "ip_forward invalid arg"

# failure injection: owner write failure must not leave ip_forward=1 / owner behind
run restore-all >/dev/null 2>&1 || true
rm -f "$ACE6_CONF" "$ACE6_STATE" "$ACE6_STATE.tx" "$ACE6_IPFWD_OWNERS" "$T/tables/inet.ace6_nat" "$T/tables/inet.ace6_fwd"
printf '0\n' > "$T/proc/sys/net/ipv4/ip_forward"
export ACE6_IPFWD_OWNERS="$T/no_such_dir/owners"
out=$(run ip_forward on); unset ACE6_IPFWD_OWNERS; export ACE6_IPFWD_OWNERS="$T/data/ace6_kernel_center.ipfwd"
echo "$out" | grep -q 'IP_FWD_FAILED' && ok || bad "owner write failure not reported: $out"
assert_eq "$(cat "$T/proc/sys/net/ipv4/ip_forward")" 0 "owner write failure rolled back ip_forward"
# reapply failure keeps existing owner/ip_forward and old table
run nft_nat on >/dev/null
export NFT_FAIL=1; out=$(run nft_nat on); unset NFT_FAIL
echo "$out" | grep -q 'NFT_NAT_FAILED' && ok || bad "reapply NAT failure not reported: $out"
assert_eq "$(cat "$T/proc/sys/net/ipv4/ip_forward")" 1 "reapply NAT failure keeps ip_forward"
grep -q '^nft_nat$' "$ACE6_IPFWD_OWNERS" && ok || bad "reapply NAT failure lost existing owner"
assert_eq "$(sed -n 's/^NFT_NAT=//p' "$ACE6_CONF")" on "reapply NAT failure restores old NFT_NAT=on"
[ -f "$T/tables/inet.ace6_nat" ] && ok || bad "reapply NAT failure lost old table"
run nft_nat off >/dev/null
# forward clear without nft must fail, not pretend cleared
run nft_forward set tcp 2222 192.168.66.2 22 >/dev/null
export ACE6_NFT="$T/no-such-nft"; out=$(run nft_forward clear); export ACE6_NFT="$T/bin/nft"
echo "$out" | grep -q 'FWD_FAILED' && ok || bad "clear without nft reported success: $out"
grep -q '^nft_forward$' "$ACE6_IPFWD_OWNERS" && ok || bad "clear without nft released owner"
[ -f "$T/tables/inet.ace6_fwd" ] && ok || bad "clear without nft removed table"
# forward config write failure must not apply table / leave owner
rm -f "$T/tables/inet.ace6_fwd"; run nft_forward clear >/dev/null 2>&1 || true
old_conf_env="$ACE6_CONF"; : > "$T/blocked_conf"; export ACE6_CONF="$T/blocked_conf/conf"
out=$(run nft_forward set tcp 2223 192.168.66.3 23); export ACE6_CONF="$old_conf_env"
echo "$out" | grep -q 'FWD_FAILED' && ok || bad "fwd config write failure not reported: $out"
[ ! -f "$T/tables/inet.ace6_fwd" ] && ok || bad "fwd config write failure created table"
! grep -q '^nft_forward$' "$ACE6_IPFWD_OWNERS" 2>/dev/null && ok || bad "fwd config write failure left owner"
assert_eq "$(cat "$T/proc/sys/net/ipv4/ip_forward")" 0 "fwd config write failure restored ip_forward"

# P2: config preserves other keys, DAMON switches, diagnose consistency, uninstall retry
run restore-all >/dev/null 2>&1 || true
rm -f "$ACE6_CONF" "$ACE6_STATE" "$ACE6_STATE.tx" "$ACE6_IPFWD_OWNERS" "$T/tables/inet.ace6_nat" "$T/tables/inet.ace6_fwd"
printf '0\n' > "$T/proc/sys/net/ipv4/ip_forward"
printf 'BBR_VERSION=bbr3\nBBR=off\nCAKE=on\n' > "$ACE6_CONF"
run nft_forward set tcp 2222 192.168.66.2 22 >/dev/null
assert_eq "$(sed -n 's/^BBR_VERSION=//p' "$ACE6_CONF")" bbr3 "fwd config write must preserve unrelated keys"
run nft_forward clear >/dev/null
mkdir -p "$T/sys/module/damon_reclaim/parameters" "$T/sys/module/damon_lru_sort/parameters"
printf 'N\n' > "$T/sys/module/damon_reclaim/parameters/enabled"; printf 'N\n' > "$T/sys/module/damon_lru_sort/parameters/enabled"
out=$(run damon_reclaim on); echo "$out" | grep -q 'DAMON_RECLAIM=on' && ok || bad "damon on: $out"; assert_eq "$(cat "$T/sys/module/damon_reclaim/parameters/enabled")" Y "damon file on"
run damon_reclaim off >/dev/null; assert_eq "$(cat "$T/sys/module/damon_reclaim/parameters/enabled")" N "damon off"
rm -f "$T/sys/module/damon_reclaim/parameters/enabled"; out=$(run damon_reclaim on); echo "$out" | grep -q 'DAMON_RECLAIM_UNAVAILABLE' && ok || bad "damon missing not reported"
rm -f "$ACE6_CONF" "$ACE6_STATE" "$ACE6_IPFWD_OWNERS"
printf 'FWD_ON=on\n' > "$ACE6_CONF"
out=$(run diagnose); echo "$out" | grep -q 'FWD_STATE|abnormal' && ok || bad "diagnose missed FWD config/table mismatch"
rm -f "$ACE6_CONF"; run nft_forward set tcp 2222 192.168.66.2 22 >/dev/null; printf 'FWD_ON=off\n' > "$ACE6_CONF"
out=$(run diagnose); echo "$out" | grep -q 'FWD_STATE|warning' && ok || bad "diagnose missed table/config mismatch"
run nft_forward clear >/dev/null 2>&1 || true
printf '0\n' > "$T/proc/sys/net/ipv4/ip_forward"; printf 'nft_nat\n' > "$ACE6_IPFWD_OWNERS"
out=$(run diagnose); echo "$out" | grep -q 'IP_FWD_OWNERS|abnormal' && ok || bad "diagnose missed owner/ip_forward mismatch"
rm -f "$ACE6_IPFWD_OWNERS" "$ACE6_CONF"
# uninstall: failure keeps config/state, success cleans (uses ACE6_DATA temp)
printf 'FWD_ON=on\n' > "$ACE6_CONF"; printf 'table inet ace6_fwd\n' > "$T/tables/inet.ace6_fwd"
export NFT_DELETE_FAIL=1
if ACE6_DATA="$T/data" sh "$ROOT/ace6_kernel_center/uninstall.sh" >/dev/null 2>&1; then bad "uninstall failure returned success"; else ok; fi
unset NFT_DELETE_FAIL
[ -f "$ACE6_CONF" ] && ok || bad "uninstall failure removed conf"
out=$(ACE6_DATA="$T/data" sh "$ROOT/ace6_kernel_center/uninstall.sh" 2>&1)
[ ! -f "$ACE6_CONF" ] && [ ! -f "$ACE6_STATE" ] && [ ! -f "$ACE6_IPFWD_OWNERS" ] && ok || bad "uninstall success left state: $out"

# netprio on/off + delete failure keeps config/table
rm -f "$T/tables/inet.ace6_prio" "$ACE6_CONF" "$ACE6_STATE"
out=$(run netprio on); echo "$out" | grep -q 'NETPRIO=on' && ok || bad "netprio on: $out"
[ -f "$T/tables/inet.ace6_prio" ] && ok || bad "netprio table missing"
assert_eq "$(sed -n 's/^NETPRIO=//p' "$ACE6_CONF")" on "netprio config on"
run netprio off >/dev/null; [ ! -f "$T/tables/inet.ace6_prio" ] && ok || bad "netprio off table left"
assert_eq "$(sed -n 's/^NETPRIO=//p' "$ACE6_CONF")" off "netprio config off"
run netprio on >/dev/null
export NFT_DELETE_FAIL=1; out=$(run netprio off); export NFT_DELETE_FAIL=0
echo "$out" | grep -q 'NETPRIO_DELETE_FAILED' && ok || bad "netprio delete failure not reported: $out"
[ -f "$T/tables/inet.ace6_prio" ] && ok || bad "netprio delete failure lost table"
assert_eq "$(sed -n 's/^NETPRIO=//p' "$ACE6_CONF")" on "netprio delete failure kept config on"
run netprio off >/dev/null 2>&1 || true

# netprio re-apply failure keeps old table and config
rm -f "$T/tables/inet.ace6_prio" "$ACE6_CONF" 2>/dev/null || true
run netprio on >/dev/null
export NFT_FAIL=1; out=$(run netprio on); unset NFT_FAIL
echo "$out" | grep -q 'NETPRIO_FAILED' && ok || bad "netprio reapply failure not reported: $out"
[ -f "$T/tables/inet.ace6_prio" ] && ok || bad "netprio reapply failure lost old table"
assert_eq "$(sed -n 's/^NETPRIO=//p' "$ACE6_CONF")" on "netprio reapply failure kept config on"
run netprio off >/dev/null

# config lock: normal writes leave no lock; stale lock with dead PID is recovered
run cake off >/dev/null 2>&1 || true
rm -f "$ACE6_CONF.lock/pid"; rmdir "$ACE6_CONF.lock" 2>/dev/null || true
[ ! -e "$ACE6_CONF.lock" ] && ok || bad "config lock left after normal write"
mkdir -p "$ACE6_CONF.lock"; printf '999999\n' > "$ACE6_CONF.lock/pid"
run cake on >/dev/null; [ ! -e "$ACE6_CONF.lock" ] && ok || bad "stale config lock not recovered"
run cake off >/dev/null 2>&1 || true

# binfmt: fake binfmt_misc dir (env path); enabled-only detection; remove; failure
BINFMT="$T/proc/sys/fs/binfmt_misc"
mkdir -p "$BINFMT"; : > "$BINFMT/register"
assert_eq "$(run status | sed -n 's/^BINFMT_NOW=//p')" off "binfmt_now empty"
printf 'enabled\n' > "$BINFMT/ace6-box64"
assert_eq "$(run status | sed -n 's/^BINFMT_NOW=//p')" on "binfmt_now enabled entry"
printf 'disabled\n' > "$BINFMT/ace6-box64"
assert_eq "$(run status | sed -n 's/^BINFMT_NOW=//p')" off "binfmt_now disabled entry"
printf 'enabled\n' > "$BINFMT/ace6-qemu-x86_64"
out=$(run binfmt remove qemu-x86_64 x); echo "$out" | grep -q 'BINFMT=off' && ok || bad "binfmt remove: $out"
assert_eq "$(cat "$BINFMT/ace6-qemu-x86_64")" -1 "binfmt remove writes -1"
assert_eq "$(sed -n 's/^BINFMT_QEMU_X86_64=//p' "$ACE6_CONF" 2>/dev/null)" '' "binfmt remove clears config"
rm -f "$BINFMT/ace6-box64"; mkdir "$BINFMT/ace6-box64"
out=$(run binfmt remove box64 x); echo "$out" | grep -q 'BINFMT_REMOVE_FAILED' && ok || bad "binfmt remove failure not reported: $out"
rmdir "$BINFMT/ace6-box64"
out=$(run binfmt register box64 /no/such/interp); echo "$out" | grep -q 'BINFMT_INTERPRETER_NOT_EXECUTABLE' && ok || bad "binfmt non-executable not rejected: $out"
rm -f "$BINFMT/register"; assert_eq "$(run status | sed -n 's/^BINFMT_NOW=//p')" missing "binfmt_now missing register"

# binfmt register success path: FIFO simulates kernel creating the entry from the register write
rm -f "$BINFMT/register"; mkfifo "$BINFMT/register"
( IFS= read -r line < "$BINFMT/register"; _nm=$(printf '%s' "$line" | cut -d: -f2); printf 'enabled\n' > "$BINFMT/$_nm" ) &
_bfreader=$!
printf '#!/bin/sh\nexit 0\n' > "$T/fakeinterp"; chmod +x "$T/fakeinterp"
out=$(run binfmt register qemu-x86_64 "$T/fakeinterp")
wait "$_bfreader" 2>/dev/null || true
echo "$out" | grep -q 'BINFMT=qemu-x86_64' && ok || bad "binfmt register success path: $out"
assert_eq "$(sed -n 's/^BINFMT_QEMU_X86_64=//p' "$ACE6_CONF" 2>/dev/null)" "$T/fakeinterp" "binfmt register config"
assert_eq "$(run status | sed -n 's/^BINFMT_NOW=//p')" on "binfmt register status on"
# kernel creates no entry (regular file register): verify failure
rm -f "$BINFMT/register"; : > "$BINFMT/register"
out=$(run binfmt register box64 "$T/fakeinterp" 2>&1)
echo "$out" | grep -q 'BINFMT_VERIFY_FAILED' && ok || bad "binfmt register verify failure: $out"
rm -f "$BINFMT/ace6-qemu-x86_64" "$BINFMT/ace6-box64" "$ACE6_CONF"; : > "$BINFMT/register"

# restore-all: binfmt enabled entry disabled; failure keeps config/state
: > "$BINFMT/register"; printf 'enabled\n' > "$BINFMT/ace6-qemu-x86_64"
printf 'BINFMT_QEMU_X86_64=/data/data/com.termux/files/usr/bin/qemu-x86_64\n' > "$ACE6_CONF"
out=$(run restore-all); echo "$out" | grep -q 'RESTORED=yes' && ok || bad "restore-all binfmt: $out"
grep -q '^enabled' "$BINFMT/ace6-qemu-x86_64" 2>/dev/null && bad "restore-all left binfmt enabled" || ok
rm -f "$BINFMT/ace6-qemu-x86_64"; mkdir "$BINFMT/ace6-qemu-x86_64"
printf 'BINFMT_QEMU_X86_64=/data/data/com.termux/files/usr/bin/qemu-x86_64\n' > "$ACE6_CONF"
out=$(run restore-all); echo "$out" | grep -q 'RESTORE_FAILED' && echo "$out" | grep -q 'binfmt' && ok || bad "restore-all binfmt failure not reported: $out"
[ -f "$ACE6_CONF" ] && ok || bad "restore-all binfmt failure removed config"
rmdir "$BINFMT/ace6-qemu-x86_64"; run restore-all >/dev/null 2>&1 || true

# ntsync: fake /proc/misc + temp device path (requires mknod privilege)
if [ "$MKNOD_OK" = 1 ]; then
mkdir -p "$T/dev"; printf '200 ntsync\n' > "$T/proc/misc"
export ACE6_NTSYNC_DEV="$T/dev/ntsync"
MARK="$T/data/ace6_kernel_center.ntsync"; rm -f "$T/dev/ntsync" "$MARK"
out=$(run ntsync on); echo "$out" | grep -q 'NTSYNC=on' && ok || bad "ntsync on: $out"
[ -c "$T/dev/ntsync" ] && ok || bad "ntsync node not created"
[ -f "$MARK" ] && ok || bad "ntsync mark missing"
assert_eq "$(sed -n 's/^NTSYNC=//p' "$ACE6_CONF")" on "ntsync config on"
assert_eq "$(run status | sed -n 's/^NTSYNC_NODE=//p')" yes "status ntsync node yes"
out=$(run ntsync off); echo "$out" | grep -q 'NTSYNC=off' && ok || bad "ntsync off: $out"
[ ! -e "$T/dev/ntsync" ] && ok || bad "ntsync node not removed"
[ ! -f "$MARK" ] && ok || bad "ntsync mark not removed"
: > "$T/proc/misc"; out=$(run ntsync on); echo "$out" | grep -q 'NTSYNC_DRIVER_MISSING' && ok || bad "ntsync missing driver not reported: $out"
printf '200 ntsync\n' > "$T/proc/misc"
unset ACE6_NTSYNC_DEV
rm -f "$T/dev/ntsync"
else
echo "SKIP: ntsync node tests (mknod not permitted in this environment)" >&2
fi

# service.sh: restore opt-in settings after boot using fake proc/sys/data
run restore-all >/dev/null 2>&1 || true
rm -f "$ACE6_CONF" "$ACE6_STATE" "$ACE6_STATE.tx" "$ACE6_WEAKNET_PREV" "$ACE6_IPFWD_OWNERS" "$T/tables/inet.ace6_nat" "$T/tables/inet.ace6_fwd" "$T/tables/inet.ace6_prio"
printf 'cubic\n' > "$T/proc/sys/net/ipv4/tcp_congestion_control"; printf 'fq_codel\n' > "$T/proc/sys/net/core/default_qdisc"; printf '0\n' > "$T/proc/sys/net/ipv4/ip_forward"
printf '0\n' > "$T/proc/sys/net/ipv4/tcp_mtu_probing"; printf '0\n' > "$T/proc/sys/net/ipv4/tcp_retries2"
for k in tcp_syn_retries tcp_fastopen tcp_slow_start_after_idle; do printf '0\n' > "$T/proc/sys/net/ipv4/$k"; done
mkdir -p "$T/dev" "$T/sys/module/damon_reclaim/parameters" "$T/sys/module/damon_lru_sort/parameters"
printf 'N\n' > "$T/sys/module/damon_reclaim/parameters/enabled"; printf 'N\n' > "$T/sys/module/damon_lru_sort/parameters/enabled"
printf '200 ntsync\n' > "$T/proc/misc"
cat > "$ACE6_CONF" <<'CONF'
BBR_VERSION=bbr3
BBR=on
CAKE=on
IP_FWD=off
NTSYNC=on
DAMON_RECLAIM=on
DAMON_LRU_SORT=on
NETPRIO=on
WEAKNET=on
NFT_NAT=on
FWD_ON=on
FWD_PROTO=tcp
FWD_PORT=2222
FWD_TO_IP=192.168.66.2
FWD_TO_PORT=22
CONF
if [ "$MKNOD_OK" != 1 ]; then
  grep -v '^NTSYNC=on$' "$ACE6_CONF" > "$ACE6_CONF.tmp"; mv "$ACE6_CONF.tmp" "$ACE6_CONF"
fi
SVC_LOG="$T/service.log"; rm -f "$SVC_LOG"; : > "$SVC_LOG"
ACE6_NTSYNC_DEV="$T/dev/ntsync" ACE6_SERVICE_LOG="$SVC_LOG" sh "$ROOT/ace6_kernel_center/service.sh" 2>&1 | tail -2
for k in BBR CAKE NETPRIO WEAKNET NFT_NAT FWD DAMON_RECLAIM DAMON_LRU_SORT; do
  grep -q "restore $k: ok" "$SVC_LOG" && ok || bad "service restore $k not ok: $(cat "$SVC_LOG")"
done
if [ "$MKNOD_OK" = 1 ]; then
  grep -q 'restore NTSYNC: ok' "$SVC_LOG" && ok || bad "service restore NTSYNC not ok: $(cat "$SVC_LOG")"
fi
assert_eq "$(cat "$T/proc/sys/net/ipv4/tcp_congestion_control")" bbr3 "service bbr"
assert_eq "$(cat "$T/proc/sys/net/core/default_qdisc")" cake "service cake"
assert_eq "$(cat "$T/proc/sys/net/ipv4/ip_forward")" 1 "service nat ip_forward"
assert_eq "$(cat "$T/proc/sys/net/ipv4/tcp_mtu_probing")" 1 "service weaknet"
assert_eq "$(cat "$T/sys/module/damon_reclaim/parameters/enabled")" Y "service damon reclaim"
assert_eq "$(cat "$T/sys/module/damon_lru_sort/parameters/enabled")" Y "service damon sort"
[ "$MKNOD_OK" = 1 ] && { [ -c "$T/dev/ntsync" ] && ok || bad "service ntsync node"; }
[ -f "$T/tables/inet.ace6_nat" ] && ok || bad "service nat table"
[ -f "$T/tables/inet.ace6_fwd" ] && ok || bad "service fwd table"
[ -f "$T/tables/inet.ace6_prio" ] && ok || bad "service netprio table"
# idempotent second boot
ACE6_NTSYNC_DEV="$T/dev/ntsync" ACE6_SERVICE_LOG="$SVC_LOG" sh "$ROOT/ace6_kernel_center/service.sh" 2>&1 | tail -1
! grep -q 'FAILED' "$SVC_LOG" && ok || bad "service second run had failure: $(cat "$SVC_LOG")"
# cleanup after service test
rm -f "$T/dev/ntsync"; run restore-all >/dev/null 2>&1 || true; rm -f "$T/proc/misc"

# restore-all with nft unavailable must flag NETPRIO=on (table would remain) and keep config
printf 'NETPRIO=on\n' > "$ACE6_CONF"; cp "$T/bin/nft" "$T/nft.real"; rm -f "$T/bin/nft"
out=$(run restore-all); mv "$T/nft.real" "$T/bin/nft"
echo "$out" | grep -q 'RESTORE_FAILED' && echo "$out" | grep -q 'nft_unavailable' && ok || bad "restore-all nft unavailable + NETPRIO: $out"
[ -f "$ACE6_CONF" ] && ok || bad "restore-all nft unavailable removed config"
# stale owner lock recovery
rm -f "$ACE6_CONF" "$ACE6_STATE" "$ACE6_IPFWD_OWNERS"; rmdir "$ACE6_IPFWD_OWNERS.lock" 2>/dev/null || true
mkdir -p "$ACE6_IPFWD_OWNERS.lock"; printf '999999\n' > "$ACE6_IPFWD_OWNERS.lock/pid"
out=$(run ip_forward on); echo "$out" | grep -q 'IP_FWD=on' && ok || bad "stale ipfwd owner lock not recovered: $out"
run ip_forward off >/dev/null; [ ! -e "$ACE6_IPFWD_OWNERS.lock" ] && ok || bad "ipfwd owner lock left"

# lock dir with no PID recovered after age grace (fresh pid-less lock is not stolen)
rmdir "$ACE6_CONF.lock" 2>/dev/null || true; mkdir -p "$ACE6_CONF.lock"; touch -d '60 seconds ago' "$ACE6_CONF.lock"
run cake on >/dev/null; [ ! -e "$ACE6_CONF.lock" ] && ok || bad "old pid-less config lock not reclaimed"
run cake off >/dev/null 2>&1 || true
rmdir "$ACE6_CONF.lock" 2>/dev/null || true; mkdir -p "$ACE6_CONF.lock"
run cake on >/dev/null 2>&1; run cake off >/dev/null 2>&1 || true
[ -d "$ACE6_CONF.lock" ] && ok || bad "fresh pid-less lock was stolen (should remain and time out)"
rmdir "$ACE6_CONF.lock" 2>/dev/null || true
# diagnose: IP_FWD=on without owner is abnormal
rm -f "$ACE6_CONF" "$ACE6_IPFWD_OWNERS"; printf 'IP_FWD=on\n' > "$ACE6_CONF"; printf '0\n' > "$T/proc/sys/net/ipv4/ip_forward"
run ip_forward off >/dev/null 2>&1 || true
printf 'IP_FWD=on\n' > "$ACE6_CONF"
out=$(run diagnose); echo "$out" | grep -q 'IP_FWD_OWNERS|abnormal' && ok || bad "diagnose missed IP_FWD config on without owner: $out"
rm -f "$ACE6_CONF"

# diagnose: binfmt / ntsync / DAMON config-vs-runtime consistency
rm -f "$BINFMT/ace6-qemu-x86_64" "$BINFMT/ace6-box64"; : > "$BINFMT/register"
printf 'BINFMT_QEMU_X86_64=%s\n' "$T/fakeinterp" > "$ACE6_CONF"
out=$(run diagnose); echo "$out" | grep -q 'BINFMT_STATE|abnormal' && ok || bad "diagnose binfmt configured-not-enabled: $out"
printf 'enabled\n' > "$BINFMT/ace6-qemu-x86_64"
out=$(run diagnose); echo "$out" | grep -q 'BINFMT_STATE|normal' && ok || bad "diagnose binfmt consistent: $out"
rm -f "$ACE6_CONF"
out=$(run diagnose); echo "$out" | grep -q 'BINFMT_STATE|warning' && ok || bad "diagnose binfmt entry-without-config: $out"
rm -f "$BINFMT/register"; printf 'BINFMT_QEMU_X86_64=%s\n' "$T/fakeinterp" > "$ACE6_CONF"
out=$(run diagnose); echo "$out" | grep -q 'BINFMT_STATE|unsupported' && ok || bad "diagnose binfmt unavailable+config: $out"
: > "$BINFMT/register"; rm -f "$BINFMT/ace6-qemu-x86_64" "$ACE6_CONF"
printf '200 ntsync\n' > "$T/proc/misc"; mkdir -p "$T/dev"
export ACE6_NTSYNC_DEV="$T/dev/ntsync_diag"; rm -f "$ACE6_NTSYNC_DEV"
printf 'NTSYNC=on\n' > "$ACE6_CONF"
out=$(run diagnose); echo "$out" | grep -q 'NTSYNC_STATE|abnormal' && ok || bad "diagnose ntsync configured-no-node: $out"
if [ "$MKNOD_OK" = 1 ]; then
  mknod "$ACE6_NTSYNC_DEV" c 10 200 2>/dev/null
  out=$(run diagnose); echo "$out" | grep -q 'NTSYNC_STATE|normal' && ok || bad "diagnose ntsync consistent: $out"
  printf 'NTSYNC=off\n' > "$ACE6_CONF"
  out=$(run diagnose); echo "$out" | grep -q 'NTSYNC_STATE|warning' && ok || bad "diagnose ntsync node-without-setting: $out"
else
  echo "SKIP: diagnose ntsync node cases (mknod not permitted in this environment)" >&2
fi
unset ACE6_NTSYNC_DEV; rm -f "$T/dev/ntsync_diag" "$T/proc/misc" "$ACE6_CONF"
mkdir -p "$T/sys/module/damon_reclaim/parameters" "$T/sys/module/damon_lru_sort/parameters"
printf 'N\n' > "$T/sys/module/damon_reclaim/parameters/enabled"; printf 'N\n' > "$T/sys/module/damon_lru_sort/parameters/enabled"
printf 'DAMON_RECLAIM=on\nDAMON_LRU_SORT=off\n' > "$ACE6_CONF"
out=$(run diagnose); echo "$out" | grep -q 'DAMON_RECLAIM_STATE|abnormal' && ok || bad "diagnose damon configured-off: $out"
printf 'Y\n' > "$T/sys/module/damon_reclaim/parameters/enabled"
out=$(run diagnose); echo "$out" | grep -q 'DAMON_RECLAIM_STATE|normal' && ok || bad "diagnose damon consistent: $out"
printf 'Y\n' > "$T/sys/module/damon_lru_sort/parameters/enabled"
out=$(run diagnose); echo "$out" | grep -q 'DAMON_LRU_SORT_STATE|warning' && ok || bad "diagnose damon runtime-on-without-setting: $out"
rm -f "$ACE6_CONF"

# P1 read-only templates (no rules applied)
for t in flowtable synproxy bridge; do
    out=$(run nft_template "$t"); echo "$out" | grep -q 'table ' && ok || bad "nft_template $t missing table"
done
out=$(run nft_template flowtable); echo "$out" | grep -q 'flowtable ft' && ok || bad "flowtable template body"
out=$(run nft_template synproxy); echo "$out" | grep -q 'synproxy mss' && ok || bad "synproxy template body"
out=$(run nft_template bridge); echo "$out" | grep -q 'table bridge' && ok || bad "bridge template body"
# P1 diagnostics: config unreadable must be unverifiable, never normal
printf 'unknown_gz=1\n' > "$T/proc/config.gz"
out=$(run diagnose); echo "$out" | grep -q 'NFT_FLOW_TABLE|unverifiable' && ok || bad "P1 diag should be unverifiable without IKCONFIG"
# diagnose read-only
out=$(run diagnose); echo "$out" | grep -q 'DIAG_END=yes' && ok || bad "diagnose"
# multi-process concurrency: config lock, lock timeout, owner lock
LIB="$T/control-lib.sh"
awk '/^case "\$1" in/{exit} {print}' "$CTRL" > "$LIB"
OLD_CONF=$ACE6_CONF; OLD_STATE=$ACE6_STATE; OLD_OWNERS=$ACE6_IPFWD_OWNERS
export ACE6_CONF="$T/conc.conf" ACE6_STATE="$T/conc.state" ACE6_IPFWD_OWNERS="$T/conc.owners"
rm -f "$ACE6_CONF" "$ACE6_STATE" "$ACE6_IPFWD_OWNERS"; rmdir "$ACE6_CONF.lock" 2>/dev/null || true
_i=1
while [ "$_i" -le 10 ]; do
    sh -c '. "$1"; set_conf "C$2" "v$2"' sh "$LIB" "$_i" &
    _i=$((_i + 1))
done
wait
assert_eq "$(grep -c '^C[0-9]*=v' "$ACE6_CONF")" 10 "concurrent set_conf: all 10 keys present"
assert_eq "$(cut -d= -f1 "$ACE6_CONF" | sort | uniq -d | wc -l | tr -d ' ')" 0 "concurrent set_conf: unique keys"
[ -z "$(ls -d "$ACE6_CONF".lock "$ACE6_CONF".tmp.* "$ACE6_STATE".lock 2>/dev/null)" ] && ok || bad "concurrent writes left lock/temp files"
# waits for a live lock holder then succeeds
mkdir -p "$ACE6_CONF.lock"; printf '%s\n' "$$" > "$ACE6_CONF.lock/pid"
( sleep 0.6; rm -f "$ACE6_CONF.lock/pid"; rmdir "$ACE6_CONF.lock" 2>/dev/null ) &
_holder=$!
sh -c '. "$1"; set_conf WAIT_TEST ok' sh "$LIB"; _rc=$?
wait "$_holder" 2>/dev/null || true
assert_eq "$_rc" 0 "set_conf waits for live lock holder"
grep -qx 'WAIT_TEST=ok' "$ACE6_CONF" && ok || bad "waiting set_conf did not write"
# times out without corrupting config
sleep 3 & _sp=$!
mkdir -p "$ACE6_CONF.lock"; printf '%s\n' "$_sp" > "$ACE6_CONF.lock/pid"
sh -c '. "$1"; set_conf TIMEOUT_TEST x' sh "$LIB"; _rc=$?
kill "$_sp" 2>/dev/null; wait "$_sp" 2>/dev/null || true
rm -f "$ACE6_CONF.lock/pid"; rmdir "$ACE6_CONF.lock" 2>/dev/null || true
assert_eq "$_rc" 1 "set_conf fails when lock is held beyond timeout"
grep -q '^TIMEOUT_TEST=' "$ACE6_CONF" && bad "timed-out set_conf wrote key" || ok
# concurrent owners: unique owner record and clean lock
printf '0\n' > "$T/proc/sys/net/ipv4/ip_forward"; rm -f "$ACE6_STATE" "$ACE6_IPFWD_OWNERS"
_i=1
while [ "$_i" -le 8 ]; do sh "$CTRL" ip_forward on >/dev/null 2>&1 & _i=$((_i + 1)); done
wait
assert_eq "$(grep -c '^ip_forward$' "$ACE6_IPFWD_OWNERS" 2>/dev/null)" 1 "concurrent ip_forward on: owner once"
assert_eq "$(cat "$T/proc/sys/net/ipv4/ip_forward")" 1 "concurrent ip_forward on: ip_forward=1"
[ ! -e "$ACE6_IPFWD_OWNERS.lock" ] && ok || bad "owner lock left after concurrent on"
_i=1
while [ "$_i" -le 8 ]; do sh "$CTRL" ip_forward off >/dev/null 2>&1 & _i=$((_i + 1)); done
wait
[ ! -s "$ACE6_IPFWD_OWNERS" ] && ok || bad "concurrent ip_forward off left owners"
assert_eq "$(cat "$T/proc/sys/net/ipv4/ip_forward")" 0 "concurrent ip_forward off: ip_forward=0"
[ ! -e "$ACE6_IPFWD_OWNERS.lock" ] && ok || bad "owner lock left after concurrent off"
export ACE6_CONF="$OLD_CONF" ACE6_STATE="$OLD_STATE" ACE6_IPFWD_OWNERS="$OLD_OWNERS"

# real bundled nft in an isolated network namespace (skip when unavailable on this host)
NFT_BIN="$ROOT/ace6_kernel_center/bin/nft"
if [ -x "$NFT_BIN" ] && unshare -n true 2>/dev/null && "$NFT_BIN" --version >/dev/null 2>&1; then
    RT="$T/realnft"; mkdir -p "$RT/data" "$RT/proc/sys/net/ipv4" "$RT/sys"
    printf '0\n' > "$RT/proc/sys/net/ipv4/ip_forward"
    cat > "$RT/run.sh" <<'EOS'
#!/bin/sh
set -e
RT="$1"; CTRL="$2"; NFTB="$3"
export ACE6_DATA="$RT/data" ACE6_CONF="$RT/data/conf" ACE6_STATE="$RT/data/state"
export ACE6_PROC="$RT/proc" ACE6_SYS="$RT/sys" ACE6_IPFWD_OWNERS="$RT/data/owners" ACE6_NFT="$NFTB"
sh "$CTRL" nft_nat on >/dev/null
sh "$CTRL" nft_forward set tcp 2222 192.168.66.2 22 >/dev/null
sh "$CTRL" netprio on >/dev/null
"$NFTB" list table inet ace6_nat >/dev/null
"$NFTB" list table inet ace6_fwd >/dev/null
"$NFTB" list table inet ace6_prio >/dev/null
sh "$CTRL" nft_nat off >/dev/null
sh "$CTRL" nft_forward clear >/dev/null
sh "$CTRL" netprio off >/dev/null
[ -z "$("$NFTB" list tables 2>/dev/null)" ]
EOS
    unshare -n sh "$RT/run.sh" "$RT" "$CTRL" "$NFT_BIN" >/dev/null 2>&1 && ok || bad "real bundled nft: apply/list/remove in isolated netns"
else
    echo "SKIP: real bundled nft test (needs aarch64 binary + unshare -n)" >&2
fi

echo "control host simulation: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
