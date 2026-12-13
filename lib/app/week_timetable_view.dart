import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/scheduler.dart';

import '../models/schedule_models.dart';
import 'timetable_grid.dart';

class WeekTimetableController {
  void Function(int)? _jump;
  int? _pendingWeek;

  void jumpToWeek(int week) {
    assert(week > 0);
    final jump = _jump;
    if (jump == null) {
      _pendingWeek = week;
    } else {
      jump(week);
    }
  }

  int? _attach(void Function(int) jump) {
    assert(_jump == null, 'A week controller can control only one timetable.');
    _jump = jump;
    final pending = _pendingWeek;
    _pendingWeek = null;
    return pending;
  }

  void _detach(void Function(int) jump) {
    if (_jump == jump) _jump = null;
  }
}

class WeekTimetableView extends StatefulWidget {
  const WeekTimetableView({
    super.key,
    required this.semester,
    required this.controller,
    required this.compact,
    required this.onWeekChanged,
    required this.onCourseTap,
    this.initialWeek = 1,
    this.today,
    this.onEmptyCellTap,
    this.embedded = false,
  }) : assert(initialWeek > 0);

  final Semester semester;
  final WeekTimetableController controller;
  final bool compact;
  final int initialWeek;
  final ValueChanged<int> onWeekChanged;
  final void Function(Course course, CourseSession? session) onCourseTap;
  final ValueChanged<TimetableCellSelection>? onEmptyCellTap;
  final DateTime? today;
  final bool embedded;

  @override
  State<WeekTimetableView> createState() => _WeekTimetableViewState();
}

class _WeekTimetableViewState extends State<WeekTimetableView> {
  final _vertical = ScrollController();
  ScrollController? _horizontal;
  double? _weekExtent;
  double? _viewportWidth;
  int? _maxWeek;
  int? _requestedWeek;
  double? _pendingOffset;
  bool _positionUpdateScheduled = false;
  bool _reportScheduled = false;
  late int _reportedWeek;

  @override
  void initState() {
    super.initState();
    _requestedWeek =
        widget.controller._attach(_jumpToWeek) ?? widget.initialWeek;
    _reportedWeek = widget.initialWeek.clamp(1, widget.semester.maxWeek);
  }

