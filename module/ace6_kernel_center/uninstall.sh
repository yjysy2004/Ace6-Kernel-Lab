#!/system/bin/sh
MODDIR=${0%/*}
D=${ACE6_DATA:-/data/adb}
# Restore only what this module recorded/modified; never delete user files or other modules' rules.
restore_ok=1
if [ -f "$MODDIR/scripts/control.sh" ]; then
    sh "$MODDIR/scripts/control.sh" restore-all >/dev/null 2>&1 || restore_ok=0
fi
if [ "$restore_ok" = 1 ]; then
    rm -f "$D/ace6_kernel_center.conf" "$D/ace6_kernel_center.state" \
          "$D/ace6_kernel_center.state.tx" "$D/ace6_kernel_center.ntsync" \
          "$D/ace6_kernel_center.weaknet.prev" "$D/ace6_kernel_center.ipfwd" \
          "$D/ace6_kernel_center.service.log" "$D"/ace6_kernel_center.nft.old.* \
          "$D"/ace6_kernel_center.nft.new.* "$D"/ace6_kernel_center.nat.rules.* \
          "$D"/ace6_kernel_center.fwd.rules.* 2>/dev/null
else
    # restore-all failed: keep config/state/owners so a retry can recover; do not claim uninstall cleaned them.
    echo "restore-all failed; preserved $D/ace6_kernel_center.{conf,state,ipfwd,state.tx} for retry" >&2
    exit 1
fi
