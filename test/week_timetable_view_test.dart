import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lzu_timetable/app/timetable_grid.dart';
import 'package:lzu_timetable/app/week_selector.dart';
import 'package:lzu_timetable/app/week_timetable_view.dart';
import 'package:lzu_timetable/models/schedule_models.dart';

void main() {
  for (final width in [390.0, 800.0, 1280.0]) {
    for (final embedded in [false, true]) {
      testWidgets(
        'follows touch without snapping at $width, embedded=$embedded',
        (tester) async {
          await _pump(tester, width: width, embedded: embedded);
          final scroll = _horizontal(tester);
          final extent = _extent(tester);
          final first = _canvas(1);
          final sectionColumn = find.byKey(
            const ValueKey('timetable-section-column'),
          );
          final pinnedRect = tester.getRect(sectionColumn);
          final startX = tester.getTopLeft(first).dx;
          final gesture = await tester.startGesture(_dragPoint(tester));
          await gesture.moveBy(const Offset(-24, 0));
          await tester.pump();
          final recognizedX = tester.getTopLeft(first).dx;
          await gesture.moveBy(const Offset(-60, 0));
          await tester.pump();
          expect(tester.getTopLeft(first).dx, closeTo(recognizedX - 60, 0.1));
          expect(tester.getTopLeft(first).dx, lessThan(startX));

          // Put the next week under the viewport centre while still holding.
          final viewport = tester.getSize(_strip).width;
          final target = extent - viewport * 0.4;
          await gesture.moveBy(Offset(-(target - scroll.offset), 0));
          await tester.pump();
          expect(_selected(tester), 2);
          expect(scroll.offset, closeTo(target, 0.1));
          expect(_canvas(1), findsOneWidget);
          expect(_canvas(2), findsOneWidget);
          expect(tester.getRect(sectionColumn), pinnedRect);
          expect(find.byType(TimetableSectionColumn), findsOneWidget);
          expect(find.text('节次'), findsOneWidget);
          expect(find.text('08:30'), findsOneWidget);
          expect(
            find.byKey(const ValueKey('timetable-canvas')),
            findsOneWidget,
          );
          final sunday = tester.getRect(
            _inWeek(1, find.byKey(const ValueKey('timetable-header-7'))),
          );
          final monday = tester.getRect(
            _inWeek(2, find.byKey(const ValueKey('timetable-header-1'))),
          );
          expect(sunday.right, closeTo(monday.left, 0.01));
          expect(sunday.top, monday.top);
          expect(sunday.width, closeTo(monday.width, 0.01));

          await gesture.up(timeStamp: const Duration(seconds: 1));
          await tester.pumpAndSettle();
          expect(scroll.offset, closeTo(target, 0.1));
          expect(scroll.offset % extent, isNot(closeTo(0, 0.1)));

          // The already-selected button must also realign a partial week.
          await tester.tap(find.byKey(const ValueKey('week-button-2')));
          await tester.pumpAndSettle();
          expect(scroll.offset, closeTo(extent, 0.1));
          expect(_selected(tester), 2);
          expect(tester.getRect(sectionColumn), pinnedRect);
          if (width == 390) {
            final table = tester.getRect(_canvas(2));
            expect(table.left, greaterThanOrEqualTo(0));
            expect(table.right, lessThanOrEqualTo(width));
          } else if (width == 800) {
            expect(extent, greaterThan(viewport));
          }
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  for (final kind in [
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
  ]) {
    testWidgets('supports $kind without triggering cell or course taps', (
      tester,
    ) async {
      final tapped = <CourseSession?>[];
      final added = <TimetableCellSelection>[];
      await _pump(
        tester,
        onCourseTap: (_, session) => tapped.add(session),
        onEmptyCellTap: added.add,
      );
      final gesture = await tester.createGesture(kind: kind);
      final point = tester.getCenter(find.text('周日课程'));
      if (kind == PointerDeviceKind.trackpad) {
        await gesture.panZoomStart(point);
      } else {
        await gesture.down(point);
      }
      await gesture.moveBy(const Offset(-24, 0));
      await gesture.moveBy(const Offset(-130, 0));
      await tester.pump();
      expect(_horizontal(tester).offset, greaterThan(100));
      await gesture.up(timeStamp: const Duration(seconds: 1));
      await tester.pumpAndSettle();
      _horizontal(tester).jumpTo(0);
      await tester.pumpAndSettle();
      final empty = _inWeek(1, find.byKey(const ValueKey('empty-cell-3-第2节')));
      final cellGesture = await tester.startGesture(tester.getCenter(empty));
      await cellGesture.moveBy(const Offset(-24, 0));
      await cellGesture.moveBy(const Offset(-100, 0));
      await cellGesture.up(timeStamp: const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(tapped, isEmpty);
      expect(added, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('partial weeks retain their own course and empty-cell identity', (
    tester,
  ) async {
    final tapped = <CourseSession?>[];
    final added = <TimetableCellSelection>[];
    await _pump(
      tester,
      onCourseTap: (_, session) => tapped.add(session),
      onEmptyCellTap: added.add,
    );
    final scroll = _horizontal(tester);
    scroll.jumpTo(_extent(tester) * 0.6);
    await tester.pumpAndSettle();
    expect(_selected(tester), 2);
    await tester.tap(find.text('周日课程'));
    await tester.tap(find.text('周一课程'));
    await tester.tap(
      _inWeek(1, find.byKey(const ValueKey('empty-cell-7-第2节'))),
    );
    await tester.tap(
      _inWeek(2, find.byKey(const ValueKey('empty-cell-1-第2节'))),
    );
    expect(tapped.map((session) => session!.week), [1, 2]);
    expect(added.map((selection) => selection.week), [1, 2]);
    expect(added.map((selection) => selection.weekday), [7, 1]);
    expect(added.map((selection) => selection.date), [
      DateTime(2026, 3, 1),
      DateTime(2026, 3, 2),
    ]);
    expect(_selected(tester), 2);
    expect(scroll.offset, closeTo(_extent(tester) * 0.6, 0.1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('vertical scrolling and pointer wheels do not switch weeks', (
    tester,
  ) async {
    await _pump(tester);
    final horizontal = _horizontal(tester);
    final vertical = _vertical(tester);
    final column = find.byKey(const ValueKey('timetable-section-column'));
    final columnBeforeScroll = tester.getRect(column);
    final cellsBeforeScroll = tester.getRect(_canvas(1));
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: _dragPoint(tester),
        scrollDelta: const Offset(0, 180),
      ),
    );
    await tester.pumpAndSettle();
    expect(vertical.offset, greaterThan(0));
    expect(horizontal.offset, 0);
    final columnAfterScroll = tester.getRect(column);
    expect(columnAfterScroll.left, columnBeforeScroll.left);
    expect(
      columnAfterScroll.top,
      closeTo(columnBeforeScroll.top - vertical.offset, 0.01),
    );
    expect(
      tester.getRect(_canvas(1)).top,
      closeTo(cellsBeforeScroll.top - vertical.offset, 0.01),
    );
    final y = vertical.offset;
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: _dragPoint(tester),
        scrollDelta: const Offset(250, 0),
      ),
    );
    await tester.pumpAndSettle();
    expect(horizontal.offset, 250);
    expect(vertical.offset, y);
    expect(tester.getRect(column), columnAfterScroll);
    await tester.tap(find.byKey(const ValueKey('week-button-3')));
    await tester.pumpAndSettle();
    expect(vertical.offset, y);
    expect(_selected(tester), 3);
    expect(tester.getRect(column), columnAfterScroll);
    await tester.dragFrom(_dragPoint(tester), const Offset(0, 150));
    await tester.pumpAndSettle();
    expect(vertical.offset, lessThan(y));
    expect(_selected(tester), 3);
    expect(tester.takeException(), isNull);
  });

  testWidgets('preserves partial position on refresh, extension and resize', (
    tester,
  ) async {
    final controller = WeekTimetableController();
    await _pump(tester, controller: controller);
    _horizontal(tester).jumpTo(_extent(tester) * 2.35);
    _vertical(tester).jumpTo(120);
    await tester.pumpAndSettle();
    await _pump(
      tester,
      controller: controller,
      semester: _semester.copyWith(displayName: '改名', weekCount: 8),
    );
    expect(_horizontal(tester).offset / _extent(tester), closeTo(2.35, 0.001));
    expect(_vertical(tester).offset, 120);
    for (final width in [800.0, 1280.0, 390.0]) {
      tester.view.physicalSize = Size(width, 844);
      await tester.pumpAndSettle();
      expect(
        _horizontal(tester).offset / _extent(tester),
        closeTo(2.35, 0.001),
      );
      expect(_vertical(tester).offset, 120);
      expect(_selected(tester), 3);
      expect(tester.takeException(), isNull);
    }
    controller.jumpToWeek(8);
    await tester.pumpAndSettle();
    expect(_selected(tester), 8);
    await _pump(
      tester,
      controller: controller,
      semester: _semester.copyWith(weekCount: 3),
    );
    expect(
      _horizontal(tester).offset,
      _horizontal(tester).position.maxScrollExtent,
    );
    expect(_selected(tester), 3);
    expect(tester.takeException(), isNull);
  });

  testWidgets('clamps both boundaries and reaches empty weeks with inertia', (
    tester,
  ) async {
    final controller = WeekTimetableController();
    await _pump(tester, controller: controller);
    await tester.fling(_strip, const Offset(300, 0), 1800);
    await tester.pumpAndSettle();
    expect(_horizontal(tester).offset, 0);
    await tester.fling(_strip, const Offset(-850, 0), 2200);
    await tester.pumpAndSettle();
    expect(_horizontal(tester).offset, greaterThan(_extent(tester) * 2));
    expect(_selected(tester), greaterThanOrEqualTo(3));
    controller.jumpToWeek(100);
    await tester.pumpAndSettle();
    expect(_selected(tester), 6);
    expect(find.text('周日课程'), findsNothing);
    expect(find.text('周一课程'), findsNothing);
    await tester.fling(_strip, const Offset(-300, 0), 1800);
    await tester.pumpAndSettle();
    expect(
      _horizontal(tester).offset,
      _horizontal(tester).position.maxScrollExtent,
    );
    await tester.fling(_strip, const Offset(850, 0), 2200);
    await tester.pumpAndSettle();
    expect(_selected(tester), lessThan(6));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'single week cannot move horizontally and semester change resets',
    (tester) async {
      final controller = WeekTimetableController()..jumpToWeek(4);
      await _pump(tester, controller: controller);
      expect(_selected(tester), 4);
      _vertical(tester).jumpTo(120);
      await _pump(
        tester,
        controller: controller,
        semester: _semester.copyWith(id: 2, courses: [], weekCount: 1),
      );
      expect(_selected(tester), 1);
      expect(_horizontal(tester).offset, 0);
      expect(_vertical(tester).offset, 0);
      await tester.drag(_strip, const Offset(-200, 0));
      await tester.pumpAndSettle();
      expect(_horizontal(tester).offset, 0);
      expect(_selected(tester), 1);
      expect(tester.takeException(), isNull);
    },
  );
}

final _strip = find.byKey(const ValueKey('week-timetable-scroll'));
Finder _inWeek(int week, Finder matching) => find.descendant(
  of: find.byKey(ValueKey('timetable-week-$week')),
  matching: matching,
);
Finder _canvas(int week) =>
    _inWeek(week, find.byKey(const ValueKey('timetable-week-canvas')));
ScrollController _horizontal(WidgetTester tester) =>
    tester.widget<ListView>(_strip).controller!;
ScrollController _vertical(WidgetTester tester) => tester
    .widget<SingleChildScrollView>(
      find.byKey(const ValueKey('week-timetable-vertical-scroll')),
    )
    .controller!;
double _extent(WidgetTester tester) =>
    tester.widget<ListView>(_strip).itemExtent!;
int _selected(WidgetTester tester) =>
    tester.widget<WeekSelector>(find.byType(WeekSelector)).selectedWeek;
Offset _dragPoint(WidgetTester tester) => tester
    .getRect(_strip)
    .intersect(tester.getRect(find.byType(WeekTimetableView)))
    .intersect(
      Offset.zero & (tester.view.physicalSize / tester.view.devicePixelRatio),
    )
    .center;

Future<void> _pump(
  WidgetTester tester, {
  double width = 390,
  bool embedded = false,
  Semester? semester,
  WeekTimetableController? controller,
  void Function(Course, CourseSession?)? onCourseTap,
  ValueChanged<TimetableCellSelection>? onEmptyCellTap,
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  await tester.pumpWidget(
    MaterialApp(
      home: _TestHost(
        semester: semester ?? _semester,
        controller: controller ?? WeekTimetableController(),
        embedded: embedded,
        onCourseTap: onCourseTap ?? (_, _) {},
        onEmptyCellTap: onEmptyCellTap,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class _TestHost extends StatefulWidget {
  const _TestHost({
    required this.semester,
    required this.controller,
    required this.embedded,
    required this.onCourseTap,
    this.onEmptyCellTap,
  });
  final Semester semester;
  final WeekTimetableController controller;
  final bool embedded;
  final void Function(Course, CourseSession?) onCourseTap;
  final ValueChanged<TimetableCellSelection>? onEmptyCellTap;
  @override
  State<_TestHost> createState() => _TestHostState();
}

class _TestHostState extends State<_TestHost> {
  int _selectedWeek = 1;
  @override
  Widget build(BuildContext context) {
    final selector = WeekSelector(
      maxWeek: widget.semester.maxWeek,
      selectedWeek: _selectedWeek.clamp(1, widget.semester.maxWeek),
      onChanged: widget.controller.jumpToWeek,
    );
    final view = WeekTimetableView(
      semester: widget.semester,
      controller: widget.controller,
      compact: MediaQuery.sizeOf(context).width < 920,
      initialWeek: widget.semester.id == 1 ? _selectedWeek : 1,
      embedded: widget.embedded,
      onWeekChanged: (week) => setState(() => _selectedWeek = week),
      today: DateTime(2026, 2, 23),
      onCourseTap: widget.onCourseTap,
      onEmptyCellTap: widget.onEmptyCellTap,
    );
    return Scaffold(
      body: widget.embedded
          ? ListView(children: [selector, view])
          : Column(
              children: [
                selector,
                Expanded(child: view),
              ],
            ),
    );
  }
}

final _semester = Semester(
  id: 1,
  displayName: '测试课表',
  termStartDate: DateTime(2026, 2, 23),
  weekCount: 6,
  courses: [_course('周日课程', 1, 7), _course('周一课程', 2, 1)],
);
Course _course(String name, int week, int weekday) => Course(
  courseCode: name,
  sequence: '1',
  name: name,
  teachers: [],
  credits: '',
  selectionType: '',
  assessment: '',
  examNature: '',
  deferredExam: '',
  material: '',
  courseDetailLink: null,
  teachingRecordLink: null,
  processScoreLink: null,
  sessions: [
    CourseSession(
      week: week,
      weekday: weekday,
      startSection: 0,
      endSection: 0,
      location: '教室',
    ),
  ],
);
