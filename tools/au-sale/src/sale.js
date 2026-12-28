// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// The one-time AU sale, without HTTP. server.js wraps it.
//
// Flow: a user names an AU address and gets a fresh BTC address of ours.
// When 0.001 BTC to that address has enough confirmations, 0.001 AU is sent
// to the AU address from a small hot wallet. Once per AU address, at most
// maxDeliveriesPerDay a day. The buyer carries the timing risk, never us: AU
// goes out only after the BTC is confirmed. Nothing is refunded by this
// code; any payment that does not fit the rules waits for a person.
import { randomBytes } from "node:crypto";
import { base58checkDecode, electrumScriptHash, parseExtendedPublicKey, receiveAddress } from "./btc-watch.js";
import { paymentsTo } from "./electrum.js";
import { ExactAmount, RpcError } from "./au-wallet-rpc.js";
import { STATES } from "./store.js";

export const DEFAULTS = Object.freeze({
  saleOpen: false,          // orders are refused until this is turned on
  sendMode: "off",          // off | dry_run | live
  btcNetwork: "main",       // main | test | regtest
  auChain: "main",          // the hot wallet's node must report this chain
  priceSats: 100000,        // 0.001 BTC
  auAmount: "0.001",
  auFeeReserve: "0.0005",   // kept in the hot wallet for network fees
  btcConfirmations: 2,
  orderTtlSec: 3600,        // the user has an hour to pay
  lateGraceSec: 1800,       // a payment first seen up to 30 minutes late still counts
  unconfirmedMaxSec: 86400, // a payment still unconfirmed after a day goes to review
  lateWatchSec: 604800,     // expired orders are still watched for a week, so a late payment reaches a person
  lateCheckEverySec: 600,   // and checked every 10 minutes, to spare the BTC backend
  recordKeepSec: 220903200, // sale records are kept 7 years (7 x 365.25 days), then deleted
  recordCheckEverySec: 86400, // checked once a day
  maxOpenOrders: 200,
  maxDeliveriesPerDay: 50,
  auP2pkhVersion: 0x00
});

const OPEN = [STATES.awaiting, STATES.seen];
const CLAIMED = [STATES.paid, STATES.sending, STATES.delivered, STATES.review];

/** Error with a fixed code and HTTP status, sent back to the buyer as is. */
export class SaleError extends Error {
  /**
   * @param {string} code Fixed error code (also the message).
   * @param {number} [status] HTTP status (default 400).
   */
  constructor(code, status = 400) { super(code); this.code = code; this.status = status; }
}

/** AU or BTC decimal string -> base units (8 decimals) as a BigInt. */
const toBase = (dec) => {
  const [i, f = ""] = String(dec).split(".");
  return BigInt(i) * 100000000n + BigInt((f + "00000000").slice(0, 8));
};
/** Base units -> decimal text with 8 decimals, such as "0.00100000". */
const btcText = (sats) => {
  const s = String(sats).padStart(9, "0");
  return `${s.slice(0, -8)}.${s.slice(-8)}`;
};

/**
 * Checks that an address is a valid AU P2PKH address (base58check, version byte).
 * @param {string} address
 * @param {number} [version] Version byte (default 0, AU mainnet).
 * @returns {boolean}
 */
export function isAuP2pkh(address, version = 0x00) {
  if (typeof address !== "string" || !/^[1-9A-HJ-NP-Za-km-z]{25,40}$/.test(address)) return false;
  const p = base58checkDecode(address);
  return Boolean(p && p.length === 21 && p[0] === version);
}

/**
 * Sale logic over a store, a BTC backend (watch-only) and the AU hot wallet.
 * Closed by default (saleOpen false, sendMode off).
 */
export class AuSale {
  /**
   * Sets up the sale. Orders left in "sending" by a crash or restart are moved
   * to review (SEND_UNCERTAIN), so they are never sent twice.
   * @param {object} deps store (SaleStore), btc (Electrum-style backend),
   *   auWallet (AuWalletRpc; needed for live sending), xpub (zpub on mainnet,
   *   vpub on test networks), options (overrides for DEFAULTS), now and log.
   * @throws {Error} For a bad sendMode, live mode without a wallet, a bad AU
   *   amount, a bad extended key, or a key for the wrong network.
   */
  constructor({ store, btc, auWallet = null, xpub, options = {}, now = () => Math.floor(Date.now() / 1000), log = () => {} }) {
    this.store = store;
    this.btc = btc;
    this.auWallet = auWallet;
    this.opt = { ...DEFAULTS, ...options };
    if (!["off", "dry_run", "live"].includes(this.opt.sendMode)) throw new Error("sendMode must be off, dry_run or live.");
    if (this.opt.sendMode === "live" && !auWallet) throw new Error("live sending needs the AU hot wallet.");
    new ExactAmount(this.opt.auAmount); // throws for a bad amount, before any order
    this.account = parseExtendedPublicKey(xpub);
    if (this.opt.btcNetwork === "main" && this.account.net !== "main") throw new Error("Mainnet needs a zpub.");
    if (this.opt.btcNetwork !== "main" && this.account.net === "main") throw new Error("Test networks need a vpub, so no real address is ever shown.");
    this.now = now;
    this.log = log;
    this.stock = "unknown"; // available | low | unknown
    this.btcTip = null;     // BTC block height last read from the backend
    this.busy = false;
    this.lastRecordCheck = null; // when old records were last checked (see deleteOldRecords)
    // A send that started before a crash or restart may or may not have gone out.
    for (const o of store.inStates([STATES.sending])) store.update(o.id, { state: STATES.review, reviewReason: "SEND_UNCERTAIN" }, this.now());
  }

