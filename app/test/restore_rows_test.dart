// SPDX-License-Identifier: MPL-2.0
// Nutzer 07.12.: nur wissen, wo sich jemand eingetragen hat, und gezielt einzelne Posten zurückholen, ohne den ganzen Stand zu übernehmen.
// Prüft über den Dienst (Relay im Arbeitsspeicher, nichts geht nach draußen): Vergleich eines früheren Stands mit jetzt zeigt, wer wo
// eingetragen war; nur die gewählte Zeile kommt zurück, bei allen sichtbar. Erfundene Namen. MPL-2.0
import 'package:fasan_core/bill.dart';
import 'package:fasan_split/collab/keys.dart';
import 'package:fasan_split/collab/nostr.dart';
import 'package:fasan_split/collab/service.dart';
import 'package:fasan_split/collab/snapshot_compare.dart';
import 'package:fasan_split/state/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> settle([int ms = 1200]) => Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  test('Früheren Stand ansehen: wer war wo eingetragen; nur die gewählte Zeile kommt zurück', () async {
    SharedPreferences.setMockInitialValues({});
    final hub = MemoryRelayHub();
    final storeA = BillStore.memory()..me = 'Pia';
    final a = CollabService(store: storeA, vault: MemoryVault(), relayFactory: (_) => MemoryRelay(hub));
    await a.init();
    await a.setName('Pia');
    storeA.addGroup('G');
    storeA.upsert(Bill(id: 'b1', created: DateTime(2026, 12, 7), purpose: 'Testlokal', total: 1920, people: [Person('Pia', 0), Person('Rosa', 1)], items: [
      BillItem(name: 'Cola', amount: 960, qty: 2, shares: {0: 1, 1: 1}),
      BillItem(name: 'Törtchen', amount: 960, qty: 4, shares: {0: 1}),
    ])
      ..group = 'G');
    final g = await a.shareLocalGroup('G');
    final link = g.invitations!.create().link;
    await settle();

    final storeB = BillStore.memory()..me = 'Rosa';
    final b = CollabService(store: storeB, vault: MemoryVault(), relayFactory: (_) => MemoryRelay(hub));
    await b.init();
    expect(await b.join(link, 'Rosa'), isNull);
    for (var i = 0; i < 20 && storeB.bills.isEmpty; i++) {
      await settle(300);
    }
    // Rosa trägt sich auch beim Törtchen ein: ihr Stand liegt danach beim Relay
    storeB.bills.single.its.last.shares[1] = 1;
    storeB.upsert(storeB.bills.single);
    await settle();
    expect(storeA.bills.single.its.last.shares[1], 1, reason: 'Eintrag ist bei Pia angekommen');

    // später trägt ein anderes Gerät (hier Pia) Rosa bei beiden Posten wieder aus
    final billA = storeA.bills.single;
    billA.its.first.shares.remove(1);
    billA.its.last.shares.remove(1);
    storeA.upsert(billA);
    await settle();
    expect(storeB.bills.single.its.last.shares[1], isNull, reason: 'die Austragung ist angekommen');

    final snaps = await a.snapshotsOfBill(storeA.bills.single);
    final byRosa = snaps.firstWhere((s) => a.snapshotWho(storeA.bills.single, s) == 'Rosa');
    final rows = a.compareWithSnapshot(storeA.bills.single, byRosa);
    final rosaRows = rows.where((r) => r.personName == 'Rosa' && r.kind == SnapshotKind.share).toList();
    expect([for (final r in rosaRows) [r.itemName, r.status.name]], [
      ['Cola', 'goneNow'],
      ['Törtchen', 'goneNow'],
    ]);
    // Ansehen schreibt nichts: nach dem Vergleich ist alles wie vorher
    expect(storeA.bills.single.its.first.shares[1], isNull);

    // nur die Cola-Zeile zurück
    expect(a.restoreRows(storeA.bills.single, [rosaRows.first]), UndoResult.done);
    await settle();
    for (final s in [storeA, storeB]) {
      expect(s.bills.single.its.first.shares[1], 1, reason: 'Cola: Rosa wieder eingetragen, bei allen');
      expect(s.bills.single.its.last.shares[1], isNull, reason: 'Törtchen: nicht gewählt, bleibt');
    }
    // dieselbe Zeile noch einmal: nichts mehr zu tun
    final again = a.compareWithSnapshot(storeA.bills.single, byRosa).where((r) => r.personName == 'Rosa' && r.itemName == 'Cola' && r.kind == SnapshotKind.share);
    expect(a.restoreRows(storeA.bills.single, again.toList()), UndoResult.nothing);
    a.dispose();
    b.dispose();
  });
}
