#!/system/bin/sh
MODDIR=${0%/*}
# Restore only what this module recorded/modified; never delete user files or other modules' rules.
restore_ok=1
if [ -f "$MODDIR/scripts/control.sh" ]; then
    sh "$MODDIR/scripts/control.sh" restore-all >/dev/null 2>&1 || restore_ok=0
fi
if [ "$restore_ok" = 1 ]; then
    rm -f /data/adb/ace6_kernel_center.conf /data/adb/ace6_kernel_center.state \
          /data/adb/ace6_kernel_center.state.tx /data/adb/ace6_kernel_center.ntsync \
          /data/adb/ace6_kernel_center.weaknet.prev /data/adb/ace6_kernel_center.ipfwd \
          /data/adb/ace6_kernel_center.service.log /data/adb/ace6_kernel_center.nft.old.* \
          /data/adb/ace6_kernel_center.nft.new.* /data/adb/ace6_kernel_center.nat.rules.* \
          /data/adb/ace6_kernel_center.fwd.rules.* 2>/dev/null
else
    # restore-all failed: keep config/state/owners so a retry can recover; do not claim uninstall cleaned them.
    echo "restore-all failed; preserved /data/adb/ace6_kernel_center.{conf,state,ipfwd,state.tx} for retry" >&2
    exit 1
fi