  /** @returns {object} Whether the sale is open, the offer, the rules, stock and network. */
  status() {
    return {
      open: Boolean(this.opt.saleOpen),
      offer: { pay_btc: btcText(this.opt.priceSats), get_au: this.opt.auAmount },
      rules: {
        once_per_au_address: true,
        btc_confirmations: this.opt.btcConfirmations,
        order_minutes: Math.round(this.opt.orderTtlSec / 60),
        au_sent_after_btc_confirmed: true,
        refunds: "none_automatic"
      },
      stock: this.stock,
      network: this.opt.btcNetwork
    };
  }

  /**
   * What the buyer sees of an order: where and how much to pay, state,
   * confirmations needed, BTC received and the AU txid once sent.
   * @param {object} o Stored order.
   * @returns {object}
   */
  view(o) {
    const amount = btcText(o.priceSats);
    return {
      orderId: o.id,
      state: o.state,
      auAddress: o.auAddress,
      pay: { btc_address: o.btcAddress, btc_amount: amount, uri: `bitcoin:${o.btcAddress}?amount=${amount}` },
      get: { au_amount: o.auAmount },
      expiresAt: o.expiresAt,
      btcConfirmationsRequired: this.opt.btcConfirmations,
      received_btc: btcText(o.paidSats),
      ...(o.auTxid ? { auTxid: o.auTxid } : {}),
      ...(o.state === STATES.review ? { reason: o.reviewReason } : {})
    };
  }

  /**
   * Makes an order with a new BTC deposit address, or returns the open order
   * this AU address already has.
   * @param {object} req auAddress.
   * @returns {object} Order view.
   * @throws {SaleError} SALE_NOT_OPEN (503), BAD_AU_ADDRESS, ALREADY_USED (409)
   *   or BUSY (503) when too many orders are open.
   */
  createOrder({ auAddress }) {
    if (!this.opt.saleOpen) throw new SaleError("SALE_NOT_OPEN", 503);
    const addr = typeof auAddress === "string" ? auAddress.trim() : "";
    if (!isAuP2pkh(addr, this.opt.auP2pkhVersion)) throw new SaleError("BAD_AU_ADDRESS");
    const now = this.now();
    return this.store.tx(() => {
      const existing = this.store.byAuAddress(addr);
      if (existing.some((o) => CLAIMED.includes(o.state))) throw new SaleError("ALREADY_USED", 409);
      const open = existing.find((o) => OPEN.includes(o.state) && now < o.expiresAt);
      if (open) return this.view(open); // the same order again, not a new address
      if (this.store.countOpen(now) >= this.opt.maxOpenOrders) throw new SaleError("BUSY", 503);
      // The BTC height must be known: only payments confirmed above it count.
      if (this.btcTip == null) throw new SaleError("BTC_BACKEND_NOT_READY", 503);
      const index = this.store.nextIndex();
      const { address, scriptPubKeyHex } = receiveAddress(this.account, index, this.opt.btcNetwork);
      const order = {
        id: "ord_" + randomBytes(12).toString("hex"),
        auAddress: addr,
        btcIndex: index,
        btcAddress: address,
        scriptHash: electrumScriptHash(scriptPubKeyHex),
        priceSats: this.opt.priceSats,
        auAmount: this.opt.auAmount,
        createdAt: now,
        expiresAt: now + this.opt.orderTtlSec,
        btcTipAtCreate: this.btcTip
      };
      this.store.insert(order);
      return this.view(this.store.get(order.id));
    });
  }

  /**
   * @param {string} id Order id (ord_ plus 24 hex).
   * @returns {object} Order view.
   * @throws {SaleError} NOT_FOUND (404).
   */
  getOrder(id) {
    const o = typeof id === "string" && /^ord_[0-9a-f]{24}$/.test(id) ? this.store.get(id) : null;
    if (!o) throw new SaleError("NOT_FOUND", 404);
    return this.view(o);
  }

