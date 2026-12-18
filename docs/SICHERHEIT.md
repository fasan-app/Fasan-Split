# Sicherheit der Fasan-Familie – Spezifikation und Plan

Stand 18.12.2026. Gilt für Fasan Split und Fasan Spiele (gleiches Konto) und für alle späteren Fasan-Apps. Zieht um nach
`fasan-app/fasan-sicherheit`, sobald das Repo angelegt ist. Nicht von Dritten geprüft.

## Beschlüsse (Nutzer 18.12.)

1. **Ziel ist maximale Sicherheit als gemeinsames Fundament aller Fasan-Apps**, nicht nur ein Flicken für Split.
2. **Variante C:** Gruppen-Verschlüsselung über **MLS (RFC 9420) nach dem Marmot-Protokoll** (MLS über Nostr,
   github.com/marmot-protocol/marmot, Stand gelesen 16.12.) mit dem hybriden Post-Quanten-Verfahren `0x0020`
   (`MLS_128_MLKEM768X25519_CHACHA20POLY1305_SHA384_MLDSA44`, vorläufige Nummer nach draft-ietf-mls-pq-ciphersuites-08).
   Fasan gründet Gruppen nur mit `0x0020`; `0x0001` nur zum Beitritt fremder Gruppen, mit Hinweis „nicht quantensicher“
   und abschaltbar. Eigene Verbesserungen gehen als Vorschlag zurück an Marmot.
3. **Zwei Wortlisten (wie Marmot):** 12 Wörter für die Identität (NIP-06, wie heute), 24 Wörter für den
   Wiederherstellungsschlüssel der Sicherungen (Marmot Recovery Key v2, hybrid ML-KEM-768 + X25519).
4. **Sofort, vor dem Umstieg: Stufe 1** (unten). Der Umstieg auf Marmot dauert Monate; bis dahin dürfen die zwei
   gefährlichsten Ereignisse nicht weiter nur mit secp256k1 geschützt auf den Relays landen.

## Bedrohung, um die es geht

„Heute speichern, später entschlüsseln“: Relays sind öffentlich, jeder kann Ereignisse sammeln. Shors Algorithmus
errechnet aus einem öffentlichen secp256k1-Schlüssel den geheimen. Jeder Nostr-Schlüssel ist öffentlich. Damit ist alles,
was **nur** mit NIP-44 (ECDH auf secp256k1) verschlüsselt ist, später lesbar. Symmetrische Verfahren mit 256-Bit-Schlüssel
(ChaCha20-Poly1305) gelten als sicher; das Problem ist nur, wie ihre Schlüssel verteilt werden.

Befund 18.12. (Code gelesen):

| Ereignis | Inhalt | Schutz heute | Folge, wenn geknackt |
|---|---|---|---|
| Split `fs:account:v1` | Schlüssel **aller** Gruppen | NIP-44 an sich selbst | alle Gruppen des Kontos lesbar |
| Split `fs:pair:<E>` | die **12 Wörter** | NIP-44 an Einmal-Schlüssel E | Konto übernommen |
| Spiele `fasan-spiele:konto:v1:<gerät>` | Schlüssel aller Räume | NIP-44 an sich selbst | alle Räume lesbar |
| Split welcome, rekey, direct, keys-Dokument; Spiele Umschlag, Zeugnis | Gruppen-/Bon-Schlüssel an andere | NIP-44 | einzelne Gruppen lesbar |
| Bons, Raum-Inhalte | Daten | ChaCha20-Poly1305, 256 Bit | sicher |
| Einladungslink mit Schlüssel hinter `#` | Gruppenschlüssel | nie auf Relays | sicher |
| Sicherung (Passwort) | Konto | scrypt + ChaCha20-Poly1305 | so stark wie das Passwort |

Was schon auf den Relays liegt, ist nicht zurückzuholen. Stufe 1 verhindert, dass weiter solche Ereignisse entstehen,
und ersetzt die vorhandenen Konto-Ereignisse (adressierbar: das Relay behält je `d` nur das neueste).

## Stufe 1 – Format (verbindlich für beide Apps)

### Konto-Archivschlüssel

```
seed      = BIP-39 Seed der 12 Identitäts-Wörter (PBKDF2-HMAC-SHA512, 2048 Runden, Salz „mnemonic“, ohne Passphrase)
K_konto   = HKDF-SHA256(IKM = seed, salt = "fasan/konto-archiv/v1", info = <zweck>, L = 32)
<zweck>   = "split/konto" (Fasan Split) | "spiele/konto" (Fasan Spiele)
```

Der Seed ist aus dem öffentlichen Schlüssel nicht errechenbar (BIP-32 mit gehärteter Ableitung ist eine Einbahnstraße),
auch nicht mit Shor. Ein Konto ohne Wörter (alte Sicherung) hat keinen `K_konto`: es liest das neue Format nicht und
schreibt nur noch, solange es kein neues Ereignis gesehen hat (sonst würde es das neue überschreiben).

### Konto-Ereignis v2

`content = "fsk2:" + base64(0x01 ‖ Nonce 12 ‖ ChaCha20-Poly1305(K_konto, Nonce, Klartext, AAD) ‖ Tag 16)`,
`AAD = <d-Tag> + "|" + <pubkey hex>`. `d`, `t` und `kind` bleiben wie bisher; das neue Ereignis ersetzt das alte auf den
Relays. Lesen: beginnt `content` mit `fsk2:`, nur so; sonst altes NIP-44 (Übergang). Wer ein altes liest und Wörter hat,
schreibt sofort das neue.

