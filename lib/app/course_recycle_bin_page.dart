import 'package:flutter/material.dart';

import '../models/schedule_models.dart';
import '../services/timetable_repository.dart';

class CourseRecycleBinPage extends StatefulWidget {
  const CourseRecycleBinPage({
    super.key,
    required this.semester,
    required this.repository,
    required this.onChanged,
  });

  final Semester semester;
  final TimetableRepository repository;
  final VoidCallback onChanged;

  @override
  State<CourseRecycleBinPage> createState() => _CourseRecycleBinPageState();
}

class _CourseRecycleBinPageState extends State<CourseRecycleBinPage> {
  late Future<(List<DeletedCourse>, List<DeletedSession>)> _entries = _load();
  bool _busy = false;

  Future<(List<DeletedCourse>, List<DeletedSession>)> _load() async => (
    await widget.repository.loadDeletedCourses(widget.semester.id),
    await widget.repository.loadDeletedSessions(widget.semester.id),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('回收站'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: _busy
              ? const LinearProgressIndicator()
              : const SizedBox(height: 4),
        ),
      ),
      body: FutureBuilder<(List<DeletedCourse>, List<DeletedSession>)>(
        future: _entries,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: TextButton(
                onPressed: () => setState(() {
                  _entries = _load();
                }),
                child: const Text('加载失败，点击重试'),
              ),
            );
          }
          final entries = snapshot.data?.$1 ?? const <DeletedCourse>[];
          final sessions = snapshot.data?.$2 ?? const <DeletedSession>[];
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 800),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    widget.semester.displayName,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  const Text('恢复课程会保留删除前已保存的课程信息和上课安排。教务导入课程不支持彻底删除。'),
                  const SizedBox(height: 16),
                  if (entries.isEmpty && sessions.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 48),
                      child: Center(child: Text('回收站为空')),
                    ),
                  for (final entry in entries) _buildEntry(entry),
                  for (final entry in sessions) _buildSession(entry),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSession(DeletedSession entry) {
    final session = entry.session;
    return Card(
      key: ValueKey('deleted-session-${entry.id}'),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              entry.course.name,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text('已删除节次 · ${entry.course.isManual ? '手动添加课程' : '教务导入课程'}'),
            Text(
              '第${session.week}周 ${session.weekdayText} ${session.periodName}',
            ),
            if (session.location.isNotEmpty) Text('地点：${session.location}'),
            if (!entry.canRestore)
              const Text('所属课程已删除或来源中缺失，请先恢复课程或重新导入包含该课程的课表。'),
            const SizedBox(height: 8),
            FilledButton.tonalIcon(
              key: ValueKey('restore-session-${entry.id}'),
              onPressed: _busy || !entry.canRestore
                  ? null
                  : () => _run(
                      () => widget.repository.restoreSession(
                        semesterId: widget.semester.id,
                        sessionId: entry.id,
                      ),
                      '节次已恢复',
                    ),
              icon: const Icon(Icons.restore),
              label: const Text('恢复节次'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEntry(DeletedCourse entry) {
    final course = entry.course;
    return Card(
      key: ValueKey('deleted-course-${course.id}'),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(course.name, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(course.isManual ? '手动添加课程' : '教务导入课程'),
            if (!course.isManual)
              Text('课程号：${course.courseCode} · 课程序号：${course.sequence}'),
            if (!entry.canRestore)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  '来源中缺失：该课程已不在最新教务导入结果中。请重新导入包含该课程的课表后再恢复；本地修改仍会保留。',
                ),
              ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  key: ValueKey('restore-course-${course.id}'),
                  onPressed: _busy || !entry.canRestore
                      ? null
                      : () => _run(
                          () => widget.repository.restoreCourse(
                            semesterId: widget.semester.id,
                            courseId: course.id,
                          ),
                          '课程已恢复',
                        ),
                  icon: const Icon(Icons.restore),
                  label: const Text('恢复'),
                ),
                if (course.isManual)
                  TextButton.icon(
                    key: ValueKey('purge-course-${course.id}'),
                    onPressed: _busy ? null : () => _confirmDelete(course),
                    icon: const Icon(Icons.delete_forever_outlined),
                    label: const Text('彻底删除'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(Course course) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('彻底删除课程'),
        content: Text('确定彻底删除“${course.name}”吗？课程信息和全部上课安排将永久删除，无法恢复。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('彻底删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _busy) return;
    await _run(
      () => widget.repository.permanentlyDeleteManualCourse(
        semesterId: widget.semester.id,
        courseId: course.id,
      ),
      '课程已彻底删除',
    );
  }

  Future<void> _run(Future<void> Function() operation, String notice) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await operation();
      widget.onChanged();
      if (!mounted) return;
      setState(() {
        _entries = _load();
      });
      await _entries;
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(notice)));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error is StateError ? error.message : '操作失败，请重试'),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}
