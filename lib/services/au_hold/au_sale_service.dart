import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:web_dex/app_config/app_config.dart';

/// What the sale service says about itself.
@immutable
class AuSaleStatus {
  const AuSaleStatus({
    required this.open,
    required this.payBtc,
    required this.getAu,
    required this.btcConfirmations,
    required this.orderMinutes,
    required this.testNetwork,
  });

  final bool open;
  final String payBtc;
  final String getAu;
  final int btcConfirmations;
  final int orderMinutes;

  /// True when the service runs on a BTC test network (the local demo).
  final bool testNetwork;
}

/// One order: where to pay, how much, and its state.
@immutable
class AuSaleOrder {
  const AuSaleOrder({
    required this.id,
    required this.state,
    required this.auAddress,
    required this.btcAddress,
    required this.btcAmount,
    required this.uri,
    required this.expiresAt,
    required this.received,
    this.auTxid,
    this.reason,
  });

  /// Reads an order from the service's answer.
  ///
  /// Throws [AuSaleError] with code BAD_RESPONSE when a required field
  /// (orderId, state, pay.btc_address, pay.btc_amount, expiresAt) is missing.
  factory AuSaleOrder.fromJson(Map<String, dynamic> j) {
    final pay = j['pay'];
    if (j['orderId'] is! String ||
        j['state'] is! String ||
        pay is! Map ||
        pay['btc_address'] is! String ||
        pay['btc_amount'] is! String ||
        j['expiresAt'] is! num) {
      throw const AuSaleError('BAD_RESPONSE');
    }
    return AuSaleOrder(
      id: j['orderId'] as String,
      state: j['state'] as String,
      auAddress: j['auAddress'] is String ? j['auAddress'] as String : '',
      btcAddress: pay['btc_address'] as String,
      btcAmount: pay['btc_amount'] as String,
      uri: pay['uri'] is String ? pay['uri'] as String : '',
      expiresAt: DateTime.fromMillisecondsSinceEpoch(
        (j['expiresAt'] as num).toInt() * 1000,
      ),
      received: j['received_btc'] is String ? j['received_btc'] as String : '0',
      auTxid: j['auTxid'] is String ? j['auTxid'] as String : null,
      reason: j['reason'] is String ? j['reason'] as String : null,
    );
  }

  final String id;

  /// awaiting_payment, payment_seen, paid, sending, delivered, expired or
  /// needs_review.
  final String state;
  final String auAddress;
  final String btcAddress;
  final String btcAmount;
  final String uri;
  final DateTime expiresAt;
  final String received;
  final String? auTxid;
  final String? reason;

  /// True once the order will not change by itself: delivered, expired or
  /// waiting for a person (needs_review).
  bool get finished =>
      state == 'delivered' || state == 'expired' || state == 'needs_review';
}

/// An error from the sale service by its code, or UNREACHABLE.
class AuSaleError implements Exception {
  const AuSaleError(this.code);

  final String code;

  static const String unreachable = 'UNREACHABLE';

  /// Shows the error code, for logs and tests.
  @override
  String toString() => 'AuSaleError($code)';
}

/// Talks to the one-time AU sale service. It never pays: the user pays the
/// BTC address it shows from any wallet they choose.
class AuSaleService {
  /// Uses [client] (a new [http.Client] by default) and [saleUrl] (default
  /// [autradeSaleUrl], trailing slashes removed).
  AuSaleService({http.Client? client, String? saleUrl})
    : _client = client ?? http.Client(),
      _base = (saleUrl ?? autradeSaleUrl).replaceAll(RegExp(r'/+$'), '');

  final http.Client _client;
  final String _base;

  /// Runs one request with a 15-second limit and returns the decoded answer.
  ///
  /// Throws [AuSaleError]: UNREACHABLE when no answer came, or the service's
  /// error code, or `HTTP_<status>` when the answer has no code.
  Future<Map<String, dynamic>> _send(
    Future<http.Response> Function() call,
  ) async {
    final http.Response res;
    try {
      res = await call().timeout(const Duration(seconds: 15));
    } catch (_) {
      throw const AuSaleError(AuSaleError.unreachable);
    }
    Map<String, dynamic>? json;
    try {
      final d = jsonDecode(res.body);
      if (d is Map<String, dynamic>) json = d;
    } catch (_) {}
    if (res.statusCode != 200 || json == null) {
      final code = json?['error'];
      throw AuSaleError(code is String ? code : 'HTTP_${res.statusCode}');
    }
    return json;
  }

  /// Null when the service cannot be reached.
  /// Missing offer or rule fields fall back to 0.001 BTC, 0.001 AU,
  /// 2 confirmations and 60 minutes. Never throws.
  Future<AuSaleStatus?> status() async {
    try {
      final j = await _send(() => _client.get(Uri.parse('$_base/v1/sale')));
      final offer = j['offer'];
      final rules = j['rules'];
      return AuSaleStatus(
        open: j['open'] == true,
        payBtc: offer is Map && offer['pay_btc'] is String
            ? offer['pay_btc'] as String
            : '0.001',
        getAu: offer is Map && offer['get_au'] is String
            ? offer['get_au'] as String
            : '0.001',
        btcConfirmations: rules is Map && rules['btc_confirmations'] is num
            ? (rules['btc_confirmations'] as num).toInt()
            : 2,
        orderMinutes: rules is Map && rules['order_minutes'] is num
            ? (rules['order_minutes'] as num).toInt()
            : 60,
        testNetwork: j['network'] != 'main',
      );
    } catch (_) {
      return null;
    }
  }

  /// Asks for an order for [auAddress], or gets back the open one it has.
  ///
  /// Throws [AuSaleError] with the service's code (such as SALE_NOT_OPEN,
  /// BAD_AU_ADDRESS or ALREADY_USED), UNREACHABLE or BAD_RESPONSE.
  Future<AuSaleOrder> createOrder(String auAddress) async {
    final j = await _send(
      () => _client.post(
        Uri.parse('$_base/v1/orders'),
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode({'auAddress': auAddress}),
      ),
    );
    return AuSaleOrder.fromJson(j);
  }

  /// The current state of order [id].
  ///
  /// Throws [AuSaleError] (NOT_FOUND, UNREACHABLE or BAD_RESPONSE).
  Future<AuSaleOrder> order(String id) async {
    final j = await _send(
      () => _client.get(Uri.parse('$_base/v1/orders/${Uri.encodeComponent(id)}')),
    );
    return AuSaleOrder.fromJson(j);
  }
}
