// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// Remembers which taker keys each AU address vouched for in the last 24 hours,
// so one AU address cannot give the discount to more than N wallets a day.
// It also keeps the lasting links: an AU address and a taker key whose owner
// signed once. A linked pair is renewed without a new signature, with the
// balance checked each time, until the owner unlinks it.
//
// A link keeps the keyed hashes of up to MAX_DEVICE_TOKENS link tokens, one
// per device (browser or installed app) that signed for it, so signing on a
// new device does not cancel the others; the oldest token makes way when a
// further device signs.
//
// A link may also keep a restore entry, so a wallet restored from its
// recovery phrase on a new device gets its discount back without a new AU
// signature: the keyed hash of a restore id the app derives from the
// recovery phrase, and a box the app encrypted with another key from the
// phrase, holding the AU address. The relay cannot open the box; it hands it
// back, with a new device token, only to a caller with the same taker key
// and restore id.
//
// Privacy: only keyed hashes are stored (HMAC-SHA256 of the AU address and of
// the taker key, with a secret key kept in its own file, not in the database)
// with a time, and vouch rows older than the window are deleted. Nothing else
// about a request is kept. Without the key file, the database does not show
// whether a given AU address is in it.
//
// Older databases used a plain sha256 with a fixed prefix. Their rows are
// marked keyed = 0 when the database is first opened with this version and
// are still honoured: a legacy vouch counts until it leaves the 24-hour
// window, and a legacy link is rewritten with the keyed hash the first time
// it is used (renew, a new signature or unlink). dropLegacyLinks() removes
// the legacy links that were never used again; those owners sign once more.
import { createHash, createHmac, randomBytes } from "node:crypto";
import { chmodSync, existsSync, readFileSync, statSync, writeFileSync } from "node:fs";

const HASH_PREFIX = "autrade-vouch:";

/** Devices (link tokens) one linked pair keeps at once. */
export const MAX_DEVICE_TOKENS = 3;

/** Plain sha256 of a value with the fixed prefix, hex. Read only, for rows written by older versions. */
const legacyHash = (s) => createHash("sha256").update(`${HASH_PREFIX}${s}`).digest("hex");

/**
 * HMAC-SHA256 of a value with the fixed prefix, hex.
 * @param {Uint8Array} key 32-byte secret hash key.
 * @param {string} s Value (AU address or taker key).
 * @returns {string} 64 hex characters.
 */
const keyedHash = (key, s) => createHmac("sha256", key).update(`${HASH_PREFIX}${s}`).digest("hex");

/**
 * Loads the secret hash key from its file, or creates the file (mode 600,
 * 32 random bytes as hex) when it does not exist yet.
 * @param {string} path Key file path.
 * @returns {Buffer} The 32-byte key.
 * @throws {Error} When the file is readable by group or others (outside
 *   Windows), is not 64 hex characters, or cannot be read or written.
 * Security: the key is never printed. Losing it only means every owner signs
 * once more; copying it together with the database undoes the protection.
 */
export function loadOrCreateHashKey(path) {
  if (!existsSync(path)) {
    writeFileSync(path, randomBytes(32).toString("hex") + "\n", { mode: 0o600, flag: "wx" });
  }
  if (process.platform !== "win32" && (statSync(path).mode & 0o077) !== 0) {
    throw new Error(`Hash key file ${path} must not be readable by group or others (chmod 600).`);
  }
  const hex = readFileSync(path, "utf8").trim();
  if (!/^[0-9a-f]{64}$/.test(hex)) throw new Error(`Hash key file ${path} must hold 64 lower-case hex characters.`);
  return Buffer.from(hex, "hex");
}

/**
 * Checks a hash key given by the caller.
 * @param {Uint8Array|string} key 32 bytes, or 64 hex characters.
 * @returns {Buffer}
 * @throws {Error} When the key is not 32 bytes.
 */
function toKey(key) {
  const k = typeof key === "string" ? Buffer.from(key, "hex") : Buffer.from(key);
  if (k.length !== 32) throw new Error("The hash key must be 32 bytes.");
  return k;
}

