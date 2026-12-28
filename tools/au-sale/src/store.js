// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// The sale's records, in one SQLite file (Node's built-in node:sqlite).
// Kept: orders (AU address, BTC deposit address, payments with the paying
// BTC addresses, AU txid, times), for the once-per-AU-address rule and for
// the books. The used_payers table is from an earlier rule (once per paying
// BTC address, removed Dec 24) and is no longer written. No IP address is
// stored.
import { DatabaseSync } from "node:sqlite";
import { chmodSync, existsSync } from "node:fs";

export const STATES = Object.freeze({
  awaiting: "awaiting_payment", // order made, nothing seen yet
  seen: "payment_seen",         // payment in the mempool or with too few confirmations
  paid: "paid",                 // confirmed; AU will be sent (or waits for stock)
  sending: "sending",           // the send call started; never retried by itself
  delivered: "delivered",       // AU sent; au_txid set
  expired: "expired",           // nothing paid in time
  review: "needs_review"        // a person has to look (reason in review_reason)
});

/** SQLite store for sale orders and used payer addresses. */
export class SaleStore {
  /**
   * Opens or creates the database (mode 600 when new, where the system allows).
   * @param {string} [path] File path, or ":memory:" (default) for tests.
   * @throws {Error} When the database cannot be opened.
   */
  constructor(path = ":memory:") {
    const fresh = path !== ":memory:" && !existsSync(path);
    this.db = new DatabaseSync(path);
    if (fresh) { try { chmodSync(path, 0o600); } catch { /* Windows */ } }
    this.db.exec(`
      PRAGMA journal_mode = WAL;
      PRAGMA secure_delete = ON;
      CREATE TABLE IF NOT EXISTS meta (k TEXT PRIMARY KEY, v TEXT NOT NULL);
      CREATE TABLE IF NOT EXISTS orders (
        id TEXT PRIMARY KEY,
        au_address TEXT NOT NULL,
        btc_index INTEGER NOT NULL UNIQUE,
        btc_address TEXT NOT NULL UNIQUE,
        btc_script_hash TEXT NOT NULL,
        price_sats INTEGER NOT NULL,
        au_amount TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        expires_at INTEGER NOT NULL,
        state TEXT NOT NULL,
        first_seen_at INTEGER,
        paid_sats INTEGER NOT NULL DEFAULT 0,
        pay_txids TEXT NOT NULL DEFAULT '[]',
        payer_addresses TEXT NOT NULL DEFAULT '[]',
        au_txid TEXT,
        delivered_at INTEGER,
        review_reason TEXT,
        updated_at INTEGER NOT NULL
      );
      CREATE INDEX IF NOT EXISTS orders_au ON orders(au_address);
      CREATE INDEX IF NOT EXISTS orders_state ON orders(state);
      CREATE TABLE IF NOT EXISTS used_payers (address TEXT PRIMARY KEY, order_id TEXT NOT NULL, at INTEGER NOT NULL);
    `);
    // Added later: the BTC block height known when the order was made. Only
    // payments confirmed above it count, so a deposit address that was paid
    // before (for example after a restore from an older backup) never counts
    // an old payment for a new order.
    const cols = this.db.prepare("PRAGMA table_info(orders)").all().map((c) => c.name);
    if (!cols.includes("btc_tip_at_create")) this.db.exec("ALTER TABLE orders ADD COLUMN btc_tip_at_create INTEGER");
  }

  /**
   * Runs fn inside one transaction (BEGIN IMMEDIATE ... COMMIT).
   * @param {function(): T} fn Work to run; must be synchronous.
   * @returns {T} fn's result.
   * @throws Whatever fn throws, after a rollback.
   * @template T
   */
  tx(fn) {
    this.db.exec("BEGIN IMMEDIATE");
    try { const r = fn(); this.db.exec("COMMIT"); return r; } catch (e) { this.db.exec("ROLLBACK"); throw e; }
  }

