import 'package:lzu_timetable/models/schedule_models.dart';

Course recycleTestCourse({
  String code = 'TEST',
  String sequence = '001',
  String name = '测试课程',
  CourseOrigin origin = CourseOrigin.imported,
}) => Course(
  origin: origin,
  courseCode: origin == CourseOrigin.manual ? null : code,
  sequence: origin == CourseOrigin.manual ? null : sequence,
  name: name,
  teachers: const ['教师一', '教师二'],
  credits: '2',
  selectionType: '必修',
  assessment: '考试',
  examNature: '正常',
  deferredExam: '否',
  material: '教材',
  courseDetailLink: null,
  teachingRecordLink: null,
  processScoreLink: null,
  sessions: const [
    CourseSession(
      week: 1,
      weekday: 1,
      startSection: 0,
      endSection: 1,
      location: '教室',
    ),
    CourseSession(
      week: 2,
      weekday: 1,
      startSection: 0,
      endSection: 1,
      location: '教室',
    ),
  ],
);
