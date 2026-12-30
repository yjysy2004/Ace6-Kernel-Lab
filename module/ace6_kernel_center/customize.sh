#!/system/bin/sh
# KernelSU/FinaSU extracts this module; keep the helper scripts executable.
chmod 0755 "$MODPATH/service.sh" "$MODPATH/uninstall.sh" "$MODPATH/scripts/control.sh" "$MODPATH/scripts/veth-bridge.sh" "$MODPATH/scripts/mount-share.sh" 2>/dev/null || true
chmod 0755 "$MODPATH/bin/nft" "$MODPATH/bin/nft.bin" "$MODPATH/lib/ld-musl-aarch64.so.1" 2>/dev/null || true
