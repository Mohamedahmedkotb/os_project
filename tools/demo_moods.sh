#!/usr/bin/env bash
# Run the real Brain with synthetic fixtures and temporarily show its output.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
PROJECT_DIR="$PWD"
# Face polls every five seconds. Holding Brain's result for 15 seconds gives
# the browser time to display each mood for approximately 10–15 seconds.
PAUSE=15
if (( $# != 0 )); then
    echo "Usage: bash tools/demo_moods.sh" >&2
    exit 1
fi
for command in docker python3 awk setsid flock curl; do
    command -v "$command" >/dev/null || { echo "Missing $command" >&2; exit 1; }
done
# Prevent two demos from replacing the same dashboard at once.
exec 9>"/tmp/syspet-demo-moods-$UID.lock"
flock -n 9 || { echo 'A mood demo is already running.' >&2; exit 1; }
COMPOSE=(docker compose -f "$PROJECT_DIR/docker-compose.yml")
for service in senses brain guard face; do
    "${COMPOSE[@]}" ps --status running --services | grep -qx "$service" || {
        echo 'Start normal monitoring first: docker compose up --build -d' >&2
        exit 1
    }
done

# Read the running dashboard configuration so cleanup restores the same data/port.
FACE_ID=$("${COMPOSE[@]}" ps -q face)
LIVE_DATA=$(docker inspect "$FACE_ID" --format '{{range .Mounts}}{{if eq .Destination "/usr/share/nginx/html/data"}}{{.Source}}{{end}}{{end}}')
LIVE_PORT=$(docker inspect "$FACE_ID" --format '{{range .Config.Env}}{{println .}}{{end}}' | awk -F= '$1=="SYSPET_HTTP_PORT" {print $2}')
[[ -d "$LIVE_DATA" && "$LIVE_PORT" =~ ^[0-9]+$ ]] || exit 1
URL="http://127.0.0.1:$LIVE_PORT"

# Inspect both current sources. Feverish artwork remains, but Brain replaced its rule.
python3 - <<'PY'
import re
from pathlib import Path
brain = Path('brain/brain.sh').read_text()
web = Path('web/app.js').read_text()
selected = set(re.findall(r'mood="([A-Za-z]+)"', brain))
artworks = set(re.findall(r'^  ([a-z]+): \{', web, re.M))
expected = {'Happy', 'Tired', 'Hungry', 'Scared', 'Worried', 'Sleeping', 'Passive'}
if selected != expected or not all(m.lower() in artworks for m in expected):
    raise SystemExit('Mood rules changed. Review fixtures before running this demo.')
print('Brain moods: ' + ', '.join(sorted(selected)))
print('Feverish is artwork-only and is excluded from this seven-mood demo.')
PY

WORK_DIR=$(mktemp -d /tmp/syspet-moods.XXXXXX)
DEMO_DATA="$WORK_DIR/data"
PAGE_URL="$URL/?sysPetDemo=${WORK_DIR##*/}"
BRAIN_PID=""
FACE_CHANGED=0
# Container startup can finish before Nginx accepts HTTP requests.
wait_for_dashboard() {
    local mode="$1" page attempt
    for attempt in {1..15}; do
        if page=$(curl -fsS --max-time 2 "$URL/" 2>/dev/null); then
            if [[ "$mode" == demo && "$page" == *"SYNTHETIC MOOD DEMO"* ]] ||
               [[ "$mode" == live && "$page" != *"SYNTHETIC MOOD DEMO"* ]]; then
                return 0
            fi
        fi
        sleep 1
    done
    echo "Dashboard did not become ready in $mode mode." >&2
    return 1
}
stop_brain() {
    if [[ -n "$BRAIN_PID" ]]; then
        # setsid gives our temporary Brain and its sleep a separate process group.
        kill -TERM -- "-$BRAIN_PID" 2>/dev/null || true
        wait "$BRAIN_PID" 2>/dev/null || true
        BRAIN_PID=""
    fi
}
cleanup() {
    result=$?
    trap - EXIT INT TERM
    stop_brain
    if (( FACE_CHANGED )); then
        echo 'Restoring the live dashboard...'
        if ! SYSPET_DATA_DIR="$LIVE_DATA" SYSPET_HTTP_PORT="$LIVE_PORT" \
            "${COMPOSE[@]}" up -d --no-deps --force-recreate face ||
            ! wait_for_dashboard live; then
            echo "Restore failed. Temporary files retained at $WORK_DIR" >&2
            printf 'Recovery: SYSPET_DATA_DIR=%q SYSPET_HTTP_PORT=%q docker compose up -d --no-deps --force-recreate face\n' "$LIVE_DATA" "$LIVE_PORT" >&2
            exit 1
        fi
    fi
    rm -rf -- "$WORK_DIR"
    exit "$result"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
mkdir -p "$DEMO_DATA" "$WORK_DIR/web"
chmod 755 "$WORK_DIR" "$DEMO_DATA" "$WORK_DIR/web"
cp -r web/. "$WORK_DIR/web/"
touch "$DEMO_DATA/demo_active"
# Label the temporary page without changing production HTML or Brain's JSON.
python3 - "$WORK_DIR/web/index.html" <<'PY'
import sys
from pathlib import Path
page = Path(sys.argv[1])
page.write_text(page.read_text().replace('<main class="layout">',
    '<p role="status">SYNTHETIC MOOD DEMO — controlled test inputs, not live readings.</p>'
    '<main class="layout">').replace('</body>', """
<script>
// Reload the normal page once cleanup removes the temporary data mount.
setInterval(async () => {
  try {
    const response = await fetch('data/demo_active', {cache: 'no-store'});
    if (response.status === 404) location.replace('/?live=' + Date.now());
  } catch (error) { /* Retry while the web container is being restored. */ }
}, 2000);
</script>
</body>"""))
PY
cat > "$WORK_DIR/face.yml" <<YAML
services:
  face:
    volumes:
      - $WORK_DIR/web:/usr/share/nginx/html:ro
YAML
FACE_CHANGED=1
SYSPET_DATA_DIR="$DEMO_DATA" SYSPET_HTTP_PORT="$LIVE_PORT" \
    "${COMPOSE[@]}" -f "$WORK_DIR/face.yml" up -d --no-deps --force-recreate face
wait_for_dashboard demo
printf '\nOpen %s and refresh once to see the SYNTHETIC MOOD DEMO banner.\n' "$PAGE_URL"
echo 'Live Senses, Brain and Guard keep running with their existing data.'

for EXPECTED in Happy Scared Passive Hungry Tired Worried Sleeping; do
    case "$EXPECTED" in
        Happy) CONDITION="CPU 10%, RAM 40%, disk 30%, load 0.10; no security/visitor event" ;;
        Tired) CONDITION="CPU 90%, above Brain's resource threshold" ;;
        Hungry) CONDITION="Disk 95%, above Brain's disk threshold" ;;
        Scared) CONDITION="Recent SYNTHETIC security-log event" ;;
        Worried) CONDITION="CPU rises from 10% to 25.5%; actual regression predicts threshold crossing" ;;
        Sleeping) CONDITION="Synthetic 310-second history with CPU 1% and network RX/TX zero" ;;
        Passive) CONDITION="Recent SYNTHETIC HTTP-200 visit from 198.51.100.23" ;;
    esac
    printf '\nPreparing %s — %s\n' "$EXPECTED" "$CONDITION"
    stop_brain
    rm -f "$DEMO_DATA/state.json"
    : > "$DEMO_DATA/guard_alerts.log"
    : > "$DEMO_DATA/test_visits.log"
    # Synthetic historical timestamps let Brain evaluate trends and five minutes
    # of inactivity immediately, while keeping the newest sample fresh.
    NOW=$(date +%s)
    awk -v now="$NOW" -v mood="$EXPECTED" 'BEGIN {
        print "timestamp,cpu_percent,ram_percent,disk_percent,network_rx,network_tx,load_avg,zombie_count"
        for (age=310; age>=0; age-=5) {
            cpu=10; disk=30; net=2000
            if (mood=="Tired") cpu=90
            if (mood=="Hungry") disk=95
            if (mood=="Worried") cpu=10+(310-age)*0.05
            if (mood=="Sleeping") {cpu=1; net=0}
            printf "%d,%.2f,40,%d,%d,%d,0.10,0\n", now-age,cpu,disk,net,net
        }
    }' > "$DEMO_DATA/history.csv"
    if [[ "$EXPECTED" == Scared ]]; then
        printf '%s|TEST_EVENT|SYNTHETIC security event\n' "$NOW" > "$DEMO_DATA/guard_alerts.log"
    fi
    if [[ "$EXPECTED" == Passive ]]; then
        # Reserved documentation IP represents another device in this fixture.
        printf '%s|198.51.100.23|200\n' "$NOW" > "$DEMO_DATA/test_visits.log"
    fi
    # Empty environment uses Brain's own defaults, with only file paths isolated.
    setsid env -i PATH="$PATH" DATA_DIR="$DEMO_DATA" \
        VISITS_FILE="$DEMO_DATA/test_visits.log" bash "$PROJECT_DIR/brain/brain.sh" \
        > "$WORK_DIR/brain.log" 2>&1 &
    BRAIN_PID=$!
    VERIFIED=0
    for attempt in {1..15}; do
        if python3 - "$DEMO_DATA/state.json" "$URL" "$EXPECTED" "$PAUSE" <<'PY'
import json, sys, time, urllib.request
try:
    state = json.load(open(sys.argv[1]))
    served = json.load(urllib.request.urlopen(sys.argv[2] + '/data/state.json', timeout=2))
    for item in (state, served):
        if (item.get('status') != 'active' or item.get('mood') != sys.argv[3]
                or not 0 <= time.time() - item['measurement_timestamp'] < 18 - int(sys.argv[4])):
            sys.exit(1)
    print('\nVERIFIED ' + state['mood'] + ' — ' + state['reason'])
except (OSError, ValueError, KeyError):
    sys.exit(1)
PY
        then
            VERIFIED=1
            break
        fi
        sleep 1
    done
    if (( ! VERIFIED )); then
        echo "Brain did not calculate $EXPECTED. Stopping the demo." >&2
        cat "$WORK_DIR/brain.log" >&2
        exit 1
    fi
    echo "Synthetic fixture shown for $PAUSE seconds."
    sleep "$PAUSE"
done
echo 'All seven calculated moods verified. Returning to live monitoring.'
