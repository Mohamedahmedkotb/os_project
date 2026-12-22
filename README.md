# SysPet

From the project folder in Ubuntu, with Docker and Docker Compose available:

```bash
cd ~/syspet
docker compose up --build -d
```

Open http://localhost:8080 in the Ubuntu browser. Stop the demo with:

```bash
docker compose down
```

Normal startup uses `./runtime-data/`. A one-shot initialization service gives
UID 1000 ownership and mode 755 on that directory so the web worker can read
it; it does not rewrite existing files.
Senses creates an eight-column `history.csv`, Brain creates `state.json` and
`alerts.log`, and Guard creates `guard_alerts.log`, `guard.log`, and
`guard_events.csv`. The web server exposes this same directory under `/data/`.
Existing `data/`, `web/data/`, `guard/shared/`, and `evidence/` are not used or
modified. Do not run `tools/fake_data.sh` for the live demo.

Face polls every five seconds. Brain owns mood selection; Face displays its
JSON mood and reason, alongside the latest real Senses row. Missing or stale
measurements produce a waiting display. The report uses the last hour of
actual history and Guard events. Predictions require at least ten samples
spanning two minutes; availability does not establish prediction accuracy.
Guard watches host listening endpoints below port 32768, configured file
hashes, and high-CPU processes. Baselines are VM-specific; an existing
unexpected endpoint or changed protected file can already make Brain Scared.
Security events keep Brain Scared for five minutes after their timestamp.

For isolated verification, first stop the normal demo, then use a fresh directory:

```bash
docker compose down
SYSPET_TEST_DIR=$(mktemp -d /tmp/syspet-integration.XXXXXX)
SYSPET_DATA_DIR="$SYSPET_TEST_DIR" docker compose up --build -d
# Inspect the dashboard, report, and files in "$SYSPET_TEST_DIR".
SYSPET_DATA_DIR="$SYSPET_TEST_DIR" docker compose down
```

Use the same directory override on all commands for that verification run.
Keep the directory for inspection or remove only that disposable directory
after stopping its services. Do not point verification at existing logs.
A real port-detection check can bind a temporary listener to `127.0.0.1` on
an unused port below 32768 inside Ubuntu, then close it after checking Guard's
log, Brain's Scared state, and the dashboard/report. Existing baselines and
protected files need not be changed.

## Passive mood

Passive replaces the zombie-triggered Feverish condition. Zombie measurements
remain visible. Brain selects Passive for 30 seconds after another device
successfully requests the dashboard or its polled state endpoint; each remote
poll renews the window. Low CPU alone no longer selects Passive. Guard alerts
still take priority. The existing Feverish artwork remains available, but zombie
counts no longer select it.

Nginx and Brain use host networking to retain the real client address and
identify the VM's own addresses. Nginx records TCP peer addresses (not forwarded
headers) in `runtime-data/dashboard_visits.log`. Loopback and this VM's interface
addresses do not count as remote visitors. No reverse proxy is assumed.

Apply with `docker compose up --build -d brain face`. From another device, open
`http://<Ubuntu-VM-IP>:8080/`; the VM network must allow access (VirtualBox NAT
may need port forwarding or a bridged adapter). The server now listens on all
IPv4 interfaces. This changed listening endpoint can cause Guard to report
NEW_PORT and Brain to show Scared for its five-minute window. Do not clear the
logs or disable Guard to bypass that event. After it expires, remote visits can
select Passive. Leaving the page returns normal mood selection within roughly
35 seconds. `SYSPET_HTTP_PORT` may override the web port for isolated tests.
