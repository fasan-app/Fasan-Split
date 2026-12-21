# Backlog – die einzige gepflegte Liste (Stand 08.12., ersetzt „Noch offen – Reihenfolge“ in STAND.md)

Quelle: `docs/ABGLEICH-REGISTER.md` (14.11., am Code geprüft) plus alles seither (Register 39, 44 und die Wünsche vom 07.12.).
Nach jedem Paket hier den Stand ändern; Register (`docs/ANFORDERUNGEN.md`) im selben Commit nachführen (CLAUDE.md „Fertig heißt“ 8).
Spalte „Weg“: **frei** = ohne Rückfrage baubar · **Entwurf** = erst Entwurf zeichnen, Freigabe, dann bauen · **Freigabe** = ändert Regeln,
Sync oder fremde Dienste, nur mit ausdrücklichem Ja · **Nutzer** = braucht echtes Gerät oder Entscheidung des Nutzers.

## 0. Sicherheit (Nutzer 18.12., Register 53, Spezifikation docs/SICHERHEIT.md) – vor allem anderen
| Nr | Was | Stand | Weg |
|---|---|---|---|
| 0a | Stufe 1: Kontoliste mit Schlüssel aus den Wörtern versiegeln, Kopplung v2 mit Geheimnis im QR-Code | gebaut 18.12., live-Prüfung siehe STAND.md | frei (freigegeben 18.12.) |
| 0b | Browser-Umsetzung MLS `0x0020` finden/bauen, auf S23 und iPhone messen | offen | frei |
| 0c | Gemeinsames Modul `fasan-sicherheit` (Identität + hybrider Nachweis, Gerätegruppe, Kopplung, Sicherung 24 Wörter, Gruppen) | offen, Repo fehlt noch | Nutzer (Repo anlegen) |
| 0d | Fasan-Schicht: CRDT als MLS-Nachrichten, Schnappschuss für neue Mitglieder (Einstellung je Gruppe) | offen, Standard offen | Freigabe |
| 0e | Härtungen über Marmot hinaus (Historien-Schlüssel nur vom Gerät selbst, Einmal-Schlüssel, App-Sperre, Gerät entfernen/Ablauf) | offen | Entwurf (Oberfläche) |
| 0f | Umzug bestehender Gruppen auf Marmot, Split und Spiele zugleich | offen | Freigabe |
| 0g | Auslieferung absichern, Metadaten verringern, Prüfung durch Dritte | offen | Nutzer |

## R. Regel-Tor (Nutzer 21.12., Register 54) – bekannte Verstöße, die das Tor schon kennt
Das Tor (`app/test/regel_tor_test.dart`) lässt jeden neuen Verstoß scheitern; diese hier standen am 21.12. schon im Code und sind dort in
`_known`/`_knownOffGrid` mit Grund eingetragen. Behoben → Eintrag dort und hier löschen (das Tor erzwingt das).
| Nr | Was | Stand | Weg |
|---|---|---|---|
| R1 | Profil-Knopf oben rechts (Start) 44 dp hoch statt ≥ 48 dp (RW 2.1) | offen | Entwurf |
| R2 | Bon-Kopf: Name 40–42 dp, Zeile Kategorie · Datum 40 dp, Filter „Nur offene“ 40 dp (RW 2.1). Abwägung gegen „Kopf zu groß“ (Register 52) | offen | Nutzer, dann Entwurf |
| R3 | Zeile „Beteiligte“ Kontrast 1,92:1 gemessen, vermutlich weiße Initialen auf heller Personenfarbe (RW 1.8, C2) | offen, Ursache am Bild prüfen | Entwurf |
| R4 | 40 Abstände außerhalb des 4-dp-Rasters (6, 10, 14, 34 dp …), Liste im Tor (RW 2.11, Nutzer „Spaltmaße“) | offen | Entwurf |
| R5 | `PulseRing` atmet 3 × 1,6 s: Gesamtdauer 4,8 s hält das Tor, A2 verlangt aber Impulse ≤ 600 ms und höchstens 2 | offen | Entwurf |
| R6 | Tor deckt bisher 3 Bildschirme ab (Start leer/mit Bon, Bon-Ansicht) + PulseRing; fehlen: Zuordnen, Gruppen, Freunde, Abrechnung, Einstellungen, Chat, Einladen, Blätter/Dialoge | offen | frei |
| R7 | Noch nicht maschinell geprüft: Flackern/Zwischenbilder (Bildvergleich Bild für Bild), Rückmeldung je Tipp ≤ 33 ms (G2), „deaktiviert mit Grund statt weglassen“ (G1), Layout springt nicht beim Ein-/Ausblenden (A5) | offen | frei |

