const POLL_MS = 5000;

const MOODS = {
  happy: {
    face: "    __\n .-'^ \\\n(_____/\n     \\ \\\n      \\ \\      .---.\n       \\ \\____/     \\__\n       /       [+]     \\~~\n       \\___.-------.___/\n           || ||   || ||\n           || ||   || ||\n          _||_||  _||_||",
    text: "RAMel is charged for the next byte!"
  },
  tired: {
    face: "    __\n .-'- \\\n(____,/\n     \\ \\\n      \\ \\      .---.\n       \\ \\____/     \\__\n       /       [+]     \\~\n       \\___.-------.___/\n           || ||   || ||\n           )( )(   )( )(\n          _||_||  _||_||",
    text: "My hooves could use a recharge."
  },
  hungry: {
    face: "    __\n .-'o \\\n<_____/\n     \\ \\\n      \\ \\      .---.\n       \\ \\____/     \\__\n       /       [+]     \\~~\n       \\___.-------.___/\n           // //   || ||\n          // //    || ||\n         _//_//   _||_||",
    text: "Spare a byte for a hungry camel?"
  },
  feverish: {
    face: "    __\n .-'x \\\n(____~/\n     \\ \\\n      \\ \\      .---.\n       \\ \\____/     \\__\n       /       [+]     \\~\n       \\___.-------.___/\n           || ||   || ||\n           >< ><   >< ><\n          _||_||  _||_||",
    text: "Zombie bugs are rattling my bolts!"
  },
  scared: {
    face: "    __\n .-'O \\\n(___o_/\n     \\ \\\n      \\ \\      .---.\n       \\ \\____/     \\__\n       /       [+]     \\^^\n       \\___.-------.___/\n           // //   \\\\ \\\\\n          // //     \\\\ \\\\\n         _//_//     _\\\\_\\\\",
    text: "A strange signal hit my antenna!"
  },
  worried: {
    face: "    __\n .-'/ \\\n(____-/\n     \\ \\\n      \\ \\      .---.\n       \\ \\____/     \\__\n       /       [+]     \\~\n       \\___.-------.___/\n           || //   || ||\n           ||//    || ||\n          _||//   _||_||",
    text: "My sensors spot a bumpy trail ahead."
  },
  passive: {
    face: "    __\n .-'. \\\n(_____/\n     \\ \\\n      \\ \\      .---.\n       \\ \\____/     \\__\n       /       [+]     \\~\n       \\___.-------.___/\n           || ||   || ||\n           || ||   || ||\n          _||_||  _||_||",
    text: "A visitor! Standing by while you look around."
  },
  sleeping: {
    face: "    __\n .-'_ \\\n(____,/\n     \\ \\\n      \\ \\      .---.\n       \\ \\____/     \\__\n       /       [+]     \\__\n       \\___.-------.___/\n           || ||   || ||\n           () ()   () ()\n          _||_||  _||_||",
    text: "Hooves parked. Dreaming in low power."
  }
};

function showMood(state) {
  const mood = state.mood.toLowerCase();

  if (!MOODS[mood]) {
    throw new Error("Unknown mood: " + mood);
  }

  document.body.className = "mood-" + mood;

  document.getElementById("face").textContent =
    MOODS[mood].face;

  document.getElementById("mood-name").textContent =
    mood;

  document.getElementById("speech").textContent =
    MOODS[mood].text + " " + state.reason;
}

function showNumbers(last) {
  document.getElementById("v-cpu").textContent =
    num(last.cpu, "%");

  document.getElementById("v-mem").textContent =
    num(last.mem, "%");

  document.getElementById("v-disk").textContent =
    num(last.disk, "%");

  document.getElementById("v-load").textContent =
    num(last.load, "");

  document.getElementById("v-rx").textContent =
    num(last.rx, " B/s");

  document.getElementById("v-tx").textContent =
    num(last.tx, " B/s");

  document.getElementById("v-zombies").textContent =
    num(last.zombies, " processes");

  document.getElementById("updated").textContent =
    "Last measurement at " + clock(last.ts);
}

function showAlerts(alerts) {
  const list = document.getElementById("alerts");

  list.innerHTML = "";

  const lastFive = alerts.slice(-5).reverse();

  if (lastFive.length === 0) {
    list.innerHTML =
      "<li>No alerts. Everything is calm.</li>";
    return;
  }

  for (const a of lastFive) {
    const li = document.createElement("li");
    const sev = document.createElement("span");

    sev.className = "sev " + a.severity;
    sev.textContent = a.severity;

    li.append(
      clock(a.ts) + " ",
      sev,
      " " + a.type + ": " + a.message
    );

    list.appendChild(li);
  }
}

function showWaiting(reason) {
  document.body.className = "";

  document.getElementById("face").textContent =
    "(?_?)";

  document.getElementById("mood-name").textContent =
    "waiting";

  document.getElementById("speech").textContent =
    reason;

  for (const id of [
    "v-cpu", "v-mem", "v-disk", "v-load",
    "v-rx", "v-tx", "v-zombies"
  ]) {
    document.getElementById(id).textContent = "-";
  }

  document.getElementById("updated").textContent =
    "No current measurements";
}

async function tick() {
  try {
    const history = await getText("data/history.csv");

    const alertsText =
      await getText("data/alerts.log").catch(() => "");

    const state =
      JSON.parse(await getText("data/state.json"));

    const rows = parseHistory(history);
    const guardText = await getText("data/guard_alerts.log").catch(() => "");
    const alerts = mergeAlerts(alertsText, guardText);

    showAlerts(alerts);

    if (
      state.status !== "active" ||
      !state.mood ||
      !fresh(state.timestamp) ||
      !fresh(state.measurement_timestamp)
    ) {
      showWaiting("Waiting for fresh Brain measurements.");
      return;
    }

    if (rows.length === 0) {
      throw new Error("No measurements available");
    }

    const last = rows[rows.length - 1];

    if (!fresh(last.ts)) {
      showWaiting("Waiting for fresh Senses measurements.");
      return;
    }

    showNumbers(last);
    showMood(state);

  } catch (err) {
    showWaiting("Waiting for SysPet: " + err.message);
  }
}

tick();
setInterval(tick, POLL_MS);
