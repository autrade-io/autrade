// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// In-memory rate limits. Nothing is written to disk and the client address
// is used only as a map key while its window is open, then forgotten.

/**
 * The part of an address a limit counts: IPv4 as is, IPv6 by its /64.
 * @param {string} address Client IP address.
 * @returns {string} The key, or "unknown" when there is no address.
 */
export function clientKey(address) {
  if (typeof address !== "string" || address === "") return "unknown";
  let a = address.trim().toLowerCase();
  if (a.startsWith("::ffff:") && a.includes(".")) a = a.slice(7);
  if (!a.includes(":")) return a;
  // Expand "::" so the first four groups are the /64 prefix.
  const [head, tail = ""] = a.split("::");
  const h = head ? head.split(":") : [];
  const t = tail ? tail.split(":") : [];
  const groups = a.includes("::")
    ? [...h, ...Array(Math.max(0, 8 - h.length - t.length)).fill("0"), ...t]
    : h;
  return groups.slice(0, 4).map((g) => g.replace(/^0+(?=.)/, "")).join(":") + "::/64";
}

/** A fixed-window counter: at most `max` hits per key per `windowMs`. */
export class WindowLimit {
  /** @param {object} opts max (hits per window), windowMs and now (clock, for tests). */
  constructor({ max, windowMs, now = () => Date.now() }) {
    this.max = max;
    this.windowMs = windowMs;
    this.now = now;
    this.hits = new Map();
  }

  /**
   * Counts one hit; true if it is within the limit.
   * @param {string} key Client key.
   * @returns {boolean}
   */
  take(key) {
    const t = this.now();
    const e = this.hits.get(key);
    if (!e || t - e.start >= this.windowMs) {
      this.hits.set(key, { start: t, count: 1 });
      this.sweep(t);
      return true;
    }
    if (e.count >= this.max) return false;
    e.count += 1;
    return true;
  }

  /**
   * Drops finished windows once 1000 or more keys are held.
   * @param {number} t Current time in milliseconds.
   */
  sweep(t) {
    if (this.hits.size < 1000) return;
    for (const [k, e] of this.hits) if (t - e.start >= this.windowMs) this.hits.delete(k);
  }
}
