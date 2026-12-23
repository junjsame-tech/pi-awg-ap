#!/usr/bin/env bash
#
# Install prebuilt AmneziaWG tools from this directory:
#   wg                 -> /usr/local/bin/wg (symlink to awg)
#   awg                -> /usr/bin/awg
#   awg-quick          -> /usr/bin/awg-quick
#   amneziawg-go-arm64 -> /usr/local/bin/amneziawg-go
# plus the awg-quick systemd units from ../systemd/.
#
# Usage:
#   sudo bash awg/install.sh
#   sudo bash awg/install.sh --prefix /usr/local/bin --awg-prefix /usr/bin
#   sudo bash awg/install.sh --ignore-arch
#
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
BIN_PREFIX="/usr/local/bin"
AWG_BIN_PREFIX="/usr/bin"
SYSTEMD_DIR="/etc/systemd/system"
BACKUP_ROOT="/root/pi-setup-backup"
IGNORE_ARCH=0

AWG_SRC="$SCRIPT_DIR/awg"
AWGGO_SRC="$SCRIPT_DIR/amneziawg-go-arm64"
AWG_QUICK_SRC="$SCRIPT_DIR/awg-quick"
AWG_QUICK_SERVICE_SRC="$SCRIPT_DIR/../systemd/awg-quick@.service"
AWG_QUICK_TARGET_SRC="$SCRIPT_DIR/../systemd/awg-quick.target"

WG_DST=""
AWG_DST=""
AWG_QUICK_DST=""
AWGGO_DST=""
AWG_QUICK_SERVICE_DST=""
AWG_QUICK_TARGET_DST=""

usage() {
    cat <<'EOF'
Usage: sudo bash awg/install.sh [options]

Installs AmneziaWG tools from this directory:
  wg                 -> /usr/local/bin/wg (symlink to awg)
  amneziawg-go-arm64 -> /usr/local/bin/amneziawg-go
  awg                -> /usr/bin/awg
  awg-quick          -> /usr/bin/awg-quick
  systemd units      -> /etc/systemd/system/awg-quick{@.service,.target}

Options:
  --prefix DIR       Install amneziawg-go and wg symlink into DIR instead of /usr/local/bin
  --awg-prefix DIR   Install awg and awg-quick into DIR instead of /usr/bin
  --systemd-dir DIR  Install systemd units into DIR instead of /etc/systemd/system
  --ignore-arch      Skip the arm64/aarch64 host check
  -h, --help         Show this help
EOF
}

log()  { printf '\n\033[1;32m==> %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33mWARNING: %s\033[0m\n' "$*" >&2; }
die()  { printf '\033[1;31mERROR: %s\033[0m\n' "$*" >&2; exit 1; }

trap 'rc=$?; if [ "$rc" -ne 0 ]; then echo "ERROR: install failed at line $LINENO: $BASH_COMMAND (rc=$rc)" >&2; fi' ERR

while [ "$#" -gt 0 ]; do
    case "$1" in
        --prefix)
            [ "$#" -ge 2 ] || die "--prefix requires a value"
            BIN_PREFIX="$2"; shift 2 ;;
        --awg-prefix)
            [ "$#" -ge 2 ] || die "--awg-prefix requires a value"
            AWG_BIN_PREFIX="$2"; shift 2 ;;
        --systemd-dir)
            [ "$#" -ge 2 ] || die "--systemd-dir requires a value"
            SYSTEMD_DIR="$2"; shift 2 ;;
        --ignore-arch)
            IGNORE_ARCH=1; shift ;;
        -h|--help)
            usage; exit 0 ;;
        *)
            echo "Unknown option: $1" >&2
            usage >&2
            exit 2 ;;
    esac
done

[ "$EUID" -eq 0 ] || die "run this script as root (sudo bash awg/install.sh)"

# ---- Validate sources and host ----------------------------------------------
for src in "$AWGGO_SRC" "$AWG_SRC" "$AWG_QUICK_SRC" \
    "$AWG_QUICK_SERVICE_SRC" "$AWG_QUICK_TARGET_SRC"; do
    [ -f "$src" ] || die "file not found: $src"
    [ -s "$src" ] || die "file is empty: $src"
done

if [ "$IGNORE_ARCH" -eq 0 ]; then
    case "$(uname -m)" in
        aarch64|arm64) ;;
        *) die "these binaries are built for arm64 (aarch64), this host is $(uname -m); run this script on the Pi or pass --ignore-arch" ;;
    esac
