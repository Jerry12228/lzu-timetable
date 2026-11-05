import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lzu_timetable/database/app_database.dart';
import 'package:lzu_timetable/models/schedule_models.dart';
import 'package:lzu_timetable/services/timetable_repository.dart';

import 'support/recycle_bin_fixtures.dart';

void main() {
  late AppDatabase database;
  late TimetableRepository repository;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    repository = TimetableRepository(database);
  });
  tearDown(() => database.close());

  for (final origin in CourseOrigin.values) {
    test(
      'deleted sessions survive reimport and restore current edits for $origin',
      () async {
        final source = recycleTestCourse(origin: origin);
        final id = await repository.saveSchedule(
          semester: Semester(
            id: 0,
            displayName: '节次课表',
            termStartDate: DateTime(2026, 2, 23),
            weekCount: 24,
            courses: origin == CourseOrigin.imported ? [source] : [],
          ),
          replaceImportedCourses: true,
        );
        if (origin == CourseOrigin.manual) {
          await repository.saveManualCourse(semesterId: id, course: source);
        }
        final course = (await repository.loadSemester(id))!.courses.single;
        await repository.saveCustomization(
          semesterId: id,
          customization: CourseCustomization(
            courseId: course.id,
            metadata: CourseMetadata.fromCourse(
              course,
            ).copyWith(name: '修改后的名称'),
            sessions: [course.sessions.last.copyWith(location: '新地点')],
            deletedSessions: [course.sessions.first],
          ),
        );
        expect(
          (await repository.loadDeletedSessions(id)).single.session.week,
          1,
        );
        if (origin == CourseOrigin.imported) {
          final current = (await repository.loadSemester(id))!;
          await repository.saveSchedule(
            semesterId: id,
            semester: current.copyWith(courses: [source]),
            replaceImportedCourses: true,
          );
        }
        final entry = (await repository.loadDeletedSessions(id)).single;
        await expectLater(
          repository.restoreSession(semesterId: id + 100, sessionId: entry.id),
          throwsA(isA<StateError>()),
        );
        await repository.restoreSession(semesterId: id, sessionId: entry.id);
        final restored = (await repository.loadSemester(id))!.courses.single;
        expect(restored.name, '修改后的名称');
        expect(restored.sessions.map((s) => (s.week, s.location)), [
          (1, '教室'),
          (2, '新地点'),
        ]);
        expect(await repository.loadDeletedSessions(id), isEmpty);
      },
    );
  }

  Future<int> createSchedule({String name = '测试课表', List<Course>? courses}) =>
      repository.saveSchedule(
        semester: Semester(
          id: 0,
          displayName: name,
          termStartDate: DateTime(2026, 2, 23),
          weekCount: 24,
          courses: courses ?? [recycleTestCourse()],
        ),
        replaceImportedCourses: true,
      );

  Future<void> reimport(int id, List<Course> courses) async {
    final semester = (await repository.loadSemester(id))!;
    await repository.saveSchedule(
      semesterId: id,
      semester: semester.copyWith(courses: courses),
      replaceImportedCourses: true,
    );
  }

  Future<void> delete(int id, Course course) => repository.saveCustomization(
    semesterId: id,
    customization: CourseCustomization.deleted(course),
  );

  test(
    'restores edited imported version without replacing its relations',
    () async {
      final id = await createSchedule();
      final source = (await repository.loadSemester(id))!.courses.single;
      final edited = source.copyWith(
        name: '本地课程名',
        teachers: ['本地教师', '助教'],
        credits: '4.5',
        selectionType: '选修',
        assessment: '考查',
        examNature: '本地考试',
        deferredExam: '否',
        material: '本地教材',
        sessions: [
          source.sessions.first.copyWith(week: 20, location: '本地教室'),
          source.sessions.first.copyWith(week: 21, location: ''),
        ],
      );
      await repository.saveCustomization(
        semesterId: id,
        customization: CourseCustomization.fromCourse(edited),
      );
      final version = await database
          .customSelect('SELECT id FROM course_versions WHERE kind = 1')
          .getSingle();
      final before = await _relations(database);

      // Even a stale deletion request must preserve the latest stored edits.
      await delete(id, source);
      await delete(id, source);
      expect((await repository.loadSemester(id))!.courses, isEmpty);
      expect(await repository.searchCourses(semesterId: id), isEmpty);
      final trash = (await repository.loadDeletedCourses(id)).single;
      expect(trash.course.name, edited.name);
      expect(trash.canRestore, isTrue);
      expect(await _relations(database), before);

      await reimport(id, [recycleTestCourse(name: '教务新名称')]);
      expect((await repository.loadSemester(id))!.courses, isEmpty);
      await repository.restoreCourse(semesterId: id, courseId: source.id);
      final restored = (await repository.loadSemester(id))!.courses.single;
      expect(restored.id, source.id);
      expect(_courseData(restored), _courseData(edited));
      expect(await repository.loadDeletedCourses(id), isEmpty);
      expect(
        (await database
                .customSelect('SELECT id FROM course_versions WHERE kind = 1')
                .getSingle())
            .data,
        version.data,
      );
      expect((await repository.loadSemester(id))!.weekCount, 24);
      expect(
        await repository.searchCourses(semesterId: id, text: '本地'),
        hasLength(1),
      );
    },
  );

  test(
    'deleting an unedited import creates a recoverable local snapshot',
    () async {
      final id = await createSchedule();
      final source = (await repository.loadSemester(id))!.courses.single;
      await delete(id, source);
      await reimport(id, [recycleTestCourse(name: '更新后的基础名称')]);
      final trash = (await repository.loadDeletedCourses(id)).single;
      expect(_courseData(trash.course), _courseData(source));
      await repository.restoreCourse(semesterId: id, courseId: source.id);
      expect(
        _courseData((await repository.loadSemester(id))!.courses.single),
        _courseData(source),
      );
    },
  );

  test(
    'missing source stays deleted until the identical import key returns',
    () async {
      final id = await createSchedule();
      final source = (await repository.loadSemester(id))!.courses.single;
      await delete(id, source);
      await reimport(id, [recycleTestCourse(sequence: '002', name: '同课程号新序号')]);
      final missing = (await repository.loadDeletedCourses(id)).single;
      expect(missing.sourcePresent, isFalse);
      expect(missing.canRestore, isFalse);
      await expectLater(
        repository.restoreCourse(semesterId: id, courseId: source.id),
        throwsA(isA<StateError>()),
      );
      expect(
        (await repository.loadDeletedCourses(id)).single.course.id,
        source.id,
      );
      expect(
        (await repository.loadSemester(id))!.courses.single.sequence,
        '002',
      );
      await reimport(id, [
        recycleTestCourse(),
        recycleTestCourse(sequence: '002'),
      ]);
      expect(
        (await repository.loadDeletedCourses(id)).single.canRestore,
        isTrue,
      );
      expect((await repository.loadSemester(id))!.courses, hasLength(1));
      await repository.restoreCourse(semesterId: id, courseId: source.id);
      expect((await repository.loadSemester(id))!.courses, hasLength(2));
    },
  );

  test(
    'manual deletion retains all data and stable key across reimport and restore',
    () async {
      final id = await createSchedule(courses: []);
      final manualId = await repository.saveManualCourse(
        semesterId: id,
        course: recycleTestCourse(origin: CourseOrigin.manual),
      );
      final manual = (await repository.loadSemester(id))!.courses.single;
      final before = await _relations(database);
      await delete(id, manual);
      expect(await _relations(database), before);
      expect((await repository.loadSemester(id))!.courses, isEmpty);
      expect(await repository.searchCourses(semesterId: id), isEmpty);
      expect(
        await database
            .customSelect('SELECT * FROM effective_course_versions')
            .get(),
        isEmpty,
      );
      await reimport(id, []);
      final trash = (await TimetableRepository(
        database,
      ).loadDeletedCourses(id)).single;
      expect(trash.course.isManual, isTrue);
      expect(trash.course.id, manualId);
      expect(_courseData(trash.course), _courseData(manual));
      await repository.restoreCourse(semesterId: id, courseId: manualId);
      expect(
        _courseData((await repository.loadSemester(id))!.courses.single),
        _courseData(manual),
      );
      expect(
        await database
            .customSelect('SELECT * FROM effective_course_versions')
            .get(),
        hasLength(1),
      );
      expect((await repository.loadSemester(id))!.weekCount, 24);
    },
  );

  test(
    'restoring a late manual session expands effective weeks without erasing configuration',
    () async {
      final id = await createSchedule(courses: []);
      final manualId = await repository.saveManualCourse(
        semesterId: id,
        course: recycleTestCourse(origin: CourseOrigin.manual).copyWith(
          sessions: [recycleTestCourse().sessions.first.copyWith(week: 28)],
        ),
      );
      final manual = (await repository.loadSemester(id))!.courses.single;
      expect((await repository.loadSemester(id))!.maxWeek, 28);
      await delete(id, manual);
      expect((await repository.loadSemester(id))!.maxWeek, 24);
      await repository.restoreCourse(semesterId: id, courseId: manualId);
      expect((await repository.loadSemester(id))!.maxWeek, 28);
      expect((await repository.loadSemester(id))!.weekCount, 24);
    },
  );

  test(
    'operations reject other schedules and keep same-code and same-sequence imports separate',
    () async {
      final id = await createSchedule(
        courses: [
          recycleTestCourse(),
          recycleTestCourse(sequence: '002'),
          recycleTestCourse(code: 'OTHER'),
        ],
      );
      final otherId = await createSchedule(name: '另一课表');
      final source = (await repository.loadSemester(id))!.courses.first;
      final other = (await repository.loadSemester(otherId))!.courses.single;
      await expectLater(delete(otherId, source), throwsA(isA<StateError>()));
      await delete(id, source);
      expect((await repository.loadSemester(id))!.courses, hasLength(2));
      expect(
        (await repository.loadSemester(otherId))!.courses.single.id,
        other.id,
      );
      expect(await repository.loadDeletedCourses(otherId), isEmpty);
      await expectLater(
        repository.restoreCourse(semesterId: otherId, courseId: source.id),
        throwsA(isA<StateError>()),
      );
      await expectLater(
        repository.permanentlyDeleteManualCourse(
          semesterId: otherId,
          courseId: source.id,
        ),
        throwsA(isA<StateError>()),
      );
      await expectLater(
        repository.permanentlyDeleteManualCourse(
          semesterId: id,
          courseId: source.id,
        ),
        throwsA(isA<StateError>()),
      );
      await repository.restoreCourse(semesterId: id, courseId: source.id);
      expect((await repository.loadSemester(id))!.courses, hasLength(3));
    },
  );

  test(
    'only deleted manual courses can be purged, cascading their relations',
    () async {
      final id = await createSchedule(courses: []);
      final otherId = await createSchedule(name: '保留课表');
      final manualId = await repository.saveManualCourse(
        semesterId: id,
        course: recycleTestCourse(origin: CourseOrigin.manual),
      );
      final manual = (await repository.loadSemester(id))!.courses.single;
      await expectLater(
        repository.permanentlyDeleteManualCourse(
          semesterId: id,
          courseId: manualId,
        ),
        throwsA(isA<StateError>()),
      );
      await delete(id, manual);
      await expectLater(
        repository.permanentlyDeleteManualCourse(
          semesterId: otherId,
          courseId: manualId,
        ),
        throwsA(isA<StateError>()),
      );
      await repository.permanentlyDeleteManualCourse(
        semesterId: id,
        courseId: manualId,
      );
      expect(await repository.loadDeletedCourses(id), isEmpty);
      await expectLater(
        repository.restoreCourse(semesterId: id, courseId: manualId),
        throwsA(isA<StateError>()),
      );
      for (final table in [
        'courses',
        'course_versions',
        'course_teachers',
        'course_meetings',
        'meeting_weeks',
      ]) {
        final count = await database
            .customSelect('SELECT COUNT(*) AS n FROM $table')
            .getSingle();
        // Only the unrelated schedule's imported course remains.
        expect(
          count.read<int>('n'),
          table == 'course_teachers' || table == 'meeting_weeks' ? 2 : 1,
        );
      }
      expect((await repository.loadSemester(otherId))!.courses, hasLength(1));
      expect(
        await database.customSelect('PRAGMA foreign_key_check').get(),
        isEmpty,
      );
    },
  );

  test('untimed manual courses can be deleted and restored', () async {
    final id = await createSchedule(courses: []);
    final manualId = await repository.saveManualCourse(
      semesterId: id,
      course: recycleTestCourse(
        origin: CourseOrigin.manual,
      ).copyWith(sessions: []),
    );
    await delete(id, (await repository.loadSemester(id))!.courses.single);
    expect(
      (await repository.loadDeletedCourses(id)).single.course.sessions,
      isEmpty,
    );
    await repository.restoreCourse(semesterId: id, courseId: manualId);
    expect(
      (await repository.loadSemester(id))!.courses.single.sessions,
      isEmpty,
    );
  });

  test('semester streams emit deletion and restoration', () async {
    final id = await createSchedule();
    final source = (await repository.loadSemester(id))!.courses.single;
    final deleted = repository
        .watchSemester(id)
        .firstWhere((s) => s!.courses.isEmpty);
    await delete(id, source);
    expect(
      (await deleted.timeout(const Duration(seconds: 5)))!.courses,
      isEmpty,
    );
    final restored = repository
        .watchSemester(id)
        .firstWhere((s) => s!.courses.isNotEmpty);
    await repository.restoreCourse(semesterId: id, courseId: source.id);
    expect(
      (await restored.timeout(const Duration(seconds: 5)))!.courses.single.id,
      source.id,
    );
  });
}

Object _courseData(Course course) => {
  'metadata': [
    course.id,
    course.origin,
    course.courseCode,
    course.sequence,
    course.name,
    course.teachers,
    course.credits,
    course.selectionType,
    course.assessment,
    course.examNature,
    course.deferredExam,
    course.material,
  ],
  'sessions': course.sessions
      .map((s) => (s.week, s.weekday, s.startSection, s.endSection, s.location))
      .toList(),
};

Future<List<Object>> _relations(AppDatabase database) async => [
  for (final table in ['course_teachers', 'course_meetings', 'meeting_weeks'])
    (await database.customSelect('SELECT * FROM $table').get())
        .map((r) => r.data)
        .toList(),
];
