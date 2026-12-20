import 'package:flutter/material.dart';
import 'package:schedu/model/app_settings.dart';
import 'package:schedu/model/exam.dart';
import 'package:schedu/service/exam_schedule_utils.dart';

/// 显示单个考试的详情底部弹窗
Future<void> showExamDetailBottomSheet({
  required BuildContext context,
  required Exam exam,
  required AppSettings settings,
  DateTime? now,
  VoidCallback? onEdit,
  VoidCallback? onDelete,
}) {
  final currentNow = now ?? DateTime.now();
  final weekNumber = ExamScheduleUtils.weekNumberFor(exam.date, settings);
  final status = ExamScheduleUtils.statusOf(exam, currentNow);
  final scheme = Theme.of(context).colorScheme;

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (sheetContext) {
      final theme = Theme.of(sheetContext);
      final dateText =
          '${exam.date.year}年${exam.date.month}月${exam.date.day}日 '
          '${ExamScheduleUtils.weekdayText(exam.date)}'
          '${weekNumber != null ? ' · 第$weekNumber周' : ''}';

      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      exam.name,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _StatusChip(exam: exam, now: currentNow),
                ],
              ),
              const SizedBox(height: 16),
              _DetailRow(
                icon: Icons.calendar_today_outlined,
                text: dateText,
              ),
              if (status == ExamTimingStatus.ongoing) ...[
                const SizedBox(height: 8),
                _DetailRow(
                  icon: Icons.timer_outlined,
                  text: ExamScheduleUtils.countdownDetail(exam, currentNow),
                ),
              ],
              const SizedBox(height: 8),
              _DetailRow(
                icon: Icons.access_time_outlined,
                text: exam.timeRangeText,
              ),
              if (exam.location.isNotEmpty) ...[
                const SizedBox(height: 8),
                _DetailRow(
                  icon: Icons.location_on_outlined,
                  text: exam.location,
                ),
              ],
              if (exam.seatNumber != null && exam.seatNumber!.isNotEmpty) ...[
                const SizedBox(height: 8),
                _DetailRow(
                  icon: Icons.chair_outlined,
                  text: '座位号：${exam.seatNumber}',
                ),
              ],
              if (exam.note != null && exam.note!.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                _DetailRow(
                  icon: Icons.sticky_note_2_outlined,
                  text: exam.note!.trim(),
                ),
              ],
              if (onEdit != null || onDelete != null) ...[
                const SizedBox(height: 20),
                Row(
                  children: [
                    if (onEdit != null)
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.of(sheetContext).pop();
                            onEdit();
                          },
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: const Text('编辑'),
                        ),
                      ),
                    if (onEdit != null && onDelete != null)
                      const SizedBox(width: 12),
                    if (onDelete != null)
                      Expanded(
                        child: TextButton.icon(
                          onPressed: () => _confirmDelete(
                            sheetContext: sheetContext,
                            exam: exam,
                            onDelete: onDelete,
                            errorColor: scheme.error,
                          ),
                          style: TextButton.styleFrom(
                            foregroundColor: scheme.error,
                          ),
                          icon: const Icon(Icons.delete_outline, size: 18),
                          label: const Text('删除'),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}

Future<void> _confirmDelete({
  required BuildContext sheetContext,
  required Exam exam,
  required VoidCallback onDelete,
  required Color errorColor,
}) async {
  final confirmed = await showDialog<bool>(
    context: sheetContext,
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
          style: FilledButton.styleFrom(backgroundColor: errorColor),
          child: const Text('删除'),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  if (sheetContext.mounted) {
    Navigator.of(sheetContext).pop();
  }
  onDelete();
}

/// 显示某一天所有考试的底部弹窗（周课表使用）
Future<void> showExamDaySheet({
  required BuildContext context,
  required List<Exam> exams,
  required AppSettings settings,
  DateTime? now,
  ValueChanged<Exam>? onEdit,
  ValueChanged<Exam>? onDelete,
}) {
  if (exams.isEmpty) return Future.value();
  final pageContext = context;
  final currentNow = now ?? DateTime.now();
  final date = exams.first.date;

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (sheetContext) {
      final theme = Theme.of(sheetContext);
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${date.month}月${date.day}日 '
                '${ExamScheduleUtils.weekdayText(date)} · 考试',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: exams.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final exam = exams[index];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        Icons.assignment_outlined,
                        color: theme.colorScheme.primary,
                      ),
                      title: Text(
                        exam.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        [
                          exam.timeRangeText,
                          if (exam.location.isNotEmpty) exam.location,
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        if (pageContext.mounted) {
                          showExamDetailBottomSheet(
                            context: pageContext,
                            exam: exam,
                            settings: settings,
                            now: currentNow,
                            onEdit: onEdit == null ? null : () => onEdit(exam),
                            onDelete:
                                onDelete == null ? null : () => onDelete(exam),
                          );
                        }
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

class _StatusChip extends StatelessWidget {
  final Exam exam;
  final DateTime now;

  const _StatusChip({required this.exam, required this.now});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = ExamScheduleUtils.statusOf(exam, now);
    final label = ExamScheduleUtils.countdownLabel(exam, now);
    final highlight = status == ExamTimingStatus.today ||
        status == ExamTimingStatus.ongoing;
    final finished = status == ExamTimingStatus.finished;

    final background = highlight
        ? scheme.tertiaryContainer
        : finished
            ? scheme.surfaceContainerHighest
            : scheme.primaryContainer;
    final foreground = highlight
        ? scheme.onTertiaryContainer
        : finished
            ? scheme.onSurfaceVariant
            : scheme.onPrimaryContainer;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final IconData icon;
  final String text;

  const _DetailRow({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: scheme.onSurfaceVariant),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
      ],
    );
  }
}
