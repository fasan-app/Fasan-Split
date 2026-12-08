// SPDX-License-Identifier: MPL-2.0
// Fasan Split – the readable history (Nutzer 08.12., Entwurf A): the change records of one person in one bill that follow each
// other closely become one session; inside it every item is one card, found by its uid and never by its name. Renames merge to
// one chain („Cola → Cola 0,5“ instead of every key stroke), a person put on and off again shows only the result, and the single
// steps stay available. Pure display logic: nothing here changes data or sync. MPL-2.0
import 'bill_changes.dart';

/// One step of a card (a line of a record with the time it happened).
class DigestStep {
  const DigestStep(this.line, this.at);
  final ChangeLine line;
  final DateTime at;
}

/// What is left of the steps of one item after merging: structured parts ([kind], [a], [b]) or a plain sentence ([plain]).
class DigestLine {
  const DigestLine.part(this.kind, {this.a = '', this.b = ''}) : plain = null;
  const DigestLine.text(ChangeLine this.plain)
      : kind = '',
        a = '',
        b = '';
  final String kind, a, b;

  /// Set for lines without structure (written before 08.12.) and for kinds that are not merged.
  final ChangeLine? plain;
}

/// One item of a session. [name] is the name now (or at the end of the session), null if no line knows it.
class DigestItem {
  DigestItem(this.uid);
  final String uid;
  String? name;
  final List<DigestLine> lines = [];
  final List<DigestStep> steps = [];

  /// Steps that are not visible in [lines] any more (merged or cancelled out): the expander is worth showing.
  bool get hasMore => steps.length > lines.length;
}

/// A person's work on one bill, newest record first in [records].
class DigestSession {
  DigestSession(this.first);

  /// The newest record: author, bill, group and time of the session.
  final ChangeRecord first;
  final List<ChangeRecord> records = [];
  final List<DigestItem> items = [];

  /// Lines about the bill itself (no item): each distinct sentence once.
  final List<ChangeLine> billLines = [];
}

/// How close two records of the same person and bill must be to be one session.
const Duration sessionGap = Duration(minutes: 30);

/// Groups [changes] (newest first) into sessions. [currentName] gives the name an item has now (null = unknown, e.g. the bill is
/// not loaded): then the name of the newest line of the session is used.
List<DigestSession> digestChanges(List<ChangeRecord> changes, {String? Function(String billId, String uid)? currentName}) {
  final out = <DigestSession>[];
  for (final r in changes) {
    final s = out.isEmpty ? null : out.last;
    if (s != null && s.first.whoKey == r.whoKey && s.first.billId == r.billId && s.records.last.at.difference(r.at).abs() < sessionGap) {
      s.records.add(r);
    } else {
      out.add(DigestSession(r)..records.add(r));
    }
  }
  for (final s in out) {
    _fill(s, currentName);
  }
  return out;
}

void _fill(DigestSession s, String? Function(String billId, String uid)? currentName) {
  final byUid = <String, DigestItem>{};
  final seenBill = <String>{};
  // oldest first: the chain of a rename reads in the order it happened
  for (final r in s.records.reversed) {
    for (final l in r.lines) {
      final uid = l.item;
      if (uid == null) {
        // the same sentence twice (marked as done, reopened, marked as done) is shown once: the newest one stays
        if (seenBill.add(l.de)) s.billLines.add(l);
        continue;
      }
      final it = byUid.putIfAbsent(uid, () => DigestItem(uid));
      it.steps.add(DigestStep(l, r.at));
      final n = l.d?['n'];
      if (n != null) it.name = n;
    }
  }
  s.items.addAll(byUid.values);
  for (final it in s.items) {
    _merge(it);
    it.name = currentName?.call(s.first.billId, it.uid) ?? it.name;
  }
  // newest first like the rest of the list: the item touched last is on top
  s.items.sort((a, b) => b.steps.last.at.compareTo(a.steps.last.at));
}

void _merge(DigestItem it) {
  // before/after of a value: the first „before“ and the last „after“; nothing left when they are the same
  void chain(String kind) {
    final ls = [for (final st in it.steps) if (st.line.d?['k'] == kind) st.line.d!];
    if (ls.isEmpty) return;
    final a = ls.first['a'] ?? '', b = ls.last['b'] ?? '';
    if (a != b) it.lines.add(DigestLine.part(kind, a: a, b: b));
  }

  final kinds = {for (final st in it.steps) st.line.d?['k']};
  if (kinds.contains(ChangeKind.added)) {
    final l = it.steps.firstWhere((st) => st.line.d?['k'] == ChangeKind.added).line.d!;
    it.lines.add(DigestLine.part(ChangeKind.added, a: l['a'] ?? '', b: l['b'] ?? ''));
  }
  chain(ChangeKind.name);
  chain(ChangeKind.qty);
  chain(ChangeKind.amount);
  // on and off again: only the last word counts, and only if it differs from the state before the first step
  final people = <String, List<String>>{};
  for (final st in it.steps) {
    final k = st.line.d?['k'];
    if (k == ChangeKind.on || k == ChangeKind.off) people.putIfAbsent(st.line.d!['a'] ?? '', () => []).add(k!);
  }
  people.forEach((who, ks) {
    final before = ks.first == ChangeKind.off; // the first step took it off: it was on before
    final after = ks.last == ChangeKind.on;
    if (before != after) it.lines.add(DigestLine.part(after ? ChangeKind.on : ChangeKind.off, a: who));
  });
  if (kinds.contains(ChangeKind.removed)) it.lines.add(const DigestLine.part(ChangeKind.removed));
  // everything else (shares, fixed amounts, unstructured old lines): each distinct sentence once, the newest wording
  final seen = <String>{};
  for (final st in it.steps.reversed) {
    final l = st.line;
    final k = l.d?['k'];
    final structured = k == ChangeKind.added || k == ChangeKind.name || k == ChangeKind.qty || k == ChangeKind.amount || k == ChangeKind.on || k == ChangeKind.off || k == ChangeKind.removed;
    if (!structured && seen.add(l.de)) it.lines.insert(it.lines.length, DigestLine.text(l));
  }
}
