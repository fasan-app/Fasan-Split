// SPDX-License-Identifier: MPL-2.0
// Fasan Split – the people of a bill on ONE line (Nutzer 08.12., Entwurf A4 + Variante 2): overlapping avatars and a count; a tap
// opens the sheet „Beteiligte“ with every person (tap = „now tap their items“, avatar = profile, ⋮ = the menu of the long press),
// the quick-add chips and „Person hinzufügen“. Nothing of the old chips is lost: each gesture has a visible twin. MPL-2.0
import 'package:fasan_core/bill.dart';
import 'package:fasan_ui/fasan_ui.dart';
import 'package:flutter/material.dart';

import '../l10n/tr.dart';
import 'person_avatar.dart';
import 'person_profile.dart';
import 'shape_tokens.dart';

/// How many avatars the line shows before „+n“.
const int kMembersShown = 5;

/// A name list for up to three people, else „n Personen“.
String membersLabel(BuildContext context, Bill b) =>
    b.ps.length <= 3 ? b.ps.map((p) => p.name).join(', ') : context.tr('members.count', [b.ps.length]);

class MembersRow extends StatelessWidget {
  const MembersRow({super.key, required this.bill, required this.onOpen, required this.onAdd, this.activeIndex, this.hasSuggestions = false});

  final Bill bill;
  final VoidCallback onOpen, onAdd;

  /// Members of the group that are not on the bill yet (shows the way to them while the bill has no people).
  final bool hasSuggestions;

  /// The person whose items are being tapped right now (ring on the avatar).
  final int? activeIndex;

  @override
  Widget build(BuildContext context) {
    final l = FasanLook.of(context), tt = Theme.of(context).textTheme;
    if (bill.ps.isEmpty) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: Wrap(spacing: 6, children: [
          ActionChip(
            key: const ValueKey('add-person'),
            avatar: const Icon(Icons.person_add_alt_rounded, size: 18),
            label: Text(context.tr('bill.addPerson')),
            onPressed: onAdd,
          ),
          // the group's members are offered in the sheet; without people the way there must be visible too
          if (hasSuggestions)
            ActionChip(
              key: const ValueKey('members-row'),
              avatar: const Icon(Icons.groups_2_outlined, size: 18),
              label: Text(context.tr('bill.allFromGroup')),
              onPressed: onOpen,
            ),
        ]),
      );
    }
    const size = 26.0, step = 18.0;
    final shown = bill.ps.length > kMembersShown ? kMembersShown : bill.ps.length, more = bill.ps.length - shown;
    final slots = shown + (more > 0 ? 1 : 0);
    return Row(children: [
      Expanded(
        child: Semantics(
         button: true,
         label: membersLabel(context, bill),
         excludeSemantics: true,
         child: InkWell(
          key: const ValueKey('members-row'),
          borderRadius: BorderRadius.circular(l.rInner),
          onTap: onOpen,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: l.minTap),
            child: Row(children: [
              SizedBox(
                width: step * (slots - 1) + size,
                height: size,
                child: Stack(children: [
                  for (var i = 0; i < shown; i++)
                    Positioned(left: i * step, child: PersonAvatar(name: bill.ps[i].name, index: bill.ps[i].color, size: size, ring: activeIndex == i)),
                  if (more > 0)
                    Positioned(
                      left: shown * step,
                      child: CircleAvatar(radius: size / 2, backgroundColor: l.surfaceAlt, child: Text('+$more', style: tt.labelSmall)),
                    ),
                ]),
              ),
              const SizedBox(width: FasanSpace.s),
              Expanded(child: Text(membersLabel(context, bill), maxLines: 1, overflow: TextOverflow.ellipsis, style: tt.bodyMedium)),
              Icon(Icons.expand_more_rounded, size: 20, color: l.textMuted),
            ]),
          ),
        ),
        ),
      ),
      IconButton(key: const ValueKey('add-person'), tooltip: context.tr('bill.addPerson'), icon: const Icon(Icons.person_add_alt_rounded), onPressed: onAdd),
    ]);
  }
}

/// What the sheet needs from the bill screen (the screen owns the bill and its undo).
class MembersActions {
  const MembersActions({
    required this.onSelect,
    required this.onPayer,
    required this.onAllOpen,
    required this.onRemove,
    required this.onAdd,
    required this.onAddNames,
    required this.suggestions,
    required this.moneyOf,
    this.groupName,
  });

  /// „Now tap their items“: closes the sheet.
  final void Function(int index) onSelect;
  final void Function(int index) onPayer, onAllOpen;
  final Future<void> Function(int index) onRemove;
  final Future<void> Function() onAdd;
  final void Function(List<String> names) onAddNames;
  final List<String> Function() suggestions;
  final String Function(int cents) moneyOf;

  /// Local name of the group of the bill (null: no group, no profile).
  final String? groupName;
}

Future<void> showMembersSheet(BuildContext context, Bill b, MembersActions a) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 480),
    builder: (ctx) => _MembersSheet(bill: b, actions: a),
  );
}

