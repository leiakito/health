part of '../main.dart';

class SimpleHeader extends StatelessWidget {
  const SimpleHeader({
    super.key,
    required this.title,
    this.onBack,
    this.trailing,
  });

  final String title;
  final VoidCallback? onBack;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      decoration: BoxDecoration(
        color: AppColors.backgroundDark,
        border: Border(
          bottom: BorderSide(color: Colors.white.withOpacity(0.05)),
        ),
      ),
      child: Row(
        children: [
          Container(
            decoration: BoxDecoration(
              color: AppColors.surfaceDark,
              borderRadius: BorderRadius.circular(14),
            ),
            child: IconButton(
              onPressed: onBack ?? () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.arrow_back, size: 18),
            ),
          ),
          Expanded(
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
          ),
          SizedBox(width: trailing == null ? 44 : 0),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  bool _loading = true;
  String? _loadError;
  List<_NotificationReminderItem> _reminders = const [];

  @override
  void initState() {
    super.initState();
    _loadReminders();
  }

  List<_NotificationReminderItem> _decodeReminderList(String raw) {
    if (raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .map(_NotificationReminderItem.fromJson)
          .where((item) => item.id > 0 && item.title.trim().isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _loadReminders() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kNotificationReminderPrefsKey) ?? '';
      final reminders = _decodeReminderList(raw)
        ..sort((a, b) {
          if (a.enabled != b.enabled) return a.enabled ? -1 : 1;
          final aMinutes = a.hour * 60 + a.minute;
          final bMinutes = b.hour * 60 + b.minute;
          return aMinutes.compareTo(bMinutes);
        });

      if (!mounted) return;
      setState(() {
        _reminders = reminders;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadError = '加载提醒记录失败，请稍后重试';
        _loading = false;
      });
    }
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const NotificationSettingsScreen(),
      ),
    );
    if (!mounted) return;
    _loadReminders();
  }

  Color _statusColor(_NotificationReminderItem item) {
    if (!item.enabled) return Colors.white38;
    return item.accentColor;
  }

  IconData _statusIcon(_NotificationReminderItem item) {
    return item.icon;
  }

  @override
  Widget build(BuildContext context) {
    final body = _loading
        ? const Center(child: CircularProgressIndicator())
        : _loadError != null
            ? _NotificationsStateView(
                title: _loadError!,
                buttonLabel: '重试',
                onPressed: _loadReminders,
              )
            : _reminders.isEmpty
                ? _NotificationsStateView(
                    title: '还没有提醒记录',
                    subtitle: '去通知设置里添加提醒后，这里会显示真实提醒内容。',
                    buttonLabel: '去设置',
                    onPressed: _openSettings,
                  )
                : RefreshIndicator(
                    onRefresh: _loadReminders,
                    child: ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: _reminders.length,
                      itemBuilder: (context, index) {
                        final item = _reminders[index];
                        final color = _statusColor(item);
                        final status = item.enabled ? '已开启' : '已关闭';
                        return _NotificationTile(
                          title: item.title,
                          description:
                              '每日 ${_formatReminderTime(item.hour, item.minute)} · ${item.typeLabel} · $status',
                          time: _formatReminderTime(item.hour, item.minute),
                          icon: _statusIcon(item),
                          color: color,
                        );
                      },
                    ),
                  );

    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: SafeArea(
        child: Column(
          children: [
            SimpleHeader(
              title: '通知',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    onPressed: _openSettings,
                    tooltip: '通知设置',
                    icon: const Icon(Icons.settings, size: 18),
                  ),
                  IconButton(
                    onPressed: _loadReminders,
                    tooltip: '刷新',
                    icon: const Icon(Icons.refresh, size: 18),
                  ),
                ],
              ),
            ),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}

