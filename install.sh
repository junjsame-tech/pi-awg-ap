#!/usr/bin/env bash
#
# Wi-Fi access point with split routing via AmneziaWG on a Raspberry Pi 3B
#
# Usage:
#   sudo bash install.sh
#   sudo bash install.sh --ssid MyAP --passphrase 'MyPassphrase' --channel 6 --country RU
#   sudo bash install.sh --awg-conf /path/to/awg0.conf
#
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SSID="Pi-AWG"
PASSPHRASE="raspberry12345"
CHANNEL="9"
COUNTRY="RU"
AWG_SRC=""
SKIP_APT=0

AWG_TARGET="/etc/amnezia/amneziawg/awg0.conf"
BACKUP_ROOT="/root/pi-setup-backup"
BACKUP_DIR=""

usage() {
    cat <<'EOF'
Usage: sudo bash install.sh [options]

Options:
  --ssid NAME          Wi-Fi SSID (default: Pi-AWG)
  --passphrase PASS    WPA2 passphrase, 8-63 chars (default: raspberry12345)
  --channel N          2.4 GHz channel 1-13 (default: 9)
  --country CC         Two-letter country code (default: RU)
  --awg-conf PATH      Install this AmneziaWG config as /etc/amnezia/amneziawg/awg0.conf
                       If omitted, an existing awg0.conf is reused and patched.
  --skip-apt           Do not install missing packages with apt-get
  -h, --help           Show this help

The script assumes interfaces:
  wlan0  - Wi-Fi AP, 192.168.100.1/24, DHCP 192.168.100.10-200
  eth0   - main uplink / default route
  awg0   - AmneziaWG tunnel, policy routing fwmark 0x1 -> table 100
EOF
}

log()  { printf '\n\033[1;32m==> %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33mWARNING: %s\033[0m\n' "$*" >&2; }
die()  { printf '\033[1;31mERROR: %s\033[0m\n' "$*" >&2; exit 1; }

trap 'rc=$?; if [ "$rc" -ne 0 ]; then echo "ERROR: install failed at line $LINENO: $BASH_COMMAND (rc=$rc)" >&2; fi' ERR

while [ "$#" -gt 0 ]; do
    case "$1" in
        --ssid)
            [ "$#" -ge 2 ] || die "--ssid requires a value"
            SSID="$2"; shift 2 ;;
        --passphrase)
            [ "$#" -ge 2 ] || die "--passphrase requires a value"
            PASSPHRASE="$2"; shift 2 ;;
        --channel)
            [ "$#" -ge 2 ] || die "--channel requires a value"
            CHANNEL="$2"; shift 2 ;;
        --country)
            [ "$#" -ge 2 ] || die "--country requires a value"
            COUNTRY="$2"; shift 2 ;;
        --awg-conf)
            [ "$#" -ge 2 ] || die "--awg-conf requires a path"
            AWG_SRC="$2"; shift 2 ;;
        --skip-apt)
            SKIP_APT=1; shift ;;
        -h|--help)
            usage; exit 0 ;;
        *)
            echo "Unknown option: $1" >&2
            usage >&2
            exit 2 ;;
    esac
done

[ "$EUID" -eq 0 ] || die "run this script as root (sudo bash install.sh)"

# ---- Validate options --------------------------------------------------------
[[ -n "$SSID" && "$SSID" != *$'\n'* && "${#SSID}" -le 32 ]] \
    || die "SSID must be 1-32 characters and contain no newline"
[[ "${#PASSPHRASE}" -ge 8 && "${#PASSPHRASE}" -le 63 && "$PASSPHRASE" != *$'\n'* ]] \
    || die "passphrase must be 8-63 characters and contain no newline"
[[ "$CHANNEL" =~ ^[0-9]+$ ]] && [ "$CHANNEL" -ge 1 ] && [ "$CHANNEL" -le 13 ] \
    || die "channel must be an integer 1-13"
COUNTRY="$(printf '%s' "$COUNTRY" | tr '[:lower:]' '[:upper:]')"
[[ "$COUNTRY" =~ ^[A-Z]{2}$ ]] || die "country must be a two-letter code, e.g. RU"
if [ -n "$AWG_SRC" ] && [ ! -f "$AWG_SRC" ]; then
    die "AWG config not found: $AWG_SRC"
fi

for required in \
    "$SCRIPT_DIR/scripts/patch-awg.py" \
    "$SCRIPT_DIR/scripts/render-template.py" \
    "$SCRIPT_DIR/configs/hostapd.conf.template" \
    "$SCRIPT_DIR/configs/dnsmasq.conf" \
    "$SCRIPT_DIR/configs/nftables.conf"; do
    [ -f "$required" ] || die "repository file missing: $required"