### Kopplung v2 (nur Split)

Link `#pair:` mit `{"v":2,"e":<E.pub>,"s":<32 Byte Zufall, base64url>,"r":[…]}`. `s` geht nie auf ein Relay.

```
K_kopplung = HKDF-SHA256(IKM = s, salt = "fasan/kopplung/v2", info = "split/kopplung", L = 32)
content    = "fsp2:" + aeadSeal(nip44Encrypt(body, conv(alt, E)), K_kopplung, AAD = "fs:pair:" + E.pub)
```

Hybrid: lesbar nur mit E.priv **und** `s`. Das neue Gerät nimmt nur `fsp2:` an. Alte Geräte lehnen Links mit `v ≠ 1`
ab (bisheriger Code), aktualisieren sich und koppeln dann mit v2. Die 6-stellige Prüfzahl bleibt (aus E.pub).

### Testvektoren

NIP-06-Wörter `leader monkey parrot ring guide accident before fence cannon height naive bean`:

```
seed              173b9c5f0d165502d08a4d122b2c9bf1e33e27806eac119713600a263c1241101dc55fb7cffb8f48a59b19a5ba65b037904f907bb8d08eb5bff8a17e85c2ee93
K_konto split     791b562fb34cf4acab2914de2bbfed67921f853adc9aa2e9a9994a08a916e7e1
K_konto spiele    cc1f2ed42250a961df80ff4fb200716038d8e8b6c38c28d6c068c176c600674e
K_kopplung (s = 00 01 02 … 1f)  a164c9200ef5a79675ae6462d07bdab53c17f7a3318672e760e001e387eb56a1
```

Berechnet mit Python `hashlib`/`hmac` (RFC 5869); beide Apps prüfen dieselben Werte im Test.

### Leistung Stufe 1

BIP-39-Seed im Browser (Cloud-Rechner, 18.12.): kompilierter Dart-Code (dart2js) ~856 ms, `@noble/hashes` ~9 ms. Darum
rechnet Split den Seed im Browser über `web_extra/fasan-curve.js` (`seed()`, Selbsttest mit dem Testvektor, sonst Dart);
einmal je Sitzung (Zwischenspeicher je Identität). Spiele nutzt `@noble`/`@scure` direkt.

## Messung Post-Quanten-Verfahren im Browser (18.12., für Stufe 2)

`@noble/post-quantum` 0.8.0, esbuild-Bündel, Playwright, Cloud-Rechner (2 Kerne), Mittel über 20–30 Läufe, Millisekunden:

| Vorgang | Chromium | Chromium 4× gedrosselt | Chromium 6× gedrosselt | Firefox | WebKit (Safari-Kern) |
|---|---|---|---|---|---|
| ML-KEM-768 Schlüssel | ~2 | 7,4 | 6,2 | 5,0 | 2,7 |
| ML-KEM-768 + X25519 verkapseln | 3,6 | 6,5 | 17,8 | 10,9 | 5,7 |
| ML-KEM-768 + X25519 entkapseln | 3,6 | 15,5 | 13,0 | 9,2 | 5,1 |
| ML-DSA-44 signieren | 5,0 | 10,2 | 17,1 | 5,2 | 10,4 |
| ML-DSA-44 prüfen | 1,7 | 1,7 | 5,8 | 1,0 | 2,3 |

Größen: hybrider öffentlicher Schlüssel 1.216 B, hybrider Geheimtext 1.120 B, ML-DSA-44 Schlüssel 1.312 B, Signatur
2.420 B. Ergebnis: alles im einstelligen bis niedrigen zweistelligen Millisekundenbereich, auch gedrosselt; kein
Hindernis. **Nicht gemessen:** echtes S23 (Firefox), echtes iPhone (Safari). Die Drosselung von Chromium ist nur eine
Näherung und streut stark.

## Stufe 2 – Umstieg auf Marmot (Plan, offen)

1. Browser-Umsetzung von `0x0020` finden oder bauen (Marmot-Kit mdk ist Rust, nur Testversionen; ts-mls ungeprüft,
   eigene Nummern). Erst messen (Android und iOS), dann entscheiden.
2. Gemeinsames Modul `fasan-sicherheit` (TypeScript): Identität (NIP-06 + hybrider Nachweis v3 `0x8011`), Gerätegruppe,
   Kopplung, Sicherung (24 Wörter), Gruppen. Split nutzt es über das JS-Bündel, Spiele direkt.
3. Fasan-Schicht: CRDT-Inhalte als MLS-Anwendungsnachrichten; **Schnappschuss für neue Mitglieder** (Einstellung je
   Gruppe: alles / nur offene Beträge / ab Beitritt; Standard offen), verborgene Bons bleiben verborgen.
4. Härtungen über Marmot hinaus, als Vorschlag zurück: Historien-Schlüssel nur vom Gerät selbst, signiert mit seinem
   Blattschlüssel; Historien-Schlüssel als Einmal-Schlüssel (nach jeder Lieferung neu); App-Sperre; Gerät entfernen von
   jedem Gerät, Ablauf nach Zeit (einstellbar).
5. Umzug bestehender Gruppen ohne Datenverlust; beide Apps gleichzeitig.

## Weitere Punkte (Reihenfolge nach Wirkung)

Auslieferung absichern (feste Versionen, reproduzierbare Builds, signierte Versionen, Spiegel), Metadaten verringern
(Einmal-Absender wie NIP-59, Tags ohne Klartext-Bezug, Auffüllen), Prüfung durch Dritte.
