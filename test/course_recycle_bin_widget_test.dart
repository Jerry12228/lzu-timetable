import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lzu_timetable/app/course_recycle_bin_page.dart';
import 'package:lzu_timetable/app/course_schedule_app.dart';
import 'package:lzu_timetable/database/app_database.dart';
import 'package:lzu_timetable/models/schedule_models.dart';
import 'package:lzu_timetable/services/theme_preference_store.dart';
import 'package:lzu_timetable/services/timetable_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/recycle_bin_fixtures.dart';

void main() {
  late AppDatabase database;
  late TimetableRepository repository;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    repository = TimetableRepository(database);
  });
  tearDown(() => database.close());

  Future<int> createSchedule({
    String name = '回收站测试课表',
    List<Course> courses = const [],
  }) => repository.saveSchedule(
    semester: Semester(
      id: 0,
      displayName: name,
      termStartDate: DateTime(2026, 2, 23),
      weekCount: 24,
      courses: courses,
    ),
    replaceImportedCourses: true,
  );

  Future<void> delete(int semesterId, Course course) =>
      repository.saveCustomization(
        semesterId: semesterId,
        customization: CourseCustomization.deleted(course),
      );

  for (final size in [const Size(1280, 900), const Size(390, 844)]) {
    testWidgets('restores a deleted session at $size', (tester) async {
      _setSize(tester, size);
      final id = await createSchedule(courses: [recycleTestCourse()]);
      final semester = (await repository.loadSemester(id))!;
      final course = semester.courses.single;
      await repository.saveCustomization(
        semesterId: id,
        customization: CourseCustomization(
          courseId: course.id,
          metadata: CourseMetadata.fromCourse(course),
          sessions: [course.sessions.last],
          deletedSessions: [course.sessions.first],
        ),
      );
      final entry = (await repository.loadDeletedSessions(id)).single;
      await tester.pumpWidget(
        MaterialApp(
          home: CourseRecycleBinPage(
            semester: semester,
            repository: repository,
            onChanged: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('已删除节次'), findsOneWidget);
      expect(find.textContaining('第1周 星期一'), findsOneWidget);
      expect(find.text('地点：教室'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(ValueKey('restore-session-${entry.id}')));
      await tester.pumpAndSettle();
      expect(find.text('回收站为空'), findsOneWidget);
      expect(
        (await repository.loadSemester(id))!.courses.single.sessions,
        hasLength(2),
      );
      expect(tester.takeException(), isNull);
    });
    testWidgets(
      'restores both origins from management and refreshes home at $size',
      (tester) async {
        _setSize(tester, size);
        final id = await createSchedule(
          courses: [recycleTestCourse(name: '教务课程的本地修改名称')],
        );
        final manualId = await repository.saveManualCourse(
          semesterId: id,
          course: recycleTestCourse(
            origin: CourseOrigin.manual,
            name: '手动添加的跨学科研讨课程与实践活动',
          ),
        );
        final before = (await repository.loadSemester(id))!;
        for (final course in before.courses) {
          await delete(id, course);
        }
        SharedPreferences.setMockInitialValues({});
        final preferences = await SharedPreferences.getInstance();
        await tester.pumpWidget(
          CourseScheduleApp(
            repository: repository,
            themePreferenceStore: ThemePreferenceStore(
              preferences: preferences,
            ),
            currentDate: DateTime(2026, 2, 23),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(before.courses.first.name), findsNothing);
        final mobileMenu = find.byKey(
          const ValueKey('mobile-schedule-menu-button'),
        );
        if (mobileMenu.evaluate().isNotEmpty) {
          await tester.tap(mobileMenu);
          await tester.pumpAndSettle();
          await tester.tap(find.text('管理课程表'));
        } else {
          await tester.tap(
            find.byKey(const ValueKey('open-manage-schedules-button')),
          );
        }
        await tester.pumpAndSettle();
        expect(find.textContaining('0 门课程'), findsOneWidget);
        await tester.tap(find.byKey(ValueKey('recycle-bin-$id')));
        await tester.pumpAndSettle();
        expect(find.text('回收站'), findsOneWidget);
        expect(find.text('教务导入课程'), findsOneWidget);
        expect(find.text('手动添加课程'), findsOneWidget);
        final importedId = before.courses.first.id;
        expect(find.byKey(ValueKey('purge-course-$importedId')), findsNothing);
        expect(tester.takeException(), isNull);
        for (final course in before.courses) {
          final restore = find.byKey(ValueKey('restore-course-${course.id}'));
          expect(tester.widget<FilledButton>(restore).onPressed, isNotNull);
          await tester.ensureVisible(restore);
          await tester.tap(restore);
          await tester.pumpAndSettle();
          expect(
            (await repository.loadDeletedCourses(id)).map((e) => e.course.id),
            isNot(contains(course.id)),
          );
          expect(
            find.byKey(ValueKey('deleted-course-${course.id}')),
            findsNothing,
          );
        }
        expect(find.text('回收站为空'), findsOneWidget);
        expect(
          (await repository.loadSemester(id))!.courses.map((c) => c.id),
          contains(manualId),
        );
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.textContaining('2 门课程'), findsOneWidget);
        await tester.tap(find.byTooltip('返回课程表'));
        await tester.pumpAndSettle();
        for (final course in before.courses) {
          expect(find.text(course.name), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('explains missing sources and confirms manual purge at $size', (
      tester,
    ) async {
      _setSize(tester, size);
      final id = await createSchedule(
        courses: [recycleTestCourse(name: '最新教务来源中已经缺失的课程名称')],
      );
      final source = (await repository.loadSemester(id))!.courses.single;
      await delete(id, source);
      final semester = (await repository.loadSemester(id))!;
      await repository.saveSchedule(
        semesterId: id,
        semester: semester,
        replaceImportedCourses: true,
      );
      final manualId = await repository.saveManualCourse(
        semesterId: id,
        course: recycleTestCourse(
          origin: CourseOrigin.manual,
          name: '待彻底删除的手动课程',
        ),
      );
      await delete(id, (await repository.loadSemester(id))!.courses.single);
      final otherId = await createSchedule(
        name: '其他课表',
        courses: [recycleTestCourse(name: '不应出现在此回收站')],
      );
      await delete(
        otherId,
        (await repository.loadSemester(otherId))!.courses.single,
      );
      var changes = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: CourseRecycleBinPage(
            semester: semester,
            repository: repository,
            onChanged: () => changes++,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('不应出现在此回收站'), findsNothing);
      expect(find.textContaining('来源中缺失：'), findsOneWidget);
      expect(find.textContaining('重新导入包含该课程的课表后再恢复'), findsOneWidget);
      final restore = find.byKey(ValueKey('restore-course-${source.id}'));
      expect(tester.widget<FilledButton>(restore).onPressed, isNull);
      expect(find.byKey(ValueKey('purge-course-${source.id}')), findsNothing);
      expect(tester.takeException(), isNull);

      final purge = find.byKey(ValueKey('purge-course-$manualId'));
      await tester.ensureVisible(purge);
      await tester.tap(purge);
      await tester.pumpAndSettle();
      expect(find.textContaining('无法恢复'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(await repository.loadDeletedCourses(id), hasLength(2));
      expect(changes, 0);
      await tester.tap(purge);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '彻底删除'));
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('deleted-course-$manualId')), findsNothing);
      expect(
        (await repository.loadDeletedCourses(id)).single.course.id,
        source.id,
      );
      expect(await repository.loadDeletedCourses(otherId), hasLength(1));
      expect(changes, 1);
      expect(tester.takeException(), isNull);
    });
  }
}

void _setSize(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
