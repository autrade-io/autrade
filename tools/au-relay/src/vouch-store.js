// Remembers which taker keys each AU address vouched for in the last 24 hours,
// so one AU address cannot give the discount to more than N wallets a day.
// It also keeps the lasting links: an AU address and a taker key whose owner
// signed once. A linked pair is renewed without a new signature, with the
// balance checked each time, until the owner unlinks it.
//
// Privacy: only hashes are stored (sha256 of the AU address and of the taker
// key) with a time, and rows older than the window are deleted. Nothing else
// about a request is kept.
import { createHash } from "node:crypto";
import { chmodSync, existsSync } from "node:fs";

/** sha256 of a value with a fixed "autrade-vouch:" prefix, hex. */
const hash = (s) => createHash("sha256").update(`autrade-vouch:${s}`).digest("hex");

/**
 * A taker the address already vouched for may renew; a new one only below the limit.
 * @param {object} q takers (set or map of taker hashes seen in the window),
 *   takerHash and limit.
 * @returns {boolean}
 */
function decide({ takers, takerHash, limit }) {
  return takers.has(takerHash) || takers.size < limit;
}

/** In-memory store, for tests and one-off runs. Forgets everything on restart. */
export class MemoryVouchStore {
  /** @param {object} [opts] windowSec: length of the daily window (default 86400). */
  constructor({ windowSec = 86400 } = {}) {
    this.windowSec = windowSec;
    this.rows = new Map(); // addrHash -> Map(takerHash -> lastSec)
    this.links = new Set(); // `${addrHash}:${takerHash}`
  }
  /**
   * @param {object} pair address and takerKey.
   * @returns {boolean} True when the pair is linked.
   */
  hasLink({ address, takerKey }) {
    return this.links.has(`${hash(address)}:${hash(takerKey)}`);
  }
  /** Links an address to a taker key. @param {object} pair address and takerKey. */
  addLink({ address, takerKey }) {
    this.links.add(`${hash(address)}:${hash(takerKey)}`);
  }
  /**
   * Removes a link.
   * @param {object} pair address and takerKey.
   * @returns {boolean} True when a link was removed.
   */
  removeLink({ address, takerKey }) {
    return this.links.delete(`${hash(address)}:${hash(takerKey)}`);
  }
  /**
   * Taker hashes this address vouched for inside the window; drops older ones.
   * @param {string} addrHash Hashed address.
   * @param {number} nowSec Current unix time.
   * @returns {Map<string, number>} takerHash -> last time.
   */
  #takers(addrHash, nowSec) {
    const m = this.rows.get(addrHash) || new Map();
    for (const [k, t] of m) if (nowSec - t >= this.windowSec) m.delete(k);
    return m;
  }
  /**
   * Tells whether a vouch would stay under the limit, without recording it.
   * @param {object} q address, takerKey, limit and nowSec.
   * @returns {boolean}
   */
  wouldAllow({ address, takerKey, limit, nowSec }) {
    return decide({ takers: this.#takers(hash(address), nowSec), takerHash: hash(takerKey), limit });
  }
  /**
   * Checks the limit and records in one step. False if the address is at its limit.
   * @param {object} q address, takerKey, limit and nowSec.
   * @returns {boolean}
   */
  tryRecord({ address, takerKey, limit, nowSec }) {
    const a = hash(address);
    const t = hash(takerKey);
    const m = this.#takers(a, nowSec);
    if (!decide({ takers: m, takerHash: t, limit })) return false;
    m.set(t, nowSec);
    this.rows.set(a, m);
    return true;
  }
  /** Nothing to close for the memory store. */
  close() {}
}

/** SQLite store (Node's built-in node:sqlite). Survives restarts. */
export class SqliteVouchStore {
  /**
   * Opens or creates the database (mode 600 when new, WAL, secure_delete on).
   * Use openSqliteVouchStore, which loads node:sqlite first.
   * @param {object} opts path (file or ":memory:") and windowSec (default 86400).
   * @throws {Error} When path is missing or the database cannot be opened.
   */
  constructor({ path, windowSec = 86400 }) {
    if (!path) throw new Error("A database path is required.");
    this.windowSec = windowSec;
    // Loaded lazily so the rest of the relay runs on Node versions without it.
    const { DatabaseSync } = SqliteVouchStore.sqlite;
    const isNew = path !== ":memory:" && !existsSync(path);
    this.db = new DatabaseSync(path);
    if (isNew) chmodSync(path, 0o600);
    this.db.exec(`
      PRAGMA journal_mode = WAL;
      PRAGMA secure_delete = ON;
      CREATE TABLE IF NOT EXISTS vouches (
        addr_hash  TEXT NOT NULL,
        taker_hash TEXT NOT NULL,
        last_at    INTEGER NOT NULL,
        PRIMARY KEY (addr_hash, taker_hash)
      ) WITHOUT ROWID;
      CREATE INDEX IF NOT EXISTS vouches_last_at ON vouches (last_at);
      CREATE TABLE IF NOT EXISTS links (
        addr_hash  TEXT NOT NULL,
        taker_hash TEXT NOT NULL,
        linked_at  INTEGER NOT NULL,
        PRIMARY KEY (addr_hash, taker_hash)
      ) WITHOUT ROWID;
    `);
    this.q = {
      prune: this.db.prepare("DELETE FROM vouches WHERE last_at <= ?"),
      takers: this.db.prepare("SELECT taker_hash FROM vouches WHERE addr_hash = ? AND last_at > ?"),
      upsert: this.db.prepare("INSERT INTO vouches (addr_hash, taker_hash, last_at) VALUES (?, ?, ?) ON CONFLICT (addr_hash, taker_hash) DO UPDATE SET last_at = excluded.last_at"),
      count: this.db.prepare("SELECT COUNT(*) AS n FROM vouches"),
      hasLink: this.db.prepare("SELECT 1 AS x FROM links WHERE addr_hash = ? AND taker_hash = ?"),
      addLink: this.db.prepare("INSERT INTO links (addr_hash, taker_hash, linked_at) VALUES (?, ?, ?) ON CONFLICT (addr_hash, taker_hash) DO NOTHING"),
      removeLink: this.db.prepare("DELETE FROM links WHERE addr_hash = ? AND taker_hash = ?")
    };
  }
  /**
   * @param {object} pair address and takerKey.
   * @returns {boolean} True when the pair is linked.
   */
  hasLink({ address, takerKey }) {
    return this.q.hasLink.get(hash(address), hash(takerKey)) !== undefined;
  }
  /**
   * Links an address to a taker key; does nothing if already linked.
   * @param {object} pair address, takerKey and nowSec (defaults to now).
   */
  addLink({ address, takerKey, nowSec = Math.floor(Date.now() / 1000) }) {
    this.q.addLink.run(hash(address), hash(takerKey), nowSec);
  }
  /**
   * Removes a link.
   * @param {object} pair address and takerKey.
   * @returns {boolean} True when a row was deleted.
   */
  removeLink({ address, takerKey }) {
    return Number(this.q.removeLink.run(hash(address), hash(takerKey)).changes) > 0;
  }
  /**
   * Deletes vouches older than the window, then lists this address's takers.
   * @param {string} addrHash Hashed address.
   * @param {number} nowSec Current unix time.
   * @returns {Set<string>} Taker hashes.
   */
  #takers(addrHash, nowSec) {
    const cutoff = nowSec - this.windowSec;
    this.q.prune.run(cutoff);
    return new Set(this.q.takers.all(addrHash, cutoff).map((r) => r.taker_hash));
  }
  /**
   * Tells whether a vouch would stay under the limit, without recording it.
   * @param {object} q address, takerKey, limit and nowSec.
   * @returns {boolean}
   */
  wouldAllow({ address, takerKey, limit, nowSec }) {
    return decide({ takers: this.#takers(hash(address), nowSec), takerHash: hash(takerKey), limit });
  }
  /**
   * Checks the limit and records the vouch in one transaction.
   * @param {object} q address, takerKey, limit and nowSec.
   * @returns {boolean} False if the address is at its limit.
   * @throws {Error} Database errors (the transaction is rolled back).
   */
  tryRecord({ address, takerKey, limit, nowSec }) {
    // node:sqlite is synchronous, so the check and the write run with no
    // other request in between.
    const a = hash(address);
    const t = hash(takerKey);
    this.db.exec("BEGIN IMMEDIATE");
    try {
      if (!decide({ takers: this.#takers(a, nowSec), takerHash: t, limit })) {
        this.db.exec("ROLLBACK");
        return false;
      }
      this.q.upsert.run(a, t, nowSec);
      this.db.exec("COMMIT");
      return true;
    } catch (err) {
      this.db.exec("ROLLBACK");
      throw err;
    }
  }
  /** @returns {number} Number of vouch rows (for tests and checks). */
  rowCount() {
    return Number(this.q.count.get().n);
  }
  /** Closes the database. */
  close() {
    this.db.close();
  }
}

/**
 * Loads node:sqlite (Node 22+) and opens a SqliteVouchStore.
 * @param {object} opts Same as the SqliteVouchStore constructor.
 * @returns {Promise<SqliteVouchStore>}
 * @throws {Error} When node:sqlite is not available or the database fails.
 */
export async function openSqliteVouchStore(opts) {
  if (!SqliteVouchStore.sqlite) SqliteVouchStore.sqlite = await import("node:sqlite");
  return new SqliteVouchStore(opts);
}