/**
 * A taker the address already vouched for may renew; a new one only below the limit.
 * @param {object} q takers (set or map of taker hashes seen in the window),
 *   takerHashes (every hash the taker may be stored under) and limit.
 * @returns {boolean}
 */
function decide({ takers, takerHashes, limit }) {
  return takerHashes.some((h) => takers.has(h)) || takers.size < limit;
}

/** In-memory store, for tests and one-off runs. Forgets everything on restart. */
export class MemoryVouchStore {
  /**
   * @param {object} [opts] windowSec: length of the daily window (default
   *   86400); hashKey: 32-byte key (default a random key for this run).
   */
  constructor({ windowSec = 86400, hashKey = randomBytes(32) } = {}) {
    this.windowSec = windowSec;
    this.key = toKey(hashKey);
    this.rows = new Map(); // addrHash -> Map(takerHash -> lastSec)
    this.links = new Map(); // `${addrHash}:${takerHash}` -> { addrHash, linkedAt, tokens: [{ h, at }] newest first, restore: { h, box } | null }
  }
  /** Keyed hash of a value with this store's key. */
  #h(s) {
    return keyedHash(this.key, s);
  }
  /**
   * @param {object} pair address and takerKey.
   * @returns {boolean} True when the pair is linked.
   */
  hasLink({ address, takerKey }) {
    return this.links.has(`${this.#h(address)}:${this.#h(takerKey)}`);
  }
  /**
   * Links an address to a taker key, or adds a device's token to the link.
   * The link keeps the newest MAX_DEVICE_TOKENS tokens.
   * @param {object} pair address, takerKey, nowSec and token (the link
   *   token the app keeps; only its keyed hash is stored).
   */
  addLink({ address, takerKey, nowSec = Math.floor(Date.now() / 1000), token = null }) {
    const k = `${this.#h(address)}:${this.#h(takerKey)}`;
    const old = this.links.get(k);
    let tokens = old ? old.tokens : [];
    if (token) {
      const h = this.#h(`token:${token}`);
      tokens = [{ h, at: nowSec }, ...tokens.filter((t) => t.h !== h)].slice(0, MAX_DEVICE_TOKENS);
    }
    this.links.set(k, { addrHash: this.#h(address), linkedAt: old ? old.linkedAt : nowSec, tokens, restore: old?.restore ?? null });
  }
  /**
   * Stores (or replaces) the restore entry of a link that exists.
   * @param {object} q address, takerKey, restoreId and box.
   * @returns {boolean} False when the pair is not linked.
   */
  putRestore({ address, takerKey, restoreId, box }) {
    const rec = this.links.get(`${this.#h(address)}:${this.#h(takerKey)}`);
    if (!rec) return false;
    rec.restore = { h: this.#h(`restore:${restoreId}`), box };
    return true;
  }
  /**
   * Gives a new device token to each link of this taker key whose restore
   * id matches, and returns their boxes. At most MAX_DEVICE_TOKENS tokens
   * stay per link, as with a signature.
   * @param {object} q takerKey, restoreId, newToken (function giving a fresh
   *   token) and nowSec.
   * @returns {{box: string, token: string}[]}
   */
  restoreLinks({ takerKey, restoreId, newToken, nowSec = Math.floor(Date.now() / 1000) }) {
    const th = this.#h(takerKey);
    const rh = this.#h(`restore:${restoreId}`);
    const out = [];
    for (const [k, rec] of this.links) {
      if (!k.endsWith(`:${th}`) || !rec.restore || rec.restore.h !== rh) continue;
      const token = newToken();
      const h = this.#h(`token:${token}`);
      rec.tokens = [{ h, at: nowSec }, ...rec.tokens].slice(0, MAX_DEVICE_TOKENS);
      out.push({ box: rec.restore.box, token });
    }
    return out;
  }
  /**
   * @param {object} q address, takerKey and token.
   * @returns {"ok"|"no_token"|"bad_token"|"not_linked"} How the token matches
   *   the link: no_token means the link was made before tokens existed.
   */
  checkToken({ address, takerKey, token }) {
    const rec = this.links.get(`${this.#h(address)}:${this.#h(takerKey)}`);
    if (!rec) return "not_linked";
    if (!rec.tokens.length) return "no_token";
    if (typeof token !== "string") return "bad_token";
    const h = this.#h(`token:${token}`);
    return rec.tokens.some((t) => t.h === h) ? "ok" : "bad_token";
  }
  /**
   * @param {object} pair address and takerKey.
   * @returns {number} Device tokens the link keeps (for tests and checks).
   */
  tokenCount({ address, takerKey }) {
    return this.links.get(`${this.#h(address)}:${this.#h(takerKey)}`)?.tokens.length ?? 0;
  }
  /**
   * Forgets one device's token of a link (the device signed again and got
   * a new one). The link itself stays.
   * @param {object} q address, takerKey and token.
   * @returns {boolean} True when the token was found and removed.
   */
  dropToken({ address, takerKey, token }) {
    const rec = this.links.get(`${this.#h(address)}:${this.#h(takerKey)}`);
    if (!rec || typeof token !== "string") return false;
    const h = this.#h(`token:${token}`);
    const before = rec.tokens.length;
    rec.tokens = rec.tokens.filter((t) => t.h !== h);
    return rec.tokens.length < before;
  }
  /**
   * Keeps the newest `keep` links of an address and removes the rest.
   * @param {object} q address and keep.
   * @returns {number} Links removed.
   */
  trimLinks({ address, keep }) {
    const ah = this.#h(address);
    const mine = [...this.links.entries()].filter(([, v]) => v.addrHash === ah).sort((a, b) => b[1].linkedAt - a[1].linkedAt);
    let removed = 0;
    for (const [k] of mine.slice(keep)) { this.links.delete(k); removed++; }
    return removed;
  }
  /**
   * Removes a link.
   * @param {object} pair address and takerKey.
   * @returns {boolean} True when a link was removed.
   */
  removeLink({ address, takerKey }) {
    return this.links.delete(`${this.#h(address)}:${this.#h(takerKey)}`);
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
    return decide({ takers: this.#takers(this.#h(address), nowSec), takerHashes: [this.#h(takerKey)], limit });
  }
  /**
   * Checks the limit and records in one step. False if the address is at its limit.
   * @param {object} q address, takerKey, limit and nowSec.
   * @returns {boolean}
   */
  tryRecord({ address, takerKey, limit, nowSec }) {
    const a = this.#h(address);
    const t = this.#h(takerKey);
    const m = this.#takers(a, nowSec);
    if (!decide({ takers: m, takerHashes: [t], limit })) return false;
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
   * Rows from an older database are marked as legacy (see the note at the
   * top). Use openSqliteVouchStore, which loads node:sqlite and the hash key.
   * @param {object} opts path (file or ":memory:"), hashKey (32 bytes or 64
   *   hex; required for a file, random for ":memory:") and windowSec
   *   (default 86400).
   * @throws {Error} When path or hashKey is missing or the database cannot be opened.
   */
  constructor({ path, hashKey = null, windowSec = 86400 }) {
    if (!path) throw new Error("A database path is required.");
    if (!hashKey && path !== ":memory:") throw new Error("A hash key is required (see openSqliteVouchStore).");
    this.key = toKey(hashKey || randomBytes(32));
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
        keyed      INTEGER NOT NULL DEFAULT 1,
        PRIMARY KEY (addr_hash, taker_hash)
      ) WITHOUT ROWID;
      CREATE INDEX IF NOT EXISTS vouches_last_at ON vouches (last_at);
      CREATE TABLE IF NOT EXISTS links (
        addr_hash  TEXT NOT NULL,
        taker_hash TEXT NOT NULL,
        linked_at  INTEGER NOT NULL,
        keyed      INTEGER NOT NULL DEFAULT 1,
        PRIMARY KEY (addr_hash, taker_hash)
      ) WITHOUT ROWID;
    `);
    // A database from an older version has no keyed column: its rows are
    // plain sha256 hashes, so they get keyed = 0.
    for (const table of ["vouches", "links"]) {
      const cols = this.db.prepare(`PRAGMA table_info(${table})`).all().map((c) => c.name);
      if (!cols.includes("keyed")) this.db.exec(`ALTER TABLE ${table} ADD COLUMN keyed INTEGER NOT NULL DEFAULT 0`);
    }
    // Added later: the keyed hash of the link token the app keeps. Links made
    // before have none (NULL) until the next signature or renewal sets one.
    const linkCols = this.db.prepare("PRAGMA table_info(links)").all().map((c) => c.name);
    if (!linkCols.includes("token_hash")) this.db.exec("ALTER TABLE links ADD COLUMN token_hash TEXT");
    // Added later still: one token per device, up to MAX_DEVICE_TOKENS. The
    // links.token_hash column keeps the newest one, so an older version of
    // the relay still works with this database. A token from before moves
    // here when the database is opened.
    this.db.exec(`
      CREATE TABLE IF NOT EXISTS link_tokens (
        addr_hash  TEXT NOT NULL,
        taker_hash TEXT NOT NULL,
        token_hash TEXT NOT NULL,
        added_at   INTEGER NOT NULL,
        UNIQUE (addr_hash, taker_hash, token_hash)
      );
      CREATE INDEX IF NOT EXISTS link_tokens_pair ON link_tokens (addr_hash, taker_hash);
      CREATE TABLE IF NOT EXISTS link_restore (
        addr_hash    TEXT NOT NULL,
        taker_hash   TEXT NOT NULL,
        restore_hash TEXT NOT NULL,
        box          TEXT NOT NULL,
        updated_at   INTEGER NOT NULL,
        PRIMARY KEY (addr_hash, taker_hash)
      ) WITHOUT ROWID;
      CREATE INDEX IF NOT EXISTS link_restore_find ON link_restore (taker_hash, restore_hash);
      INSERT OR IGNORE INTO link_tokens (addr_hash, taker_hash, token_hash, added_at)
        SELECT addr_hash, taker_hash, token_hash, linked_at FROM links WHERE keyed = 1 AND token_hash IS NOT NULL;
    `);
    this.q = {
      prune: this.db.prepare("DELETE FROM vouches WHERE last_at <= ?"),
      takers: this.db.prepare("SELECT taker_hash FROM vouches WHERE addr_hash IN (?, ?) AND last_at > ?"),
      upsert: this.db.prepare("INSERT INTO vouches (addr_hash, taker_hash, last_at, keyed) VALUES (?, ?, ?, 1) ON CONFLICT (addr_hash, taker_hash) DO UPDATE SET last_at = excluded.last_at, keyed = 1"),
      dropLegacyVouch: this.db.prepare("DELETE FROM vouches WHERE addr_hash = ? AND taker_hash = ? AND keyed = 0"),
      count: this.db.prepare("SELECT COUNT(*) AS n FROM vouches"),
      hasLink: this.db.prepare("SELECT 1 AS x FROM links WHERE addr_hash = ? AND taker_hash = ? AND keyed = 1"),
      legacyLink: this.db.prepare("SELECT linked_at FROM links WHERE addr_hash = ? AND taker_hash = ? AND keyed = 0"),
      addLink: this.db.prepare("INSERT INTO links (addr_hash, taker_hash, linked_at, keyed) VALUES (?, ?, ?, 1) ON CONFLICT (addr_hash, taker_hash) DO NOTHING"),
      removeLink: this.db.prepare("DELETE FROM links WHERE addr_hash = ? AND taker_hash = ? AND keyed = 1"),
      dropLegacyLink: this.db.prepare("DELETE FROM links WHERE addr_hash = ? AND taker_hash = ? AND keyed = 0"),
      legacyCount: this.db.prepare("SELECT (SELECT COUNT(*) FROM vouches WHERE keyed = 0) AS v, (SELECT COUNT(*) FROM links WHERE keyed = 0) AS l"),
      dropAllLegacyLinks: this.db.prepare("DELETE FROM links WHERE keyed = 0"),
      setToken: this.db.prepare("UPDATE links SET token_hash = ? WHERE addr_hash = ? AND taker_hash = ? AND keyed = 1"),
      getToken: this.db.prepare("SELECT token_hash FROM links WHERE addr_hash = ? AND taker_hash = ? AND keyed = 1"),
      linksOf: this.db.prepare("SELECT taker_hash FROM links WHERE addr_hash = ? AND keyed = 1 ORDER BY linked_at DESC, taker_hash"),
      dropLink: this.db.prepare("DELETE FROM links WHERE addr_hash = ? AND taker_hash = ? AND keyed = 1"),
      addToken: this.db.prepare("INSERT INTO link_tokens (addr_hash, taker_hash, token_hash, added_at) VALUES (?, ?, ?, ?) ON CONFLICT (addr_hash, taker_hash, token_hash) DO UPDATE SET added_at = excluded.added_at"),
      tokensOf: this.db.prepare("SELECT rowid AS id, token_hash FROM link_tokens WHERE addr_hash = ? AND taker_hash = ? ORDER BY added_at DESC, rowid DESC"),
      dropToken: this.db.prepare("DELETE FROM link_tokens WHERE rowid = ?"),
      dropTokens: this.db.prepare("DELETE FROM link_tokens WHERE addr_hash = ? AND taker_hash = ?"),
      dropTokenOf: this.db.prepare("DELETE FROM link_tokens WHERE addr_hash = ? AND taker_hash = ? AND token_hash = ?"),
      putRestore: this.db.prepare("INSERT INTO link_restore (addr_hash, taker_hash, restore_hash, box, updated_at) VALUES (?, ?, ?, ?, ?) ON CONFLICT (addr_hash, taker_hash) DO UPDATE SET restore_hash = excluded.restore_hash, box = excluded.box, updated_at = excluded.updated_at"),
      findRestore: this.db.prepare("SELECT r.addr_hash AS addr_hash, r.box AS box FROM link_restore r JOIN links l ON l.addr_hash = r.addr_hash AND l.taker_hash = r.taker_hash AND l.keyed = 1 WHERE r.taker_hash = ? AND r.restore_hash = ? ORDER BY l.linked_at DESC"),
      dropRestore: this.db.prepare("DELETE FROM link_restore WHERE addr_hash = ? AND taker_hash = ?")
    };
  }
  /** Keyed hash of a value with this store's key. */
  #h(s) {
    return keyedHash(this.key, s);
  }
  /**
   * Moves a legacy link of this pair to the keyed hash, if there is one.
   * @param {string} address
   * @param {string} takerKey
   * @returns {boolean} True when a legacy link was found and moved.
   */
  #migrateLink(address, takerKey) {
    const la = legacyHash(address);
    const lt = legacyHash(takerKey);
    const row = this.q.legacyLink.get(la, lt);
    if (!row) return false;
    this.db.exec("BEGIN IMMEDIATE");
    try {
      this.q.addLink.run(this.#h(address), this.#h(takerKey), Number(row.linked_at));
      this.q.dropLegacyLink.run(la, lt);
      this.db.exec("COMMIT");
    } catch (err) {
      this.db.exec("ROLLBACK");
      throw err;
    }
    return true;
  }
  /**
   * @param {object} pair address and takerKey.
   * @returns {boolean} True when the pair is linked. A legacy link is moved
   *   to the keyed hash on the way.
   */
  hasLink({ address, takerKey }) {
    if (this.q.hasLink.get(this.#h(address), this.#h(takerKey)) !== undefined) return true;
    return this.#migrateLink(address, takerKey);
  }
  /**
   * Links an address to a taker key; does nothing if already linked. Removes
   * a legacy link of the same pair.
   * @param {object} pair address, takerKey and nowSec (defaults to now).
   */
  addLink({ address, takerKey, nowSec = Math.floor(Date.now() / 1000), token = null }) {
    const a = this.#h(address);
    const t = this.#h(takerKey);
    this.db.exec("BEGIN IMMEDIATE");
    try {
      this.q.addLink.run(a, t, nowSec);
      this.q.dropLegacyLink.run(legacyHash(address), legacyHash(takerKey));
      if (token) {
        const th = this.#h(`token:${token}`);
        // The newest token also goes in links.token_hash, for an older relay.
        this.q.setToken.run(th, a, t);
        this.q.addToken.run(a, t, th, nowSec);
        for (const r of this.q.tokensOf.all(a, t).slice(MAX_DEVICE_TOKENS)) this.q.dropToken.run(r.id);
      }
      this.db.exec("COMMIT");
    } catch (err) {
      this.db.exec("ROLLBACK");
      throw err;
    }
  }
  /**
   * @param {object} q address, takerKey and token.
   * @returns {"ok"|"no_token"|"bad_token"|"not_linked"} How the token matches
   *   the link: no_token means the link was made before tokens existed.
   */
  checkToken({ address, takerKey, token }) {
    if (!this.hasLink({ address, takerKey })) return "not_linked";
    const rows = this.q.tokensOf.all(this.#h(address), this.#h(takerKey));
    if (!rows.length) {
      // A token written by an older relay version after this one last ran.
      const row = this.q.getToken.get(this.#h(address), this.#h(takerKey));
      if (!row || !row.token_hash) return "no_token";
      rows.push({ token_hash: row.token_hash });
    }
    if (typeof token !== "string") return "bad_token";
    const h = this.#h(`token:${token}`);
    return rows.some((r) => r.token_hash === h) ? "ok" : "bad_token";
  }
  /**
   * @param {object} pair address and takerKey.
   * @returns {number} Device tokens the link keeps (for tests and checks).
   */
  tokenCount({ address, takerKey }) {
    return this.q.tokensOf.all(this.#h(address), this.#h(takerKey)).length;
  }
  /**
   * Forgets one device's token of a link (the device signed again and got
   * a new one). The link itself stays.
   * @param {object} q address, takerKey and token.
   * @returns {boolean} True when the token was found and removed.
   */
  dropToken({ address, takerKey, token }) {
    if (typeof token !== "string") return false;
    return Number(this.q.dropTokenOf.run(this.#h(address), this.#h(takerKey), this.#h(`token:${token}`)).changes) > 0;
  }
  /**
   * Stores (or replaces) the restore entry of a link that exists.
   * @param {object} q address, takerKey, restoreId and box.
   * @returns {boolean} False when the pair is not linked.
   */
  putRestore({ address, takerKey, restoreId, box, nowSec = Math.floor(Date.now() / 1000) }) {
    if (!this.hasLink({ address, takerKey })) return false;
    this.q.putRestore.run(this.#h(address), this.#h(takerKey), this.#h(`restore:${restoreId}`), box, nowSec);
    return true;
  }
  /**
   * Gives a new device token to each link of this taker key whose restore
   * id matches, and returns their boxes. At most MAX_DEVICE_TOKENS tokens
   * stay per link, as with a signature.
   * @param {object} q takerKey, restoreId, newToken (function giving a fresh
   *   token) and nowSec.
   * @returns {{box: string, token: string}[]}
   */
  restoreLinks({ takerKey, restoreId, newToken, nowSec = Math.floor(Date.now() / 1000) }) {
    const th = this.#h(takerKey);
    const out = [];
    this.db.exec("BEGIN IMMEDIATE");
    try {
      for (const r of this.q.findRestore.all(th, this.#h(`restore:${restoreId}`))) {
        const token = newToken();
        const tokh = this.#h(`token:${token}`);
        this.q.setToken.run(tokh, r.addr_hash, th);
        this.q.addToken.run(r.addr_hash, th, tokh, nowSec);
        for (const t of this.q.tokensOf.all(r.addr_hash, th).slice(MAX_DEVICE_TOKENS)) this.q.dropToken.run(t.id);
        out.push({ box: r.box, token });
      }
      this.db.exec("COMMIT");
    } catch (err) {
      this.db.exec("ROLLBACK");
      throw err;
    }
    return out;
  }
  /**
   * Keeps the newest `keep` links of an address and removes the rest.
   * @param {object} q address and keep.
   * @returns {number} Links removed.
   */
  trimLinks({ address, keep }) {
    const ah = this.#h(address);
    const rows = this.q.linksOf.all(ah);
    let removed = 0;
    for (const r of rows.slice(keep)) {
      removed += Number(this.q.dropLink.run(ah, r.taker_hash).changes);
      this.q.dropTokens.run(ah, r.taker_hash);
      this.q.dropRestore.run(ah, r.taker_hash);
    }
    return removed;
  }
  /**
   * Removes a link, keyed or legacy.
   * @param {object} pair address and takerKey.
   * @returns {boolean} True when a row was deleted.
   */
  removeLink({ address, takerKey }) {
    const keyed = Number(this.q.removeLink.run(this.#h(address), this.#h(takerKey)).changes);
    this.q.dropTokens.run(this.#h(address), this.#h(takerKey));
    this.q.dropRestore.run(this.#h(address), this.#h(takerKey));
    const legacy = Number(this.q.dropLegacyLink.run(legacyHash(address), legacyHash(takerKey)).changes);
    return keyed + legacy > 0;
  }
  /**
   * Deletes vouches older than the window, then lists this address's takers,
   * keyed and legacy rows together.
   * @param {string} address AU address.
   * @param {number} nowSec Current unix time.
   * @returns {Set<string>} Taker hashes.
   */
  #takers(address, nowSec) {
    const cutoff = nowSec - this.windowSec;
    this.q.prune.run(cutoff);
    return new Set(this.q.takers.all(this.#h(address), legacyHash(address), cutoff).map((r) => r.taker_hash));
  }
  /**
   * Tells whether a vouch would stay under the limit, without recording it.
   * @param {object} q address, takerKey, limit and nowSec.
   * @returns {boolean}
   */
  wouldAllow({ address, takerKey, limit, nowSec }) {
    return decide({ takers: this.#takers(address, nowSec), takerHashes: [this.#h(takerKey), legacyHash(takerKey)], limit });
  }
  /**
   * Checks the limit and records the vouch in one transaction. A legacy row
   * for the same pair is replaced by the keyed one.
   * @param {object} q address, takerKey, limit and nowSec.
   * @returns {boolean} False if the address is at its limit.
   * @throws {Error} Database errors (the transaction is rolled back).
   */
  tryRecord({ address, takerKey, limit, nowSec }) {
    // node:sqlite is synchronous, so the check and the write run with no
    // other request in between.
    this.db.exec("BEGIN IMMEDIATE");
    try {
      if (!decide({ takers: this.#takers(address, nowSec), takerHashes: [this.#h(takerKey), legacyHash(takerKey)], limit })) {
        this.db.exec("ROLLBACK");
        return false;
      }
      this.q.upsert.run(this.#h(address), this.#h(takerKey), nowSec);
      this.q.dropLegacyVouch.run(legacyHash(address), legacyHash(takerKey));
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
  /** @returns {{vouches: number, links: number}} Rows still in the old, unkeyed form. */
  legacyCounts() {
    const r = this.q.legacyCount.get();
    return { vouches: Number(r.v), links: Number(r.l) };
  }
  /**
   * Deletes every link still in the old, unkeyed form. Their owners sign once
   * more to link again.
   * @returns {number} Links deleted.
   */
  dropLegacyLinks() {
    return Number(this.q.dropAllLegacyLinks.run().changes);
  }
  /** Closes the database. */
  close() {
    this.db.close();
  }
}

/**
 * Loads node:sqlite (Node 22+) and the hash key, and opens a SqliteVouchStore.
 * @param {object} opts path (file or ":memory:"), hashKey (optional 32 bytes),
 *   hashKeyPath (key file; default the database path plus ".hashkey", made
 *   on first use) and windowSec.
 * @returns {Promise<SqliteVouchStore>}
 * @throws {Error} When node:sqlite is not available, or the key file or the
 *   database cannot be used.
 */
export async function openSqliteVouchStore(opts) {
  if (!SqliteVouchStore.sqlite) SqliteVouchStore.sqlite = await import("node:sqlite");
  let hashKey = opts.hashKey ?? null;
  if (!hashKey && opts.path && opts.path !== ":memory:") hashKey = loadOrCreateHashKey(opts.hashKeyPath || `${opts.path}.hashkey`);
  return new SqliteVouchStore({ ...opts, hashKey });
}
