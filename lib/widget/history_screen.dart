part of '../main.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  int _selectedIndex = 0;
  bool _isLoading = true;
  String? _loadError;
  List<_DailyHealthRecord> _records = const [];

  @override
  void initState() {
    super.initState();
    _loadHistoryRecords();
  }

  String _periodLabel(int index) {
    switch (index) {
      case 0:
        return '日';
      case 2:
        return '月';
      default:
        return '周';
    }
  }

  Future<void> _loadHistoryRecords() async {
    final now = DateTime.now();
    final end = _DailyHealthRecordStore.startOfDay(now).add(
      const Duration(days: 1),
    );
    final start = end.subtract(const Duration(days: 120));

    debugPrint('历史记录查询范围: $start 到 $end');

    try {
      final records = await _DailyHealthRecordStore.loadRange(
        start: start,
        end: end,
      );
      if (!mounted) return;

      debugPrint('历史记录页面收到 ${records.length} 条记录');
      for (final record in records) {
        debugPrint('  - ${record.dateKey}: 步数=${record.steps}, 糖分=${record.fastingGlucose}');
      }

      setState(() {
        _records = records;
        _isLoading = false;
        _loadError = null;
      });
    } catch (error) {
      if (!mounted) return;
      debugPrint('加载历史记录失败: $error');
      setState(() {
        _isLoading = false;
        _loadError = '加载历史记录失败，请检查网络后重试';
      });
    }
  }

  _DailyHealthRecord _recordByDate(DateTime date) {
    final dateKey = _DailyHealthRecordStore.dateKeyOf(date);
    for (final record in _records) {
      if (record.dateKey == dateKey) return record;
    }
    return _DailyHealthRecord.empty(date);
  }

  List<_DailyHealthRecord> _recordsInRange(DateTime start, DateTime end) {
    final normalizedStart = _DailyHealthRecordStore.startOfDay(start);
    final normalizedEnd = _DailyHealthRecordStore.startOfDay(end);
    return _records.where((record) {
      final day = _DailyHealthRecordStore.startOfDay(record.dayStart);
      return !day.isBefore(normalizedStart) && day.isBefore(normalizedEnd);
    }).toList()
      ..sort((a, b) => a.dayStart.compareTo(b.dayStart));
  }

  String _mmdd(DateTime date) {
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$month-$day';
  }

  String _glucoseStatus(double value) {
    if (value <= 0) return '未记录';
    if (value < 3.9) return '偏低';
    if (value <= 6.1) return '正常';
    if (value <= 7.0) return '偏高';
    return '过高';
  }

  double _averageNonZero(Iterable<double> values) {
    final filtered = values.where((value) => value > 0).toList();
    if (filtered.isEmpty) return 0;
    final total = filtered.fold<double>(0, (sum, value) => sum + value);
    return total / filtered.length;
  }

  String _deltaText(double current, double baseline) {
    final delta = (current - baseline).abs();
    return '${delta.toStringAsFixed(1)} mmol/L';
  }

  bool _isDeltaDown(double current, double baseline) {
    return current <= baseline;
  }

  _HistoryViewData _buildDailyViewData() {
    final today = _DailyHealthRecordStore.startOfDay(DateTime.now());
    final yesterday = today.subtract(const Duration(days: 1));
    final todayRecord = _recordByDate(today);
    final yesterdayRecord = _recordByDate(yesterday);

    debugPrint('日视图 - 今天: $today, 今日记录步数: ${todayRecord.steps}');

    final trendDays = List.generate(
      7,
      (index) => today.subtract(Duration(days: 6 - index)),
    );
    final trendValues =
        trendDays.map((date) => _recordByDate(date).fastingGlucose).toList();
    final trendLabels = trendDays.map(_mmdd).toList();

    final baseline = yesterdayRecord.fastingGlucose > 0
        ? yesterdayRecord.fastingGlucose
        : todayRecord.fastingGlucose;

    final hasData = todayRecord.steps > 0 ||
        todayRecord.minutes > 0 ||
        todayRecord.waterLiters > 0 ||
        todayRecord.fastingGlucose > 0 ||
        todayRecord.systolic > 0;

    debugPrint('日视图 - 步数:${todayRecord.steps}, 分钟:${todayRecord.minutes}, 饮水:${todayRecord.waterLiters}, 糖分:${todayRecord.fastingGlucose}');
    debugPrint('日视图 - hasData: $hasData');

    final summary = hasData
        ? '今日${todayRecord.activityType}${_formatCount(todayRecord.steps)}步，运动${todayRecord.minutes}分钟，饮水${todayRecord.waterLiters.toStringAsFixed(1)}L。'
        : '今日暂无记录，点击”记录健康数据”开始记录。';

    final insightMessage = hasData
        ? '空腹糖分 ${todayRecord.fastingGlucose.toStringAsFixed(1)} mmol/L，状态：${_glucoseStatus(todayRecord.fastingGlucose)}。'
        : '记录后将自动生成当日健康洞察。';

    final bpSystolicValues = trendDays
        .map((date) => _recordByDate(date).systolic.toDouble())
        .toList();
    final bpDiastolicValues = trendDays
        .map((date) => _recordByDate(date).diastolic.toDouble())
        .toList();
    final bpSummary = todayRecord.systolic > 0
        ? '今日血压 ${todayRecord.systolic}/${todayRecord.diastolic} mmHg，心率 ${todayRecord.heartRate} bpm'
        : '今日暂无血压记录';

    return _HistoryViewData(
      title: '日总结',
      summary: summary,
      insightTitle: '今日健康洞察',
      insightMessage: insightMessage,
      weightValues: trendValues,
      weightLabels: trendLabels,
      currentWeight: todayRecord.fastingGlucose > 0
          ? todayRecord.fastingGlucose.toStringAsFixed(1)
          : '--',
      valueUnit: 'mmol/L',
      weightDelta: _deltaText(todayRecord.fastingGlucose, baseline),
      isDeltaDown: _isDeltaDown(todayRecord.fastingGlucose, baseline),
      activityValues: [todayRecord.kcal.toDouble()],
      activityFooter:
          '今日总活动：${todayRecord.steps}步 · ${todayRecord.minutes}分钟 · ${todayRecord.kcal}千卡',
      sleepValues: [todayRecord.waterLiters],
      sleepFooter: '今日饮水：${todayRecord.waterLiters.toStringAsFixed(1)}L',
      bpSystolicValues: bpSystolicValues,
      bpDiastolicValues: bpDiastolicValues,
      bpLabels: trendLabels,
      bpSummary: bpSummary,
    );
  }

  _HistoryViewData _buildWeeklyViewData() {
    final now = _DailyHealthRecordStore.startOfDay(DateTime.now());
    final weekStart = now.subtract(Duration(days: now.weekday - 1));
    final weekDays = List.generate(
      7,
      (index) => weekStart.add(Duration(days: index)),
    );
    final weekRecords = weekDays.map(_recordByDate).toList();

    final prevWeekStart = weekStart.subtract(const Duration(days: 7));
    final prevWeekDays = List.generate(
      7,
      (index) => prevWeekStart.add(Duration(days: index)),
    );
    final prevWeekRecords = prevWeekDays.map(_recordByDate).toList();

    final currentAvgGlucose =
        _averageNonZero(weekRecords.map((record) => record.fastingGlucose));
    final prevAvgGlucose =
        _averageNonZero(prevWeekRecords.map((record) => record.fastingGlucose));
    final baseline = prevAvgGlucose > 0 ? prevAvgGlucose : currentAvgGlucose;

    final totalSteps =
        weekRecords.fold<int>(0, (sum, record) => sum + record.steps);
    final totalMinutes =
        weekRecords.fold<int>(0, (sum, record) => sum + record.minutes);
    final totalKcal =
        weekRecords.fold<int>(0, (sum, record) => sum + record.kcal);
    final totalWater = weekRecords.fold<double>(
      0,
      (sum, record) => sum + record.waterLiters,
    );

    final bpSystolicValues =
        weekRecords.map((r) => r.systolic.toDouble()).toList();
    final bpDiastolicValues =
        weekRecords.map((r) => r.diastolic.toDouble()).toList();
    final avgSystolic =
        _averageNonZero(weekRecords.map((r) => r.systolic.toDouble()));
    final avgDiastolic =
        _averageNonZero(weekRecords.map((r) => r.diastolic.toDouble()));
    final bpSummary = avgSystolic > 0
        ? '本周平均血压 ${avgSystolic.toStringAsFixed(0)}/${avgDiastolic.toStringAsFixed(0)} mmHg'
        : '本周暂无血压记录';

    return _HistoryViewData(
      title: '周总结',
      summary: '本周累计步数 ${_formatCount(totalSteps)}，总运动 ${totalMinutes} 分钟。',
      insightTitle: '本周健康洞察',
      insightMessage:
          '平均空腹糖分 ${currentAvgGlucose.toStringAsFixed(1)} mmol/L，累计饮水 ${totalWater.toStringAsFixed(1)}L。',
      weightValues: weekRecords.map((record) => record.fastingGlucose).toList(),
      weightLabels: const ['一', '二', '三', '四', '五', '六', '日'],
      currentWeight:
          currentAvgGlucose > 0 ? currentAvgGlucose.toStringAsFixed(1) : '--',
      valueUnit: 'mmol/L',
      weightDelta: _deltaText(currentAvgGlucose, baseline),
      isDeltaDown: _isDeltaDown(currentAvgGlucose, baseline),
      activityValues:
          weekRecords.map((record) => record.kcal.toDouble()).toList(),
      activityFooter:
          '本周总活动：${_formatCount(totalSteps)}步 · ${totalMinutes}分钟 · ${totalKcal}千卡',
      sleepValues: weekRecords.map((record) => record.waterLiters).toList(),
      sleepFooter: '本周累计饮水 ${totalWater.toStringAsFixed(1)}L',
      bpSystolicValues: bpSystolicValues,
      bpDiastolicValues: bpDiastolicValues,
      bpLabels: const ['一', '二', '三', '四', '五', '六', '日'],
      bpSummary: bpSummary,
    );
  }

  _HistoryViewData _buildMonthlyViewData() {
    final now = _DailyHealthRecordStore.startOfDay(DateTime.now());
    final monthStart = DateTime(now.year, now.month, 1);
    final nextMonthStart = DateTime(now.year, now.month + 1, 1);
    final daysInMonth = nextMonthStart.difference(monthStart).inDays;
    final bucketCount = ((daysInMonth + 6) / 7).floor();

    final glucoseSums = List<double>.filled(bucketCount, 0);
    final glucoseCounts = List<int>.filled(bucketCount, 0);
    final activitySums = List<double>.filled(bucketCount, 0);
    final waterSums = List<double>.filled(bucketCount, 0);

    for (var i = 0; i < daysInMonth; i++) {
      final date = monthStart.add(Duration(days: i));
      final record = _recordByDate(date);
      final bucket = i ~/ 7;
      activitySums[bucket] += record.kcal.toDouble();
      waterSums[bucket] += record.waterLiters;
      if (record.fastingGlucose > 0) {
        glucoseSums[bucket] += record.fastingGlucose;
        glucoseCounts[bucket] += 1;
      }
    }

    final glucoseValues = List<double>.generate(bucketCount, (index) {
      final count = glucoseCounts[index];
      if (count == 0) return 0;
      return glucoseSums[index] / count;
    });
    final labels =
        List<String>.generate(bucketCount, (index) => '第${index + 1}周');

    final monthRecords = _recordsInRange(monthStart, nextMonthStart);
    final currentAvgGlucose =
        _averageNonZero(monthRecords.map((record) => record.fastingGlucose));

    final prevMonthStart = DateTime(monthStart.year, monthStart.month - 1, 1);
    final prevMonthRecords = _recordsInRange(prevMonthStart, monthStart);
    final prevAvgGlucose = _averageNonZero(
        prevMonthRecords.map((record) => record.fastingGlucose));
    final baseline = prevAvgGlucose > 0 ? prevAvgGlucose : currentAvgGlucose;

    final totalSteps =
        monthRecords.fold<int>(0, (sum, record) => sum + record.steps);
    final totalMinutes =
        monthRecords.fold<int>(0, (sum, record) => sum + record.minutes);
    final totalKcal =
        monthRecords.fold<int>(0, (sum, record) => sum + record.kcal);
    final totalWater =
        monthRecords.fold<double>(0, (sum, record) => sum + record.waterLiters);

    final bpSystolicSums = List<double>.filled(bucketCount, 0);
    final bpDiastolicSums = List<double>.filled(bucketCount, 0);
    final bpCounts = List<int>.filled(bucketCount, 0);

    for (var i = 0; i < daysInMonth; i++) {
      final date = monthStart.add(Duration(days: i));
      final record = _recordByDate(date);
      final bucket = i ~/ 7;
      if (record.systolic > 0) {
        bpSystolicSums[bucket] += record.systolic.toDouble();
        bpDiastolicSums[bucket] += record.diastolic.toDouble();
        bpCounts[bucket] += 1;
      }
    }

    final bpSystolicValues = List<double>.generate(bucketCount, (index) {
      if (bpCounts[index] == 0) return 0;
      return bpSystolicSums[index] / bpCounts[index];
    });
    final bpDiastolicValues = List<double>.generate(bucketCount, (index) {
      if (bpCounts[index] == 0) return 0;
      return bpDiastolicSums[index] / bpCounts[index];
    });

    final avgSystolic =
        _averageNonZero(monthRecords.map((r) => r.systolic.toDouble()));
    final avgDiastolic =
        _averageNonZero(monthRecords.map((r) => r.diastolic.toDouble()));
    final bpSummary = avgSystolic > 0
        ? '本月平均血压 ${avgSystolic.toStringAsFixed(0)}/${avgDiastolic.toStringAsFixed(0)} mmHg'
        : '本月暂无血压记录';

    return _HistoryViewData(
      title: '月总结',
      summary: '本月累计步数 ${_formatCount(totalSteps)}，总运动 ${totalMinutes} 分钟。',
      insightTitle: '本月健康洞察',
      insightMessage:
          '平均空腹糖分 ${currentAvgGlucose.toStringAsFixed(1)} mmol/L，累计饮水 ${totalWater.toStringAsFixed(1)}L。',
      weightValues: glucoseValues,
      weightLabels: labels,
      currentWeight:
          currentAvgGlucose > 0 ? currentAvgGlucose.toStringAsFixed(1) : '--',
      valueUnit: 'mmol/L',
      weightDelta: _deltaText(currentAvgGlucose, baseline),
      isDeltaDown: _isDeltaDown(currentAvgGlucose, baseline),
      activityValues: activitySums,
      activityFooter:
          '本月总活动：${_formatCount(totalSteps)}步 · ${totalMinutes}分钟 · ${totalKcal}千卡',
      sleepValues: waterSums,
      sleepFooter: '本月累计饮水 ${totalWater.toStringAsFixed(1)}L',
      bpSystolicValues: bpSystolicValues,
      bpDiastolicValues: bpDiastolicValues,
      bpLabels: labels,
      bpSummary: bpSummary,
    );
  }

  _HistoryViewData _viewDataFor(int index) {
    switch (index) {
      case 0:
        return _buildDailyViewData();
      case 2:
        return _buildMonthlyViewData();
      default:
        return _buildWeeklyViewData();
    }
  }

  void _openDetails() {
    final data = _viewDataFor(_selectedIndex);
    final label = _periodLabel(_selectedIndex);
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 260),
        pageBuilder: (context, animation, secondaryAnimation) =>
            StatsDetailScreen(periodLabel: label, data: data),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeInOut,
          );
          return FadeTransition(opacity: curved, child: child);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final viewData = _viewDataFor(_selectedIndex);
    return SafeArea(
      child: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _loadHistoryRecords,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 120),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _HistoryHeader(onBack: widget.onBack),
              _SegmentedControl(
                selectedIndex: _selectedIndex,
                labels: const ['日', '周', '月'],
                onChanged: (index) => setState(() => _selectedIndex = index),
              ),
              const SizedBox(height: 8),
              if (_isLoading)
                const Padding(
                  padding: EdgeInsets.only(top: 80),
                  child: Center(
                    child: CircularProgressIndicator(color: AppColors.primary),
                  ),
                )
              else if (_loadError != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceDark,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.white.withOpacity(0.06)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _loadError!,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextButton(
                          onPressed: _loadHistoryRecords,
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.primary,
                          ),
                          child: const Text('重试'),
                        ),
                      ],
                    ),
                  ),
                )
              else
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 280),
                  switchInCurve: Curves.easeInOut,
                  switchOutCurve: Curves.easeInOut,
                  transitionBuilder: (child, animation) {
                    final curved = CurvedAnimation(
                      parent: animation,
                      curve: Curves.easeInOut,
                    );
                    return FadeTransition(opacity: curved, child: child);
                  },
                  child: Column(
                    key: ValueKey<int>(_selectedIndex),
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: _WeightTrendCard(
                          values: viewData.weightValues,
                          labels: viewData.weightLabels,
                          currentWeight: viewData.currentWeight,
                          valueUnit: viewData.valueUnit,
                          weightDelta: viewData.weightDelta,
                          isDeltaDown: viewData.isDeltaDown,
                          insightTitle: viewData.insightTitle,
                          insightMessage: viewData.insightMessage,
                          onDetails: _openDetails,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: _BPTrendCard(
                          systolicValues: viewData.bpSystolicValues,
                          diastolicValues: viewData.bpDiastolicValues,
                          labels: viewData.bpLabels,
                          summary: viewData.bpSummary,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: _MetricsGrid(
                          activityValues: viewData.activityValues,
                          sleepValues: viewData.sleepValues,
                          activityFooter: viewData.activityFooter,
                          sleepFooter: viewData.sleepFooter,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: _WeeklySummaryCard(
                          title: viewData.title,
                          summary: viewData.summary,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HistoryViewData {
  const _HistoryViewData({
    required this.title,
    required this.summary,
    required this.insightTitle,
    required this.insightMessage,
    required this.weightValues,
    required this.weightLabels,
    required this.currentWeight,
    required this.valueUnit,
    required this.weightDelta,
    required this.isDeltaDown,
    required this.activityValues,
    required this.activityFooter,
    required this.sleepValues,
    required this.sleepFooter,
    this.bpSystolicValues = const [],
    this.bpDiastolicValues = const [],
    this.bpLabels = const [],
    this.bpSummary = '',
  });

  final String title;
  final String summary;
  final String insightTitle;
  final String insightMessage;
  final List<double> weightValues;
  final List<String> weightLabels;
  final String currentWeight;
  final String valueUnit;
  final String weightDelta;
  final bool isDeltaDown;
  final List<double> activityValues;
  final String activityFooter;
  final List<double> sleepValues;
  final String sleepFooter;
  final List<double> bpSystolicValues;
  final List<double> bpDiastolicValues;
  final List<String> bpLabels;
  final String bpSummary;
}

class _HistoryHeader extends StatelessWidget {
  const _HistoryHeader({required this.onBack});

  final VoidCallback onBack;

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
              onPressed: onBack,
              icon: const Icon(Icons.arrow_back_ios_new, size: 18),
            ),
          ),
          const Expanded(
            child: Text(
              '统计',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: 44),
        ],
      ),
    );
  }
}

