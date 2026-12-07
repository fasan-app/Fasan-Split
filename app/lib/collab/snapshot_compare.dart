// SPDX-License-Identifier: MPL-2.0
// Fasan Split – compare an earlier state of a bill with the state now, item by item (Nutzer 07.12.: „nur wissen, wo sie sich
// eingetragen haben“, nichts überschreiben; später gezielt einzelne Posten zurückholen).
//
// A [BillSnapshot] (group.dart) is the whole bill document as one member last published it. It still holds the entries of the OTHER
// members as that member knew them, each with its author: so a snapshot tells who entered where at that time, even when the current
// state has been overwritten since. This file is pure (no network, no UI): it reads two documents and lists what was entered then
// and what is there now (shares, fixed amounts, proposals, payer, and per item its name, price, quantity, or that it is gone). Nothing is written here; taking rows back goes through [applySnapshotRows] (same rules as the undo of one
// change: a key that changed again since is left alone, padlocks hold). MPL-2.0
import 'dart:convert';

import 'bill_changes.dart' show UndoOp, applyUndo;
import 'lww.dart';

/// What kind of fact a row is.
enum SnapshotKind {
  /// `s/<item>/<person>`: the person has a share of the item (weight > 0).
  share,

  /// `f/<item>/<person>`: a fixed amount for the person on the item.
  fixed,

  /// `sv/<item>/<person>`: a „vielleicht“ proposal (value = public key of whoever proposed it).
  maybe,

  /// `meta/payer`: who paid the bill (value = person uid).
  payer,

  /// Field `name` inside the item entry `i/<item>` (item exists now).
  itemName,

  /// Field `amount` (price in cents) inside `i/<item>` (item exists now).
  itemAmount,

  /// Field `qty` (quantity) inside `i/<item>` (item exists now).
  itemQty,

  /// The whole item entry `i/<item>`: it is gone now (deleted); taking it back puts the entry (without a padlock) back.
  itemBack,

  /// `meta/currency`: the currency of the whole bill (not of one item). [SnapshotRow.then]/[SnapshotRow.now] hold the code, `''` is
  /// the home currency (nothing entered). Taking it back puts the currency and the rate that went with it (`meta/rate`,
  /// `meta/rateDate`, in [SnapshotRow.thenWhole]/[SnapshotRow.nowWhole]) back together.
  currency,
}

bool _isItemField(SnapshotKind k) => k == SnapshotKind.itemName || k == SnapshotKind.itemAmount || k == SnapshotKind.itemQty;
String _fieldOf(SnapshotKind k) => switch (k) { SnapshotKind.itemName => 'name', SnapshotKind.itemAmount => 'amount', _ => 'qty' };

/// How a row compares with the state now.
enum SnapshotStatus {
  /// Same value now.
  same,

  /// There is a different value now.
  differs,

  /// Nothing is entered now (removed, or never arrived).
  goneNow,
}

/// One fact of the earlier state next to the same fact now.
class SnapshotRow {
  const SnapshotRow({
    required this.key,
    required this.kind,
    required this.then,
    required this.now,
    required this.author,
    required this.ts,
    this.itemUid,
    this.itemName,
    this.personUid,
    this.personName,
    this.thenWhole,
    this.nowWhole,
    this.nowPersonName,
  });

  /// For item rows: the whole `i/<item>` entry then and now (a field row takes one field out of [thenWhole] into [nowWhole]).
  final Map<String, Object?>? thenWhole, nowWhole;

  /// Payer row only: name of the person who is the payer now.
  final String? nowPersonName;

  /// Unique within one comparison (an item entry carries several rows with the same [key]).
  String get id => '$key#${kind.name}';

  /// Document key (`s/…`, `f/…`, `sv/…`, `meta/payer`).
  final String key;
  final SnapshotKind kind;
  final String? itemUid, itemName, personUid, personName;

  /// Value in the earlier state (never null: only entered facts are listed).
  final Object? then;

  /// Value now (null = nothing entered).
  final Object? now;

  /// Public key of whoever wrote the entry in the earlier state.
  final String author;

  /// Lamport clock of that entry.
  final int ts;

  SnapshotStatus get status {
    if (jsonEncode(then) == jsonEncode(now)) return SnapshotStatus.same;
    return now == null ? SnapshotStatus.goneNow : SnapshotStatus.differs;
  }
}

Map<String, Object?>? _strMap(Object? v) => v is Map ? {for (final e in v.entries) e.key.toString(): e.value} : null;

String? _name(LwwDoc a, LwwDoc b, String key) {
  for (final d in [a, b]) {
    final v = d.get(key);
    if (v is Map && v['name'] is String && (v['name'] as String).isNotEmpty) return v['name'] as String;
  }
  return null;
}

int _pos(LwwDoc a, LwwDoc b, String key) {
  for (final d in [a, b]) {
    final v = d.get(key);
    if (v is Map && v['pos'] is num) return (v['pos'] as num).toInt();
  }
  return 1 << 30;
}

