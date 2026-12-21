// SPDX-License-Identifier: MPL-2.0
// Regel-Tor (Register 54, 21.12.): jede maschinell prüfbare Regel aus docs/REGELWERK-OBERFLAECHE.md und
// docs/PRUEFLISTE-OBERFLAECHE.md als Test, der den Push blockiert. Regeln, die nur als Text dastanden, wurden
// wiederholt gebrochen; hier scheitert der Lauf stattdessen.
//
// Sperrklinke: Verstöße, die es am 21.12. schon gab, stehen mit Grund in [_known] (und in docs/BACKLOG.md „Regel-Tor“).
// Jeder NEUE Verstoß lässt den Test scheitern. Ist ein bekannter Verstoß behoben, scheitert der Test ebenfalls, bis sein
// Eintrag gelöscht ist: die Liste kann nur schrumpfen.
//
// Erweitern: neue Bildschirme in [_screens], neue Regeln als [_rules]-Eintrag mit Quellenkürzel. Alle Daten erfunden.
// Bericht aller Verstöße: FASAN_TOR_REPORT=1 flutter test test/regel_tor_test.dart
// Ursache einer Bewegung: FASAN_TOR_DEBUG=1 flutter test test/regel_tor_test.dart --plain-name "<Name>"
import 'dart:io';

import 'package:fasan_core/bill.dart';
import 'package:fasan_split/main.dart';
import 'package:fasan_split/state/store.dart';
import 'package:fasan_split/ui/flow.dart';
import 'package:fasan_split/ui/hints.dart' show PulseRing;
import 'package:fasan_split/ui/home.dart';
import 'package:fasan_split/ui/look_defaults.dart';
import 'package:fasan_ui/fasan_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fonts.dart';

Bill _bill() => Bill(
      id: 'tor',
      created: DateTime(2026, 12, 21),
      purpose: 'Café Ausgedacht',
      total: 2350,
      items: [
        BillItem(name: 'Milchkaffee', amount: 820),
        BillItem(name: 'Apfelkuchen', amount: 690),
        BillItem(name: 'Brötchen mit Käse', amount: 840),
      ],
      people: [Person('Mira', 0), Person('Tom', 1)],
    );

/// Screens checked by every rule. Name → builder of the `home` widget.
final Map<String, Widget Function(BillStore)> _screens = {
  'Start leer': (_) => const HomeScreen(),
  'Start mit Bon': (s) {
    s.upsert(_bill());
    return const HomeScreen();
  },
  'Bon-Ansicht': (s) {
    final b = _bill();
    s.upsert(b);
    return ReviewScreen(bill: b);
  },
};

/// Phone (393 × 873 dp) and the smallest case 320 × 568 dp (RW 7.9).
const _sizes = {'Handy': Size(1080, 2400), 'Klein': Size(880, 1562)};

typedef _Rule = Future<List<String>> Function(WidgetTester tester, Size size);

/// Each rule returns its violations (empty = kept).
final Map<String, _Rule> _rules = {
  'RW 2.1 Tippfläche ≥ 48 dp': (t, _) => _guideline(t, androidTapTargetGuideline),
  'RW 1.6/G1 Tippbares ist benannt': (t, _) => _guideline(t, labeledTapTargetGuideline),
  'RW 1.8/C2 Textkontrast ≥ 4,5:1': (t, _) => _guideline(t, textContrastGuideline),
  'Nutzer 06.11. Tastatur verschiebt nichts': _keyboard,
  'A2 Bewegung ≤ 5 s, danach Ruhe': _motion,
};

/// Violations that existed on 21.12. Key: `'Regel · Bildschirm · Größe'`. Value: why it is not fixed yet.
/// Only shrinks. Details and plan: docs/BACKLOG.md „Regel-Tor“.
const Map<String, String> _known = {
  // Profil-Knopf oben rechts ist 44 dp hoch (Register 54, BACKLOG R1). Größer heißt sichtbar höhere Kopfleiste → Entwurf nötig.
  'RW 2.1 Tippfläche ≥ 48 dp · Start mit Bon · Handy': 'Profil-Knopf 44 dp (R1)',
  'RW 2.1 Tippfläche ≥ 48 dp · Start mit Bon · Klein': 'Profil-Knopf 44 dp (R1)',
  // Bon-Kopf: Name 40–42 dp, Zeile Kategorie · Datum 40 dp, Filter „Nur offene“ 40 dp (R2). Widerspricht dem Wunsch nach
  // dichtem Kopf (Register 52) → Abwägung durch den Nutzer, dann Entwurf.
  'RW 2.1 Tippfläche ≥ 48 dp · Bon-Ansicht · Handy': 'Bon-Kopf-Zeilen 40–42 dp (R2)',
  'RW 2.1 Tippfläche ≥ 48 dp · Bon-Ansicht · Klein': 'Bon-Kopf-Zeilen 40–42 dp (R2)',
  // Zeile „Beteiligte“: gemessen 1,92:1, vermutlich weiße Initialen auf hellen Personenfarben (R3).
  'RW 1.8/C2 Textkontrast ≥ 4,5:1 · Bon-Ansicht · Handy': 'Initialen auf Personenfarbe (R3)',
  'RW 1.8/C2 Textkontrast ≥ 4,5:1 · Bon-Ansicht · Klein': 'Initialen auf Personenfarbe (R3)',
};

