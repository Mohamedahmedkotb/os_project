const THRESHOLDS = {
  cpuTired: 70,
  loadTired: 2.0,
  diskHungry: 90,
  tempFever: 75,
  sleepCpu: 5,
  sleepMinutes: 5,
  scaredSeconds: 120,
};
const SECURITY_TYPES = ["PORT", "FILE"];
const POLL_MS = 5000;

const MOODS = {
  happy:    { face: "(^_^)",  text: "I feel great! Nothing is burning." },
  tired:    { face: "(-_-)z", text: "I am working so hard... I need a break." },
  hungry:   { face: "(o_o)~", text: "My disk is almost full. Please feed me some free space." },
  feverish: { face: "(>_<)",  text: "I am so hot! Open a window!" },
  scared:   { face: "(O_O)!", text: "Something suspicious happened!" },
  worried:  { face: "(._.)?", text: "I think trouble is coming soon..." },
  sleeping: { face: "(u_u)",  text: "Zzz... nobody is using me." },
};

function decideMood(last, rows, alerts, prediction) {
  const now = Date.now() / 1000;

  const recentSecurity = alerts.some(
    (a) => SECURITY_TYPES.includes(a.type) && now - a.ts < THRESHOLDS.scaredSeconds
  );
  if (recentSecurity) return "scared";

  if (last.temp >= THRESHOLDS.tempFever) return "feverish";
  if (last.disk >= THRESHOLDS.diskHungry) return "hungry";
  if (last.cpu >= THRESHOLDS.cpuTired || last.load >= THRESHOLDS.loadTired) return "tired";

  if (prediction.startsWith("TROUBLE")) return "worried";

  const windowStart = now - THRESHOLDS.sleepMinutes * 60;
  const recent = rows.filter((r) => r.ts >= windowStart);
  const coversWindow = rows.length > 0 && rows[0].ts <= windowStart;
  if (coversWindow && recent.length > 0 && recent.every((r) => r.cpu < THRESHOLDS.sleepCpu)) return "sleeping";


  return "happy";
}

function showMood(mood, alerts, prediction) {
  document.body.className = "mood-" + mood;
  document.getElementById("face").textContent = MOODS[mood].face;
  document.getElementById("mood-name").textContent = mood;

  let sentence = MOODS[mood].text;
  if (mood === "scared") {
    const latest = alerts.filter((a) => SECURITY_TYPES.includes(a.type)).pop();
    if (latest) sentence += " " + latest.message;
  }
  if (mood === "worried") sentence += " " + prediction.replace(/^TROUBLE:?\s*/, "");
  document.getElementById("speech").textContent = sentence;
}

function showNumbers(last) {
  document.getElementById("v-cpu").textContent = num(last.cpu, "%");
  document.getElementById("v-mem").textContent = num(last.mem, "%");
  document.getElementById("v-disk").textContent = num(last.disk, "%");
  document.getElementById("v-load").textContent = num(last.load, "");
  document.getElementById("v-temp").textContent = num(last.temp, " C");
  document.getElementById("updated").textContent = "Last measurement at " + clock(last.ts);
}

function showAlerts(alerts) {
  const list = document.getElementById("alerts");
  list.innerHTML = "";
  const lastFive = alerts.slice(-5).reverse();   // newest first
  if (lastFive.length === 0) {
    list.innerHTML = "<li>No alerts. Everything is calm.</li>";
    return;
  }
  for (const a of lastFive) {
    const li = document.createElement("li");
    const sev = document.createElement("span");
    sev.className = "sev " + a.severity;
    sev.textContent = a.severity;
    li.append(clock(a.ts) + " ", sev, " " + a.type + ": " + a.message);
    list.appendChild(li);
  }
}

async function tick() {
  try {
    const history = await getText("data/history.csv");
    const alertsText = await getText("data/alerts.log").catch(() => "");
    const prediction = (await getText("data/prediction.txt").catch(() => "")).trim();

    const rows = parseHistory(history);
    const alerts = parseAlerts(alertsText);
    if (rows.length === 0) throw new Error("history.csv has no rows yet");
    const last = rows[rows.length - 1];

    showNumbers(last);
    showAlerts(alerts);
    showMood(decideMood(last, rows, alerts, prediction), alerts, prediction);
  } catch (err) {
    document.getElementById("speech").textContent =
      "I cannot feel anything yet. Is the collector running? (" + err.message + ")";
  }
}

tick();
setInterval(tick, POLL_MS);