class _MembersSheet extends StatefulWidget {
  const _MembersSheet({required this.bill, required this.actions});
  final Bill bill;
  final MembersActions actions;

  @override
  State<_MembersSheet> createState() => _MembersSheetState();
}

class _MembersSheetState extends State<_MembersSheet> {
  String _q = '';
  Bill get b => widget.bill;
  MembersActions get a => widget.actions;

  void _profile(String name) {
    final g = a.groupName;
    if (g == null) return;
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => PersonProfileScreen(groupName: g, person: name)));
  }

  @override
  Widget build(BuildContext context) {
    final l = FasanLook.of(context), tt = Theme.of(context).textTheme;
    final pp = b.perPerson();
    final sugg = a.suggestions();
    final q = _q.trim().toLowerCase();
    final rows = [for (var i = 0; i < b.ps.length; i++) if (q.isEmpty || b.ps[i].name.toLowerCase().contains(q)) i];
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(FasanSpace.l, 0, FasanSpace.s, FasanSpace.xs),
            child: Row(children: [
              Expanded(child: Text(context.tr('members.title', [b.ps.length]), style: tt.titleMedium)),
              TextButton(key: const ValueKey('members-done'), onPressed: () => Navigator.pop(context), child: Text(context.tr('members.done'))),
            ]),
          ),
          if (b.ps.length >= 10)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: FasanSpace.l),
              child: TextField(
                key: const ValueKey('members-search'),
                decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: context.tr('members.search'), isDense: true),
                onChanged: (v) => setState(() => _q = v),
              ),
            ),
          Flexible(
            child: ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(horizontal: FasanSpace.s), children: [
              for (final i in rows)
                Builder(builder: (_) {
                  final p = b.ps[i];
                  final n = b.its.where((it) => (it.shares[i] ?? 0) > 0).length;
                  return ListTile(
                    key: ValueKey('member-$i'),
                    minVerticalPadding: 0,
                    contentPadding: const EdgeInsets.only(left: FasanSpace.s, right: 0),
                    leading: InkResponse(
                      key: ValueKey('member-profile-$i'),
                      radius: 28,
                      onTap: a.groupName == null ? null : () => _profile(p.name),
                      child: SizedBox(width: l.minTap - 8, height: l.minTap - 8, child: Center(child: PersonAvatar(name: p.name, index: p.color, size: 32))),
                    ),
                    title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(n == 0 ? context.tr('members.itemsNone') : context.tr('members.items', [n, a.moneyOf(pp[i] ?? 0)])),
                    onTap: () {
                      Navigator.pop(context);
                      a.onSelect(i);
                    },
                    trailing: PopupMenuButton<String>(
                      key: ValueKey('member-menu-$i'),
                      tooltip: context.tr('members.menu', [p.name]),
                      onSelected: (v) async {
                        switch (v) {
                          case 'payer':
                            a.onPayer(i);
                          case 'open':
                            a.onAllOpen(i);
                          case 'profile':
                            _profile(p.name);
                          case 'remove':
                            final n0 = b.ps.length;
                            await a.onRemove(i);
                            // the note with „Undo“ sits behind the sheet: close it, so the way back can be tapped
                            if (mounted && b.ps.length < n0) {
                              Navigator.pop(context);
                              return;
                            }
                        }
                        if (mounted) setState(() {});
                      },
                      itemBuilder: (_) => [
                        if (a.groupName != null) PopupMenuItem(value: 'profile', child: Text(context.tr('members.profile'))),
                        PopupMenuItem(value: 'payer', child: Text(context.tr('person.setPayer'))),
                        PopupMenuItem(value: 'open', enabled: b.unassigned > 0, child: Text(context.tr('person.allOpen'))),
                        PopupMenuItem(value: 'remove', child: Text(context.tr('person.remove'))),
                      ],
                    ),
                  );
                }),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(FasanSpace.l, FasanSpace.s, FasanSpace.l, FasanSpace.m),
            child: Wrap(spacing: 6, runSpacing: 6, children: [
              if (b.group != null && sugg.length >= 2)
                ActionChip(
                  key: const ValueKey('suggest-all'),
                  avatar: const Icon(Icons.groups_2_outlined, size: 18),
                  label: Text(context.tr('bill.allFromGroup')),
                  onPressed: () {
                    a.onAddNames(sugg);
                    setState(() {});
                  },
                ),
              for (final n in sugg)
                ActionChip(
                  key: ValueKey('suggest-$n'),
                  label: Text('+ $n'),
                  onPressed: () {
                    a.onAddNames([n]);
                    setState(() {});
                  },
                ),
              ActionChip(
                key: const ValueKey('members-add'),
                avatar: const Icon(Icons.person_add_alt_rounded, size: 18),
                label: Text(context.tr('bill.addPerson')),
                onPressed: () async {
                  await a.onAdd();
                  if (mounted) setState(() {});
                },
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
