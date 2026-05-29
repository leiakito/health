part of '../main.dart';

String _formatCount(int value) {
  final text = value.toString();
  return text.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
}

String _formatDistanceKm(double value) {
  if (value <= 0) return '0';
  final rounded = value.roundToDouble();
  if ((value - rounded).abs() < 0.05) {
    return rounded.toStringAsFixed(0);
  }
  return value.toStringAsFixed(1);
}

class _ActivityRecord {
  const _ActivityRecord({
    required this.steps,
    required this.minutes,
    required this.distanceKm,
  });

  final int steps;
  final int minutes;
  final double distanceKm;

  Map<String, dynamic> toMap() {
    return {
      'steps': steps,
      'minutes': minutes,
      'distanceKm': distanceKm,
    };
  }

  static int _toInt(dynamic raw) {
    if (raw is int) return raw;
    if (raw is double) return raw.round();
    if (raw is String) return int.tryParse(raw.trim()) ?? 0;
    return 0;
  }

  static _ActivityRecord fromRaw(dynamic raw) {
    if (raw is Map<String, dynamic>) {
      return _ActivityRecord(
        steps: _toInt(raw['steps']),
        minutes: _toInt(raw['minutes']),
        distanceKm: _DailyHealthRecordStore.asDouble(raw['distanceKm']),
      );
    }
    if (raw is Map) {
      return _ActivityRecord(
        steps: _toInt(raw['steps']),
        minutes: _toInt(raw['minutes']),
        distanceKm: _DailyHealthRecordStore.asDouble(raw['distanceKm']),
      );
    }
    return const _ActivityRecord(steps: 0, minutes: 0, distanceKm: 0);
  }
}

class _DailyHealthRecord {
  const _DailyHealthRecord({
    required this.dateKey,
    required this.dayStart,
    required this.activityType,
    required this.activityRecords,
    required this.steps,
    required this.minutes,
    required this.kcal,
    required this.waterLiters,
    required this.fastingGlucose,
    required this.systolic,
    required this.diastolic,
    required this.heartRate,
  });

  factory _DailyHealthRecord.empty(DateTime date) {
    final dayStart = _DailyHealthRecordStore.startOfDay(date);
    return _DailyHealthRecord(
      dateKey: _DailyHealthRecordStore.dateKeyOf(date),
      dayStart: dayStart,
      activityType: '散步',
      activityRecords: const {
        '散步': _ActivityRecord(steps: 0, minutes: 0, distanceKm: 0),
      },
      steps: 0,
      minutes: 0,
      kcal: 0,
      waterLiters: 0,
      fastingGlucose: 0,
      systolic: 0,
      diastolic: 0,
      heartRate: 0,
    );
  }

  factory _DailyHealthRecord.fromPocketBase(RecordModel record) {
    final data = record.toJson();
    final now = DateTime.now();
    final fallbackDateKey = _DailyHealthRecordStore.dateKeyOf(now);
    final fallbackDay = _DailyHealthRecordStore.startOfDay(now);
    final legacySteps = _DailyHealthRecordStore.asInt(data['steps']);
    final legacyMinutes = _DailyHealthRecordStore.asInt(data['minutes']);

    final rawRecords = data['activityRecords'];
    final parsedRecords = <String, _ActivityRecord>{};
    if (rawRecords is Map) {
      rawRecords.forEach((key, value) {
        final type = key.toString().trim();
        if (type.isEmpty) return;
        parsedRecords[type] = _ActivityRecord.fromRaw(value);
      });
    }

    final activityType = _DailyHealthRecordStore.asString(
      data['activityType'],
      fallback: '散步',
    );

    if (parsedRecords.isEmpty) {
      parsedRecords[activityType] = _ActivityRecord(
        steps: legacySteps,
        minutes: legacyMinutes,
        distanceKm: 0,
      );
    }

    final stepsFromRecords = parsedRecords.values
        .fold<int>(0, (sum, record) => sum + math.max(0, record.steps));
    final minutesFromRecords = parsedRecords.values
        .fold<int>(0, (sum, record) => sum + math.max(0, record.minutes));

    final steps = _DailyHealthRecordStore.asInt(
      data['steps'],
      fallback: stepsFromRecords,
    );
    final minutes = _DailyHealthRecordStore.asInt(
      data['minutes'],
      fallback: minutesFromRecords,
    );
    final kcal = _DailyHealthRecordStore.asInt(
      data['kcal'],
      fallback: ((steps * 0.04) + (minutes * 3.5)).round(),
    );

    return _DailyHealthRecord(
      dateKey: _DailyHealthRecordStore.asString(
        data['dateKey'],
        fallback: record.id.trim().isEmpty ? fallbackDateKey : record.id,
      ),
      dayStart: _DailyHealthRecordStore.asDateTime(
        data['dayStartAt'],
        fallback: fallbackDay,
      ),
      activityType: activityType,
      activityRecords: parsedRecords,
      steps: steps,
      minutes: minutes,
      kcal: kcal,
      waterLiters: _DailyHealthRecordStore.asDouble(data['waterLiters']),
      fastingGlucose: _DailyHealthRecordStore.asDouble(data['fastingGlucose']),
      systolic: _DailyHealthRecordStore.asInt(data['systolic']),
      diastolic: _DailyHealthRecordStore.asInt(data['diastolic']),
      heartRate: _DailyHealthRecordStore.asInt(data['heartRate']),
    );
  }

  final String dateKey;
  final DateTime dayStart;
  final String activityType;
  final Map<String, _ActivityRecord> activityRecords;
  final int steps;
  final int minutes;
  final int kcal;
  final double waterLiters;
  final double fastingGlucose;
  final int systolic;
  final int diastolic;
  final int heartRate;

  Map<String, dynamic> toPocketBaseBody() {
    return {
      'dateKey': dateKey,
      'dayStartAt': dayStart.toIso8601String(),
      'activityType': activityType,
      'activityRecords':
          activityRecords.map((key, value) => MapEntry(key, value.toMap())),
      'steps': steps,
      'minutes': minutes,
      'kcal': kcal,
      'waterLiters': waterLiters,
      'fastingGlucose': fastingGlucose,
      'systolic': systolic,
      'diastolic': diastolic,
      'heartRate': heartRate,
    };
  }
}

class _DailyHealthRecordStore {
  static const _recordsCollection = 'daily_health_records';

  static DateTime startOfDay(DateTime date) {
    return DateTime(date.year, date.month, date.day);
  }

  static String dateKeyOf(DateTime date) {
    final day = startOfDay(date);
    final month = day.month.toString().padLeft(2, '0');
    final dayText = day.day.toString().padLeft(2, '0');
    return '${day.year}-$month-$dayText';
  }

  /// 返回 true 表示已同步到云端，false 表示跳过（未登录或管理员）
  static Future<bool> save(_DailyHealthRecord record) async {
    final authRecord = pb.authStore.record;
    if (authRecord == null) {
      debugPrint('保存失败: 用户未登录');
      return false;
    }

    final isAdmin = await _AuthLocalStorage.isAdmin();
    if (isAdmin) {
      debugPrint('保存跳过: 管理员账号不保存个人健康数据');
      return false;
    }

    final userId = authRecord.id;
    debugPrint('保存记录到 PocketBase: daily_health_records, user=$userId, dateKey=${record.dateKey}');

    final body = record.toPocketBaseBody();

    await _withRetry(() async {
      // 先查询是否已存在该日期的记录
      try {
        final existing = await pb
            .collection(_recordsCollection)
            .getFirstListItem('user="$userId" && dateKey="${record.dateKey}"');
        // 存在则更新
        await pb.collection(_recordsCollection).update(existing.id, body: body);
      } on ClientException catch (e) {
        if (e.statusCode == 404) {
          // 不存在则创建
          final createBody = Map<String, dynamic>.from(body);
          createBody['user'] = userId;
          await pb.collection(_recordsCollection).create(body: createBody);
        } else {
          rethrow;
        }
      }
    });

    debugPrint('PocketBase 保存成功: ${record.dateKey}');
    return true;
  }

