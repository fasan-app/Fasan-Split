// SPDX-License-Identifier: MPL-2.0
// Stresstest Bon-Ansicht A4 (Nutzer 08.12.): 0/1/2/8/30 Personen, sehr lange Namen, riesige Summe, Schrift 200 %, 320 dp breit,
// 400 Posten, ohne Summe, gesperrte Rechnung. Nur erfundene Namen. Erwartung: kein Überlauf, keine Ausnahme, Personenzeile ≤ 1 Zeile. MPL-2.0
import 'package:fasan_core/bill.dart';
import 'package:fasan_split/main.dart';
import 'package:fasan_split/state/store.dart';
import 'package:fasan_split/ui/flow.dart';
import 'package:fasan_ui/fasan_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Bill _bill(int persons, {int items = 3, int? total = 4000, String purpose = 'Strandbar Erfunden', String longNames = ''}) => Bill(
      id: 'st$persons',
      created: DateTime(2026, 12, 8),
      purpose: purpose,
      total: total,
      items: [for (var i = 0; i < items; i++) BillItem(name: 'Posten $i', amount: 100 + i)],
      people: [for (var i = 0; i < persons; i++) Person('Person$i$longNames', i)],
    );

Future<void> _pump(WidgetTester tester, Bill b, {double w = 360, double h = 780, double scale = 1}) async {
  tester.view.physicalSize = Size(w * 2, h * 2);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final s = BillStore.memory()..upsert(b);
  await tester.pumpWidget(MediaQuery(
    data: MediaQueryData(size: Size(w, h), textScaler: TextScaler.linear(scale)),
    child: SplitApp(store: s, ui: FasanController(settings: const FasanSettings(reduceMotion: true)), home: ReviewScreen(bill: b)),
  ));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final n in [0, 1, 2, 8, 30]) {
    for (final cfg in const [(360.0, 1.0), (320.0, 1.0), (360.0, 2.0), (320.0, 2.0)]) {
      testWidgets('$n Personen, ${cfg.$1.toInt()} dp, Schrift ${(cfg.$2 * 100).toInt()} %: kein Überlauf, Personenzeile eine Zeile, Sheet öffnet', (tester) async {
        final b = _bill(n, longNames: n == 8 ? ' Ehemalige Doppelname-Beispielfrau' : '');
        await _pump(tester, b, w: cfg.$1, scale: cfg.$2);
        expect(tester.takeException(), isNull);
        if (n > 0) {
          final h = tester.getSize(find.byKey(const ValueKey('members-row'))).height;
          expect(h, lessThan(48 * cfg.$2 + 24), reason: 'one line only');
          await tester.tap(find.byKey(const ValueKey('members-row')));
          await tester.pumpAndSettle();
          expect(find.byKey(const ValueKey('members-done')), findsOneWidget);
          expect(tester.takeException(), isNull);
          if (n >= 10) expect(find.byKey(const ValueKey('members-search')), findsOneWidget);
        } else {
          expect(find.byKey(const ValueKey('add-person')), findsOneWidget);
        }
      });
    }
  }

  testWidgets('Sehr langer Name, riesige Summe, 200 % Schrift, 320 dp: Kopf läuft nicht über', (tester) async {
    final b = _bill(2, total: 99999999, purpose: 'Ein sehr langer erfundener Bonname der über mehrere Zeilen laufen muss und trotzdem nichts verdrängt');
    await _pump(tester, b, w: 320, scale: 2);
    expect(tester.takeException(), isNull);
    expect(tester.getTopRight(find.byKey(const ValueKey('bill-total'))).dx, lessThanOrEqualTo(320));
  });

  testWidgets('Ohne Summe: Summe der Posten bleibt sichtbar, Name leer zeigt „What for?“ grau', (tester) async {
    final b = _bill(2, total: null, purpose: '');
    await _pump(tester, b);
    expect(find.byKey(const ValueKey('items-sum')), findsOneWidget);
    expect(find.text('What for?'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('400 Posten: Aufbau und Öffnen des Blattes bleiben schnell', (tester) async {
    final b = _bill(8, items: 400);
    final sw = Stopwatch()..start();
    await _pump(tester, b);
    final build = sw.elapsedMilliseconds;
    sw.reset();
    await tester.tap(find.byKey(const ValueKey('members-row')));
    await tester.pumpAndSettle();
    final sheet = sw.elapsedMilliseconds;
    // headless debug build on 2 cores: a loose bound that still catches an accidental O(n²) per frame
    expect(build, lessThan(6000), reason: 'build ms');
    expect(sheet, lessThan(2000), reason: 'sheet ms');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Alle 30 Personen entfernen und zurückholen: Zahlen bleiben gleich, nie eine Ausnahme', (tester) async {
    final b = _bill(30);
    for (var i = 0; i < b.ps.length; i++) {
      b.its[i % b.its.length].shares[i] = 1;
    }
    final before = [for (final it in b.its) Map.of(it.shares)];
    final removed = <RemovedPerson>[];
    while (b.ps.isNotEmpty) {
      removed.add(b.removePersonKeep(b.ps.length - 1)!);
    }
    for (final r in removed.reversed) {
      b.restorePerson(r);
    }
    expect(b.ps.length, 30);
    expect([for (final it in b.its) it.shares], before);
  });
}
