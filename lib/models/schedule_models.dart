import 'timetable_sections.dart';

const weekdays = <String>['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'];

const timetableSectionOrder = <String>[
  '第1节',
  '第2节',
  '第3节',
  '第4节',
  '中午1节',
  '中午2节',
  '第5节',
  '第6节',
  '第7节',
  '第8节',
  '第9节',
  '第10节',
  '第11节',
  '第12节',
];

enum CourseOrigin { imported, manual }

class TimetableCellSelection {
  const TimetableCellSelection({
    required this.week,
    required this.weekday,
    required this.section,
    this.date,
  });

  final int week;
  final int weekday;
  final String section;
  final DateTime? date;
}

class CourseSession {
  const CourseSession({
    required this.week,
    required this.weekday,
    required this.startSection,
    required this.endSection,
    required this.location,
  }) : assert(week > 0),
       assert(weekday >= 1 && weekday <= 7),
       assert(startSection >= 0),
       assert(endSection >= startSection && endSection < 14);

  final int week;
  final int weekday;
  final int startSection;
  final int endSection;
  final String location;

  bool occursInWeek(int value) => week == value;

  String get weekdayText => weekdays[weekday - 1];
  String get startTime => TimetableSections.byOrder(startSection).startTime;
  String get endTime => TimetableSections.byOrder(endSection).endTime;
  int get startMinutes => TimetableSections.byOrder(startSection).startMinutes;
  List<String> get sections =>
      TimetableSections.idsInRange(startSection, endSection);

  String get periodName {
    if (startSection == endSection) {
      return TimetableSections.byOrder(startSection).id;
    }
    return '${TimetableSections.byOrder(startSection).id}至${TimetableSections.byOrder(endSection).id}';
  }

  CourseSession copyWith({
    int? week,
    int? weekday,
    int? startSection,
    int? endSection,
    String? location,
  }) {
    return CourseSession(
      week: week ?? this.week,
      weekday: weekday ?? this.weekday,
      startSection: startSection ?? this.startSection,
      endSection: endSection ?? this.endSection,
      location: location ?? this.location,
    );
  }
}

class Course {
  const Course({
    this.id = 0,
    this.origin = CourseOrigin.imported,
    required this.courseCode,
    required this.sequence,
    required this.name,
    required this.teachers,
    required this.credits,
    required this.selectionType,
    required this.assessment,
    required this.examNature,
    required this.deferredExam,
    required this.material,
    required this.courseDetailLink,
    required this.teachingRecordLink,
    required this.processScoreLink,
    required this.sessions,
  });

  final int id;
  final CourseOrigin origin;
  final String? courseCode;
  final String? sequence;
  final String name;
  final List<String> teachers;
  final String credits;
  final String selectionType;
  final String assessment;
  final String examNature;
  final String deferredExam;
  final String material;
  final String? courseDetailLink;
  final String? teachingRecordLink;
  final String? processScoreLink;
  final List<CourseSession> sessions;

  bool get hasFixedSchedule => sessions.isNotEmpty;
  bool get isManual => origin == CourseOrigin.manual;

  Course copyWith({
    int? id,
    CourseOrigin? origin,
    String? name,
    List<String>? teachers,
    String? credits,
    String? selectionType,
    String? assessment,
    String? examNature,
    String? deferredExam,
    String? material,
    List<CourseSession>? sessions,
  }) {
    return Course(
      id: id ?? this.id,
      origin: origin ?? this.origin,
      courseCode: courseCode,
      sequence: sequence,
      name: name ?? this.name,
      teachers: teachers ?? this.teachers,
      credits: credits ?? this.credits,
      selectionType: selectionType ?? this.selectionType,
      assessment: assessment ?? this.assessment,
      examNature: examNature ?? this.examNature,
      deferredExam: deferredExam ?? this.deferredExam,
      material: material ?? this.material,
      courseDetailLink: courseDetailLink,
      teachingRecordLink: teachingRecordLink,
      processScoreLink: processScoreLink,
      sessions: sessions ?? this.sessions,
    );
  }
}

class DeletedCourse {
  const DeletedCourse({required this.course, required this.sourcePresent});

  final Course course;
  final bool sourcePresent;

  bool get canRestore => course.isManual || sourcePresent;
}

class DeletedSession {
  const DeletedSession({
    required this.id,
    required this.course,
    required this.session,
    required this.canRestore,
  });
  final int id;
  final Course course;
  final CourseSession session;
  final bool canRestore;
}

class CourseMetadata {
  const CourseMetadata({
    required this.name,
    required this.teachers,
    required this.credits,
    required this.selectionType,
    required this.assessment,
    required this.examNature,
    required this.deferredExam,
    required this.material,
  });

  factory CourseMetadata.fromCourse(Course course) => CourseMetadata(
    name: course.name,
    teachers: course.teachers,
    credits: course.credits,
    selectionType: course.selectionType,
    assessment: course.assessment,
    examNature: course.examNature,
    deferredExam: course.deferredExam,
    material: course.material,
  );