/// Lists what the earlier state [then] had entered (shares, fixed amounts, proposals, payer) and what [now] holds for the same keys.
/// [author] keeps only the entries that this public key wrote in [then]. Sorted like the bill: items by position, then people by
/// position, the payer row last. Names come from [then] and fall back to [now].
List<SnapshotRow> compareSnapshot(LwwDoc then, LwwDoc now, {String? author}) {
  final rows = <(int, int, SnapshotRow)>[];
  for (final e in then.entries) {
    if (author != null && e.author != author) continue;
    final k = e.key;
    if (k == 'meta/currency') {
      // the home currency is stored as null: an entry that says „home“ is a fact too, so it is listed before the null check
      final t = e.value is String ? e.value as String : '', n = now.get(k) is String ? now.get(k) as String : '';
      if (t != n) {
        Map<String, Object?> rate(LwwDoc d) => {'rate': d.get('meta/rate'), 'rateDate': d.get('meta/rateDate')};
        rows.add((1 << 30, 0, SnapshotRow(key: k, kind: SnapshotKind.currency, then: t, now: n, author: e.author, ts: e.ts, thenWhole: rate(then), nowWhole: rate(now))));
      }
      continue;
    }
    if (e.value == null) continue;
    if (k.startsWith('i/') && e.value is Map) {
      final uid = k.substring(2), tw = _strMap(e.value)!, nw = _strMap(now.get(k));
      final nm = _name(then, now, k), pos = _pos(then, now, k);
      void add(SnapshotKind kind, Object? t, Object? n) => rows.add((pos, -1, SnapshotRow(key: k, kind: kind, then: t, now: n, author: e.author, ts: e.ts, itemUid: uid, itemName: nm, thenWhole: tw, nowWhole: nw)));
      if (nw == null) {
        add(SnapshotKind.itemBack, tw, null);
      } else {
        for (final f in [SnapshotKind.itemName, SnapshotKind.itemAmount, SnapshotKind.itemQty]) {
          final t = tw[_fieldOf(f)];
          // only what differs: an item that kept its name, price and quantity adds no row
          if (t != null && jsonEncode(t) != jsonEncode(nw[_fieldOf(f)])) add(f, t, nw[_fieldOf(f)]);
        }
      }
      continue;
    }
    SnapshotKind? kind;
    String? item, person;
    if (k == 'meta/payer') {
      kind = SnapshotKind.payer;
      person = e.value is String ? e.value as String : null;
    } else {
      final parts = k.split('/');
      if (parts.length != 3) continue;
      kind = switch (parts[0]) {
        's' => SnapshotKind.share,
        'f' => SnapshotKind.fixed,
        'sv' => SnapshotKind.maybe,
        _ => null,
      };
      if (kind == null) continue;
      item = parts[1];
      person = parts[2];
    }
    final row = SnapshotRow(
      key: k,
      kind: kind,
      then: e.value,
      now: now.get(k),
      author: e.author,
      ts: e.ts,
      itemUid: item,
      itemName: item == null ? null : _name(then, now, 'i/$item'),
      personUid: person,
      personName: person == null ? null : _name(then, now, 'p/$person'),
      nowPersonName: kind == SnapshotKind.payer && now.get('meta/payer') is String ? _name(now, then, 'p/${now.get('meta/payer')}') : null,
    );
    rows.add((item == null ? 1 << 30 : _pos(then, now, 'i/$item'), person == null ? 1 << 30 : _pos(then, now, 'p/$person'), row));
  }
  rows.sort((a, b) {
    final c = a.$1.compareTo(b.$1);
    if (c != 0) return c;
    final d = a.$2.compareTo(b.$2);
    return d != 0 ? d : a.$3.key.compareTo(b.$3.key);
  });
  return [for (final r in rows) r.$3];
}

/// The public keys that wrote at least one listed fact in [then], with how many (for „Eingetragen von …“ filters).
Map<String, int> authorsOf(LwwDoc then, LwwDoc now) {
  final out = <String, int>{};
  for (final r in compareSnapshot(then, now)) {
    out[r.author] = (out[r.author] ?? 0) + 1;
  }
  return out;
}

