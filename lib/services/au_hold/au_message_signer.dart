// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:convert';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

/// Signs a message the way AurumCoin and Bitcoin wallets do ("Sign message"
/// / `signmessage`): a compact, recoverable secp256k1 signature over the
/// double SHA-256 of the magic prefix and the message, in base64.
///
/// Used only for the AuTrade wallet's own AU address, so the user can prove
/// it holds AU without an AurumCoin wallet. The private key comes from the
/// swap engine for one signature and is not kept.
class AuMessageSigner {
  AuMessageSigner._();

  /// The prefix the AurumCoin v32 wallets use (Bitcoin Core based). The
  /// AuTrade relay also accepts the 0.12 wallets' "Aurumcoin Signed
  /// Message:\n".
  static const String bitcoinMagic = 'Bitcoin Signed Message:\n';
  /// The prefix of AurumCoin 0.12 wallets.
  static const String aurumcoinMagic = 'Aurumcoin Signed Message:\n';

  /// AU mainnet: P2PKH version 0 (addresses start with "1"), WIF 128.
  static const int p2pkhVersion = 0x00;
  /// Version byte of AU private keys in WIF.
  static const int wifVersion = 0x80;

  /// The secp256k1 curve, used for signing and key recovery.
  static final ECDomainParameters _curve = ECCurve_secp256k1();

  /// Base64 signature of [message] with the key in [wif].
  ///
  /// Uses deterministic RFC 6979 nonces and low-S signatures. [magic] is the
  /// prefix (default [bitcoinMagic]). Throws [FormatException] for a bad WIF
  /// and [StateError] in the unlikely case no recovery id fits.
  /// Security: [wif] is used for this call only and is never stored.
  static String sign(String wif, String message, {String magic = bitcoinMagic}) {
    final key = decodeWif(wif);
    final d = _bigFrom(key.secret);
    final hash = messageHash(message, magic);
    final signer = ECDSASigner(null, HMac(SHA256Digest(), 64))
      ..init(true, PrivateKeyParameter(ECPrivateKey(d, _curve)));
    var sig = signer.generateSignature(hash) as ECSignature;
    // Low S, as Bitcoin Core makes them.
    sig = sig.normalize(_curve);
    final pub = (_curve.G * d)!;
    int? recId;
    for (var i = 0; i < 4; i++) {
      final q = _recover(i, sig.r, sig.s, hash);
      if (q != null && _sameBytes(q.getEncoded(true), pub.getEncoded(true))) {
        recId = i;
        break;
      }
    }
    if (recId == null) {
      throw StateError('Could not make a recoverable signature.');
    }
    final out = Uint8List(65);
    out[0] = 27 + recId + (key.compressed ? 4 : 0);
    out.setRange(1, 33, _bytes32(sig.r));
    out.setRange(33, 65, _bytes32(sig.s));
    return base64.encode(out);
  }

  /// True when [signatureB64] signs [message] for [address] with any of
  /// [magics]. Never throws.
  static bool verify(
    String address,
    String signatureB64,
    String message, {
    List<String> magics = const [bitcoinMagic, aurumcoinMagic],
  }) {
    try {
      final raw = base64.decode(signatureB64.trim());
      if (raw.length != 65) return false;
      final header = raw[0] - 27;
      if (header < 0 || header > 7) return false;
      final recId = header & 3;
      final compressed = header >= 4;
      final r = _bigFrom(raw.sublist(1, 33));
      final s = _bigFrom(raw.sublist(33, 65));
      for (final magic in magics) {
        final q = _recover(recId, r, s, messageHash(message, magic));
        if (q != null && p2pkhAddress(q.getEncoded(compressed)) == address) {
          return true;
        }
      }
    } catch (_) {}
    return false;
  }

  /// The AU P2PKH address of the key in [wif].
  /// Throws [FormatException] for a bad WIF.
  static String addressFromWif(String wif) {
    final key = decodeWif(wif);
    final pub = (_curve.G * _bigFrom(key.secret))!;
    return p2pkhAddress(pub.getEncoded(key.compressed));
  }

  /// The AU P2PKH address (version 0) of [publicKey], compressed or not.
  static String p2pkhAddress(Uint8List publicKey) {
    final h = RIPEMD160Digest().process(SHA256Digest().process(publicKey));
    return base58CheckEncode(Uint8List.fromList([p2pkhVersion, ...h]));
  }

  /// The 32-byte hash that "Sign message" signs: double SHA-256 of the
  /// length-prefixed [magic] followed by the length-prefixed [message].
  static Uint8List messageHash(String message, String magic) {
    final m = utf8.encode(magic);
    final t = utf8.encode(message);
    final data = <int>[..._varint(m.length), ...m, ..._varint(t.length), ...t];
    final once = SHA256Digest().process(Uint8List.fromList(data));
    return SHA256Digest().process(once);
  }

