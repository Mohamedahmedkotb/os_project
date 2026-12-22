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
