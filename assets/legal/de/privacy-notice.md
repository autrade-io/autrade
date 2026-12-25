_Dies ist eine Übersetzung. Verbindlich ist die englische Fassung._

**Aktualisiert:** 25. Dezember 2026

AuTrade ist so gebaut, dass es so wenige Daten wie möglich erhebt.

## Was auf Ihrem Gerät bleibt

- Ihre Seed-Phrase und Ihre privaten Schlüssel, mit Ihrem Passwort verschlüsselt.
- Ihre Wallet-Einstellungen, Ihr Adressbuch und Ihr Handelsverlauf.

Nichts davon wird an das AuTrade-Projekt oder an andere gesendet. Einstellungen werden im Speicher Ihres Browsers oder in den Dateien der App auf Ihrem Gerät abgelegt. AuTrade setzt keine Cookies und verfolgt Sie nicht.

## Was AuTrade nicht tut

- Keine Nutzerkonten, keine Registrierung, kein KYC.
- Keine Analyse, kein Tracking, keine Werbung.
- Kein Geoblocking-Dienst, der Ihren Standort oder Ihre IP-Adresse ausliest.

## Was Ihr Gerät verlässt

Damit sie funktioniert, muss die App mit öffentlichen Netzwerken und einigen Diensten sprechen, die AuTrade betreibt:

- **Blockchain-Knoten** erhalten Ihre öffentlichen Adressen, um Guthaben zu lesen und die Transaktionen zu senden, die Sie freigeben. Für ETH und USDC sind das öffentliche Knoten anderer Betreiber: ethereum-rpc.publicnode.com, eth.drpc.org und 1rpc.io. Für BTC werden es AuTrades eigene Server sein.
- **Das Peer-to-Peer-Handelsnetz** erhält Ihre öffentlichen Orders und die Daten, die nötig sind, um einen Tausch mit einem anderen Händler abzuschließen. AuTrade betreibt zwei seiner Seed-Knoten (seed1.autrade.io und seed2.autrade.io).
- **Öffentliche Preisquellen** erhalten Anfragen nach Marktpreisen.
- **Block-Explorer** (etherscan.io für ETH und USDC, blockchair.com für BTC, explorer.autrade.io für AU) erhalten Ihre Adresse oder eine Transaktions-ID nur, wenn Sie einen Link zu ihnen öffnen. AuTrade zeigt frühere ETH- und USDC-Transaktionen noch nicht selbst an und sendet Ihre Adresse daher an keinen Verlaufsdienst.
- **Der AU-Rabattdienst** (relay.autrade.io) wird nur genutzt, wenn Sie AU für die Gebühr von 0,05 % nachweisen oder das AU-Guthaben Ihres Wallets ansehen. Er erhält Ihre AU-Adresse, die Nachricht, die Sie damit signieren, und den öffentlichen Schlüssel Ihres Handels-Wallets, und liest das AU-Guthaben der Adresse auf AuTrades eigenem AurumCoin-Knoten. Die signierte Nachricht speichert er nicht. Er speichert die Verknüpfung zwischen Ihrer AU-Adresse und Ihrem Handelsschlüssel, damit sich der Rabatt ohne neue Signatur erneuert, bis Sie sie lösen oder eine neuere Verknüpfung sie ersetzt (höchstens 3 Handels-Wallets pro AU-Adresse). Für das Tageslimit neuer Verknüpfungen speichert er jede neue Verknüpfung etwa 24 Stunden lang. Adressen und Schlüssel speichert er nur als Hashes mit Schlüssel, nicht als lesbaren Text. Der Nachweis, den Ihr Handelspartner erhält, zeigt einen Referenzcode, nicht Ihre AU-Adresse.
- **Der einmalige AU-Verkauf**, sobald er geöffnet ist und nur wenn Sie ihn nutzen, erhält die von Ihnen angegebene AU-Adresse und die BTC-Zahlung, die Sie an die angezeigte Adresse senden. Er speichert die Bestellung für die Buchhaltung: die AU-Adresse, die Transaktions-ID, den Betrag und die Absenderadressen der BTC-Zahlung sowie die Transaktion, mit der die AU geliefert werden. Diese Daten werden 7 Jahre aufbewahrt.
- **Fehlerberichte und Vorschläge** verlassen Ihr Gerät nur, wenn Sie einen über „Fehler melden“ senden. Ein Bericht enthält Ihren Text, den Screenshot (Sie können vorher alles Private übermalen; Bildschirme mit Ihrer Wiederherstellungsphrase werden nie erfasst), Ihre E-Mail-Adresse, wenn Sie sie angeben, sowie App-Version, Plattform und Sprache. Er enthält keinen Wallet-Namen, keine Adresse, kein Guthaben, keinen Schlüssel und kein Protokoll. Er geht an AuTrades eigenen Meldedienst, der ihn per E-Mail an die Entwickler sendet und weder eine Kopie noch eine IP-Adresse speichert. Die E-Mail bleibt im Postfach der Entwickler. Wenn Sie Ihre E-Mail-Adresse angegeben haben und Ihren Bericht löschen lassen möchten, senden Sie über „Fehler melden“ einen neuen Bericht mit derselben E-Mail-Adresse und bitten darum; wir löschen beide.

## Sicherheitsprotokolle

Unsere Server zeichnen IP-Adressen in Sicherheitsprotokollen auf, um sich gegen Angriffe zu schützen, und bewahren sie bis zu 30 Tage auf. Sie sind nicht mit einem Wallet, einer Adresse oder einem Handel verknüpft.

Wie jeder Internetdienst können die oben genannten Dienste, auch unsere, Ihre IP-Adresse sehen, während sie Ihnen antworten. Sie können ein VPN oder Tor nutzen, wenn Sie sie verbergen möchten.

## Unter 18

AuTrade ist nicht für Personen unter 18 Jahren oder unter dem Volljährigkeitsalter ihres Wohnorts gedacht. Siehe die Nutzungsbedingungen, Abschnitt 3.

## Übersetzungen

Dieser Hinweis ist auf Englisch verfasst. Übersetzungen werden sorgfältig an den englischen Text angepasst. Aus rechtlichen Gründen ist nur die englische Fassung verbindlich: Weicht eine Übersetzung davon ab, gilt die englische Fassung.

## Kontakt

Für Fragen zum Datenschutz nutzen Sie „Fehler melden“ in der App oder eröffnen Sie ein Issue im öffentlichen Quellcode-Repository des Projekts. Schreiben Sie keine privaten Angaben in ein öffentliches Issue.
