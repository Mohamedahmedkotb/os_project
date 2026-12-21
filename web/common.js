async function getText(path) {
  const response = await fetch(path, { cache: "no-store" });
  if (!response.ok) throw new Error(path + ": HTTP " + response.status);
  return response.text();
}

function fresh(timestamp) {
  const age = Date.now() / 1000 - timestamp;
  return Number.isFinite(timestamp) && age >= 0 && age <= 30;
}

function parseHistory(text) {
  const lines = text.trim().split(/\r?\n/);
  const header = "timestamp,cpu_percent,ram_percent,disk_percent,network_rx,network_tx,load_avg,zombie_count";
  if (lines.shift() !== header) throw new Error("Incompatible Senses history header");
  return lines.map(line => {
    const fields = line.split(",");
    if (fields.length !== 8) return null;
    const values = fields.map(value => /^\d+(\.\d+)?$/.test(value) ? Number(value) : NaN);
    if (![0, 1, 2, 3, 6].every(i => Number.isFinite(values[i]))) return null;
    if (![4, 5, 7].every(i => fields[i] === "NA" || Number.isFinite(values[i]))) return null;
    const [ts, cpu, mem, disk, rx, tx, load, zombies] = values;
    return { ts, cpu, mem, disk, rx, tx, load, zombies };
  }).filter(Boolean);
}

function parseAlerts(text, guard = false) {
  return text.split(/\r?\n/).filter(Boolean).map(line => {
    const [timestamp, kind, ...detail] = line.split("|");
    if (!/^\d+$/.test(timestamp) || !kind || !detail.length) return null;
    return {
      ts: Number(timestamp),
      severity: guard ? "CRITICAL" : "WARNING",
      type: guard ? "SECURITY" : kind,
      message: (guard ? kind + ": " : "") + detail.join("|")
    };
  }).filter(Boolean);
}

function mergeAlerts(brainText, guardText) {
  return [...parseAlerts(brainText).filter(a => a.type !== "Scared"),
    ...parseAlerts(guardText, true)].sort((a, b) => a.ts - b.ts);
}

function num(value, unit) {
  return Number.isFinite(value) ? value.toFixed(1) + unit : "-";
}

function clock(timestamp) {
  return new Date(timestamp * 1000).toLocaleTimeString();
}
