const COLS = { ts: "ts", cpu: "cpu", mem: "mem", disk: "disk", load: "load", temp: "temp" };

async function getText(path) {
  const res = await fetch(path + "?t=" + Date.now(), { cache: "no-store" });
  if (!res.ok) throw new Error(path + " returned " + res.status);
  return res.text();
}

function toEpoch(value) {
  if (/^\d+$/.test(value)) return Number(value);
  return Date.parse(value) / 1000;
}

function parseHistory(text) {
  const lines = text.trim().split("\n");
  if (lines.length < 2) return [];
  const header = lines[0].split(",").map((s) => s.trim());
  const rows = [];
  for (const line of lines.slice(1)) {
    const fields = line.split(",");
    const raw = {};
    header.forEach((name, i) => (raw[name] = (fields[i] || "").trim()));
    rows.push({
      ts: toEpoch(raw[COLS.ts]),
      cpu: parseFloat(raw[COLS.cpu]),
      mem: parseFloat(raw[COLS.mem]),
      disk: parseFloat(raw[COLS.disk]),
      load: parseFloat(raw[COLS.load]),
      temp: parseFloat(raw[COLS.temp]),
    });
  }
  return rows.filter((r) => !isNaN(r.ts));
}

function parseAlerts(text) {
  const alerts = [];
  for (const line of text.split("\n")) {
    const p = line.split("|");
    if (p.length < 4) continue;
    alerts.push({ ts: Number(p[0]), severity: p[1], type: p[2], message: p.slice(3).join("|") });
  }
  return alerts;
}

function clock(ts) {
  return new Date(ts * 1000).toLocaleTimeString();
}

function num(value, unit) {
  return isNaN(value) ? "-" : value.toFixed(unit === "" ? 2 : 0) + unit;
}