## 1. Schutz vor Datenverlust und Schlüsselverlust (höchste Priorität, Nutzer 07.12.)
| Nr | Was | Stand | Weg |
|---|---|---|---|
| 1a | Empfängerseitige Regel gegen schreibende alte App-Versionen: auch in gesperrte Bons, auch Einträge ohne `wall`/`app` im Schema 2; optional Schlüsselwechsel | offen (Ursache: Angi und Alexis verloren Posten durch eine alte Version) | Freigabe |
| 1b | Schlüsselverlust verhindern: Pflicht-Sicherung (12 Wörter bestätigen), Relay-Sicherung, Passkey | teilweise (Relay-Sicherung mit Passwort gebaut, nicht zwingend) | Freigabe |
| 1c | Früheren Stand ansehen und gezielt übernehmen, inkl. Währung | **erledigt 07.12., live** (Register 39, 44); offen: Browser-Bild des Kastens „Bon“, Handy | – |

## 2. Verlauf (Nutzer 07.12.)
| 2a | Verlauf verständlich: „×4“, Umbenennen je Tastendruck als ein Eintrag, „Neuigkeiten“ lesbar und antippbar | teilweise: gebaut (Karte je Posten, Kette, Ergebnis statt Hin und Her), Browser-Bild und live fehlen; „Neuigkeiten“ lesbar noch offen | Entwurf A bestätigt 08.12. |
| 2b | Gemeinsamer, durchsichtiger Verlauf aller Mitglieder (wer, was, alt → neu) | offen | Entwurf |
| 2c | Änderung antippen → alt und neu vergleichen, bestätigen, Nachricht dazu (08.11. 11:25) | offen; Teile in 1c | Entwurf |

## 3. Bon-Ansicht umbauen (Register 27d, 26d, 36; am 14.11. fälschlich als erledigt gemeldet)
| 3a | Personen/Vorschläge belegen bis zu 4 Zeilen vor den Posten; Kopf wie Gruppenübersicht | gebaut 08.12. (Register 46–49); offen: Schlüssel im Bon nur nach Freigabe (5f) | – |

## 4. Messung auf echten Geräten (Nutzer: Leistung absolut kritisch, Android und iOS)
| 4a | iPhone/Safari am echten Gerät (08.11. 12:33, 21:15) – nur WebKit unter Linux gemessen | offen | Nutzer |
| 4b | S23 nach den letzten Änderungen neu messen (08.11. 22:00) | offen | Nutzer |
| 4c | Früherer Stand mit 400 Posten: Logik 39 ms, 6 Kästen gebaut (nur Testumgebung) | Browser/Handy offen | Nutzer |

## 5. Kleinere Lücken (❌ im Abgleich)
| 5a | Suche: Datumsbereich, gespeicherte Filter als Chips (07.11. 21:56) | offen | Entwurf |
| 5b | Eigene Reihenfolge auch für Posten (09.11. 13:05 Nr. 1) | offen (nur Rechnungen) | frei |
| 5c | Vorhängeschloss für ganze Gruppen (07.11. 22:14, 08.11. 00:13) | offen | Freigabe (Sync-Regel) |
| 5d | Sichtbarkeit „Posten geschwärzt“ (09.11. 19:04 Nr. 18) | offen | Entwurf |
| 5e | Wächter-Test gegen echte Namen im Repo (Datenschutz 09.11. 00:40) | offen | frei |
| 5f | Verknüpfung über Konto (uid) auch im Chat und in der Mitgliederliste (11.11. Nr. 25) | teilweise | frei |

## 6. Teilweise, am Bildschirm nie geprüft (◐ im Abgleich)
Platz/Lücken und Querverweise (08.11. 04:09) · „Bauhaus/Rams/Apple“-Gestaltung von Start, Profil, Einstellungen nie als Entwürfe vorgelegt (09.11.
09:22) · Einheitliche Abstände (09.11. 18:44 Nr. 4) · Weiße Seite nach App-Wechsel (Nr. 5) · Glocke pulsiert am Ziel (Nr. 13) · Kopf beim Blättern
(09.11. 13:05 Nr. 10) · Recht/Finanzierung (`docs/recht/`, Beschlüsse 08.11. 19:45 nicht umgesetzt).

## 7. Blockiert oder unentschieden (nicht jetzt)
| 7a | Konto-Sicherung per SMS/E-Mail, Passkey-Login, 2FA (08.11. 00:16/00:22) – braucht einen Server (Kosten, SIM-Tausch, Schreiben in fremden Dienst) | Freigabe + Entscheidung |
| 7b | Push bei geschlossener App: Freigabe da (14.11.), ntfy abgelehnt, Weg offen (`docs/recherche/2026-11-14-push.md`) | Klärung |
| 7c | Finanzbeschlüsse (Spendenbitte nach der Abrechnung, 08.11. 19:45) | Nutzer |

## 8. Pflege der Liste
- **Alt-Roadmap 11** (E2–E5, Blossom, Pfand/Rabatt, App-seitige Bilder) bleibt in STAND.md „Noch offen“ nur als Verweis; was davon noch fehlt, steht in `ABGLEICH-REGISTER.md`.
- APK ruht (Nutzer 09.11. 03:20, 11.11. 10:04): keine Android-Arbeit; Messung „Android“ heißt Browser auf dem Handy.
