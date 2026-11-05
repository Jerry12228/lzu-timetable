-- Frozen version 1 schema and representative pre-upgrade data.
PRAGMA foreign_keys = ON;
CREATE TABLE schedules (
  id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  display_name TEXT NOT NULL UNIQUE,
  first_monday TEXT NOT NULL,
  configured_week_count INTEGER NOT NULL,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  CHECK (configured_week_count > 0)
);
CREATE TABLE courses (
  id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  schedule_id INTEGER NOT NULL REFERENCES schedules(id) ON DELETE CASCADE,
  origin INTEGER NOT NULL,
  import_key TEXT,
  course_code TEXT,
  sequence TEXT,
  source_present INTEGER NOT NULL DEFAULT 1 CHECK (source_present IN (0, 1)),
  course_detail_link TEXT,
  teaching_record_link TEXT,
  process_score_link TEXT,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  CHECK (origin IN (0, 1)),
  CHECK (origin = 1 OR (import_key IS NOT NULL AND course_code <> '' AND sequence <> '')),
  UNIQUE (schedule_id, import_key)
);
CREATE TABLE course_versions (
  id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  course_id INTEGER NOT NULL REFERENCES courses(id) ON DELETE CASCADE,
  kind INTEGER NOT NULL,
  is_deleted INTEGER NOT NULL DEFAULT 0 CHECK (is_deleted IN (0, 1)),
  name TEXT NOT NULL,
  credits TEXT NOT NULL DEFAULT '',
  selection_type TEXT NOT NULL DEFAULT '',
  assessment TEXT NOT NULL DEFAULT '',
  exam_nature TEXT NOT NULL DEFAULT '',
  deferred_exam TEXT NOT NULL DEFAULT '',
  material TEXT NOT NULL DEFAULT '',
  updated_at INTEGER NOT NULL,
  CHECK (kind IN (0, 1)),
  UNIQUE (course_id, kind)
);
CREATE TABLE course_teachers (
  version_id INTEGER NOT NULL REFERENCES course_versions(id) ON DELETE CASCADE,
  position INTEGER NOT NULL,
  name TEXT NOT NULL,
  PRIMARY KEY (version_id, position)
);
CREATE TABLE course_meetings (
  id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  version_id INTEGER NOT NULL REFERENCES course_versions(id) ON DELETE CASCADE,
  position INTEGER NOT NULL,
  weekday INTEGER NOT NULL,
  start_section INTEGER NOT NULL,
  end_section INTEGER NOT NULL,
  location TEXT NOT NULL DEFAULT '',
  CHECK (weekday BETWEEN 1 AND 7),
  CHECK (start_section BETWEEN 0 AND 13),
  CHECK (end_section BETWEEN start_section AND 13),
  UNIQUE (version_id, position)
);
CREATE TABLE meeting_weeks (
  meeting_id INTEGER NOT NULL REFERENCES course_meetings(id) ON DELETE CASCADE,
  week INTEGER NOT NULL,
  CHECK (week > 0),
  PRIMARY KEY (meeting_id, week)
);
CREATE VIEW effective_course_versions AS
SELECT c.id AS course_id, c.schedule_id AS schedule_id, c.origin AS origin,
  COALESCE(local_version.id, base_version.id) AS effective_version_id
FROM courses c
INNER JOIN course_versions base_version ON base_version.course_id = c.id AND base_version.kind = 0
LEFT JOIN course_versions local_version ON local_version.course_id = c.id AND local_version.kind = 1
WHERE (c.origin = 1 OR c.source_present = 1) AND COALESCE(local_version.is_deleted, 0) = 0;
CREATE INDEX course_schedule_idx ON courses(schedule_id, origin, source_present);
CREATE INDEX teacher_name_idx ON course_teachers(name);
CREATE INDEX meeting_time_idx ON course_meetings(weekday, start_section, end_section);
CREATE INDEX meeting_week_idx ON meeting_weeks(week, meeting_id);

INSERT INTO schedules VALUES (1, '升级前的课表', '2026-02-23', 24, 1000, 2000);
INSERT INTO schedules VALUES (2, '其他课表', '2026-08-24', 20, 1000, 2000);
INSERT INTO courses (id, schedule_id, origin, import_key, course_code, sequence, source_present, created_at, updated_at) VALUES
  (1, 1, 0, 'A::001', 'A', '001', 1, 1000, 2000),
  (2, 1, 0, 'B::001', 'B', '001', 1, 1000, 2000),
  (3, 1, 1, NULL, NULL, NULL, 1, 1000, 2000),
  (4, 1, 0, 'C::001', 'C', '001', 0, 1000, 2000),
  (5, 1, 1, NULL, NULL, NULL, 1, 1000, 2000),
  (6, 2, 0, 'B::001', 'B', '001', 1, 1000, 2000);
INSERT INTO course_versions (id, course_id, kind, is_deleted, name, credits, material, updated_at) VALUES
  (11, 1, 0, 0, '导入原名称', '2', '原教材', 2000),
  (12, 1, 1, 0, '已修改的课程', '3', '本地教材', 2000),
  (21, 2, 0, 0, '删除课程原名称', '2', '', 2000),
  (22, 2, 1, 1, '删除前修改的名称', '4', '本地教材', 2000),
  (31, 3, 0, 0, '现有手动课程', '', '', 2000),
  (41, 4, 0, 0, '已缺失来源', '2', '', 2000),
  (42, 4, 1, 1, '缺失课程的本地修改', '5', '', 2000),
  (51, 5, 0, 0, '无时间手动课程', '', '', 2000),
  (61, 6, 0, 0, '其他课表课程', '2', '', 2000),
  (62, 6, 1, 1, '其他课表已删除课程', '2', '', 2000);
INSERT INTO course_teachers VALUES (12, 0, '本地教师'), (22, 0, '删除前教师'), (31, 0, '手动教师');
INSERT INTO course_meetings VALUES
  (1, 11, 0, 1, 0, 1, '原教室'),
  (2, 12, 0, 2, 2, 3, '本地教室'),
  (3, 22, 0, 3, 6, 7, '删除前教室'),
  (4, 31, 0, 7, 12, 13, '手动教室');
INSERT INTO meeting_weeks VALUES (1, 1), (2, 3), (2, 5), (3, 2), (3, 18), (4, 20);
PRAGMA user_version = 1;