class _SegmentedControl extends StatelessWidget {
  const _SegmentedControl({
    required this.selectedIndex,
    required this.labels,
    required this.onChanged,
  });

  final int selectedIndex;
  final List<String> labels;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      child: Container(
        height: 40,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: AppColors.surfaceCard,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withOpacity(0.06)),
        ),
        child: Row(
          children: List.generate(labels.length, (index) {
            final isSelected = index == selectedIndex;
            return Expanded(
              child: GestureDetector(
                onTap: () => onChanged(index),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: isSelected ? Colors.white : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    labels[index],
                    style: TextStyle(
                      color: isSelected
                          ? AppColors.backgroundDark
                          : Colors.white70,
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}

class _WeightTrendCard extends StatelessWidget {
  const _WeightTrendCard({
    required this.values,
    required this.labels,
    required this.currentWeight,
    required this.valueUnit,
    required this.weightDelta,
    required this.isDeltaDown,
    required this.insightTitle,
    required this.insightMessage,
    this.onDetails,
  });

  final List<double> values;
  final List<String> labels;
  final String currentWeight;
  final String valueUnit;
  final String weightDelta;
  final bool isDeltaDown;
  final String insightTitle;
  final String insightMessage;
  final VoidCallback? onDetails;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceDark,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withOpacity(0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('空腹糖分',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              if (onDetails != null)
                TextButton(
                  onPressed: onDetails,
                  style: TextButton.styleFrom(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    foregroundColor: AppColors.primary,
                  ),
                  child: const Text('详情',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                )
              else
                const SizedBox(width: 36),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Text(currentWeight,
                  style: const TextStyle(
                      fontSize: 28, fontWeight: FontWeight.w800)),
              const SizedBox(width: 6),
              Text(
                valueUnit,
                style: const TextStyle(color: Colors.white54, fontSize: 14),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: (isDeltaDown
                          ? const Color(0xFFFA5538)
                          : const Color(0xFF13EC5B))
                      .withOpacity(0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  children: [
                    Icon(
                      isDeltaDown ? Icons.trending_down : Icons.trending_up,
                      size: 14,
                      color: isDeltaDown
                          ? const Color(0xFFFA5538)
                          : const Color(0xFF13EC5B),
                    ),
                    const SizedBox(width: 2),
                    Text(weightDelta,
                        style: TextStyle(
                            color: isDeltaDown
                                ? const Color(0xFFFA5538)
                                : const Color(0xFF13EC5B),
                            fontSize: 11,
                            fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _TrendChart(values: values),
          const SizedBox(height: 12),
          _TrendLabels(labels: labels),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.04),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white.withOpacity(0.06)),
            ),
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 14,
                  backgroundColor: Color(0x3313EC5B),
                  child: Icon(Icons.auto_awesome,
                      color: AppColors.primary, size: 14),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(insightTitle,
                          style: const TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(insightMessage,
                          style: const TextStyle(
                              color: Colors.white60, fontSize: 11)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TrendChart extends StatelessWidget {
  const _TrendChart({required this.values});

  final List<double> values;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 140,
      child: CustomPaint(
        painter: _TrendChartPainter(values: values),
        size: Size.infinite,
      ),
    );
  }
}

class _TrendChartPainter extends CustomPainter {
  _TrendChartPainter({required this.values});

  final List<double> values;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    const padding = 6.0;
    final minValue = values.reduce(math.min).toDouble();
    final maxValue = values.reduce(math.max).toDouble();
    final range = maxValue - minValue == 0 ? 1.0 : maxValue - minValue;
    final usableWidth = size.width - padding * 2;
    final usableHeight = size.height - padding * 2;
    final stepX = usableWidth / (values.length - 1);

    final points = <Offset>[];
    for (var i = 0; i < values.length; i++) {
      final x = padding + stepX * i;
      final normalized = (values[i] - minValue) / range;
      final y = padding + (1 - normalized) * usableHeight;
      points.add(Offset(x, y));
    }

    final linePath = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      linePath.lineTo(point.dx, point.dy);
    }

    final fillPath = Path.from(linePath)
      ..lineTo(points.last.dx, size.height - padding)
      ..lineTo(points.first.dx, size.height - padding)
      ..close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          AppColors.primary.withOpacity(0.25),
          AppColors.primary.withOpacity(0.02),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    final linePaint = Paint()
      ..color = AppColors.primary
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawPath(fillPath, fillPaint);
    canvas.drawPath(linePath, linePaint);
  }

  @override
  bool shouldRepaint(covariant _TrendChartPainter oldDelegate) {
    return oldDelegate.values != values;
  }
}

class _TrendLabels extends StatelessWidget {
  const _TrendLabels({required this.labels});

  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: labels
          .map((label) => Text(label,
              style: const TextStyle(color: Colors.white54, fontSize: 11)))
          .toList(),
    );
  }
}

class _MetricsGrid extends StatelessWidget {
  const _MetricsGrid({
    required this.activityValues,
    required this.sleepValues,
    required this.activityFooter,
    required this.sleepFooter,
  });

  final List<double> activityValues;
  final List<double> sleepValues;
  final String activityFooter;
  final String sleepFooter;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _MetricCard(
          metricType: _MetricType.activity,
          title: '活动',
          subtitle: '千卡趋势',
          icon: Icons.directions_run,
          iconColor: Color(0xFF60A5FA),
          values: activityValues,
          footer: activityFooter,
        ),
        const SizedBox(height: 12),
        _MetricCard(
          metricType: _MetricType.hydration,
          title: '饮水',
          subtitle: '升 (L)',
          icon: Icons.water_drop,
          iconColor: Color(0xFF22D3EE),
          values: sleepValues,
          footer: sleepFooter,
        ),
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.metricType,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.iconColor,
    required this.values,
    this.footer,
  });

  final _MetricType metricType;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color iconColor;
  final List<double> values;
  final String? footer;

  @override
  Widget build(BuildContext context) {
    final highlight = values.reduce(math.max).toDouble();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceDark,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withOpacity(0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(subtitle,
                      style:
                          const TextStyle(color: Colors.white54, fontSize: 11)),
                ],
              ),
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: iconColor.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: iconColor),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 90,
            child: _BarChart(
              metricType: metricType,
              values: values,
              highlight: highlight,
            ),
          ),
          const SizedBox(height: 8),
          _MetricLegend(metricType: metricType),
          const SizedBox(height: 12),
          Text(
            footer ?? '周二是你最活跃的一天。',
            style: const TextStyle(color: Colors.white60, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _BarChart extends StatelessWidget {
  const _BarChart({
    required this.metricType,
    required this.values,
    required this.highlight,
  });

  final _MetricType metricType;
  final List<double> values;
  final double highlight;

  Color _activityColor({
    required double value,
    required double maxValue,
    required int count,
  }) {
    if (count <= 1) {
      if (value > 1200) return const Color(0xFFEF4444);
      if (value > 800) return const Color(0xFFF59E0B);
      if (value >= 350) return AppColors.primary;
      if (value >= 150) return const Color(0xFF38BDF8);
      return const Color(0xFF64748B);
    }

    final ratio = maxValue <= 0 ? 0.0 : (value / maxValue).clamp(0.0, 1.0);
    if (ratio >= 0.9) return const Color(0xFFEF4444);
    if (ratio >= 0.72) return const Color(0xFFF59E0B);
    if (ratio >= 0.45) return AppColors.primary;
    if (ratio >= 0.2) return const Color(0xFF38BDF8);
    return const Color(0xFF64748B);
  }

  Color _hydrationColor({
    required double value,
    required double maxValue,
    required int count,
  }) {
    if (count <= 1) {
      if (value > 4.5) return const Color(0xFFEF4444);
      if (value > 3.2) return const Color(0xFFF59E0B);
      if (value >= 1.6) return AppColors.primary;
      if (value >= 0.8) return const Color(0xFF38BDF8);
      return const Color(0xFF64748B);
    }

    final ratio = maxValue <= 0 ? 0.0 : (value / maxValue).clamp(0.0, 1.0);
    if (ratio >= 0.92) return const Color(0xFFF59E0B);
    if (ratio >= 0.65) return AppColors.primary;
    if (ratio >= 0.35) return const Color(0xFF38BDF8);
    return const Color(0xFF64748B);
  }

  Color _barColor({
    required double value,
    required double maxValue,
    required int count,
    required bool isHighlight,
  }) {
    final base = metricType == _MetricType.activity
        ? _activityColor(value: value, maxValue: maxValue, count: count)
        : _hydrationColor(value: value, maxValue: maxValue, count: count);
    if (isHighlight) return base;
    return base.withOpacity(0.35);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxValue = values.reduce(math.max).toDouble();
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: values.map((value) {
            final height = maxValue == 0
                ? 0.0
                : (value / maxValue) * constraints.maxHeight;
            final isHighlight = value == highlight;
            return Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Container(
                  height: height,
                  decoration: BoxDecoration(
                    color: _barColor(
                      value: value,
                      maxValue: maxValue,
                      count: values.length,
                      isHighlight: isHighlight,
                    ),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }
}

enum _MetricType {
  activity,
  hydration,
}

class _MetricLegend extends StatelessWidget {
  const _MetricLegend({required this.metricType});

  final _MetricType metricType;

  @override
  Widget build(BuildContext context) {
    final labels = metricType == _MetricType.activity
        ? const ['低', '达标', '偏高', '过高']
        : const ['偏少', '达标', '偏高', '过高'];
    final colors = const [
      Color(0xFF38BDF8),
      AppColors.primary,
      Color(0xFFF59E0B),
      Color(0xFFEF4444),
    ];

    return Row(
      children: List.generate(labels.length, (index) {
        return Expanded(
          child: Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: colors[index],
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  labels[index],
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white54, fontSize: 10),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}

class _WeeklySummaryCard extends StatelessWidget {
  const _WeeklySummaryCard({required this.title, required this.summary});

  final String title;
  final String summary;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.primary.withOpacity(0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.primary.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: AppColors.primary,
            child: Icon(Icons.auto_awesome,
                color: AppColors.backgroundDark, size: 20),
          ),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(summary,
                    style:
                        const TextStyle(color: Colors.white70, fontSize: 11)),
              ],
            ),
          ),
          Icon(Icons.arrow_forward_ios, size: 14, color: Colors.white54),
        ],
      ),
    );
  }
}

class _BPTrendCard extends StatelessWidget {
  const _BPTrendCard({
    required this.systolicValues,
    required this.diastolicValues,
    required this.labels,
    required this.summary,
  });

  final List<double> systolicValues;
  final List<double> diastolicValues;
  final List<String> labels;
  final String summary;

  @override
  Widget build(BuildContext context) {
    final hasData = systolicValues.any((v) => v > 0);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceDark,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withOpacity(0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('血压趋势',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          if (!hasData)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text('暂无血压记录',
                    style: TextStyle(color: Colors.white54, fontSize: 13)),
              ),
            )
          else ...[
            SizedBox(
              height: 140,
              child: CustomPaint(
                painter: _BPTrendChartPainter(
                  systolicValues: systolicValues,
                  diastolicValues: diastolicValues,
                ),
                size: Size.infinite,
              ),
            ),
            const SizedBox(height: 12),
            if (labels.isNotEmpty)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: labels
                    .map((label) => Text(label,
                        style: const TextStyle(
                            color: Colors.white54, fontSize: 11)))
                    .toList(),
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                _BPLegendDot(color: const Color(0xFFEF4444), label: '收缩压'),
                const SizedBox(width: 16),
                _BPLegendDot(color: const Color(0xFF3B82F6), label: '舒张压'),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.04),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white.withOpacity(0.06)),
            ),
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 14,
                  backgroundColor: Color(0x33EF4444),
                  child:
                      Icon(Icons.favorite, color: Color(0xFFEF4444), size: 14),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(summary,
                      style:
                          const TextStyle(color: Colors.white60, fontSize: 11)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BPLegendDot extends StatelessWidget {
  const _BPLegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 4),
        Text(label,
            style: const TextStyle(color: Colors.white70, fontSize: 11)),
      ],
    );
  }
}

class _BPTrendChartPainter extends CustomPainter {
  _BPTrendChartPainter({
    required this.systolicValues,
    required this.diastolicValues,
  });

  final List<double> systolicValues;
  final List<double> diastolicValues;

  @override
  void paint(Canvas canvas, Size size) {
    final allValues = [...systolicValues, ...diastolicValues]
        .where((v) => v > 0)
        .toList();
    if (allValues.length < 2) return;

    const padding = 6.0;
    final minValue = allValues.reduce(math.min).toDouble();
    final maxValue = allValues.reduce(math.max).toDouble();
    final range = maxValue - minValue == 0 ? 1.0 : maxValue - minValue;
    final usableWidth = size.width - padding * 2;
    final usableHeight = size.height - padding * 2;

    _drawLine(
      canvas: canvas,
      values: systolicValues,
      color: const Color(0xFFEF4444),
      minValue: minValue,
      range: range,
      usableWidth: usableWidth,
      usableHeight: usableHeight,
      padding: padding,
      size: size,
    );

    _drawLine(
      canvas: canvas,
      values: diastolicValues,
      color: const Color(0xFF3B82F6),
      minValue: minValue,
      range: range,
      usableWidth: usableWidth,
      usableHeight: usableHeight,
      padding: padding,
      size: size,
    );
  }

  void _drawLine({
    required Canvas canvas,
    required List<double> values,
    required Color color,
    required double minValue,
    required double range,
    required double usableWidth,
    required double usableHeight,
    required double padding,
    required Size size,
  }) {
    final nonZero = values.where((v) => v > 0).toList();
    if (nonZero.length < 2) return;

    final stepX = usableWidth / (values.length - 1);
    final points = <Offset>[];
    for (var i = 0; i < values.length; i++) {
      if (values[i] <= 0) continue;
      final x = padding + stepX * i;
      final normalized = (values[i] - minValue) / range;
      final y = padding + (1 - normalized) * usableHeight;
      points.add(Offset(x, y));
    }

    if (points.length < 2) return;

    final linePath = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      linePath.lineTo(point.dx, point.dy);
    }

    final linePaint = Paint()
      ..color = color
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawPath(linePath, linePaint);
  }

  @override
  bool shouldRepaint(covariant _BPTrendChartPainter oldDelegate) {
    return oldDelegate.systolicValues != systolicValues ||
        oldDelegate.diastolicValues != diastolicValues;
  }
}
