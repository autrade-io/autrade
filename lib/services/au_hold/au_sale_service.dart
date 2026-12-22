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

  bool get finished =>
      state == 'delivered' || state == 'expired' || state == 'needs_review';
}

class AuSaleError implements Exception {
  const AuSaleError(this.code);

  final String code;

  static const String unreachable = 'UNREACHABLE';

  @override
  String toString() => 'AuSaleError($code)';
}

/// Talks to the one-time AU sale service. It never pays: the user pays the
/// BTC address it shows from any wallet they choose.
class AuSaleService {
  AuSaleService({http.Client? client, String? saleUrl})
    : _client = client ?? http.Client(),
      _base = (saleUrl ?? autradeSaleUrl).replaceAll(RegExp(r'/+$'), '');

  final http.Client _client;
  final String _base;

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

  Future<AuSaleOrder> order(String id) async {
    final j = await _send(
      () => _client.get(Uri.parse('$_base/v1/orders/${Uri.encodeComponent(id)}')),
    );
    return AuSaleOrder.fromJson(j);
  }
}
