// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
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

  /// The sale service did not answer.
  static const String unreachable = 'UNREACHABLE';

  /// Shows the error code, for logs and tests.
  @override
  String toString() => 'AuSaleError($code)';
}

/// True when [host] is this computer or a private network address
/// (loopback, 10/8, 172.16/12, 192.168/16, link-local, .local, IPv6
/// private ranges).
bool isLocalNetworkHost(String host) {
  final h = host.toLowerCase().replaceAll('[', '').replaceAll(']', '');
  if (h.isEmpty) return false;
  if (h == 'localhost' || h.endsWith('.localhost') || h.endsWith('.local')) {
    return true;
  }
  if (h == '::1' || h.startsWith('fc') || h.startsWith('fd')) {
    return h.contains(':');
  }
  if (h.startsWith('fe80:')) return true;
  final parts = h.split('.');
  if (parts.length != 4) return false;
  final n = parts.map(int.tryParse).toList();
  if (n.any((x) => x == null || x < 0 || x > 255)) return false;
  final a = n[0]!, b = n[1]!;
  return a == 127 ||
      a == 10 ||
      a == 0 ||
      (a == 172 && b >= 16 && b <= 31) ||
      (a == 192 && b == 168) ||
      (a == 169 && b == 254);
}

/// Whether the app may ask the sale service at [baseUrl] from a page served
/// from [pageHost]. An empty or unreadable address never; a service on this
/// computer or a private network only when the page is too.
bool saleServiceUsable(String baseUrl, String pageHost) {
  if (baseUrl.isEmpty) return false;
  final uri = Uri.tryParse(baseUrl);
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) return false;
  if (uri.scheme != 'https' && uri.scheme != 'http') return false;
  if (isLocalNetworkHost(uri.host)) return isLocalNetworkHost(pageHost);
  return true;
}

/// Talks to the one-time AU sale service. It never pays: the user pays the
/// BTC address it shows from any wallet they choose.
class AuSaleService {
  /// Uses [client] (a new [http.Client] by default) and [saleUrl] (default
  /// [autradeSaleUrl], trailing slashes removed).
  AuSaleService({http.Client? client, String? saleUrl, String? pageHost})
    : _client = client ?? http.Client(),
      _base = (saleUrl ?? autradeSaleUrl).replaceAll(RegExp(r'/+$'), ''),
      _pageHost = pageHost ?? Uri.base.host;

  final http.Client _client;
  final String _base;
  final String _pageHost;

  /// False when the app must not ask the sale service at all: no service
  /// is set, or it is on this computer or a private network while the page
  /// itself comes from the internet. A browser would then ask the visitor
  /// for permission to reach devices on their network, so the app shows the
  /// offer as not open yet instead.
  bool get enabled => saleServiceUsable(_base, _pageHost);

  /// The status shown when the service cannot be used: the offer is not open.
  static const AuSaleStatus _closed = AuSaleStatus(
    open: false,
    payBtc: '0.001',
    getAu: '0.001',
    btcConfirmations: 2,
    orderMinutes: 60,
    testNetwork: false,
  );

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
    if (!enabled) return _closed;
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
    if (!enabled) throw const AuSaleError('SALE_NOT_OPEN');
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
    if (!enabled) throw const AuSaleError('SALE_NOT_OPEN');
    final j = await _send(
      () =>
          _client.get(Uri.parse('$_base/v1/orders/${Uri.encodeComponent(id)}')),
    );
    return AuSaleOrder.fromJson(j);
  }
}
