import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lzu_timetable/database/app_database.dart';
import 'package:lzu_timetable/models/schedule_models.dart';
import 'package:lzu_timetable/services/timetable_repository.dart';

void main() {
  test(
    'upgrades a frozen v1 database without changing existing records and survives reopen',
    () async {
      Directory('build').createSync(recursive: true);
      final directory = Directory(
        'build',
      ).createTempSync('recycle-bin-migration-');
      final file = File('${directory.path}/database.sqlite');
      final before = <String, List<Map<String, Object?>>>{};
      const tables = [
        'schedules',
        'courses',
        'course_versions',
        'course_teachers',
        'course_meetings',
        'meeting_weeks',
      ];
      var database = AppDatabase(
        NativeDatabase(
          file,
          setup: (raw) {
            raw.execute(
              File('test/fixtures/database_v1.sql').readAsStringSync(),
            );
            for (final table in tables) {
              before[table] = raw
                  .select('SELECT * FROM $table')
                  .map((r) => Map<String, Object?>.from(r))
                  .toList();
            }
          },
        ),
      );
      addTearDown(() async {
        await database.close();
        directory.deleteSync(recursive: true);
      });
      var repository = TimetableRepository(database);
      final semesters = await repository.loadSemesters();
      expect(semesters.map((s) => s.displayName), ['升级前的课表', '其他课表']);
      expect(semesters.first.weekCount, 24);
      expect(semesters.first.courses.map((c) => c.id), [1, 3, 5]);
      for (final table in tables) {
        final after = await database.customSelect('SELECT * FROM $table').get();
        expect(after.map((r) => r.data).toList(), before[table], reason: table);
      }
      final version = await database
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.read<int>('user_version'), 3);
      expect(
        await database.customSelect('PRAGMA foreign_key_check').get(),
        isEmpty,
      );
      final edited = semesters.first.courses.first;
      expect(edited.name, '已修改的课程');
      expect(edited.teachers, ['本地教师']);
      expect(edited.sessions.map((s) => (s.week, s.location)), [
        (3, '本地教室'),
        (5, '本地教室'),
      ]);
      final trash = await repository.loadDeletedCourses(1);
      expect(trash.map((e) => e.course.id), [2, 4]);
      expect(trash.last.canRestore, isFalse);
      await repository.restoreCourse(semesterId: 1, courseId: 2);
      final restored = (await repository.loadSemester(
        1,
      ))!.courses.firstWhere((c) => c.id == 2);
      expect(restored.name, '删除前修改的名称');
      expect(restored.credits, '4');
      expect(restored.teachers, ['删除前教师']);
      expect(restored.sessions.map((s) => (s.week, s.location)), [
        (2, '删除前教室'),
        (18, '删除前教室'),
      ]);
      final manual = semesters.first.courses.firstWhere((c) => c.id == 3);
      await repository.saveCustomization(
        semesterId: 1,
        customization: CourseCustomization.deleted(manual),
      );
      expect(
        await repository.searchCourses(semesterId: 1, teacher: '手动教师'),
        isEmpty,
      );
      expect(
        await database
            .customSelect(
              'SELECT * FROM effective_course_versions WHERE course_id = 3',
            )
            .get(),
        isEmpty,
      );

      await database.close();
      database = AppDatabase(NativeDatabase(file));
      repository = TimetableRepository(database);
      expect((await repository.loadDeletedCourses(1)).map((e) => e.course.id), [
        3,
        4,
      ]);
      expect((await repository.loadDeletedCourses(2)).single.course.id, 6);
      await repository.restoreCourse(semesterId: 1, courseId: 3);
      final manualRestored = (await repository.loadSemester(
        1,
      ))!.courses.firstWhere((c) => c.id == 3);
      expect(manualRestored.sessions.single.location, '手动教室');
      expect(manualRestored.sessions.single.week, 20);
      expect((await repository.loadSemester(1))!.courses, hasLength(4));
      // V1's already hard-deleted manual records cannot be recreated by migration.
      expect((await database.select(database.courses).get()), hasLength(6));
    },
  );
}
