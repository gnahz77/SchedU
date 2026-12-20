import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:schedu/bloc/exam/exam_bloc.dart';
import 'package:schedu/bloc/exam/exam_event.dart';
import 'package:schedu/bloc/exam/exam_side_effect.dart';
import 'package:schedu/bloc/exam/exam_state.dart';
import 'package:schedu/bloc/settings/settings_bloc.dart';
import 'package:schedu/bloc/settings/settings_state.dart';
import 'package:schedu/model/app_settings.dart';
import 'package:schedu/model/exam.dart';
import 'package:schedu/service/exam_schedule_utils.dart';
import 'package:schedu/view/exam/exam_detail_bottom_sheet.dart';
import 'package:schedu/view/route_names.dart';

/// 考试日程页面
class ExamSchedulePage extends StatefulWidget {
  const ExamSchedulePage({super.key});

  @override
  State<ExamSchedulePage> createState() => _ExamSchedulePageState();
}

class _ExamSchedulePageState extends State<ExamSchedulePage>
    with WidgetsBindingObserver {
  StreamSubscription<ExamSideEffectEvent>? _sideEffectSub;
  bool _showFinished = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sideEffectSub = context.read<ExamBloc>().sideEffect.listen(
      _handleSideEffect,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<ExamBloc>().add(const LoadExams());
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sideEffectSub?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      context.read<ExamBloc>().add(const RefreshExams());
    }
  }

  void _handleSideEffect(ExamSideEffectEvent event) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    if (event is ExamSuccessMessage) {
      messenger.showSnackBar(
        SnackBar(content: Text(event.message), backgroundColor: Colors.green),
      );
    } else if (event is ExamErrorMessage) {
      messenger.showSnackBar(
        SnackBar(content: Text(event.message), backgroundColor: Colors.red),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<SettingsBloc, SettingsState>(
      builder: (context, settingsState) {
        final settings = settingsState.appSettings;
        return Scaffold(
          appBar: AppBar(
            title: const Text('考试日程'),
            backgroundColor: Theme.of(context).colorScheme.surface,
            foregroundColor: Theme.of(context).colorScheme.onSurface,
            elevation: 0,
          ),
          body: BlocBuilder<ExamBloc, ExamState>(
            builder: (context, state) {
              if (!state.loaded && state.exams.isEmpty) {
                return const Center(child: CircularProgressIndicator());
              }
              if (state.error != null && state.exams.isEmpty) {
                return _buildErrorState(state.error!);
              }
              if (state.exams.isEmpty) {
                return _buildEmptyState();
              }
              return _buildContent(context, state, settings);
            },
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _openEditing(context, null),
            icon: const Icon(Icons.add),
            label: const Text('添加考试'),
          ),
        );
      },
    );
  }

  Widget _buildContent(
    BuildContext context,
    ExamState state,
    AppSettings settings,
  ) {
    final upcoming = ExamScheduleUtils.upcomingExams(state.exams, state.now);
    final finished = ExamScheduleUtils.finishedExams(state.exams, state.now);

    return RefreshIndicator(
      onRefresh: () async {
        context.read<ExamBloc>().add(const RefreshExams());
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          _buildSummaryCard(context, upcoming, state.now),
          const SizedBox(height: 16),
          if (upcoming.isNotEmpty) ...[
            _buildSectionTitle(context, '即将到来'),
            const SizedBox(height: 8),
            ...upcoming.map(
              (exam) => _buildExamCard(
                context,
                exam,
                settings,
                state.now,
                finished: false,
              ),
            ),
          ] else ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Text(
                  '暂无即将到来的考试',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ),
            ),
          ],
          if (finished.isNotEmpty) ...[
            const SizedBox(height: 8),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () {
                setState(() {
                  _showFinished = !_showFinished;
                });
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    Text(
                      '已结束 (${finished.length})',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                    const Spacer(),
                    Icon(
                      _showFinished
                          ? Icons.expand_less
                          : Icons.expand_more,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
            if (_showFinished)
              ...finished.map(
                (exam) => _buildExamCard(
                  context,
                  exam,
                  settings,
                  state.now,
                  finished: true,
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildSummaryCard(
    BuildContext context,
    List<Exam> upcoming,
    DateTime now,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final nearest = upcoming.isEmpty ? null : upcoming.first;

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: scheme.primaryContainer,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(
              Icons.event_note_outlined,
              color: scheme.onPrimaryContainer,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    upcoming.isEmpty
                        ? '暂无即将到来的考试'
                        : '还有 ${upcoming.length} 场考试',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: scheme.onPrimaryContainer,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (nearest != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      '最近一场：${nearest.name} · '
                      '${ExamScheduleUtils.countdownDetail(nearest, now)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onPrimaryContainer.withValues(
                          alpha: 0.8,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionTitle(BuildContext context, String title) {
    return Text(
      title,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: Theme.of(context).colorScheme.primary,
            fontWeight: FontWeight.w600,
          ),
    );
  }

  Widget _buildExamCard(
    BuildContext context,
    Exam exam,
    AppSettings settings,
    DateTime now, {
    required bool finished,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = ExamScheduleUtils.statusOf(exam, now);
    final days = ExamScheduleUtils.daysUntil(exam.date, now);
    final isToday =
        status == ExamTimingStatus.today || status == ExamTimingStatus.ongoing;
    final isNear = !finished && days >= 0 && days <= 7;
    final weekNumber = ExamScheduleUtils.weekNumberFor(exam.date, settings);

    final badgeBackground = isToday
        ? scheme.tertiaryContainer
        : finished
            ? scheme.surfaceContainerHighest
            : isNear
                ? scheme.primaryContainer
                : scheme.surfaceContainerHighest;
    final badgeForeground = isToday
        ? scheme.onTertiaryContainer
        : finished
            ? scheme.onSurfaceVariant
            : isNear
                ? scheme.onPrimaryContainer
                : scheme.onSurfaceVariant;

    final metaParts = <String>[
      '${exam.date.month}月${exam.date.day}日 ${ExamScheduleUtils.weekdayText(exam.date)}',
      if (weekNumber != null) '第$weekNumber周',
      exam.timeRangeText,
      if (exam.location.isNotEmpty) exam.location,
    ];

    final noteSnippet = _noteSnippet(exam.note);

    final card = Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: isToday ? 2 : 1,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: InkWell(
        onTap: () => _showDetail(context, exam, settings, now),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: badgeBackground,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      ExamScheduleUtils.countdownLabel(exam, now),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: badgeForeground,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      exam.name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: '更多操作',
                    onSelected: (value) {
                      if (value == 'edit') {
                        _openEditing(context, exam);
                      } else if (value == 'delete') {
                        _confirmDelete(context, exam);
                      }
                    },
                    itemBuilder: (context) => const [
                      PopupMenuItem(
                        value: 'edit',
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.edit_outlined),
                          title: Text('编辑'),
                        ),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.delete_outline),
                          title: Text('删除'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                metaParts.join(' · '),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              if (exam.seatNumber != null && exam.seatNumber!.isNotEmpty) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(
                      Icons.chair_outlined,
                      size: 16,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        '座位号：${exam.seatNumber}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              if (noteSnippet != null) ...[
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.sticky_note_2_outlined,
                      size: 16,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        noteSnippet,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );

    if (finished) {
      return Opacity(opacity: 0.65, child: card);
    }
    return card;
  }

  String? _noteSnippet(String? note) {
    if (note == null) return null;
    final lines = note.replaceAll('\r\n', '\n').split('\n');
    for (final line in lines) {
      final normalized = line.trim();
      if (normalized.isNotEmpty) {
        return normalized.replaceAll(RegExp(r'\s+'), ' ');
      }
    }
    return null;
  }

  void _showDetail(
    BuildContext context,
    Exam exam,
    AppSettings settings,
    DateTime now,
  ) {
    showExamDetailBottomSheet(
      context: context,
      exam: exam,
      settings: settings,
      now: now,
      onEdit: () => _openEditing(context, exam),
      onDelete: () {
        context.read<ExamBloc>().add(DeleteExam(exam));
      },
    );
  }

  void _openEditing(BuildContext context, Exam? exam) {
    Navigator.pushNamed(
      context,
      RouteNames.EXAM_EDITING,
      arguments: exam,
    );
  }

  Future<void> _confirmDelete(BuildContext context, Exam exam) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除考试'),
        content: Text('确定要删除《${exam.name}》吗？此操作不可撤销。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      context.read<ExamBloc>().add(DeleteExam(exam));
    }
  }

  Widget _buildEmptyState() {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.assignment_outlined,
              size: 64,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              '还没有考试安排',
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '添加考试后，这里会显示倒计时和考场信息',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () => _openEditing(context, null),
              icon: const Icon(Icons.add),
              label: const Text('添加考试'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState(String message) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline,
              size: 64,
              color: theme.colorScheme.error,
            ),
            const SizedBox(height: 16),
            Text(
              '加载失败',
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () {
                context.read<ExamBloc>().add(const RefreshExams());
              },
              child: const Text('重试'),
            ),
          ],
        ),
      ),
    );
  }
}
