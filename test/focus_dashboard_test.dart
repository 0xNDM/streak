import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/home_shell.dart';
import 'package:streak/core/database/local_store.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/features/focus/data/focus_label.dart';
import 'package:streak/features/focus/data/focus_session.dart';
import 'package:streak/features/focus/pages/focus_dashboard_page.dart';
import 'package:streak/features/focus/pages/focus_setup_page.dart';
import 'package:streak/features/focus/state/focus_controller.dart';
import 'package:streak/features/focus/widgets/focus_dashboard_header.dart';
import 'package:streak/features/focus/widgets/focus_duration_fields.dart';
import 'package:streak/features/focus/widgets/focus_label_picker.dart';
import 'package:streak/features/focus/widgets/focus_labels_view.dart';
import 'package:streak/features/focus/widgets/focus_dashboard_widgets.dart';
import 'package:streak/features/focus/widgets/focus_setup_dialog.dart';
import 'package:streak/features/focus/widgets/mini_timer_chip.dart';

import 'support/app_harness.dart';

Future<void> _addLabel(String id, String name) async {
  final labels = LocalStore.readFocusLabels();
  if (labels.any((label) => label.id == id)) return;
  await LocalStore.writeFocusLabels([
    ...labels,
    FocusLabel(id: id, name: name, colorValue: 0xFF3B82F6),
  ]);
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

  testWidgets('Focus dashboard is the default primary page on Windows',
      (tester) async {
    if (!Platform.isWindows) return;

    await pumpScreen(tester, const HomeShell());
    expect(find.byType(FocusDashboardPage), findsOneWidget);
    expect(find.byType(FocusDashboardHeader), findsOneWidget);
    expect(find.text("Today's Sessions"), findsOneWidget);
  });

  testWidgets('Today sub-tab displays today sessions with duration and time range',
      (tester) async {
    final now = DateTime.now();
    final sessionToday = FocusSession(
      id: 'session-1',
      habitId: '',
      targetMinutes: 25,
      pauseSeconds: 0,
      completed: true,
      startedAt: now.subtract(const Duration(minutes: 30)),
      endedAt: now.subtract(const Duration(minutes: 5)),
      labelIds: const ['deep-work'],
    );

    await tester.runAsync(() async {
      await _addLabel('deep-work', 'Deep Work');
      await LocalStore.writeFocusSession(sessionToday);
    });

    await pumpScreen(tester, const FocusDashboardPage());
    await tester.pumpAndSettle();

    expect(find.byType(FocusDashboardHeader), findsOneWidget);
    expect(find.text('25m'), findsWidgets);
    expect(find.text('Deep Work'), findsOneWidget);
    expect(find.byType(FocusSessionCard), findsOneWidget);
  });

  testWidgets('Analytics sub-tab shows charts, metric cards, and activity map',
      (tester) async {
    final now = DateTime.now();
    final session = FocusSession(
      id: 'session-1',
      habitId: '',
      targetMinutes: 45,
      pauseSeconds: 0,
      completed: true,
      startedAt: now.subtract(const Duration(minutes: 45)),
      endedAt: now,
    );

    await tester.runAsync(() async {
      await LocalStore.writeFocusSession(session);
    });

    await pumpScreen(tester, const FocusDashboardPage());
    await tester.pumpAndSettle();

    // Switch to Analytics sub-tab
    await tester.tap(find.text('Analytics'));
    await tester.pumpAndSettle();

    expect(find.text('Activity Map'), findsOneWidget);
    expect(find.byType(FocusActivityMap), findsOneWidget);
    expect(find.byType(FocusMetricCard), findsWidgets);
  });

  testWidgets('Tapping Start Session opens focus setup', (tester) async {
    await pumpScreen(tester, const FocusDashboardPage());
    await tester.pumpAndSettle();

    final startButton = find.text('Start Session');
    expect(startButton, findsOneWidget);

    await tester.tap(startButton);
    await tester.pumpAndSettle();

    if (Platform.isWindows) {
      expect(find.byType(FocusSetupDialog), findsOneWidget);
    } else {
      expect(find.byType(FocusSetupPage), findsOneWidget);
    }
  });

  test('Database roundtrip: Focus sessions are stored and retrieved safely',
      () async {
    final session = FocusSession(
      id: 'db-test-1',
      habitId: 'habit-101',
      targetMinutes: 30,
      pauseSeconds: 0,
      completed: true,
      startedAt: DateTime(2026, 10, 9, 8, 30),
      endedAt: DateTime(2026, 10, 9, 9),
      labelIds: const ['coding'],
    );

    await LocalStore.writeFocusSession(session);
    final stored = LocalStore.readFocusSessions();

    expect(stored.any((s) => s.id == 'db-test-1'), isTrue);
    final retrieved = stored.firstWhere((s) => s.id == 'db-test-1');
    expect(retrieved.habitId, 'habit-101');
    expect(retrieved.pauseSeconds, 0);
    expect(retrieved.seconds, 1800);
    expect(retrieved.labelIds, ['coding']);
    expect(retrieved.completed, isTrue);
  });

  testWidgets('Deleting a focus session in Today tab prompts confirm dialog and removes it',
      (tester) async {
    final now = DateTime.now();
    final session = FocusSession(
      id: 'session-to-delete',
      habitId: '',
      targetMinutes: 20,
      pauseSeconds: 0,
      completed: true,
      startedAt: now.subtract(const Duration(minutes: 25)),
      endedAt: now.subtract(const Duration(minutes: 5)),
      labelIds: const ['quick-review'],
    );

    await tester.runAsync(() async {
      await _addLabel('quick-review', 'Quick Review');
      await LocalStore.writeFocusSession(session);
    });

    await pumpScreen(tester, const FocusDashboardPage());
    await tester.pumpAndSettle();

    expect(find.text('Quick Review'), findsOneWidget);
    expect(find.byIcon(LucideIcons.trash2), findsOneWidget);

    await tester.tap(find.byIcon(LucideIcons.trash2));
    await tester.pumpAndSettle();

    // Confirm dialog should be visible
    expect(find.text('Delete'), findsOneWidget);

    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    // Session should be removed from the UI
    expect(find.text('Quick Review'), findsNothing);

    // And removed from LocalStore
    final stored = LocalStore.readFocusSessions();
    expect(stored.any((s) => s.id == 'session-to-delete'), isFalse);
  });

  testWidgets('Today tab opens show-all sessions dialog for many sessions',
      (tester) async {
    final now = DateTime.now();
    final sessions = [
      for (var i = 0; i < 5; i++)
        FocusSession(
          id: 'session-many-$i',
          habitId: '',
          targetMinutes: 15,
          pauseSeconds: 0,
          completed: true,
          startedAt: now.subtract(Duration(minutes: 15 + i * 40)),
          endedAt: now.subtract(Duration(minutes: i * 40)),
          labelIds: ['session-$i'],
        ),
    ];

    await tester.runAsync(() async {
      for (var i = 0; i < sessions.length; i++) {
        await _addLabel('session-$i', 'Session $i');
        await LocalStore.writeFocusSession(sessions[i]);
      }
    });

    await pumpScreen(tester, const FocusDashboardPage());
    await tester.pumpAndSettle();

    expect(find.byType(FocusSessionCard), findsNWidgets(3));
    expect(find.text('See all 5 sessions'), findsOneWidget);
    expect(find.text('Session 3'), findsNothing);
    expect(find.text('Session 4'), findsNothing);

    await tester.tap(find.text('See all 5 sessions'));
    await tester.pumpAndSettle();

    expect(find.text(DateFormat('EEE, MMM d').format(now)), findsOneWidget);
    expect(find.text('Session 0'), findsOneWidget);
    expect(find.text('Session 4'), findsOneWidget);
  });

  testWidgets('Rail mini timer chip appears while a session is active',
      (tester) async {

    if (!Platform.isWindows) return;

    await pumpScreen(tester, const HomeShell());
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    await tester.pumpAndSettle();

    expect(find.byType(MiniTimerChip), findsOneWidget);

    final focus =
        tester.element(find.byType(HomeShell)).read<FocusController>();
    expect(focus.isActive, isFalse);
    expect(find.text(formatDuration(focus.displaySeconds)), findsNothing);

    focus.start(habitId: '', targetMinutes: 25);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(focus.isActive, isTrue);
    expect(find.text(formatDuration(focus.displaySeconds)), findsOneWidget);

    focus.pause();
    await tester.pump();

    expect(find.byType(MiniTimerChip), findsOneWidget);
    expect(find.text(formatDuration(focus.displaySeconds)), findsOneWidget);
  });

  testWidgets('Labels sub-tab displays labels management view and editable sessions',
      (tester) async {
    final now = DateTime.now();
    final session = FocusSession(
      id: 'session-editable',
      habitId: '',
      targetMinutes: 25,
      pauseSeconds: 0,
      completed: true,
      startedAt: now.subtract(const Duration(hours: 2)),
      endedAt: now.subtract(const Duration(hours: 1, minutes: 35)),
      labelIds: const ['work'],
    );

    await tester.runAsync(() async {
      await _addLabel('work', 'Work');
      await LocalStore.writeFocusSession(session);
    });

    await pumpScreen(tester, const FocusDashboardPage());
    await tester.pumpAndSettle();

    // Switch to Labels sub-tab
    await tester.tap(find.text('Labels'));
    await tester.pumpAndSettle();

    expect(find.byType(FocusLabelsView), findsOneWidget);
    expect(find.text('Work'), findsWidgets);
    expect(find.text('Recent Sessions (Editable)'), findsOneWidget);

    final threeDot = find.byIcon(LucideIcons.ellipsis);
    expect(threeDot, findsWidgets);
    await tester.tap(threeDot.first);
    await tester.pumpAndSettle();

    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Archive Label'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
  });

  group('FocusActivityMap.computeColorScale', () {
    test('returns default range when there are no positive days', () {
      expect(FocusActivityMap.computeColorScale(const {}), (min: 0, max: 60));
      expect(
        FocusActivityMap.computeColorScale(const {'01-12-2026': 0}),
        (min: 0, max: 60),
      );
    });

    test('uses zero lower bound when fewer than 4 active days exist', () {
      expect(
        FocusActivityMap.computeColorScale(const {
          '01-12-2026': 15,
          '02-12-2026': 45,
        }),
        (min: 0, max: 60),
      );
      expect(
        FocusActivityMap.computeColorScale(const {
          '01-12-2026': 15,
          '02-12-2026': 120,
          '03-12-2026': 90,
        }),
        (min: 0, max: 120),
      );
    });

    test('filters high and low outliers using 10th/90th percentile bounds', () {
      final dailyMinutes = <String, int>{
        '01-12-2026': 2, // low outlier
        '02-12-2026': 30,
        '03-12-2026': 35,
        '04-12-2026': 40,
        '05-12-2026': 45,
        '06-12-2026': 50,
        '07-12-2026': 55,
        '08-12-2026': 60,
        '09-12-2026': 65,
        '10-12-2026': 70,
        '11-12-2026': 900, // high outlier
      };

      expect(
        FocusActivityMap.computeColorScale(dailyMinutes),
        (min: 30, max: 70),
      );
    });

    test('falls back to zero min when all active values are nearly identical', () {
      final dailyMinutes = <String, int>{
        '01-12-2026': 60,
        '02-12-2026': 60,
        '03-12-2026': 60,
        '04-12-2026': 60,
        '05-12-2026': 60,
      };

      expect(
        FocusActivityMap.computeColorScale(dailyMinutes),
        (min: 0, max: 60),
      );
    });
  });

  testWidgets(
      'FocusActivityMap slices cross-cutoff sessions and builds day tooltips',
      (tester) async {
    AppClock.cutoffHour = 4;
    addTearDown(() => AppClock.cutoffHour = 0);

    final today = AppClock.today();
    final yesterday = today.addDays(-1);
    final crossCutoff = FocusSession(
      id: 'cross-cutoff',
      habitId: '',
      targetMinutes: 150,
      pauseSeconds: 0,
      completed: true,
      startedAt: DateTime(today.year, today.month, today.day, 3, 0),
      endedAt: DateTime(today.year, today.month, today.day, 5, 30),
    );

    await pumpScreen(
      tester,
      Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: FocusActivityMap(
            sessions: [crossCutoff],
            color: const Color(0xFF3B82F6),
          ),
        ),
      ),
      settings: const {'heatmapRolling': true},
    );

    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpAndSettle();

    final locale =
        Localizations.localeOf(tester.element(find.byType(FocusActivityMap)))
            .toString();
    final dateFormat = DateFormat.yMMMd(locale);

    final yesterdayTooltip = '${dateFormat.format(yesterday)} • 1h';
    final todayTooltip = '${dateFormat.format(today)} • 1h 30m';

    expect(find.byTooltip(yesterdayTooltip), findsOneWidget);
    expect(find.byTooltip(todayTooltip), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'New label dialog shows parent color dots, inherits parent color, and preserves customized color',
      (tester) async {
    const studyColor = Color(0xFFEC4899);
    const workColor = Color(0xFF10B981);

    await tester.runAsync(() async {
      await LocalStore.writeFocusLabels([
        FocusLabel(
          id: 'p-study',
          name: 'Study',
          colorValue: studyColor.toARGB32(),
        ),
        FocusLabel(
          id: 'p-work',
          name: 'Work',
          colorValue: workColor.toARGB32(),
        ),
      ]);
    });

    await pumpScreen(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => Column(
            children: [
              ElevatedButton(
                onPressed: () => showCreateOrEditLabelDialog(context),
                child: const Text('Open New'),
              ),
              ElevatedButton(
                onPressed: () => showCreateOrEditLabelDialog(
                  context,
                  preselectedParentId: 'p-study',
                ),
                child: const Text('Open Preselected'),
              ),
            ],
          ),
        ),
      ),
    );
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpAndSettle();

    // Preselected parent initializes hex field to parent's color.
    await tester.tap(find.text('Open Preselected'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField).last).controller?.text,
      '#EC4899',
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // Open blank dialog: starts with defaultTagColors[0].
    await tester.tap(find.text('Open New'));
    await tester.pumpAndSettle();
    final defaultHex =
        '#${FocusController.defaultTagColors[0].toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';
    expect(
      tester.widget<TextField>(find.byType(TextField).last).controller?.text,
      defaultHex,
    );

    // Open parent dropdown and verify parent color dot renders next to Study.
    await tester.tap(find.byType(DropdownButtonFormField<String?>));
    await tester.pumpAndSettle();

    final studyRow = find
        .ancestor(of: find.text('Study').last, matching: find.byType(Row))
        .first;
    final studyDot = find.descendant(
      of: studyRow,
      matching: find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).shape == BoxShape.circle &&
            (w.decoration as BoxDecoration).color == studyColor,
      ),
    );
    expect(studyDot, findsOneWidget);
    expect(tester.getSize(studyDot), const Size(10, 10));

    // Selecting Study auto-updates color to Study's color.
    await tester.tap(find.text('Study').last);
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField).last).controller?.text,
      '#EC4899',
    );

    // Selecting No parent reverts color to defaultTagColors[0].
    await tester.tap(find.byType(DropdownButtonFormField<String?>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('No parent').last);
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField).last).controller?.text,
      defaultHex,
    );

    // Customize hex color manually, then change parent: custom color is preserved.
    await tester.enterText(find.byType(TextField).last, '#FF00AA');
    await tester.pump();
    await tester.tap(find.byType(DropdownButtonFormField<String?>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Work').last);
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField).last).controller?.text,
      '#FF00AA',
    );

    // Save label and verify stored parent and custom color.
    await tester.enterText(find.byType(TextField).first, 'Backend');
    await tester.tap(find.text('Save'));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();

    final focus =
        tester.element(find.byType(Scaffold)).read<FocusController>();
    final created = focus.labels.where((l) => l.name == 'Backend').single;
    expect(created.parentId, 'p-work');
    expect(created.colorValue, 0xFFFF00AA);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'FocusLabelPicker keeps parent row stationary and shows indented sub-panel with multi-select and badge',
      (tester) async {
    await tester.runAsync(() async {
      await LocalStore.writeFocusLabels(const [
        FocusLabel(id: 'p-study', name: 'Study', colorValue: 0xFF3B82F6),
        FocusLabel(
          id: 'c-math',
          name: 'Maths',
          colorValue: 0xFF3B82F6,
          parentId: 'p-study',
        ),
        FocusLabel(
          id: 'c-code',
          name: 'Coding',
          colorValue: 0xFF10B981,
          parentId: 'p-study',
        ),
        FocusLabel(id: 'p-read', name: 'Reading', colorValue: 0xFF8B5CF6),
      ]);
    });

    var selected = <String>{};
    await pumpScreen(
      tester,
      Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => FocusLabelPicker(
            selected: selected,
            onChanged: (next) => setState(() => selected = next),
          ),
        ),
      ),
    );
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpAndSettle();

    final studyYBefore = tester.getTopLeft(find.text('Study')).dy;
    final readingYBefore = tester.getTopLeft(find.text('Reading')).dy;
    expect(find.byKey(const ValueKey('focus-sublabel-panel-p-study')), findsNothing);
    expect(find.text('Maths'), findsNothing);
    expect(find.text('Study > Maths'), findsNothing);

    // Tapping Study opens the indented sub-panel without moving parent chips.
    await tester.tap(find.text('Study'));
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(find.text('Study').first).dy, studyYBefore);
    expect(tester.getTopLeft(find.text('Reading')).dy, readingYBefore);
    expect(
      find.byKey(const ValueKey('focus-sublabel-panel-p-study')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('focus-sublabel-parent-p-study')),
      findsOneWidget,
    );
    expect(find.text('Maths'), findsOneWidget);
    expect(find.text('Coding'), findsOneWidget);
    expect(find.text('Study > Maths'), findsNothing);

    // Multi-select sub-labels updates selection and displays badge count.
    await tester.tap(find.text('Maths'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Coding'));
    await tester.pumpAndSettle();

    expect(selected, {'c-math', 'c-code'});
    final badge = find.byKey(const ValueKey('focus-label-badge-p-study'));
    expect(badge, findsOneWidget);
    expect(
      find.descendant(of: badge, matching: find.text('2')),
      findsOneWidget,
    );

    // Also select unrelated childless parent Reading.
    await tester.tap(find.text('Reading'));
    await tester.pumpAndSettle();
    expect(selected, {'c-math', 'c-code', 'p-read'});

    // Tapping top-row Study chip closes sub-panel without clearing child selections.
    await tester.tap(find.text('Study').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('focus-sublabel-panel-p-study')), findsNothing);
    expect(selected, {'c-math', 'c-code', 'p-read'});
    expect(find.byKey(const ValueKey('focus-label-badge-p-study')), findsOneWidget);

    // Re-open Study sub-panel and tap general parent option: clears Study children while preserving Reading.
    await tester.tap(find.text('Study').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('focus-sublabel-parent-p-study')));
    await tester.pumpAndSettle();
    expect(selected, {'p-study', 'p-read'});
    expect(find.byKey(const ValueKey('focus-label-badge-p-study')), findsNothing);

    // Tapping No label clears all selections and closes sub-panel.
    await tester.tap(find.text('No label'));
    await tester.pumpAndSettle();
    expect(selected, isEmpty);
    expect(find.byKey(const ValueKey('focus-sublabel-panel-p-study')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('FocusSetupDialog preserves selected labels when switching habits',
      (tester) async {
    final habitA = testHabit(id: 'h-a', name: 'Read Book', order: 0);
    final habitB = testHabit(id: 'h-b', name: 'Write Code', order: 1);

    await seedHabits(tester, [habitA, habitB]);
    await tester.runAsync(() async {
      await _addLabel('deep-work', 'Deep Work');
    });

    await pumpScreen(tester, FocusSetupDialog(habitId: habitA.id));
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpAndSettle();

    await tester.tap(find.text('Deep Work'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<FocusChip>(find.widgetWithText(FocusChip, 'Deep Work')).selected,
      isTrue,
    );

    await tester.tap(find.text('Write Code'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<FocusChip>(find.widgetWithText(FocusChip, 'Deep Work')).selected,
      isTrue,
    );

    await tester.tap(find.text('Free session'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Read Book'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<FocusChip>(find.widgetWithText(FocusChip, 'Deep Work')).selected,
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Editing an orphaned sub-label with an archived parent does not throw',
      (tester) async {
    await tester.runAsync(() async {
      await LocalStore.writeFocusLabels(const [
        FocusLabel(
          id: 'p-old',
          name: 'Archived Parent',
          colorValue: 0xFF3B82F6,
          archived: true,
        ),
        FocusLabel(
          id: 'c-orphan',
          name: 'Orphan Task',
          colorValue: 0xFF10B981,
          parentId: 'p-old',
        ),
        FocusLabel(
          id: 'p-active',
          name: 'Active Parent',
          colorValue: 0xFFEC4899,
        ),
      ]);
    });

    await pumpScreen(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () {
              final focus = context.read<FocusController>();
              showCreateOrEditLabelDialog(
                context,
                labelToEdit: focus.labelById('c-orphan'),
              );
            },
            child: const Text('Edit Orphan'),
          ),
        ),
      ),
    );
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpAndSettle();

    await tester.tap(find.text('Edit Orphan'));
    await tester.pumpAndSettle();

    expect(find.text('Orphan Task'), findsOneWidget);
    expect(find.text('No parent'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
