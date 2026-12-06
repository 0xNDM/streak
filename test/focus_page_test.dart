import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:streak/core/routing/app_navigator.dart';
import 'package:streak/core/widgets/celebration_overlay.dart';
import 'package:streak/features/focus/data/focus_session.dart';
import 'package:streak/features/focus/pages/focus_page.dart';
import 'package:streak/features/focus/state/focus_controller.dart';
import 'package:streak/features/focus/widgets/timer_clocks.dart';

import 'support/app_harness.dart';

class _CompletedFlowFocusController extends FocusController {
  _CompletedFlowFocusController({required FocusSession savedSession})
      : _saved = savedSession;

  final FocusSession _saved;

  @override
  bool get isActive => true;

  @override
  bool get isCompleted => true;

  @override
  bool get isRunning => false;

  @override
  int get targetMinutes => 0;

  @override
  int get elapsedSeconds => _saved.seconds;

  @override
  FocusSession? get savedCompletedSession => _saved;
}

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

  testWidgets('starting a session stays on the timer instead of popping back',
      (tester) async {
    await pumpScreen(
      tester,
      const Scaffold(body: SizedBox.shrink()),
      settings: {'focusKeepAwake': false},
    );

    AppNavigator.push(
      const FocusPage(startHabitId: '', startMinutes: 25),
      fade: true,
      name: FocusPage.routeName,
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.byType(FocusPage), findsOneWidget);
  });

  testWidgets(
      'tapping background or clock does not pause Flowtime or Countdown; explicit Pause pauses and shows auto-end pill',
      (tester) async {
    await pumpScreen(
      tester,
      const Scaffold(body: SizedBox.shrink()),
      settings: {'focusKeepAwake': false, 'focusLeadIn': false},
    );

    final focus = tester.element(find.byType(Scaffold)).read<FocusController>();

    for (final targetMinutes in const [0, 25]) {
      focus.start(habitId: '', targetMinutes: targetMinutes);
      AppNavigator.push(
        const FocusPage(),
        fade: true,
        name: FocusPage.routeName,
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      expect(focus.isRunning, isTrue);

      await tester.tap(find.byType(FocusClock));
      await tester.pump(const Duration(milliseconds: 350));
      expect(focus.isRunning, isTrue);
      expect(find.byKey(const ValueKey('focus-paused-pill')), findsNothing);

      await tester.tapAt(const Offset(16, 200));
      await tester.pump(const Duration(milliseconds: 350));
      expect(focus.isRunning, isTrue);
      expect(find.byKey(const ValueKey('focus-paused-pill')), findsNothing);

      await tester.tap(find.text('Pause'));
      await tester.pump();
      expect(focus.isRunning, isFalse);
      expect(focus.pausedAt, isNotNull);
      expect(find.byKey(const ValueKey('focus-paused-pill')), findsOneWidget);
      expect(find.text('Paused <1m · auto-ends at 30m'), findsOneWidget);

      await tester.tap(find.text('Resume'));
      await tester.pump();
      expect(focus.isRunning, isTrue);
      expect(find.byKey(const ValueKey('focus-paused-pill')), findsNothing);

      await tester.runAsync(() => focus.stop(completed: false));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
    }
  });

  testWidgets(
      'completed banner displays actual saved duration instead of 0m for Flowtime',
      (tester) async {
    final now = DateTime.now();
    final completed = _CompletedFlowFocusController(
      savedSession: FocusSession(
        id: 'flow-done-1',
        habitId: '',
        targetMinutes: 0,
        pauseSeconds: 0,
        completed: true,
        startedAt: now.subtract(const Duration(minutes: 42)),
        endedAt: now,
      ),
    );
    addTearDown(completed.dispose);

    await pumpScreen(
      tester,
      const Scaffold(body: SizedBox.shrink()),
      settings: {
        'focusKeepAwake': false,
        'celebration': CelebrationStyle.none.index,
      },
    );

    AppNavigator.push(
      ChangeNotifierProvider<FocusController>.value(
        value: completed,
        child: const FocusPage(),
      ),
      fade: true,
      name: FocusPage.routeName,
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('Completed 42m focused session'), findsOneWidget);
    expect(find.textContaining('Completed 0m'), findsNothing);
  });

  testWidgets(
      'discarded short session pops silently without showing older session snackbar',
      (tester) async {
    await pumpScreen(
      tester,
      const Scaffold(body: SizedBox.shrink()),
      settings: {'focusKeepAwake': false, 'focusLeadIn': false},
    );

    final focus = tester.element(find.byType(Scaffold)).read<FocusController>();
    await tester.runAsync(
      () => focus.addSession(
        habitId: '',
        startedAt: DateTime.now().subtract(const Duration(hours: 2)),
        minutes: 25,
      ),
    );

    focus.start(habitId: '', targetMinutes: 25);
    AppNavigator.push(
      const FocusPage(),
      fade: true,
      name: FocusPage.routeName,
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(FocusPage), findsOneWidget);

    await tester.runAsync(() => focus.stop(completed: false));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.byType(FocusPage), findsNothing);
    expect(find.textContaining('recorded'), findsNothing);
  });
}
