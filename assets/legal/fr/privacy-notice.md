_Ceci est une traduction. Le texte qui fait foi est la version anglaise._

**Mis à jour :** 25 décembre 2026

AuTrade est conçu pour collecter le moins de données possible.

## Ce qui reste sur votre appareil

- Votre phrase de récupération et vos clés privées, chiffrées avec votre mot de passe.
- Les réglages de votre portefeuille, votre carnet d'adresses et votre historique d'échanges.

Rien de tout cela n'est envoyé au projet AuTrade ni à qui que ce soit. Les réglages sont conservés dans le stockage de votre navigateur ou dans les fichiers de l'app sur votre appareil. AuTrade ne dépose aucun cookie et ne fait aucun suivi.

## Ce qu'AuTrade ne fait pas

- Pas de compte utilisateur, d'inscription ni de KYC.
- Pas d'analyse d'audience, de suivi ni de publicité.
- Aucun service de blocage géographique qui lit votre position ou votre adresse IP.

## Ce qui quitte votre appareil

Pour fonctionner, l'app doit communiquer avec des réseaux publics et avec quelques services qu'AuTrade exploite :

- **Les nœuds blockchain** reçoivent vos adresses publiques pour lire les soldes et diffuser les transactions que vous approuvez. Pour ETH et USDC, ce sont des nœuds publics exploités par d'autres : ethereum-rpc.publicnode.com, eth.drpc.org et 1rpc.io. Pour BTC, ce seront les serveurs d'AuTrade.
- **Le réseau d'échange pair à pair** reçoit vos ordres publics et les données nécessaires pour réaliser un échange avec un autre utilisateur. AuTrade exploite deux de ses nœuds seed (seed1.autrade.io et seed2.autrade.io).
- **Les sources de prix publiques** reçoivent des demandes de prix du marché.
- **Les explorateurs de blocs** (etherscan.io pour ETH et USDC, blockchair.com pour BTC, explorer.autrade.io pour AU) reçoivent votre adresse ou un identifiant de transaction uniquement lorsque vous ouvrez un lien vers eux. AuTrade n'affiche pas encore lui-même les anciennes transactions ETH et USDC, et n'envoie donc votre adresse à aucun service d'historique.
- **Le service de réduction AU** (relay.autrade.io) n'est utilisé que lorsque vous prouvez détenir des AU pour les frais à 0,05 % ou que vous consultez le solde AU de votre portefeuille. Il reçoit votre adresse AU, le message que vous signez avec elle et la clé publique de votre portefeuille d'échange, et lit le solde AU de l'adresse sur le nœud AurumCoin d'AuTrade. Il ne conserve pas le message signé. Il conserve le lien entre votre adresse AU et votre clé d'échange, pour que la réduction se renouvelle sans nouvelle signature, jusqu'à ce que vous le supprimiez ou qu'un lien plus récent le remplace (au plus 3 portefeuilles d'échange par adresse AU). Pour la limite quotidienne de nouveaux liens, il garde une trace de chaque nouveau lien pendant environ 24 heures. Il ne stocke les adresses et les clés que sous forme de hachages à clé, jamais en clair. La preuve que reçoit votre contrepartie affiche un code de référence, pas votre adresse AU.
- **La vente unique d'AU**, une fois ouverte et seulement si vous l'utilisez, reçoit l'adresse AU que vous indiquez et le paiement en BTC que vous envoyez à l'adresse qu'elle affiche. Elle conserve la commande pour la comptabilité : l'adresse AU, l'identifiant de la transaction du paiement en BTC, son montant et ses adresses d'envoi, ainsi que la transaction qui livre les AU. Ces données sont conservées 7 ans.
- **Les signalements de bugs et les suggestions** ne quittent votre appareil que lorsque vous en envoyez un depuis Signaler un bug. Un signalement contient votre texte, la capture d'écran (vous pouvez d'abord masquer tout élément privé ; les écrans affichant votre phrase de récupération ne sont jamais capturés), votre adresse e-mail si vous la donnez, ainsi que la version de l'app, la plateforme et la langue. Il ne contient ni nom de portefeuille, ni adresse, ni solde, ni clé, ni journal. Il est envoyé au service de signalement d'AuTrade, qui le transmet par e-mail aux développeurs et ne garde ni copie ni adresse IP. L'e-mail reste dans la boîte des développeurs. Si vous avez donné votre adresse e-mail et souhaitez que votre signalement soit supprimé, envoyez un nouveau signalement depuis Signaler un bug avec la même adresse e-mail et demandez-le ; nous supprimons les deux.

## Journaux de sécurité

Nos serveurs enregistrent les adresses IP dans des journaux de sécurité pour se protéger contre les attaques et les conservent jusqu'à 30 jours. Elles ne sont liées à aucun portefeuille, adresse ou échange.

Comme tout service sur internet, les services ci-dessus, y compris les nôtres, peuvent voir votre adresse IP pendant qu'ils vous répondent. Vous pouvez utiliser un VPN ou Tor si vous voulez la masquer.

## Moins de 18 ans

AuTrade n'est pas destiné aux personnes de moins de 18 ans ou n'ayant pas atteint l'âge de la majorité là où elles vivent. Voir les Conditions d'utilisation, section 3.

## Traductions

Cet avis est rédigé en anglais. Les traductions sont faites avec soin pour correspondre au texte anglais. Pour des raisons juridiques, seule la version anglaise engage : si une traduction en diffère, la version anglaise prévaut.

## Contact

Pour toute question sur la confidentialité, utilisez Signaler un bug dans l'app, ou ouvrez une issue dans le dépôt public du code source du projet. Ne publiez pas d'informations privées dans une issue publique.
