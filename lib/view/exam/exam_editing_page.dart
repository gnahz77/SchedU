import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:schedu/bloc/settings/settings_bloc.dart';
import 'package:schedu/bloc/settings/settings_state.dart';
import 'package:schedu/model/app_settings.dart';
import 'package:schedu/model/exam.dart';
import 'package:schedu/repository/course_repository.dart';
import 'package:schedu/repository/exam_repository.dart';
import 'package:schedu/service/exam_schedule_utils.dart';

/// 添加/编辑考试页面
class ExamEditingPage extends StatefulWidget {
  final Exam? exam;

  const ExamEditingPage({super.key, this.exam});

  @override
  State<ExamEditingPage> createState() => _ExamEditingPageState();
}

class _ExamEditingPageState extends State<ExamEditingPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _locationController;
  late final TextEditingController _seatController;
  late final TextEditingController _noteController;

  late DateTime _date;
  late String _startTime;
  String? _endTime;
  List<String> _courseNames = [];
  bool _saving = false;

  bool get _isEditing => widget.exam != null;

  @override
  void initState() {
    super.initState();
    final exam = widget.exam;
    _nameController = TextEditingController(text: exam?.name ?? '');
    _locationController = TextEditingController(text: exam?.location ?? '');
    _seatController = TextEditingController(text: exam?.seatNumber ?? '');
    _noteController = TextEditingController(text: exam?.note ?? '');
    _date = exam == null
        ? ExamScheduleUtils.dateOnly(DateTime.now())
        : ExamScheduleUtils.dateOnly(exam.date);
    _startTime = exam?.startTime ?? '09:00';
    _endTime = exam?.endTime;
    _loadCourseNames();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _locationController.dispose();
    _seatController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _loadCourseNames() async {
    try {
      final courses = await context.read<CourseRepository>().getAllCourses();
      if (!mounted) return;
      final names = <String>[];
      for (final course in courses) {
        final name = course.name.trim();
        if (name.isNotEmpty && !names.contains(name)) {
          names.add(name);
        }
      }
      setState(() {
        _courseNames = names;
      });
    } catch (_) {
      // 获取课程建议失败不影响手动填写
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _date = DateTime(picked.year, picked.month, picked.day);
    });
  }

  Future<void> _pickTime({required bool isEnd}) async {
    final initial = _parseTimeOfDay(
      isEnd ? (_endTime ?? _startTime) : _startTime,
    );
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
    );
    if (picked == null || !mounted) return;
    final text = _formatTimeOfDay(picked);
    setState(() {
      if (isEnd) {
        _endTime = text;
      } else {
        _startTime = text;
      }
    });
  }

  TimeOfDay _parseTimeOfDay(String value) {
    final parts = value.split(':');
    if (parts.length != 2) return const TimeOfDay(hour: 9, minute: 0);
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) {
      return const TimeOfDay(hour: 9, minute: 0);
    }
    return TimeOfDay(hour: hour, minute: minute);
  }

  String _formatTimeOfDay(TimeOfDay value) {
    final hour = value.hour.toString().padLeft(2, '0');
    final minute = value.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  int? _parseMinutes(String value) {
    final parts = value.split(':');
    if (parts.length != 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return null;
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
    return hour * 60 + minute;
  }

  bool _isEndAfterStart(String start, String end) {
    final startMinutes = _parseMinutes(start);
    final endMinutes = _parseMinutes(end);
    if (startMinutes == null || endMinutes == null) return false;
    return endMinutes > startMinutes;
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final endTime = _endTime;
    if (endTime != null && !_isEndAfterStart(_startTime, endTime)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('结束时间必须晚于开始时间')),
      );
      return;
    }

    final existing = widget.exam;
    final exam = Exam(
      id: existing?.id,
      name: _nameController.text.trim(),
      date: ExamScheduleUtils.dateOnly(_date),
      startTime: _startTime,
      endTime: endTime,
      location: _locationController.text.trim(),
      seatNumber: _normalizeOptional(_seatController.text),
      note: _normalizeOptional(_noteController.text),
    );

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final repository = context.read<ExamRepository>();
    setState(() => _saving = true);

    try {
      // 直接写入仓库：仓库数据流会通知各页面刷新，避免页面关闭时丢失事件
      if (existing == null) {
        await repository.insertExam(exam);
      } else {
        await repository.updateExam(exam);
      }
      if (!mounted) return;
      navigator.pop(true);
      messenger.showSnackBar(
        SnackBar(content: Text(existing == null ? '已添加考试' : '已更新考试')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      messenger.showSnackBar(
        SnackBar(content: Text('保存失败: $e')),
      );
    }
  }

  String? _normalizeOptional(String value) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<SettingsBloc, SettingsState>(
      builder: (context, settingsState) {
        final settings = settingsState.appSettings;
        return Scaffold(
          appBar: AppBar(
            title: Text(_isEditing ? '编辑考试' : '添加考试'),
            backgroundColor: Theme.of(context).colorScheme.surface,
            foregroundColor: Theme.of(context).colorScheme.onSurface,
            elevation: 0,
          ),
          body: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _buildPreview(context, settings),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _nameController,
                  maxLength: 30,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: '科目 / 考试名称',
                    hintText: '如：高等数学',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.book_outlined),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return '请输入科目或考试名称';
                    }
                    return null;
                  },
                ),
                if (_courseNames.isNotEmpty) ...[
                  Text(
                    '从课程中选择',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: _courseNames
                        .map(
                          (name) => ActionChip(
                            label: Text(name),
                            onPressed: () {
                              _nameController.text = name;
                            },
                          ),
                        )
                        .toList(),
                  ),
                  const SizedBox(height: 16),
                ],
                _buildPickerField(
                  label: '考试日期',
                  value:
                      '${_date.year}年${_date.month}月${_date.day}日 '
                      '${ExamScheduleUtils.weekdayText(_date)}',
                  icon: Icons.calendar_today_outlined,
                  onTap: _pickDate,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _buildPickerField(
                        label: '开始时间',
                        value: _startTime,
                        icon: Icons.access_time_outlined,
                        onTap: () => _pickTime(isEnd: false),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildPickerField(
                        label: '结束时间（选填）',
                        value: _endTime ?? '未设置',
                        icon: Icons.timer_outlined,
                        onTap: () => _pickTime(isEnd: true),
                      ),
                    ),
                  ],
                ),
                if (_endTime != null)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () {
                        setState(() {
                          _endTime = null;
                        });
                      },
                      child: const Text('清除结束时间'),
                    ),
                  ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _locationController,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: '考试地点（选填）',
                    hintText: '如：教学楼 A101',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.location_on_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _seatController,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: '座位号（选填）',
                    hintText: '如：32',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.chair_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _noteController,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: '备注（选填）',
                    hintText: '如：闭卷考试，请携带学生证',
                    border: OutlineInputBorder(),
                    alignLabelWithHint: true,
                    prefixIcon: Icon(Icons.sticky_note_2_outlined),
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check),
                  label: Text(_saving ? '保存中...' : '保存'),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildPreview(BuildContext context, AppSettings settings) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final now = DateTime.now();
    final weekNumber = ExamScheduleUtils.weekNumberFor(_date, settings);
    final days = ExamScheduleUtils.daysUntil(_date, now);
    final weekday = ExamScheduleUtils.weekdayText(_date);
    final dateText = '${_date.month}月${_date.day}日';

    final String countdownText;
    if (days < 0) {
      countdownText = '已结束';
    } else if (days == 0) {
      countdownText = '今天考试';
    } else if (days == 1) {
      countdownText = '明天考试';
    } else {
      countdownText = '距考试还有 $days 天';
    }

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: scheme.primaryContainer,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.event_available_outlined,
                  size: 20,
                  color: scheme.onPrimaryContainer,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    weekNumber != null
                        ? '第$weekNumber周 · $weekday · $dateText'
                        : '$weekday · $dateText',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: scheme.onPrimaryContainer,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  countdownText,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onPrimaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            if (weekNumber == null) ...[
              const SizedBox(height: 6),
              Text(
                '未设置开学日期，无法显示周次（可在「我的」中设置）',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onPrimaryContainer.withValues(alpha: 0.8),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPickerField({
    required String label,
    required String value,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          prefixIcon: Icon(icon),
        ),
        child: Text(
          value,
          style: Theme.of(context).textTheme.bodyLarge,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}
