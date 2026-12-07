// SPDX-License-Identifier: MPL-2.0
// Compare an earlier state with the state now: who entered where, what is still there, and taking single rows back.
// Only made-up names and amounts (no real people or receipts). MPL-2.0
import 'package:fasan_split/collab/lock_rules.dart';
import 'package:fasan_split/collab/lww.dart';
import 'package:fasan_split/collab/snapshot_compare.dart';
import 'package:flutter_test/flutter_test.dart';

const anna = 'aa', ben = 'bb', cleo = 'cc', stale = 'dd'; // public keys of the writers (short on purpose)

LwwDoc doc(String me, List<Entry> es) => LwwDoc(me)..merge(es);

Entry e(String k, Object? v, int ts, String a) => Entry(k, v, ts, a);

/// The state a member published earlier: three people, three items; Ben entered himself at the pasta and the wine, Cleo at the
/// dessert, Anna paid.
List<Entry> earlier() => [
      e('p/pa', {'name': 'Anna', 'pos': 0}, 1, anna),
      e('p/pb', {'name': 'Ben', 'pos': 1}, 1, anna),
      e('p/pc', {'name': 'Cleo', 'pos': 2}, 1, anna),
      e('i/i1', {'name': 'Pasta', 'amount': 1200, 'pos': 0}, 2, anna),
      e('i/i2', {'name': 'Wein', 'amount': 2400, 'pos': 1}, 2, anna),
      e('i/i3', {'name': 'Tiramisu', 'amount': 650, 'pos': 2}, 2, anna),
      e('s/i1/pb', 1, 3, ben),
      e('s/i2/pb', 1, 4, ben),
      e('s/i2/pa', 1, 5, anna),
      e('s/i3/pc', 1, 6, cleo),
      e('sv/i3/pa', cleo, 7, cleo),
      e('s/i1/pa', null, 8, anna), // removed then: not a row
      e('meta/payer', 'pa', 9, anna),
    ];

void main() {
  test('lists what was entered then, in bill order, with names; removed entries are no rows', () {
    final rows = compareSnapshot(doc(anna, earlier()), doc(anna, earlier()));
    expect([for (final r in rows) '${r.itemName ?? '-'}|${r.personName ?? '-'}|${r.kind.name}'], [
      'Pasta|Ben|share',
      'Wein|Anna|share',
      'Wein|Ben|share',
      'Tiramisu|Anna|maybe',
      'Tiramisu|Cleo|share',
      '-|Anna|payer',
    ]);
  });

  test('author filter keeps only what that key wrote', () {
    final rows = compareSnapshot(doc(anna, earlier()), doc(anna, earlier()), author: ben);
    expect([for (final r in rows) r.key], ['s/i1/pb', 's/i2/pb']);
    expect(rows.every((r) => r.author == ben), isTrue);
    expect(authorsOf(doc(anna, earlier()), doc(anna, earlier())), {ben: 2, anna: 2, cleo: 2});
  });

  test('status: same, different value, gone now', () {
    final now = doc(anna, [
      ...earlier(),
      e('s/i1/pb', 2, 20, stale), // changed value
      e('s/i2/pb', null, 21, stale), // removed by an old device
    ]);
    final rows = {for (final r in compareSnapshot(doc(anna, earlier()), now, author: ben)) r.key: r};
    expect(rows['s/i1/pb']!.status, SnapshotStatus.differs);
    expect(rows['s/i1/pb']!.then, 1);
    expect(rows['s/i1/pb']!.now, 2);
    expect(rows['s/i2/pb']!.status, SnapshotStatus.goneNow);
    final same = compareSnapshot(doc(anna, earlier()), doc(anna, earlier()), author: cleo);
    expect(same.every((r) => r.status == SnapshotStatus.same), isTrue);
  });

  test('names fall back to the current state when the earlier one lacks them', () {
    final then = doc(anna, [e('s/i9/pz', 1, 3, ben)]);
    final now = doc(anna, [e('i/i9', {'name': 'Salat', 'pos': 0}, 2, anna), e('p/pz', {'name': 'Dora', 'pos': 0}, 2, anna)]);
    final r = compareSnapshot(then, now).single;
    expect([r.itemName, r.personName], ['Salat', 'Dora']);
  });

  test('taking rows back: only the chosen ones, nothing else is touched', () {
    // an old device overwrote Ben\'s two entries and added junk elsewhere
    final now = doc(anna, [
      ...earlier(),
      e('s/i1/pb', null, 20, stale),
      e('s/i2/pb', 3, 21, stale),
      e('s/i3/pc', 5, 22, stale),
    ]);
    final rows = compareSnapshot(doc(anna, earlier()), now, author: ben);
    final skipped = applySnapshotRows(now, rows.where((r) => r.key == 's/i1/pb'));
    expect(skipped, isEmpty);
    expect(now.get('s/i1/pb'), 1); // taken back
    expect(now.get('s/i2/pb'), 3); // not chosen: stays
    expect(now.get('s/i3/pc'), 5); // someone else\'s entry: stays
    expect(now.entry('s/i1/pb')!.author, anna); // as a new change of this device, nothing deleted
  });

  test('a key that changed again since is skipped, not overwritten', () {
    final now = doc(anna, [...earlier(), e('s/i2/pb', 3, 21, stale)]);
    final rows = compareSnapshot(doc(anna, earlier()), now, author: ben).where((r) => r.key == 's/i2/pb').toList();
    now.apply(e('s/i2/pb', 4, 30, cleo)); // somebody changed it after the rows were listed
    final skipped = applySnapshotRows(now, rows);
    expect(skipped, ['s/i2/pb']);
    expect(now.get('s/i2/pb'), 4);
  });

  test('padlocks hold: a locked item is not changed by somebody else', () {
    final now = doc(cleo, [
      ...earlier(),
      e('i/i1', {'name': 'Pasta', 'amount': 1200, 'pos': 0, 'lock': anna}, 30, anna),
      e('s/i1/pb', 2, 31, anna),
    ]);
    final rows = compareSnapshot(doc(anna, earlier()), now, author: ben).where((r) => r.key == 's/i1/pb').toList();
    final skipped = applySnapshotRows(now, rows, allow: (k) => lockAllows(now, k, cleo));
    expect(skipped, ['s/i1/pb']);
    expect(now.get('s/i1/pb'), 2);
  });

  test('rows that are already the same need no change', () {
    final d = doc(anna, earlier());
    expect(snapshotOps(compareSnapshot(doc(anna, earlier()), d)), isEmpty);
    final before = d.fingerprint;
    expect(applySnapshotRows(d, compareSnapshot(doc(anna, earlier()), d)), isEmpty);
    expect(d.fingerprint, before);
  });
}