  /**
   * Takes the next unused BTC address index and moves the counter on.
   * Call inside tx() so two orders never get the same index.
   * @returns {number}
   */
  nextIndex() {
    const n = this.peekIndex();
    this.db.prepare("INSERT INTO meta(k, v) VALUES('next_btc_index', ?) ON CONFLICT(k) DO UPDATE SET v = excluded.v").run(String(n + 1));
    return n;
  }

  /** @returns {number} The BTC address index the next order would take. */
  peekIndex() {
    const row = this.db.prepare("SELECT v FROM meta WHERE k = 'next_btc_index'").get();
    const n = row ? Number(row.v) : 0;
    const max = this.db.prepare("SELECT MAX(btc_index) AS m FROM orders").get().m;
    return max == null ? n : Math.max(n, Number(max) + 1);
  }

  /**
   * Moves the counter so the next order takes index n or later. Used to skip
   * deposit addresses that already have BTC history.
   * @param {number} n
   */
  skipToIndex(n) {
    this.db.prepare("INSERT INTO meta(k, v) VALUES('next_btc_index', ?) ON CONFLICT(k) DO UPDATE SET v = MAX(CAST(v AS INTEGER), CAST(excluded.v AS INTEGER))").run(String(n));
  }

  /**
   * Adds a new order in the awaiting_payment state.
   * @param {object} o id, auAddress, btcIndex, btcAddress, scriptHash,
   *   priceSats, auAmount, createdAt, expiresAt and btcTipAtCreate.
   * @throws {Error} On a duplicate id, index or BTC address.
   */
  insert(o) {
    this.db.prepare(`INSERT INTO orders(id, au_address, btc_index, btc_address, btc_script_hash, price_sats, au_amount, created_at, expires_at, state, updated_at, btc_tip_at_create)
      VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`).run(o.id, o.auAddress, o.btcIndex, o.btcAddress, o.scriptHash, o.priceSats, o.auAmount, o.createdAt, o.expiresAt, STATES.awaiting, o.createdAt, o.btcTipAtCreate ?? null);
  }

