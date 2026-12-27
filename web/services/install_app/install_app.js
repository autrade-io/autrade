// Install AuTrade as an app.
//
// Chrome and Edge (Android and computers) fire "beforeinstallprompt" when the
// site can be installed. The event is kept so the app's own Install button
// can show the browser's install dialog later. iPhone and iPad have no such
// event; there, and in other browsers, the app shows the steps instead.
// The app listens for "autrade-install-change" to redraw its button.
(function () {
  var state = { prompt: null, installed: false };
  var NOTE_KEY = "autrade-install-note-seen";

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
    state.installed = true;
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

  /** True once after the browser has installed the site; reading clears it. */
  window.autradeInstallTakeInstalled = function () {
    var v = state.installed;
    state.installed = false;
    return v;
  };

  /** True when this device has already been shown the note that removing
   *  the app deletes the wallet. Nothing but this flag is stored. */
  window.autradeInstallNoteSeen = function () {
    try {
      return window.localStorage.getItem(NOTE_KEY) === "1";
    } catch (e) {
      return true;
    }
  };

  window.autradeInstallMarkNoteSeen = function () {
    try {
      window.localStorage.setItem(NOTE_KEY, "1");
    } catch (e) {}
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
