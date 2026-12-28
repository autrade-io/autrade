// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
/// An amount with its unit, such as "0.001 BTC", kept left to right as one
/// piece inside Hebrew and Arabic text. Without it a right-to-left line shows
/// the unit before the number ("BTC 0.001").
String ltrAmount(String amount, String unit) => '\u2066$amount $unit\u2069';
