// SPDX-License-Identifier: MPL-2.0
// Bon-Ansicht A4 (Nutzer 08.12.): Miniatur im Kopf, Name mit Übernehmen/Abbrechen, Personen in EINER Zeile, Blatt „Beteiligte“,
// Entfernen mit Rückfrage und „Rückgängig“ (gleiche Person, gleiche Anteile), Summe der Posten nur bei Abweichung. MPL-2.0
import 'package:fasan_core/bill.dart';
import 'package:fasan_split/main.dart';
import 'package:fasan_split/state/store.dart';
import 'package:fasan_split/ui/flow.dart';
import 'package:fasan_ui/fasan_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'people_helpers.dart';

Bill _bill({List<String> people = const [], int? total = 4000}) => Bill(
      id: 'a4',
      created: DateTime(2026, 12, 8),
      purpose: 'Strandbar Erfunden',
      total: total,
      items: [BillItem(name: 'Pizza', amount: 2400), BillItem(name: 'Wein', amount: 1600)],
      people: [for (final (i, n) in people.indexed) Person(n, i)],
    );

Future<BillStore> _pump(WidgetTester tester, Bill b) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  final s = BillStore.memory()..upsert(b);
  await tester.pumpWidget(SplitApp(store: s, ui: FasanController(settings: const FasanSettings(reduceMotion: true)), home: ReviewScreen(bill: b)));
  await tester.pumpAndSettle();
  return s;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Kopf: Miniatur statt Bon-Symbol in der Leiste, keine Beschriftungen, Summe rechts', (tester) async {
    final b = _bill(people: ['Anna', 'Jo']);
    await _pump(tester, b);
    expect(find.byKey(const ValueKey('bill-mini')), findsOneWidget);
    expect(find.byTooltip('Receipt'), findsNothing, reason: 'the receipt symbol left the top bar');
    expect(find.text('Strandbar Erfunden'), findsOneWidget);
    expect(find.text('What for?'), findsNothing, reason: 'no label above the name');
    final nameX = tester.getTopLeft(find.byKey(const ValueKey('bill-name'))).dx, totalR = tester.getTopRight(find.byKey(const ValueKey('bill-total'))).dx;
    expect(nameX, lessThan(tester.view.physicalSize.width / tester.view.devicePixelRatio / 2));
    expect(totalR, greaterThan(tester.view.physicalSize.width / tester.view.devicePixelRatio - 40), reason: 'the total sits flush right');
  });

  testWidgets('Name ändern: Abbrechen lässt ihn, Übernehmen schreibt ihn (ein Schritt)', (tester) async {
    final b = _bill(people: ['Anna', 'Jo']);
    await _pump(tester, b);
    await tester.tap(find.byKey(const ValueKey('bill-name')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('name-field')), 'Strandbar Neu');
    await tester.tap(find.byKey(const ValueKey('name-cancel')));
    await tester.pumpAndSettle();
    expect(b.purpose, 'Strandbar Erfunden');
    await tester.tap(find.byKey(const ValueKey('bill-name')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('name-field')), 'Strandbar Neu');
    await tester.tap(find.byKey(const ValueKey('name-apply')));
    await tester.pumpAndSettle();
    expect(b.purpose, 'Strandbar Neu');
    expect(find.text('Strandbar Neu'), findsOneWidget);
  });

  testWidgets('Personen: höchstens eine Zeile, auch bei 12 Personen; Blatt zeigt alle, Suche ab 10', (tester) async {
    final b = _bill(people: [for (var i = 0; i < 12; i++) 'Person$i']);
    await _pump(tester, b);
    final row = tester.getSize(find.byKey(const ValueKey('members-row')));
    expect(row.height, lessThan(70), reason: 'one line, not a wrapped block');
    expect(find.text('12 people'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('members-row')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('members-search')), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('members-search')), 'person11');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('member-11')), findsOneWidget);
    expect(find.byKey(const ValueKey('member-0')), findsNothing);
  });

  testWidgets('Entfernen: Rückfrage nennt Folgen, Abbrechen ändert nichts, Rückgängig stellt Person und Anteile her', (tester) async {
    final b = _bill(people: ['Anna', 'Jo']);
    b.its[0].shares = {0: 1, 1: 1};
    b.its[1].shares = {0: 1};
    b.payer = 0;
    await _pump(tester, b);
    final before = [for (final i in b.its) Map.of(i.shares)];
    await personMenu(tester, 0);
    await tester.tap(find.text('Remove from receipt'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Anna has 2 items'), findsOneWidget, reason: 'the consequences are named');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(b.ps.map((p) => p.name), ['Anna', 'Jo']);
    await personMenu(tester, 0);
    await tester.tap(find.text('Remove from receipt'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('remove-confirm')));
    await tester.pumpAndSettle();
    expect(b.ps.map((p) => p.name), ['Jo']);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(b.ps.map((p) => p.name), ['Anna', 'Jo']);
    expect([for (final i in b.its) i.shares], before, reason: 'same person, same shares');
    expect(b.payer, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Summe der Posten erscheint nur, wenn sie vom Bon abweicht', (tester) async {
    final b = _bill(people: ['Anna', 'Jo']);
    await _pump(tester, b);
    expect(find.byKey(const ValueKey('items-sum')), findsNothing, reason: 'items add up to the total: nothing extra shown');
    b.total = 5000;
    await _pump(tester, b);
    expect(find.byKey(const ValueKey('items-sum')), findsOneWidget);
  });
}