done

# ---- Install missing base packages ------------------------------------------
log "Checking dependencies"
missing_pkgs=0
for bin in /usr/sbin/hostapd /usr/sbin/iw /usr/sbin/nft /usr/sbin/dnsmasq; do
    [ -x "$bin" ] || missing_pkgs=1
done
if [ ! -x /usr/sbin/rfkill ] && ! command -v rfkill >/dev/null 2>&1; then
    missing_pkgs=1
fi
if [ ! -f /lib/firmware/regulatory.db ] && [ ! -f /usr/lib/firmware/regulatory.db ]; then
    missing_pkgs=1
fi
command -v nmcli >/dev/null 2>&1 || missing_pkgs=1
command -v python3 >/dev/null 2>&1 || missing_pkgs=1

if [ "$missing_pkgs" -eq 1 ]; then
    if [ "$SKIP_APT" -eq 1 ]; then
        die "missing base packages; install hostapd dnsmasq-base nftables iw rfkill wireless-regdb network-manager python3 or rerun without --skip-apt"
    fi
    log "Installing base packages"
    export DEBIAN_FRONTEND=noninteractive
    apt-get update
    apt-get install -y hostapd dnsmasq-base nftables iw rfkill wireless-regdb network-manager python3
fi

[ -x /usr/sbin/hostapd ] || die "/usr/sbin/hostapd is not installed"
[ -x /usr/sbin/dnsmasq ] || die "/usr/sbin/dnsmasq is not installed"
[ -x /usr/sbin/nft ] || die "/usr/sbin/nft is not installed"
[ -x /usr/sbin/iw ] || die "/usr/sbin/iw is not installed"
RFKILL_BIN="$(command -v rfkill 2>/dev/null || true)"
if [ -z "$RFKILL_BIN" ] && [ -x /usr/sbin/rfkill ]; then
    RFKILL_BIN=/usr/sbin/rfkill
fi
[ -n "$RFKILL_BIN" ] && [ -x "$RFKILL_BIN" ] || die "rfkill is not installed"
command -v nmcli >/dev/null 2>&1 || die "nmcli is not installed"
command -v python3 >/dev/null 2>&1 || die "python3 is not installed"

if ! /usr/sbin/dnsmasq --version 2>&1 | grep -q 'nftset'; then
    die "dnsmasq must be compiled with nftset support (found: $(/usr/sbin/dnsmasq --version 2>&1 | head -2 | tr '\n' ' '))"
fi

for bin in /usr/bin/awg /usr/bin/awg-quick; do
    [ -x "$bin" ] || die "AmneziaWG tool not found: $bin"
done
if ! command -v amneziawg-go >/dev/null 2>&1 && [ ! -x /usr/local/bin/amneziawg-go ]; then
    die "amneziawg-go not found (expected in PATH or /usr/local/bin/amneziawg-go)"
fi

ip link show dev wlan0 >/dev/null 2>&1 || die "wlan0 interface not found"
ip link show dev eth0 >/dev/null 2>&1 || die "eth0 interface not found"

if ! ip route show default | grep -q 'dev eth0'; then
    warn "no default route via eth0 right now; clients will not have Internet until eth0 has the default route"
fi

# ---- Backup ------------------------------------------------------------------
log "Backing up existing configuration"
BACKUP_DIR="$BACKUP_ROOT/install-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BACKUP_DIR"

backup_file() {
    local file="$1"
    [ -e "$file" ] || return 0
    local rel="${file#/}"
    mkdir -p "$BACKUP_DIR/$(dirname "$rel")"
    cp -a "$file" "$BACKUP_DIR/$rel"
}

for file in \
    /etc/hostapd/hostapd.conf \
    /etc/systemd/system/hostapd.service.d/override.conf \
    /usr/local/sbin/wlan0-ap-prepare.sh \
    /usr/local/sbin/wlan0-ap-address.sh \
    /usr/local/sbin/ap0-prepare.sh \
    /usr/local/sbin/ap0-teardown.sh \
    /usr/local/sbin/sync-ap-channel.sh \
    /etc/NetworkManager/dispatcher.d/90-ap0-sync \
    /etc/NetworkManager/conf.d/99-ap0-unmanaged.conf \
    /etc/NetworkManager/conf.d/99-wlan0-unmanaged.conf \
    /etc/NetworkManager/conf.d/99-wifi-powersave-off.conf \
    /etc/dnsmasq.conf \
    /etc/systemd/system/pi-dnsmasq.service \
    /etc/nftables.conf \
    /etc/logrotate.d/pi-dnsmasq \
    /etc/sysctl.d/99-pi-router.conf \
    "$AWG_TARGET"; do
    backup_file "$file"
