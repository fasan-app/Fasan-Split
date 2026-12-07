// SPDX-License-Identifier: MPL-2.0
// Earlier state vs. now, per item: name, price, quantity, deleted items, padlocks, and taking single fields back.
// Only made-up names and amounts (no real people or receipts). MPL-2.0
import 'package:fasan_split/collab/lock_rules.dart';
import 'package:fasan_split/collab/snapshot_compare.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/snapshot_fixture.dart';

void main() {
  test('one box per item with all its changes, the same items only counted', () {
    final g = grouped(now());
    expect([for (final i in g.items) '${i.name}|${i.deleted}|${i.lockBy}|${[for (final r in i.rows) r.kind.name].join(',')}'], [
      'Pasta groß|false|null|itemName,itemAmount,share',
      'Wein|false|null|itemAmount',
      'Tiramisu|false|aa|share',
      'Wasser|true|null|itemBack,share',
    ]);
    expect(g.unchangedItems, 1); // Brot
    expect(g.takeable.every((r) => r.itemUid != 'i3'), isTrue); // the locked box is not takeable
  });

  test('a price alone is one row of its item, with the old and the new value', () {
    final wein = grouped(now()).items.firstWhere((i) => i.uid == 'i2');
    expect(wein.rows, hasLength(1));
    expect([wein.rows.single.kind, wein.rows.single.then, wein.rows.single.now], [SnapshotKind.itemAmount, 2400, 2800]);
    expect(wein.name, 'Wein');
  });

  test('taking back only the price keeps the new name and quantity', () {
    final n = now();
    final rows = grouped(n).items.firstWhere((i) => i.uid == 'i1').rows.where((r) => r.kind == SnapshotKind.itemAmount).toList();
    expect(applySnapshotRows(n, rows), isEmpty);
    expect(n.get('i/i1'), {'name': 'Pasta groß', 'amount': 1200, 'qty': 1, 'pos': 0});
    expect(n.get('s/i1/pa'), 1); // the share of the others is untouched
  });

  test('name and price together are one write; the share row is separate', () {
    final n = now();
    final rows = grouped(n).items.firstWhere((i) => i.uid == 'i1').rows;
    expect(snapshotOps(rows.where((r) => r.kind != SnapshotKind.share)), hasLength(1));
    expect(applySnapshotRows(n, rows), isEmpty);
    expect(n.get('i/i1'), {'name': 'Pasta', 'amount': 1200, 'qty': 1, 'pos': 0});
    expect(n.get('s/i1/pb'), 1);
  });

  test('a deleted item comes back with its shares, without the padlock it had', () {
    final n = now();
    final box = grouped(n).items.firstWhere((i) => i.uid == 'i4');
    expect(applySnapshotRows(n, box.rows), isEmpty);
    expect(n.get('i/i4'), {'name': 'Wasser', 'amount': 190, 'qty': 1, 'pos': 3});
    expect(n.get('s/i4/pb'), 1);
  });

  test('a price changed again since is left alone', () {
    final n = now();
    final rows = grouped(n).items.firstWhere((i) => i.uid == 'i2').rows;
    n.set('i/i2', {'name': 'Wein', 'amount': 3100, 'qty': 1, 'pos': 1});
    expect(applySnapshotRows(n, rows), ['i/i2']);
    expect((n.get('i/i2') as Map)['amount'], 3100);
  });

  test('a locked item refuses the price of somebody else', () {
    final n = now();
    n.set('i/i2', {'name': 'Wein', 'amount': 2800, 'qty': 1, 'pos': 1, 'lock': anna});
    final rows = compareSnapshot(doc(anna, earlier()), n).where((r) => r.kind == SnapshotKind.itemAmount && r.itemUid == 'i2').toList();
    expect(applySnapshotRows(n, rows, allow: (k) => lockAllows(n, k, cleo)), ['i/i2']);
    expect((n.get('i/i2') as Map)['amount'], 2800);
  });

  test('nothing changed: no box, nothing to take', () {
    final g = groupSnapshot(compareSnapshot(doc(anna, earlier()), doc(anna, earlier())), doc(anna, earlier()));
    expect(g.items, isEmpty);
    expect(g.unchangedItems, 5); // the five items with a share entered
  });
}
