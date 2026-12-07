// SPDX-License-Identifier: MPL-2.0
// Fasan Split – look at an earlier state of a bill and take single changes back (Nutzer 07.12., Entwurf „A gemischt“ freigegeben:
// „nur wissen, wo sie sich eingetragen haben“, „nur bestimmte Sachen wiederherstellen“). One box per item with everything that
// changed in it (name, price, quantity, who), „old → now“ in each line, one tick per line, one tick for the whole box. Looking
// writes nothing; only the button at the bottom does, and only for the ticked lines. MPL-2.0
import 'package:fasan_core/bill.dart';
import 'package:fasan_ui/fasan_ui.dart';
import 'package:flutter/material.dart';

import '../collab/service.dart' show UndoResult;
import '../collab/snapshot_compare.dart';
import '../l10n.dart';
import '../l10n/tr.dart' show trLang;

/// The screen. [grouped] comes from the comparison (service), [lockOwner] turns a public key into a name, [onTake] writes the ticked rows
/// and says how it went, [onTakeAll] brings the whole earlier state back (the old way, behind a confirmation).
class SnapshotCompareScreen extends StatefulWidget {
  const SnapshotCompareScreen({super.key, required this.title, required this.when, required this.grouped, required this.lockOwner, required this.onTake, this.onTakeAll, this.home = ''});
  final String title, when;
  final GroupedSnapshot grouped;
  final String Function(String pub) lockOwner;
  final UndoResult Function(List<SnapshotRow> rows) onTake;
  final VoidCallback? onTakeAll;

  /// Code of the home currency (the earlier or the current state may say „home“ instead of a code).
  final String home;

  @override
  State<SnapshotCompareScreen> createState() => _SnapshotCompareScreenState();
}

class _SnapshotCompareScreenState extends State<SnapshotCompareScreen> {
  final _ticked = <String>{};
  bool _more = false;

  @override
  void initState() {
    super.initState();
    // everything that can be taken is ticked, except deleted items: bringing one back changes the sum of the bill, so it is a choice
    for (final i in widget.grouped.items) {
      if (!i.locked && !i.deleted) _ticked.addAll(i.rows.map((r) => r.id));
    }
  }

  bool _on(SnapshotItem i) => i.rows.every((r) => _ticked.contains(r.id));
  void _toggleBox(SnapshotItem i) => setState(() => _on(i) ? _ticked.removeAll(i.rows.map((r) => r.id)) : _ticked.addAll(i.rows.map((r) => r.id)));
  void _toggle(SnapshotRow r) => setState(() => _ticked.contains(r.id) ? _ticked.remove(r.id) : _ticked.add(r.id));

  /// Lines the button counts: a deleted item counts once, however many shares come with it.
  int get _lines => [for (final i in widget.grouped.items) if (!i.locked) ...(i.deleted ? (_on(i) ? [1] : const <int>[]) : [for (final r in i.rows) if (_ticked.contains(r.id)) 1])].length;
  int get _boxes => widget.grouped.items.where((i) => !i.locked && i.rows.any((r) => _ticked.contains(r.id))).length;

