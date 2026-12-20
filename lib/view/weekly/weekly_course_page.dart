import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:schedu/bloc/exam/exam_bloc.dart';
import 'package:schedu/bloc/exam/exam_state.dart';
import 'package:schedu/bloc/weekly_course/weekly_course_bloc.dart';
import 'package:schedu/bloc/weekly_course/weekly_course_event.dart';
import 'package:schedu/bloc/weekly_course/weekly_course_state.dart';
import 'package:schedu/model/app_settings.dart';
import 'package:schedu/model/course.dart';
import 'package:schedu/model/exam.dart';
import 'package:schedu/service/course_conflict_utils.dart';
import 'package:schedu/service/exam_schedule_utils.dart';
import 'package:schedu/model/section_time.dart';
import 'package:schedu/style/colors.dart';
import 'package:schedu/view/exam/exam_detail_bottom_sheet.dart';
import 'package:schedu/view/route_names.dart';
import 'package:schedu/view/widget/course_detail_bottom_sheet.dart';
import 'package:schedu/view/weekly/weekly_schedule_utils.dart';

class WeeklyCoursePage extends StatefulWidget {
  const WeeklyCoursePage({super.key});

  @override
  State<StatefulWidget> createState() => _WeeklyCoursePageState();
}

/// 周课程视图页面
class _WeeklyCoursePageState extends State<WeeklyCoursePage>
    with WidgetsBindingObserver {
  PageController? _pageController;
  int _lastTotalWeeks = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final state = context.read<WeeklyCourseBloc>().state;
    if (state is WeeklyCourseLoaded) {
      _lastTotalWeeks = math.max(1, state.settings.totalWeeks);
      _pageController = PageController(
        initialPage: (state.currentWeek - 1).clamp(0, _lastTotalWeeks - 1),
      );
    } else {
      _pageController = PageController();
    }
  }

  @override
  void dispose() {
    _pageController?.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed && mounted) {
      // 应用恢复时刷新当前周课程
      context.read<WeeklyCourseBloc>().add(const RefreshWeeklyCourses());
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<WeeklyCourseBloc, WeeklyCourseState>(
      listenWhen: (previous, current) {
        if (current is! WeeklyCourseLoaded) return false;
        if (previous is! WeeklyCourseLoaded) return true;
        return previous.currentWeek != current.currentWeek ||
            previous.settings.totalWeeks != current.settings.totalWeeks;
      },
      listener: (context, state) {
        if (state is WeeklyCourseLoaded) {
          final safeTotalWeeks = math.max(1, state.settings.totalWeeks);
          if (_pageController == null || _lastTotalWeeks != safeTotalWeeks) {
            _lastTotalWeeks = safeTotalWeeks;
            _pageController?.dispose();
            _pageController = PageController(
              initialPage: (state.currentWeek - 1).clamp(0, safeTotalWeeks - 1),
            );
          } else {
            final targetPage = (state.currentWeek - 1).clamp(0, safeTotalWeeks - 1);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && _pageController?.hasClients == true) {
                if (_pageController!.page?.round() != targetPage) {
                  _pageController!.jumpToPage(targetPage);
                }
              }
            });
          }
        }
      },
      builder: (context, state) {
        if (state is WeeklyCourseLoading) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        } else if (state is WeeklyCourseError) {
          return Scaffold(
            appBar: AppBar(
              title: const Text('周课程表'),
            ),
            body: _buildErrorState(context, state.message),
          );
        } else if (state is! WeeklyCourseLoaded) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final safeTotalWeeks = math.max(1, state.settings.totalWeeks);

        return Scaffold(
          appBar: AppBar(
            title: const Text('周课程表'),
            backgroundColor: Theme.of(context).colorScheme.surface,
            foregroundColor: Theme.of(context).colorScheme.onSurface,
            elevation: 0,
            actions: [
              IconButton(
                onPressed: state.currentWeek > 1
                    ? () => _pageController?.previousPage(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeInOut,
                        )
                    : null,
                icon: const Icon(Icons.chevron_left),
                tooltip: '上一周',
              ),
              IconButton(
                onPressed: state.currentWeek < safeTotalWeeks
                    ? () => _pageController?.nextPage(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeInOut,
                        )
                    : null,
                icon: const Icon(Icons.chevron_right),
                tooltip: '下一周',
              ),
            ],
          ),
          body: Column(
            children: [
              // 周次显示
              GestureDetector(
                onTap: () => _showWeekSelector(
                    context,
                    currentWeek: state.currentWeek,
                    totalWeeks: safeTotalWeeks,
                    startSemesterDate: state.settings.startSemester > 0
                        ? DateTime.fromMillisecondsSinceEpoch(state.settings.startSemester)
                        : null,
                ),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    border: Border(
                      bottom: BorderSide(
                        color: Theme.of(context).colorScheme.outline,
                        width: 0.5,
                      ),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        state.isHoliday
                            ? '假期中'
                            : '第 ${state.currentWeek} 周 ${_getWeekDateRange(state.weekStart)}',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: Theme.of(context).colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        Icons.arrow_drop_down,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ],
                  ),
                ),
              ),
              // 周视图主体
              Expanded(
                child: PageView.builder(
                  key: ValueKey(safeTotalWeeks),
                  controller: _pageController,
                  itemCount: safeTotalWeeks,
                  onPageChanged: (index) {
                    final targetWeek = index + 1;
                    if (targetWeek != state.currentWeek) {
                      context.read<WeeklyCourseBloc>().add(JumpToWeek(targetWeek));
                    }
                  },
                  itemBuilder: (context, index) {
                    if (state.settings.totalWeeks <= 0) {
                      return _buildInvalidTotalWeeksState(context);
                    }

                    final week = index + 1;
                    final weekData = state.weekCache[week];
                    
                    if (weekData == null || !weekData.isReady || state.loadingWeeks.contains(week)) {
                      return const Center(child: CircularProgressIndicator());
                    }

                    if (weekData.isHoliday) {
                      return _buildHolidayState(context);
                    }
                    final hasCourses = weekData.coursesByDay
                        .any((dayCourses) => dayCourses.isNotEmpty);
                    if (!hasCourses) {
                      return _buildEmptyState(context);
                    }
                    return _buildWeeklySchedule(
                      context,
                      weekData.coursesByDay,
                      state.settings,
                      weekData.weekStart,
                      currentWeek: week,
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// 根据课程与当前设置构建整个周视图
  Widget _buildWeeklySchedule(BuildContext context, List<List<Course>> coursesByDay, AppSettings settings, DateTime weekStart, {required int currentWeek}) {
    final displayDays = WeeklyScheduleUtils.getDisplayWeekdays(settings.showWeekend);
    final dayCount = displayDays.length;

    const sectionColumnWidth = 48.0;
    const minDayColumnWidth = 68.0;
    const sectionCellHeight = 64.0;
    const breakCellHeight = 24.0;
    const headerHeight = 56.0;

    return BlocBuilder<ExamBloc, ExamState>(
      builder: (context, examState) {
        final weekExams = ExamScheduleUtils.weekExams(
          examState.exams,
          weekStart,
        );
        return LayoutBuilder(
          builder: (context, constraints) {
            final screenWidth = constraints.maxWidth.isFinite
                ? constraints.maxWidth
                : MediaQuery.of(context).size.width;
            // 计算可用宽度并确定每日列宽度
            final availableWidth = math.max(screenWidth - sectionColumnWidth, 0.0);
            final dayColumnWidth = dayCount > 0 ? availableWidth / dayCount : minDayColumnWidth;

            final scheduleColumn = Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildTableHeader(
                  context,
                  displayDays,
                  weekStart,
                  sectionColumnWidth,
                  dayColumnWidth,
                  headerHeight,
                  exams: weekExams,
                  settings: settings,
                ),
                _buildTableContent(context, coursesByDay, dayCount, settings, sectionColumnWidth, dayColumnWidth, sectionCellHeight, breakCellHeight, currentWeek: currentWeek),
              ],
            );

            final verticalScroll = SingleChildScrollView(child: scheduleColumn);

            return Container(
              width: double.infinity,
              child: verticalScroll,
            );
          },
        );
      },
    );
  }

  /// 构建表头（节次列 + 每日列，显示星期与日期）
  Widget _buildTableHeader(
    BuildContext context,
    List<String> weekdays,
    DateTime weekStart,
    double sectionWidth,
    double dayWidth,
    double headerHeight, {
    List<Exam> exams = const [],
    AppSettings? settings,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border(
          bottom: BorderSide(
            color: Theme.of(context).colorScheme.outline,
            width: 1,
          ),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: sectionWidth,
            height: headerHeight,
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
            decoration: BoxDecoration(
              border: Border(
                right: BorderSide(
                  color: Theme.of(context).colorScheme.outline,
                  width: 0.5,
                ),
              ),
            ),
            child: const Center(
              child: Text(
                '节次',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ),
          ...weekdays.asMap().entries.map((entry) {
            final index = entry.key;
            final weekday = entry.value;
            final date = weekStart.add(Duration(days: index));
            final isToday = WeeklyScheduleUtils.isSameDay(date, DateTime.now());
            final dayExams = ExamScheduleUtils.examsOnDate(exams, date);

            final theme = Theme.of(context);
            final scheme = theme.colorScheme;
            final examCount = dayExams.length;

            final headerContent = Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      weekday,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: isToday ? scheme.primary : scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      '${date.month}/${date.day}',
                      style: TextStyle(
                        fontSize: 10,
                        color: isToday
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    if (examCount > 0) ...[
                      const SizedBox(height: 2),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.primary,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          examCount > 1 ? '考$examCount' : '考',
                          style: TextStyle(
                            fontSize: 8,
                            height: 1.1,
                            fontWeight: FontWeight.w700,
                            color: scheme.onPrimary,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );

            return Container(
              width: dayWidth,
              height: headerHeight,
              padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 2),
              decoration: BoxDecoration(
                border: Border(
                  right: BorderSide(
                    color: theme.colorScheme.outline,
                    width: 0.5,
                  ),
                ),
              ),
              child: dayExams.isEmpty
                  ? headerContent
                  : InkWell(
                      borderRadius: BorderRadius.circular(4),
                      onTap: () => showExamDaySheet(
                        context: context,
                        exams: dayExams,
                        settings: settings ?? AppSettings(),
                        onEdit: (exam) => Navigator.pushNamed(
                          context,
                          RouteNames.EXAM_EDITING,
                          arguments: exam,
                        ),
                      ),
                      child: headerContent,
                    ),
            );
          }),
        ],
      ),
    );
  }

  /// 构建表格内容区域
  Widget _buildTableContent(BuildContext context, List<List<Course>> coursesByDay, int dayCount, AppSettings settings, double sectionWidth, double dayWidth, double sectionHeight, double breakHeight, {required int currentWeek}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionColumn(context, settings, sectionWidth, sectionHeight, breakHeight),
        ...List.generate(dayCount, (index) {
          return _buildDayColumn(context, index + 1, coursesByDay[index], settings, dayWidth, sectionHeight, breakHeight, currentWeek: currentWeek);
        }),
      ],
    );
  }

  /// 构建节次列
  Widget _buildSectionColumn(BuildContext context, AppSettings settings, double sectionWidth, double sectionHeight, double breakHeight) {
    final List<Widget> children = [];
    for (int section = 1; section <= settings.totalDailySections; section++) {
      if (WeeklyScheduleUtils.shouldShowBreakRow(section, settings.morningSections, settings.afternoonSections)) {
        final breakName = WeeklyScheduleUtils.getBreakRowName(section, settings.morningSections, settings.afternoonSections);
        children.add(_buildSectionBreakCell(context, breakName, sectionWidth, breakHeight));
      }
      children.add(_buildSectionNumberCell(context, section, settings.sectionTimes, sectionWidth, sectionHeight));
    }
    return Column(children: children);
  }

  /// 构建单日列
  Widget _buildDayColumn(BuildContext context, int day, List<Course> courses, AppSettings settings, double dayWidth, double sectionHeight, double breakHeight, {required int currentWeek}) {
    final sectionToCourses = CourseConflictUtils.buildSectionToCoursesMap(
      courses,
      maxSection: settings.totalDailySections,
    );
    final sectionToResolvedSlots = <int, _ResolvedSectionSlot>{
      for (var section = 1; section <= settings.totalDailySections; section++)
        section: _resolveSectionSlot(sectionToCourses[section] ?? const <Course>[], currentWeek),
    };
    final List<Widget> children = [];
    int section = 1;
    while (section <= settings.totalDailySections) {
      if (WeeklyScheduleUtils.shouldShowBreakRow(section, settings.morningSections, settings.afternoonSections)) {
        children.add(_buildDayBreakCell(context, dayWidth, breakHeight));
      }

      final resolvedSlot = sectionToResolvedSlots[section]!;
      if (resolvedSlot.isEmpty) {
        children.add(_buildEmptyDayCell(context, dayWidth, sectionHeight));
        section++;
        continue;
      }

      if (resolvedSlot.isConflict) {
        children.add(Container(
          height: sectionHeight,
          width: dayWidth,
          decoration: _buildDayCellBorder(context),
          padding: const EdgeInsets.all(2),
          child: GestureDetector(
            onTap: () => _showConflictCoursesForSlot(
              context,
              day: day,
              section: section,
              courses: resolvedSlot.courses,
              settings: settings,
            ),
            child: _buildConflictCell(
              context,
              resolvedSlot.courses.length,
              isCurrentWeekConflict: resolvedSlot.hasCurrentWeekCourse,
            ),
          ),
        ));
        section++;
        continue;
      }

      final course = resolvedSlot.courses.first;
      int span = 1;
      int nextSection = section + 1;
      double height = sectionHeight;
      while (nextSection <= settings.totalDailySections) {
        final nextResolvedSlot = sectionToResolvedSlots[nextSection]!;
        final shouldContinue =
            !nextResolvedSlot.isConflict &&
            !nextResolvedSlot.isEmpty &&
            _isSameCourse(nextResolvedSlot.courses.first, course);
        if (!shouldContinue) {
          break;
        }
        if (WeeklyScheduleUtils.shouldShowBreakRow(nextSection, settings.morningSections, settings.afternoonSections)) {
          height += breakHeight;
        }
        height += sectionHeight;
        span++;
        nextSection++;
      }

      children.add(Container(
        height: height,
        width: dayWidth,
        decoration: _buildDayCellBorder(context),
        padding: const EdgeInsets.all(2),
        child: GestureDetector(
          onTap: () => showCourseDetailBottomSheet(
            context: this.context,
            course: course,
            settings: settings,
            onEdited: () => this.context.read<WeeklyCourseBloc>().add(const RefreshWeeklyCourses()),
          ),
          child: _buildCourseCell(context, course, currentWeek: currentWeek),
        ),
      ));
      section += span;
    }
    return Column(children: children);
  }

  BoxDecoration _buildDayCellBorder(BuildContext context) {
    return BoxDecoration(
      border: Border(
        right: BorderSide(
          color: Theme.of(context).colorScheme.outline,
          width: 0.5,
        ),
        bottom: BorderSide(
          color: Theme.of(context).colorScheme.outline,
          width: 0.5,
        ),
      ),
    );
  }

  Widget _buildEmptyDayCell(BuildContext context, double width, double height) {
    return Container(
      height: height,
      width: width,
      decoration: _buildDayCellBorder(context),
    );
  }

  bool _isSameCourse(Course left, Course right) {
    return left == right;
  }

  _ResolvedSectionSlot _resolveSectionSlot(List<Course> rawSectionCourses, int currentWeek) {
    if (rawSectionCourses.isEmpty) {
      return const _ResolvedSectionSlot.empty();
    }

    final sortedCourses = CourseConflictUtils.sortCoursesForConflictList(rawSectionCourses);
    final currentWeekCourses = sortedCourses
        .where((course) => course.weeks.contains(currentWeek))
        .toList(growable: false);
    if (currentWeekCourses.length > 1) {
      return _ResolvedSectionSlot.conflict(
        courses: currentWeekCourses,
        hasCurrentWeekCourse: true,
      );
    }
    if (currentWeekCourses.length == 1) {
      return _ResolvedSectionSlot.single(
        currentWeekCourses.first,
        hasCurrentWeekCourse: true,
      );
    }

    final nonCurrentCourses = sortedCourses
        .where((course) => !course.weeks.contains(currentWeek))
        .toList(growable: false);
    if (nonCurrentCourses.isEmpty) {
      return const _ResolvedSectionSlot.empty();
    }

    final components = _buildWeekOverlapComponents(nonCurrentCourses);

    components.sort((left, right) {
      final leftHasCurrent = left.any((course) => course.weeks.contains(currentWeek));
      final rightHasCurrent = right.any((course) => course.weeks.contains(currentWeek));
      if (leftHasCurrent != rightHasCurrent) {
        return leftHasCurrent ? -1 : 1;
      }

      final leftConflict = left.length > 1;
      final rightConflict = right.length > 1;
      if (leftConflict != rightConflict) {
        return leftConflict ? -1 : 1;
      }

      if (left.length != right.length) {
        return right.length.compareTo(left.length);
      }

      return _compareCoursePriority(left.first, right.first);
    });

    final primaryGroup = components.first;
    final hasCurrentWeekCourse = false;
    if (primaryGroup.length > 1) {
      return _ResolvedSectionSlot.conflict(
        courses: primaryGroup,
        hasCurrentWeekCourse: hasCurrentWeekCourse,
      );
    }

    return _ResolvedSectionSlot.single(
      primaryGroup.first,
      hasCurrentWeekCourse: hasCurrentWeekCourse,
    );
  }

  List<List<Course>> _buildWeekOverlapComponents(List<Course> courses) {
    final components = <List<Course>>[];
    final visited = List<bool>.filled(courses.length, false);
    for (var i = 0; i < courses.length; i++) {
      if (visited[i]) {
        continue;
      }

      final queue = <int>[i];
      visited[i] = true;
      final component = <Course>[];
      while (queue.isNotEmpty) {
        final currentIndex = queue.removeLast();
        final currentCourse = courses[currentIndex];
        component.add(currentCourse);

        for (var nextIndex = 0; nextIndex < courses.length; nextIndex++) {
          if (visited[nextIndex]) {
            continue;
          }
          if (_coursesShareAnyWeek(currentCourse, courses[nextIndex])) {
            visited[nextIndex] = true;
            queue.add(nextIndex);
          }
        }
      }

      components.add(CourseConflictUtils.sortCoursesForConflictList(component));
    }
    return components;
  }

  bool _coursesShareAnyWeek(Course left, Course right) {
    if (left.weeks.isEmpty || right.weeks.isEmpty) {
      return false;
    }
    final rightWeekSet = right.weeks.toSet();
    for (final week in left.weeks) {
      if (rightWeekSet.contains(week)) {
        return true;
      }
    }
    return false;
  }

  int _compareCoursePriority(Course left, Course right) {
    final startCompare = CourseConflictUtils
        .courseStartSection(left)
        .compareTo(CourseConflictUtils.courseStartSection(right));
    if (startCompare != 0) {
      return startCompare;
    }
    final nameCompare = left.name.compareTo(right.name);
    if (nameCompare != 0) {
      return nameCompare;
    }
    final teacherCompare = left.teacher.compareTo(right.teacher);
    if (teacherCompare != 0) {
      return teacherCompare;
    }
    return left.position.compareTo(right.position);
  }

  Widget _buildConflictCell(
    BuildContext context,
    int count, {
    required bool isCurrentWeekConflict,
  }) {
    final baseColor = Theme.of(context).colorScheme.errorContainer;
    final backgroundColor = isCurrentWeekConflict
        ? baseColor
        : Color.alphaBlend(
            Theme.of(context).colorScheme.surface.withOpacity(0.75),
            baseColor,
          );
    final textColor = isCurrentWeekConflict
        ? Theme.of(context).colorScheme.onErrorContainer
        : Theme.of(context).colorScheme.onSurfaceVariant;

    return Container(
      width: double.infinity,
      height: double.infinity,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(6),
      ),
      alignment: Alignment.center,
      child: Text(
        '冲突($count)',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: textColor,
          fontWeight: FontWeight.w700,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  void _showConflictCoursesForSlot(
    BuildContext context, {
    required int day,
    required int section,
    required List<Course> courses,
    required AppSettings settings,
  }) {
    final sortedCourses = CourseConflictUtils.sortCoursesForConflictList(courses);
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      isScrollControlled: true,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '周${['一', '二', '三', '四', '五', '六', '日'][day - 1]} 第$section节 冲突(${sortedCourses.length})',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: sortedCourses.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final course = sortedCourses[index];
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          course.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${course.timeText} · ${course.position}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () {
                          Navigator.of(context).pop();
                          showCourseDetailBottomSheet(
                            context: this.context,
                            course: course,
                            settings: settings,
                            onEdited: () =>
                                this.context.read<WeeklyCourseBloc>().add(const RefreshWeeklyCourses()),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// 构建节次分隔行
  Widget _buildSectionBreakCell(BuildContext context, String name, double width, double height) {
    return Container(
      height: height,
      width: width,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceVariant,
        border: Border(
          bottom: BorderSide(
            color: Theme.of(context).colorScheme.outline,
            width: 0.5,
          ),
          right: BorderSide(
            color: Theme.of(context).colorScheme.outline,
            width: 0.5,
          ),
        ),
      ),
      child: Center(
        child: Text(
          name,
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }

  /// 构建每天列中的分隔单元
  Widget _buildDayBreakCell(BuildContext context, double width, double height) {
    return Container(
      height: height,
      width: width,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceVariant,
        border: Border(
          bottom: BorderSide(
            color: Theme.of(context).colorScheme.outline,
            width: 0.5,
          ),
          right: BorderSide(
            color: Theme.of(context).colorScheme.outline,
            width: 0.5,
          ),
        ),
      ),
    );
  }

  /// 构建节次编号单元并显示对应时间
  Widget _buildSectionNumberCell(BuildContext context, int section, List<SectionTime> sectionTimes, double width, double height) {
    return Container(
      height: height,
      width: width,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        border: Border(
          right: BorderSide(
            color: Theme.of(context).colorScheme.outline,
            width: 0.5,
          ),
          bottom: BorderSide(
            color: Theme.of(context).colorScheme.outline,
            width: 0.5,
          ),
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            '$section',
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            WeeklyScheduleUtils.formatSectionTime(sectionTimes, section),
            style: TextStyle(
              fontSize: 10,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  /// 构建课程格子内容
  Widget _buildCourseCell(BuildContext context, Course course, {required int currentWeek}) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // 定义一个阈值，当格子高度小于此值时不显示位置信息
        const double positionShowThreshold = 65.0;
        final showPosition = constraints.maxHeight >= positionShowThreshold;
        final isCurrentWeek = course.weeks.contains(currentWeek);
        final backgroundColor = _getCourseBackgroundColor(context, course, currentWeek: currentWeek);
        final textColor = _getCourseContentColor(context, backgroundColor, isCurrentWeek: isCurrentWeek);
        final subTextColor = textColor.withOpacity(0.9);
        return Container(
          width: double.infinity,
          height: double.infinity,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: backgroundColor,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                course.name,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: textColor,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              if (course.teacher.isNotEmpty) ...[
                Text(
                  course.teacher,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: subTextColor,
                    fontSize: 9,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 1),
              ],
              if (showPosition)
              Text(
                course.position,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: subTextColor,
                  fontSize: 10,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        );
      }
    );
  }

  /// 获取课程格子的背景颜色
  Widget _buildInvalidTotalWeeksState(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.warning_amber_rounded,
            size: 64,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 16),
          Text(
            '请在设置中设置总周数',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  /// 构建空状态视图
  Widget _buildEmptyState(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.calendar_view_week_outlined,
            size: 64,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 16),
          Text(
            '本周无课程安排',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHolidayState(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.beach_access_outlined,
            size: 64,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 16),
          Text(
            '假期中',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  /// 构建错误状态视图并提供重试按钮以重新加载课程
  Widget _buildErrorState(BuildContext context, String message) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.error_outline,
            size: 64,
            color: Theme.of(context).colorScheme.error,
          ),
          const SizedBox(height: 16),
          Text(
            '加载失败',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: Theme.of(context).colorScheme.error,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            message,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: () => context.read<WeeklyCourseBloc>().add(const RefreshWeeklyCourses()),
            child: const Text('重试'),
          ),
        ],
      ),
    );
  }

  /// 显示周数选择对话框，用户可选择要跳转的周
  void _showWeekSelector(BuildContext context, {
      required int currentWeek,
      required int totalWeeks,
      DateTime? startSemesterDate,
  }) {

    final actualCurrentWeek = WeeklyScheduleUtils.calculateCurrentWeek(startSemesterDate ?? DateTime.now());
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        minChildSize: 0.4,
        maxChildSize: 0.8,
        expand: false,
        builder: (context, scrollController) => Container(
          decoration: const BoxDecoration(
            borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
          ),
          child: Column(
            children: [
              // 拖拽指示器
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.outline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),

              // 标题栏
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '选择周数',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                      splashRadius: 20,
                    ),
                  ],
                ),
              ),

              const Divider(height: 1),

              // 周数列表
              Expanded(
                child: GridView.builder(
                  controller: scrollController,
                  padding: const EdgeInsets.all(16),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 5,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: 1.4,
                  ),
                  itemCount: totalWeeks,
                  itemBuilder: (context, index) {
                    final week = index + 1;
                    final isSelected = currentWeek == week;
                    final isActualCurrentWeek = actualCurrentWeek == week;

                    Color? backgroundColor = Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.5);
                    Color textColor = Theme.of(context).colorScheme.onSurfaceVariant;
                    BoxBorder? border;

                    if (isSelected) {
                      // 选中周
                      backgroundColor = Theme.of(context).colorScheme.primary;
                      textColor = Theme.of(context).colorScheme.onPrimary;
                    } else if (isActualCurrentWeek) {
                      // 真实当前周（非选中状态）
                      textColor = Theme.of(context).colorScheme.primary;
                      border = Border.all(
                        color: Theme.of(context).colorScheme.primary,
                        width: 2,
                      );
                    }

                    return GestureDetector(
                      onTap: () {
                        if (_pageController?.hasClients == true) {
                          _pageController?.animateToPage(
                            week - 1,
                            duration: const Duration(milliseconds: 300),
                            curve: Curves.easeInOut,
                          );
                        }
                        Navigator.of(context).pop();
                      },
                      child: Container(
                        decoration: BoxDecoration(
                          color: backgroundColor,
                          borderRadius: BorderRadius.circular(12),
                          border: border,
                        ),
                        child: Center(
                          child: Text(
                            '$week',
                            style: TextStyle(
                              color: textColor,
                              fontWeight: FontWeight.w600,
                              fontSize: 16,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  int _courseIdentityHash(Course course) {
    final buffer = '${course.name}#${course.teacher}#${course.position}';
    var hash = 0;
    for (final code in buffer.codeUnits) {
      hash = (hash * 31 + code) & 0x7fffffff;
    }
    return hash;
  }

  Color _getCourseBackgroundColor(BuildContext context, Course course, {required int currentWeek}) {
    final isCurrentWeek = course.weeks.contains(currentWeek);
    if (!isCurrentWeek) {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      return isDark
          ? Colors.grey.shade800.withOpacity(0.6)
          : Colors.grey.shade300.withOpacity(0.6);
    }
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final palette = isDark
        ? AppColors.darkLessonTilePalette
        : AppColors.lessonTilePalette;
    if (palette.isEmpty) {
      return theme.colorScheme.primaryContainer;
    }
    final seed = course.colorId ?? _courseIdentityHash(course);
    final index = seed % palette.length;
    return palette[index];
  }

  Color _getCourseContentColor(BuildContext context, Color backgroundColor, {required bool isCurrentWeek}) {
    if (!isCurrentWeek) {
      return Theme.of(context).colorScheme.onSurfaceVariant;
    }
    return ThemeData.estimateBrightnessForColor(backgroundColor) == Brightness.dark
        ? Colors.white
        : Colors.black87;
  }

  /// 获取周日期范围字符串 (XX月XX日 - XX月XX日)
  String _getWeekDateRange(DateTime weekStart) {
    final weekEnd = weekStart.add(const Duration(days: 6));
    return '${weekStart.month}月${weekStart.day}日 - ${weekEnd.month}月${weekEnd.day}日';
  }
}

class _ResolvedSectionSlot {
  const _ResolvedSectionSlot._({
    required this.courses,
    required this.hasCurrentWeekCourse,
    required this.isConflict,
  });

  final List<Course> courses;
  final bool hasCurrentWeekCourse;
  final bool isConflict;

  bool get isEmpty => courses.isEmpty;

  const _ResolvedSectionSlot.empty()
      : courses = const [],
        hasCurrentWeekCourse = false,
        isConflict = false;

  factory _ResolvedSectionSlot.single(
    Course course, {
    required bool hasCurrentWeekCourse,
  }) {
    return _ResolvedSectionSlot._(
      courses: [course],
      hasCurrentWeekCourse: hasCurrentWeekCourse,
      isConflict: false,
    );
  }

  factory _ResolvedSectionSlot.conflict({
    required List<Course> courses,
    required bool hasCurrentWeekCourse,
  }) {
    return _ResolvedSectionSlot._(
      courses: courses,
      hasCurrentWeekCourse: hasCurrentWeekCourse,
      isConflict: true,
    );
  }
}
