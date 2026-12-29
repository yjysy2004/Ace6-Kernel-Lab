#!/system/bin/sh
# KernelSU/FinaSU extracts this module; keep the helper scripts executable.
chmod 0755 "$MODPATH/service.sh" "$MODPATH/uninstall.sh" "$MODPATH/scripts/control.sh" 2>/dev/null || true
