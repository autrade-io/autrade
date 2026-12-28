// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pointycastle/export.dart';

/// Lets the same wallet, restored from its recovery phrase on another device,
/// get its AU discount link back with no new AU signature.
///
/// Both values come from a secret key the recovery phrase derives (the
/// wallet's own AU key), so every device with the same phrase gets the same
/// ones, and nobody else can:
/// - [id] is sent to the relay, which stores only a keyed hash of it and
///   gives a link back only for the same taker key and the same id.
/// - the box key never leaves the device: [seal] encrypts the linked AU
///   address with it (AES-256-GCM), the relay keeps the box it cannot open,
///   and [open] reads it on the new device.
class AuRestoreKey {
  AuRestoreKey._(this.id, this._boxKey);

  /// Derives the restore values from a 32-byte secret key. The key itself is
  /// not kept.
  factory AuRestoreKey.fromSecret(List<int> secret) {
    if (secret.length != 32) {
      throw ArgumentError('The secret must be 32 bytes.');
    }
    final root = Hmac(
      sha256,
      secret,
    ).convert(utf8.encode('AuTrade AU discount restore v1')).bytes;
    final id = Hmac(sha256, root).convert(utf8.encode('id')).toString();
    final box = Uint8List.fromList(
      Hmac(sha256, root).convert(utf8.encode('box')).bytes,
    );
    return AuRestoreKey._(id, box);
  }

  /// 64 lower-case hex characters, the same on every device of this wallet.
  final String id;
  final Uint8List _boxKey;

  /// Fixed extra data bound into each box, so a box from elsewhere fails.
  static final Uint8List _aad = Uint8List.fromList(
    utf8.encode('AuTrade AU restore box v1'),
  );

  /// AES-GCM with a 128-bit tag, for sealing or opening a box.
  static GCMBlockCipher _gcm(bool encrypt, Uint8List key, Uint8List nonce) =>
      GCMBlockCipher(AESEngine())
        ..init(encrypt, AEADParameters(KeyParameter(key), 128, nonce, _aad));

  /// The AU [address] in a box only this wallet can open: base64 of a
  /// 12-byte random nonce, the ciphertext and the 16-byte tag.
  String seal(String address, {Random? random}) {
    final rnd = random ?? Random.secure();
    final nonce = Uint8List.fromList(
      List.generate(12, (_) => rnd.nextInt(256)),
    );
    final out = _gcm(
      true,
      _boxKey,
      nonce,
    ).process(Uint8List.fromList(utf8.encode(address)));
    return base64.encode([...nonce, ...out]);
  }

  /// The address in [box], or null when the box is not this wallet's or was
  /// changed.
  String? open(String box) {
    try {
      final raw = base64.decode(box);
      if (raw.length < 12 + 16 + 1) return null;
      final nonce = Uint8List.fromList(raw.sublist(0, 12));
      final plain = _gcm(
        false,
        _boxKey,
        nonce,
      ).process(Uint8List.fromList(raw.sublist(12)));
      return utf8.decode(plain);
    } catch (_) {
      return null;
    }
  }
}
