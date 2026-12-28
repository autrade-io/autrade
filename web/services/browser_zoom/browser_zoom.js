// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// Lets the browser's own zoom work: Ctrl (or Cmd) with + - = 0, and
// Ctrl + mouse wheel. Flutter would otherwise take these events and stop the
// browser from zooming. Runs in the capture phase on window, before Flutter's
// listeners, and only stops the event from reaching the page; the browser's
// default action (the zoom) still happens.
(function () {
  var zoomKeys = { "+": 1, "=": 1, "-": 1, "_": 1, "0": 1 };
  var zoomCodes = {
    Equal: 1, Minus: 1, Digit0: 1, NumpadAdd: 1, NumpadSubtract: 1, Numpad0: 1
  };
  /**
   * Tells whether a key event is a browser zoom shortcut: Ctrl or Cmd (without
   * Alt) with +, =, -, _ or 0, on the main keys or the number pad.
   * @param {KeyboardEvent} e
   * @returns {boolean}
   */
  function isZoomKey(e) {
    if (!(e.ctrlKey || e.metaKey) || e.altKey) return false;
    return zoomKeys[e.key] === 1 || zoomCodes[e.code] === 1;
  }
  window.addEventListener("keydown", function (e) {
    if (isZoomKey(e)) e.stopImmediatePropagation();
  }, true);
  window.addEventListener("keyup", function (e) {
    if (isZoomKey(e)) e.stopImmediatePropagation();
  }, true);
  window.addEventListener("wheel", function (e) {
    if (e.ctrlKey) e.stopImmediatePropagation();
  }, { capture: true, passive: true });
})();
