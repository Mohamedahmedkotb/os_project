const HOUR = 3600;

function cell(text) {
  const td = document.createElement("td");
  td.textContent = text;
  return td;
}

function fillSummary(rows) {
  const metrics = [
  ["CPU %", "cpu"],
  ["Memory %", "mem"],
  ["Disk used %", "disk"],
  ["Load", "load"],
  ["Network RX (B/s)", "rx"],
  ["Network TX (B/s)", "tx"],
  ["Zombie processes", "zombies"]
];
  const body = document.getElementById("summary");
  for (const [label, key] of metrics) {
    const values = rows.map((r) => r[key]).filter((v) => Number.isFinite(v));
    const tr = document.createElement("tr");
    if (values.length === 0) {
      tr.append(cell(label), cell("-"), cell("-"), cell("-"));
    } else {
      const avg = values.reduce((a, b) => a + b, 0) / values.length;
      tr.append(cell(label), cell(avg.toFixed(1)), cell(Math.min(...values).toFixed(1)), cell(Math.max(...values).toFixed(1)));
    }
    body.appendChild(tr);
  }
}

function linePoints(rows, key, start) {
  return rows
    .filter((r) => Number.isFinite(r[key]))
    .map((r) => {
      const x = ((r.ts - start) / HOUR) * 560 + 30;
      const y = 200 - (Math.min(r[key], 100) / 100) * 180;
      return x.toFixed(1) + "," + y.toFixed(1);
    })
    .join(" ");
}

function drawChart(rows, start) {
  const svg = document.getElementById("chart");
  let markup = "";
  for (const pct of [0, 50, 100]) {
    const y = 200 - (pct / 100) * 180;
    markup += `<line x1="30" x2="590" y1="${y}" y2="${y}" stroke="currentColor" opacity="0.25"/>`;
    markup += `<text x="4" y="${y + 4}" font-size="11" fill="currentColor">${pct}</text>`;
  }
  markup += `<polyline points="${linePoints(rows, "cpu", start)}" fill="none" stroke="currentColor" stroke-width="2"/>`;
  markup += `<polyline points="${linePoints(rows, "mem", start)}" fill="none" stroke="currentColor" stroke-width="2" stroke-dasharray="6 4"/>`;
  svg.innerHTML = markup;
}

function fillSecurity(alerts) {
  const body = document.getElementById("security");
  if (alerts.length === 0) {
    const tr = document.createElement("tr");
    tr.append(cell("-"), cell("-"), cell("No security alerts. Good dog."));
    body.appendChild(tr);
    return;
  }
  for (const a of alerts) {
    const tr = document.createElement("tr");
    tr.append(cell(clock(a.ts)), cell(a.type), cell(a.message));
    body.appendChild(tr);
  }
}
const SECURITY_TYPES = ["SECURITY"];

async function buildReport() {
  try {
    const rows = parseHistory(await getText("data/history.csv"));
    const alerts = parseAlerts(await getText("data/guard_alerts.log").catch(() => ""), true);
    const end = Date.now() / 1000;
    const start = end - HOUR;
    const lastHour = rows.filter((r) => r.ts >= start && r.ts <= end);
    const security = alerts.filter((a) => a.ts >= start && a.ts <= end && SECURITY_TYPES.includes(a.type));

    document.getElementById("range").textContent =
      lastHour.length + " measurements from " + clock(start) + " to " + clock(end);
    fillSummary(lastHour);
    drawChart(lastHour, start);
    fillSecurity(security);
  } catch (err) {
    document.getElementById("range").textContent = "Could not build the report: " + err.message;
  }
}

buildReport();
