import 'package:flutter_test/flutter_test.dart';
import 'package:streak/core/database/local_store.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/features/focus/data/focus_session.dart';
import 'package:streak/features/focus/state/focus_controller.dart';
import 'package:streak/features/settings/state/settings_controller.dart';
import 'package:streak/services/focus_service.dart';

import 'support/app_harness.dart';

FocusController _controller() {
  final controller = FocusController();
  addTearDown(controller.dispose);
  return controller;
}

void main() {
  useEmptyStore();

  test('weekly target keys use the selected week start', () {
    expect(
      FocusController.weekKey(DateTime(2026, 1, 1), DateTime.monday),
      '29-12-2025',
    );
    expect(
      FocusController.weekKey(DateTime(2026, 1, 1), DateTime.sunday),
      '28-12-2025',
    );
  });

  group('coming back to a saved session', () {
    Future<void> save({
      required int acc,
      required String since,
      String runId = 'run-1',
      String? lastSeen,
      bool open = true,
    }) =>
        LocalStore.writeSetting('focusActive', {
          'habitId': 'h1',
          'target': 25,
          'focus': 25,
          'break': 0,
          'isBreak': false,
          'round': 1,
          'acc': acc,
          'since': since,
          'lastSeen': lastSeen ?? since,
          'runId': runId,
          'labelIds': const <String>[],
          'open': open,
        });

    test('one that was left paused at zero is dropped', () async {
      await save(acc: 0, since: '');
      final focus = _controller();
      await focus.recoverIfNeeded();
      expect(focus.isActive, isFalse);
      expect(LocalStore.readFocusSessions(), isEmpty);
    });

    test('one with time on the clock is saved but not resumed', () async {
      await save(acc: 300, since: '');
      final focus = _controller();
      expect(focus.isActive, isFalse);
      await focus.recoverIfNeeded();
      expect(focus.isActive, isFalse);
      final sessions = LocalStore.readFocusSessions();
      expect(sessions.single.id, 'run-1');
      expect(sessions.single.seconds, 300);
    });

    test('one still running is saved at its last heartbeat', () async {
      final start = DateTime.now().subtract(const Duration(minutes: 5));
      final seen = DateTime.now().subtract(const Duration(minutes: 1));
      await save(
        acc: 0,
        since: start.toIso8601String(),
        lastSeen: seen.toIso8601String(),
      );
      final focus = _controller();
      await focus.recoverIfNeeded();
      expect(focus.isActive, isFalse);
      expect(LocalStore.readFocusSessions().single.seconds, 240);
    });

    test('a dropped one does not block starting another habit', () async {
      await save(acc: 0, since: '');
      final focus = _controller();
      await focus.recoverIfNeeded();
      expect(focus.isActive, isFalse);

      focus.start(habitId: 'h2', targetMinutes: 45);
      expect(focus.isActive, isTrue);
      expect(focus.habitId, 'h2');
      expect(focus.targetSeconds, 2700);
    });

    test('a completed run is credited once, even after another restart',
        () async {
      final ended = DateTime.now().subtract(const Duration(minutes: 2));
      final pending = FocusSession(
        id: 'done-run',
        habitId: 'h1',
        targetMinutes: 25,
        pauseSeconds: 0,
        completed: true,
        startedAt: ended.subtract(const Duration(minutes: 25)),
        endedAt: ended,
      );
      await LocalStore.writeSetting('focusActive', {
        'open': true,
        'completed': true,
        'runId': pending.id,
        'pending': pending.toMap(),
      });

      final credits = <String>[];
      final first = _controller();
      first.onRoundSaved = (session) async {
        credits.add(session.id);
      };
      await first.recoverIfNeeded();
      expect(credits, ['done-run']);
      expect(LocalStore.readFocusSessions().single.id, 'done-run');

      await coldStart();
      final second = _controller();
      second.onRoundSaved = (session) async {
        credits.add(session.id);
      };
      await second.recoverIfNeeded();
      expect(credits, ['done-run']);
    });
  });

  group('editing a session', () {
    FocusSession stored({
      required DateTime endedAt,
      int seconds = 1500,
      bool counted = true,
    }) =>
        FocusSession(
          id: 'editable',
          habitId: 'read',
          targetMinutes: 25,
          pauseSeconds: 0,
          completed: true,
          startedAt: endedAt.subtract(Duration(seconds: seconds)),
          endedAt: endedAt,
          counted: counted,
          labelIds: const ['old'],
        );

    test('a recent duration change keeps the end and needs fresh credit',
        () async {
      final endedAt = DateTime.now().subtract(const Duration(hours: 1));
      await LocalStore.writeFocusSession(stored(endedAt: endedAt));
      final focus = _controller();

      final updated = await focus.editSession(
        id: 'editable',
        seconds: 1800,
        labelIds: const ['new'],
      );

      expect(updated, isNotNull);
      expect(updated!.seconds, 1800);
      expect(updated.endedAt, endedAt);
      expect(updated.startedAt, endedAt.subtract(const Duration(minutes: 30)));
      expect(updated.labelIds, ['new']);
      expect(updated.counted, isFalse);
    });

    test('changing only labels keeps the time already credited', () async {
      final endedAt = DateTime.now().subtract(const Duration(hours: 1));
      await LocalStore.writeFocusSession(stored(endedAt: endedAt));
      final focus = _controller();

      final updated = await focus.editSession(
        id: 'editable',
        seconds: 1500,
        labelIds: const ['new'],
      );

      expect(updated!.counted, isTrue);
      expect(updated.startedAt, endedAt.subtract(const Duration(minutes: 25)));
    });

    test('a session older than 12 hours cannot be edited', () async {
      final endedAt = DateTime.now().subtract(const Duration(hours: 13));
      await LocalStore.writeFocusSession(stored(endedAt: endedAt));
      final focus = _controller();

      final updated = await focus.editSession(
        id: 'editable',
        seconds: 600,
        labelIds: const [],
      );

      expect(updated, isNull);
      expect(LocalStore.readFocusSessions().single.seconds, 1500);
    });

    test('valid edit updating start time and pause duration', () async {
      final endedAt = DateTime.now().subtract(const Duration(hours: 1));
      final initialStart = endedAt.subtract(const Duration(minutes: 60));
      await LocalStore.writeFocusSession(FocusSession(
        id: 'session-1',
        habitId: 'read',
        targetMinutes: 60,
        pauseSeconds: 0,
        completed: true,
        startedAt: initialStart,
        endedAt: endedAt,
        counted: true,
      ));
      final focus = _controller();

      final newStart = endedAt.subtract(const Duration(minutes: 90));
      final updated = await focus.editSession(
        id: 'session-1',
        startedAt: newStart,
        pauseSeconds: 900,
        labelIds: const ['study'],
      );

      expect(updated, isNotNull);
      expect(updated!.startedAt, newStart);
      expect(updated.endedAt, endedAt);
      expect(updated.pauseSeconds, 900);
      expect(updated.spanSeconds, 5400);
      expect(updated.seconds, 4500);
      expect(updated.labelIds, ['study']);
      expect(updated.counted, isFalse);
    });

    test('pause-only change updating derived focus duration and intensity', () async {
      final endedAt = DateTime.now().subtract(const Duration(hours: 1));
      final start = endedAt.subtract(const Duration(hours: 1));
      await LocalStore.writeFocusSession(FocusSession(
        id: 'session-pause',
        habitId: 'read',
        targetMinutes: 60,
        pauseSeconds: 0,
        completed: true,
        startedAt: start,
        endedAt: endedAt,
      ));
      final focus = _controller();

      final updated = await focus.editSession(
        id: 'session-pause',
        pauseSeconds: 1800,
        labelIds: const [],
      );

      expect(updated, isNotNull);
      expect(updated!.spanSeconds, 3600);
      expect(updated.pauseSeconds, 1800);
      expect(updated.seconds, 1800);
      expect(updated.intensityPercent, 50);
    });

    test('overlap check rejecting overlapping time with another session', () async {
      final base = DateTime.now().subtract(const Duration(hours: 4));
      final sessionA = FocusSession(
        id: 'session-a',
        habitId: 'read',
        targetMinutes: 60,
        pauseSeconds: 0,
        completed: true,
        startedAt: base,
        endedAt: base.add(const Duration(hours: 1)),
      );
      final sessionB = FocusSession(
        id: 'session-b',
        habitId: 'read',
        targetMinutes: 60,
        pauseSeconds: 0,
        completed: true,
        startedAt: base.add(const Duration(hours: 2)),
        endedAt: base.add(const Duration(hours: 3)),
      );
      await LocalStore.writeFocusSession(sessionA);
      await LocalStore.writeFocusSession(sessionB);
      final focus = _controller();

      final overlapStart = base.add(const Duration(minutes: 30));
      final conflict = focus.findConflictingSession(
        id: 'session-b',
        startedAt: overlapStart,
        endedAt: sessionB.endedAt,
      );
      expect(conflict, isNotNull);
      expect(conflict!.id, 'session-a');

      final updated = await focus.editSession(
        id: 'session-b',
        startedAt: overlapStart,
        labelIds: const [],
      );
      expect(updated, isNull);
    });

    test('overlap check excluding self (no false self-conflict)', () async {
      final base = DateTime.now().subtract(const Duration(hours: 2));
      final sessionA = FocusSession(
        id: 'session-self',
        habitId: 'read',
        targetMinutes: 60,
        pauseSeconds: 0,
        completed: true,
        startedAt: base,
        endedAt: base.add(const Duration(hours: 1)),
      );
      await LocalStore.writeFocusSession(sessionA);
      final focus = _controller();

      final newStart = base.add(const Duration(minutes: 15));
      final conflict = focus.findConflictingSession(
        id: 'session-self',
        startedAt: newStart,
        endedAt: sessionA.endedAt,
      );
      expect(conflict, isNull);

      final updated = await focus.editSession(
        id: 'session-self',
        startedAt: newStart,
        labelIds: const [],
      );
      expect(updated, isNotNull);
      expect(updated!.startedAt, newStart);
    });

    test('start time after end time rejected', () async {
      final endedAt = DateTime.now().subtract(const Duration(hours: 1));
      await LocalStore.writeFocusSession(FocusSession(
        id: 'session-invalid-start',
        habitId: 'read',
        targetMinutes: 30,
        pauseSeconds: 0,
        completed: true,
        startedAt: endedAt.subtract(const Duration(minutes: 30)),
        endedAt: endedAt,
      ));
      final focus = _controller();

      final afterEnd = await focus.editSession(
        id: 'session-invalid-start',
        startedAt: endedAt.add(const Duration(minutes: 5)),
        labelIds: const [],
      );
      expect(afterEnd, isNull);

      final sameAsEnd = await focus.editSession(
        id: 'session-invalid-start',
        startedAt: endedAt,
        labelIds: const [],
      );
      expect(sameAsEnd, isNull);
    });

    test('future start time rejected', () async {
      final endedAt = DateTime.now().add(const Duration(hours: 1));
      await LocalStore.writeFocusSession(FocusSession(
        id: 'session-future',
        habitId: 'read',
        targetMinutes: 30,
        pauseSeconds: 0,
        completed: true,
        startedAt: DateTime.now().subtract(const Duration(minutes: 10)),
        endedAt: endedAt,
      ));
      final focus = _controller();

      final futureStart = DateTime.now().add(const Duration(minutes: 15));
      final updated = await focus.editSession(
        id: 'session-future',
        startedAt: futureStart,
        labelIds: const [],
      );
      expect(updated, isNull);
    });

    test('label-only edit preserves counted: true', () async {
      final endedAt = DateTime.now().subtract(const Duration(hours: 1));
      await LocalStore.writeFocusSession(FocusSession(
        id: 'session-labels',
        habitId: 'read',
        targetMinutes: 25,
        pauseSeconds: 0,
        completed: true,
        startedAt: endedAt.subtract(const Duration(minutes: 25)),
        endedAt: endedAt,
        counted: true,
        labelIds: const ['old-label'],
      ));
      final focus = _controller();

      final updated = await focus.editSession(
        id: 'session-labels',
        labelIds: const ['new-label-1', 'new-label-2'],
      );

      expect(updated, isNotNull);
      expect(updated!.counted, isTrue);
      expect(updated.labelIds, ['new-label-1', 'new-label-2']);
      expect(updated.seconds, 1500);
    });

    test('focus duration change resets counted: false', () async {
      final endedAt = DateTime.now().subtract(const Duration(hours: 1));
      await LocalStore.writeFocusSession(FocusSession(
        id: 'session-duration-change',
        habitId: 'read',
        targetMinutes: 25,
        pauseSeconds: 0,
        completed: true,
        startedAt: endedAt.subtract(const Duration(minutes: 25)),
        endedAt: endedAt,
        counted: true,
      ));
      final focus = _controller();

      final newStart = endedAt.subtract(const Duration(minutes: 20));
      final updated = await focus.editSession(
        id: 'session-duration-change',
        startedAt: newStart,
        labelIds: const [],
      );

      expect(updated, isNotNull);
      expect(updated!.seconds, 1200);
      expect(updated.counted, isFalse);
    });
  });

  group('countdown', () {
    test('a timed session keeps its target and counts down', () {
      final focus = _controller();
      focus.start(habitId: '', targetMinutes: 25);

      expect(focus.isFlow, isFalse);
      expect(focus.targetSeconds, 1500);
      expect(focus.remainingSeconds, 1500);
      expect(focus.displaySeconds, focus.remainingSeconds);
      expect(focus.reachedTarget, isFalse);
      expect(focus.progress, 0);
    });

    test('pomodoro still turns on for a timed session', () {
      final focus = _controller();
      focus.start(habitId: '', targetMinutes: 25, breakMinutes: 5);

      expect(focus.isPomodoro, isTrue);
    });
  });

  group('flowtime', () {
    test('it has no target and does not complete on its own', () {
      final focus = _controller();
      focus.start(habitId: '', targetMinutes: 0);

      expect(focus.isFlow, isTrue);
      expect(focus.targetSeconds, 0);
      expect(focus.remainingSeconds, 0);
      expect(focus.reachedTarget, isFalse);
    });

    test('the clock counts up instead of down', () {
      final focus = _controller();
      focus.start(habitId: '', targetMinutes: 0);

      expect(focus.displaySeconds, focus.elapsedSeconds);
      expect(focus.progress, isNot(isNaN));
      expect(focus.progress, inInclusiveRange(0, 1));
    });

    test('pomodoro is refused because there is nothing to break from', () {
      final focus = _controller();
      focus.start(habitId: '', targetMinutes: 0, breakMinutes: 5);

      expect(focus.isPomodoro, isFalse);
    });

    test('a session shorter than 30 seconds is not saved', () async {
      final focus = _controller();
      focus.start(habitId: '', targetMinutes: 0);

      expect(await focus.stop(completed: true), isNull);
      expect(focus.isActive, isFalse);
    });
  });

  group('outliving the process', () {
    Future<void> seedRunning({
      required int targetMinutes,
      required Duration ago,
      Duration seenAgo = Duration.zero,
      int breakMinutes = 0,
    }) async {
      await LocalStore.writeSetting('focusActive', {
        'habitId': 'read',
        'target': targetMinutes,
        'focus': targetMinutes,
        'break': breakMinutes,
        'isBreak': false,
        'round': 1,
        'acc': 0,
        'since': DateTime.now().subtract(ago).toIso8601String(),
        'lastSeen': DateTime.now().subtract(seenAgo).toIso8601String(),
        'runId': 'run-read',
        'open': true,
      });
      await coldStart();
    }

    test('a running session is finalized after a cold start, not resumed',
        () async {
      await seedRunning(
        targetMinutes: 25,
        ago: const Duration(minutes: 10),
      );

      final after = _controller();
      expect(after.isActive, isFalse);
      await after.recoverIfNeeded();
      expect(after.isActive, isFalse);
      final sessions = LocalStore.readFocusSessions();
      expect(sessions.single.habitId, 'read');
      expect(sessions.single.seconds, 600);
    });

    test('a countdown that ran out while away banks its target, not the gap',
        () async {
      await seedRunning(
        targetMinutes: 25,
        ago: const Duration(hours: 3),
      );

      final focus = _controller();
      await focus.recoverIfNeeded();
      final session = LocalStore.readFocusSessions().single;
      expect(session.seconds, 1500);
      expect(session.completed, isTrue);
    });

    test('a session paused before the process died is finalized', () async {
      await LocalStore.writeSetting('focusActive', {
        'habitId': 'read',
        'target': 25,
        'focus': 25,
        'break': 0,
        'isBreak': false,
        'round': 1,
        'acc': 300,
        'since': '',
        'lastSeen': DateTime.now().toIso8601String(),
        'runId': 'run-paused',
        'open': true,
      });
      await coldStart();

      final focus = _controller();
      await focus.recoverIfNeeded();
      expect(focus.isActive, isFalse);
      expect(LocalStore.readFocusSessions().single.seconds, 300);
    });

    test('flowtime keeps every minute up to the last heartbeat', () async {
      await seedRunning(
        targetMinutes: 0,
        ago: const Duration(hours: 3),
      );

      final focus = _controller();
      await focus.recoverIfNeeded();
      expect(LocalStore.readFocusSessions().single.seconds, closeTo(10800, 60));
    });

    test('recovery banks up to the last heartbeat, not the process start',
        () async {
      await seedRunning(
        targetMinutes: 60,
        ago: const Duration(minutes: 30),
        seenAgo: const Duration(minutes: 20),
      );

      final focus = _controller();
      await focus.recoverIfNeeded();
      final session = LocalStore.readFocusSessions().single;
      expect(session.seconds, closeTo(600, 5));
      expect(focus.isActive, isFalse);
    });

    test('pausing from the notification drops the time it was left alone',
        () async {
      final focus = _controller();
      focus.start(habitId: 'read', targetMinutes: 60);
      await focus.apply(
        FocusAction(
          kind: FocusAction.pause,
          at: DateTime.now().add(const Duration(minutes: 5)),
        ),
      );

      expect(focus.isRunning, isFalse);
      expect(focus.elapsedSeconds, closeTo(300, 5));
    });
  });

  group('what the focus screen remembers', () {
    test('a free session starts with the last setup, not with 25', () async {
      var settings = SettingsController();
      expect(settings.focusMinutes, 25);
      expect(settings.focusBreakMinutes, 0);

      await settings.rememberFocusSetup(50, 10);
      await coldStart();

      settings = SettingsController();
      expect(settings.focusMinutes, 50);
      expect(settings.focusBreakMinutes, 10);
    });

    test('turning pomodoro off is remembered too', () async {
      var settings = SettingsController();
      await settings.rememberFocusSetup(50, 10);
      await settings.rememberFocusSetup(30, 0);
      await coldStart();

      settings = SettingsController();
      expect(settings.focusMinutes, 30);
      expect(settings.focusBreakMinutes, 0);
    });

    test('the track survives a cold start, and stopping forgets it', () async {
      var settings = SettingsController();
      expect(settings.focusTrack, '');

      await settings.setFocusTrack('rain');
      await coldStart();

      settings = SettingsController();
      expect(settings.focusTrack, 'rain');

      await settings.setFocusTrack('');
      await coldStart();

      settings = SettingsController();
      expect(settings.focusTrack, '');
    });
  });

  group('FocusController label management and period offsets', () {
    test('sub-labels maintain hierarchy and parent linkage', () async {
      final focus = _controller();
      final parent = await focus.createLabel('Learning', 0xFF3B82F6);
      final child = await focus.createLabel('Flutter Course', 0xFF10B981, parentId: parent.id);

      expect(child.parentId, parent.id);
      expect(child.isChild, isTrue);

      final children = focus.childLabelsOf(parent.id);
      expect(children.length, 1);
      expect(children.first.id, child.id);

      final topLevel = focus.topLevelLabels;
      expect(topLevel.any((l) => l.id == parent.id), isTrue);
      expect(topLevel.any((l) => l.id == child.id), isFalse);

      expect(focus.labelDisplayName(child.id), 'Learning > Flutter Course');
    });

    test('archive and unarchive labels', () async {
      final focus = _controller();
      final label = await focus.createLabel('Reading', 0xFF3B82F6);
      expect(focus.activeLabels.any((l) => l.id == label.id), isTrue);

      await focus.archiveLabel(label.id);
      expect(focus.activeLabels.any((l) => l.id == label.id), isFalse);
      expect(focus.archivedLabels.any((l) => l.id == label.id), isTrue);

      await focus.unarchiveLabel(label.id);
      expect(focus.activeLabels.any((l) => l.id == label.id), isTrue);
      expect(focus.archivedLabels.any((l) => l.id == label.id), isFalse);
    });

    test('recentEditableSessions returns sessions within 12 hours', () async {
      final focus = _controller();
      final now = DateTime.now();

      final recent = FocusSession(
        id: 'recent-1',
        habitId: '',
        targetMinutes: 25,
        pauseSeconds: 0,
        completed: true,
        startedAt: now.subtract(const Duration(hours: 3)),
        endedAt: now.subtract(const Duration(hours: 2, minutes: 35)),
      );

      final old = FocusSession(
        id: 'old-1',
        habitId: '',
        targetMinutes: 25,
        pauseSeconds: 0,
        completed: true,
        startedAt: now.subtract(const Duration(hours: 15)),
        endedAt: now.subtract(const Duration(hours: 14, minutes: 35)),
      );

      await LocalStore.writeFocusSession(recent);
      await LocalStore.writeFocusSession(old);
      await focus.recoverIfNeeded();

      final editable = focus.recentEditableSessions(maxAgeHours: 12, now: now);
      expect(editable.any((s) => s.id == 'recent-1'), isTrue);
      expect(editable.any((s) => s.id == 'old-1'), isFalse);
    });

    test('focus session computes wall-clock span, pauses, and intensity', () {
      final start = DateTime(2026, 10, 26, 6, 0);
      final end = DateTime(2026, 10, 26, 9, 0);
      final session = FocusSession(
        id: 'wall-clock-1',
        habitId: '',
        targetMinutes: 120,
        pauseSeconds: 3600, // 1 hour pause in 3 hours span
        completed: true,
        startedAt: start,
        endedAt: end,
      );

      expect(session.spanSeconds, 10800); // 3 hours
      expect(session.pauseSeconds, 3600); // 1 hour pause
      expect(session.seconds, 7200); // 2 hours focus
      expect(session.hasPauses, isTrue);
      expect(session.intensityPercent, 67); // 7200 / 10800 = 66.67% -> 67%
    });
  });

  group('schema 3 and 30-minute pause auto-end', () {
    test('schema-3 map round trip contains pauseSeconds and schema 3, and contains no seconds key', () {
      final start = DateTime(2026, 11, 1, 10, 0);
      final end = DateTime(2026, 11, 1, 11, 0);
      final session = FocusSession(
        id: 's3-test',
        habitId: 'habit-s3',
        targetMinutes: 45,
        pauseSeconds: 900,
        completed: true,
        startedAt: start,
        endedAt: end,
        counted: true,
        labelIds: const ['deep-work'],
      );

      final map = session.toMap();
      expect(map['schema'], 3);
      expect(map['pauseSeconds'], 900);
      expect(map.containsKey('seconds'), isFalse);
      expect(map['id'], 's3-test');
      expect(map['habitId'], 'habit-s3');
      expect(map['targetMinutes'], 45);
      expect(map['completed'], isTrue);
      expect(map['counted'], isTrue);
      expect(map['labelIds'], ['deep-work']);

      final restored = FocusSession.fromMap(map);
      expect(restored.schema, 3);
      expect(restored.pauseSeconds, 900);
      expect(restored.spanSeconds, 3600);
      expect(restored.seconds, 2700);
      expect(restored.minutes, 45);
      expect(restored.id, 's3-test');
      expect(restored.habitId, 'habit-s3');
      expect(restored.completed, isTrue);
      expect(restored.counted, isTrue);
      expect(restored.labelIds, ['deep-work']);
    });

    test('legacy schema-2 map without pauseSeconds derives pause from span - seconds', () {
      final start = DateTime(2026, 10, 26, 8, 30);
      final end = DateTime(2026, 10, 26, 10, 30);
      final legacyMap = {
        'id': 'legacy-v2',
        'habitId': 'h-legacy',
        'targetMinutes': 120,
        'seconds': 6000,
        'completed': true,
        'startedAt': start.toIso8601String(),
        'endedAt': end.toIso8601String(),
        'schema': 2,
        'labelIds': ['l1'],
      };

      final restored = FocusSession.fromMap(legacyMap);
      expect(restored.spanSeconds, 7200);
      expect(restored.pauseSeconds, 1200);
      expect(restored.seconds, 6000);
      expect(restored.schema, 2);

      final v3Map = restored.toMap();
      expect(v3Map['schema'], 3);
      expect(v3Map['pauseSeconds'], 1200);
      expect(v3Map.containsKey('seconds'), isFalse);
    });

    test('derived focus, pause, intensity calculate correctly with boundaries', () {
      final start = DateTime(2026, 11, 1, 14, 0);
      final end = DateTime(2026, 11, 1, 15, 0);
      final session = FocusSession(
        id: 'derived-1',
        habitId: 'h1',
        targetMinutes: 50,
        pauseSeconds: 600,
        completed: true,
        startedAt: start,
        endedAt: end,
      );

      expect(session.spanSeconds, 3600);
      expect(session.pauseSeconds, 600);
      expect(session.seconds, 3000);
      expect(session.minutes, 50);
      expect(session.hasPauses, isTrue);
      expect(session.intensityPercent, 83);

      final overPaused = FocusSession(
        id: 'derived-2',
        habitId: 'h1',
        targetMinutes: 25,
        pauseSeconds: 5000,
        completed: false,
        startedAt: start,
        endedAt: end,
      );
      expect(overPaused.seconds, 0);
      expect(overPaused.intensityPercent, 0);

      final negPause = FocusSession(
        id: 'derived-3',
        habitId: 'h1',
        targetMinutes: 60,
        pauseSeconds: -100,
        completed: true,
        startedAt: start,
        endedAt: end,
      );
      expect(negPause.seconds, 3600);
      expect(negPause.intensityPercent, 100);

      final zeroSpan = FocusSession(
        id: 'derived-4',
        habitId: 'h1',
        targetMinutes: 25,
        pauseSeconds: 0,
        completed: false,
        startedAt: end,
        endedAt: start,
      );
      expect(zeroSpan.spanSeconds, 0);
      expect(zeroSpan.seconds, 0);
      expect(zeroSpan.intensityPercent, 100);
    });

    test('pause arms timer and fires auto-end on exact timeout', () async {
      final credits = <String>[];
      final focus = FocusController(pauseTimeout: const Duration(milliseconds: 50));
      focus.onRoundSaved = (s) async => credits.add(s.id);
      addTearDown(focus.dispose);

      focus.start(habitId: 'h1', targetMinutes: 25);
      focus.pause(at: DateTime.now().add(const Duration(minutes: 5)));
      focus.resume(at: DateTime.now().subtract(const Duration(seconds: 5)));
      final pauseTime = DateTime.now();
      focus.pause(at: pauseTime);
      expect(focus.isActive, isTrue);
      expect(focus.pausedAt, pauseTime);

      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(focus.isActive, isTrue);
      expect(focus.isCompleted, isTrue);
      expect(focus.completionReason, FocusCompletionReason.pauseTimeout);
      expect(focus.pausedAt, isNull);
      expect(credits.length, 1);
      final sessions = LocalStore.readFocusSessions();
      expect(sessions.length, 1);
      expect(sessions.single.endedAt, pauseTime);
      expect(focus.savedCompletedSession?.id, sessions.single.id);

      await focus.finishCompleted();
      expect(focus.isActive, isFalse);
    });

    test('auto-end uses pause timestamp, excludes timeout interval, preserves earlier pauses, and credits once', () async {
      final credits = <String>[];
      final focus = FocusController(pauseTimeout: const Duration(minutes: 30));
      focus.onRoundSaved = (s) async => credits.add(s.id);
      addTearDown(focus.dispose);

      focus.start(habitId: 'coding', targetMinutes: 60);
      final t0 = DateTime.now().add(const Duration(milliseconds: 50));

      final t1 = t0.add(const Duration(minutes: 10));
      focus.pause(at: t1);

      final t2 = t0.add(const Duration(minutes: 15));
      focus.resume(at: t2);

      final t3 = t0.add(const Duration(minutes: 25));
      focus.pause(at: t3);
      expect(focus.pausedAt, t3);

      final tNow = t3.add(const Duration(minutes: 30));
      final session = await focus.checkPauseTimeout(now: tNow);

      expect(session, isNotNull);
      expect(session!.endedAt, t3);
      expect(session.seconds, 1200);
      expect(session.spanSeconds, 1500);
      expect(session.pauseSeconds, 300);
      expect(credits, [session.id]);
      expect(focus.isActive, isTrue);
      expect(focus.isCompleted, isTrue);
      expect(focus.completionReason, FocusCompletionReason.pauseTimeout);
      expect(focus.pausedAt, isNull);
      expect(focus.savedCompletedSession?.id, session.id);

      final duplicate = await focus.checkPauseTimeout(now: tNow.add(const Duration(minutes: 10)));
      expect(duplicate, isNull);
      expect(credits.length, 1);

      await focus.finishCompleted();
      expect(focus.isActive, isFalse);
    });

    test('resuming the session cancels pause timer and clears pausedAt, while app resume catches expired timeout', () async {
      final focus = FocusController(pauseTimeout: const Duration(minutes: 30));
      addTearDown(focus.dispose);

      focus.start(habitId: 'writing', targetMinutes: 30);
      focus.pause(at: DateTime.now().add(const Duration(minutes: 2)));
      final pausedTime = focus.pausedAt;
      expect(pausedTime, isNotNull);

      focus.resume(at: DateTime.now().subtract(const Duration(minutes: 36)));
      expect(focus.pausedAt, isNull);
      expect(focus.isRunning, isTrue);

      final secondPause = DateTime.now().subtract(const Duration(minutes: 35));
      focus.pause(at: secondPause);
      expect(focus.pausedAt, secondPause);

      final autoEnded = await focus.checkPauseTimeout(now: DateTime.now());
      expect(autoEnded, isNotNull);
      expect(autoEnded!.endedAt, secondPause);
      expect(focus.isActive, isTrue);
      expect(focus.isCompleted, isTrue);
      expect(focus.completionReason, FocusCompletionReason.pauseTimeout);
      expect(focus.pausedAt, isNull);
      expect(focus.savedCompletedSession?.id, autoEnded.id);

      await focus.finishCompleted();
      expect(focus.isActive, isFalse);
    });

    test('no auto-end for paused break phases', () async {
      final focus = FocusController(
        pauseReminderInterval: const Duration(milliseconds: 20),
        pauseTimeout: const Duration(milliseconds: 50),
      );
      addTearDown(focus.dispose);

      focus.start(habitId: 'read', targetMinutes: 25, breakMinutes: 5);
      focus.continueNow();
      expect(focus.isBreak, isTrue);

      focus.pause();
      final result = await focus.checkPauseTimeout(
        now: DateTime.now().add(const Duration(hours: 1)),
      );
      expect(result, isNull);
      expect(focus.isActive, isTrue);
      expect(focus.pauseRemindersSent, 0);
    });

    test('pause fires intermediate reminder milestones before auto-end and resets on resume', () async {
      final focus = FocusController(
        pauseReminderInterval: const Duration(milliseconds: 60),
        pauseTimeout: const Duration(milliseconds: 170),
      );
      addTearDown(focus.dispose);

      focus.start(habitId: 'study', targetMinutes: 25);
      focus.pause(at: DateTime.now().add(const Duration(minutes: 2)));
      focus.resume(at: DateTime.now().subtract(const Duration(seconds: 5)));
      focus.pause(at: DateTime.now());

      await Future<void>.delayed(const Duration(milliseconds: 85));
      expect(focus.pauseRemindersSent, 1);
      expect(focus.isCompleted, isFalse);

      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(focus.pauseRemindersSent, 2);
      expect(focus.isCompleted, isFalse);

      await Future<void>.delayed(const Duration(milliseconds: 65));
      expect(focus.isActive, isTrue);
      expect(focus.isCompleted, isTrue);
      expect(focus.completionReason, FocusCompletionReason.pauseTimeout);
      expect(focus.pauseRemindersSent, 2);
      expect(focus.savedCompletedSession, isNotNull);

      await focus.finishCompleted();
      expect(focus.isActive, isFalse);
      expect(focus.pauseRemindersSent, 0);

      focus.start(habitId: 'study', targetMinutes: 25);
      focus.pause(at: DateTime.now());
      await Future<void>.delayed(const Duration(milliseconds: 85));
      expect(focus.pauseRemindersSent, 1);

      focus.resume();
      expect(focus.pauseRemindersSent, 0);
      expect(focus.isCompleted, isFalse);
    });

    test('pause timeout with less than 30 seconds clears active immediately', () async {
      final focus = FocusController(pauseTimeout: const Duration(minutes: 30));
      addTearDown(focus.dispose);

      focus.start(habitId: 'short', targetMinutes: 25);
      focus.pause(at: DateTime.now());

      final result = await focus.checkPauseTimeout(
        now: DateTime.now().add(const Duration(minutes: 31)),
      );
      expect(result, isNull);
      expect(focus.isActive, isFalse);
      expect(focus.isCompleted, isFalse);
      expect(focus.completionReason, FocusCompletionReason.none);
      expect(LocalStore.readFocusSessions(), isEmpty);
    });

    test('focusPauseReminderSound defaults to true and persists updates', () async {
      var settings = SettingsController();
      expect(settings.focusPauseReminderSound, isTrue);

      await settings.setFocusPauseReminderSound(false);
      await coldStart();

      settings = SettingsController();
      expect(settings.focusPauseReminderSound, isFalse);
    });

    test('Flowtime rolls over at 4 AM cutoff, saves pre-cutoff session, and restarts from 00:00', () async {
      AppClock.cutoffHour = 4;
      addTearDown(() => AppClock.cutoffHour = 0);

      final credits = <String>[];
      final focus = _controller();
      focus.onRoundSaved = (s) async => credits.add(s.id);

      final tStart = DateTime(2026, 11, 2, 3, 20);
      final tBorder = DateTime(2026, 11, 2, 4, 0);
      final tEnd = DateTime(2026, 11, 2, 4, 10);

      focus.start(habitId: 'flow', targetMinutes: 0, at: tStart);
      final rolled = await focus.checkDayRollover(now: tBorder);

      expect(rolled, isTrue);
      expect(focus.isActive, isTrue);
      expect(focus.isCompleted, isFalse);
      expect(focus.isRunning, isTrue);
      expect(focus.elapsedAt(tBorder), 0);
      expect(focus.elapsedAt(tEnd), 600);

      // Duplicate check at same moment must be idempotent.
      expect(await focus.checkDayRollover(now: tEnd), isFalse);

      final second = await focus.stop(completed: true, at: tEnd);
      expect(second, isNotNull);

      final sessions = LocalStore.readFocusSessions();
      expect(sessions.length, 2);
      expect(credits.length, 2);

      final pre = sessions.first;
      expect(pre.startedAt, tStart);
      expect(pre.endedAt, tBorder);
      expect(pre.seconds, 2400);
      expect(pre.completed, isTrue);
      expect(pre.countedOn, DateTime(2026, 11, 1));

      expect(second!.startedAt, tBorder);
      expect(second.endedAt, tEnd);
      expect(second.seconds, 600);
      expect(second.completed, isTrue);
      expect(second.countedOn, DateTime(2026, 11, 2));
    });

    test('Countdown rolls over at 4 AM cutoff and carries remaining seconds without double counting', () async {
      AppClock.cutoffHour = 4;
      addTearDown(() => AppClock.cutoffHour = 0);

      final credits = <String>[];
      final focus = _controller();
      focus.onRoundSaved = (s) async => credits.add(s.id);

      final tStart = DateTime(2026, 11, 2, 3, 40);
      final tBorder = DateTime(2026, 11, 2, 4, 0);
      final tFinish = DateTime(2026, 11, 2, 4, 40);

      focus.start(habitId: 'deep', targetMinutes: 60, at: tStart);
      final rolled = await focus.checkDayRollover(now: tBorder);

      expect(rolled, isTrue);
      expect(focus.isActive, isTrue);
      expect(focus.isCompleted, isFalse);
      expect(focus.targetSeconds, 2400);
      expect(focus.elapsedAt(tBorder), 0);
      expect(focus.elapsedAt(tFinish), 2400);

      final finished = await focus.completeNaturallyForTest(at: tFinish);
      expect(finished, isNotNull);
      expect(focus.isCompleted, isTrue);

      final sessions = LocalStore.readFocusSessions();
      expect(sessions.length, 2);
      expect(credits.length, 2);

      final pre = sessions.first;
      expect(pre.startedAt, tStart);
      expect(pre.endedAt, tBorder);
      expect(pre.seconds, 1200);
      expect(pre.completed, isFalse);
      expect(pre.countedOn, DateTime(2026, 11, 1));

      expect(finished!.startedAt, tBorder);
      expect(finished.endedAt, tFinish);
      expect(finished.seconds, 2400);
      expect(finished.completed, isTrue);
      expect(finished.countedOn, DateTime(2026, 11, 2));
      expect(pre.seconds + finished.seconds, 3600);
    });

    test('resuming after crossing 4 AM cutoff splits pre-cutoff paused session and carries remaining countdown', () async {
      AppClock.cutoffHour = 4;
      addTearDown(() => AppClock.cutoffHour = 0);

      final focus = _controller();
      final tStart = DateTime(2026, 11, 2, 3, 30);
      final tPause = DateTime(2026, 11, 2, 3, 55);
      final tResume = DateTime(2026, 11, 2, 4, 5);
      final tFinish = DateTime(2026, 11, 2, 4, 40);

      focus.start(habitId: 'read', targetMinutes: 60, at: tStart);
      focus.pause(at: tPause);

      // Still paused past 4 AM (<30m timeout) waits until resume.
      expect(await focus.checkDayRollover(now: tResume), isFalse);

      focus.resume(at: tResume);
      await Future<void>.delayed(Duration.zero);

      expect(focus.isRunning, isTrue);
      expect(focus.targetSeconds, 2100);
      expect(focus.elapsedAt(tFinish), 2100);

      final second = await focus.completeNaturallyForTest(at: tFinish);
      final sessions = LocalStore.readFocusSessions();
      expect(sessions.length, 2);
      expect(sessions.first.startedAt, tStart);
      expect(sessions.first.endedAt, tPause);
      expect(sessions.first.seconds, 1500);
      expect(sessions.first.countedOn, DateTime(2026, 11, 1));
      expect(second!.seconds, 2100);
      expect(second.countedOn, DateTime(2026, 11, 2));
    });

    test('refreshDay invalidates cached logical-day buckets when cutoffHour changes', () async {
      AppClock.cutoffHour = 0;
      addTearDown(() => AppClock.cutoffHour = 0);

      final focus = _controller();
      await focus.addSession(
        habitId: 'late',
        startedAt: DateTime(2026, 11, 2, 2, 0),
        minutes: 30,
      );

      expect(focus.secondsForDay(DateTime(2026, 11, 2)), 1800);
      expect(focus.secondsForDay(DateTime(2026, 11, 1)), 0);

      AppClock.cutoffHour = 4;
      focus.refreshDay();

      expect(focus.secondsForDay(DateTime(2026, 11, 2)), 0);
      expect(focus.secondsForDay(DateTime(2026, 11, 1)), 1800);
    });
  });
}
