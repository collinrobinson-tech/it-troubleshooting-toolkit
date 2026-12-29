#!/usr/bin/env bash
# IT Troubleshooting Toolkit - Linux system health check
# Read-only: does not stop services, clear logs, or change configuration.
# Personal portfolio project. Not an official employer tool.

set -euo pipefail

DISK_WARN_PERCENT="90"
OUTPUT_DIR="./Reports"
EVENT_LINES="25"

usage() {
  cat <<'EOF'
Usage: health-check.sh [options]

Collects a read-only Linux health snapshot: CPU, memory, disk, uptime,
pending reboot indicators, failed systemd services, and recent critical logs.

Options:
  -w, --disk-warn N     Flag filesystems at or above this used percent
                        (default: 90, range: 50-99)
  -n, --event-lines N   Number of recent critical/error journal lines
                        (default: 25, range: 1-200)
  -o, --output-dir DIR  Report folder (default: ./Reports)
  -h, --help            Show this help and exit

Examples:
  ./health-check.sh
  ./health-check.sh --disk-warn 85 --event-lines 40
  ./health-check.sh --help

This script does not change system configuration.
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

append_report() {
  printf '%s\n' "$*" | tee -a "$REPORT_PATH"
}

section() {
  append_report ""
  append_report "========================================================================"
  append_report "$1"
  append_report "========================================================================"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help)
      usage
      exit 0
      ;;
    -w|--disk-warn)
      [[ $# -ge 2 ]] || die "Missing value for $1"
      DISK_WARN_PERCENT="$2"
      shift 2
      ;;
    -n|--event-lines)
      [[ $# -ge 2 ]] || die "Missing value for $1"
      EVENT_LINES="$2"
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

is_integer "$DISK_WARN_PERCENT" || die "Disk warn percent must be an integer"
(( DISK_WARN_PERCENT >= 50 && DISK_WARN_PERCENT <= 99 )) || die "Disk warn percent must be between 50 and 99"
is_integer "$EVENT_LINES" || die "Event lines must be an integer"
(( EVENT_LINES >= 1 && EVENT_LINES <= 200 )) || die "Event lines must be between 1 and 200"
[[ -n "$OUTPUT_DIR" ]] || die "Output directory cannot be empty"

mkdir -p "$OUTPUT_DIR" || die "Unable to create output directory: $OUTPUT_DIR"

HOSTNAME_VALUE="$(hostname 2>/dev/null || echo unknown)"
TIMESTAMP="$(date +%Y%m%d-%H%M%S)"
REPORT_PATH="${OUTPUT_DIR%/}/SystemHealth-${HOSTNAME_VALUE}-${TIMESTAMP}.txt"
: >"$REPORT_PATH" || die "Unable to write report: $REPORT_PATH"

append_report "IT Troubleshooting Toolkit - System Health Check"
append_report "Host         : $HOSTNAME_VALUE"
append_report "User         : ${USER:-unknown}"
append_report "Started      : $(date '+%Y-%m-%d %H:%M:%S %z')"
append_report "Mode         : read-only"

section "Operating system and uptime"
if [[ -r /etc/os-release ]]; then
  # shellcheck disable=SC1091
  . /etc/os-release
  append_report "OS           : ${PRETTY_NAME:-unknown}"
fi
append_report "Kernel       : $(uname -srmo 2>/dev/null || uname -a)"
if have_cmd uptime; then
  append_report "Uptime       : $(uptime)"
fi
if [[ -r /proc/uptime ]]; then
  append_report "Uptime secs  : $(awk '{print $1}' /proc/uptime)"
fi

section "CPU"
if have_cmd lscpu; then
  lscpu | awk -F: '/Model name|CPU\(s\)|Thread|Core|Architecture/ {gsub(/^ +/, "", $2); printf "%-12s : %s\n", $1, $2}' | tee -a "$REPORT_PATH"
fi
if [[ -r /proc/loadavg ]]; then
  append_report "Load average : $(cut -d ' ' -f 1-3 /proc/loadavg)"
fi
if have_cmd nproc; then
  append_report "nproc        : $(nproc)"
fi

section "Memory"
if have_cmd free; then
  free -h | tee -a "$REPORT_PATH"
  MEM_USED_PCT="$(free | awk '/^Mem:/ {if ($2 > 0) printf "%.1f", ($3 / $2) * 100; else print "0"}')"
  append_report "Used memory  : ${MEM_USED_PCT}%"
  if awk -v pct="$MEM_USED_PCT" 'BEGIN { exit !(pct + 0 >= 90) }'; then
    append_report "WARNING      : Memory usage is at or above 90%."
  fi
else
  append_report "free is not installed."
fi

section "Disk"
if have_cmd df; then
  df -hT -x tmpfs -x devtmpfs -x squashfs | tee -a "$REPORT_PATH"
  append_report ""
  while IFS= read -r line; do
    append_report "$line"
  done < <(df -P -x tmpfs -x devtmpfs -x squashfs | awk -v warn="$DISK_WARN_PERCENT" 'NR > 1 {
    used = $5
    gsub("%", "", used)
    if (used + 0 >= warn) {
      printf "WARNING: %s is %s%% used (threshold %s%%)\n", $6, used, warn
    }
  }')
else
  append_report "df is not installed."
fi

section "Pending reboot"
REBOOT_FOUND=0
if [[ -f /var/run/reboot-required ]]; then
  append_report "Found /var/run/reboot-required"
  REBOOT_FOUND=1
  if [[ -r /var/run/reboot-required.pkgs ]]; then
    append_report "Packages:"
    while IFS= read -r pkg; do
      append_report " - $pkg"
    done < /var/run/reboot-required.pkgs
  fi
fi
if have_cmd needs-restarting; then
  if needs-restarting -r >/dev/null 2>&1; then
    append_report "needs-restarting reports that a reboot is not required."
  else
    append_report "needs-restarting reports that a reboot is required."
    REBOOT_FOUND=1
  fi
fi
if [[ "$REBOOT_FOUND" -eq 0 ]]; then
  append_report "No common pending-reboot indicators were found."
fi

section "Failed services"
if have_cmd systemctl; then
  SYSTEMCTL_ERR="$(mktemp)"
  if systemctl --failed --no-legend --no-pager >"$SYSTEMCTL_ERR.out" 2>"$SYSTEMCTL_ERR"; then
    FAILED_COUNT="$(awk 'NF {count++} END {print count+0}' "$SYSTEMCTL_ERR.out")"
    if [[ "$FAILED_COUNT" -eq 0 ]]; then
      append_report "No failed systemd units."
    else
      while IFS= read -r unit_line; do
        append_report "$unit_line"
      done < "$SYSTEMCTL_ERR.out"
      append_report "Failed units: $FAILED_COUNT"
    fi
  else
    append_report "Unable to query systemd failed units."
    if [[ -s "$SYSTEMCTL_ERR" ]]; then
      append_report "$(cat "$SYSTEMCTL_ERR")"
    fi
  fi
  rm -f "$SYSTEMCTL_ERR" "$SYSTEMCTL_ERR.out"
else
  append_report "systemctl is not available on this host."
fi

section "Recent critical / error journal lines"
if have_cmd journalctl; then
  JOURNAL_ERR="$(mktemp)"
  if journalctl -p err -n "$EVENT_LINES" --no-pager >"$JOURNAL_ERR.out" 2>"$JOURNAL_ERR"; then
    if [[ -s "$JOURNAL_ERR.out" ]] && ! grep -qx -- '-- No entries --' "$JOURNAL_ERR.out"; then
      while IFS= read -r journal_line; do
        append_report "$journal_line"
      done < "$JOURNAL_ERR.out"
    else
      append_report "No journal lines at priority err or higher."
    fi
  else
    append_report "Unable to read the journal. A privileged session may be required."
    if [[ -s "$JOURNAL_ERR" ]]; then
      append_report "$(cat "$JOURNAL_ERR")"
    fi
  fi
  rm -f "$JOURNAL_ERR" "$JOURNAL_ERR.out"
elif have_cmd dmesg; then
  dmesg --level=err,crit,alert,emerg 2>/dev/null | tail -n "$EVENT_LINES" | tee -a "$REPORT_PATH" || append_report "dmesg could not be read."
else
  append_report "Neither journalctl nor dmesg is available."
fi

section "Summary"
append_report "Finished     : $(date '+%Y-%m-%d %H:%M:%S %z')"
append_report "Report       : $REPORT_PATH"
append_report "This script did not change system configuration."

echo
echo "Wrote report: $REPORT_PATH"
exit 0
