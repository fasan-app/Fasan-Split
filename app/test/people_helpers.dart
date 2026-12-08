// SPDX-License-Identifier: MPL-2.0
// Test helpers for the sheet „Beteiligte“ (Entwurf A4): the people of a bill are no longer chips on the screen.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Opens the sheet and taps person [i]: „now tap their items“ (sheet closes).
Future<void> pickPerson(WidgetTester tester, int i) async {
  await _openSheet(tester);
  await tester.tap(find.byKey(ValueKey('member-$i')));
  await tester.pumpAndSettle();
}

/// Opens the sheet and the ⋮ menu of person [i] (visible twin of the long press).
Future<void> personMenu(WidgetTester tester, int i) async {
  await _openSheet(tester);
  await tester.tap(find.byKey(ValueKey('member-menu-$i')));
  await tester.pumpAndSettle();
}

/// Opens the sheet „Beteiligte“ unless it is open already.
Future<void> _openSheet(WidgetTester tester) async {
  if (find.byKey(const ValueKey('members-done')).evaluate().isNotEmpty) return;
  await tester.tap(find.byKey(const ValueKey('members-row')));
  await tester.pumpAndSettle();
}

Future<void> openMembers(WidgetTester tester) => _openSheet(tester);
