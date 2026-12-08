// SPDX-License-Identifier: MPL-2.0
// Readable history on the screen (Nutzer 08.12.): card with the current name, merged lines, steps behind a tap. Made-up data only. MPL-2.0
import 'package:fasan_split/collab/bill_changes.dart';
import 'package:fasan_split/main.dart';
import 'package:fasan_split/state/store.dart';
import 'package:fasan_split/ui/history.dart';
import 'package:fasan_split/ui/scope.dart';
import 'package:fasan_ui/fasan_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('card: current name on top, rename chain, result of on/off, steps open and close', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final t = DateTime.now();
    ChangeLine nm(String a, String b) => ChangeLine('x', 'Item “$a” is now called “$b”', item: 'u1', d: {'k': ChangeKind.name, 'a': a, 'b': b, 'n': b});
    ChangeLine on(bool v) => ChangeLine('x', 'Ben', item: 'u1', d: {'k': v ? ChangeKind.on : ChangeKind.off, 'a': 'Ben', 'n': 'Cola 0,5'});
    ChangeRecord r(int s, ChangeLine l) => ChangeRecord(at: t.subtract(Duration(seconds: s)), group: 'x', billId: 'nb', title: 'Bar Erfunden', who: 'Hugo', whoKey: 'k1', lines: [l]);
    await tester.pumpWidget(SplitApp(
      store: BillStore.memory(),
      ui: FasanController(settings: const FasanSettings(reduceMotion: true)),
      home: Builder(builder: (c) {
        CollabScope.read(c).changeLog
          ..clear()
          ..addAll([r(0, on(true)), r(5, on(false)), r(10, on(true)), r(20, nm('Co', 'Cola 0,5')), r(25, nm('Cola', 'Co'))]);
        return const HistoryScreen.all();
      }),
    ));
    await tester.pumpAndSettle();
    final card = find.byKey(const Key('hist-card-u1'));
    expect(card, findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('Cola 0,5')), findsOneWidget, reason: 'the name now is the headline');
    expect(find.descendant(of: card, matching: find.text('Name: “Cola” → “Cola 0,5”')), findsOneWidget, reason: 'one chain, no „Co“');
    expect(find.descendant(of: card, matching: find.text('Ben added')), findsOneWidget, reason: 'on, off, on = on');
    expect(find.text('Ben removed'), findsNothing);
    expect(find.text('All 5 steps'), findsOneWidget);
    await tester.tap(find.byKey(const Key('hist-steps-u1')));
    await tester.pumpAndSettle();
    expect(find.textContaining('is now called “Co”'), findsOneWidget, reason: 'the single steps are there when opened');
    expect(find.text('Less'), findsOneWidget);
    await tester.tap(find.byKey(const Key('hist-steps-u1')));
    await tester.pumpAndSettle();
    expect(find.textContaining('is now called “Co”'), findsNothing);
  });
}
