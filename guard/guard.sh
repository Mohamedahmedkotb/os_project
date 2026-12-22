#!/usr/bin/env bash
set -euo pipefail

INTERVAL="${GUARD_INTERVAL:-15}"
CPU_THRESHOLD="${GUARD_CPU_THRESHOLD:-80}"
BASELINE_DIR="${GUARD_BASELINE_DIR:-/baselines}"
SHARED_DIR="${GUARD_SHARED_DIR:-/shared}"
STATE_DIR="${GUARD_STATE_DIR:-/tmp/syspet-guard}"

PORTS_BASELINE="${BASELINE_DIR}/ports.baseline"
HASHES_BASELINE="${BASELINE_DIR}/files.sha256"
ALERTS_LOG="${SHARED_DIR}/guard.log"
BRAIN_ALERTS="${SHARED_DIR}/guard_alerts.log"
GUARD_EVENTS="${SHARED_DIR}/guard_events.csv"

mkdir -p "$SHARED_DIR" "$STATE_DIR"
touch "$ALERTS_LOG" "$BRAIN_ALERTS"
if [[ ! -f "$GUARD_EVENTS" ]]; then
  printf 'timestamp,mood,check,detail\n' > "$GUARD_EVENTS"
fi

emit_event() {
  local check_name="$1" detail="$2" ts clean_detail
  ts="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  clean_detail="$(printf '%s' "$detail" | tr '\n\r,' '   ' | sed 's/  */ /g')"
  printf '%s | GUARD | %s | %s\n' "$ts" "$check_name" "$clean_detail" | tee -a "$ALERTS_LOG"
  printf '%s|%s|%s\n' "$(date +%s)" "$check_name" "$clean_detail" >> "$BRAIN_ALERTS"
  printf '%s,SCARED,%s,%s\n' "$ts" "$check_name" "$clean_detail" >> "$GUARD_EVENTS"
}

# Only alert when the problem is new or has changed (no spam every 15 seconds)
emit_once() {
  local name="$1" detail="$2"
  local f="${STATE_DIR}/last_${name}"
  if [[ "$(cat "$f" 2>/dev/null || true)" != "$detail" ]]; then
    printf '%s' "$detail" > "$f"
    emit_event "$name" "$detail"
  fi
}

clear_state() {
  rm -f "${STATE_DIR}/last_$1"
}

check_ports() {
  [[ -f "$PORTS_BASELINE" ]] || return 0
  ss -tuln 2>/dev/null | awk 'NR>1 {print $5}' \
    | awk -F: '$NF+0 < 32768' | sort -u > "${STATE_DIR}/ports.now" || return 0
  local new_ports
  new_ports="$(comm -13 <(awk -F: '$NF+0 < 32768' "$PORTS_BASELINE" | sort -u) "${STATE_DIR}/ports.now" || true)"
  if [[ -n "$new_ports" ]]; then
    emit_once "NEW_PORT" "$new_ports"
  else
    clear_state "NEW_PORT"
  fi
}

check_files() {
  [[ -s "$HASHES_BASELINE" ]] || return 0
  if sha256sum -c --quiet "$HASHES_BASELINE" > "${STATE_DIR}/hash.err" 2>&1; then
    clear_state "FILE_CHANGED"
  else
    emit_once "FILE_CHANGED" "$(cat "${STATE_DIR}/hash.err")"
  fi
}

check_high_cpu() {
  local hits
  hits="$(ps -eo pcpu=,comm= --sort=-pcpu 2>/dev/null | awk -v t="$CPU_THRESHOLD" '
    $2 !~ /^(guard\.sh|ps|awk|sort|head)$/ && ($1 + 0) >= t {
      printf "%s(%.1f%%) ", $2, $1
    }
  ' || true)"
  if [[ -n "$hits" ]]; then
    emit_once "HIGH_CPU_PROC" "$hits"
  else
    clear_state "HIGH_CPU_PROC"
  fi
}

trap 'exit 0' TERM INT

while true; do
  check_ports
  check_files
  check_high_cpu
  sleep "$INTERVAL" &
  wait $!
done
