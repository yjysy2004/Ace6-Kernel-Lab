#!/system/bin/sh
MODDIR=${0%/*}
# Restore only what this module recorded/modified; never delete user files or other modules' rules.
if [ -f "$MODDIR/scripts/control.sh" ]; then
    sh "$MODDIR/scripts/control.sh" restore-all >/dev/null 2>&1 || true
fi
rm -f /data/adb/ace6_kernel_center.conf /data/adb/ace6_kernel_center.state \
      /data/adb/ace6_kernel_center.ntsync /data/adb/ace6_kernel_center.weaknet.prev \
      /data/adb/ace6_kernel_center.ipfwd /data/adb/ace6_kernel_center.service.log \
      /data/adb/ace6_kernel_center.nft.old.* /data/adb/ace6_kernel_center.nft.new.* \
      /data/adb/ace6_kernel_center.nat.rules.* /data/adb/ace6_kernel_center.fwd.rules.* 2>/dev/null