  /**
   * One round: look for payments, then send what is due. Never runs twice at once.
   * @returns {Promise<void>}
   * @throws Errors from the store; backend and wallet errors are logged instead.
   */
  async tick() {
    if (this.busy) return;
    this.busy = true;
    try {
      await this.syncBtc();
      await this.checkPayments();
      await this.checkLatePayments();
      await this.deliver();
      this.deleteOldRecords();
    } finally {
      this.busy = false;
    }
  }

  /**
   * Deletes finished orders older than recordKeepSec (7 years), at most once
   * every recordCheckEverySec. Open orders and orders that wait for a person
   * are kept. After the delete, an AU address could use the offer again.
   * @returns {number} How many orders were deleted in this call.
   */
  deleteOldRecords() {
    const now = this.now();
    if (this.lastRecordCheck != null && now - this.lastRecordCheck < this.opt.recordCheckEverySec) return 0;
    this.lastRecordCheck = now;
    const n = this.store.deleteFinishedBefore(now - this.opt.recordKeepSec);
    if (n > 0) this.log(`deleted ${n} sale records older than 7 years`);
    return n;
  }

  /**
   * Reads the BTC height, and moves the address counter past deposit
   * addresses that already have BTC history (for example after the database
   * was restored from an older backup), so a new order never gets one.
   * Backend errors are logged; the round goes on with what is known.
   * @returns {Promise<void>}
   */
  async syncBtc() {
    try {
      this.btcTip = await this.btc.tipHeight();
      for (let tries = 0; tries < 50; tries++) {
        const index = this.store.peekIndex();
        const { scriptPubKeyHex } = receiveAddress(this.account, index, this.opt.btcNetwork);
        const hist = await this.btc.history(electrumScriptHash(scriptPubKeyHex));
        if (!Array.isArray(hist) || hist.length === 0) break;
        this.log(`deposit address ${index} already has BTC history: skipped`);
        this.store.skipToIndex(index + 1);
      }
    } catch (err) {
      this.log(`btc backend: ${err.message}`);
    }
  }

  /**
   * Reads payments to every open order and moves it on: expired when nothing
   * came in time, payment_seen while too little is confirmed, needs_review for
   * an underpaid or late payment or an AU address already served, or
   * paid. Payer addresses are kept for the books only.
   * Stops the round at the first backend error (tried again next round).
   * @returns {Promise<void>}
   */
  async checkPayments() {
    const need = BigInt(this.opt.priceSats);
    for (const o of this.store.inStates(OPEN)) {
      const now = this.now();
      let pays;
      try {
        pays = await paymentsTo(this.btc, { address: o.btcAddress, scriptHash: o.scriptHash });
      } catch (err) {
        this.log(`btc backend: ${err.message}`);
        return; // try again next round
      }
      // Only payments made for this order: unconfirmed, or confirmed above
      // the height known when the order was made. Older ones are ignored.
      if (o.btcTipAtCreate != null) {
        const before = pays.length;
        pays = pays.filter((p) => p.height === 0 || p.height > o.btcTipAtCreate);
        if (pays.length < before) this.log(`order ${o.id}: ${before - pays.length} payment(s) older than the order ignored`);
      }
      const total = pays.reduce((s, p) => s + p.sats, 0n);
      const confirmed = pays.filter((p) => p.confirmations >= this.opt.btcConfirmations).reduce((s, p) => s + p.sats, 0n);
      const payers = [...new Set(pays.flatMap((p) => p.payerAddresses))];
      const fields = { paidSats: total, payTxids: pays.map((p) => p.txid), payerAddresses: payers };
      const lateAfter = o.expiresAt + this.opt.lateGraceSec;
      const firstSeen = o.firstSeenAt ?? (total > 0n ? now : null);
      if (total > 0n && o.firstSeenAt == null) fields.firstSeenAt = now;

      if (total === 0n) {
        if (now > lateAfter) this.store.update(o.id, { state: STATES.expired }, now);
        continue;
      }
      if (confirmed < need) {
        // Paid too little, and the time is over: a person decides.
        if (firstSeen != null && now - firstSeen > this.opt.unconfirmedMaxSec) this.store.update(o.id, { ...fields, state: STATES.review, reviewReason: "UNCONFIRMED_TOO_LONG" }, now);
        else if (now > lateAfter && total < need) this.store.update(o.id, { ...fields, state: STATES.review, reviewReason: "UNDERPAID" }, now);
        else this.store.update(o.id, { ...fields, state: STATES.seen }, now);
        continue;
      }
      let reason = null;
      if (firstSeen > lateAfter) reason = "LATE_PAYMENT";
      else if (this.store.byAuAddress(o.auAddress).some((x) => x.id !== o.id && [STATES.paid, STATES.sending, STATES.delivered].includes(x.state))) reason = "AU_ADDRESS_ALREADY_SERVED";
      if (reason) {
        this.store.update(o.id, { ...fields, state: STATES.review, reviewReason: reason }, now);
        continue;
      }
      // Paid more than asked: AU still goes out; the note is for the books.
      this.store.update(o.id, { ...fields, state: STATES.paid, ...(confirmed > need ? { reviewReason: "OVERPAID_NOTE" } : {}) }, now);
      // Claim the paying addresses now, so a second order paid from the
      // same address cannot also qualify before this one is sent.
    }
  }