  @override
  Widget build(BuildContext context) {
    final de = S.of(context).de, l = FasanLook.of(context), tt = Theme.of(context).textTheme;
    String tr(String k, [List<Object> a = const []]) => trLang(de ? 'de' : 'en', k, a);
    final g = widget.grouped;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final chosen = [for (final r in g.takeable) if (_ticked.contains(r.id)) r];
    return Scaffold(
      appBar: AppBar(title: Text(tr('snap.title'))),
      body: Column(children: [
        Expanded(
          child: CustomScrollView(slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(FasanSpace.l, FasanSpace.s, FasanSpace.l, 0),
              sliver: SliverToBoxAdapter(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('${widget.title} · ${widget.when}', style: tt.titleMedium),
            const SizedBox(height: FasanSpace.xs),
            Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              Expanded(child: Text(tr('snap.short'), style: tt.bodyMedium!.copyWith(color: l.textMuted))),
              TextButton(key: const ValueKey('snap-more'), style: TextButton.styleFrom(minimumSize: const Size(48, 48)), onPressed: () => setState(() => _more = !_more), child: Text(tr(_more ? 'snap.less' : 'snap.more'))),
            ]),
            AnimatedSize(
              duration: reduce ? Duration.zero : const Duration(milliseconds: 150),
              alignment: Alignment.topCenter,
              child: _more ? Padding(padding: const EdgeInsets.only(bottom: FasanSpace.xs), child: Text(tr('snap.long'), key: const ValueKey('snap-long'), style: tt.bodyMedium!.copyWith(color: l.textMuted))) : const SizedBox(width: double.infinity),
            ),
            if (g.items.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: FasanSpace.xl), child: Text(tr('snap.none'), key: const ValueKey('snap-none'), style: tt.bodyLarge)),
              ])),
            ),
            // lazy: only the boxes on screen are built (a bill can have hundreds of items)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: FasanSpace.l),
              sliver: SliverList.builder(itemCount: g.items.length, itemBuilder: (_, n) => _Box(item: g.items[n], ticked: _ticked, on: _on(g.items[n]), onBox: () => _toggleBox(g.items[n]), onRow: _toggle, lockOwner: widget.lockOwner, de: de, home: widget.home)),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(FasanSpace.l, 0, FasanSpace.l, FasanSpace.l),
              sliver: SliverToBoxAdapter(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (g.unchangedItems > 0) Padding(padding: const EdgeInsets.only(top: FasanSpace.s), child: Text(tr('snap.unchanged', ['${g.unchangedItems}']), key: const ValueKey('snap-unchanged'), style: tt.bodySmall!.copyWith(color: l.textMuted))),
            if (widget.onTakeAll != null)
              Padding(padding: const EdgeInsets.only(top: FasanSpace.m), child: TextButton(key: const ValueKey('snap-all'), style: TextButton.styleFrom(minimumSize: const Size(48, 48), alignment: Alignment.centerLeft, padding: EdgeInsets.zero), onPressed: widget.onTakeAll, child: Text(tr('snap.all')))),

              ])),
            ),
          ]),
        ),
        if (g.items.isNotEmpty)
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(FasanSpace.l, FasanSpace.s, FasanSpace.l, FasanSpace.m),
              child: SizedBox(
                width: double.infinity,
                height: 56,
                child: FilledButton(
                  key: const ValueKey('snap-take'),
                  onPressed: chosen.isEmpty
                      ? null
                      : () {
                          final r = widget.onTake(chosen);
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(duration: const Duration(seconds: 10), content: Text(tr(r == UndoResult.done ? 'snap.done' : r == UndoResult.partly ? 'snap.partly' : 'snap.nothing'))));
                          if (r != UndoResult.nothing) Navigator.of(context).pop();
                        },
                  child: Text(chosen.isEmpty ? tr('snap.takeNone') : _lines == 1 ? tr('snap.take1') : tr('snap.take', ['$_lines', '$_boxes'])),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

class _Box extends StatelessWidget {
  const _Box({required this.item, required this.ticked, required this.on, required this.onBox, required this.onRow, required this.lockOwner, required this.de, this.home = ''});
  final SnapshotItem item;
  final Set<String> ticked;
  final bool on, de;
  final VoidCallback onBox;
  final void Function(SnapshotRow) onRow;
  final String Function(String) lockOwner;
  final String home;

  @override
  Widget build(BuildContext context) {
    final l = FasanLook.of(context), tt = Theme.of(context).textTheme, err = Theme.of(context).colorScheme.error;
    String tr(String k, [List<Object> a = const []]) => trLang(de ? 'de' : 'en', k, a);
    final i = item, locked = i.locked;
    final title = i.isCurrency ? tr('snap.currency') : i.uid == null ? tr('snap.payer') : i.name;
    Widget tick(bool v, VoidCallback f, String label) => Semantics(
          label: label,
          checked: v,
          child: InkResponse(onTap: f, radius: 24, child: SizedBox(width: 48, height: 48, child: Center(child: Icon(v ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded, color: v ? l.accent : l.textMuted)))),
        );
    return Container(
      margin: const EdgeInsets.only(top: FasanSpace.m),
      decoration: BoxDecoration(border: Border.all(color: l.hairline), borderRadius: BorderRadius.circular(FasanRadius.m)),
      clipBehavior: Clip.antiAlias,
      child: Opacity(
        opacity: locked ? 0.8 : 1,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            key: ValueKey('snap-box-${i.uid ?? (i.isCurrency ? 'currency' : 'payer')}'),
            color: l.surfaceAlt,
            padding: const EdgeInsets.only(right: FasanSpace.m),
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(children: [
              locked ? const SizedBox(width: 48, height: 48, child: Icon(Icons.lock_outline_rounded, size: 22)) : tick(on, onBox, tr('snap.tickAll', [title])),
              Expanded(child: Text(title, style: tt.titleSmall!.copyWith(fontWeight: FontWeight.w700), maxLines: 2, overflow: TextOverflow.ellipsis)),
              const SizedBox(width: FasanSpace.s),
              if (locked) _Chip(tr('snap.locked'), l.textMuted) else if (i.deleted) _Chip(tr('snap.deleted'), err) else Text(i.rows.length == 1 ? tr('snap.n1') : tr('snap.n', ['${i.rows.length}']), style: tt.bodySmall!.copyWith(color: l.textMuted)),
            ]),
          ),
          if (locked)
            Padding(padding: const EdgeInsets.all(FasanSpace.m), child: Text(tr('snap.lockedWhy', [lockOwner(i.lockBy!)]), style: tt.bodyMedium!.copyWith(color: l.textMuted)))
          else if (i.deleted)
            _DeletedLine(item: i, de: de)
          else ...[
            for (final r in i.rows) _Line(row: r, on: ticked.contains(r.id), onTap: () => onRow(r), de: de, tick: tick, home: home),
            if (i.isCurrency) Padding(padding: const EdgeInsets.fromLTRB(FasanSpace.m, 0, FasanSpace.m, FasanSpace.s), child: Text(tr('snap.currencyNote'), style: tt.bodySmall!.copyWith(color: l.textMuted))),
            if (i.nowWho.isNotEmpty && i.rows.any((r) => r.kind == SnapshotKind.share))
              Padding(padding: const EdgeInsets.fromLTRB(FasanSpace.m, 0, FasanSpace.m, FasanSpace.s), child: Text(tr('snap.nowWho', [i.nowWho.join(', ')]), style: tt.bodySmall!.copyWith(color: l.textMuted))),
          ],
        ]),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.text, this.color);
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: FasanSpace.s, vertical: 2),
        decoration: BoxDecoration(border: Border.all(color: color), borderRadius: BorderRadius.circular(FasanRadius.s)),
        child: Text(text, style: Theme.of(context).textTheme.bodySmall!.copyWith(color: color)),
      );
}

