// SPDX-License-Identifier: MPL-2.0
// The earlier-state screen: one box per item, ticks, button count, locked and deleted boxes, the short text with „Mehr“.
// Made-up data only (test/support/snapshot_fixture.dart). MPL-2.0
import 'package:fasan_split/collab/service.dart' show UndoResult;
import 'package:fasan_split/collab/snapshot_compare.dart';
import 'package:fasan_split/main.dart';
import 'package:fasan_split/state/store.dart';
import 'package:fasan_split/ui/snapshot_compare_screen.dart';
import 'package:fasan_ui/fasan_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/snapshot_fixture.dart';

void main() {
  Future<List<SnapshotRow>> pump(WidgetTester tester, {List<List<SnapshotRow>>? taken}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final n = now();
    final g = grouped(n);
    final ui = FasanController(settings: const FasanSettings(reduceMotion: true));
    await tester.pumpWidget(SplitApp(
      store: BillStore.memory(),
      ui: ui,
      home: SnapshotCompareScreen(
        title: 'Ben',
        when: '03.12., 14:05',
        grouped: g,
        lockOwner: (p) => p == anna ? 'Anna' : '?',
        onTake: (rows) {
          taken?.add(rows);
          return UndoResult.done;
        },
        onTakeAll: () {},
      ),
    ));
    await tester.pumpAndSettle();
    return g.takeable.toList();
  }

  testWidgets('boxes: changes per item together, locked without tick, deleted not ticked, unchanged counted', (tester) async {
    await pump(tester);
    // Pasta: name, price and share in ONE box
    expect(find.byKey(const ValueKey('snap-box-i1')), findsOneWidget);
    expect(find.textContaining('Pasta groß'), findsWidgets);
    expect(find.text('Price'), findsWidgets);
    expect(find.textContaining('15.00', findRichText: true), findsOneWidget);
    // price alone at the Wein: one line, headed by the item
    expect(find.byKey(const ValueKey('snap-box-i2')), findsOneWidget);
    // locked: reason with the owner, no row to tick
    expect(find.textContaining('Locked by Anna'), findsOneWidget);
    expect(find.byKey(const ValueKey('snap-row-s/i3/pc#share')), findsNothing);
    // deleted: marked, back-line with price and who
    expect(find.text('deleted'), findsOneWidget);
    expect(find.textContaining('1.90'), findsWidgets);
    expect(find.byKey(const ValueKey('snap-unchanged')), findsOneWidget);
    expect(find.text('Items without change hidden: 1'), findsOneWidget);
    // button counts ticked lines: Pasta 3 + Wein 1 = 4 in 2 items (the deleted one is not ticked, the locked one cannot be)
    expect(find.text('Take over 4 changes in 2 items'), findsOneWidget);
  }, skip: false);

  testWidgets('taking over passes exactly the ticked rows; unticking a line removes it', (tester) async {
    final taken = <List<SnapshotRow>>[];
    await pump(tester, taken: taken);
    await tester.tap(find.byKey(const ValueKey('snap-row-i/i1#itemName')));
    await tester.pumpAndSettle();
    expect(find.text('Take over 3 changes in 2 items'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('snap-take')));
    await tester.pumpAndSettle();
    expect(taken, hasLength(1));
    expect({for (final r in taken.single) r.id}, {'i/i1#itemAmount', 's/i1/pb#share', 'i/i2#itemAmount'});
  });

  testWidgets('the explanation is one line, longer on „Mehr“', (tester) async {
    await pump(tester);
    expect(find.byKey(const ValueKey('snap-long')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('snap-more')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('snap-long')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('snap-more')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('snap-long')), findsNothing);
  });

  testWidgets('a deleted item is ticked by its box and counts once, however many shares come with it', (tester) async {
    final taken = <List<SnapshotRow>>[];
    await pump(tester, taken: taken);
    await tester.tap(find.descendant(of: find.byKey(const ValueKey('snap-box-i4')), matching: find.byType(InkResponse)).first);
    await tester.pumpAndSettle();
    expect(find.text('Take over 5 changes in 3 items'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('snap-take')));
    await tester.pumpAndSettle();
    // the entry itself and its share go together
    expect({for (final r in taken.single) r.id}.containsAll({'i/i4#itemBack', 's/i4/pb#share'}), isTrue);
  });

  testWidgets('currency of the whole bill: its own box „Bill“, home → USD, one tick, with the note', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final taken = <List<SnapshotRow>>[];
    await tester.pumpWidget(SplitApp(
      store: BillStore.memory(),
      ui: FasanController(settings: const FasanSettings(reduceMotion: true)),
      home: SnapshotCompareScreen(
        title: 'Ben',
        when: '03.12., 14:05',
        grouped: groupedWithCurrency(),
        lockOwner: (_) => '?',
        onTake: (rows) {
          taken.add(rows);
          return UndoResult.done;
        },
        home: 'EUR',
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('snap-box-currency')), findsOneWidget);
    expect(find.text('Currency'), findsOneWidget);
    expect(find.textContaining('EUR', findRichText: true), findsWidgets);
    expect(find.textContaining('USD', findRichText: true), findsWidgets);
    expect(find.textContaining('Applies to every item of the bill'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('snap-row-meta/currency#currency')));
    await tester.pumpAndSettle();
    // ticked from the start like every other free box
    await tester.tap(find.byKey(const ValueKey('snap-take')));
    await tester.pumpAndSettle();
    expect(taken.single.map((r) => r.kind), contains(SnapshotKind.currency));
  });
}
