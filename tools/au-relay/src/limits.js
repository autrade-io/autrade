// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// Request limits and the node cache, all in memory. Nothing here is written
// to disk, and keys are salted hashes, so memory holds no plain IP address
// or AU address and never links the two.
import { createHash, randomBytes } from "node:crypto";

const SALT = randomBytes(16).toString("hex"); // new on every start
/**
 * Salted SHA-256 of the given parts, used as an in-memory map key.
 * The salt is new on every start, so keys cannot be matched to an IP or
 * address later, or across restarts.
 * @param {...string} parts Values to hash (joined with a NUL byte).
 * @returns {string} 64 hex characters.
 */
export const memKey = (...parts) => createHash("sha256").update(SALT + "\0" + parts.join("\0")).digest("hex");

/** Rolling-window counter: at most `limit` hits per `windowMs` for one key. */
export class SlidingWindowLimiter {
  /**
   * @param {object} opts limit (hits allowed per window), windowMs (default
   *   60000) and maxKeys (most keys kept before a sweep, default 100000).
   */
  constructor({ limit, windowMs = 60000, maxKeys = 100000 }) {
    this.limit = limit;
    this.windowMs = windowMs;
    this.maxKeys = maxKeys;
    this.hits = new Map();
  }
  /**
   * Counts one hit for a key if it is still under the limit.
   * @param {string} rawKey Raw key (an IP, an address); only its salted hash is kept.
   * @param {number} nowMs Current time in milliseconds.
   * @returns {boolean} True when the hit is allowed, false when over the limit.
   */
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
  /**
   * Drops keys with no hits inside the window. If there are still too many keys,
   * clears them all (which only makes the limiter more lenient for a moment).
   * @param {number} nowMs Current time in milliseconds.
   */
  sweep(nowMs) {
    const from = nowMs - this.windowMs;
    for (const [k, list] of this.hits) if (!list.some((t) => t > from)) this.hits.delete(k);
    if (this.hits.size > this.maxKeys) this.hits.clear();
  }
}

/** At most `max` node checks at once; up to `queueMax` wait, the rest get BUSY. */
export class ConcurrencyGate {
  /**
   * @param {object} [opts] max: tasks running at once (default 4);
   *   queueMax: tasks allowed to wait (default 50).
   */
  constructor({ max = 4, queueMax = 50 } = {}) {
    this.max = max;
    this.queueMax = queueMax;
    this.active = 0;
    this.queue = [];
  }
  /**
   * Runs a task when a slot is free, or queues it.
   * @param {function(): (Promise|any)} task Work to run.
   * @returns {Promise} Settles with the task's result or error.
   * @throws {Error} (as a rejected promise) with code BUSY when the queue is full.
   */
  run(task) {
    return new Promise((resolve, reject) => {
      /** Runs the task now and starts the next queued one when it ends. */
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
  /**
   * @param {object} [opts] ttlMs: how long a good result is kept (default
   *   120000; 0 turns caching off); maxEntries: most results kept (default 20000).
   */
  constructor({ ttlMs = 120000, maxEntries = 20000 } = {}) {
    this.ttlMs = ttlMs;
    this.maxEntries = maxEntries;
    this.done = new Map(); // key -> { at, value }
    this.inFlight = new Map(); // key -> Promise
  }
  /**
   * Returns a cached good result, joins a check already in flight for the same
   * key, or runs loader. Only results with ok true are stored.
   * @param {string} rawKey Cache key (hashed before use).
   * @param {number} nowMs Current time in milliseconds.
   * @param {function(): Promise<object>} loader Asks the node.
   * @returns {Promise<object>} The result plus cached (boolean) and checkedAtMs.
   * @throws {Error} Whatever loader throws.
   */
  async get(rawKey, nowMs, loader) {
    const key = memKey(rawKey);
    const hit = this.done.get(key);
    if (hit && this.ttlMs > 0 && nowMs - hit.at < this.ttlMs) return { ...hit.value, cached: true, checkedAtMs: hit.at };
    if (this.inFlight.has(key)) return { ...(await this.inFlight.get(key)), cached: true };
    /** The one load for this key; callers that come meanwhile share it. */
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
  /**
   * Drops expired results; clears all if the map is still full.
   * @param {number} nowMs Current time in milliseconds.
   */
  #sweep(nowMs) {
    for (const [k, v] of this.done) if (nowMs - v.at >= this.ttlMs) this.done.delete(k);
    if (this.done.size >= this.maxEntries) this.done.clear();
  }
}