fi

command -v install >/dev/null 2>&1 || die "install (coreutils) not found"
command -v bash >/dev/null 2>&1 || die "bash not found"

WG_DST="$BIN_PREFIX/wg"
AWGGO_DST="$BIN_PREFIX/amneziawg-go"
AWG_DST="$AWG_BIN_PREFIX/awg"
AWG_QUICK_DST="$AWG_BIN_PREFIX/awg-quick"
AWG_QUICK_SERVICE_DST="$SYSTEMD_DIR/awg-quick@.service"
AWG_QUICK_TARGET_DST="$SYSTEMD_DIR/awg-quick.target"

# ---- Backup existing files ----------------------------------------------------
backed_up=0
for dst in "$WG_DST" "$AWGGO_DST" "$AWG_DST" "$AWG_QUICK_DST" \
    "$AWG_QUICK_SERVICE_DST" "$AWG_QUICK_TARGET_DST"; do
    [ -e "$dst" ] || continue
    if [ "$backed_up" -eq 0 ]; then
        BACKUP_DIR="$BACKUP_ROOT/binaries-$(date +%Y%m%d-%H%M%S)"
        log "Backing up existing files to $BACKUP_DIR"
        mkdir -p "$BACKUP_DIR"
        backed_up=1
    fi
    cp -a "$dst" "$BACKUP_DIR/$(basename "$dst")"
done

# ---- Install ------------------------------------------------------------------
log "Installing tools"
mkdir -p "$BIN_PREFIX" "$AWG_BIN_PREFIX" "$SYSTEMD_DIR"
install -m 755 "$AWGGO_SRC" "$AWGGO_DST"
install -m 755 "$AWG_SRC" "$AWG_DST"
ln -sfn "$AWG_DST" "$WG_DST"
install -m 755 "$AWG_QUICK_SRC" "$AWG_QUICK_DST"
sed -e "s|/usr/bin/awg-quick|$AWG_QUICK_DST|g" \
    -e "s|/usr/bin/awg |$AWG_DST |g" \
    "$AWG_QUICK_SERVICE_SRC" > "$AWG_QUICK_SERVICE_DST"
chmod 644 "$AWG_QUICK_SERVICE_DST"
install -m 644 "$AWG_QUICK_TARGET_SRC" "$AWG_QUICK_TARGET_DST"
if command -v systemctl >/dev/null 2>&1; then
    systemctl daemon-reload || warn "systemctl daemon-reload failed"
fi

# ---- Verify -------------------------------------------------------------------
log "Verifying installed tools"
"$WG_DST" --version
"$AWG_DST" --version
[ "$(readlink -f "$WG_DST")" = "$(readlink -f "$AWG_DST")" ] \
    || die "$WG_DST is not a symlink to $AWG_DST"
if ! "$AWGGO_DST" --version; then
    warn "$AWGGO_DST --version failed; check the binary manually"
fi
bash -n "$AWG_QUICK_DST"
if ! "$AWG_QUICK_DST" --help >/dev/null 2>&1; then
    warn "$AWG_QUICK_DST --help failed; check the script manually"
fi
grep -q "^ExecStart=$AWG_QUICK_DST up %i$" "$AWG_QUICK_SERVICE_DST" \
    || die "unexpected ExecStart in $AWG_QUICK_SERVICE_DST"

if [ "$BIN_PREFIX" = "/usr/local/bin" ] && [ -x /usr/bin/wg ]; then
    warn "Debian wireguard-tools also provides /usr/bin/wg; /usr/local/bin/wg takes precedence in PATH"
fi

log "Installation complete"
printf 'wg:           %s\n' "$WG_DST"
printf 'amneziawg-go: %s\n' "$AWGGO_DST"
printf 'awg:          %s\n' "$AWG_DST"
printf 'awg-quick:    %s\n' "$AWG_QUICK_DST"
printf 'unit:         %s\n' "$AWG_QUICK_SERVICE_DST"
if [ "$backed_up" -eq 1 ]; then
    printf 'backup:       %s\n' "$BACKUP_DIR"
fi

cat <<'EOF'

Check:
  command -v wg awg awg-quick amneziawg-go
  wg --version
  awg --version
  awg-quick --help
  amneziawg-go --version
  systemctl cat awg-quick@awg0.service
EOF