  /// Decodes an AU private key in WIF (version 128, compressed or not).
  ///
  /// Throws [FormatException] when [wif] is not such a key.
  static ({Uint8List secret, bool compressed}) decodeWif(String wif) {
    final p = base58CheckDecode(wif.trim());
    if (p == null || p.isEmpty || p[0] != wifVersion) {
      throw const FormatException('Not an AU private key.');
    }
    if (p.length == 34 && p[33] == 0x01) {
      return (secret: Uint8List.fromList(p.sublist(1, 33)), compressed: true);
    }
    if (p.length == 33) {
      return (secret: Uint8List.fromList(p.sublist(1, 33)), compressed: false);
    }
    throw const FormatException('Not an AU private key.');
  }

  /// Recovers the public key from signature ([r], [s]) and [hash] for
  /// recovery id [recId], or null when there is none.
  // SEC 1, 4.1.6: the public key a signature was made with.
  static ECPoint? _recover(int recId, BigInt r, BigInt s, Uint8List hash) {
    final n = _curve.n;
    if (r <= BigInt.zero || r >= n || s <= BigInt.zero || s >= n) return null;
    final x = r + n * BigInt.from(recId ~/ 2);
    if (x >= _secp256k1P) return null;
    final ECPoint rPoint;
    try {
      // The point with this x and the y parity in recId, from its
      // compressed encoding.
      final enc = Uint8List(33)
        ..[0] = 0x02 + (recId & 1)
        ..setRange(1, 33, _bytes32(x));
      rPoint = _curve.curve.decodePoint(enc)!;
    } catch (_) {
      return null;
    }
    final e = _bigFrom(hash);
    final rInv = r.modInverse(n);
    final eNeg = (-e) % n;
    final sR = (rPoint * s)!;
    final eG = (_curve.G * eNeg)!;
    final q = ((sR + eG)! * rInv)!;
    if (q.isInfinity) return null;
    return q;
  }

  /// The field prime p of secp256k1.
  static final BigInt _secp256k1P = BigInt.parse(
    'fffffffffffffffffffffffffffffffffffffffffffffffffffffffefffffc2f',
    radix: 16,
  );

  /// True when [a] and [b] hold the same bytes.
  static bool _sameBytes(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Compact-size length prefix (lengths up to 65535).
  static List<int> _varint(int n) {
    if (n < 0xfd) return [n];
    return [0xfd, n & 0xff, (n >> 8) & 0xff];
  }

  /// Big-endian bytes to a non-negative [BigInt].
  static BigInt _bigFrom(List<int> bytes) {
    var v = BigInt.zero;
    for (final b in bytes) {
      v = (v << 8) | BigInt.from(b);
    }
    return v;
  }

  /// [v] as 32 big-endian bytes.
  static Uint8List _bytes32(BigInt v) {
    final out = Uint8List(32);
    var x = v;
    for (var i = 31; i >= 0; i--) {
      out[i] = (x & BigInt.from(0xff)).toInt();
      x = x >> 8;
    }
    return out;
  }

  /// The Base58 alphabet (no 0, O, I or l).
  static const String _alphabet =
      '123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz';

  /// Base58check encoding of [payload] (adds a 4-byte double-SHA-256 checksum).
  static String base58CheckEncode(Uint8List payload) {
    final check = SHA256Digest().process(SHA256Digest().process(payload));
    final full = [...payload, ...check.sublist(0, 4)];
    var n = _bigFrom(full);
    final out = StringBuffer();
    final chars = <String>[];
    final b58 = BigInt.from(58);
    while (n > BigInt.zero) {
      chars.add(_alphabet[(n % b58).toInt()]);
      n = n ~/ b58;
    }
    for (final b in full) {
      if (b != 0) break;
      chars.add('1');
    }
    out.writeAll(chars.reversed);
    return out.toString();
  }

  /// Decodes base58check [text] (at most 64 characters) and returns the
  /// payload without its checksum, or null when it is not valid.
  static Uint8List? base58CheckDecode(String text) {
    if (text.isEmpty || text.length > 64) return null;
    var n = BigInt.zero;
    final b58 = BigInt.from(58);
    for (final c in text.split('')) {
      final i = _alphabet.indexOf(c);
      if (i < 0) return null;
      n = n * b58 + BigInt.from(i);
    }
    final body = <int>[];
    while (n > BigInt.zero) {
      body.insert(0, (n & BigInt.from(0xff)).toInt());
      n = n >> 8;
    }
    var zeros = 0;
    for (final c in text.split('')) {
      if (c != '1') break;
      zeros++;
    }
    final full = [...List<int>.filled(zeros, 0), ...body];
    if (full.length < 5) return null;
    final payload = Uint8List.fromList(full.sublist(0, full.length - 4));
    final check = SHA256Digest().process(SHA256Digest().process(payload));
    for (var i = 0; i < 4; i++) {
      if (check[i] != full[full.length - 4 + i]) return null;
    }
    return payload;
  }

  /// True for an AU mainnet P2PKH address.
  static bool isAuAddress(String address) {
    final p = base58CheckDecode(address.trim());
    return p != null && p.length == 21 && p[0] == p2pkhVersion;
  }
}