  static Future<_DailyHealthRecord?> loadByDate(DateTime date) async {
    final authRecord = pb.authStore.record;
    if (authRecord == null) return null;
    if (await _AuthLocalStorage.isAdmin()) return null;
    final userId = authRecord.id;
    final dateKey = dateKeyOf(date);
    try {
      final record = await _withRetry(
        () => pb
            .collection(_recordsCollection)
            .getFirstListItem('user="$userId" && dateKey="$dateKey"'),
      );
      return _DailyHealthRecord.fromPocketBase(record);
    } on ClientException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }
  }

  static Future<List<_DailyHealthRecord>> loadRange({
    required DateTime start,
    required DateTime end,
  }) async {
    final authRecord = pb.authStore.record;
    if (authRecord == null) {
      debugPrint('loadRange: 用户未登录');
      return const [];
    }
    if (await _AuthLocalStorage.isAdmin()) {
      debugPrint('loadRange: 管理员跳过个人记录加载');
      return const [];
    }

    final userId = authRecord.id;
    final normalizedStart = startOfDay(start);
    final normalizedEnd = startOfDay(end);

    final filter =
        'user="$userId" && dayStartAt>="${normalizedStart.toIso8601String()}" && dayStartAt<"${normalizedEnd.toIso8601String()}"';

    final result = await _withRetry(
      () => pb.collection(_recordsCollection).getList(
        filter: filter,
        sort: 'dayStartAt',
        perPage: 100,
      ),
    );

    debugPrint('loadRange: 加载了 ${result.items.length} 条记录');

    final records = result.items
        .map((record) {
          try {
            final parsed = _DailyHealthRecord.fromPocketBase(record);
            debugPrint('成功解析记录: ${record.id}, 日期: ${parsed.dateKey}, 步数: ${parsed.steps}');
            return parsed;
          } catch (error) {
            debugPrint('解析记录失败 ${record.id}: $error');
            return null;
          }
        })
        .whereType<_DailyHealthRecord>()
        .toList()
      ..sort((a, b) => a.dayStart.compareTo(b.dayStart));

    debugPrint('loadRange: 返回 ${records.length} 条有效记录');
    if (records.isNotEmpty) {
      debugPrint('日期范围: ${records.first.dateKey} 到 ${records.last.dateKey}');
    }
    return records;
  }

  static String asString(dynamic raw, {required String fallback}) {
    final value = raw?.toString().trim() ?? '';
    if (value.isEmpty) return fallback;
    return value;
  }

  static int asInt(dynamic raw, {int fallback = 0}) {
    if (raw is int) return raw;
    if (raw is double) return raw.round();
    if (raw is String) return int.tryParse(raw.trim()) ?? fallback;
    return fallback;
  }

  static double asDouble(dynamic raw, {double fallback = 0}) {
    if (raw is double) return raw;
    if (raw is int) return raw.toDouble();
    if (raw is String) return double.tryParse(raw.trim()) ?? fallback;
    return fallback;
  }

  static DateTime asDateTime(dynamic raw, {required DateTime fallback}) {
    if (raw is DateTime) return startOfDay(raw);
    if (raw is int) {
      return startOfDay(DateTime.fromMillisecondsSinceEpoch(raw));
    }
    if (raw is String) {
      final parsed = DateTime.tryParse(raw);
      if (parsed != null) return startOfDay(parsed);
    }
    return fallback;
  }

  static Future<T> _withRetry<T>(Future<T> Function() task) async {
    const delays = <Duration>[
      Duration(milliseconds: 120),
      Duration(milliseconds: 300),
      Duration(milliseconds: 600),
    ];

    for (var attempt = 0; attempt <= delays.length; attempt++) {
      try {
        return await task();
      } catch (error) {
        final message = error.toString().toLowerCase();
        final isLocked = message.contains('database is locked') ||
            message.contains('sqlite_busy');
        final hasRetry = attempt < delays.length;
        if (!isLocked || !hasRetry) rethrow;
        await Future.delayed(delays[attempt]);
      }
    }

    throw StateError('Unexpected PocketBase retry state');
  }
}

class _HomeAiInsight {
  const _HomeAiInsight({
    required this.summary,
    required this.details,
    required this.generatedAt,
    required this.sourceLabel,
  });

  factory _HomeAiInsight.initial() {
    return _HomeAiInsight(
      summary: '点击“更新”生成 AI 洞察',
      details: 'AI 洞察仅在你点击更新后生成，不会自动刷新。',
      generatedAt: DateTime.now(),
      sourceLabel: '初始化',
    );
  }

  final String summary;
  final String details;
  final DateTime generatedAt;
  final String sourceLabel;
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  static const _stepGoal = 10000;
  static const _minuteGoal = 60;
  static const _kcalGoal = 600;
  static const _cyclingDistanceGoalKm = 20.0;
  static const _waterGoalLiters = 2.0;
  static const _defaultActivityType = '散步';
  static const _activityTypeOptions = <String>['跑步', '骑车', '散步'];

  static const _dailyDateKey = 'dashboard_daily_date_v1';
  static const _dailyActivityTypeKey = 'dashboard_daily_activity_type_v1';
  static const _dailyActivityRecordsKey = 'dashboard_daily_activity_records_v1';
  static const _dailyStepsKey = 'dashboard_daily_steps_v1';
  static const _dailyMinutesKey = 'dashboard_daily_minutes_v1';
  static const _dailyWaterKey = 'dashboard_daily_water_v1';
  static const _dailyFastingGlucoseKey = 'dashboard_daily_fasting_glucose_v1';
  static const _dailySystolicKey = 'dashboard_daily_systolic_v1';
  static const _dailyDiastolicKey = 'dashboard_daily_diastolic_v1';
  static const _dailyHeartRateKey = 'dashboard_daily_heart_rate_v1';

  String _activityType = _defaultActivityType;
  Map<String, _ActivityRecord> _todayActivityRecords = const {
    '跑步': _ActivityRecord(steps: 0, minutes: 0, distanceKm: 0),
    '骑车': _ActivityRecord(steps: 0, minutes: 0, distanceKm: 0),
    '散步': _ActivityRecord(steps: 0, minutes: 0, distanceKm: 0),
  };
  int _todaySteps = 0;
  int _todayMinutes = 0;
  double _todayWaterLiters = 0;
  double _todayFastingGlucose = 0;
  int _todaySystolic = 0;
  int _todayDiastolic = 0;
  int _todayHeartRate = 0;
  final http.Client _insightHttpClient = _createAppHttpClient();
  _HomeAiInsight _insight = _HomeAiInsight.initial();
  _UserMedicalProfile _medicalProfile = _UserMedicalProfileStore.current();
  bool _isInsightLoading = false;
  DateTime? _lastInsightAt;

  @override
  void initState() {
    super.initState();
    _restoreDailyMetrics();
    _loadProfileForHeader();
  }

  @override
  void dispose() {
    _insightHttpClient.close();
    super.dispose();
  }

  Future<void> _loadProfileForHeader() async {
    final profile = await _UserMedicalProfileStore.load(forceRefresh: true);
    if (!mounted) return;
    setState(() => _medicalProfile = profile);
  }

  String _todayKey() {
    final now = DateTime.now();
    final month = now.month.toString().padLeft(2, '0');
    final day = now.day.toString().padLeft(2, '0');
    return '${now.year}-$month-$day';
  }

  String _resolvedUserName() {
    final profileName = _medicalProfile.name.trim();
    if (profileName.isNotEmpty &&
        profileName != _UserMedicalProfile.defaultName) {
      return profileName;
    }

    final authRecord = pb.authStore.record;
    final name = authRecord?.getStringValue('name') ?? '';
    if (name.isNotEmpty) return name;

    final email = authRecord?.getStringValue('email') ?? '';
    if (email.contains('@')) {
      return email.split('@').first;
    }

    return '用户';
  }

  String _normalizeActivityType(String raw) {
    final value = raw.trim();
    if (value == '走路') return '散步';
    if (_activityTypeOptions.contains(value)) return value;
    return _defaultActivityType;
  }

  bool _isCycling(String activityType) {
    return _normalizeActivityType(activityType) == '骑车';
  }

  Map<String, _ActivityRecord> _emptyActivityRecords() {
    return {
      for (final type in _activityTypeOptions)
        type: const _ActivityRecord(steps: 0, minutes: 0, distanceKm: 0),
    };
  }

  Map<String, _ActivityRecord> _normalizeActivityRecords(
    Map<String, _ActivityRecord> raw,
  ) {
    final normalized = _emptyActivityRecords();
    raw.forEach((type, record) {
      final key = _normalizeActivityType(type);
      final current = normalized[key]!;
      normalized[key] = _ActivityRecord(
        steps: math.max(0, current.steps + record.steps),
        minutes: math.max(0, current.minutes + record.minutes),
        distanceKm: math.max(0, current.distanceKm + record.distanceKm),
      );
    });
    return normalized;
  }

  Map<String, _ActivityRecord> _legacyActivityRecords({
    required String activityType,
    required int steps,
    required int minutes,
  }) {
    final records = _emptyActivityRecords();
    final key = _normalizeActivityType(activityType);
    records[key] = _ActivityRecord(
      steps: math.max(0, steps),
      minutes: math.max(0, minutes),
      distanceKm: 0,
    );
    return records;
  }

