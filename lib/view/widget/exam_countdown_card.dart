import 'package:flutter/material.dart';
import 'package:schedu/model/app_settings.dart';
import 'package:schedu/model/exam.dart';
import 'package:schedu/service/exam_schedule_utils.dart';

/// 今日课程页顶部的考试倒计时卡片
///
/// 没有未结束的考试时不渲染任何内容，避免打扰。
class ExamCountdownCard extends StatelessWidget {
  final List<Exam> exams;
  final AppSettings settings;
  final DateTime now;
  final VoidCallback onTap;

  const ExamCountdownCard({
    super.key,
    required this.exams,
    required this.settings,
    required this.now,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final nearest = ExamScheduleUtils.nearestUpcoming(exams, now);
    if (nearest == null) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = ExamScheduleUtils.statusOf(nearest, now);
    final isOngoing = status == ExamTimingStatus.ongoing;
    final isToday = status == ExamTimingStatus.today || isOngoing;
    final days = ExamScheduleUtils.daysUntil(nearest.date, now);
    final remainingToday = ExamScheduleUtils.remainingTodayExams(exams, now);
    final isFarFuture = !isToday && days > 30;

    final foreground = isToday
        ? scheme.onTertiaryContainer
        : scheme.onSurface;
    final secondaryForeground = isToday
        ? scheme.onTertiaryContainer.withValues(alpha: 0.75)
        : scheme.onSurfaceVariant;

    final String title;
    if (isOngoing) {
      title = '考试进行中 · ${nearest.name}';
    } else if (isToday) {
      title = '今天考试 · ${nearest.name}';
    } else {
      title = '距离《${nearest.name}》考试还有 $days 天';
    }

    final weekNumber = ExamScheduleUtils.weekNumberFor(nearest.date, settings);
    final metaParts = <String>[];
    if (isToday) {
      metaParts.add(ExamScheduleUtils.countdownDetail(nearest, now));
      metaParts.add(nearest.timeRangeText);
    } else {
      if (weekNumber != null) {
        metaParts.add('第$weekNumber周');
      }
      metaParts.add(ExamScheduleUtils.weekdayText(nearest.date));
      metaParts.add(nearest.timeRangeText);
    }
    if (nearest.location.isNotEmpty) {
      metaParts.add(nearest.location);
    }

    final card = Card(
      margin: EdgeInsets.zero,
      elevation: isToday ? 2 : 1,
      color: isToday ? scheme.tertiaryContainer : null,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: isToday
                      ? scheme.onTertiaryContainer.withValues(alpha: 0.12)
                      : scheme.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isOngoing
                      ? Icons.timer_outlined
                      : Icons.assignment_outlined,
                  size: 20,
                  color: isToday
                      ? scheme.onTertiaryContainer
                      : scheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: foreground,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      metaParts.join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: secondaryForeground,
                      ),
                    ),
                    if (isToday && remainingToday.length > 1) ...[
                      const SizedBox(height: 4),
                      Text(
                        '今天还有 ${remainingToday.length} 场考试',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: foreground,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right,
                color: secondaryForeground,
              ),
            ],
          ),
        ),
      ),
    );

    if (isFarFuture) {
      return Opacity(opacity: 0.8, child: card);
    }
    return card;
  }
}
