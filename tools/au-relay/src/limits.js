// Request limits and the node cache, all in memory. Nothing here is written
// to disk, and keys are salted hashes, so memory holds no plain IP address
// or AU address and never links the two.
import { createHash, randomBytes } from "node:crypto";

const SALT = randomBytes(16).toString("hex"); // new on every start
export const memKey = (...parts) => createHash("sha256").update(SALT + "\0" + parts.join("\0")).digest("hex");

/** Rolling-window counter: at most `limit` hits per `windowMs` for one key. */
export class SlidingWindowLimiter {
  constructor({ limit, windowMs = 60000, maxKeys = 100000 }) {
    this.limit = limit;
    this.windowMs = windowMs;
    this.maxKeys = maxKeys;
    this.hits = new Map();
  }
  allow(rawKey, nowMs) {
    const key = memKey(rawKey);
    const from = nowMs - this.windowMs;
    const list = (this.hits.get(key) || []).filter((t) => t > from);
    if (list.length >= this.limit) { this.hits.set(key, list); return false; }
    list.push(nowMs);
    this.hits.set(key, list);
    if (this.hits.size > this.maxKeys) this.sweep(nowMs);
    return true;
  }
  sweep(nowMs) {
    const from = nowMs - this.windowMs;
    for (const [k, list] of this.hits) if (!list.some((t) => t > from)) this.hits.delete(k);
    if (this.hits.size > this.maxKeys) this.hits.clear();
  }
}

/** At most `max` node checks at once; up to `queueMax` wait, the rest get BUSY. */
export class ConcurrencyGate {
  constructor({ max = 4, queueMax = 50 } = {}) {
    this.max = max;
    this.queueMax = queueMax;
    this.active = 0;
    this.queue = [];
  }
  run(task) {
    return new Promise((resolve, reject) => {
      const start = () => {
        this.active++;
        Promise.resolve().then(task).then(resolve, reject).finally(() => {
          this.active--;
          const next = this.queue.shift();
          if (next) next();
        });
      };
      if (this.active < this.max) start();
      else if (this.queue.length < this.queueMax) this.queue.push(start);
      else reject(Object.assign(new Error("busy"), { code: "BUSY" }));
    });
  }
}

/**
 * Keeps good balance results for `ttlMs`, and joins requests for the same key
 * that arrive while one is already asking the node, so a burst on one address
 * reaches the node once. Failed checks are not kept.
 */
export class BalanceCache {
  constructor({ ttlMs = 120000, maxEntries = 20000 } = {}) {
    this.ttlMs = ttlMs;
    this.maxEntries = maxEntries;
    this.done = new Map(); // key -> { at, value }
    this.inFlight = new Map(); // key -> Promise
  }
  async get(rawKey, nowMs, loader) {
    const key = memKey(rawKey);
    const hit = this.done.get(key);
    if (hit && this.ttlMs > 0 && nowMs - hit.at < this.ttlMs) return { ...hit.value, cached: true, checkedAtMs: hit.at };
    if (this.inFlight.has(key)) return { ...(await this.inFlight.get(key)), cached: true };
    const p = (async () => loader())();
    this.inFlight.set(key, p);
    try {
      const value = await p;
      if (value && value.ok && this.ttlMs > 0) {
        if (this.done.size >= this.maxEntries) this.#sweep(nowMs);
        this.done.set(key, { at: nowMs, value });
      }
      return { ...value, cached: false, checkedAtMs: nowMs };
    } finally {
      this.inFlight.delete(key);
    }
  }
  #sweep(nowMs) {
    for (const [k, v] of this.done) if (nowMs - v.at >= this.ttlMs) this.done.delete(k);
    if (this.done.size >= this.maxEntries) this.done.clear();
  }
}
