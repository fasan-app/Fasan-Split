// SPDX-License-Identifier: MPL-2.0
// Removing a person and „Rückgängig“ (Nutzer 08.12.): same uid, same shares, payer and paid amount come back. Made-up data only. MPL-2.0
import 'package:fasan_core/bill.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Bill make() {
    final b = Bill(id: 'b1', created: DateTime(2026, 12, 8), purpose: 'Strandbar Erfunden', total: 3000);
    b.ps.addAll([Person('Pia', 0), Person('Lena', 1), Person('Ben', 2)]);
    b.its.addAll([
      BillItem(name: 'Pizza', amount: 1400, shares: {0: 1, 1: 1}),
      BillItem(name: 'Wein', amount: 1000, shares: {1: 1, 2: 1}, maybe: {2: 'x'}),
      BillItem(name: 'Salat', amount: 600, shares: {1: 1}, fixed: {1: 600}),
    ]);
    b.payer = 2;
    b.paid = {2: 3000};
    return b;
  }

  test('remove and restore: same uid, shares, fixed, maybe, payer and paid at the old place', () {
    final b = make();
    final uids = [for (final p in b.ps) p.uid];
    final r = b.removePersonKeep(1)!;
    expect(b.ps.map((p) => p.name), ['Pia', 'Ben']);
    expect(b.payer, 1);
    expect(b.its[2].shares, isEmpty, reason: 'Salat only had Lena: open now');
    b.restorePerson(r);
    expect([for (final p in b.ps) p.uid], uids);
    expect(b.its[0].shares, {0: 1.0, 1: 1.0});
    expect(b.its[1].shares, {1: 1.0, 2: 1.0});
    expect(b.its[1].maybe, {2: 'x'});
    expect(b.its[2].shares, {1: 1.0});
    expect(b.its[2].fixed, {1: 600});
    expect(b.payer, 2);
    expect(b.paid, {2: 3000});
  });

  test('payer removed and restored: the payer role returns; restoring twice does nothing', () {
    final b = make();
    final r = b.removePersonKeep(2)!;
    expect(b.payer, isNull);
    b.restorePerson(r);
    expect(b.payer, 2);
    b.restorePerson(r);
    expect(b.ps.length, 3, reason: 'not twice');
  });

  test('item deleted in the meantime: no crash, the rest comes back', () {
    final b = make();
    final r = b.removePersonKeep(0)!;
    b.its.removeAt(0);
    b.restorePerson(r);
    expect(b.ps.first.name, 'Pia');
    expect(b.its.length, 2);
  });

  test('removed from a shorter list: goes to the end', () {
    final b = make();
    final r = b.removePersonKeep(2)!;
    b.removePerson(1);
    b.restorePerson(r);
    expect(b.ps.last.name, 'Ben');
  });
}