done
echo "Backup directory: $BACKUP_DIR"

# ---- Stop old/stale services and remove old ap0 setup ------------------------
log "Cleaning up old hostapd/ap0 state"
pkill -9 -f '/usr/local/sbin/ap0-prepare.sh' 2>/dev/null || true
pkill -9 -f '/usr/local/sbin/sync-ap-channel.sh' 2>/dev/null || true
sleep 1

timeout 15 systemctl stop hostapd.service 2>/dev/null || true
pkill -9 -x hostapd 2>/dev/null || true
timeout 10 systemctl stop pi-dnsmasq.service 2>/dev/null || true
systemctl reset-failed hostapd.service pi-dnsmasq.service 2>/dev/null || true
systemctl unmask hostapd.service 2>/dev/null || true

/usr/sbin/ip link del ap0 2>/dev/null || true
rm -f /etc/NetworkManager/dispatcher.d/90-ap0-sync \
      /etc/NetworkManager/conf.d/99-ap0-unmanaged.conf \
      /usr/local/sbin/ap0-prepare.sh \
      /usr/local/sbin/ap0-teardown.sh \
      /usr/local/sbin/sync-ap-channel.sh

# ---- AmneziaWG config --------------------------------------------------------
log "Preparing AmneziaWG config"
mkdir -p /etc/amnezia/amneziawg
chmod 700 /etc/amnezia/amneziawg

if [ -n "$AWG_SRC" ]; then
    if [ "$(readlink -f "$AWG_SRC")" != "$(readlink -f "$AWG_TARGET" 2>/dev/null || true)" ]; then
        install -m 600 "$AWG_SRC" "$AWG_TARGET"
    fi
elif [ ! -f "$AWG_TARGET" ]; then
    die "AWG config not found at $AWG_TARGET; pass --awg-conf PATH or place your config there first"
fi

python3 "$SCRIPT_DIR/scripts/patch-awg.py" "$AWG_TARGET"
chmod 600 "$AWG_TARGET"
chown root:root "$AWG_TARGET"

# ---- Install configuration ---------------------------------------------------
log "Installing configuration files"
mkdir -p /etc/hostapd /etc/systemd/system/hostapd.service.d

python3 "$SCRIPT_DIR/scripts/render-template.py" \
    "$SCRIPT_DIR/configs/hostapd.conf.template" /etc/hostapd/hostapd.conf \
    "SSID=$SSID" "PASSPHRASE=$PASSPHRASE" "CHANNEL=$CHANNEL" "COUNTRY=$COUNTRY"
chmod 600 /etc/hostapd/hostapd.conf
chown root:root /etc/hostapd/hostapd.conf

install -m 644 "$SCRIPT_DIR/configs/hostapd-override.conf" /etc/systemd/system/hostapd.service.d/override.conf
install -m 755 "$SCRIPT_DIR/configs/wlan0-ap-prepare.sh" /usr/local/sbin/wlan0-ap-prepare.sh
install -m 755 "$SCRIPT_DIR/configs/wlan0-ap-address.sh" /usr/local/sbin/wlan0-ap-address.sh
install -m 644 "$SCRIPT_DIR/configs/dnsmasq.conf" /etc/dnsmasq.conf
install -m 644 "$SCRIPT_DIR/systemd/pi-dnsmasq.service" /etc/systemd/system/pi-dnsmasq.service
install -m 644 "$SCRIPT_DIR/configs/nftables.conf" /etc/nftables.conf
install -m 644 "$SCRIPT_DIR/configs/99-wlan0-unmanaged.conf" /etc/NetworkManager/conf.d/99-wlan0-unmanaged.conf
install -m 644 "$SCRIPT_DIR/configs/99-wifi-powersave-off.conf" /etc/NetworkManager/conf.d/99-wifi-powersave-off.conf
install -m 644 "$SCRIPT_DIR/configs/99-pi-router.conf" /etc/sysctl.d/99-pi-router.conf
install -m 644 "$SCRIPT_DIR/configs/pi-dnsmasq-logrotate" /etc/logrotate.d/pi-dnsmasq

# ---- NetworkManager and sysctl ----------------------------------------------
log "Applying NetworkManager and sysctl settings"
nmcli device set wlan0 managed no 2>/dev/null || true
/usr/sbin/sysctl --system >/dev/null

