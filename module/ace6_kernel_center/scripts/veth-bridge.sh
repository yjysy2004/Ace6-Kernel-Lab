#!/system/bin/sh
# Ace6 Kernel Center - ready-to-use veth + bridge container network helper.
# This is the supported replacement for IPVLAN L3S: host conntrack/NAT works
# because the container's traffic enters the host stack through veth + bridge.
# Requires root (FinaSU/KernelSU shell) and stock /system/bin/ip, nsenter, iptables.
set -u
PATH=/system/bin:/system/xbin:/vendor/bin:$PATH
export PATH

BRIDGE_DEFAULT=br-ace6
HOST_IP_DEFAULT=192.168.66.1/24
CTR_IP_DEFAULT=192.168.66.2/24
SUBNET_DEFAULT=192.168.66.0/24
IPT="iptables -w"

die() { echo "veth-bridge: $*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || die "缺少命令 $1"; }

ensure_bridge() {
    br=$1
    ipaddr=$2
    if ! ip link show dev "$br" >/dev/null 2>&1; then
        ip link add name "$br" type bridge || die "创建网桥 $br 失败"
    fi
    ip link set dev "$br" up || die "拉起网桥 $br 失败"
    if ! ip addr show dev "$br" 2>/dev/null | grep -qF "inet $ipaddr"; then
        ip addr add "$ipaddr" dev "$br" 2>/dev/null || true
    fi
}

cmd_up() {
    pid=${1:-}
    [ -n "$pid" ] || die "用法: veth-bridge.sh up <容器PID> [容器IP/掩码] [宿主桥IP/掩码] [网桥名]"
    case "$pid" in ''|*[!0-9]*) die "容器 PID 必须是数字" ;; esac
    ctr_ip=${2:-$CTR_IP_DEFAULT}
    host_ip=${3:-$HOST_IP_DEFAULT}
    br=${4:-$BRIDGE_DEFAULT}
    [ -d "/proc/$pid/ns/net" ] || die "找不到 /proc/$pid/ns/net（容器/PID 是否正确）"
    need ip
    need nsenter
    vh="vh$pid"
    vc="vc$pid"
    ensure_bridge "$br" "$host_ip"
    ip link del dev "$vh" 2>/dev/null || true
    ip link add name "$vh" type veth peer name "$vc" || die "创建 veth 失败"
    ip link set dev "$vh" master "$br" || { ip link del dev "$vh" 2>/dev/null; die "把 $vh 加入 $br 失败"; }
    ip link set dev "$vh" up || die "拉起 $vh 失败"
    ip link set dev "$vc" netns "$pid" || { ip link del dev "$vh" 2>/dev/null; die "把 $vc 移入容器命名空间失败"; }
    nsenter -t "$pid" -n ip link set dev lo up 2>/dev/null || true
    nsenter -t "$pid" -n ip link set dev "$vc" up || die "容器侧拉起 $vc 失败"
    nsenter -t "$pid" -n ip addr flush dev "$vc" 2>/dev/null || true
    nsenter -t "$pid" -n ip addr add "$ctr_ip" dev "$vc" || die "容器侧配置地址失败"
    gw=${host_ip%%/*}
    nsenter -t "$pid" -n ip route replace default via "$gw" dev "$vc" 2>/dev/null || true
    echo "[OK] 容器 $pid 已接入网桥 $br"
    echo "     容器侧: $vc = $ctr_ip，默认网关 $gw"
    echo "     宿主侧: $vh -> $br（$host_ip）"
    echo "[i] 需要外网访问/NAT：sh $0 nat on"
    echo "[i] 容器 DNS 与 /etc/resolv.conf 由容器运行时/rootfs 配置"
}

cmd_down() {
    pid=${1:-}
    [ -n "$pid" ] || die "用法: veth-bridge.sh down <容器PID> [网桥名]"
    need ip
    vh="vh$pid"
    if ip link show dev "$vh" >/dev/null 2>&1; then
        ip link del dev "$vh" || die "删除 $vh 失败"
        echo "[OK] 已删除 $vh（容器侧对端一并删除；网桥保留）"
    else
        echo "[i] 未找到 $vh，无需处理"
    fi
}

cmd_nat() {
    mode=${1:-}
    net=${2:-$SUBNET_DEFAULT}
    br=${3:-$BRIDGE_DEFAULT}
    need iptables
    case "$mode" in
        on)
            if ! sh "$(dirname "$0")/control.sh" ipfwd acquire veth >/dev/null 2>&1; then
                sysctl -w net.ipv4.ip_forward=1 >/dev/null 2>&1 || echo 1 > /proc/sys/net/ipv4/ip_forward 2>/dev/null || true
            fi
            $IPT -t nat -C POSTROUTING -s "$net" ! -o "$br" -j MASQUERADE 2>/dev/null || $IPT -t nat -A POSTROUTING -s "$net" ! -o "$br" -j MASQUERADE || die "添加 NAT 规则失败"
            $IPT -C FORWARD -i "$br" -j ACCEPT 2>/dev/null || $IPT -A FORWARD -i "$br" -j ACCEPT || die "添加 FORWARD 规则失败"
            $IPT -C FORWARD -o "$br" -j ACCEPT 2>/dev/null || $IPT -A FORWARD -o "$br" -j ACCEPT || die "添加 FORWARD 规则失败"
            echo "[OK] 已开启宿主机 NAT/转发：$net 经非 $br 接口 MASQUERADE；FORWARD 放行 $br"
            echo "[i] 网桥需先创建：veth-bridge.sh up <容器PID>"
            ;;
        off)
            $IPT -t nat -D POSTROUTING -s "$net" ! -o "$br" -j MASQUERADE 2>/dev/null || true
            $IPT -D FORWARD -i "$br" -j ACCEPT 2>/dev/null || true
            $IPT -D FORWARD -o "$br" -j ACCEPT 2>/dev/null || true
            sh "$(dirname "$0")/control.sh" ipfwd release veth >/dev/null 2>&1 || true
            echo "[OK] 已移除 veth+bridge 的 NAT/FORWARD 规则（ip_forward 按记录恢复/保留其他依赖）"
            ;;
        *) die "用法: veth-bridge.sh nat on|off [网段] [网桥名]" ;;
    esac
}

cmd_status() {
    echo "== veth-bridge 状态 =="
    printf 'ip_forward='; cat /proc/sys/net/ipv4/ip_forward 2>/dev/null || echo '?'
    ip -o link show type bridge 2>/dev/null | awk '{print "bridge: "$2}' || true
    ip -o link show 2>/dev/null | awk '/ vh[0-9]+[:@]| vc[0-9]+[:@]/ {print "veth: "$2" master="$NF}' || true
    if command -v iptables >/dev/null 2>&1; then
        iptables -w -t nat -S POSTROUTING 2>/dev/null | grep -F 'MASQUERADE' | sed 's/^/nat: /' || true
        iptables -w -S FORWARD 2>/dev/null | grep -E 'br-ace6|ACCEPT' | sed 's/^/filter: /' || true
    fi
    echo "== 用法 =="
    echo "  up <容器PID> [容器IP/掩码] [宿主桥IP/掩码] [网桥名]"
    echo "  nat on|off [网段] [网桥名]"
    echo "  down <容器PID>"
}

case "${1:-}" in
    up) shift; cmd_up "$@" ;;
    down) shift; cmd_down "$@" ;;
    nat) shift; cmd_nat "$@" ;;
    status) cmd_status ;;
    ''|help|-h|--help)
        echo "用法: veth-bridge.sh up <容器PID> [容器IP/掩码] [宿主桥IP/掩码] [网桥名]"
        echo "      veth-bridge.sh nat on|off [网段] [网桥名]"
        echo "      veth-bridge.sh down <容器PID>"
        echo "      veth-bridge.sh status"
        echo "默认: 网桥 $BRIDGE_DEFAULT，宿主 $HOST_IP_DEFAULT，容器 $CTR_IP_DEFAULT"
        ;;
    *) die "未知命令 $1（用 help 查看用法）" ;;
esac
