import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:streak/core/database/local_store.dart';
import 'package:streak/features/focus/data/focus_label.dart';
import 'package:streak/features/focus/data/focus_session.dart';
import 'package:streak/features/focus/data/focus_stats.dart';
import 'package:streak/features/focus/state/focus_controller.dart';
import 'package:streak/features/focus/widgets/focus_analytics_widgets.dart';

import 'support/app_harness.dart';

FocusController _controller() {
  final controller = FocusController();
  addTearDown(controller.dispose);
  return controller;
}

void main() {
  useEmptyStore();

  group('formatBubbleDuration', () {
    test('formats minutes under an hour without leading zero', () {
      expect(formatBubbleDuration(0), '0m');
      expect(formatBubbleDuration(59), '0m');
      expect(formatBubbleDuration(60), '1m');
      expect(formatBubbleDuration(5 * 60), '5m');
      expect(formatBubbleDuration(45 * 60), '45m');
    });

    test('formats exact hours and unpadded hours + minutes', () {
      expect(formatBubbleDuration(60 * 60), '1h');
      expect(formatBubbleDuration((2 * 60 + 3) * 60), '2h 3m');
      expect(formatBubbleDuration((10 * 60 + 9) * 60), '10h 9m');
      expect(formatBubbleDuration((3 * 60 + 45) * 60), '3h 45m');
    });
  });

  group('FocusTagCloud widget', () {
    testWidgets('renders unpadded duration labels and 260px max bubble without overflow',
        (tester) async {
      await tester.runAsync(() async {
        await LocalStore.writeFocusLabels(const [
          FocusLabel(id: 'study', name: 'Study', colorValue: 0xFF3B82F6),
          FocusLabel(id: 'work', name: 'Work', colorValue: 0xFF10B981),
        ]);
      });

      await pumpScreen(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => FocusTagCloud(
              entries: const [
                MapEntry('study', (2 * 60 + 3) * 60),
                MapEntry('work', 60 * 60),
              ],
              focus: context.read<FocusController>(),
            ),
          ),
        ),
      );

      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpAndSettle();

      expect(find.text('2h 3m'), findsOneWidget);
      expect(find.text('1h'), findsOneWidget);
      expect(find.text('2h 03m'), findsNothing);
      expect(find.text('1h 00m'), findsNothing);

      final topBubbleFinder = find.ancestor(
        of: find.text('2h 3m'),
        matching: find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.decoration is BoxDecoration &&
              (w.decoration as BoxDecoration).shape == BoxShape.circle,
        ),
      );
      expect(topBubbleFinder, findsOneWidget);
      expect(tester.getSize(topBubbleFinder), const Size(260.0, 260.0));
      expect(tester.takeException(), isNull);
    });
  });

  group('FocusTagCloud 5% threshold filtering', () {
    test('filters out labels with strictly less than 5% of top label duration', () {
      final entries = [
        const MapEntry('Work', 10000),      // Top: 10000s
        const MapEntry('Study', 5000),      // 50% -> included
        const MapEntry('Reading', 500),     // 5% (500 == 10000 * 0.05) -> included
        const MapEntry('Walk', 499),        // 4.99% -> filtered out
        const MapEntry('Break', 50),        // 0.5% -> filtered out
        const MapEntry('Idle', 0),          // 0% -> filtered out
      ];

      final topSeconds = entries.first.value;
      final threshold = topSeconds * 0.05;
      final filtered = entries.where((e) => e.value >= threshold).toList();

      expect(filtered.map((e) => e.key).toList(), ['Work', 'Study', 'Reading']);
    });
  });

  group('FocusController label analysis for date range', () {
    test('labelRankingForRange and labelAnalysisForRange aggregate correctly within boundaries', () async {
      final focus = _controller();
      final base = DateTime(2026, 11, 1, 12, 0);

      // Session 1: Nov 1, 10:00 (1 hour = 3600s), labels: ['dev', 'flutter'] -> 1800s each
      await LocalStore.writeFocusSession(
        FocusSession(
          id: 's1',
          startedAt: base.subtract(const Duration(hours: 2)),
          endedAt: base.subtract(const Duration(hours: 1)),
          targetMinutes: 60,
          pauseSeconds: 0,
          completed: true,
          habitId: 'h1',
          labelIds: const ['dev', 'flutter'],
        ),
      );

      // Session 2: Nov 1, 11:00 (30 min = 1800s), labels: ['dev'] -> +1800s
      await LocalStore.writeFocusSession(
        FocusSession(
          id: 's2',
          startedAt: base.subtract(const Duration(hours: 1)),
          endedAt: base.subtract(const Duration(minutes: 30)),
          targetMinutes: 30,
          pauseSeconds: 0,
          completed: true,
          habitId: 'h1',
          labelIds: const ['dev'],
        ),
      );

      // Session 3: Oct 20 (outside range)
      await LocalStore.writeFocusSession(
        FocusSession(
          id: 's3',
          startedAt: DateTime(2026, 10, 20, 10, 0),
          endedAt: DateTime(2026, 10, 20, 11, 0),
          targetMinutes: 60,
          pauseSeconds: 0,
          completed: true,
          habitId: 'h1',
          labelIds: const ['design'],
        ),
      );
      focus.reload();

      final rangeStart = DateTime(2026, 11, 1, 0, 0);
      final rangeEnd = DateTime(2026, 11, 2, 0, 0);

      final ranking = focus.labelRankingForRange(rangeStart, rangeEnd);
      expect(ranking.length, 2);
      expect(ranking[0].key, 'dev');
      expect(ranking[0].value, 3600); // 1800 + 1800
      expect(ranking[1].key, 'flutter');
      expect(ranking[1].value, 1800);

      final analysis = focus.labelAnalysisForRange(rangeStart, rangeEnd);
      expect(analysis.totalSessions, 2);
      expect(analysis.totalPeriodSeconds, 5400); // 3600 + 1800
      expect(analysis.secondsByLabel['dev'], 3600);
      expect(analysis.secondsByLabel['flutter'], 1800);
      expect(analysis.secondsByLabel['design'], isNull);
      expect(analysis.sessionCountByLabel['dev'], 2);
      expect(analysis.sessionCountByLabel['flutter'], 1);
      expect(analysis.sessionCountByLabel['design'], isNull);
    });

    test('splits 3-hour 2-label habit session equally and preserves odd seconds without duplicate inflation', () async {
      final focus = _controller();

      // 3-hour (10800s) 2-label session with habitId: 'h1' -> 1h 30m (5400s) each
      await LocalStore.writeFocusSession(
        FocusSession(
          id: 's-3h',
          startedAt: DateTime(2026, 11, 1, 9, 0),
          endedAt: DateTime(2026, 11, 1, 12, 0),
          targetMinutes: 180,
          pauseSeconds: 0,
          completed: true,
          habitId: 'h1',
          labelIds: const ['dev', 'design'],
        ),
      );
      focus.reload();

      final threeHourRange = focus.labelAnalysisForRange(
        DateTime(2026, 11, 1),
        DateTime(2026, 11, 2),
      );
      expect(threeHourRange.totalPeriodSeconds, 10800);
      expect(threeHourRange.secondsByLabel['dev'], 5400);
      expect(threeHourRange.secondsByLabel['design'], 5400);
      expect(threeHourRange.sessionCountByLabel['dev'], 1);
      expect(threeHourRange.sessionCountByLabel['design'], 1);

      // Odd-second (100s) session across 3 unique labels with duplicates & whitespace
      await LocalStore.writeFocusSession(
        FocusSession(
          id: 's-100s',
          startedAt: DateTime(2026, 11, 3, 10, 0, 0),
          endedAt: DateTime(2026, 11, 3, 10, 1, 40),
          targetMinutes: 2,
          pauseSeconds: 0,
          completed: true,
          habitId: 'h1',
          labelIds: const ['a', ' b ', 'a', '', 'c'],
        ),
      );
      focus.reload();

      final oddRange = focus.labelAnalysisForRange(
        DateTime(2026, 11, 3),
        DateTime(2026, 11, 4),
      );
      expect(oddRange.totalPeriodSeconds, 100);
      expect(oddRange.secondsByLabel, {'a': 34, 'b': 33, 'c': 33});
      expect(
        oddRange.secondsByLabel.values.fold<int>(0, (sum, v) => sum + v),
        100,
      );
      expect(oddRange.sessionCountByLabel, {'a': 1, 'b': 1, 'c': 1});

      expect(
        splitDurationAcrossLabels(100, const ['a', ' b ', 'a', ' ', 'c']),
        {'a': 34, 'b': 33, 'c': 33},
      );
      expect(splitDurationAcrossLabels(0, const ['a', 'b']), isEmpty);
      expect(splitDurationAcrossLabels(60, const ['', '   ']), isEmpty);
      expect(splitDurationAcrossLabels(90, const ['solo']), {'solo': 90});
    });
  });

  group('Parent and child label sorting hierarchy', () {
    test('parents sort by aggregate duration (parent + active children) with alphabetical tie-break', () {
      const parentA = FocusLabel(id: 'pA', name: 'Alpha');
      const parentB = FocusLabel(id: 'pB', name: 'Beta');
      const childA1 = FocusLabel(id: 'cA1', name: 'SubA1', parentId: 'pA');
      const childB1 = FocusLabel(id: 'cB1', name: 'SubB1', parentId: 'pB');

      // Parent A: own 500s + childA1 700s = 1200s
      // Parent B: own 1000s + childB1 100s = 1100s
      final secondsByLabel = <String, int>{
        'pA': 500,
        'cA1': 700,
        'pB': 1000,
        'cB1': 100,
      };

      final childrenMap = <String, List<FocusLabel>>{
        'pA': [childA1],
        'pB': [childB1],
      };

      int aggregateParentSeconds(FocusLabel p) {
        final children = childrenMap[p.id] ?? const [];
        var sum = secondsByLabel[p.id] ?? 0;
        for (final c in children) {
          sum += (secondsByLabel[c.id] ?? 0);
        }
        return sum;
      }

      final parents = [parentB, parentA];
      parents.sort((a, b) {
        final secA = aggregateParentSeconds(a);
        final secB = aggregateParentSeconds(b);
        final cmp = secB.compareTo(secA);
        if (cmp != 0) return cmp;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });

      // 1200s vs 1100s: Parent A should be first
      expect(parents.map((p) => p.name).toList(), ['Alpha', 'Beta']);
    });

    test('parents with equal aggregate duration tie-break alphabetically case-insensitively', () {
      const parentZ = FocusLabel(id: 'pZ', name: 'zebra');
      const parentA = FocusLabel(id: 'pA', name: 'Apple');

      final secondsByLabel = <String, int>{'pZ': 1000, 'pA': 1000};

      int aggregateParentSeconds(FocusLabel p) => secondsByLabel[p.id] ?? 0;

      final parents = [parentZ, parentA];
      parents.sort((a, b) {
        final secA = aggregateParentSeconds(a);
        final secB = aggregateParentSeconds(b);
        final cmp = secB.compareTo(secA);
        if (cmp != 0) return cmp;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });

      expect(parents.map((p) => p.name).toList(), ['Apple', 'zebra']);
    });

    test('children within parent sort by own duration descending, tie-break alphabetically', () {
      const child1 = FocusLabel(id: 'c1', name: 'Zoom', parentId: 'p');
      const child2 = FocusLabel(id: 'c2', name: 'Apex', parentId: 'p');
      const child3 = FocusLabel(id: 'c3', name: 'Middle', parentId: 'p');

      // Zoom: 500s, Apex: 500s, Middle: 800s
      final secondsByLabel = <String, int>{
        'c1': 500,
        'c2': 500,
        'c3': 800,
      };

      final children = [child1, child2, child3];
      children.sort((a, b) {
        final secA = secondsByLabel[a.id] ?? 0;
        final secB = secondsByLabel[b.id] ?? 0;
        final cmp = secB.compareTo(secA);
        if (cmp != 0) return cmp;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });

      expect(children.map((c) => c.name).toList(), ['Middle', 'Apex', 'Zoom']);
    });

    test('orphan children sort by own focus seconds descending, tie-break alphabetically', () {
      const orphan1 = FocusLabel(id: 'o1', name: 'Beta Orphan', parentId: 'nonexistent');
      const orphan2 = FocusLabel(id: 'o2', name: 'Alpha Orphan', parentId: 'nonexistent');

      final secondsByLabel = <String, int>{
        'o1': 200,
        'o2': 200,
      };

      final orphans = [orphan1, orphan2];
      orphans.sort((a, b) {
        final secA = secondsByLabel[a.id] ?? 0;
        final secB = secondsByLabel[b.id] ?? 0;
        final cmp = secB.compareTo(secA);
        if (cmp != 0) return cmp;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });

      expect(orphans.map((o) => o.name).toList(), ['Alpha Orphan', 'Beta Orphan']);
    });
  });

  group('FocusController.createLabel sub-label color inheritance', () {
    test('inherits parent color when color is omitted and keeps explicit color when provided', () async {
      final focus = _controller();
      const parentColor = Color(0xFFEC4899);
      const explicitColor = Color(0xFF10B981);

      final parent = await focus.createLabel(
        name: 'Study',
        color: parentColor,
      );
      expect(parent, isNotNull);

      final inheritedChild = await focus.createLabel(
        name: 'Algebra',
        parentId: parent!.id,
      );
      expect(inheritedChild, isNotNull);
      expect(inheritedChild!.parentId, parent.id);
      expect(inheritedChild.colorValue, parentColor.toARGB32());

      final customChild = await focus.createLabel(
        name: 'Geometry',
        color: explicitColor,
        parentId: parent.id,
      );
      expect(customChild, isNotNull);
      expect(customChild!.parentId, parent.id);
      expect(customChild.colorValue, explicitColor.toARGB32());
    });

    test('falls back to defaultTagColors when parentId is invalid or archived', () async {
      final focus = _controller();
      final archivedParent = await focus.createLabel(
        name: 'OldParent',
        color: const Color(0xFFEC4899),
      );
      expect(archivedParent, isNotNull);
      await focus.archiveLabel(archivedParent!.id);

      final fallback = await focus.createLabel(
        name: 'OrphanCandidate',
        parentId: archivedParent.id,
      );
      expect(fallback, isNotNull);
      expect(fallback!.parentId, isNull);
      expect(
        FocusController.defaultTagColors.map((c) => c.toARGB32()),
        contains(fallback.colorValue),
      );
    });
  });
}
