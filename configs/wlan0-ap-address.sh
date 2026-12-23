#!/bin/bash
set -euo pipefail
IP=/usr/sbin/ip
SYSCTL=/usr/sbin/sysctl
IFACE=wlan0

# Assign the AP gateway address after hostapd has enabled the BSS
$SYSCTL -qw "net.ipv6.conf.${IFACE}.disable_ipv6=1" || true
$IP addr replace 192.168.100.1/24 dev "$IFACE"
$IP link set "$IFACE" up
exit 0
