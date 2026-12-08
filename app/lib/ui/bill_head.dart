// SPDX-License-Identifier: MPL-2.0
// Fasan Split – head of the bill screen (Nutzer 08.12., Entwurf A4): receipt miniature (tap = the receipt), the name on the left
// (tap = change it with „Übernehmen“/„Abbrechen“, one history entry instead of one per key stroke), the total on the right, a
// quiet details line under the name. No labels „Wofür?“/„Summe“: an empty name shows „Wofür?“ in grey. MPL-2.0
import 'package:fasan_core/bill.dart';
import 'package:fasan_ui/fasan_ui.dart';
import 'package:flutter/material.dart';

import '../l10n/tr.dart';
import '../state/images.dart';
import 'bill_tile.dart' show billThumbBytes;
import 'receipt_view.dart';
import 'shape_tokens.dart';

/// Miniature of the receipt: the photo, the preview shared by the group, or a receipt symbol. Tap target at least [FasanLook.minTap].
class BillMini extends StatelessWidget {
  const BillMini({super.key, required this.bill});
  final Bill bill;

  @override
  Widget build(BuildContext context) {
    final l = FasanLook.of(context);
    final canOpen = imageExists(bill.imagePath) || bill.its.isNotEmpty;
    final Widget pic = imageExists(bill.imagePath)
        ? ClipRRect(borderRadius: BorderRadius.circular(6), child: Image(
            image: ResizeImage(imageProvider(bill.imagePath!), width: 120),
            width: 34,
            height: 44,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            // until decoded: the receipt symbol in the same size, so nothing jumps or flashes (Nutzer: nie flackern)
            frameBuilder: (c, child, frame, sync) => frame == null && !sync ? SizedBox(width: 34, height: 44, child: Icon(Icons.receipt_long_outlined, color: l.textMuted)) : child,
          ))
        : bill.thumb != null
            ? ClipRRect(borderRadius: BorderRadius.circular(6), clipBehavior: Clip.hardEdge, child: Image.memory(billThumbBytes(bill), width: 34, height: 44, fit: BoxFit.cover, gaplessPlayback: true))
            : SizedBox(width: 34, height: 44, child: Icon(Icons.receipt_long_outlined, color: l.textMuted));
    return Semantics(
      button: canOpen,
      label: context.tr('bill.receiptOpen'),
      child: InkWell(
        key: const ValueKey('bill-mini'),
        borderRadius: BorderRadius.circular(l.rInner),
        onTap: canOpen ? () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ReceiptScreen(bill: bill))) : null,
        child: ConstrainedBox(constraints: BoxConstraints(minWidth: l.minTap, minHeight: l.minTap), child: Center(child: pic)),
      ),
    );
  }
}

/// Name (left), details line under it, total (right, fixed width). [total] is the field of the screen (parsing stays there).
class BillHead extends StatelessWidget {
  const BillHead({super.key, required this.bill, required this.total, required this.sign, required this.onTotal, required this.onName, required this.details});

  final Bill bill;
  final TextEditingController total;
  final String sign;
  final ValueChanged<String> onTotal;
  final ValueChanged<String> onName;

  /// The quiet line with category, date and currency (tap opens the details; owned by the screen).
  final Widget details;

  Future<void> _edit(BuildContext context) async {
    final done = await showDialog<String>(context: context, builder: (_) => _NameDialog(initial: bill.purpose));
    if (done != null && done.trim() != bill.purpose) onName(done.trim());
  }

  @override
  Widget build(BuildContext context) {
    final l = FasanLook.of(context), tt = Theme.of(context).textTheme;
    final empty = bill.purpose.isEmpty;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: FasanSpace.s, vertical: FasanSpace.xs),
      decoration: BoxDecoration(color: l.surfaceAlt, borderRadius: BorderRadius.circular(l.rCard)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        BillMini(bill: bill),
        const SizedBox(width: FasanSpace.xs),
        Expanded(
          child: InkWell(
              key: const ValueKey('bill-name'),
              borderRadius: BorderRadius.circular(l.rInner),
              onTap: () => _edit(context),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: l.minTap - 8),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    empty ? context.tr('bill.purpose') : bill.purpose,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: tt.titleMedium!.copyWith(color: empty ? l.textMuted : null),
                  ),
                ),
              ),
          ),
        ),
        const SizedBox(width: FasanSpace.s),
        SizedBox(
          width: 124,
          child: Semantics(
            label: context.tr('bill.total'),
            child: TextField(
            key: const ValueKey('bill-total'),
            controller: total,
            textAlign: TextAlign.end,
            decoration: InputDecoration(hintText: '0,00', suffixText: sign, isDense: true, border: InputBorder.none),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: tt.titleMedium!.copyWith(fontWeight: FontWeight.w800),
            onChanged: onTotal,
          ),
          ),
        ),
      ]),
      // the quiet line under the whole row: category, date, currency – the full width, so nothing is cut at the total
      details,
      ]),
    );
  }
}

/// The dialog owns its controller: disposing it after `showDialog` returns would hit the closing animation (monkey test).
class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.initial});
  final String initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _c = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext ctx) => AlertDialog(
        title: Text(ctx.tr('bill.nameEdit')),
        content: TextField(
          key: const ValueKey('name-field'),
          controller: _c,
          autofocus: true,
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(hintText: ctx.tr('bill.purpose')),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(key: const ValueKey('name-cancel'), onPressed: () => Navigator.pop(ctx), child: Text(ctx.tr('s.cancel'))),
          FilledButton(key: const ValueKey('name-apply'), onPressed: () => Navigator.pop(ctx, _c.text), child: Text(ctx.tr('bill.nameApply'))),
        ],
      );
}