Future<void> _pump(WidgetTester tester, Widget Function(BillStore) screen, Size size, {bool reduceMotion = true}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  final s = BillStore.memory();
  await tester.pumpWidget(SplitApp(
    store: s,
    ui: FasanController(settings: newInstallLook(FasanSettings(reduceMotion: reduceMotion))),
    home: screen(s),
  ));
  await tester.pumpAndSettle();
}

void main() {
  // Echte Schriften: mit der Testschrift Ahem sind Breiten (Überlauf) und Kontrast nicht die, die Nutzer sehen.
  setUpAll(loadTestFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final MapEntry(key: rule, value: check) in _rules.entries) {
    for (final MapEntry(key: name, value: screen) in _screens.entries) {
      for (final MapEntry(key: sizeName, value: size) in _sizes.entries) {
        final key = '$rule · $name · $sizeName';
        testWidgets(key, (tester) async {
          await _pump(tester, screen, size, reduceMotion: !rule.startsWith('A2'));
          final found = await check(tester, size);
          if (Platform.environment['FASAN_TOR_REPORT'] != null && found.isNotEmpty) {
            // ignore: avoid_print
            print('VERSTOSS $key\n  ${found.join('\n  ')}');
          }
          if (_known.containsKey(key)) {
            expect(found, isNotEmpty, reason: 'Bekannter Verstoß ist behoben: „$key“ aus _known und BACKLOG löschen.');
          } else {
            expect(found, isEmpty, reason: 'NEUER Verstoß gegen $rule:\n${found.join('\n')}');
          }
        });
      }
    }
  }

  // Bausteine, die auf den Bildschirmen oben nur in bestimmten Zuständen erscheinen, einzeln geprüft (V1 vom 06.11.).
  testWidgets('A2 · Baustein PulseRing: höchstens 5 s Bewegung, danach Ruhe', (tester) async {
    await _pump(tester, (_) => const Scaffold(body: Center(child: PulseRing(active: true, child: SizedBox(width: 48, height: 48)))),
        _sizes['Handy']!, reduceMotion: false);
    expect(await _motion(tester, Size.zero), isEmpty);
  });

  test('RW 2.11 / Nutzer „Spaltmaße“: Abstände im 4-dp-Raster, keine neuen Ausreißer', () {
    final found = <String>{};
    final re = RegExp(r'(EdgeInsets\.[a-zA-Z]+\([^)]*\)|SizedBox\((?:width|height): *[0-9.]+)');
    for (final f in Directory('lib/ui').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      for (final line in f.readAsLinesSync()) {
        for (final m in re.allMatches(line)) {
          for (final n in RegExp(r'(?<![\w.])(\d+(?:\.\d+)?)').allMatches(m.group(0)!)) {
            final v = double.parse(n.group(1)!);
            if (v % 4 != 0 && v > 2) found.add('${f.path.replaceFirst('lib/ui/', '')}: ${m.group(0)}');
          }
        }
      }
    }
    final added = found.difference(_knownOffGrid);
    final fixed = _knownOffGrid.difference(found);
    if (Platform.environment['FASAN_TOR_REPORT'] != null) {
      // ignore: avoid_print
      print('RASTER\n${(found.toList()..sort()).map((e) => "  '$e',").join('\n')}');
    }
    expect(added, isEmpty, reason: 'Neue Abstände außerhalb des 4-dp-Rasters:\n${added.join('\n')}');
    expect(fixed, isEmpty, reason: 'Behoben, bitte aus _knownOffGrid löschen:\n${fixed.join('\n')}');
  });
}

Future<List<String>> _guideline(WidgetTester tester, AccessibilityGuideline g) async {
  final handle = tester.ensureSemantics();
  try {
    final r = await g.evaluate(tester);
    if (r.passed) return const [];
    return r.reason!
        .split('\n')
        .where((l) => l.trim().isNotEmpty && !l.contains('See also'))
        .map((l) => l.replaceAll(RegExp(r'\s+'), ' ').trim())
        .toList();
  } finally {
    handle.dispose();
  }
}

/// Nothing above the keyboard (and the bar that sits on it) moves when the keyboard opens.
/// Only screens with a text field: elsewhere no keyboard can open.
Future<List<String>> _keyboard(WidgetTester tester, Size size) async {
  if (find.byType(EditableText).evaluate().isEmpty) return const [];
  final before = _textRects(tester);
  tester.view.viewInsets = const FakeViewPadding(bottom: 300 * 2.75);
  await tester.pumpAndSettle();
  final after = _textRects(tester);
  final limit = size.height / 2.75 - 300 - 80;
  final moved = <String>[];
  for (final e in before.entries) {
    final a = after[e.key];
    if (a == null || e.value.bottom > limit) continue;
    if ((a.top - e.value.top).abs() > 0.5 || (a.left - e.value.left).abs() > 0.5) {
      moved.add('„${e.key}“ ${_pt(e.value.topLeft)} → ${_pt(a.topLeft)}');
    }
  }
  return moved;
}