/// What a row says: the label on the left, then the old value (struck through) and the value now.
(String label, String old, String now) lineOf(SnapshotRow r, bool de, [String home = '']) {
  String tr(String k, [List<Object> a = const []]) => trLang(de ? 'de' : 'en', k, a);
  String w(Object? v) => v is num && v != 1 ? ' ×${v % 1 == 0 ? v.toInt() : v}' : '';
  final p = r.personName ?? '?';
  String cents(Object? v) => v is num ? money(v.toInt(), de: de) : '$v';
  return switch (r.kind) {
    SnapshotKind.itemName => (tr('snap.name'), '${r.then}', '${r.now}'),
    SnapshotKind.itemAmount => (tr('snap.price'), cents(r.then), cents(r.now)),
    SnapshotKind.itemQty => (tr('snap.qty'), '${r.then}', '${r.now}'),
    SnapshotKind.share => (tr('snap.who'), '$p${w(r.then)}', r.now == null ? tr('snap.notAny') : '$p${w(r.now)}'),
    SnapshotKind.fixed => (tr('snap.fixed'), '$p ${cents(r.then)}', r.now == null ? tr('snap.removed') : '$p ${cents(r.now)}'),
    SnapshotKind.maybe => (tr('snap.maybe'), p, r.now == null ? tr('snap.removed') : p),
    SnapshotKind.payer => (tr('snap.payerLine'), p, r.nowPersonName ?? tr('snap.nobody')),
    SnapshotKind.itemBack => (tr('snap.back'), '', ''),
    SnapshotKind.currency => (tr('snap.currencyLine'), r.then == '' ? home : '${r.then}', r.now == '' ? home : '${r.now}'),
  };
}

class _Line extends StatelessWidget {
  const _Line({required this.row, required this.on, required this.onTap, required this.de, required this.tick, this.home = ''});
  final SnapshotRow row;
  final bool on, de;
  final String home;
  final VoidCallback onTap;
  final Widget Function(bool, VoidCallback, String) tick;

  @override
  Widget build(BuildContext context) {
    final l = FasanLook.of(context), tt = Theme.of(context).textTheme;
    final (label, old, now) = lineOf(row, de, home);
    return InkWell(
      key: ValueKey('snap-row-${row.id}'),
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(border: Border(top: BorderSide(color: l.hairline))),
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.only(right: FasanSpace.m),
        child: Row(children: [
          tick(on, onTap, '$label: $old → $now'),
          SizedBox(width: 64, child: Text(label, style: tt.bodySmall!.copyWith(color: l.textMuted))),
          Expanded(
            child: Text.rich(TextSpan(children: [
              TextSpan(text: old, style: TextStyle(color: l.textMuted, decoration: TextDecoration.lineThrough)),
              const TextSpan(text: '  →  '),
              TextSpan(text: now),
            ]), style: tt.bodyMedium),
          ),
        ]),
      ),
    );
  }
}

class _DeletedLine extends StatelessWidget {
  const _DeletedLine({required this.item, required this.de});
  final SnapshotItem item;
  final bool de;
  @override
  Widget build(BuildContext context) {
    final l = FasanLook.of(context), tt = Theme.of(context).textTheme;
    String tr(String k, [List<Object> a = const []]) => trLang(de ? 'de' : 'en', k, a);
    final back = item.rows.firstWhere((r) => r.kind == SnapshotKind.itemBack);
    final amount = back.thenWhole?['amount'];
    final who = {for (final r in item.rows) if (r.kind == SnapshotKind.share && r.personName != null) r.personName!}.join(', ');
    return Container(
      decoration: BoxDecoration(border: Border(top: BorderSide(color: l.hairline))),
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.all(FasanSpace.m),
      child: Row(children: [
        SizedBox(width: 64, child: Text(tr('snap.back'), style: tt.bodySmall!.copyWith(color: l.textMuted))),
        Expanded(child: Text([if (amount is num) money(amount.toInt(), de: de), who.isEmpty ? tr('snap.noShares') : tr('snap.withShares', [who])].join(' · '), style: tt.bodyMedium)),
      ]),
    );
  }
}
