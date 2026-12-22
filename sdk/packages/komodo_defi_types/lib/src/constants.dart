/// Shared constants used across the Komodo DeFi SDK packages.
library komodo_defi_types.constants;

/// Default network identifier used by seed nodes and framework configuration.
/// AuTrade: its own network, 7979, with its own seed nodes. The engine
/// derives the ports from it: P2P tcp 39692 and wss 39702.
const int kDefaultNetId = 7979;
