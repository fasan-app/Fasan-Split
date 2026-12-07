// SPDX-License-Identifier: MPL-2.0
// Fasan Split – compare an earlier state of a bill with the state now, item by item (Nutzer 07.12.: „nur wissen, wo sie sich
// eingetragen haben“, nichts überschreiben; später gezielt einzelne Posten zurückholen).
//
// A [BillSnapshot] (group.dart) is the whole bill document as one member last published it. It still holds the entries of the OTHER
// members as that member knew them, each with its author: so a snapshot tells who entered where at that time, even when the current
// state has been overwritten since. This file is pure (no network, no UI): it reads two documents and lists what was entered then
// and what is there now. Nothing is written here; taking rows back goes through [applySnapshotRows] (same rules as the undo of one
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
}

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
  });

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
    if (e.value == null) continue;
    if (author != null && e.author != author) continue;
    final k = e.key;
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

/// The undo operations that take [rows] back into the current document. Rows that are already the same are left out.
List<UndoOp> snapshotOps(Iterable<SnapshotRow> rows) =>
    [for (final r in rows) if (r.status != SnapshotStatus.same) UndoOp(r.key, r.then, r.now)];

/// Takes [rows] back into [doc] as new changes of this device; returns the keys it left alone: a key that holds another value than
/// the row said (changed again since) or that [allow] (the padlock rule) refuses. Nothing is deleted: the replaced values stay
/// visible in the change log.
List<String> applySnapshotRows(LwwDoc doc, Iterable<SnapshotRow> rows, {bool Function(String key)? allow}) =>
    applyUndo(doc, snapshotOps(rows), allow: allow);
