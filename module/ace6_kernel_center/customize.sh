#!/system/bin/sh
# KernelSU/FinaSU extracts this module; keep the helper scripts executable.
chmod 0700 "$MODPATH/scripts/ace6-reader" || abort '读取器权限设置失败'
chmod 0755 "$MODPATH/service.sh" "$MODPATH/uninstall.sh" "$MODPATH/scripts/control.sh" 2>/dev/null || true