  Map<String, _ActivityRecord> _decodeActivityRecords(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return _emptyActivityRecords();
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return _emptyActivityRecords();
      final parsed = <String, _ActivityRecord>{};
      decoded.forEach((key, value) {
        final type = key.toString().trim();
        if (type.isEmpty) return;
        parsed[type] = _ActivityRecord.fromRaw(value);
      });
      return _normalizeActivityRecords(parsed);
    } catch (_) {
      return _emptyActivityRecords();
    }
  }

  String _encodeActivityRecords(Map<String, _ActivityRecord> records) {
    final payload = _normalizeActivityRecords(records)
        .map((key, value) => MapEntry(key, value.toMap()));
    return jsonEncode(payload);
  }

  int _sumSteps(Map<String, _ActivityRecord> records) {
    return records.values
        .fold<int>(0, (sum, record) => sum + math.max(0, record.steps));
  }

  int _sumMinutes(Map<String, _ActivityRecord> records) {
    return records.values
        .fold<int>(0, (sum, record) => sum + math.max(0, record.minutes));
  }

  _ActivityRecord _selectedActivityRecord() {
    return _todayActivityRecords[_activityType] ??
        const _ActivityRecord(steps: 0, minutes: 0, distanceKm: 0);
  }

  _ActivityRecord _activityRecordByType(String type) {
    final key = _normalizeActivityType(type);
    return _todayActivityRecords[key] ??
        const _ActivityRecord(steps: 0, minutes: 0, distanceKm: 0);
  }

  double _readPrefsDouble(SharedPreferences prefs, String key) {
    final value = prefs.get(key);
    if (value is num) return value.toDouble();
    return 0;
  }

  Future<void> _restoreDailyMetrics() async {
    final prefs = await SharedPreferences.getInstance();
    final today = _todayKey();
    final storedDate = prefs.getString(_dailyDateKey);

    if (storedDate != today) {
      await prefs.setString(_dailyDateKey, today);
      await prefs.setString(_dailyActivityTypeKey, _defaultActivityType);
      await prefs.setString(
        _dailyActivityRecordsKey,
        _encodeActivityRecords(
          _legacyActivityRecords(
              activityType: _defaultActivityType, steps: 0, minutes: 0),
        ),
      );
      await prefs.setInt(_dailyStepsKey, 0);
      await prefs.setInt(_dailyMinutesKey, 0);
      await prefs.setDouble(_dailyWaterKey, 0);
      await prefs.setDouble(_dailyFastingGlucoseKey, 0);
    }

    final selectedType = _normalizeActivityType(
      prefs.getString(_dailyActivityTypeKey) ?? _defaultActivityType,
    );
    final decodedRecords =
        _decodeActivityRecords(prefs.getString(_dailyActivityRecordsKey));
    final legacySteps = prefs.getInt(_dailyStepsKey) ?? 0;
    final legacyMinutes = prefs.getInt(_dailyMinutesKey) ?? 0;
    final hasRecordData = decodedRecords.values.any(
      (record) =>
          record.steps > 0 || record.minutes > 0 || record.distanceKm > 0,
    );
    final normalizedRecords = hasRecordData
        ? decodedRecords
        : _legacyActivityRecords(
            activityType: selectedType,
            steps: legacySteps,
            minutes: legacyMinutes,
          );
    final totalSteps = _sumSteps(normalizedRecords);
    final totalMinutes = _sumMinutes(normalizedRecords);

    if (!mounted) return;
    setState(() {
      _activityType = selectedType;
      _todayActivityRecords = normalizedRecords;
      _todaySteps = totalSteps;
      _todayMinutes = totalMinutes;
      _todayWaterLiters = _readPrefsDouble(prefs, _dailyWaterKey);
      _todayFastingGlucose = _readPrefsDouble(prefs, _dailyFastingGlucoseKey);
      _todaySystolic = prefs.getInt(_dailySystolicKey) ?? 0;
      _todayDiastolic = prefs.getInt(_dailyDiastolicKey) ?? 0;
      _todayHeartRate = prefs.getInt(_dailyHeartRateKey) ?? 0;
    });

    await _syncTodayWithCloud();
  }

  Future<void> _persistDailyMetrics() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_dailyDateKey, _todayKey());
    await prefs.setString(_dailyActivityTypeKey, _activityType);
    await prefs.setString(
      _dailyActivityRecordsKey,
      _encodeActivityRecords(_todayActivityRecords),
    );
    await prefs.setInt(_dailyStepsKey, _todaySteps);
    await prefs.setInt(_dailyMinutesKey, _todayMinutes);
    await prefs.setDouble(_dailyWaterKey, _todayWaterLiters);
    await prefs.setDouble(_dailyFastingGlucoseKey, _todayFastingGlucose);
    await prefs.setInt(_dailySystolicKey, _todaySystolic);
    await prefs.setInt(_dailyDiastolicKey, _todayDiastolic);
    await prefs.setInt(_dailyHeartRateKey, _todayHeartRate);
  }

  int get _todayKcal => ((_todaySteps * 0.04) + (_todayMinutes * 3.5)).round();

  int _kcalFromRecord(_ActivityRecord record) {
    return ((record.steps * 0.04) + (record.minutes * 3.5)).round();
  }

  double _progress(int current, int target) {
    if (target <= 0) return 0;
    return (current / target).clamp(0.0, 1.0);
  }

  double _progressDouble(double current, double target) {
    if (target <= 0) return 0;
    return (current / target).clamp(0.0, 1.0);
  }

  void _showHint(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text)),
    );
  }

  _DailyHealthRecord _currentDailyRecord() {
    final now = DateTime.now();
    return _DailyHealthRecord(
      dateKey: _DailyHealthRecordStore.dateKeyOf(now),
      dayStart: _DailyHealthRecordStore.startOfDay(now),
      activityType: _normalizeActivityType(_activityType),
      activityRecords: _normalizeActivityRecords(_todayActivityRecords),
      steps: _todaySteps,
      minutes: _todayMinutes,
      kcal: _todayKcal,
      waterLiters: _todayWaterLiters,
      fastingGlucose: _todayFastingGlucose,
      systolic: _todaySystolic,
      diastolic: _todayDiastolic,
      heartRate: _todayHeartRate,
    );
  }

  bool _hasAnyTodayData() {
    final hasDistance = _todayActivityRecords.values.any(
      (record) => record.distanceKm > 0,
    );
    return _todaySteps > 0 ||
        _todayMinutes > 0 ||
        hasDistance ||
        _todayWaterLiters > 0 ||
        _todayFastingGlucose > 0 ||
        _todaySystolic > 0 ||
        _todayDiastolic > 0 ||
        _todayHeartRate > 0;
  }

  Future<bool> _syncCurrentRecordToCloud() async {
    try {
      final record = _currentDailyRecord();
      debugPrint('准备同步到云端: ${record.dateKey}, 步数=${record.steps}, 糖分=${record.fastingGlucose}');
      final saved = await _DailyHealthRecordStore.save(record);
      debugPrint(saved ? '云端同步成功: ${record.dateKey}' : '云端同步跳过: ${record.dateKey}');
      return saved;
    } catch (error) {
      debugPrint('云端同步失败: $error');
      return false;
    }
  }

  Future<void> _syncTodayWithCloud() async {
    try {
      final remote = await _DailyHealthRecordStore.loadByDate(DateTime.now());
      if (remote == null) {
        if (_hasAnyTodayData()) {
          await _syncCurrentRecordToCloud();
        }
        return;
      }

      if (!mounted) return;
      final remoteRecords = _normalizeActivityRecords(remote.activityRecords);
      setState(() {
        _activityType = _normalizeActivityType(remote.activityType);
        _todayActivityRecords = remoteRecords;
        _todaySteps = _sumSteps(remoteRecords);
        _todayMinutes = _sumMinutes(remoteRecords);
        _todayWaterLiters = remote.waterLiters;
        _todayFastingGlucose = remote.fastingGlucose;
        _todaySystolic = remote.systolic;
        _todayDiastolic = remote.diastolic;
        _todayHeartRate = remote.heartRate;
      });
      await _persistDailyMetrics();
    } catch (_) {
      // Keep local data when cloud sync fails.
    }
  }

  Future<void> _applyDailyRecord(
    _DailyHealthRecordInput input, {
    required String successText,
  }) async {
    final selectedType = _normalizeActivityType(input.activityType);
    final nextRecords = _normalizeActivityRecords(_todayActivityRecords);
    nextRecords[selectedType] = _ActivityRecord(
      steps: input.steps,
      minutes: input.minutes,
      distanceKm: input.distanceKm,
    );
    final nextSteps = _sumSteps(nextRecords);
    final nextMinutes = _sumMinutes(nextRecords);

    setState(() {
      _activityType = selectedType;
      _todayActivityRecords = nextRecords;
      _todaySteps = nextSteps;
      _todayMinutes = nextMinutes;
      _todayFastingGlucose = input.fastingGlucose;
      _todayWaterLiters = input.waterLiters;
      if (input.systolic > 0) _todaySystolic = input.systolic;
      if (input.diastolic > 0) _todayDiastolic = input.diastolic;
      if (input.heartRate > 0) _todayHeartRate = input.heartRate;
    });
    await _persistDailyMetrics();
    final synced = await _syncCurrentRecordToCloud();
    _showHint(synced ? successText : '$successText（云端同步失败）');
  }

  String get _resolvedDeepSeekApiKey {
    final envValue = _DeepSeekConfig.apiKeyFromEnv.trim();
    if (envValue.isNotEmpty) return envValue;
    return _DeepSeekConfig.apiKey.trim();
  }

  String _formatInsightTime(DateTime time) {
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  String _insightSummaryFromText(String text) {
    final lines = text
        .replaceAll('\r', '')
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    if (lines.isEmpty) return '暂无洞察内容';
    final firstLine = lines.first.replaceFirst(RegExp(r'^[-*0-9.\s]+'), '');
    if (firstLine.length <= 60) return firstLine;
    return '${firstLine.substring(0, 60)}...';
  }

  Map<String, dynamic> _buildInsightPayload({
    required _UserMedicalProfile profile,
    required _DailyHealthRecord todayRecord,
    required List<_DailyHealthRecord> recentRecords,
  }) {
    final chronicText =
        profile.chronicHistory.isEmpty ? '无' : profile.chronicHistory.join('、');
    final allergyText =
        profile.allergyHistory.isEmpty ? '无' : profile.allergyHistory.join('、');

    return {
      'profile': {
        'name': profile.name,
        'age': profile.age,
        'gender': profile.gender,
        'heightCm': profile.heightCm,
        'weightKg': profile.weightKg,
        'chronicHistory': chronicText,
        'allergyHistory': allergyText,
      },
      'todayRecord': {
        'dateKey': todayRecord.dateKey,
        'activityType': todayRecord.activityType,
        'activityRecords': todayRecord.activityRecords
            .map((key, value) => MapEntry(key, value.toMap())),
        'steps': todayRecord.steps,
        'minutes': todayRecord.minutes,
        'kcal': todayRecord.kcal,
        'waterLiters': todayRecord.waterLiters,
        'fastingGlucose': todayRecord.fastingGlucose,
        'systolic': todayRecord.systolic,
        'diastolic': todayRecord.diastolic,
        'heartRate': todayRecord.heartRate,
      },
      'recentDailyRecords': recentRecords
          .map((record) => {
                'dateKey': record.dateKey,
                'activityType': record.activityType,
                'activityRecords': record.activityRecords
                    .map((key, value) => MapEntry(key, value.toMap())),
                'steps': record.steps,
                'minutes': record.minutes,
                'kcal': record.kcal,
                'waterLiters': record.waterLiters,
                'fastingGlucose': record.fastingGlucose,
                'systolic': record.systolic,
                'diastolic': record.diastolic,
                'heartRate': record.heartRate,
              })
          .toList(),
    };
  }

  Future<String> _requestDeepSeekInsight({
    required _UserMedicalProfile profile,
    required _DailyHealthRecord todayRecord,
    required List<_DailyHealthRecord> recentRecords,
  }) async {
    final apiKey = _resolvedDeepSeekApiKey;
    if (apiKey.isEmpty) {
      throw Exception('DeepSeek API Key 未配置');
    }

    final payload = _buildInsightPayload(
      profile: profile,
      todayRecord: todayRecord,
      recentRecords: recentRecords,
    );
    final userPrompt = '请基于以下健康数据生成“AI洞察”。输出中文，按下面结构：\n'
        '1) 总结（不超过50字）\n'
        '2) 主要风险（不超过3点）\n'
        '3) 今日建议（3条）\n'
        '避免给出明确医疗诊断，不编造不存在的数据。\n'
        '数据JSON：${jsonEncode(payload)}';

    final body = {
      'model': _DeepSeekConfig.model,
      'messages': [
        {
          'role': 'system',
          'content': _DeepSeekConfig.systemPrompt,
        },
        {
          'role': 'user',
          'content': userPrompt,
        },
      ],
      'temperature': 0.35,
      'stream': false,
    };

    final response = await _insightHttpClient
        .post(
          Uri.parse(_DeepSeekConfig.endpoint),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $apiKey',
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 35));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = _extractDeepSeekError(response.body);
      throw Exception('请求失败(${response.statusCode}): $message');
    }

    return _extractDeepSeekReply(response.body);
  }

  String _extractDeepSeekReply(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw Exception('响应格式错误');
    }

    final choices = decoded['choices'];
    if (choices is! List || choices.isEmpty) {
      throw Exception('未返回有效回复');
    }
    final first = choices.first;
    if (first is! Map<String, dynamic>) {
      throw Exception('响应格式错误');
    }
    final message = first['message'];
    if (message is! Map<String, dynamic>) {
      throw Exception('响应格式错误');
    }
    final content = message['content'];
    if (content is String && content.trim().isNotEmpty) {
      return content.trim();
    }
    if (content is List) {
      final merged = content
          .whereType<Map>()
          .map((item) => item['text']?.toString() ?? '')
          .join()
          .trim();
      if (merged.isNotEmpty) return merged;
    }
    throw Exception('回复内容为空');
  }

  String _extractDeepSeekError(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final error = decoded['error'];
        if (error is Map<String, dynamic>) {
          final message = error['message']?.toString().trim() ?? '';
          if (message.isNotEmpty) return message;
        }
        final message = decoded['message']?.toString().trim() ?? '';
        if (message.isNotEmpty) return message;
      }
    } catch (_) {
      // ignore parse errors
    }
    return raw.trim().isEmpty ? '未知错误' : raw.trim();
  }

  _HomeAiInsight _buildLocalInsight({
    required _UserMedicalProfile profile,
    required _DailyHealthRecord todayRecord,
    required List<_DailyHealthRecord> recentRecords,
  }) {
    final risks = <String>[];
    final suggestions = <String>[];

    if (todayRecord.kcal > 1200 ||
        todayRecord.steps > 20000 ||
        todayRecord.minutes > 150) {
      risks.add('今日运动负荷偏高，存在过度运动风险。');
      suggestions.add('适当降低强度，保证拉伸和恢复时长。');
    } else if (todayRecord.kcal < 180 && todayRecord.steps < 3000) {
      risks.add('今日活动量偏低。');
      suggestions.add('增加 20-30 分钟中低强度步行。');
    } else {
      risks.add('今日活动量总体在可接受范围。');
      suggestions.add('维持当前活动节奏，关注体感恢复。');
    }

    if (todayRecord.waterLiters < 1.2) {
      risks.add('饮水偏少，可能影响代谢与恢复。');
      suggestions.add('分时段补水，目标至少 1.6L。');
    } else if (todayRecord.waterLiters > 4.0) {
      risks.add('饮水量明显偏高，注意电解质平衡。');
      suggestions.add('避免短时间大量饮水，分次补充。');
    } else {
      suggestions.add('饮水量基本达标，继续保持规律补水。');
    }

    if (todayRecord.fastingGlucose > 7.0) {
      risks.add('空腹糖分偏高，需要重点关注。');
      suggestions.add('控制精制碳水摄入并观察连续变化。');
    } else if (todayRecord.fastingGlucose > 0 &&
        todayRecord.fastingGlucose < 3.9) {
      risks.add('空腹糖分偏低，需关注能量摄入。');
      suggestions.add('按需补充碳水，避免空腹高强度运动。');
    }

    final chronicText =
        profile.chronicHistory.isEmpty ? '无' : profile.chronicHistory.join('、');
    final allergyText =
        profile.allergyHistory.isEmpty ? '无' : profile.allergyHistory.join('、');

    final trendRecords = recentRecords
        .where((item) => item.fastingGlucose > 0)
        .toList()
      ..sort((a, b) => a.dayStart.compareTo(b.dayStart));
    String trendText = '近期趋势数据不足。';
    if (trendRecords.length >= 2) {
      final first = trendRecords.first.fastingGlucose;
      final last = trendRecords.last.fastingGlucose;
      final delta = last - first;
      final direction = delta >= 0 ? '上升' : '下降';
      trendText =
          '近${trendRecords.length}天空腹糖分${direction}${delta.abs().toStringAsFixed(1)} mmol/L。';
    }

    final summary = risks.first;
    final details = StringBuffer()
      ..writeln('总结：$summary')
      ..writeln()
      ..writeln('主要风险：')
      ..writeln(risks.map((item) => '- $item').join('\n'))
      ..writeln()
      ..writeln('今日建议：')
      ..writeln(suggestions.take(3).map((item) => '- $item').join('\n'))
      ..writeln()
      ..writeln('数据摘要：')
      ..writeln(
        '- 活动：${todayRecord.activityType} ${_formatCount(todayRecord.steps)}步，${todayRecord.minutes}分钟，${todayRecord.kcal}千卡',
      )
      ..writeln('- 饮水：${todayRecord.waterLiters.toStringAsFixed(1)}L')
      ..writeln(
        '- 空腹糖分：${todayRecord.fastingGlucose.toStringAsFixed(1)} mmol/L',
      )
      ..writeln('- 趋势：$trendText')
      ..writeln('- 慢性病史：$chronicText')
      ..writeln('- 过敏史：$allergyText');

    return _HomeAiInsight(
      summary: summary,
      details: details.toString().trim(),
      generatedAt: DateTime.now(),
      sourceLabel: '本地规则',
    );
  }

  Future<void> _refreshAiInsight({bool force = false}) async {
    if (_isInsightLoading) return;
    final now = DateTime.now();
    if (!force &&
        _lastInsightAt != null &&
        now.difference(_lastInsightAt!) < const Duration(seconds: 45)) {
      return;
    }

    setState(() => _isInsightLoading = true);

    var profile = _medicalProfile;
    var todayRecord = _currentDailyRecord();
    var recentRecords = <_DailyHealthRecord>[];

    try {
      profile = await _UserMedicalProfileStore.load();

      final end = _DailyHealthRecordStore.startOfDay(now).add(
        const Duration(days: 1),
      );
      final start = end.subtract(const Duration(days: 7));
      recentRecords = await _DailyHealthRecordStore.loadRange(
        start: start,
        end: end,
      );

      final todayKey = _DailyHealthRecordStore.dateKeyOf(now);
      for (final record in recentRecords) {
        if (record.dateKey == todayKey) {
          todayRecord = record;
          break;
        }
      }

      final insightText = await _requestDeepSeekInsight(
        profile: profile,
        todayRecord: todayRecord,
        recentRecords: recentRecords,
      );
      if (!mounted) return;

      setState(() {
        _medicalProfile = profile;
        _insight = _HomeAiInsight(
          summary: _insightSummaryFromText(insightText),
          details: insightText,
          generatedAt: now,
          sourceLabel: 'DeepSeek',
        );
        _isInsightLoading = false;
        _lastInsightAt = now;
      });
    } catch (_) {
      final fallback = _buildLocalInsight(
        profile: profile,
        todayRecord: todayRecord,
        recentRecords: recentRecords,
      );
      if (!mounted) return;

      setState(() {
        _medicalProfile = profile;
        _insight = fallback;
        _isInsightLoading = false;
        _lastInsightAt = now;
      });
    }
  }

  void _openInsightDetails() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppColors.surfaceDark,
          title: Row(
            children: [
              const Expanded(child: Text('AI 洞察详情')),
              Text(
                _insight.sourceLabel,
                style: const TextStyle(
                  color: AppColors.primary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: SelectableText(
                _insight.details,
                style: const TextStyle(color: Colors.white70, height: 1.45),
              ),
            ),
          ),
          actions: [
            Text(
              '更新时间 ${_formatInsightTime(_insight.generatedAt)}',
              style: const TextStyle(color: Colors.white54, fontSize: 11),
            ),
            const SizedBox(width: 6),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('关闭'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _selectActivityType(String type) async {
    final normalized = _normalizeActivityType(type);
    if (normalized == _activityType) return;
    setState(() => _activityType = normalized);
    await _persistDailyMetrics();
    await _syncCurrentRecordToCloud();
  }

  Future<void> _openExerciseEditor() async {
    final currentRecord = _selectedActivityRecord();
    String activity = _activityType;
    String stepText = '${currentRecord.steps}';
    String minuteText = '${currentRecord.minutes}';
    String distanceText = currentRecord.distanceKm > 0
        ? currentRecord.distanceKm.toStringAsFixed(1)
        : '';
    bool isCycling = _isCycling(activity);
    String? errorText;

    final result = await showDialog<_ExerciseInput>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              backgroundColor: AppColors.surfaceDark,
              title: const Text('记录今日运动'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: activity,
                      decoration: const InputDecoration(labelText: '运动项目'),
                      items: _activityTypeOptions
                          .map(
                            (item) => DropdownMenuItem(
                              value: item,
                              child: Text(item),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        if (value == null) return;
                        final record = _activityRecordByType(value);
                        final nextIsCycling = _isCycling(value);
                        setDialogState(() {
                          activity = value;
                          isCycling = nextIsCycling;
                          stepText = '${record.steps}';
                          minuteText = '${record.minutes}';
                          distanceText = record.distanceKm > 0
                              ? record.distanceKm.toStringAsFixed(1)
                              : '';
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    if (isCycling)
                      TextFormField(
                        key: ValueKey('exercise_distance_$activity'),
                        initialValue: distanceText,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: '当日距离(km)',
                          hintText: '例如 12.5',
                        ),
                        onChanged: (value) => distanceText = value,
                      )
                    else
                      TextFormField(
                        key: ValueKey('exercise_steps_$activity'),
                        initialValue: stepText,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: '当日步数',
                          hintText: '例如 7543',
                        ),
                        onChanged: (value) => stepText = value,
                      ),
                    const SizedBox(height: 12),
                    TextFormField(
                      key: ValueKey('exercise_minutes_$activity'),
                      initialValue: minuteText,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: '运动时间(分钟)',
                        hintText: '例如 40',
                      ),
                      onChanged: (value) => minuteText = value,
                    ),
                    if (errorText != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        errorText!,
                        style: const TextStyle(color: Colors.redAccent),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('取消'),
                ),
                TextButton(
                  onPressed: () {
                    final minutes = int.tryParse(minuteText.trim());
                    if (minutes == null || minutes < 0 || minutes > 1440) {
                      setDialogState(
                        () => errorText = '请输入有效数据：时间0-1440分钟',
                      );
                      return;
                    }

                    if (isCycling) {
                      final distance = double.tryParse(distanceText.trim());
                      if (distance == null || distance < 0 || distance > 500) {
                        setDialogState(
                          () => errorText = '请输入有效数据：距离0-500 km，时间0-1440分钟',
                        );
                        return;
                      }
                      Navigator.of(dialogContext).pop(
                        _ExerciseInput(
                          activityType: activity,
                          steps: 0,
                          minutes: minutes,
                          distanceKm: distance,
                        ),
                      );
                      return;
                    }

                    final steps = int.tryParse(stepText.trim());
                    if (steps == null || steps < 0 || steps > 200000) {
                      setDialogState(
                        () => errorText = '请输入有效数据：步数0-200000，时间0-1440分钟',
                      );
                      return;
                    }

                    Navigator.of(dialogContext).pop(
                      _ExerciseInput(
                        activityType: activity,
                        steps: steps,
                        minutes: minutes,
                        distanceKm: 0,
                      ),
                    );
                  },
                  child: const Text('保存'),
                ),
              ],
            );
          },
        );
      },
    );

    if (result == null) return;
    await _applyDailyRecord(
      _DailyHealthRecordInput(
        activityType: result.activityType,
        steps: result.steps,
        minutes: result.minutes,
        distanceKm: result.distanceKm,
        fastingGlucose: _todayFastingGlucose,
        waterLiters: _todayWaterLiters,
      ),
      successText: '今日运动已更新',
    );
  }

  Future<void> _openHydrationEditor() async {
    final selectedRecord = _selectedActivityRecord();
    String waterMlText = (_todayWaterLiters * 1000).round().toString();
    String? errorText;

    final result = await showDialog<double>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              backgroundColor: AppColors.surfaceDark,
              title: const Text('记录今日饮水'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextFormField(
                    initialValue: waterMlText,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: '饮水量(ml)',
                      hintText: '例如 1200',
                    ),
                    onChanged: (value) => waterMlText = value,
                  ),
                  if (errorText != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      errorText!,
                      style: const TextStyle(color: Colors.redAccent),
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('取消'),
                ),
                TextButton(
                  onPressed: () {
                    final waterMl = int.tryParse(waterMlText.trim());
                    if (waterMl == null || waterMl < 0 || waterMl > 10000) {
                      setDialogState(
                        () => errorText = '请输入有效数据：饮水量 0-10000 ml',
                      );
                      return;
                    }
                    Navigator.of(dialogContext).pop(waterMl / 1000);
                  },
                  child: const Text('保存'),
                ),
              ],
            );
          },
        );
      },
    );

    if (result == null) return;
    await _applyDailyRecord(
      _DailyHealthRecordInput(
        activityType: _activityType,
        steps: selectedRecord.steps,
        minutes: selectedRecord.minutes,
        distanceKm: selectedRecord.distanceKm,
        fastingGlucose: _todayFastingGlucose,
        waterLiters: result,
      ),
      successText: '今日饮水已更新',
    );
  }

  Future<void> _openFastingGlucoseEditor() async {
    final selectedRecord = _selectedActivityRecord();
    String glucoseText =
        _todayFastingGlucose > 0 ? _todayFastingGlucose.toStringAsFixed(1) : '';
    String? errorText;

    final result = await showDialog<double>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              backgroundColor: AppColors.surfaceDark,
              title: const Text('记录今日空腹糖分'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextFormField(
                    initialValue: glucoseText,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: '空腹糖分(mmol/L)',
                      hintText: '例如 5.4',
                    ),
                    onChanged: (value) => glucoseText = value,
                  ),
                  if (errorText != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      errorText!,
                      style: const TextStyle(color: Colors.redAccent),
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('取消'),
                ),
                TextButton(
                  onPressed: () {
                    final glucose = double.tryParse(glucoseText.trim());
                    if (glucose == null || glucose < 0 || glucose > 40) {
                      setDialogState(
                        () => errorText = '请输入有效数据：空腹糖分 0-40 mmol/L',
                      );
                      return;
                    }
                    Navigator.of(dialogContext).pop(glucose);
                  },
                  child: const Text('保存'),
                ),
              ],
            );
          },
        );
      },
    );

    if (result == null) return;
    await _applyDailyRecord(
      _DailyHealthRecordInput(
        activityType: _activityType,
        steps: selectedRecord.steps,
        minutes: selectedRecord.minutes,
        distanceKm: selectedRecord.distanceKm,
        fastingGlucose: result,
        waterLiters: _todayWaterLiters,
      ),
      successText: '今日空腹糖分已更新',
    );
  }

  Future<void> _openBloodPressureEditor() async {
    String systolicText = _todaySystolic > 0 ? '$_todaySystolic' : '';
    String diastolicText = _todayDiastolic > 0 ? '$_todayDiastolic' : '';
    String heartRateText = _todayHeartRate > 0 ? '$_todayHeartRate' : '';
    String? errorText;

    final result = await showDialog<_BloodPressureInput>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              backgroundColor: AppColors.surfaceDark,
              title: const Text('记录今日血压'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextFormField(
                      initialValue: systolicText,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: '收缩压(mmHg)',
                        hintText: '例如 120',
                      ),
                      onChanged: (value) => systolicText = value,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      initialValue: diastolicText,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: '舒张压(mmHg)',
                        hintText: '例如 80',
                      ),
                      onChanged: (value) => diastolicText = value,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      initialValue: heartRateText,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: '心率(bpm)',
                        hintText: '例如 72',
                      ),
                      onChanged: (value) => heartRateText = value,
                    ),
                    if (errorText != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        errorText!,
                        style: const TextStyle(color: Colors.redAccent),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('取消'),
                ),
                TextButton(
                  onPressed: () {
                    final systolic = int.tryParse(systolicText.trim());
                    final diastolic = int.tryParse(diastolicText.trim());
                    final heartRate = int.tryParse(heartRateText.trim());

                    if (systolic == null || systolic < 60 || systolic > 260 ||
                        diastolic == null || diastolic < 30 || diastolic > 160 ||
                        heartRate == null || heartRate < 30 || heartRate > 250) {
                      setDialogState(
                        () => errorText = '请输入有效数据：收缩压60-260，舒张压30-160，心率30-250',
                      );
                      return;
                    }

                    Navigator.of(dialogContext).pop(
                      _BloodPressureInput(
                        systolic: systolic,
                        diastolic: diastolic,
                        heartRate: heartRate,
                      ),
                    );
                  },
                  child: const Text('保存'),
                ),
              ],
            );
          },
        );
      },
    );

    if (result == null) return;
    setState(() {
      _todaySystolic = result.systolic;
      _todayDiastolic = result.diastolic;
      _todayHeartRate = result.heartRate;
    });
    await _persistDailyMetrics();
    final synced = await _syncCurrentRecordToCloud();
    _showHint(synced ? '今日血压已更新' : '今日血压已更新（云端同步失败）');
  }

  Future<void> _openDailyHealthRecordEditor() async {
    final currentRecord = _selectedActivityRecord();
    String activity = _activityType;
    String stepText = '${currentRecord.steps}';
    String minuteText = '${currentRecord.minutes}';
    String distanceText = currentRecord.distanceKm > 0
        ? currentRecord.distanceKm.toStringAsFixed(1)
        : '';
    bool isCycling = _isCycling(activity);
    String glucoseText =
        _todayFastingGlucose > 0 ? _todayFastingGlucose.toStringAsFixed(1) : '';
    String waterMlText = (_todayWaterLiters * 1000).round().toString();
    String systolicText = _todaySystolic > 0 ? '$_todaySystolic' : '';
    String diastolicText = _todayDiastolic > 0 ? '$_todayDiastolic' : '';
    String heartRateText = _todayHeartRate > 0 ? '$_todayHeartRate' : '';
    String? errorText;

    final result = await showDialog<_DailyHealthRecordInput>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              backgroundColor: AppColors.surfaceDark,
              title: const Text('记录今日健康数据'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: activity,
                      decoration: const InputDecoration(labelText: '运动项目'),
                      items: _activityTypeOptions
                          .map(
                            (item) => DropdownMenuItem(
                              value: item,
                              child: Text(item),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        if (value == null) return;
                        final record = _activityRecordByType(value);
                        final nextIsCycling = _isCycling(value);
                        setDialogState(() {
                          activity = value;
                          isCycling = nextIsCycling;
                          stepText = '${record.steps}';
                          minuteText = '${record.minutes}';
                          distanceText = record.distanceKm > 0
                              ? record.distanceKm.toStringAsFixed(1)
                              : '';
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    if (isCycling)
                      TextFormField(
                        key: ValueKey('daily_distance_$activity'),
                        initialValue: distanceText,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: '当日距离(km)',
                          hintText: '例如 12.5',
                        ),
                        onChanged: (value) => distanceText = value,
                      )
                    else
                      TextFormField(
                        key: ValueKey('daily_steps_$activity'),
                        initialValue: stepText,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: '当日步数',
                          hintText: '例如 7543',
                        ),
                        onChanged: (value) => stepText = value,
                      ),
                    const SizedBox(height: 12),
                    TextFormField(
                      key: ValueKey('daily_minutes_$activity'),
                      initialValue: minuteText,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: '运动时间(分钟)',
                        hintText: '例如 40',
                      ),
                      onChanged: (value) => minuteText = value,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      initialValue: glucoseText,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: '空腹糖分(mmol/L)',
                        hintText: '例如 5.4',
                      ),
                      onChanged: (value) => glucoseText = value,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      initialValue: waterMlText,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: '饮水量(ml)',
                        hintText: '例如 1200',
                      ),
                      onChanged: (value) => waterMlText = value,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      initialValue: systolicText,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: '收缩压(mmHg)',
                        hintText: '例如 120',
                      ),
                      onChanged: (value) => systolicText = value,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      initialValue: diastolicText,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: '舒张压(mmHg)',
                        hintText: '例如 80',
                      ),
                      onChanged: (value) => diastolicText = value,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      initialValue: heartRateText,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: '心率(bpm)',
                        hintText: '例如 72',
                      ),
                      onChanged: (value) => heartRateText = value,
                    ),
                    if (errorText != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        errorText!,
                        style: const TextStyle(color: Colors.redAccent),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('取消'),
                ),
                TextButton(
                  onPressed: () {
                    final minutes = int.tryParse(minuteText.trim());
                    final glucose = double.tryParse(glucoseText.trim());
                    final waterMl = int.tryParse(waterMlText.trim());
                    final systolic = int.tryParse(systolicText.trim());
                    final diastolic = int.tryParse(diastolicText.trim());
                    final heartRate = int.tryParse(heartRateText.trim());

                    if (minutes == null ||
                        glucose == null ||
                        waterMl == null ||
                        minutes < 0 ||
                        minutes > 1440 ||
                        glucose < 0 ||
                        glucose > 40 ||
                        waterMl < 0 ||
                        waterMl > 10000) {
                      setDialogState(
                        () => errorText =
                            '请输入有效数据：时间0-1440分钟，糖分0-40 mmol/L，饮水0-10000 ml',
                      );
                      return;
                    }

                    final hasBP = systolic != null || diastolic != null || heartRate != null;
                    if (hasBP) {
                      final s = systolic ?? 0;
                      final d = diastolic ?? 0;
                      final h = heartRate ?? 0;
                      if (s < 0 || s > 260 || d < 0 || d > 160 || h < 0 || h > 250) {
                        setDialogState(
                          () => errorText =
                              '请输入有效血压数据：收缩压0-260，舒张压0-160，心率0-250',
                        );
                        return;
                      }
                    }

                    if (isCycling) {
                      final distance = double.tryParse(distanceText.trim());
                      if (distance == null || distance < 0 || distance > 500) {
                        setDialogState(
                          () => errorText =
                              '请输入有效数据：骑车距离0-500km，时间0-1440分钟，糖分0-40 mmol/L，饮水0-10000 ml',
                        );
                        return;
                      }
                      Navigator.of(dialogContext).pop(
                        _DailyHealthRecordInput(
                          activityType: activity,
                          steps: 0,
                          minutes: minutes,
                          distanceKm: distance,
                          fastingGlucose: glucose,
                          waterLiters: waterMl / 1000,
                          systolic: systolic ?? 0,
                          diastolic: diastolic ?? 0,
                          heartRate: heartRate ?? 0,
                        ),
                      );
                      return;
                    }

                    final steps = int.tryParse(stepText.trim());
                    if (steps == null || steps < 0 || steps > 200000) {
                      setDialogState(
                        () => errorText =
                            '请输入有效数据：步数0-200000，时间0-1440分钟，糖分0-40 mmol/L，饮水0-10000 ml',
                      );
                      return;
                    }

                    Navigator.of(dialogContext).pop(
                      _DailyHealthRecordInput(
                        activityType: activity,
                        steps: steps,
                        minutes: minutes,
                        distanceKm: 0,
                        fastingGlucose: glucose,
                        waterLiters: waterMl / 1000,
                        systolic: systolic ?? 0,
                        diastolic: diastolic ?? 0,
                        heartRate: heartRate ?? 0,
                      ),
                    );
                  },
                  child: const Text('保存'),
                ),
              ],
            );
          },
        );
      },
    );

    if (result == null) return;
    await _applyDailyRecord(result, successText: '今日健康总记录已更新');
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final mediaPaddingBottom = MediaQuery.of(context).padding.bottom;
          final isDesktopLayout = _isMacOS || width >= 840;
          final fabBottomInset =
              (isDesktopLayout ? 20.0 : 96.0) + mediaPaddingBottom;
          final scrollBottomInset =
              (isDesktopLayout ? 120.0 : 180.0) + mediaPaddingBottom;
          final horizontalPadding = width < 360 ? 16.0 : 20.0;
          final gridHorizontalPadding = width < 360 ? 14.0 : 16.0;
          final activitySpacing = 12.0;
          final activityColumns = width < 360 ? 2 : 3;
          final activityCardWidth = (width -
                  gridHorizontalPadding * 2 -
                  activitySpacing * (activityColumns - 1)) /
              activityColumns;
          final isCompactActivity = width < 360;
          final vitalsCrossAxisCount =
              width >= 900 ? 4 : (width >= 700 ? 3 : 2);
          final vitalsChildAspectRatio =
              width >= 900 ? 1.2 : (width >= 700 ? 1.1 : 1.05);
          final selectedActivityRecord = _selectedActivityRecord();
          final userName = _resolvedUserName();
          final selectedActivityKcal = _kcalFromRecord(selectedActivityRecord);
          final selectedPrimaryProgress = _isCycling(_activityType)
              ? _progressDouble(
                  selectedActivityRecord.distanceKm, _cyclingDistanceGoalKm)
              : _progress(selectedActivityRecord.steps, _stepGoal);
          final selectedPrimaryValue = _isCycling(_activityType)
              ? _formatDistanceKm(selectedActivityRecord.distanceKm)
              : _formatCount(selectedActivityRecord.steps);
          final selectedPrimaryLabel = _isCycling(_activityType)
              ? '$_activityType距离(km)'
              : '$_activityType步数';
          final selectedPrimaryIcon = _isCycling(_activityType)
              ? Icons.directions_bike
              : (_activityType == '跑步'
                  ? Icons.directions_run
                  : Icons.directions_walk);

          return Stack(
            children: [
              SingleChildScrollView(
                padding: EdgeInsets.only(
                  bottom: scrollBottomInset,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _DashboardHeader(
                      horizontalPadding: horizontalPadding,
                      userName: userName,
                    ),
                    const SizedBox(height: 8),
                    _InsightCard(
                      horizontalPadding: horizontalPadding,
                      summary: _insight.summary,
                      sourceLabel: _insight.sourceLabel,
                      updatedAtLabel: _formatInsightTime(_insight.generatedAt),
                      isLoading: _isInsightLoading,
                      onTap: _openInsightDetails,
                      onRefresh: () => _refreshAiInsight(force: true),
                    ),
                    const SizedBox(height: 16),
                    Padding(
                      padding:
                          EdgeInsets.symmetric(horizontal: horizontalPadding),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            '每日活动',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          TextButton(
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => ActivityDetailsScreen(
                                    todayRecord: _currentDailyRecord(),
                                  ),
                                ),
                              );
                            },
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              foregroundColor: AppColors.primary,
                            ),
                            child: const Text(
                              '详情',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Padding(
                      padding: EdgeInsets.symmetric(
                          horizontal: gridHorizontalPadding),
                      child: Wrap(
                        spacing: activitySpacing,
                        runSpacing: activitySpacing,
                        children: [
                          SizedBox(
                            width: activityCardWidth,
                            child: ActivityRingCard(
                              progress: selectedPrimaryProgress,
                              color: AppColors.primary,
                              icon: selectedPrimaryIcon,
                              value: selectedPrimaryValue,
                              label: selectedPrimaryLabel,
                              ringSize: isCompactActivity ? 54 : 64,
                              iconSize: isCompactActivity ? 18 : 22,
                              padding:
                                  EdgeInsets.all(isCompactActivity ? 12 : 16),
                              valueFontSize: isCompactActivity ? 13 : 14,
                              labelFontSize: isCompactActivity ? 11 : 12,
                            ),
                          ),
                          SizedBox(
                            width: activityCardWidth,
                            child: ActivityRingCard(
                              progress:
                                  _progress(selectedActivityKcal, _kcalGoal),
                              color: const Color(0xFFF59E0B),
                              icon: Icons.local_fire_department,
                              value: '$selectedActivityKcal',
                              label: '$_activityType千卡',
                              ringSize: isCompactActivity ? 54 : 64,
                              iconSize: isCompactActivity ? 18 : 22,
                              padding:
                                  EdgeInsets.all(isCompactActivity ? 12 : 16),
                              valueFontSize: isCompactActivity ? 13 : 14,
                              labelFontSize: isCompactActivity ? 11 : 12,
                            ),
                          ),
                          SizedBox(
                            width: activityCardWidth,
                            child: ActivityRingCard(
                              progress: _progress(
                                  selectedActivityRecord.minutes, _minuteGoal),
                              color: const Color(0xFFA855F7),
                              icon: Icons.fitness_center,
                              value: '${selectedActivityRecord.minutes}',
                              label: '$_activityType分钟',
                              ringSize: isCompactActivity ? 54 : 64,
                              iconSize: isCompactActivity ? 18 : 22,
                              padding:
                                  EdgeInsets.all(isCompactActivity ? 12 : 16),
                              valueFontSize: isCompactActivity ? 13 : 14,
                              labelFontSize: isCompactActivity ? 11 : 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    Padding(
                      padding:
                          EdgeInsets.symmetric(horizontal: horizontalPadding),
                      child: const Text(
                        '生命体征',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Padding(
                      padding: EdgeInsets.symmetric(
                          horizontal: gridHorizontalPadding),
                      child: _ActivityTypeGroup(
                        options: _activityTypeOptions,
                        selected: _activityType,
                        onChanged: _selectActivityType,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Padding(
                      padding: EdgeInsets.symmetric(
                          horizontal: gridHorizontalPadding),
                      child: GridView.count(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        crossAxisCount: vitalsCrossAxisCount,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        childAspectRatio: vitalsChildAspectRatio,
                        children: [
                          _ExerciseCard(
                            activityType: _activityType,
                            steps: selectedActivityRecord.steps,
                            minutes: selectedActivityRecord.minutes,
                            distanceKm: selectedActivityRecord.distanceKm,
                            onEdit: _openExerciseEditor,
                          ),
                          _FastingGlucoseCard(
                            fastingGlucose: _todayFastingGlucose,
                            onRecord: _openFastingGlucoseEditor,
                          ),
                          _HydrationCard(
                            waterLiters: _todayWaterLiters,
                            goalLiters: _waterGoalLiters,
                            onAddWater: _openHydrationEditor,
                          ),
                          _BloodPressureCard(
                            systolic: _todaySystolic,
                            diastolic: _todayDiastolic,
                            heartRate: _todayHeartRate,
                            onRecord: _openBloodPressureEditor,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                right: isDesktopLayout ? 22 : 18,
                bottom: fabBottomInset,
                child: FloatingActionButton.extended(
                  heroTag: 'record-health-fab',
                  onPressed: _openDailyHealthRecordEditor,
                  backgroundColor: AppColors.primary,
                  foregroundColor: AppColors.backgroundDark,
                  icon: const Icon(Icons.add),
                  label: const Text(
                    '记录健康数据',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ExerciseInput {
  const _ExerciseInput({
    required this.activityType,
    required this.steps,
    required this.minutes,
    required this.distanceKm,
  });

  final String activityType;
  final int steps;
  final int minutes;
  final double distanceKm;
}

class _BloodPressureInput {
  const _BloodPressureInput({
    required this.systolic,
    required this.diastolic,
    required this.heartRate,
  });

  final int systolic;
  final int diastolic;
  final int heartRate;
}

class _DailyHealthRecordInput {
  const _DailyHealthRecordInput({
    required this.activityType,
    required this.steps,
    required this.minutes,
    required this.distanceKm,
    required this.fastingGlucose,
    required this.waterLiters,
    this.systolic = 0,
    this.diastolic = 0,
    this.heartRate = 0,
  });

  final String activityType;
  final int steps;
  final int minutes;
  final double distanceKm;
  final double fastingGlucose;
  final double waterLiters;
  final int systolic;
  final int diastolic;
  final int heartRate;
}

class _ActivityTypeGroup extends StatelessWidget {
  const _ActivityTypeGroup({
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  final List<String> options;
  final String selected;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceDark,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF2A4535)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '运动项目',
            style: TextStyle(
              color: AppColors.muted,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: options.map((item) {
              final isSelected = item == selected;
              return ChoiceChip(
                label: Text(item),
                selected: isSelected,
                onSelected: (_) => onChanged(item),
                showCheckmark: false,
                selectedColor: AppColors.primary.withOpacity(0.2),
                backgroundColor: Colors.white.withOpacity(0.04),
                side: BorderSide(
                  color: isSelected ? AppColors.primary : AppColors.borderDark,
                ),
                labelStyle: TextStyle(
                  color: isSelected ? AppColors.primary : Colors.white70,
                  fontWeight: FontWeight.w600,
                ),
                visualDensity: VisualDensity.compact,
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

class _DashboardHeader extends StatelessWidget {
  const _DashboardHeader({
    required this.horizontalPadding,
    required this.userName,
  });

  final double horizontalPadding;
  final String userName;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(horizontalPadding, 10, horizontalPadding, 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Row(
              children: [
                Stack(
                  children: [
                    CircleAvatar(
                      radius: 26,
                      backgroundImage: _demoImageProvider(
                        'https://lh3.googleusercontent.com/aida-public/AB6AXuAAvbo4LSOwvnIVVGURA-614W47voAEKPcqg5g54a-WrdeFdKzbnW83VrXJlt0xrsLctaJjMQMLYRD-l8RwK9ISM3c9rRrAjcvgXL3i_ofWqFn_DyyfJvcJQPJJQ0adwKL593Jsiw9y1--HGnyWiv0lY1W0O8NbkqaJ6D-TKqor-aWkKTUzp6ZZbkqecMoJ7_BCeP6y9ls5q7DPhD2VSw14WGE0Uew1wvRuMal68uA3kXULil19r5DgqOy9tCWMrtoML9K-e_OevWAD',
                      ),
                      backgroundColor: Colors.white10,
                    ),
                    Positioned(
                      right: 2,
                      bottom: 2,
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: AppColors.backgroundDark, width: 2),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '欢迎回来，',
                        style: TextStyle(color: Colors.white60, fontSize: 13),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        userName,
                        style: const TextStyle(
                            fontSize: 20, fontWeight: FontWeight.w700),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: AppColors.surfaceDark,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withOpacity(0.06)),
            ),
            child: IconButton(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const NotificationsScreen(),
                  ),
                );
              },
              icon: const Icon(Icons.notifications_none, size: 20),
            ),
          ),
        ],
      ),
    );
  }
}

class _InsightCard extends StatelessWidget {
  const _InsightCard({
    required this.horizontalPadding,
    required this.summary,
    required this.sourceLabel,
    required this.updatedAtLabel,
    required this.isLoading,
    required this.onTap,
    required this.onRefresh,
  });

  final double horizontalPadding;
  final String summary;
  final String sourceLabel;
  final String updatedAtLabel;
  final bool isLoading;
  final VoidCallback onTap;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppColors.primary.withOpacity(0.2),
                  Colors.teal.withOpacity(0.12)
                ],
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            padding: const EdgeInsets.all(1),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surfaceDark.withOpacity(0.95),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withOpacity(0.2),
                      shape: BoxShape.circle,
                    ),
                    child: isLoading
                        ? const Padding(
                            padding: EdgeInsets.all(9),
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                  AppColors.primary),
                            ),
                          )
                        : const Icon(
                            Icons.auto_awesome,
                            color: AppColors.primary,
                            size: 18,
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'AI 洞察',
                                style: TextStyle(
                                  color: AppColors.primary,
                                  fontSize: 11,
                                  letterSpacing: 1.4,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Text(
                              sourceLabel,
                              style: const TextStyle(
                                color: Colors.white54,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              updatedAtLabel,
                              style: const TextStyle(
                                color: Colors.white54,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          summary,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white70, height: 1.4),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            TextButton.icon(
                              onPressed: onTap,
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.primary,
                                padding: EdgeInsets.zero,
                                minimumSize: const Size(10, 10),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              icon: const Icon(Icons.open_in_full_rounded,
                                  size: 14),
                              label: const Text('查看详情'),
                            ),
                            const SizedBox(width: 14),
                            TextButton.icon(
                              onPressed: isLoading ? null : onRefresh,
                              style: TextButton.styleFrom(
                                foregroundColor: Colors.white70,
                                padding: EdgeInsets.zero,
                                minimumSize: const Size(10, 10),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              icon: const Icon(Icons.refresh_rounded, size: 14),
                              label: const Text('刷新'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ActivityRingCard extends StatelessWidget {
  const ActivityRingCard({
    super.key,
    required this.progress,
    required this.color,
    required this.icon,
    required this.value,
    required this.label,
    this.ringSize = 64,
    this.iconSize = 22,
    this.valueFontSize = 14,
    this.labelFontSize = 12,
    this.padding = const EdgeInsets.all(16),
  });

  final double progress;
  final Color color;
  final IconData icon;
  final String value;
  final String label;
  final double ringSize;
  final double iconSize;
  final double valueFontSize;
  final double labelFontSize;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.surfaceCard,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withOpacity(0.05)),
      ),
      child: Column(
        children: [
          SizedBox(
            width: ringSize,
            height: ringSize,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CircularProgressIndicator(
                  value: progress,
                  strokeWidth: 6,
                  color: color,
                  backgroundColor: Colors.white.withOpacity(0.08),
                  strokeCap: StrokeCap.round,
                ),
                Icon(icon, color: color, size: iconSize),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(value,
              style: TextStyle(
                  fontWeight: FontWeight.w700, fontSize: valueFontSize)),
          const SizedBox(height: 2),
          Text(label,
              style: TextStyle(color: Colors.white54, fontSize: labelFontSize)),
        ],
      ),
    );
  }
}

class _ExerciseCard extends StatelessWidget {
  const _ExerciseCard({
    required this.activityType,
    required this.steps,
    required this.minutes,
    required this.distanceKm,
    this.onEdit,
  });

  final String activityType;
  final int steps;
  final int minutes;
  final double distanceKm;
  final VoidCallback? onEdit;

  String _formatDistance(double value) {
    if (value <= 0) return '0';
    final rounded = value.roundToDouble();
    if ((value - rounded).abs() < 0.05) {
      return rounded.toStringAsFixed(0);
    }
    return value.toStringAsFixed(1);
  }

  bool _isCycling(String type) => type.trim() == '骑车';

  @override
  Widget build(BuildContext context) {
    final detail = _isCycling(activityType)
        ? '${_formatDistance(distanceKm)} km · ${minutes} 分钟'
        : '${_formatCount(steps)} 步 · ${minutes} 分钟';
    return _VitalsCard(
      icon: Icons.directions_walk,
      iconColor: const Color(0xFF22C55E),
      label: '运动项目',
      backgroundIcon: Icons.fitness_center,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 8),
          Text(
            activityType,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            detail,
            style: const TextStyle(color: Colors.white60, fontSize: 12),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: onEdit,
              icon: const Icon(Icons.edit_rounded, size: 14),
              label: const Text('记录今天'),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.primary,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FastingGlucoseCard extends StatelessWidget {
  const _FastingGlucoseCard({
    required this.fastingGlucose,
    this.onRecord,
  });

  final double fastingGlucose;
  final VoidCallback? onRecord;

  String _status(double value) {
    if (value <= 0) return '未记录';
    if (value < 3.9) return '偏低';
    if (value <= 6.1) return '正常';
    if (value <= 7.0) return '偏高';
    return '过高';
  }

  Color _statusColor(String status) {
    switch (status) {
      case '偏低':
        return const Color(0xFFFACC15);
      case '正常':
        return AppColors.primary;
      case '偏高':
        return const Color(0xFFF59E0B);
      case '过高':
        return const Color(0xFFEF4444);
      default:
        return Colors.white54;
    }
  }

  @override
  Widget build(BuildContext context) {
    final value = fastingGlucose.clamp(0, 99).toDouble();
    final status = _status(value);
    final statusColor = _statusColor(status);
    return _VitalsCard(
      icon: Icons.bloodtype,
      iconColor: const Color(0xFFF97316),
      label: '空腹糖分',
      backgroundIcon: Icons.bloodtype,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                value > 0 ? value.toStringAsFixed(1) : '--',
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(width: 4),
              const Padding(
                padding: EdgeInsets.only(bottom: 2),
                child: Text(
                  'mmol/L',
                  style: TextStyle(color: Colors.white54, fontSize: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                status,
                style: TextStyle(color: statusColor, fontSize: 12),
              ),
              TextButton(
                onPressed: onRecord,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('记录今天'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HydrationCard extends StatelessWidget {
  const _HydrationCard({
    required this.waterLiters,
    required this.goalLiters,
    this.onAddWater,
  });

  final double waterLiters;
  final double goalLiters;
  final VoidCallback? onAddWater;

  @override
  Widget build(BuildContext context) {
    final value = waterLiters.clamp(0, 99).toDouble();
    final progress =
        goalLiters <= 0 ? 0.0 : (value / goalLiters).clamp(0.0, 1.0);
    return _VitalsCard(
      icon: Icons.water_drop,
      iconColor: const Color(0xFF22D3EE),
      label: '饮水',
      backgroundIcon: Icons.water_drop,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    value.toStringAsFixed(1),
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Padding(
                    padding: EdgeInsets.only(bottom: 2),
                    child: Text(
                      'L',
                      style: TextStyle(color: Colors.white54, fontSize: 12),
                    ),
                  ),
                ],
              ),
              TextButton(
                onPressed: onAddWater,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('添加'),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            '今日目标 ${goalLiters.toStringAsFixed(1)}L',
            style: const TextStyle(color: Colors.white54, fontSize: 11),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              backgroundColor: const Color(0xFF112217),
              color: const Color(0xFF22D3EE),
            ),
          ),
        ],
      ),
    );
  }
}

class _BloodPressureCard extends StatelessWidget {
  const _BloodPressureCard({
    required this.systolic,
    required this.diastolic,
    required this.heartRate,
    this.onRecord,
  });

  final int systolic;
  final int diastolic;
  final int heartRate;
  final VoidCallback? onRecord;

  String _bpStatus(int systolic, int diastolic) {
    if (systolic <= 0 && diastolic <= 0) return '未记录';
    if (systolic < 90 || diastolic < 60) return '偏低';
    if (systolic < 120 && diastolic < 80) return '正常';
    if (systolic < 140 || diastolic < 90) return '偏高';
    return '过高';
  }

  Color _bpStatusColor(String status) {
    switch (status) {
      case '偏低':
        return const Color(0xFFFACC15);
      case '正常':
        return AppColors.primary;
      case '偏高':
        return const Color(0xFFF59E0B);
      case '过高':
        return const Color(0xFFEF4444);
      default:
        return Colors.white54;
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasBP = systolic > 0 || diastolic > 0;
    final status = _bpStatus(systolic, diastolic);
    final statusColor = _bpStatusColor(status);
    return _VitalsCard(
      icon: Icons.favorite,
      iconColor: const Color(0xFFEF4444),
      label: '血压心率',
      backgroundIcon: Icons.favorite_border,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                hasBP ? '$systolic/$diastolic' : '--/--',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(width: 4),
              const Padding(
                padding: EdgeInsets.only(bottom: 2),
                child: Text(
                  'mmHg',
                  style: TextStyle(color: Colors.white54, fontSize: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            heartRate > 0 ? '心率 $heartRate bpm' : '心率 未记录',
            style: const TextStyle(color: Colors.white60, fontSize: 12),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                status,
                style: TextStyle(color: statusColor, fontSize: 12),
              ),
              TextButton(
                onPressed: onRecord,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('记录今天'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _VitalsCard extends StatelessWidget {
  const _VitalsCard({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.content,
    this.backgroundIcon,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final Widget content;
  final IconData? backgroundIcon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceCard,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withOpacity(0.05)),
      ),
      child: Stack(
        children: [
          if (backgroundIcon != null)
            Positioned(
              top: -8,
              right: -6,
              child: Icon(
                backgroundIcon,
                size: 64,
                color: Colors.white.withOpacity(0.06),
              ),
            ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: iconColor.withOpacity(0.2),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, color: iconColor, size: 18),
                  ),
                  const SizedBox(width: 8),
                  Text(label,
                      style:
                          const TextStyle(color: Colors.white70, fontSize: 12)),
                ],
              ),
              content,
            ],
          ),
        ],
      ),
    );
  }
}
