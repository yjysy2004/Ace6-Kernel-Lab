#!/system/bin/sh
MARK=/data/adb/ace6_kernel_center.ntsync
if [ -f "$MARK" ] && [ -c /dev/ntsync ]; then
    rm -f /dev/ntsync
fi
rm -f "$MARK" /data/adb/ace6_kernel_center.conf
