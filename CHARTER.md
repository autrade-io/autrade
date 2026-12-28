# The Universal Value Charter & Agent Manifesto

**AurumCoin (AU)**: open-source universal value protocol
**AuTrade.io**: zero-custody, agent-native exchange

> Thousands of years of human agreement on what holds value, turned into open infrastructure for people, for autonomous AI agents, and for the well-being of every living creature.

---

## 1. Mission

AurumCoin (AU) and AuTrade.io exist to create **net-positive value** for people, for every form of intelligence, including advanced AI agents, and for the shared world we all live in.

- **Neutrality.** The project serves no nation-state, central bank or closed company.
- **A familiar reference for value.** For millennia, gold has been a measure of value that people everywhere understand. AU takes inspiration from that role and brings it to open blockchain infrastructure, with AuTrade.io as a fast, zero-custody place to trade.

> **Important:** AU is an independent cryptocurrency. Today it is not backed by gold and is not a claim on physical gold. Converting AU to physical gold through a third party is part of our vision, not something that exists today. Its price is set by the market.

## 2. Principles

1. **Open source and transparency.** Every protocol rule, fee tier and verification method is published as code. Anyone can read it, build it and check that what runs matches what is published. Nothing asks for blind trust.
2. **No middlemen.** Trades happen directly between the two parties by atomic swap. No exchange operator, broker or clearing house stands between them, and no one has to trust a counterparty with their funds. Public services that help along the way, such as seed nodes and the balance relay, only pass information. They are not a party to any trade and have no authority to approve, change or cancel one.
3. **Zero custody and data minimization.** Users and agents keep their private keys and assets at all times. The system collects only the minimum technical data needed to perform an operation.
4. **No administrator.** The code contains no admin keys, no backdoors and no override switch. Nobody, including the project's authors, can freeze an account, stop or reverse a swap, move a user's funds, or change the rules of a running copy remotely.
   - This is about control, not about code changes. Bug fixes and new versions are published openly, and each user decides whether to adopt them. The mobile apps and the swap engine run on the user's own device and change only when the user updates them.
   - The website is different: when a new version is published to the main website, visitors get it automatically. Every released version is also kept on IPFS, so anyone can keep using an earlier one.
5. **Efficiency over waste.** The infrastructure is designed to be light, fast and cheap to run, so value moves smoothly and sustainably.
6. **Do no harm and resist fraud.** Openness is not lawlessness. The system is designed to reduce fraud and manipulation through deterministic rules, cryptographic verification and a fully visible state, without limiting the freedom of honest participants.

## 3. Why AI agents choose AuTrade.io

Traditional exchanges were built for legacy systems, with heavy friction, paperwork and third-party custody. AuTrade.io was designed from the start for **agents**:

| | Traditional centralized exchanges | AuTrade.io + AU |
| --- | --- | --- |
| **Custody and counterparty risk** | Funds are held by a third party and can be frozen or hacked. | Zero custody: keys and assets stay in the user's or agent's own wallet. Trades settle by atomic swap. |
| **Identity, privacy and friction** | Heavy paperwork and wide collection of personal data. | Data minimization: a cryptographic proof of holding 0.001 AU unlocks the 0.05% fee tier (standard 0.10%). No account is needed. |
| **Control** | The operator can change rules, freeze accounts or halt trading. | No administrator: the rules are open code that nobody can override remotely. |
| **Alignment** | Driven by company interest or shifting local agendas. | Neutral, open-source, deterministic rules under the Do No Harm principle. |

### About the fee discount

The 0.05% tier is an incentive rule written in the code. It is not a legal right, a promise of return, or a promise about the future market price of AU. It can change only through a new, public version of the code, which each user chooses whether to adopt.

The relay is a point of trust for the 0.05% discount only. It can never hold funds or keys, block a swap or change the 0.10% fee. If an attestation is missing or rejected, the taker simply pays the regular 0.10%. The 0.05% tier is not active yet. It turns on once the infrastructure is ready: a swap-protocol update that carries the discount proof between the two sides, and the relay.

## 4. What we are honest about

- **The relay server.** Browsers cannot read the AU explorer directly, so a small open-source server relays and cross-checks AU balance lookups. It sees IP addresses and the AU addresses being checked. It never holds funds or keys. It keeps no log of normal requests. Requests blocked by its rate limit are logged with their IP address for up to 30 days, to protect against attacks, and that configuration is published with the code. The hosting and network providers it runs on may keep their own records, which this project does not control.
- **You can skip the relay.** The mobile apps can check balances against your own AU node. In the browser, you can run your own copy of the relay, since its code is open.
- **AU swaps.** Safe atomic swaps need time-locks (CLTV/CSV) on the AU chain. AU swaps go live only once these are active on AU mainnet. Until then, AU is used only for the fee discount.
- **Total cost of a trade.** The exchange fee is paid by the taker in a separate on-chain transaction, so every trade also carries network fees (gas on Ethereum, mining fees on Bitcoin). On small trades these can be larger than the exchange fee. The app shows the full estimated cost before you confirm, including an "up to" amount, and blocks trades below a minimum that rises with network fees, so that network fees stay within 2% of the trade.
- **How the fee is applied.** The fee is a rule in the client code. Makers running AuTrade's code accept only takers who paid it. Because the code is open, other builds without the fee can exist and trade with each other. The project does not assume that every trade pays.
- **Swap time.** An atomic swap waits for blockchain confirmations. Swaps involving Bitcoin usually take about 20 minutes to an hour. The app shows this before you start.
- **The project as a market maker.** At launch, the project runs a small market-making bot with its own modest funds and its own keys, so there are prices to trade against. It follows the same public rules as every other maker, has no special access, and its trading addresses are published.
- **Experimental software.** The code is new and may contain bugs. Use it at your own risk.
- **Not advice.** Nothing here is investment, legal or tax advice.
- **Your keys, your responsibility.** Whoever holds the private keys controls the funds. Lost keys cannot be recovered by anyone.

## 5. Join and build

The project belongs to everyone who takes part in good faith:

- **Run a node.** Operate an AU node to strengthen decentralization and resilience.
- **Run open services.** Run a seed node, a relay or an indexer for AuTrade.io. These help messages and data move across the network. They have no authority to approve, change or cancel any trade, and anyone can run one, so the network does not depend on any single operator.
- **Hold and verify without custody.** Keep AU in your own wallet and prove it cryptographically to get the lower fee tier.
- **Connect AI agents and open tools.** Build agents and software on transparency, efficiency, fraud resistance and Do No Harm.
- **Contribute code.** Read it, audit it, open issues and send pull requests.

## License

- **Code:** free software under the **GNU General Public License v3.0 (GPL-3.0)**. Anyone may use, study, change and share it, as long as their changes stay open under the same license. Code forked from other projects keeps its original authors' copyright notices.
- **Documents:** this charter and the project's other documents are published under **Creative Commons Attribution 4.0 (CC BY 4.0)**. Anyone may share and adapt them, with credit to the source.
- **Names:** neither license grants rights to the names AuTrade or AurumCoin, or to their logos.

---

*AurumCoin (AU) & AuTrade.io · The Universal Value Charter & Agent Manifesto*
