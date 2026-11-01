import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:streak/features/focus/data/focus_session.dart';
import 'package:streak/features/focus/pages/focus_page.dart';
import 'package:streak/features/focus/state/focus_controller.dart';
import 'package:streak/features/focus/widgets/mini_timer_chip.dart';
import 'package:streak/features/settings/state/settings_controller.dart';

import 'support/app_harness.dart';

void main() {
  useEmptyStore();

  setUp(() {
    for (final name in const [
      'dev.fluttercommunity.plus/wakelock',
      'flutter.baseflow.com/permissions/methods',
    ]) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel(name), (call) async => 1);
    }
  });

  testWidgets(
      'MiniTimerChip returns shrink when focus is not enabled or not active',
      (tester) async {
    await pumpScreen(
      tester,
      const Scaffold(
        body: Center(
          child: SizedBox(
            width: 184,
            child: MiniTimerChip(compact: false),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(LucideIcons.timer), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets(
      'Expanded MiniTimerChip displays running session with timer, progress, and status',
      (tester) async {
    await pumpScreen(
      tester,
      const Scaffold(
        body: Center(
          child: SizedBox(
            width: 184,
            child: MiniTimerChip(compact: false),
          ),
        ),
      ),
    );

    final focus =
        tester.element(find.byType(Scaffold)).read<FocusController>();
    focus.start(habitId: '', targetMinutes: 25);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(focus.isActive, isTrue);
    expect(find.text(formatDuration(focus.displaySeconds)), findsOneWidget);
    expect(find.byIcon(LucideIcons.timer), findsOneWidget);
    expect(find.text('Focusing'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
  });

  testWidgets(
      'Expanded MiniTimerChip displays paused state styling and icon',
      (tester) async {
    await pumpScreen(
      tester,
      const Scaffold(
        body: Center(
          child: SizedBox(
            width: 184,
            child: MiniTimerChip(compact: false),
          ),
        ),
      ),
    );

    final focus =
        tester.element(find.byType(Scaffold)).read<FocusController>();
    focus.start(habitId: '', targetMinutes: 25);
    await tester.pump();
    focus.pause();
    await tester.pump();

    expect(focus.isRunning, isFalse);
    expect(find.byIcon(LucideIcons.pause), findsOneWidget);
    expect(find.text('Paused'), findsOneWidget);
    expect(find.text(formatDuration(focus.displaySeconds)), findsOneWidget);
  });

  testWidgets(
      'Expanded MiniTimerChip displays flow session (no target) without progress bar',
      (tester) async {
    await pumpScreen(
      tester,
      const Scaffold(
        body: Center(
          child: SizedBox(
            width: 184,
            child: MiniTimerChip(compact: false),
          ),
        ),
      ),
    );

    final focus =
        tester.element(find.byType(Scaffold)).read<FocusController>();
    focus.start(habitId: '', targetMinutes: 0);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(focus.isFlow, isTrue);
    expect(find.byIcon(LucideIcons.flame), findsOneWidget);
    expect(find.text('Flow'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.text(formatDuration(focus.displaySeconds)), findsOneWidget);
  });

  testWidgets(
      'Compact MiniTimerChip renders within 52px width without overflow',
      (tester) async {
    await pumpScreen(
      tester,
      const Scaffold(
        body: Center(
          child: SizedBox(
            width: 52,
            child: MiniTimerChip(compact: true),
          ),
        ),
      ),
    );

    final focus =
        tester.element(find.byType(Scaffold)).read<FocusController>();
    focus.start(habitId: '', targetMinutes: 25);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.text(formatDuration(focus.displaySeconds)), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byIcon(LucideIcons.timer), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Tapping MiniTimerChip opens focus page when active',
      (tester) async {
    await pumpScreen(
      tester,
      const Scaffold(
        body: Center(
          child: SizedBox(
            width: 184,
            child: MiniTimerChip(compact: false),
          ),
        ),
      ),
    );

    final focus =
        tester.element(find.byType(Scaffold)).read<FocusController>();
    focus.start(habitId: '', targetMinutes: 25);
    await tester.pump();

    await tester.tap(find.byType(MiniTimerChip));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(FocusPage), findsOneWidget);
  });
}
