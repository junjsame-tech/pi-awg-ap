#!/bin/bash
set -euo pipefail
IW=/usr/sbin/iw
IP=/usr/sbin/ip
RFKILL=/usr/sbin/rfkill
IFACE=wlan0

# wlan0 is dedicated to the AP (NetworkManager must not manage it).
# Reset any stale configuration before hostapd takes over.
# systemd-rfkill may restore a saved soft-block on boot, so unblock explicitly.
if [ -x "$RFKILL" ]; then
    "$RFKILL" unblock wifi || true
fi
$IP link set "$IFACE" down || true
$IP addr flush dev "$IFACE" || true
# Keep the interface in AP mode; hostapd will bring it up and configure the BSS.
$IW dev "$IFACE" set type __ap 2>/dev/null || true
exit 0
