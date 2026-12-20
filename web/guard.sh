#!/usr/bin/env bash
set -euo pipefail

INTERVAL="${GUARD_INTERVAL:-15}"
CPU_THRESHOLD="${GUARD_CPU_THRESHOLD:-80}"
BASELINE_DIR="${GUARD_BASELINE_DIR:-/baselines}"
SHARED_DIR="${GUARD_SHARED_DIR:-/shared}"
STATE_DIR="${GUARD_STATE_DIR:-/tmp/syspet-guard}"

PORTS_BASELINE="${BASELINE_DIR}/ports.baseline"
HASHES_BASELINE="${BASELINE_DIR}/files.sha256"
ALERTS_LOG="${SHARED_DIR}/alerts.log"
GUARD_EVENTS="${SHARED_DIR}/guard_events.csv"
KNOWN_PROCS="${BASELINE_DIR}/known_procs.txt"

mkdir -p "$SHARED_DIR" "$STATE_DIR"
touch "$ALERTS_LOG"
if [[ ! -f "$GUARD_EVENTS" ]]; then
  printf 'timestamp,mood,check,detail\n' > "$GUARD_EVENTS"
fi

emit_event() {
  local check_name="$1"
  local detail="$2"
  local ts
  ts="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  local clean_detail
  clean_detail="$(printf '%s' "$detail" | tr '\n\r,' '   ' | sed 's/  */ /g')"

  printf '%s | GUARD | %s | %s\n' "$ts" "$check_name" "$clean_detail" | tee -a "$ALERTS_LOG"
  printf '%s,SCARED,%s,%s\n' "$ts" "$check_name" "$clean_detail" >> "$GUARD_EVENTS"
}

check_ports() {
  [[ -f "$PORTS_BASELINE" ]] || return 0
  ss -tuln 2>/dev/null | awk 'NR>1 {print $5}' | sort -u > "${STATE_DIR}/ports.now" || return 0
  local new_ports
  new_ports="$(comm -13 <(sort -u "$PORTS_BASELINE") "${STATE_DIR}/ports.now" || true)"
  if [[ -n "$new_ports" ]]; then
    emit_event "NEW_PORT" "$new_ports"
  fi
}

check_files() {
  [[ -s "$HASHES_BASELINE" ]] || return 0
  if ! sha256sum -c --quiet "$HASHES_BASELINE" > "${STATE_DIR}/hash.err" 2>&1; then
    emit_event "FILE_CHANGED" "$(cat "${STATE_DIR}/hash.err")"
  fi
}

check_high_cpu() {
  local hits
  hits="$(ps -eo comm=,%cpu= --sort=-%cpu 2>/dev/null | awk -v t="$CPU_THRESHOLD" '
    $1 !~ /^(guard\.sh|ps|awk|sort|head)$/ && ($2 + 0) >= t {
      printf "%s(%.1f%%) ", $1, $2
    }
  ' || true)"
  if [[ -n "$hits" ]]; then
    emit_event "HIGH_CPU_PROC" "$hits"
  fi
}

check_failed_logins() {
  local auth_file=""
  for candidate in /var/log/auth.log /host_auth.log; do
    if [[ -r "$candidate" ]]; then
      auth_file="$candidate"
      break
    fi
  done
  [[ -n "$auth_file" ]] || return 0

  local last_line_file="${STATE_DIR}/auth.offset"
  local total_lines
  total_lines="$(wc -l < "$auth_file" 2>/dev/null || echo 0)"
  local prev_lines=0
  [[ -f "$last_line_file" ]] && prev_lines="$(cat "$last_line_file")"
  (( total_lines < prev_lines )) && prev_lines=0

  if (( total_lines > prev_lines )); then
    local fails
    fails="$(sed -n "$((prev_lines + 1)),${total_lines}p" "$auth_file" | grep -Ei 'failed password|authentication failure|invalid user' || true)"
    if [[ -n "$fails" ]]; then
      local count
      count="$(printf '%s\n' "$fails" | wc -l)"
      emit_event "FAILED_LOGIN" "${count} failed attempt(s)"
    fi
  fi
  printf '%s\n' "$total_lines" > "$last_line_file"
}

while true; do
  check_ports
  check_files
  check_high_cpu
  check_failed_logins
  sleep "$INTERVAL"
done