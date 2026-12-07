// SPDX-License-Identifier: MPL-2.0
// The comparison of an earlier state with many items must stay fast (made-up data only). MPL-2.0
import 'package:fasan_split/collab/service.dart' show UndoResult;
import 'package:fasan_split/collab/snapshot_compare.dart';
import 'package:fasan_split/ui/snapshot_compare_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/snapshot_fixture.dart';

void main() {
  test('400 items, 6 people: compare and group in well under a second', () {
    const n = 400;
    final people = [for (var p = 0; p < 6; p++) e('p/p$p', {'name': 'P$p', 'pos': p}, 1, anna)];
    final items = [for (var i = 0; i < n; i++) e('i/i$i', {'name': 'Posten $i', 'amount': 100 + i, 'qty': 1, 'pos': i}, 2, anna)];
    final shares = [for (var i = 0; i < n; i++) for (var p = 0; p < 6; p += 2) e('s/i$i/p$p', 1, 3, ben)];
    final then = doc(anna, [...people, ...items, ...shares]);
    final changed = [for (var i = 0; i < n; i += 2) e('i/i$i', {'name': 'Posten $i', 'amount': 200 + i, 'qty': 1, 'pos': i}, 9, anna), for (var i = 1; i < n; i += 5) e('s/i$i/p0', null, 10, anna)];
    final now = doc(cleo, [...people, ...items, ...shares, ...changed]);
    final sw = Stopwatch()..start();
    final g = groupSnapshot(compareSnapshot(then, now), now);
    sw.stop();
    expect(g.items.length, greaterThan(200));
    // ignore: avoid_print
    print('compare+group ${g.items.length} boxes: ${sw.elapsedMilliseconds} ms');
    expect(sw.elapsedMilliseconds, lessThan(1000));
  });

  testWidgets('screen with 400 changed items builds only the boxes on screen and stays quick', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    const n = 400;
    final items = [for (var i = 0; i < n; i++) e('i/i$i', {'name': 'Posten $i', 'amount': 100 + i, 'qty': 1, 'pos': i}, 2, anna)];
    final then = doc(anna, items);
    final changed = [for (var i = 0; i < n; i++) e('i/i$i', {'name': 'Posten $i', 'amount': 200 + i, 'qty': 1, 'pos': i}, 9, anna)];
    final now = doc(cleo, [...items, ...changed]);
    final g = groupSnapshot(compareSnapshot(then, now), now);
    final sw = Stopwatch()..start();
    await tester.pumpWidget(MaterialApp(home: SnapshotCompareScreen(title: 'Ben', when: '03.12., 14:05', grouped: g, lockOwner: (_) => '?', onTake: (_) => UndoResult.done)));
    await tester.pumpAndSettle();
    sw.stop();
    // ignore: avoid_print
    print('screen ${g.items.length} boxes: ${sw.elapsedMilliseconds} ms, built ${find.byType(Card).evaluate().length + find.byWidgetPredicate((w) => w.key.toString().contains('snap-box-')).evaluate().length} box widgets');
    expect(find.byWidgetPredicate((w) => w.key.toString().contains('snap-box-')).evaluate().length, lessThan(40));
  });
}
