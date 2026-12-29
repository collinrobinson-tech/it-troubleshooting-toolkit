#!/usr/bin/env bash
# IT Troubleshooting Toolkit - Linux log collection bundle
# Read-only collection: does not clear logs or change configuration.
# Personal portfolio project. Not an official employer tool.

set -euo pipefail

EVENT_HOURS="48"
OUTPUT_DIR="./Reports"

usage() {
  cat <<'EOF'
Usage: collect-logs.sh [options]

Collects journal excerpts, system information, installed packages, and
network configuration into a timestamped folder, then zips it for a ticket.

Options:
  -H, --hours N         How far back to collect journal lines (default: 48,
                        range: 1-168)
  -o, --output-dir DIR  Output folder (default: ./Reports)
  -h, --help            Show this help and exit

Examples:
  ./collect-logs.sh
  ./collect-logs.sh --hours 72 --output-dir /tmp/ticket-logs
  ./collect-logs.sh --help

Review the zip before attaching it to a ticket. It can contain host names,
user names, package inventory, and log messages.
EOF
}

die() {
  echo "ERROR: $*" >&2
  exit 1
}

is_integer() {
  [[ "$1" =~ ^[0-9]+$ ]]
}

have_cmd() {
  command -v "$1" >/dev/null 2>&1
}

write_cmd() {
  local outfile="$1"
  shift
  if "$@" >"$outfile" 2>&1; then
    return 0
  fi
  printf '\n(command exited with status %s)\n' "$?" >>"$outfile"
  return 0
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help)
      usage
      exit 0
      ;;
    -H|--hours)
      [[ $# -ge 2 ]] || die "Missing value for $1"
      EVENT_HOURS="$2"
      shift 2
      ;;
    -o|--output-dir)
      [[ $# -ge 2 ]] || die "Missing value for $1"
      OUTPUT_DIR="$2"
      shift 2
      ;;
    --)
      shift
      break
      ;;
    -*)
      die "Unknown option: $1 (use --help)"
      ;;
    *)
      die "Unexpected argument: $1 (use --help)"
      ;;
  esac
done

is_integer "$EVENT_HOURS" || die "Hours must be an integer"
(( EVENT_HOURS >= 1 && EVENT_HOURS <= 168 )) || die "Hours must be between 1 and 168"
[[ -n "$OUTPUT_DIR" ]] || die "Output directory cannot be empty"

mkdir -p "$OUTPUT_DIR" || die "Unable to create output directory: $OUTPUT_DIR"

HOSTNAME_VALUE="$(hostname 2>/dev/null || echo unknown)"
TIMESTAMP="$(date +%Y%m%d-%H%M%S)"
BUNDLE_NAME="LogBundle-${HOSTNAME_VALUE}-${TIMESTAMP}"
BUNDLE_PATH="${OUTPUT_DIR%/}/${BUNDLE_NAME}"
ZIP_PATH="${BUNDLE_PATH}.zip"

mkdir -p "$BUNDLE_PATH" || die "Unable to create bundle folder: $BUNDLE_PATH"

echo "Collecting read-only logs into $BUNDLE_PATH"

{
  echo "IT Troubleshooting Toolkit - Log Collection"
  echo "Host         : $HOSTNAME_VALUE"
  echo "User         : ${USER:-unknown}"
  echo "Started      : $(date '+%Y-%m-%d %H:%M:%S %z')"
  echo "Event window : last ${EVENT_HOURS} hour(s)"
  echo "Mode         : read-only"
} >"${BUNDLE_PATH}/MANIFEST.txt"

echo "Collecting uname and os-release..."
{
  uname -a || true
  echo
  if [[ -r /etc/os-release ]]; then
    cat /etc/os-release
  fi
} >"${BUNDLE_PATH}/systeminfo.txt"

echo "Collecting uptime and memory..."
{
  uptime || true
  echo
  if have_cmd free; then
    free -h
  fi
  echo
  if have_cmd df; then
    df -hT
  fi
} >"${BUNDLE_PATH}/health-snapshot.txt"