# ---- nftables ---------------------------------------------------------------
log "Validating and applying nftables rules"
/usr/sbin/nft -c -f /etc/nftables.conf
systemctl daemon-reload
systemctl enable nftables.service >/dev/null
systemctl restart nftables.service

# ---- hostapd / Wi-Fi AP ------------------------------------------------------
log "Unblocking Wi-Fi and setting regulatory domain"
"$RFKILL_BIN" unblock wifi 2>/dev/null || true
/usr/sbin/iw reg set "$COUNTRY" 2>/dev/null || true

log "Starting Wi-Fi access point"
systemctl enable hostapd.service >/dev/null
systemctl restart hostapd.service

ap_ok=0
for _ in $(seq 1 30); do
    if ! systemctl is-active --quiet hostapd.service; then
        break
    fi
    if /usr/sbin/ip -4 addr show dev wlan0 2>/dev/null | grep -q '192\.168\.100\.1/24'; then
        ap_ok=1
        break
    fi
    sleep 0.5
done
if [ "$ap_ok" -ne 1 ]; then
    "$RFKILL_BIN" list >&2 2>/dev/null || true
    /usr/sbin/iw reg get >&2 2>/dev/null || true
    journalctl -u hostapd.service -b --no-pager -n 30 >&2 || true
    die "hostapd did not bring up wlan0 with 192.168.100.1/24"
fi

# ---- AmneziaWG ---------------------------------------------------------------
log "Starting AmneziaWG tunnel"
systemctl enable awg-quick@awg0.service >/dev/null
systemctl restart awg-quick@awg0.service

# ---- dnsmasq ----------------------------------------------------------------
log "Starting dnsmasq (DHCP + split DNS)"
systemctl enable pi-dnsmasq.service >/dev/null
systemctl restart pi-dnsmasq.service

# ---- Final checks ------------------------------------------------------------
log "Verifying services"
failed=0
for service in hostapd pi-dnsmasq nftables awg-quick@awg0 NetworkManager; do
    active="$(systemctl is-active "$service" 2>/dev/null || true)"
    enabled="$(systemctl is-enabled "$service" 2>/dev/null || true)"
    printf '%-22s active=%-10s enabled=%s\n' "$service" "$active" "$enabled"
    [ "$active" = "active" ] || failed=1
    [ "$enabled" = "enabled" ] || failed=1
done

if [ "$failed" -ne 0 ]; then
    echo "--- hostapd journal ---" >&2
    journalctl -u hostapd.service -b --no-pager -n 20 >&2 || true
    echo "--- pi-dnsmasq journal ---" >&2
    journalctl -u pi-dnsmasq.service -b --no-pager -n 20 >&2 || true
    echo "--- awg-quick@awg0 journal ---" >&2
    journalctl -u awg-quick@awg0.service -b --no-pager -n 20 >&2 || true
    die "one or more services failed verification (see logs above)"
fi

if ! /usr/sbin/iw dev wlan0 info 2>/dev/null | grep -q 'type AP'; then
    die "wlan0 is not in AP mode"
fi

echo
log "Installation complete"

DEFAULT_ETH0_ROUTE="$(/usr/sbin/ip -4 route show default 2>/dev/null | grep -m1 ' dev eth0' || true)"
if [[ "$DEFAULT_ETH0_ROUTE" =~ via[[:space:]]+([^[:space:]]+) ]]; then
    DEFAULT_UPLINK_LINE="eth0 (default via ${BASH_REMATCH[1]})"
elif [ -n "$DEFAULT_ETH0_ROUTE" ]; then
    DEFAULT_UPLINK_LINE="eth0 (default route: $DEFAULT_ETH0_ROUTE)"
else
    DEFAULT_UPLINK_LINE="eth0 (default route not found)"
fi

cat <<EOF
SSID:             $SSID
Password:         $PASSPHRASE
AP interface:     wlan0 (192.168.100.1/24, channel $CHANNEL, country $COUNTRY)
DHCP range:       192.168.100.10 - 192.168.100.200
Default uplink:   $DEFAULT_UPLINK_LINE
AWG interface:    awg0 (policy routing fwmark 0x1 -> table 100)
Backup:           $BACKUP_DIR

Check status:
  ip -br addr show wlan0
  /usr/sbin/iw dev wlan0 info
  sudo awg show awg0
  ip -4 rule show
  ip -4 route show table 100
  sudo /usr/sbin/nft list set inet pi yt4
EOF