  final String name;
  final List<String> teachers;
  final String credits;
  final String selectionType;
  final String assessment;
  final String examNature;
  final String deferredExam;
  final String material;

  CourseMetadata copyWith({String? name}) => CourseMetadata(
    name: name ?? this.name,
    teachers: teachers,
    credits: credits,
    selectionType: selectionType,
    assessment: assessment,
    examNature: examNature,
    deferredExam: deferredExam,
    material: material,
  );

  Course applyTo(Course source, List<CourseSession> sessions) =>
      source.copyWith(
        name: name,
        teachers: teachers,
        credits: credits,
        selectionType: selectionType,
        assessment: assessment,
        examNature: examNature,
        deferredExam: deferredExam,
        material: material,
        sessions: sessions,
      );
}

class CourseCustomization {
  const CourseCustomization({
    required this.courseId,
    required this.metadata,
    required this.sessions,
    this.isDeleted = false,
    this.deletedSessions = const [],
  });

  factory CourseCustomization.fromCourse(Course course) => CourseCustomization(
    courseId: course.id,
    metadata: CourseMetadata.fromCourse(course),
    sessions: course.sessions,
  );

  factory CourseCustomization.deleted(Course course) => CourseCustomization(
    courseId: course.id,
    metadata: CourseMetadata.fromCourse(course),
    sessions: course.sessions,
    isDeleted: true,
  );

  final int courseId;
  final CourseMetadata metadata;
  final List<CourseSession> sessions;
  final bool isDeleted;
  final List<CourseSession> deletedSessions;
}

class ScheduledCourse {
  const ScheduledCourse({required this.course, required this.session});

  final Course course;
  final CourseSession session;
}

class DateRange {
  const DateRange({required this.start, required this.end});

  final DateTime start;
  final DateTime end;
}

class Semester {
  const Semester({
    required this.id,
    required this.displayName,
    required this.termStartDate,
    required this.courses,
    this.weekCount = 0,
  });

  final int id;
  final String displayName;
  final DateTime? termStartDate;
  final List<Course> courses;
  final int weekCount;

  int get lastScheduledWeek {
    var maxWeek = 1;
    for (final course in courses) {
      for (final session in course.sessions) {
        if (session.week > maxWeek) maxWeek = session.week;
      }
    }
    return maxWeek;
  }

  int get maxWeek =>
      weekCount > lastScheduledWeek ? weekCount : lastScheduledWeek;

  List<Course> get coursesWithoutFixedSchedule =>
      courses.where((course) => !course.hasFixedSchedule).toList();

  Semester copyWith({
    int? id,
    String? displayName,
    DateTime? termStartDate,
    List<Course>? courses,
    int? weekCount,
  }) => Semester(
    id: id ?? this.id,
    displayName: displayName ?? this.displayName,
    termStartDate: termStartDate ?? this.termStartDate,
    courses: courses ?? this.courses,
    weekCount: weekCount ?? this.weekCount,
  );

  List<ScheduledCourse> scheduledCoursesForWeek(int week) {
    final scheduled = <ScheduledCourse>[];
    for (final course in courses) {
      for (final session in course.sessions) {
        if (session.occursInWeek(week)) {
          scheduled.add(ScheduledCourse(course: course, session: session));
        }
      }
    }
    scheduled.sort((a, b) {
      final weekdayCompare = a.session.weekday.compareTo(b.session.weekday);
      if (weekdayCompare != 0) return weekdayCompare;
      final timeCompare = a.session.startSection.compareTo(
        b.session.startSection,
      );
      if (timeCompare != 0) return timeCompare;
      return a.course.name.compareTo(b.course.name);
    });
    return scheduled;
  }

  DateRange? dateRangeForWeek(int week) {
    final startDate = termStartDate;
    if (startDate == null) return null;
    final start = DateTime(
      startDate.year,
      startDate.month,
      startDate.day,
    ).add(Duration(days: (week - 1) * 7));
    return DateRange(start: start, end: start.add(const Duration(days: 6)));
  }

  bool containsDate(DateTime date) {
    final firstWeek = dateRangeForWeek(1);
    final lastWeek = dateRangeForWeek(maxWeek);
    if (firstWeek == null || lastWeek == null) return false;
    final normalized = _dateOnly(date);
    return !normalized.isBefore(firstWeek.start) &&
        !normalized.isAfter(lastWeek.end);
  }

  int weekForDate(DateTime date) {
    final firstWeek = dateRangeForWeek(1);
    final lastWeek = dateRangeForWeek(maxWeek);
    if (firstWeek == null || lastWeek == null) return 1;
    final normalized = _dateOnly(date);
    if (normalized.isBefore(firstWeek.start)) return 1;
    if (normalized.isAfter(lastWeek.end)) return maxWeek;
    return normalized.difference(firstWeek.start).inDays ~/ 7 + 1;
  }
}

DateTime _dateOnly(DateTime date) => DateTime(date.year, date.month, date.day);
