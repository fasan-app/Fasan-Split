// SPDX-License-Identifier: MPL-2.0
// Currency of the whole bill in the earlier-state comparison: its own box, „alt → neu“, currency and rate go back together.
// Only made-up names and amounts (no real people or receipts). MPL-2.0
import 'package:fasan_split/collab/lww.dart';
import 'package:fasan_split/collab/snapshot_compare.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/snapshot_fixture.dart';

LwwDoc _now(List<Entry> extra) => doc(cleo, [...earlier(), ...extra]);

GroupedSnapshot _group(LwwDoc then, LwwDoc n) => groupSnapshot(compareSnapshot(then, n), n);

void main() {
  test('home currency then, dollars now: one currency box with „home → USD“', () {
    final then = doc(cleo, [...earlier(), e('meta/currency', null, 8, anna)]);
    final n = _now([e('meta/currency', 'USD', 30, anna), e('meta/rate', 0.92, 31, anna), e('meta/rateDate', 1700000000000, 32, anna)]);
    final box = _group(then, n).items.single;
    expect(box.isCurrency, isTrue);
    expect(box.uid, isNull);
    expect([box.rows.single.kind, box.rows.single.then, box.rows.single.now], [SnapshotKind.currency, '', 'USD']);
  });

  test('taking it back sets the home currency and removes the rate that went with the dollars', () {
    final then = doc(cleo, [...earlier(), e('meta/currency', null, 8, anna)]);
    final n = _now([e('meta/currency', 'USD', 30, anna), e('meta/rate', 0.92, 31, anna), e('meta/rateDate', 1700000000000, 32, anna)]);
    final rows = _group(then, n).items.single.rows;
    expect(snapshotOps(rows).map((o) => o.key), ['meta/currency', 'meta/rate', 'meta/rateDate']);
    expect(applySnapshotRows(n, rows), isEmpty);
    expect([n.get('meta/currency'), n.get('meta/rate'), n.get('meta/rateDate')], [null, null, null]);
  });

  test('dollars then, pounds now: the earlier rate comes back with the earlier currency', () {
    final then = doc(cleo, [...earlier(), e('meta/currency', 'USD', 8, anna), e('meta/rate', 0.92, 9, anna)]);
    final n = _now([e('meta/currency', 'GBP', 30, anna), e('meta/rate', 1.17, 31, anna)]);
    final rows = _group(then, n).items.single.rows;
    expect([rows.single.then, rows.single.now], ['USD', 'GBP']);
    expect(applySnapshotRows(n, rows), isEmpty);
    expect([n.get('meta/currency'), n.get('meta/rate')], ['USD', 0.92]);
  });

  test('same currency: no box and nothing counted as an item', () {
    final then = doc(cleo, [...earlier(), e('meta/currency', 'USD', 8, anna)]);
    final n = _now([e('meta/currency', 'USD', 8, anna)]);
    final g = _group(then, n);
    expect(g.items, isEmpty);
    expect(g.unchangedItems, 5); // the five items of the fixture, not the bill-level facts
  });

  test('currency box comes before the payer box and is a bill-level box, not an item', () {
    final then = doc(cleo, [...earlier(), e('meta/currency', null, 8, anna), e('meta/payer', 'pa', 8, anna)]);
    final n = _now([e('meta/currency', 'USD', 30, anna), e('meta/payer', 'pb', 31, anna)]);
    final g = _group(then, n);
    expect([for (final i in g.items) i.isCurrency ? 'currency' : i.uid ?? 'payer'], ['currency', 'payer']);
    expect(g.unchangedItems, 5);
  });

  test('a currency changed again since is left alone', () {
    final then = doc(cleo, [...earlier(), e('meta/currency', null, 8, anna)]);
    final n = _now([e('meta/currency', 'USD', 30, anna)]);
    final rows = _group(then, n).items.single.rows;
    n.set('meta/currency', 'GBP'); // somebody else changes it while the screen is open
    expect(applySnapshotRows(n, rows), contains('meta/currency'));
    expect(n.get('meta/currency'), 'GBP');
  });
}
