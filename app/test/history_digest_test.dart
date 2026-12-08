// SPDX-License-Identifier: MPL-2.0
// Readable history (Nutzer 08.12.): renames merge to one chain, on/off again shows only the result, cards hang on the item uid.
import 'package:fasan_split/collab/bill_changes.dart';
import 'package:fasan_split/collab/history_digest.dart';
import 'package:flutter_test/flutter_test.dart';

ChangeLine nameL(String uid, String a, String b) => ChangeLine('Posten „$a“ heißt jetzt „$b“', 'x', item: uid, d: {'k': ChangeKind.name, 'a': a, 'b': b, 'n': b});
ChangeLine onL(String uid, String who, String item, bool on) => ChangeLine('$who ${on ? 'ein' : 'aus'}', 'x', item: uid, d: {'k': on ? ChangeKind.on : ChangeKind.off, 'a': who, 'n': item});
ChangeLine amtL(String uid, String n, int a, int b) => ChangeLine('$n: Betrag $a → $b', 'x', item: uid, d: {'k': ChangeKind.amount, 'a': '$a', 'b': '$b', 'n': n});
ChangeRecord rec(DateTime at, List<ChangeLine> lines, {String who = 'k1', String bill = 'b1'}) => ChangeRecord(at: at, group: 'g', billId: bill, title: 'Bar Erfunden', who: 'Hugo', whoKey: who, lines: lines);

void main() {
  final t = DateTime(2026, 12, 8, 21, 40);

  test('Umbenennen Tastendruck für Tastendruck: eine Kette Cola → Cola 0,5, Karte trägt den neuen Namen', () {
    final recs = [
      rec(t, [nameL('u1', 'Co', 'Cola 0,5')]),
      rec(t.subtract(const Duration(seconds: 3)), [nameL('u1', 'C', 'Co')]),
      rec(t.subtract(const Duration(seconds: 6)), [nameL('u1', 'Cola', 'C')]),
    ];
    final s = digestChanges(recs).single;
    final it = s.items.single;
    expect(it.uid, 'u1');
    expect(it.name, 'Cola 0,5');
    expect(it.lines.single.kind, ChangeKind.name);
    expect((it.lines.single.a, it.lines.single.b), ('Cola', 'Cola 0,5'));
    expect(it.steps.length, 3);
    expect(it.hasMore, isTrue);
  });

  test('aktueller Name aus dem Bon gewinnt, die Karte hängt an der uid auch nach großem Umbenennen', () {
    final recs = [
      rec(t, [nameL('u1', 'Cola', 'Fanta')]),
      rec(t.subtract(const Duration(minutes: 1)), [amtL('u2', 'Bier', 300, 350)]),
    ];
    final s = digestChanges(recs, currentName: (b, u) => u == 'u1' ? 'Fanta Orange' : null).single;
    expect({for (final i in s.items) i.uid: i.name}, {'u1': 'Fanta Orange', 'u2': 'Bier'});
  });

  test('Person an, aus, an: nur „eingetragen“; an, aus: nichts; aus, an: nichts', () {
    List<DigestLine> run(List<bool> ons) => digestChanges([
          for (var i = ons.length - 1; i >= 0; i--) rec(t.subtract(Duration(seconds: ons.length - i)), [onL('u1', 'Ben', 'Cola', ons[i])]),
        ]).single.items.single.lines;
    // list newest first: build chronological order a,b,c and reverse
    List<DigestLine> chrono(List<bool> c) => run(c.reversed.toList());
    final a = chrono([true, false, true]);
    expect([for (final l in a) l.kind], [ChangeKind.on]);
    expect(chrono([true, false]), isEmpty, reason: 'war vorher nicht drauf, ist es hinterher nicht: kein Ergebnis');
    expect(chrono([false, true]), isEmpty, reason: 'war vorher drauf, ist es hinterher: kein Ergebnis');
    expect([for (final l in chrono([false])) l.kind], [ChangeKind.off]);
  });

  test('Preis mehrfach geändert: erster alter und letzter neuer Wert; zurück auf den alten Wert: nichts', () {
    final s = digestChanges([
      rec(t, [amtL('u1', 'Bier', 330, 300)]),
      rec(t.subtract(const Duration(seconds: 5)), [amtL('u1', 'Bier', 300, 330)]),
    ]).single.items.single;
    expect(s.lines, isEmpty);
    final s2 = digestChanges([
      rec(t, [amtL('u1', 'Bier', 310, 350)]),
      rec(t.subtract(const Duration(seconds: 5)), [amtL('u1', 'Bier', 300, 310)]),
    ]).single.items.single;
    expect((s2.lines.single.a, s2.lines.single.b), ('300', '350'));
  });

  test('Sitzungen: gleiche Person und Bon dicht beieinander = eine, andere Person, anderer Bon oder große Pause = getrennt', () {
    final recs = [
      rec(t, [nameL('u1', 'a', 'b')]),
      rec(t.subtract(const Duration(minutes: 10)), [nameL('u2', 'c', 'd')]),
      rec(t.subtract(const Duration(minutes: 11)), [nameL('u3', 'e', 'f')], who: 'k2'),
      rec(t.subtract(const Duration(minutes: 12)), [nameL('u4', 'g', 'h')], who: 'k2', bill: 'b2'),
      rec(t.subtract(const Duration(hours: 5)), [nameL('u5', 'i', 'j')], who: 'k2', bill: 'b2'),
    ];
    final s = digestChanges(recs);
    expect([for (final x in s) x.items.length], [2, 1, 1, 1]);
  });

  test('alte Zeilen ohne Struktur bleiben Sätze, jeder Satz einmal; Zeilen ohne Posten stehen am Bon', () {
    final s = digestChanges([
      rec(t, [const ChangeLine('Cola: Menge 1 → 2', 'x', item: 'u1'), const ChangeLine('als fertig markiert', 'x')]),
      rec(t.subtract(const Duration(seconds: 4)), [const ChangeLine('Cola: Menge 1 → 2', 'x', item: 'u1'), const ChangeLine('als fertig markiert', 'x')]),
    ]).single;
    expect(s.items.single.lines.single.plain!.de, 'Cola: Menge 1 → 2');
    expect(s.items.single.name, isNull);
    expect([for (final l in s.billLines) l.de], ['als fertig markiert']);
  });

  test('Speichern und Laden: Struktur bleibt, alte Aufzeichnungen ohne Struktur laden weiter', () {
    final r = rec(t, [nameL('u1', 'Cola', 'Cola 0,5'), const ChangeLine('als fertig markiert', 'x')]);
    final back = ChangeRecord.decode(ChangeRecord.encode([r])).single;
    expect(back.lines[0].d, {'k': ChangeKind.name, 'a': 'Cola', 'b': 'Cola 0,5', 'n': 'Cola 0,5'});
    expect(back.lines[0].item, 'u1');
    expect(back.lines[1].d, isNull);
    final old = ChangeRecord.decode('[{"t":1,"g":"g","b":"b","n":"B","w":"W","k":"k","l":[["a","b","u1"],["c","d"]]}]').single;
    expect([old.lines[0].item, old.lines[0].d, old.lines[1].item], ['u1', null, null]);
  });
}
