#!/usr/bin/env bash
# IT Troubleshooting Toolkit - Linux network diagnostics
# Read-only: does not change interfaces, routes, DNS, or firewall rules.
# Personal portfolio project. Not an official employer tool.

set -euo pipefail

TARGET_HOST="1.1.1.1"
DNS_NAME=""
PORT="443"
PING_COUNT="4"
TRACE_HOPS="15"
OUTPUT_DIR="./Reports"
SKIP_TRACE=0

usage() {
  cat <<'EOF'
Usage: network-diagnostics.sh [options]

Collects read-only network diagnostics and writes a timestamped report.

Options:
  -t, --target HOST        Host or IP for ping, traceroute, and port test
                           (default: 1.1.1.1)
  -d, --dns-name NAME      Name to resolve (default: target if it is a name,
                           otherwise microsoft.com)
  -p, --port PORT          TCP port to test, or 0 to skip (default: 443)
  -c, --ping-count N       Ping echo requests, 1-10 (default: 4)
  -m, --max-hops N         Traceroute hop limit, 1-30 (default: 15)
  -o, --output-dir DIR     Report folder (default: ./Reports)
      --skip-traceroute    Skip traceroute
  -h, --help               Show this help and exit

Examples:
  ./network-diagnostics.sh
  ./network-diagnostics.sh --target outlook.office365.com --port 443
  ./network-diagnostics.sh --help

This script does not change network configuration.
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

is_ip_address() {
  local value="$1"
  if [[ "$value" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    return 0
  fi
  if [[ "$value" == *:* ]]; then
    return 0
  fi
  return 1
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

run_and_capture() {
  local description="$1"
  shift
  append_report "$description"
  if "$@" 2>&1 | tee -a "$REPORT_PATH"; then
    return 0
  fi
  append_report "(command exited with status ${PIPESTATUS[0]})"
  return 0
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help)
      usage
      exit 0
      ;;
    -t|--target)
      [[ $# -ge 2 ]] || die "Missing value for $1"
      TARGET_HOST="$2"
      shift 2
      ;;
    -d|--dns-name)
      [[ $# -ge 2 ]] || die "Missing value for $1"
      DNS_NAME="$2"
      shift 2
      ;;
    -p|--port)
      [[ $# -ge 2 ]] || die "Missing value for $1"
      PORT="$2"
      shift 2
      ;;
    -c|--ping-count)
      [[ $# -ge 2 ]] || die "Missing value for $1"
      PING_COUNT="$2"
      shift 2
      ;;
    -m|--max-hops)
      [[ $# -ge 2 ]] || die "Missing value for $1"
      TRACE_HOPS="$2"
      shift 2
      ;;
    -o|--output-dir)
      [[ $# -ge 2 ]] || die "Missing value for $1"
      OUTPUT_DIR="$2"
      shift 2
      ;;
    --skip-traceroute)
      SKIP_TRACE=1
      shift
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

[[ -n "$TARGET_HOST" ]] || die "Target host cannot be empty"
[[ ${#TARGET_HOST} -le 253 ]] || die "Target host is too long"
[[ "$TARGET_HOST" =~ ^[A-Za-z0-9._:-]+$ ]] || die "Target host contains invalid characters"
[[ "$DNS_NAME" =~ ^[A-Za-z0-9._:-]*$ ]] || die "DNS name contains invalid characters"
is_integer "$PORT" || die "Port must be an integer"
(( PORT >= 0 && PORT <= 65535 )) || die "Port must be between 0 and 65535"
is_integer "$PING_COUNT" || die "Ping count must be an integer"
(( PING_COUNT >= 1 && PING_COUNT <= 10 )) || die "Ping count must be between 1 and 10"
is_integer "$TRACE_HOPS" || die "Max hops must be an integer"
(( TRACE_HOPS >= 1 && TRACE_HOPS <= 30 )) || die "Max hops must be between 1 and 30"
[[ -n "$OUTPUT_DIR" ]] || die "Output directory cannot be empty"

if [[ -z "$DNS_NAME" ]]; then
  if is_ip_address "$TARGET_HOST"; then
    DNS_NAME="microsoft.com"
  else
    DNS_NAME="$TARGET_HOST"
  fi
fi
[[ "$DNS_NAME" =~ ^[A-Za-z0-9._:-]+$ ]] || die "DNS name contains invalid characters"

mkdir -p "$OUTPUT_DIR" || die "Unable to create output directory: $OUTPUT_DIR"

HOSTNAME_VALUE="$(hostname 2>/dev/null || echo unknown)"
TIMESTAMP="$(date +%Y%m%d-%H%M%S)"
REPORT_PATH="${OUTPUT_DIR%/}/NetworkDiagnostics-${HOSTNAME_VALUE}-${TIMESTAMP}.txt"
: >"$REPORT_PATH" || die "Unable to write report: $REPORT_PATH"

append_report "IT Troubleshooting Toolkit - Network Diagnostics"
append_report "Host         : $HOSTNAME_VALUE"
append_report "User         : ${USER:-unknown}"
append_report "Started      : $(date '+%Y-%m-%d %H:%M:%S %z')"
append_report "Target host  : $TARGET_HOST"
append_report "DNS name     : $DNS_NAME"
if [[ "$PORT" == "0" ]]; then
  append_report "TCP port     : skipped"
else
  append_report "TCP port     : $PORT"
fi
append_report "Mode         : read-only"

section "IP configuration"
if have_cmd ip; then
  run_and_capture "ip -brief address" ip -brief address
  append_report ""
  run_and_capture "ip route" ip route
elif have_cmd ifconfig; then
  run_and_capture "ifconfig -a" ifconfig -a
else
  append_report "Neither ip nor ifconfig is available."
fi

section "Default gateway reachability"
GATEWAY=""
if have_cmd ip; then
  GATEWAY="$(ip route 2>/dev/null | awk '/^default/ {print $3; exit}')"
fi
if [[ -z "$GATEWAY" ]]; then
  append_report "No IPv4 default gateway was found."
else
  append_report "Pinging gateway $GATEWAY ..."
  if have_cmd ping; then
    if ping -c 2 -W 2 "$GATEWAY" 2>&1 | tee -a "$REPORT_PATH"; then
      :
    else
      append_report "Gateway ping failed. ICMP may be filtered."
    fi
  else
    append_report "ping is not installed."
  fi
fi

section "DNS resolution for $DNS_NAME"
if have_cmd dig; then
  run_and_capture "dig +short $DNS_NAME" dig +short "$DNS_NAME"
  append_report ""
  run_and_capture "dig $DNS_NAME" dig "$DNS_NAME"
elif have_cmd nslookup; then
  run_and_capture "nslookup $DNS_NAME" nslookup "$DNS_NAME"
elif have_cmd getent; then
  run_and_capture "getent hosts $DNS_NAME" getent hosts "$DNS_NAME"
else
  append_report "No DNS lookup tool found (dig, nslookup, or getent)."
fi

section "Ping $TARGET_HOST"
if have_cmd ping; then
  if ping -c "$PING_COUNT" -W 2 "$TARGET_HOST" 2>&1 | tee -a "$REPORT_PATH"; then
    :
  else
    append_report "Ping did not succeed. ICMP may be blocked even when TCP works."
  fi
else
  append_report "ping is not installed."
fi

section "Traceroute to $TARGET_HOST"
if [[ "$SKIP_TRACE" -eq 1 ]]; then
  append_report "Skipped by --skip-traceroute."
elif have_cmd traceroute; then
  if traceroute -n -m "$TRACE_HOPS" -w 2 "$TARGET_HOST" 2>&1 | tee -a "$REPORT_PATH"; then
    :
  else
    append_report "Traceroute finished with a non-zero status."
  fi
elif have_cmd tracepath; then
  if tracepath -n "$TARGET_HOST" 2>&1 | tee -a "$REPORT_PATH"; then
    :
  else
    append_report "tracepath finished with a non-zero status."
  fi
else
  append_report "Neither traceroute nor tracepath is installed."
fi

section "TCP port test"
if [[ "$PORT" == "0" ]]; then
  append_report "Skipped because --port is 0."
elif have_cmd timeout && have_cmd bash; then
  if timeout 3 bash -c "echo >/dev/tcp/${TARGET_HOST}/${PORT}" >/dev/null 2>&1; then
    append_report "TCP ${TARGET_HOST}:${PORT} succeeded."
  else
    append_report "TCP ${TARGET_HOST}:${PORT} failed or timed out."
  fi
elif have_cmd nc; then
  if nc -z -w 3 "$TARGET_HOST" "$PORT" >/dev/null 2>&1; then
    append_report "TCP ${TARGET_HOST}:${PORT} succeeded."
  else
    append_report "TCP ${TARGET_HOST}:${PORT} failed or timed out."
  fi
else
  append_report "No TCP test tool available (bash /dev/tcp or nc)."
fi

section "Summary"
append_report "Finished     : $(date '+%Y-%m-%d %H:%M:%S %z')"
append_report "Report       : $REPORT_PATH"
append_report "This script did not change network configuration."

echo
echo "Wrote report: $REPORT_PATH"
exit 0