echo "Collecting network configuration..."
{
  if have_cmd ip; then
    echo "## ip -brief address"
    ip -brief address || true
    echo
    echo "## ip route"
    ip route || true
    echo
    echo "## resolv.conf"
    if [[ -r /etc/resolv.conf ]]; then
      cat /etc/resolv.conf
    fi
  elif have_cmd ifconfig; then
    ifconfig -a || true
  else
    echo "No ip/ifconfig tool available."
  fi
} >"${BUNDLE_PATH}/network.txt"

echo "Collecting installed packages..."
if have_cmd dpkg-query; then
  # dpkg-query format fields must stay unexpanded by the shell.
  # shellcheck disable=SC2016
  write_cmd "${BUNDLE_PATH}/installed-software.txt" dpkg-query -W -f='${Package}\t${Version}\t${Status}\n'
elif have_cmd rpm; then
  write_cmd "${BUNDLE_PATH}/installed-software.txt" rpm -qa
elif have_cmd pacman; then
  write_cmd "${BUNDLE_PATH}/installed-software.txt" pacman -Q
else
  echo "No supported package manager found (dpkg-query, rpm, or pacman)." >"${BUNDLE_PATH}/installed-software.txt"
fi

echo "Collecting journal / syslog excerpts..."
SINCE="$(date -d "${EVENT_HOURS} hours ago" '+%Y-%m-%d %H:%M:%S' 2>/dev/null || true)"
if have_cmd journalctl; then
  if [[ -n "$SINCE" ]]; then
    write_cmd "${BUNDLE_PATH}/journal-system.txt" journalctl --since "$SINCE" --no-pager
    write_cmd "${BUNDLE_PATH}/journal-errors.txt" journalctl -p err --since "$SINCE" --no-pager
  else
    write_cmd "${BUNDLE_PATH}/journal-system.txt" journalctl -n 2000 --no-pager
    write_cmd "${BUNDLE_PATH}/journal-errors.txt" journalctl -p err -n 500 --no-pager
  fi
else
  echo "journalctl is not available." >"${BUNDLE_PATH}/journal-system.txt"
  if [[ -r /var/log/syslog ]]; then
    write_cmd "${BUNDLE_PATH}/syslog-tail.txt" tail -n 2000 /var/log/syslog
  elif [[ -r /var/log/messages ]]; then
    write_cmd "${BUNDLE_PATH}/messages-tail.txt" tail -n 2000 /var/log/messages
  else
    echo "No readable syslog or messages file." >"${BUNDLE_PATH}/journal-errors.txt"
  fi
fi

if have_cmd systemctl; then
  echo "Collecting failed systemd units..."
  write_cmd "${BUNDLE_PATH}/failed-services.txt" systemctl --failed --no-pager
fi

{
  echo
  echo "Review this bundle before attaching it to a ticket."
  echo "It can contain host names, user names, package inventory, and log messages."
} >>"${BUNDLE_PATH}/MANIFEST.txt"

echo "Compressing bundle..."
if have_cmd zip; then
  (
    cd "$OUTPUT_DIR"
    rm -f "${BUNDLE_NAME}.zip"
    zip -qr "${BUNDLE_NAME}.zip" "$BUNDLE_NAME"
  ) || die "Failed to create zip: $ZIP_PATH"
elif have_cmd tar; then
  ZIP_PATH="${BUNDLE_PATH}.tar.gz"
  tar -C "$OUTPUT_DIR" -czf "$ZIP_PATH" "$BUNDLE_NAME" || die "Failed to create archive: $ZIP_PATH"
else
  die "Neither zip nor tar is available to compress the bundle."
fi

echo
echo "Bundle folder : $BUNDLE_PATH"
echo "Archive       : $ZIP_PATH"
echo "This script did not clear logs or change system configuration."
exit 0