  @override
  void didUpdateWidget(covariant WeekTimetableView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      oldWidget.controller._detach(_jumpToWeek);
      final pending = widget.controller._attach(_jumpToWeek);
      if (pending != null) _requestedWeek = pending;
    }
    if (widget.semester.id != oldWidget.semester.id) {
      _requestedWeek = widget.initialWeek;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _vertical.hasClients) _vertical.jumpTo(0);
      });
    }
  }

  @override
  void dispose() {
    widget.controller._detach(_jumpToWeek);
    _horizontal?.dispose();
    _vertical.dispose();
    super.dispose();
  }

  void _jumpToWeek(int week) {
    final horizontal = _horizontal;
    if (horizontal == null || !horizontal.hasClients || _weekExtent == null) {
      _requestedWeek = week;
      return;
    }
    final offset = (week.clamp(1, widget.semester.maxWeek) - 1) * _weekExtent!;
    if (_positionUpdateScheduled) {
      _pendingOffset = offset;
    } else {
      horizontal.jumpTo(offset.clamp(0.0, horizontal.position.maxScrollExtent));
      _reportWeek();
    }
  }

  void _reportWeek() {
    final horizontal = _horizontal;
    if (!mounted ||
        horizontal == null ||
        !horizontal.hasClients ||
        _positionUpdateScheduled) {
      return;
    }
    // Dimension corrections may notify during layout; report after that frame.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      if (!_reportScheduled) {
        _reportScheduled = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _reportScheduled = false;
          _reportWeek();
        });
      }
      return;
    }
    final week =
        ((horizontal.offset + _viewportWidth! / 2) / _weekExtent!).floor() + 1;
    final boundedWeek = week.clamp(1, widget.semester.maxWeek);
    if (_reportedWeek != boundedWeek) {
      _reportedWeek = boundedWeek;
      widget.onWeekChanged(boundedWeek);
    }
  }

  void _updateDimensions(TimetableGridLayout layout, double viewportWidth) {
    final horizontal = _horizontal;
    if (horizontal == null) {
      final initial = (_requestedWeek ?? widget.initialWeek).clamp(
        1,
        widget.semester.maxWeek,
      );
      _horizontal = ScrollController(
        initialScrollOffset: (initial - 1) * layout.daysWidth,
      )..addListener(_reportWeek);
    }
    final changed =
        _weekExtent != layout.daysWidth ||
        _viewportWidth != viewportWidth ||
        _maxWeek != widget.semester.maxWeek;
    if (changed || _requestedWeek != null) {
      final oldOffset =
          _pendingOffset ??
          (horizontal?.hasClients == true ? horizontal!.offset : 0.0);
      final logicalPosition = _requestedWeek != null
          ? (_requestedWeek!.clamp(1, widget.semester.maxWeek) - 1).toDouble()
          : oldOffset / (_weekExtent ?? layout.daysWidth);
      final maxOffset =
          widget.semester.maxWeek * layout.daysWidth - viewportWidth;
      _pendingOffset = (logicalPosition * layout.daysWidth).clamp(
        0.0,
        maxOffset,
      );
      _requestedWeek = null;
      _weekExtent = layout.daysWidth;
      _viewportWidth = viewportWidth;
      _maxWeek = widget.semester.maxWeek;
      if (!_positionUpdateScheduled) {
        _positionUpdateScheduled = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final target = _pendingOffset!;
          _pendingOffset = null;
          final scroll = _horizontal!;
          if (scroll.hasClients) {
            scroll.jumpTo(target.clamp(0.0, scroll.position.maxScrollExtent));
          }
          _positionUpdateScheduled = false;
          _reportWeek();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final layout = TimetableGridLayout(
          viewportWidth: constraints.maxWidth,
          compact: widget.compact,
          dated: widget.semester.termStartDate != null,
        );
        final daysViewportWidth =
            constraints.maxWidth - layout.padding * 2 - layout.leftWidth;
        _updateDimensions(layout, daysViewportWidth);
        final behavior = ScrollConfiguration.of(context);
        Widget strip = ScrollConfiguration(
          behavior: behavior.copyWith(
            dragDevices: {...behavior.dragDevices, PointerDeviceKind.mouse},
            scrollbars: false,
          ),
          child: ListView.builder(
            key: const ValueKey('week-timetable-scroll'),
            controller: _horizontal,
            primary: false,
            scrollDirection: Axis.horizontal,
            physics: const ClampingScrollPhysics(),
            itemExtent: layout.daysWidth,
            itemCount: widget.semester.maxWeek,
            scrollCacheExtent: const ScrollCacheExtent.pixels(0),
            addAutomaticKeepAlives: false,
            padding: EdgeInsets.zero,
            itemBuilder: (context, index) {
              final week = index + 1;
              return TimetableWeekBody(
                key: ValueKey('timetable-week-$week'),
                layout: layout,
                scheduled: widget.semester.scheduledCoursesForWeek(week),
                selectedWeek: week,
                weekDateRange: widget.semester.dateRangeForWeek(week),
                today: widget.today,
                onCourseTap: widget.onCourseTap,
                onEmptyCellTap: widget.onEmptyCellTap,
              );
            },
          ),
        );
        if (!layout.denseMobile) {
          strip = Scrollbar(
            controller: _horizontal,
            notificationPredicate: (event) =>
                event.metrics.axis == Axis.horizontal,
            child: strip,
          );
        }
        final scheme = Theme.of(context).colorScheme;
        // Only the day cells scroll horizontally. All weeks share this frame
        // and section column, so the Sunday/Monday boundary is a normal grid line.
        strip = Padding(
          padding: EdgeInsets.all(layout.padding),
          child: SizedBox(
            key: const ValueKey('timetable-canvas'),
            height: layout.tableHeight,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.surface,
                border: Border.all(color: scheme.outlineVariant),
                borderRadius: BorderRadius.circular(8),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TimetableSectionColumn(
                      key: const ValueKey('timetable-section-column'),
                      layout: layout,
                    ),
                    Expanded(child: strip),
                  ],
                ),
              ),
            ),
          ),
        );
        if (widget.embedded) return strip;
        return Scrollbar(
          controller: _vertical,
          notificationPredicate: (event) => event.metrics.axis == Axis.vertical,
          child: SingleChildScrollView(
            key: const ValueKey('week-timetable-vertical-scroll'),
            controller: _vertical,
            child: strip,
          ),
        );
      },
    );
  }
}
