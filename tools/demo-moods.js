// Paste this script into the Firefox Web Console on the SysPet dashboard.
(() => {
  if (window.ramelDemo) {
    console.info("A RAMel demo is already running.");
    return;
  }
  if (typeof MOODS === "undefined" || typeof showMood !== "function") {
    console.error("Open the SysPet dashboard before running the demo.");
    return;
  }

  const moods = Object.keys(MOODS);
  const renderMood = showMood;
  let latestState;
  let index = 0;
  let timer;

  function preview(mood) {
    renderMood({ mood, reason: "[Demo preview]" });
  }

  showMood = state => {
    latestState = state;
    preview(moods[index]);
  };

  function stop() {
    clearInterval(timer);
    showMood = renderMood;
    delete window.ramelDemo;
    if (latestState) renderMood(latestState);
  }

  window.ramelDemo = {
    show(mood) {
      const selected = moods.indexOf(mood.toLowerCase());
      if (selected < 0) throw new Error("Choose from: " + moods.join(", "));
      clearInterval(timer);
      index = selected;
      preview(moods[index]);
    },
    stop
  };

  preview(moods[index]);
  timer = setInterval(() => {
    index += 1;
    if (index === moods.length) stop();
    else preview(moods[index]);
  }, 5000);
})();
