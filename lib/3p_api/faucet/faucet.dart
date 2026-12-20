import 'package:web_dex/3p_api/faucet/faucet_response.dart';

/// AuTrade has no test-coin faucet and does not contact the Gleec-run one.
Future<FaucetResponse> callFaucet(String coin, String address) async {
  return FaucetResponse.error('No faucet is available in AuTrade.');
}
