// Install AuTrade as an app.
//
// Chrome and Edge (Android and computers) fire "beforeinstallprompt" when the
// site can be installed. The event is kept so the app's own Install button
// can show the browser's install dialog later. iPhone and iPad have no such
// event; there, and in other browsers, the app shows the steps instead.
// The app listens for "autrade-install-change" to redraw its button.
(function () {
  var state = { prompt: null };

  function changed() {
    window.dispatchEvent(new Event("autrade-install-change"));
  }

  window.addEventListener("beforeinstallprompt", function (e) {
    // Keep the event; the browser's own small bar would otherwise show.
    e.preventDefault();
    state.prompt = e;
    changed();
  });

  window.addEventListener("appinstalled", function () {
    state.prompt = null;
    changed();
  });

  /** True when the browser can show its install dialog now. */
  window.autradeInstallReady = function () {
    return state.prompt !== null;
  };

  /** True when the page runs as an installed app. */
  window.autradeInstallStandalone = function () {
    var mq = window.matchMedia && window.matchMedia("(display-mode: standalone)");
    return (mq && mq.matches) || window.navigator.standalone === true;
  };

  /** The browser's own description of itself, read by the app to choose
   *  which install steps to show. */
  window.autradeInstallAgent = function () {
    var n = window.navigator;
    return JSON.stringify({
      ua: n.userAgent || "",
      platform: n.platform || "",
      touch: n.maxTouchPoints || 0
    });
  };

  /**
   * Shows the browser's install dialog once.
   * @returns {Promise<string>} "accepted", "dismissed" or "unavailable".
   */
  window.autradeInstallRun = function () {
    var p = state.prompt;
    if (!p) return Promise.resolve("unavailable");
    state.prompt = null;
    changed();
    return p.prompt().then(function () {
      return p.userChoice;
    }).then(function (choice) {
      return (choice && choice.outcome) || "dismissed";
    }, function () {
      return "dismissed";
    });
  };
})();
