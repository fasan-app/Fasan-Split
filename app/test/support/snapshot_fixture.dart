// SPDX-License-Identifier: MPL-2.0
// Made-up earlier and current state of a bill for the earlier-state tests and screenshots (no real people or receipts). MPL-2.0
import 'package:fasan_split/collab/lock_rules.dart';
import 'package:fasan_split/collab/lww.dart';
import 'package:fasan_split/collab/snapshot_compare.dart';

const anna = 'aa', ben = 'bb', cleo = 'cc';

Entry e(String k, Object? v, int ts, String a) => Entry(k, v, ts, a);
LwwDoc doc(String me, List<Entry> es) => LwwDoc(me)..merge(es);

/// Earlier: Ben entered at Pasta, Wein, Tiramisu and Wasser; Cleo at the Tiramisu.
List<Entry> earlier() => [
      e('p/pa', {'name': 'Anna', 'pos': 0}, 1, anna),
      e('p/pb', {'name': 'Ben', 'pos': 1}, 1, anna),
      e('p/pc', {'name': 'Cleo', 'pos': 2}, 1, anna),
      e('i/i1', {'name': 'Pasta', 'amount': 1200, 'qty': 1, 'pos': 0}, 2, anna),
      e('i/i2', {'name': 'Wein', 'amount': 2400, 'qty': 1, 'pos': 1}, 2, anna),
      e('i/i3', {'name': 'Tiramisu', 'amount': 650, 'qty': 1, 'pos': 2}, 2, anna),
      e('i/i4', {'name': 'Wasser', 'amount': 190, 'qty': 1, 'pos': 3, 'lock': ben}, 2, anna),
      e('i/i5', {'name': 'Brot', 'amount': 300, 'qty': 1, 'pos': 4}, 2, anna),
      e('s/i1/pb', 1, 3, ben),
      e('s/i2/pb', 1, 4, ben),
      e('s/i3/pc', 1, 5, cleo),
      e('s/i4/pb', 1, 6, ben),
      e('s/i5/pb', 1, 7, ben),
    ];

/// Now: Pasta renamed, dearer, and Ben is out and Anna in (one box, three kinds of change); only the price of the Wein changed;
/// the Tiramisu is locked by Anna and Cleo is out; the Wasser is deleted; the Brot is the same.
LwwDoc now() => doc(cleo, [
      ...earlier(),
      e('i/i1', {'name': 'Pasta groß', 'amount': 1500, 'qty': 1, 'pos': 0}, 20, anna),
      e('s/i1/pb', null, 21, anna),
      e('s/i1/pa', 1, 22, anna),
      e('i/i2', {'name': 'Wein', 'amount': 2800, 'qty': 1, 'pos': 1}, 23, anna),
      e('i/i3', {'name': 'Tiramisu', 'amount': 650, 'qty': 1, 'pos': 2, 'lock': anna}, 24, anna),
      e('s/i3/pc', null, 25, anna),
      e('i/i4', null, 26, anna),
      e('s/i4/pb', null, 27, anna),
    ]);

GroupedSnapshot grouped(LwwDoc n) {
  final rows = compareSnapshot(doc(anna, earlier()), n);
  return groupSnapshot(rows, n, lockBy: (k) => lockAllows(n, k, cleo) ? null : (n.get('meta/lock') as String? ?? ((n.get(k) as Map?)?['lock'] as String?) ?? (n.get('i/${itemOfKey(k)}') as Map?)?['lock'] as String?));
}


/// Same bill, but the earlier state still had the home currency and now it is in dollars with a rate (the currency box).
GroupedSnapshot groupedWithCurrency() {
  final then = doc(anna, [...earlier(), e('meta/currency', null, 8, anna)]);
  final n = doc(cleo, [...now().entries, e('meta/currency', 'USD', 30, anna), e('meta/rate', 0.92, 31, anna)]);
  return groupSnapshot(compareSnapshot(then, n), n);
}