class _NotificationsStateView extends StatelessWidget {
  const _NotificationsStateView({
    required this.title,
    required this.buttonLabel,
    required this.onPressed,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final String buttonLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, color: Colors.white70),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 6),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, color: Colors.white54),
              ),
            ],
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: onPressed,
              child: Text(buttonLabel),
            ),
          ],
        ),
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({
    required this.title,
    required this.description,
    required this.time,
    required this.icon,
    required this.color,
  });

  final String title;
  final String description;
  final String time;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceDark,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.05)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color.withOpacity(0.2),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w700)),
                    Text(time,
                        style: const TextStyle(
                            color: Colors.white54, fontSize: 11)),
                  ],
                ),
                const SizedBox(height: 6),
                Text(description,
                    style:
                        const TextStyle(color: Colors.white70, fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class BmiInfoScreen extends StatelessWidget {
  const BmiInfoScreen({
    super.key,
    this.heightCm,
    this.weightKg,
  });

  final int? heightCm;
  final int? weightKg;

  String _status(double bmi) {
    if (bmi < 18.5) return '偏瘦';
    if (bmi < 24) return '正常';
    if (bmi < 28) return '超重';
    return '肥胖';
  }

  Color _statusColor(String status) {
    switch (status) {
      case '偏瘦':
        return const Color(0xFFFACC15);
      case '正常':
        return AppColors.primary;
      case '超重':
        return const Color(0xFFF59E0B);
      case '肥胖':
        return const Color(0xFFEF4444);
      default:
        return Colors.white70;
    }
  }

  String _hintByStatus(String status) {
    switch (status) {
      case '偏瘦':
        return '建议增加优质蛋白和总热量摄入，并配合抗阻训练。';
      case '正常':
        return '当前体重区间良好，建议保持规律运动与饮食结构。';
      case '超重':
        return '建议减少高糖高脂饮食，优先提升有氧活动与日常步数。';
      case '肥胖':
        return '建议尽快开展体重管理，必要时咨询营养科或内分泌科医生。';
      default:
        return '请结合体脂率、腰围和既往病史综合评估。';
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = _UserMedicalProfileStore.current();
    final safeHeightCm = (heightCm ?? profile.heightCm) > 0
        ? (heightCm ?? profile.heightCm)
        : _UserMedicalProfile.defaultHeightCm;
    final safeWeightKg = (weightKg ?? profile.weightKg) > 0
        ? (weightKg ?? profile.weightKg)
        : _UserMedicalProfile.defaultWeightKg;
    final heightMeter = safeHeightCm / 100;
    final bmi = safeWeightKg / math.max(heightMeter * heightMeter, 0.0001);
    final status = _status(bmi);
    final statusColor = _statusColor(status);
    final targetMinWeight = 18.5 * heightMeter * heightMeter;
    final targetMaxWeight = 23.9 * heightMeter * heightMeter;

    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: SafeArea(
        child: Column(
          children: [
            const SimpleHeader(title: 'BMI 详情'),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceDark,
                        borderRadius: BorderRadius.circular(18),
                        border:
                            Border.all(color: Colors.white.withOpacity(0.06)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: statusColor.withOpacity(0.18),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Icon(Icons.monitor_weight,
                                color: statusColor, size: 24),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  '当前 BMI',
                                  style: TextStyle(
                                    color: Colors.white60,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Text(
                                      bmi.toStringAsFixed(1),
                                      style: const TextStyle(
                                        fontSize: 26,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: statusColor.withOpacity(0.12),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        status,
                                        style: TextStyle(
                                          color: statusColor,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '身高 ${safeHeightCm} cm · 体重 ${safeWeightKg} kg',
                                  style: const TextStyle(
                                      color: Colors.white54, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    _BmiSectionCard(
                      title: '计算方式',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'BMI = 体重(kg) / [身高(m)]²',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${safeWeightKg} / (${heightMeter.toStringAsFixed(2)} × ${heightMeter.toStringAsFixed(2)}) = ${bmi.toStringAsFixed(1)}',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    const _BmiSectionCard(
                      title: '参考区间（中国成人）',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _BmiRangeRow(
                            label: '偏瘦',
                            range: '< 18.5',
                            color: Color(0xFFFACC15),
                          ),
                          SizedBox(height: 8),
                          _BmiRangeRow(
                            label: '正常',
                            range: '18.5 - 23.9',
                            color: AppColors.primary,
                          ),
                          SizedBox(height: 8),
                          _BmiRangeRow(
                            label: '超重',
                            range: '24.0 - 27.9',
                            color: Color(0xFFF59E0B),
                          ),
                          SizedBox(height: 8),
                          _BmiRangeRow(
                            label: '肥胖',
                            range: '>= 28.0',
                            color: Color(0xFFEF4444),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _BmiSectionCard(
                      title: '你的目标体重区间',
                      child: Text(
                        '${targetMinWeight.toStringAsFixed(1)} kg - ${targetMaxWeight.toStringAsFixed(1)} kg（按当前身高 $safeHeightCm cm）',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _BmiSectionCard(
                      title: '建议',
                      child: Text(
                        _hintByStatus(status),
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const _BmiSectionCard(
                      title: '说明',
                      child: Text(
                        'BMI 不能区分脂肪和肌肉，也不能替代医学诊断。建议同时关注腰围、体脂率、血糖和血压。',
                        style: TextStyle(color: Colors.white60, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BmiSectionCard extends StatelessWidget {
  const _BmiSectionCard({
    required this.title,
    required this.child,
  });

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceDark,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withOpacity(0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _BmiRangeRow extends StatelessWidget {
  const _BmiRangeRow({
    required this.label,
    required this.range,
    required this.color,
  });

  final String label;
  final String range;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
        ),
        Text(
          range,
          style: TextStyle(
            color: color,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _InfoChip extends StatelessWidget {
  const _InfoChip({required this.label, this.emphasized = false});

  final String label;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: emphasized
            ? AppColors.primary.withOpacity(0.2)
            : AppColors.surfaceDark,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: emphasized
              ? AppColors.primary.withOpacity(0.4)
              : Colors.white.withOpacity(0.08),
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: emphasized ? AppColors.primary : Colors.white70,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class StatsDetailScreen extends StatelessWidget {
  const StatsDetailScreen({
    super.key,
    required this.periodLabel,
    required this.data,
  });

  final String periodLabel;
  final _HistoryViewData data;

  String get _rangeLabel {
    switch (periodLabel) {
      case '日':
        return '今日';
      case '月':
        return '本月';
      default:
        return '本周';
    }
  }

  @override
  Widget build(BuildContext context) {
    final deltaColor =
        data.isDeltaDown ? const Color(0xFFFA5538) : const Color(0xFF13EC5B);
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: SafeArea(
        child: Column(
          children: [
            SimpleHeader(title: '$periodLabel统计详情'),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceDark,
                        borderRadius: BorderRadius.circular(18),
                        border:
                            Border.all(color: Colors.white.withOpacity(0.06)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(data.title,
                              style: const TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 8),
                          Text(data.summary,
                              style: const TextStyle(
                                  color: Colors.white70, fontSize: 12)),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Text('${data.currentWeight} ${data.valueUnit}',
                                  style: const TextStyle(
                                      fontSize: 24,
                                      fontWeight: FontWeight.w800)),
                              const SizedBox(width: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: deltaColor.withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      data.isDeltaDown
                                          ? Icons.trending_down
                                          : Icons.trending_up,
                                      size: 14,
                                      color: deltaColor,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(data.weightDelta,
                                        style: TextStyle(
                                            color: deltaColor,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700)),
                                  ],
                                ),
                              ),
                              const Spacer(),
                              _InfoChip(label: _rangeLabel, emphasized: true),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceDark,
                        borderRadius: BorderRadius.circular(18),
                        border:
                            Border.all(color: Colors.white.withOpacity(0.06)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('空腹糖分趋势',
                              style: TextStyle(
                                  fontSize: 15, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 12),
                          _TrendChart(values: data.weightValues),
                          const SizedBox(height: 10),
                          _TrendLabels(labels: data.weightLabels),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text('活动与饮水',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 12),
                    _MetricCard(
                      metricType: _MetricType.activity,
                      title: '活动',
                      subtitle: '千卡趋势',
                      icon: Icons.directions_run,
                      iconColor: const Color(0xFF60A5FA),
                      values: data.activityValues,
                      footer: data.activityFooter,
                    ),
                    const SizedBox(height: 12),
                    _MetricCard(
                      metricType: _MetricType.hydration,
                      title: '饮水',
                      subtitle: '升 (L)',
                      icon: Icons.water_drop,
                      iconColor: const Color(0xFF22D3EE),
                      values: data.sleepValues,
                      footer: data.sleepFooter,
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceDark,
                        borderRadius: BorderRadius.circular(18),
                        border:
                            Border.all(color: Colors.white.withOpacity(0.06)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const CircleAvatar(
                            radius: 20,
                            backgroundColor: Color(0x3313EC5B),
                            child: Icon(Icons.auto_awesome,
                                color: AppColors.primary, size: 18),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(data.insightTitle,
                                    style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700)),
                                const SizedBox(height: 6),
                                Text(data.insightMessage,
                                    style: const TextStyle(
                                        color: Colors.white60, fontSize: 12)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ActivityDetailsScreen extends StatelessWidget {
  const ActivityDetailsScreen({
    super.key,
    required this.todayRecord,
  });

  final _DailyHealthRecord todayRecord;

  static const _stepGoal = 10000;
  static const _minuteGoal = 60;
  static const _kcalGoal = 600;
  static const _distanceGoalKm = 20.0;
  static const _activityOrder = <String>['跑步', '骑车', '散步'];

  bool _isCycling(String type) => type.trim() == '骑车';

  double _progress(double current, double target) {
    if (target <= 0) return 0;
    return (current / target).clamp(0.0, 1.0);
  }

  int _kcalOf(_ActivityRecord record) {
    return ((record.steps * 0.04) + (record.minutes * 3.5)).round();
  }

  IconData _iconOf(String type) {
    if (type == '骑车') return Icons.directions_bike;
    if (type == '跑步') return Icons.directions_run;
    return Icons.directions_walk;
  }

  Color _colorOf(String type) {
    if (type == '骑车') return const Color(0xFF60A5FA);
    if (type == '跑步') return AppColors.primary;
    return const Color(0xFFA855F7);
  }

  String _subtitleOf(String type, _ActivityRecord record, int kcal) {
    if (_isCycling(type)) {
      return '${_formatDistanceKm(record.distanceKm)} km · ${record.minutes} 分钟 · $kcal 千卡';
    }
    return '${_formatCount(record.steps)} 步 · ${record.minutes} 分钟 · $kcal 千卡';
  }

  String _dateText(String dateKey) {
    final parsed = DateTime.tryParse(dateKey);
    if (parsed == null) return dateKey;
    final month = parsed.month.toString().padLeft(2, '0');
    final day = parsed.day.toString().padLeft(2, '0');
    return '${parsed.year}-$month-$day';
  }

  @override
  Widget build(BuildContext context) {
    final records = _activityOrder
        .map((type) => MapEntry(
              type,
              todayRecord.activityRecords[type] ??
                  const _ActivityRecord(steps: 0, minutes: 0, distanceKm: 0),
            ))
        .where(
          (entry) =>
              entry.value.steps > 0 ||
              entry.value.minutes > 0 ||
              entry.value.distanceKm > 0,
        )
        .toList();
    final activeRecord =
        todayRecord.activityRecords[todayRecord.activityType] ??
            const _ActivityRecord(steps: 0, minutes: 0, distanceKm: 0);
    final activeKcal = _kcalOf(activeRecord);
    final activePrimaryProgress = _isCycling(todayRecord.activityType)
        ? _progress(activeRecord.distanceKm, _distanceGoalKm)
        : _progress(activeRecord.steps.toDouble(), _stepGoal.toDouble());
    final activePrimaryValue = _isCycling(todayRecord.activityType)
        ? _formatDistanceKm(activeRecord.distanceKm)
        : _formatCount(activeRecord.steps);
    final activePrimaryLabel = _isCycling(todayRecord.activityType)
        ? '${todayRecord.activityType}距离(km)'
        : '${todayRecord.activityType}步数';

    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: SafeArea(
        child: Column(
          children: [
            const SimpleHeader(title: '每日活动详情'),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('今日概览 (${_dateText(todayRecord.dateKey)})',
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: ActivityRingCard(
                            progress: activePrimaryProgress,
                            color: AppColors.primary,
                            icon: _iconOf(todayRecord.activityType),
                            value: activePrimaryValue,
                            label: activePrimaryLabel,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ActivityRingCard(
                            progress: _progress(
                                activeKcal.toDouble(), _kcalGoal.toDouble()),
                            color: const Color(0xFFF59E0B),
                            icon: Icons.local_fire_department,
                            value: '$activeKcal',
                            label: '${todayRecord.activityType}千卡',
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ActivityRingCard(
                            progress: _progress(activeRecord.minutes.toDouble(),
                                _minuteGoal.toDouble()),
                            color: const Color(0xFFA855F7),
                            icon: Icons.fitness_center,
                            value: '${activeRecord.minutes}',
                            label: '${todayRecord.activityType}分钟',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceDark,
                        borderRadius: BorderRadius.circular(18),
                        border:
                            Border.all(color: Colors.white.withOpacity(0.06)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: const [
                          Text('活动趋势',
                              style: TextStyle(
                                  fontSize: 15, fontWeight: FontWeight.w700)),
                          SizedBox(height: 12),
                          _ActivityTrendChart(),
                          SizedBox(height: 10),
                          _ActivityTrendLegend(),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Text('今日记录',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 12),
                    if (records.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceDark,
                          borderRadius: BorderRadius.circular(18),
                          border:
                              Border.all(color: Colors.white.withOpacity(0.06)),
                        ),
                        child: const Text(
                          '今日还没有运动记录',
                          style: TextStyle(color: Colors.white60, fontSize: 13),
                        ),
                      )
                    else
                      ...records.map((entry) {
                        final type = entry.key;
                        final record = entry.value;
                        final kcal = _kcalOf(record);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _ActivityLogCard(
                            title: type,
                            subtitle: _subtitleOf(type, record, kcal),
                            time: '今日',
                            icon: _iconOf(type),
                            color: _colorOf(type),
                          ),
                        );
                      }),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActivityTrendChart extends StatelessWidget {
  const _ActivityTrendChart();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 140,
      child: CustomPaint(
        painter: _ActivityTrendPainter(
          values: const [3.0, 6.0, 4.0, 8.0, 5.0, 7.0, 9.0, 6.0],
        ),
        size: Size.infinite,
      ),
    );
  }
}

class _ActivityTrendPainter extends CustomPainter {
  _ActivityTrendPainter({required this.values});

  final List<double> values;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final maxValue = values.reduce(math.max).toDouble();
    final barWidth = (size.width / values.length).toDouble();
    final paint = Paint()
      ..color = AppColors.primary.withOpacity(0.7)
      ..style = PaintingStyle.fill;

    final highlightPaint = Paint()
      ..color = AppColors.primary
      ..style = PaintingStyle.fill;

    for (var i = 0; i < values.length; i++) {
      final height =
          (maxValue == 0 ? 0.0 : (values[i] / maxValue) * size.height)
              .toDouble();
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          i * barWidth + 6,
          size.height - height,
          barWidth - 12,
          height,
        ),
        const Radius.circular(6),
      );
      canvas.drawRRect(rect, i == values.length - 2 ? highlightPaint : paint);
    }
  }

  @override
  bool shouldRepaint(covariant _ActivityTrendPainter oldDelegate) {
    return oldDelegate.values != values;
  }
}

class _ActivityTrendLegend extends StatelessWidget {
  const _ActivityTrendLegend();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: const [
        Text('06:00', style: TextStyle(color: Colors.white54, fontSize: 10)),
        Text('10:00', style: TextStyle(color: Colors.white54, fontSize: 10)),
        Text('14:00', style: TextStyle(color: Colors.white54, fontSize: 10)),
        Text('18:00', style: TextStyle(color: Colors.white54, fontSize: 10)),
        Text('22:00', style: TextStyle(color: Colors.white54, fontSize: 10)),
      ],
    );
  }
}

class _ActivityLogCard extends StatelessWidget {
  const _ActivityLogCard({
    required this.title,
    required this.subtitle,
    required this.time,
    required this.icon,
    required this.color,
  });

  final String title;
  final String subtitle;
  final String time;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceDark,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withOpacity(0.06)),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: color.withOpacity(0.2),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(subtitle,
                    style:
                        const TextStyle(color: Colors.white60, fontSize: 12)),
              ],
            ),
          ),
          Text(time,
              style: const TextStyle(color: Colors.white54, fontSize: 11)),
        ],
      ),
    );
  }
}