/// The undo operations that take [rows] back into the current document. Rows that are already the same are left out. Several field
/// rows of one item entry become ONE operation (the entry as it is now, with just the chosen fields from then), so the fields that
/// stay (and a padlock inside the entry) are kept.
List<UndoOp> snapshotOps(Iterable<SnapshotRow> rows) {
  final ops = <UndoOp>[];
  final fields = <String, List<SnapshotRow>>{};
  for (final r in rows) {
    if (r.status == SnapshotStatus.same) continue;
    if (_isItemField(r.kind)) {
      fields.putIfAbsent(r.key, () => []).add(r);
    } else if (r.kind == SnapshotKind.currency) {
      // currency and its rate go back together; a key whose value is already the same is left out
      final t = r.then == '' ? null : r.then, n = r.now == '' ? null : r.now;
      ops.add(UndoOp(r.key, t, n));
      for (final f in const ['rate', 'rateDate']) {
        final tv = r.thenWhole?[f], nv = r.nowWhole?[f];
        if (jsonEncode(tv) != jsonEncode(nv)) ops.add(UndoOp('meta/$f', tv, nv));
      }
    } else if (r.kind == SnapshotKind.itemBack) {
      // a deleted item comes back without the padlock it may have had then: nobody gets locked by a restore
      ops.add(UndoOp(r.key, {...?r.thenWhole}..remove('lock'), null));
    } else {
      ops.add(UndoOp(r.key, r.then, r.now));
    }
  }
  for (final e in fields.entries) {
    final now = e.value.first.nowWhole!;
    ops.add(UndoOp(e.key, {...now, for (final r in e.value) _fieldOf(r.kind): r.then}, now));
  }
  return ops;
}

/// Takes [rows] back into [doc] as new changes of this device; returns the keys it left alone: a key that holds another value than
/// the row said (changed again since) or that [allow] (the padlock rule) refuses. Nothing is deleted: the replaced values stay
/// visible in the change log.
List<String> applySnapshotRows(LwwDoc doc, Iterable<SnapshotRow> rows, {bool Function(String key)? allow}) =>
    applyUndo(doc, snapshotOps(rows), allow: allow);

String? _nowName(LwwDoc d, String key) => _name(d, d, key);

/// All changed rows that belong to one item (or to the payer, or to the bill's currency), as the screen shows them in one box.
class SnapshotItem {
  const SnapshotItem({required this.uid, required this.name, required this.rows, required this.deleted, required this.lockBy, required this.nowWho});

  /// Item uid; null for the payer box and the currency box (see [isCurrency]).
  final String? uid;

  /// Name of the item now (then, if it is gone now).
  final String name;

  /// The rows that differ (never the unchanged ones), in screen order.
  final List<SnapshotRow> rows;

  /// The item is gone now: [rows] holds the entry itself plus its shares, taken back only together.
  final bool deleted;

  /// Public key of whoever's padlock stops taking this back (item or whole bill), else null.
  final String? lockBy;

  /// Names of the people who hold a share of the item now.
  final List<String> nowWho;

  bool get locked => lockBy != null;

  /// The box of the bill's currency (the first box when there is one).
  bool get isCurrency => rows.any((r) => r.kind == SnapshotKind.currency);
}

/// The rows of [compareSnapshot] grouped by item, with the unchanged ones left out.
class GroupedSnapshot {
  const GroupedSnapshot(this.items, this.unchangedItems);
  final List<SnapshotItem> items;

  /// How many items of the earlier state are the same now (the screen says „n Posten ohne Änderung“).
  final int unchangedItems;

  /// Rows the screen lets the person tick: everything in boxes that are not locked.
  Iterable<SnapshotRow> get takeable => items.where((i) => !i.locked).expand((i) => i.rows);
}

/// Groups [rows] (from [compareSnapshot] of [then] and [now]) per item. [lockBy] tells for a document key whose padlock stops it
/// (null = free), normally from `lockAllows`; the payer comes as its own box with uid null.
GroupedSnapshot groupSnapshot(List<SnapshotRow> rows, LwwDoc now, {String? Function(String key)? lockBy}) {
  final order = <String?>[];
  final byItem = <String?, List<SnapshotRow>>{};
  final seen = <String?>{};
  // group ids: the item uid, or a marker for the two bill-level boxes (they have no item)
  String? gid(SnapshotRow r) => switch (r.kind) { SnapshotKind.payer => '\$payer', SnapshotKind.currency => '\$currency', _ => r.itemUid };
  for (final r in rows) {
    final u = gid(r);
    if (seen.add(u)) order.add(u);
    if (r.status != SnapshotStatus.same) byItem.putIfAbsent(u, () => []).add(r);
  }
  final items = <SnapshotItem>[];
  var unchanged = 0;
  for (final u in order) {
    final rs = byItem[u];
    if (rs == null) {
      if (u != null && !u.startsWith('\$')) unchanged++;
      continue;
    }
    final billLevel = u == null || u.startsWith('\$');
    final key = u == '\$currency' ? 'meta/currency' : billLevel ? 'meta/payer' : 'i/$u';
    final shares = billLevel
        ? const <String>[]
        : [for (final k in now.keys('s/$u/')) if (now.get(k) != null) (_name(now, now, 'p/${k.split('/').last}') ?? '?')];
    final firstItem = rs.firstWhere((r) => r.itemName != null, orElse: () => rs.first);
    items.add(SnapshotItem(
      uid: billLevel ? null : u,
      name: billLevel ? '' : (_nowName(now, 'i/$u') ?? firstItem.itemName ?? '?'),
      rows: rs,
      deleted: rs.any((r) => r.kind == SnapshotKind.itemBack),
      lockBy: lockBy?.call(key),
      nowWho: shares,
    ));
  }
  return GroupedSnapshot(items, unchanged);
}