  /** @param {string} id Order id. @returns {object|null} The order, or null. */
  get(id) { return this.#row(this.db.prepare("SELECT * FROM orders WHERE id = ?").get(id)); }

  /** @param {string} addr AU address. @returns {object[]} Its orders, oldest first. */
  byAuAddress(addr) { return this.db.prepare("SELECT * FROM orders WHERE au_address = ? ORDER BY created_at").all(addr).map((r) => this.#row(r)); }

  /** @param {string[]} states Order states. @returns {object[]} Orders in them, oldest first. */
  inStates(states) {
    const q = `SELECT * FROM orders WHERE state IN (${states.map(() => "?").join(",")}) ORDER BY created_at`;
    return this.db.prepare(q).all(...states).map((r) => this.#row(r));
  }

  /**
   * Orders that hold a deposit slot: unpaid ones until their hour is over
   * (they may still be paid late, but no longer block new orders) and ones
   * with a payment seen. Without now, every awaiting order counts.
   * @param {number} [now] Unix seconds.
   * @returns {number}
   */
  countOpen(now = null) {
    if (now == null) return Number(this.db.prepare("SELECT COUNT(*) AS n FROM orders WHERE state IN (?, ?)").get(STATES.awaiting, STATES.seen).n);
    return Number(this.db.prepare("SELECT COUNT(*) AS n FROM orders WHERE (state = ? AND expires_at > ?) OR state = ?").get(STATES.awaiting, now, STATES.seen).n);
  }

  /**
   * @param {number} t Unix seconds.
   * @returns {number} Orders delivered or being sent, updated at or after t.
   */
  countDeliveredSince(t) { return Number(this.db.prepare("SELECT COUNT(*) AS n FROM orders WHERE state IN (?, ?) AND updated_at >= ?").get(STATES.delivered, STATES.sending, t).n); }

  /**
   * @param {string} address BTC address.
   * @returns {{order_id: string}|null} The delivered order this address already paid for.
   */
  usedPayer(address) { return this.db.prepare("SELECT order_id FROM used_payers WHERE address = ?").get(address) || null; }

  /**
   * Changes some fields of an order and sets updated_at.
   * @param {string} id Order id.
   * @param {object} fields Any of state, firstSeenAt, paidSats, payTxids,
   *   payerAddresses, auTxid, deliveredAt, reviewReason. Arrays are stored as JSON.
   * @param {number} now Unix seconds.
   * @throws {Error} For an unknown field.
   */
  update(id, fields, now) {
    const cols = { state: "state", firstSeenAt: "first_seen_at", paidSats: "paid_sats", payTxids: "pay_txids", payerAddresses: "payer_addresses", auTxid: "au_txid", deliveredAt: "delivered_at", reviewReason: "review_reason" };
    const sets = [];
    const vals = [];
    for (const [k, v] of Object.entries(fields)) {
      if (!cols[k]) throw new Error(`unknown field ${k}`);
      sets.push(`${cols[k]} = ?`);
      vals.push(Array.isArray(v) ? JSON.stringify(v) : typeof v === "bigint" ? Number(v) : v);
    }
    sets.push("updated_at = ?");
    vals.push(now);
    this.db.prepare(`UPDATE orders SET ${sets.join(", ")} WHERE id = ?`).run(...vals, id);
  }

  /**
   * Records BTC payer addresses as used, so they cannot buy again.
   * @param {string[]} addresses
   * @param {string} orderId
   * @param {number} now Unix seconds.
   */
  markPayersUsed(addresses, orderId, now) {
    const st = this.db.prepare("INSERT OR IGNORE INTO used_payers(address, order_id, at) VALUES(?, ?, ?)");
    for (const a of addresses) st.run(a, orderId, now);
  }

  /** @returns {object[]} Every order, oldest first (for export and review). */
  all() { return this.db.prepare("SELECT * FROM orders ORDER BY created_at").all().map((r) => this.#row(r)); }

  /**
   * Deletes finished orders (delivered, or expired) whose last change is
   * before cutoff, and old rows of the earlier used_payers rule. Orders that
   * are still open or wait for a person (needs_review, sending, paid) are
   * kept. The BTC address counter is kept, so a deposit address is never
   * given out again. secure_delete overwrites the deleted rows.
   * @param {number} cutoff Unix seconds.
   * @returns {number} How many orders were deleted.
   */
  deleteFinishedBefore(cutoff) {
    return this.tx(() => {
      // Keep the counter past every index used so far, before the rows go.
      const max = this.db.prepare("SELECT MAX(btc_index) AS m FROM orders").get().m;
      if (max != null) this.skipToIndex(Number(max) + 1);
      const n = this.db.prepare("DELETE FROM orders WHERE state IN (?, ?) AND updated_at < ?").run(STATES.delivered, STATES.expired, cutoff).changes;
      this.db.prepare("DELETE FROM used_payers WHERE at < ?").run(cutoff);
      return Number(n);
    });
  }

  /** Database row -> order object with camelCase fields; null stays null. */
  #row(r) {
    if (!r) return null;
    return {
      id: r.id, auAddress: r.au_address, btcIndex: Number(r.btc_index), btcAddress: r.btc_address, scriptHash: r.btc_script_hash,
      priceSats: Number(r.price_sats), auAmount: r.au_amount, createdAt: Number(r.created_at), expiresAt: Number(r.expires_at),
      state: r.state, firstSeenAt: r.first_seen_at == null ? null : Number(r.first_seen_at), paidSats: Number(r.paid_sats),
      payTxids: JSON.parse(r.pay_txids), payerAddresses: JSON.parse(r.payer_addresses), auTxid: r.au_txid,
      deliveredAt: r.delivered_at == null ? null : Number(r.delivered_at), reviewReason: r.review_reason, updatedAt: Number(r.updated_at),
      btcTipAtCreate: r.btc_tip_at_create == null ? null : Number(r.btc_tip_at_create)
    };
  }

  /** Closes the database. */
  close() { this.db.close(); }
}
