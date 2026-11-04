import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lzu_timetable/app/import_schedule_page.dart';
import 'package:lzu_timetable/database/app_database.dart';
import 'package:lzu_timetable/models/schedule_models.dart';
import 'package:lzu_timetable/services/academic_course_page_recognizer.dart';
import 'package:lzu_timetable/services/semester_importer.dart';
import 'package:lzu_timetable/services/timetable_repository.dart';

void main() {
  late TimetableRepository repository;
  late Semester semester;
  final html = File('assets/raw/2025-2026-2-courses.html').readAsStringSync();
  final updatedHtml = html.replaceAll('中国近现代史纲要', '教务更新课程');

  setUp(() async {
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    repository = TimetableRepository(database);
    final parsed = SemesterImporter.parseCourseHtml(
      semesterId: 0,
      displayName: '原课程表',
      termStartDate: DateTime(2026, 2, 23),
      courseHtml: html,
    );
    final id = await repository.saveSchedule(
      semester: parsed.copyWith(weekCount: 20),
      replaceImportedCourses: true,
    );
    semester = (await repository.loadSemester(id))!;
  });

  Future<void> openEditor(
    WidgetTester tester, {
    required RecognizedAcademicCoursePage? result,
    Size size = const Size(1280, 900),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push<int>(
                MaterialPageRoute(
                  builder: (context) => ImportSchedulePage(
                    existingDisplayNames: const ['另一个课表'],
                    repository: repository,
                    editingSemesterId: semester.id,
                    initialSemester: semester,
                    initialDisplayName: semester.displayName,
                    initialTermStartDate: semester.termStartDate,
                    academicSystemImportRouteBuilder: () =>
                        MaterialPageRoute<RecognizedAcademicCoursePage>(
                          builder: (context) => Scaffold(
                            body: TextButton(
                              onPressed: () =>
                                  Navigator.of(context).pop(result),
                              child: const Text('返回识别结果'),
                            ),
                          ),
                        ),
                  ),
                ),
              ),
              child: const Text('打开修改页'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开修改页'));
    await tester.pumpAndSettle();
  }

  Future<void> recognize(WidgetTester tester) async {
    await _tap(
      tester,
      find.byKey(const ValueKey('edit-academic-import-button')),
    );
    await tester.tap(find.text('返回识别结果'));
    await tester.pumpAndSettle();
  }

  for (final size in [const Size(1280, 900), const Size(390, 844)]) {
    testWidgets('academic reimport updates the same schedule at $size', (
      tester,
    ) async {
      final source = semester.courses.firstWhere(
        (course) => course.name == '高等数学（同济版）B（2）',
      );
      await repository.saveCustomization(
        semesterId: semester.id,
        customization: CourseCustomization(
          courseId: source.id,
          metadata: CourseMetadata.fromCourse(source).copyWith(name: '本地数学课'),
          sessions: [source.sessions.first.copyWith(location: '本地教室')],
        ),
      );
      semester = (await repository.loadSemester(semester.id))!;
      await openEditor(
        tester,
        size: size,
        result: RecognizedAcademicCoursePage(
          displayName: '识别出的其他名称',
          courseHtml: updatedHtml,
          courseCount: 19,
          firstWeekMonday: DateTime(2026, 9, 7),
        ),
      );
      await tester.enterText(_field('name'), '编辑中的名称');
      await tester.enterText(_field('date'), '2026-03-02');
      await tester.enterText(_field('week-count'), '24');
      await recognize(tester);

      expect(find.text('修改课程表'), findsOneWidget);
      expect(find.text('预览结果'), findsOneWidget);
      expect(find.byKey(const ValueKey('import-html-field')), findsNothing);
      expect(find.text('上传 HTML'), findsNothing);
      expect(_text(tester, 'name'), '编辑中的名称');
      expect(_text(tester, 'date'), '2026-03-02');
      expect(_text(tester, 'week-count'), '24');
      expect((await repository.loadSemester(semester.id))!.displayName, '原课程表');
      expect(
        (await repository.loadSemester(
          semester.id,
        ))!.courses.map((c) => c.name),
        contains('中国近现代史纲要'),
      );
      expect(tester.takeException(), isNull);

      await _tap(tester, find.byKey(const ValueKey('confirm-import-button')));
      final saved = (await repository.loadSemesters()).single;
      expect(saved.id, semester.id);
      expect(saved.displayName, '编辑中的名称');
      expect(saved.termStartDate, DateTime(2026, 3, 2));
      expect(saved.weekCount, 24);
      expect(saved.courses.map((c) => c.name), contains('教务更新课程'));
      final retained = saved.courses.firstWhere((c) => c.id == source.id);
      expect(retained.name, '本地数学课');
      expect(retained.sessions.single.location, '本地教室');
      expect(find.text('打开修改页'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('cancelling academic import preserves the editor draft', (
    tester,
  ) async {
    await openEditor(tester, result: null, size: const Size(390, 844));
    await tester.enterText(_field('name'), '尚未保存的名称');
    await tester.enterText(_field('date'), '2026-03-02');
    await tester.enterText(_field('week-count'), '22');
    await tester.enterText(_field('html'), updatedHtml);
    await _tap(tester, find.byKey(const ValueKey('preview-import-button')));
    expect(find.text('预览结果'), findsOneWidget);
    await recognize(tester);

    expect(_text(tester, 'name'), '尚未保存的名称');
    expect(_text(tester, 'date'), '2026-03-02');
    expect(_text(tester, 'week-count'), '22');
    expect(_text(tester, 'html'), updatedHtml);
    final page = tester.state<ScrollableState>(find.byType(Scrollable).first);
    page.position.jumpTo(page.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(find.text('预览结果'), findsOneWidget);
    expect((await repository.loadSemester(semester.id))!.displayName, '原课程表');
    expect(tester.takeException(), isNull);
  });

  testWidgets('academic reimport expands weeks and still validates names', (
    tester,
  ) async {
    await openEditor(
      tester,
      result: RecognizedAcademicCoursePage(
        displayName: '识别课表',
        courseHtml: updatedHtml.replaceAll('1-17周全周', '1-23周全周'),
        courseCount: 19,
        firstWeekMondayLookupNotice: '校历获取失败，请检查开学日期。',
      ),
    );
    await tester.enterText(_field('name'), '另一个课表');
    await recognize(tester);
    expect(_text(tester, 'week-count'), '23');
    expect(_text(tester, 'date'), '2026-02-23');
    expect(find.text('预览结果'), findsOneWidget);
    expect(find.text('校历获取失败，请检查开学日期。'), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('confirm-import-button')));
    expect(find.text('课表名称已存在，请修改名称'), findsOneWidget);
    expect((await repository.loadSemesters()).single.weekCount, 20);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'unsupported platforms keep manual HTML import',
    (tester) async {
      await openEditor(tester, result: null);
      expect(
        find.byKey(const ValueKey('edit-academic-import-button')),
        findsNothing,
      );
      expect(_field('html'), findsOneWidget);
      expect(find.text('上传 HTML'), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}

Finder _field(String name) => find.byKey(ValueKey('import-$name-field'));

String _text(WidgetTester tester, String name) =>
    tester.widget<TextField>(_field(name)).controller!.text;

Future<void> _tap(WidgetTester tester, Finder finder) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}