  /**
   * Looks for payments to orders that already expired with nothing paid, for
   * lateWatchSec after they expired. Any such payment moves the order to
   * review (LATE_PAYMENT): no AU goes out, and a person decides on a refund.
   * Runs at most every lateCheckEverySec; stops the round at the first
   * backend error.
   * @returns {Promise<void>}
   */
  async checkLatePayments() {
    const start = this.now();
    if (this.lastLateCheck != null && start - this.lastLateCheck < this.opt.lateCheckEverySec) return;
    this.lastLateCheck = start;
    for (const o of this.store.inStates([STATES.expired])) {
      const now = this.now();
      if (now - o.expiresAt > this.opt.lateWatchSec) continue;
      let pays;
      try {
        pays = await paymentsTo(this.btc, { address: o.btcAddress, scriptHash: o.scriptHash });
      } catch (err) {
        this.log(`btc backend: ${err.message}`);
        return; // try again next time
      }
      if (o.btcTipAtCreate != null) pays = pays.filter((p) => p.height === 0 || p.height > o.btcTipAtCreate);
      const total = pays.reduce((s, p) => s + p.sats, 0n);
      if (total === 0n) continue;
      const payers = [...new Set(pays.flatMap((p) => p.payerAddresses))];
      this.store.update(o.id, { paidSats: total, payTxids: pays.map((p) => p.txid), payerAddresses: payers, firstSeenAt: now, state: STATES.review, reviewReason: "LATE_PAYMENT" }, now);
      this.log(`order ${o.id}: payment after the order expired, waits for review`);
    }
  }

  /**
   * Sends AU for paid orders, within the daily limit. In live mode it checks
   * the wallet's chain and stock first. Each order is marked "sending" before
   * the send call and is never retried by itself; any send error moves it to
   * review for a person to check the wallet. dry_run marks orders delivered
   * without sending; off does nothing.
   * @returns {Promise<void>}
   */
  async deliver() {
    const due = this.store.inStates([STATES.paid]);
    if (due.length === 0 || this.opt.sendMode === "off") return;
    const amount = toBase(this.opt.auAmount);
    for (const o of due) {
      const now = this.now();
      if (this.store.countDeliveredSince(now - 86400) >= this.opt.maxDeliveriesPerDay) { this.log("daily limit reached"); return; }
      if (this.opt.sendMode === "live") {
        try {
          if ((await this.auWallet.chain()) !== this.opt.auChain) { this.log("AU wallet on the wrong chain"); this.stock = "unknown"; return; }
          const bal = await this.auWallet.trustedBalanceBaseUnits();
          this.stock = bal >= amount + toBase(this.opt.auFeeReserve) ? "available" : "low";
        } catch (err) {
          this.log(`AU wallet: ${err.message}`);
          this.stock = "unknown";
          return; // nothing was sent; the order stays paid
        }
        if (this.stock !== "available") { this.log("AU stock low"); return; }
      }
      // From here a send may happen: record that first, so a crash never
      // leads to a second send. An order in "sending" is never retried.
      this.store.update(o.id, { state: STATES.sending }, now);
      if (this.opt.sendMode === "dry_run") {
        this.store.update(o.id, { state: STATES.delivered, auTxid: `dry-run-${o.id}`, deliveredAt: now }, now);
        continue;
      }
      try {
        const txid = await this.auWallet.send(o.auAddress, this.opt.auAmount, `autrade-sale ${o.id}`);
        if (typeof txid !== "string" || !/^[0-9a-f]{64}$/.test(txid)) throw new Error("no txid");
        this.store.update(o.id, { state: STATES.delivered, auTxid: txid, deliveredAt: this.now() }, this.now());
      } catch (err) {
        // The node may or may not have sent it. A person checks the wallet
        // (npm run review) before anything else happens to this order.
        this.store.update(o.id, { state: STATES.review, reviewReason: err instanceof RpcError ? "SEND_ERROR_CHECK_WALLET" : "SEND_UNCERTAIN" }, this.now());
        this.log(`send for ${o.id}: ${err.message}`);
        return;
      }
    }
  }
}