/// A2: in 30 s at most 5 s of motion in total, then rest. Two impulses are allowed (the second after 8–10 s).
Future<List<String>> _motion(WidgetTester tester, Size size) async {
  var movingMs = 0;
  for (var i = 0; i < 300; i++) {
    if (tester.binding.hasScheduledFrame) {
      movingMs += 100;
      if (Platform.environment['FASAN_TOR_DEBUG'] != null) _whoMoves(tester);
    }
    await tester.pump(const Duration(milliseconds: 100));
  }
  return [
    if (movingMs > 5000) 'Bewegung lief $movingMs ms von 30 s (höchstens 5000)',
    if (tester.binding.hasScheduledFrame) 'nach 30 s läuft noch eine Animation',
  ];
}

/// Debug aid: the framework prints the stack of the code that started the running animation.
void _whoMoves(WidgetTester tester) {
  try {
    tester.binding.debugAssertNoTransientCallbacks('Regel-Tor: wer bewegt sich?');
  } on FlutterError {
    // the stack was printed by the framework; nothing else to do
  }
}

String _pt(Offset o) => '(${o.dx.toStringAsFixed(0)}, ${o.dy.toStringAsFixed(0)})';

Map<String, Rect> _textRects(WidgetTester tester) {
  final out = <String, Rect>{};
  for (final e in find.byType(Text).evaluate()) {
    final w = e.widget as Text;
    final key = w.data ?? w.textSpan?.toPlainText() ?? '';
    if (key.isEmpty || out.containsKey(key)) continue;
    final box = e.renderObject as RenderBox?;
    if (box == null || !box.hasSize || !box.attached) continue;
    out[key] = box.localToGlobal(Offset.zero) & box.size;
  }
  return out;
}

/// Spacing off the 4-dp grid on 21.12. Fixing changes the visible layout, so each needs an approved draft first
/// (CLAUDE.md „Gestaltung nie ohne Freigabe“). Only shrinks.
const Set<String> _knownOffGrid = {
  'assign.dart: EdgeInsets.symmetric(horizontal: 6, vertical: FasanSpace.s)',
  'bill_head.dart: SizedBox(width: 34',
  'bill_pdf.dart: SizedBox(height: 6',
  'bill_screen.dart: EdgeInsets.only(bottom: 6)',
  'bill_screen.dart: EdgeInsets.only(right: 6)',
  'bill_tile.dart: SizedBox(width: 34',
  'change_badge.dart: EdgeInsets.symmetric(horizontal: n > 9 ? 4 : 0)',
  'collab_chat.dart: EdgeInsets.only(top: 6, bottom: 6, right: 16)',
  'collab_chat.dart: SizedBox(height: 6',
  'collab_chat.dart: SizedBox(width: 3',
  'collab_panel.dart: SizedBox(width: 6',
  'collab_sent_items.dart: EdgeInsets.only(bottom: 6)',
  'common.dart: EdgeInsets.all(6)',
  'common.dart: EdgeInsets.only(top: 6)',
  'common.dart: SizedBox(width: 6',
  'flow.dart: EdgeInsets.only(top: 6)',
  'flow.dart: SizedBox(width: 6',
  'friends_page.dart: EdgeInsets.symmetric(horizontal: 7, vertical: 1)',
  'group_header.dart: EdgeInsets.symmetric(horizontal: 10)',
  'history.dart: EdgeInsets.symmetric(vertical: 6)',
  'home.dart: EdgeInsets.fromLTRB(FasanSpace.m, 0, FasanSpace.m, 150 + MediaQuery.paddingOf(context)',
  'home_bars.dart: EdgeInsets.symmetric(horizontal: 3)',
  'home_bars.dart: EdgeInsets.symmetric(horizontal: 7, vertical: 2)',
  'home_lists.dart: SizedBox(width: 6',
  'join_screen.dart: EdgeInsets.symmetric(vertical: 3)',
  'join_screen.dart: SizedBox(width: 22',
  'my_balance.dart: EdgeInsets.symmetric(horizontal: 6, vertical: 4)',
  'my_balance.dart: SizedBox(width: 6',
  'pairing_ui.dart: SizedBox(width: 18',
  'perf_test.dart: EdgeInsets.only(bottom: 6)',
  'perf_test.dart: SizedBox(height: 62',
  'person_profile.dart: SizedBox(width: 6',
  'receipt_view.dart: EdgeInsets.fromLTRB(6, 4, 14, 4)',
  'receipt_view.dart: EdgeInsets.only(top: 6)',
  'receipt_view.dart: EdgeInsets.symmetric(horizontal: 10, vertical: 6)',
  'receipt_view.dart: EdgeInsets.symmetric(vertical: 6, horizontal: 4)',
  'receipt_view.dart: SizedBox(width: 6',
  'settings_screen.dart: EdgeInsets.symmetric(vertical: 3)',
  'update_ui.dart: EdgeInsets.only(bottom: 6)',
  'when_where.dart: SizedBox(width: 6',
};
