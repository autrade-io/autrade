// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_defi_types/komodo_defi_types.dart';

/// The engine's port rule (lp_ports in KDF): P2P tcp and wss from the netid.
({int tcp, int wss}) _ports(int netid) {
  const rpcPort = 7783;
  final other = (netid ~/ 10) * 40 + rpcPort + netid % 10;
  return (tcp: other + 20, wss: other + 30);
}

void testAutradeNetwork() {
  group('AuTrade network', () {
    test('runs on its own netid 7979, never 6133', () {
      expect(kDefaultNetId, 7979);
      expect(_ports(kDefaultNetId), (tcp: 39692, wss: 39702));
    });

    test('bundled seed nodes are AuTrade\'s, on 7979 with wss', () {
      final seeds =
          jsonDecode(
                File(
                  'sdk/packages/komodo_defi_framework/assets/config/seed_nodes.json',
                ).readAsStringSync(),
              )
              as List<dynamic>;
      expect(seeds.map((s) => (s as Map)['host']).toList(), [
        'seed1.autrade.io',
        'seed2.autrade.io',
      ]);
      for (final s in seeds.cast<Map<String, dynamic>>()) {
        expect(s['netid'], 7979);
        expect(s['wss'], isTrue);
      }
      final validator = File(
        'sdk/packages/komodo_defi_framework/lib/src/config/seed_node_validator.dart',
      ).readAsStringSync();
      expect(validator, contains("'seed1.autrade.io'"));
      expect(validator, contains("'seed2.autrade.io'"));
      expect(validator, isNot(contains('kmdefi')));
    });
  });
}
