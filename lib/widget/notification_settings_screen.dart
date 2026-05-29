part of '../main.dart';

const _kNotificationReminderPrefsKey = 'notification_reminders_v1';
const _kNotificationReminderNextIdPrefsKey = 'notification_reminder_next_id_v1';
const _kAndroidPackageName = 'com.example.bishe';
const _kReminderCategoryGeneral = 'general';
const _kReminderCategoryHydration = 'hydration';
const _kReminderCategoryMedication = 'medication';
const _kReminderCategoryExercise = 'exercise';
const _kExerciseTypeWalk = 'walk';
const _kExerciseTypeRun = 'run';
const _kExerciseTypeCycle = 'cycle';
const _kExerciseTypeCustom = 'custom';

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends State<NotificationSettingsScreen> {
  final _reminderService = _NotificationReminderService.instance;

  bool _loading = true;
  bool _notificationPluginAvailable = true;
  bool _notificationPermissionGranted = false;
  int _nextReminderId = 1;
  List<_NotificationReminderItem> _reminders = const [];

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    await _reminderService.init();
    final pluginAvailable = _reminderService.isAvailable;
    final prefs = await SharedPreferences.getInstance();
    final storedList = _decodeReminderList(
      prefs.getString(_kNotificationReminderPrefsKey) ?? '',
    );
    final storedNextId =
        prefs.getInt(_kNotificationReminderNextIdPrefsKey) ?? 1;

    final reminders = storedList.isEmpty ? _defaultReminderList() : storedList;
    final nextId = math.max(
      storedNextId,
      reminders.fold<int>(1, (maxId, item) => math.max(maxId, item.id + 1)),
    );

    var permissionGranted =
        pluginAvailable ? await _reminderService.hasPermission() : false;
    if (pluginAvailable && _isMacOS && !permissionGranted) {
      permissionGranted = await _reminderService.requestPermission();
    }
    await _syncAllReminderSchedules(reminders, permissionGranted);

    if (storedList.isEmpty) {
      await _persistReminders(reminders, nextId: nextId);
    }

    if (!mounted) return;
    setState(() {
      _reminders = reminders;
      _nextReminderId = nextId;
      _notificationPluginAvailable = pluginAvailable;
      _notificationPermissionGranted = permissionGranted;
      _loading = false;
    });

    if (!pluginAvailable) {
      _showHint('通知插件未加载，请停止应用后重新运行（热重载无法注册新插件）');
    }
  }

  List<_NotificationReminderItem> _defaultReminderList() {
    return const [
      _NotificationReminderItem(
        id: 1,
        title: '饮水提醒',
        hour: 9,
        minute: 0,
        enabled: true,
        category: _kReminderCategoryHydration,
      ),
      _NotificationReminderItem(
        id: 2,
        title: '用药提醒',
        hour: 20,
        minute: 0,
        enabled: false,
        category: _kReminderCategoryMedication,
      ),
      _NotificationReminderItem(
        id: 3,
        title: '跑步提醒',
        hour: 18,
        minute: 30,
        enabled: false,
        category: _kReminderCategoryExercise,
        exerciseType: _kExerciseTypeRun,
      ),
    ];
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

  Future<void> _persistReminders(
    List<_NotificationReminderItem> reminders, {
    int? nextId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kNotificationReminderPrefsKey,
      jsonEncode(reminders.map((item) => item.toJson()).toList()),
    );
    await prefs.setInt(
      _kNotificationReminderNextIdPrefsKey,
      nextId ?? _nextReminderId,
    );
  }

  Future<void> _syncAllReminderSchedules(
    List<_NotificationReminderItem> reminders,
    bool permissionGranted,
  ) async {
    for (final item in reminders) {
      if (permissionGranted && item.enabled) {
        await _reminderService.scheduleDaily(item);
      } else {
        await _reminderService.cancel(item.id);
      }
    }
  }

  void _showHint(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _requestNotificationPermission() async {
    if (!_notificationPluginAvailable) {
      _showHint('通知插件未加载，请完全重启应用后重试');
      return;
    }
    final granted = await _reminderService.requestPermission();
    if (!mounted) return;

    setState(() {
      _notificationPermissionGranted = granted;
    });

    await _syncAllReminderSchedules(_reminders, granted);
    if (granted) {
      _showHint('通知权限已开启');
    } else {
      _showHint('通知权限未开启，提醒将不会触发');
    }
  }

  Future<void> _sendTestNotification() async {
    if (!_notificationPluginAvailable) {
      _showHint('通知插件未加载，请完全重启应用后重试');
      return;
    }
    var granted = _notificationPermissionGranted;
    if (!granted) {
      granted = await _reminderService.requestPermission();
      if (!mounted) return;
      setState(() => _notificationPermissionGranted = granted);
      if (!granted) {
        _showHint('通知权限未开启，无法发送测试通知');
        return;
      }
    }
    final ok = await _reminderService.showTestNotificationNow();
    if (!mounted) return;
    if (ok) {
      _showHint('测试通知已发送，请查看系统通知栏');
    } else {
      _showHint('测试通知发送失败，请检查系统通知权限后重试');
    }
  }

  Future<void> _openNotificationSettings() async {
    if (_isMacOS) {
      try {
        final openByUrl = await Process.run(
          'open',
          const [
            'x-apple.systempreferences:com.apple.Notifications-Settings.extension',
          ],
        );
        if (openByUrl.exitCode == 0) return;
        await Process.run(
          'open',
          const ['/System/Library/PreferencePanes/Notifications.prefPane'],
        );
      } catch (_) {
        _showHint('无法自动打开通知设置，请手动前往 系统设置 > 通知');
      }
      return;
    }
    if (!_isAndroid) {
      _showHint('请在系统设置中开启通知权限');
      return;
    }

    try {
      const intent = AndroidIntent(
        action: 'android.settings.APPLICATION_DETAILS_SETTINGS',
        data: 'package:$_kAndroidPackageName',
      );
      await intent.launch();
    } catch (_) {
      _showHint('无法打开系统通知设置，请手动前往设置');
    }
  }

  Future<void> _openKeepAliveSettings() async {
    if (!_isAndroid) {
      _showHint('请在系统设置中允许后台刷新与通知');
      return;
    }

    try {
      const intent = AndroidIntent(
        action: 'android.settings.IGNORE_BATTERY_OPTIMIZATION_SETTINGS',
      );
      await intent.launch();
    } catch (_) {
      _showHint('无法打开电池优化设置，请手动前往设置');
    }
  }

  Future<void> _toggleReminder(
    _NotificationReminderItem item,
    bool enabled,
  ) async {
    if (!_notificationPluginAvailable) {
      _showHint('通知插件未加载，请完全重启应用后重试');
      return;
    }
    var permissionGranted = _notificationPermissionGranted;
    if (enabled && !permissionGranted) {
      permissionGranted = await _reminderService.requestPermission();
      if (!mounted) return;
      setState(() => _notificationPermissionGranted = permissionGranted);
      if (!permissionGranted) {
        _showHint('未授予通知权限，无法开启提醒');
        return;
      }
    }

    final updated = item.copyWith(enabled: enabled);
    final nextList = _reminders
        .map((current) => current.id == item.id ? updated : current)
        .toList();

    if (!mounted) return;
    setState(() => _reminders = nextList);
    await _persistReminders(nextList);

    if (enabled) {
      await _reminderService.scheduleDaily(updated);
    } else {
      await _reminderService.cancel(updated.id);
    }
  }

  Future<void> _deleteReminder(_NotificationReminderItem item) async {
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) {
            return AlertDialog(
              backgroundColor: AppColors.surfaceDark,
              title: const Text('删除提醒'),
              content: Text('确认删除「${item.title}」吗？'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('删除'),
                ),
              ],
            );
          },
        ) ??
        false;
    if (!confirmed) return;

    final nextList =
        _reminders.where((current) => current.id != item.id).toList();
    if (!mounted) return;
    setState(() => _reminders = nextList);
    await _persistReminders(nextList);
    await _reminderService.cancel(item.id);
  }

  Future<void> _addReminder() async {
    final draft = await _showReminderEditor();
    if (draft == null) return;

    var enabled = draft.enabled;
    if (enabled &&
        _notificationPluginAvailable &&
        !_notificationPermissionGranted) {
      final granted = await _reminderService.requestPermission();
      if (!mounted) return;
      setState(() => _notificationPermissionGranted = granted);
      if (!granted) {
        enabled = false;
        _showHint('未授予通知权限，新提醒已创建但不会触发通知');
      }
    }

    final newItem = _NotificationReminderItem(
      id: _nextReminderId,
      title: draft.title,
      hour: draft.hour,
      minute: draft.minute,
      enabled: enabled,
      category: draft.category,
      exerciseType: draft.exerciseType,
      customExerciseName: draft.customExerciseName,
    );

    final nextList = [..._reminders, newItem];
    final nextId = _nextReminderId + 1;

    if (!mounted) return;
    setState(() {
      _reminders = nextList;
      _nextReminderId = nextId;
    });
    await _persistReminders(nextList, nextId: nextId);

    if (newItem.enabled) {
      await _reminderService.scheduleDaily(newItem);
    }
  }

  Future<void> _editReminder(_NotificationReminderItem item) async {
    final draft = await _showReminderEditor(item: item);
    if (draft == null) return;

    var enabled = draft.enabled;
    if (enabled &&
        _notificationPluginAvailable &&
        !_notificationPermissionGranted) {
      final granted = await _reminderService.requestPermission();
      if (!mounted) return;
      setState(() => _notificationPermissionGranted = granted);
      if (!granted) {
        enabled = false;
        _showHint('未授予通知权限，已保存但不会触发通知');
      }
    }

    final updated = _NotificationReminderItem(
      id: item.id,
      title: draft.title,
      hour: draft.hour,
      minute: draft.minute,
      enabled: enabled,
      category: draft.category,
      exerciseType: draft.exerciseType,
      customExerciseName: draft.customExerciseName,
    );

    final nextList = _reminders
        .map((current) => current.id == item.id ? updated : current)
        .toList();

    if (!mounted) return;
    setState(() => _reminders = nextList);
    await _persistReminders(nextList);

    if (updated.enabled) {
      await _reminderService.scheduleDaily(updated);
    } else {
      await _reminderService.cancel(updated.id);
    }
  }

  String _defaultReminderTitle({
    required String category,
    required String exerciseType,
    required String customExerciseName,
  }) {
    if (category == _kReminderCategoryHydration) return '饮水提醒';
    if (category == _kReminderCategoryMedication) return '用药提醒';
    if (category == _kReminderCategoryExercise) {
      final exerciseLabel = _NotificationReminderItem.exerciseTypeLabel(
        exerciseType,
        customName: customExerciseName,
      );
      return '${exerciseLabel}提醒';
    }
    return '日常提醒';
  }

  Future<_ReminderEditorResult?> _showReminderEditor({
    _NotificationReminderItem? item,
  }) async {
    var titleDraft = (item?.title ?? '').trim();
    var selectedCategory = item?.normalizedCategory ??
        _NotificationReminderItem.inferCategory(item?.title ?? '');
    var selectedExerciseType = item?.normalizedExerciseType ??
        _NotificationReminderItem.inferExerciseType(item?.title ?? '');
    var customExerciseDraft = (item?.customExerciseName ?? '').trim();
    var showCustomExerciseValidationError = false;
    var selectedTime = TimeOfDay(
      hour: item?.hour ?? 9,
      minute: item?.minute ?? 0,
    );
    var enabled = item?.enabled ?? true;

    final result = await showDialog<_ReminderEditorResult>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setInnerState) {
            Future<void> pickTime() async {
              final picked = await showTimePicker(
                context: context,
                initialTime: selectedTime,
              );
              if (picked == null || !context.mounted) return;
              setInnerState(() => selectedTime = picked);
            }

            return AlertDialog(
              backgroundColor: AppColors.surfaceDark,
              title: Text(item == null ? '添加提醒' : '编辑提醒'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: selectedCategory,
                      decoration: const InputDecoration(labelText: '提醒分类'),
                      items: const [
                        DropdownMenuItem(
                          value: _kReminderCategoryGeneral,
                          child: Text('通用提醒'),
                        ),
                        DropdownMenuItem(
                          value: _kReminderCategoryHydration,
                          child: Text('饮水提醒'),
                        ),
                        DropdownMenuItem(
                          value: _kReminderCategoryMedication,
                          child: Text('用药提醒'),
                        ),
                        DropdownMenuItem(
                          value: _kReminderCategoryExercise,
                          child: Text('运动提醒'),
                        ),
                      ],
                      onChanged: (value) {
                        setInnerState(() {
                          selectedCategory = value ?? _kReminderCategoryGeneral;
                          if (selectedCategory != _kReminderCategoryExercise) {
                            showCustomExerciseValidationError = false;
                          }
                        });
                      },
                    ),
                    if (selectedCategory == _kReminderCategoryExercise) ...[
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: selectedExerciseType,
                        decoration: const InputDecoration(labelText: '运动项目'),
                        items: const [
                          DropdownMenuItem(
                            value: _kExerciseTypeRun,
                            child: Text('跑步'),
                          ),
                          DropdownMenuItem(
                            value: _kExerciseTypeWalk,
                            child: Text('散步'),
                          ),
                          DropdownMenuItem(
                            value: _kExerciseTypeCycle,
                            child: Text('骑行'),
                          ),
                          DropdownMenuItem(
                            value: _kExerciseTypeCustom,
                            child: Text('自定义'),
                          ),
                        ],
                        onChanged: (value) {
                          setInnerState(() {
                            selectedExerciseType = value ?? _kExerciseTypeWalk;
                            showCustomExerciseValidationError = false;
                          });
                        },
                      ),
                      if (selectedExerciseType == _kExerciseTypeCustom) ...[
                        const SizedBox(height: 12),
                        TextFormField(
                          initialValue: customExerciseDraft,
                          maxLength: 20,
                          onChanged: (value) {
                            customExerciseDraft = value;
                            if (showCustomExerciseValidationError &&
                                value.trim().isNotEmpty) {
                              setInnerState(() =>
                                  showCustomExerciseValidationError = false);
                            }
                          },
                          decoration: InputDecoration(
                            labelText: '自定义运动名称',
                            hintText: '例如：跳绳 / 爬楼',
                            counterText: '',
                            errorText: showCustomExerciseValidationError
                                ? '请输入自定义运动名称'
                                : null,
                          ),
                        ),
                      ],
                    ],
                    const SizedBox(height: 12),
                    TextFormField(
                      initialValue: titleDraft,
                      maxLength: 20,
                      onChanged: (value) {
                        titleDraft = value;
                      },
                      decoration: InputDecoration(
                        labelText: '提醒标题',
                        hintText: '留空将自动使用默认标题',
                        counterText: '',
                      ),
                    ),
                    const SizedBox(height: 12),
                    InkWell(
                      onTap: pickTime,
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 14,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceHighlight,
                          borderRadius: BorderRadius.circular(12),
                          border:
                              Border.all(color: Colors.white.withOpacity(0.08)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.schedule,
                                size: 18, color: Colors.white70),
                            const SizedBox(width: 8),
                            Text(
                              '提醒时间：${_formatReminderTime(selectedTime.hour, selectedTime.minute)}',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      value: enabled,
                      activeColor: AppColors.primary,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('立即启用提醒'),
                      onChanged: (value) =>
                          setInnerState(() => enabled = value),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed: () {
                    final customExercise = customExerciseDraft.trim();
                    if (selectedCategory == _kReminderCategoryExercise &&
                        selectedExerciseType == _kExerciseTypeCustom &&
                        customExercise.isEmpty) {
                      setInnerState(
                          () => showCustomExerciseValidationError = true);
                      return;
                    }
                    final title = titleDraft.trim().isNotEmpty
                        ? titleDraft.trim()
                        : _defaultReminderTitle(
                            category: selectedCategory,
                            exerciseType: selectedExerciseType,
                            customExerciseName: customExercise,
                          );
                    Navigator.of(context).pop(
                      _ReminderEditorResult(
                        title: title,
                        hour: selectedTime.hour,
                        minute: selectedTime.minute,
                        enabled: enabled,
                        category: selectedCategory,
                        exerciseType: selectedExerciseType,
                        customExerciseName:
                            selectedCategory == _kReminderCategoryExercise &&
                                    selectedExerciseType == _kExerciseTypeCustom
                                ? customExercise
                                : null,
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

    return result;
  }

  @override
  Widget build(BuildContext context) {
    if (_isMacOS) {
      return _buildMacScaffold();
    }
    return _buildMobileScaffold();
  }

  Widget _buildMobileScaffold() {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: SafeArea(
        child: Column(
          children: [
            const SimpleHeader(title: '通知设置'),
            Expanded(
              child: _loading
                  ? const Center(
                      child:
                          CircularProgressIndicator(color: AppColors.primary),
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  '提醒管理',
                                  style: TextStyle(
                                    color: Colors.white54,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              TextButton.icon(
                                onPressed: _addReminder,
                                icon: const Icon(Icons.add_alarm, size: 18),
                                label: const Text('添加自定义提醒'),
                                style: TextButton.styleFrom(
                                  foregroundColor: AppColors.primary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          _buildReminderCardsColumn(),
                          const SizedBox(height: 24),
                          _NotificationPermissionCard(
                            pluginAvailable: _notificationPluginAvailable,
                            permissionGranted: _notificationPermissionGranted,
                            onRequestPermission: _requestNotificationPermission,
                            onOpenSystemSettings: _openNotificationSettings,
                            onSendTestNotification: _sendTestNotification,
                          ),
                          const SizedBox(height: 12),
                          _NotificationKeepAliveCard(
                            onOpenKeepAliveSettings: _openKeepAliveSettings,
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

  Widget _buildMacScaffold() {
    final enabledCount = _reminders.where((item) => item.enabled).length;

    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: SafeArea(
        child: _loading
            ? const Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              )
            : Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
                child: Row(
                  children: [
                    SizedBox(
                      width: 328,
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Container(
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceDark,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: Colors.white.withOpacity(0.06),
                                  ),
                                ),
                                child: IconButton(
                                  onPressed: () =>
                                      Navigator.of(context).maybePop(),
                                  tooltip: '返回',
                                  icon: const Icon(Icons.arrow_back, size: 18),
                                ),
                              ),
                              const SizedBox(width: 10),
                              const Expanded(
                                child: Text(
                                  '通知设置',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceDark,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: Colors.white.withOpacity(0.06),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      width: 34,
                                      height: 34,
                                      decoration: BoxDecoration(
                                        color:
                                            AppColors.primary.withOpacity(0.2),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: const Icon(
                                        Icons.notifications_active,
                                        color: AppColors.primary,
                                        size: 20,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    const Expanded(
                                      child: Text(
                                        '提醒中心',
                                        style: TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  '总计 ${_reminders.length} 项提醒，已启用 $enabledCount 项。',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                const Text(
                                  'macOS 下可直接弹出系统通知横幅，并在通知中心保留历史。',
                                  style: TextStyle(
                                    color: Colors.white54,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          _NotificationPermissionCard(
                            pluginAvailable: _notificationPluginAvailable,
                            permissionGranted: _notificationPermissionGranted,
                            onRequestPermission: _requestNotificationPermission,
                            onOpenSystemSettings: _openNotificationSettings,
                            onSendTestNotification: _sendTestNotification,
                          ),
                          const SizedBox(height: 12),
                          _NotificationMacHintCard(
                            onOpenSystemSettings: _openNotificationSettings,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceDark,
                          borderRadius: BorderRadius.circular(20),
                          border:
                              Border.all(color: Colors.white.withOpacity(0.06)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Expanded(
                                  child: Text(
                                    '提醒管理',
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                FilledButton.icon(
                                  onPressed: _addReminder,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: AppColors.primary,
                                    foregroundColor: AppColors.backgroundDark,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 10,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  icon: const Icon(Icons.add_alarm, size: 18),
                                  label: const Text('添加提醒'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              '支持运动、饮水、用药和自定义提醒类型，触发后会显示 macOS 通知弹窗。',
                              style: TextStyle(
                                color: Colors.white60,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Expanded(child: _buildReminderCardsListView()),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildReminderCardsColumn() {
    if (_reminders.isEmpty) {
      return _buildReminderEmptyCard();
    }
    return Column(
      children: _reminders
          .map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _ReminderItemCard(
                item: item,
                onToggle: (value) => _toggleReminder(item, value),
                onEdit: () => _editReminder(item),
                onDelete: () => _deleteReminder(item),
              ),
            ),
          )
          .toList(),
    );
  }

  Widget _buildReminderCardsListView() {
    if (_reminders.isEmpty) {
      return ListView(
        children: [
          _buildReminderEmptyCard(),
        ],
      );
    }
    return ListView.separated(
      itemCount: _reminders.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (_, index) {
        final item = _reminders[index];
        return _ReminderItemCard(
          item: item,
          onToggle: (value) => _toggleReminder(item, value),
          onEdit: () => _editReminder(item),
          onDelete: () => _deleteReminder(item),
        );
      },
    );
  }

  Widget _buildReminderEmptyCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceDark,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Colors.white.withOpacity(0.05),
        ),
      ),
      child: const Text(
        '暂无提醒，点击右上角添加',
        style: TextStyle(color: Colors.white60),
      ),
    );
  }
}

class _NotificationPermissionCard extends StatelessWidget {
  const _NotificationPermissionCard({
    required this.pluginAvailable,
    required this.permissionGranted,
    required this.onRequestPermission,
    required this.onOpenSystemSettings,
    required this.onSendTestNotification,
  });

  final bool pluginAvailable;
  final bool permissionGranted;
  final VoidCallback onRequestPermission;
  final VoidCallback onOpenSystemSettings;
  final VoidCallback onSendTestNotification;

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
          Row(
            children: [
              const Icon(Icons.notifications_active, color: AppColors.primary),
              const SizedBox(width: 8),
              const Text(
                '通知权限',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: permissionGranted
                      ? AppColors.primary.withOpacity(0.18)
                      : Colors.redAccent.withOpacity(0.18),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  !pluginAvailable
                      ? '插件未加载'
                      : permissionGranted
                          ? '已开启'
                          : '未开启',
                  style: TextStyle(
                    color: !pluginAvailable
                        ? Colors.orangeAccent
                        : permissionGranted
                            ? AppColors.primary
                            : Colors.red,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            pluginAvailable
                ? '未开启通知权限时，提醒时间到达后不会弹出通知。'
                : '检测到通知插件未注册，请完全重启应用（停止后重新运行）。',
            style: const TextStyle(color: Colors.white60, fontSize: 12),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: pluginAvailable ? onRequestPermission : null,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: AppColors.borderDark),
                  ),
                  child: const Text('申请权限'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: pluginAvailable ? onOpenSystemSettings : null,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: AppColors.borderDark),
                  ),
                  child: const Text('系统设置'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: pluginAvailable ? onSendTestNotification : null,
              icon: const Icon(Icons.notifications, size: 16),
              label: const Text('立即测试通知'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: AppColors.borderDark),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NotificationKeepAliveCard extends StatelessWidget {
  const _NotificationKeepAliveCard({required this.onOpenKeepAliveSettings});

  final VoidCallback onOpenKeepAliveSettings;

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
          const Row(
            children: [
              Icon(Icons.battery_charging_full, color: Color(0xFFF59E0B)),
              SizedBox(width: 8),
              Text(
                '后台保活',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            '建议关闭系统电池优化，避免后台被杀后提醒不触发。',
            style: TextStyle(color: Colors.white60, fontSize: 12),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: onOpenKeepAliveSettings,
              icon: const Icon(Icons.open_in_new, size: 16),
              label: const Text('打开电池优化设置'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: AppColors.borderDark),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NotificationMacHintCard extends StatelessWidget {
  const _NotificationMacHintCard({required this.onOpenSystemSettings});

  final VoidCallback onOpenSystemSettings;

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
          const Row(
            children: [
              Icon(Icons.desktop_mac_rounded, color: Color(0xFF60A5FA)),
              SizedBox(width: 8),
              Text(
                'macOS 弹窗提示',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            '若没有横幅弹窗，请将系统设置中的通知样式改为“横幅”，并允许声音与提醒。',
            style: TextStyle(color: Colors.white60, fontSize: 12),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: onOpenSystemSettings,
              icon: const Icon(Icons.settings, size: 16),
              label: const Text('打开 macOS 通知设置'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: AppColors.borderDark),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReminderItemCard extends StatelessWidget {
  const _ReminderItemCard({
    required this.item,
    required this.onToggle,
    required this.onEdit,
    required this.onDelete,
  });

  final _NotificationReminderItem item;
  final ValueChanged<bool> onToggle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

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
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: item.accentColor.withOpacity(0.18),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(item.icon, color: item.accentColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '每日 ${_formatReminderTime(item.hour, item.minute)} · ${item.typeLabel}',
                      style:
                          const TextStyle(color: Colors.white60, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Switch(
                value: item.enabled,
                onChanged: onToggle,
                activeColor: AppColors.primary,
                inactiveThumbColor: Colors.white38,
                inactiveTrackColor: Colors.white10,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit, size: 16),
                  label: const Text('编辑'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white70,
                    side: const BorderSide(color: AppColors.borderDark),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_outline, size: 16),
                  label: const Text('删除'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.redAccent,
                    side: BorderSide(
                      color: Colors.redAccent.withOpacity(0.35),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ReminderEditorResult {
  const _ReminderEditorResult({
    required this.title,
    required this.hour,
    required this.minute,
    required this.enabled,
    required this.category,
    required this.exerciseType,
    this.customExerciseName,
  });

  final String title;
  final int hour;
  final int minute;
  final bool enabled;
  final String category;
  final String exerciseType;
  final String? customExerciseName;
}

class _NotificationReminderItem {
  const _NotificationReminderItem({
    required this.id,
    required this.title,
    required this.hour,
    required this.minute,
    required this.enabled,
    this.category = _kReminderCategoryGeneral,
    this.exerciseType = _kExerciseTypeWalk,
    this.customExerciseName,
  });

  final int id;
  final String title;
  final int hour;
  final int minute;
  final bool enabled;
  final String category;
  final String exerciseType;
  final String? customExerciseName;

  static String inferCategory(String title) {
    final normalized = title.trim();
    if (normalized.contains('饮水')) return _kReminderCategoryHydration;
    if (normalized.contains('用药')) return _kReminderCategoryMedication;
    if (normalized.contains('跑步') ||
        normalized.contains('散步') ||
        normalized.contains('骑行') ||
        normalized.contains('骑车') ||
        normalized.contains('运动')) {
      return _kReminderCategoryExercise;
    }
    return _kReminderCategoryGeneral;
  }

  static String inferExerciseType(String title) {
    final normalized = title.trim();
    if (normalized.contains('跑步')) return _kExerciseTypeRun;
    if (normalized.contains('散步') || normalized.contains('走路')) {
      return _kExerciseTypeWalk;
    }
    if (normalized.contains('骑行') || normalized.contains('骑车')) {
      return _kExerciseTypeCycle;
    }
    if (normalized.contains('运动')) return _kExerciseTypeWalk;
    return _kExerciseTypeWalk;
  }

  static String exerciseTypeLabel(
    String type, {
    String? customName,
  }) {
    switch (type) {
      case _kExerciseTypeRun:
        return '跑步';
      case _kExerciseTypeCycle:
        return '骑行';
      case _kExerciseTypeCustom:
        final text = (customName ?? '').trim();
        return text.isEmpty ? '自定义运动' : text;
      default:
        return '散步';
    }
  }

  String get normalizedCategory {
    switch (category) {
      case _kReminderCategoryHydration:
      case _kReminderCategoryMedication:
      case _kReminderCategoryExercise:
      case _kReminderCategoryGeneral:
        return category;
      default:
        return inferCategory(title);
    }
  }

  String get normalizedExerciseType {
    if (normalizedCategory != _kReminderCategoryExercise) {
      return _kExerciseTypeWalk;
    }
    switch (exerciseType) {
      case _kExerciseTypeRun:
      case _kExerciseTypeCycle:
      case _kExerciseTypeCustom:
      case _kExerciseTypeWalk:
        return exerciseType;
      default:
        return inferExerciseType(title);
    }
  }

  String get typeLabel {
    switch (normalizedCategory) {
      case _kReminderCategoryHydration:
        return '饮水';
      case _kReminderCategoryMedication:
        return '用药';
      case _kReminderCategoryExercise:
        return '运动·${exerciseTypeLabel(normalizedExerciseType, customName: customExerciseName)}';
      default:
        return '通用';
    }
  }

  IconData get icon {
    switch (normalizedCategory) {
      case _kReminderCategoryHydration:
        return Icons.water_drop;
      case _kReminderCategoryMedication:
        return Icons.medication;
      case _kReminderCategoryExercise:
        switch (normalizedExerciseType) {
          case _kExerciseTypeRun:
            return Icons.directions_run;
          case _kExerciseTypeCycle:
            return Icons.pedal_bike;
          case _kExerciseTypeCustom:
            return Icons.fitness_center;
          default:
            return Icons.directions_walk;
        }
      default:
        return Icons.alarm;
    }
  }

  Color get accentColor {
    switch (normalizedCategory) {
      case _kReminderCategoryHydration:
        return const Color(0xFF60A5FA);
      case _kReminderCategoryMedication:
        return const Color(0xFFF97316);
      case _kReminderCategoryExercise:
        switch (normalizedExerciseType) {
          case _kExerciseTypeRun:
            return const Color(0xFFEF4444);
          case _kExerciseTypeCycle:
            return const Color(0xFF3B82F6);
          case _kExerciseTypeCustom:
            return const Color(0xFFA78BFA);
          default:
            return AppColors.primary;
        }
      default:
        return AppColors.primary;
    }
  }

  _NotificationReminderItem copyWith({
    String? title,
    int? hour,
    int? minute,
    bool? enabled,
    String? category,
    String? exerciseType,
    String? customExerciseName,
  }) {
    return _NotificationReminderItem(
      id: id,
      title: title ?? this.title,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
      enabled: enabled ?? this.enabled,
      category: category ?? this.category,
      exerciseType: exerciseType ?? this.exerciseType,
      customExerciseName: customExerciseName ?? this.customExerciseName,
    );
  }

  factory _NotificationReminderItem.fromJson(Map<String, dynamic> json) {
    final id = _toInt(json['id'], fallback: 0);
    final title = '${json['title'] ?? ''}'.trim();
    final hour = _toInt(json['hour'], fallback: 9).clamp(0, 23);
    final minute = _toInt(json['minute'], fallback: 0).clamp(0, 59);
    final enabled = _toBool(json['enabled']);
    final rawCategory = '${json['category'] ?? ''}'.trim();
    final category = switch (rawCategory) {
      _kReminderCategoryGeneral => _kReminderCategoryGeneral,
      _kReminderCategoryHydration => _kReminderCategoryHydration,
      _kReminderCategoryMedication => _kReminderCategoryMedication,
      _kReminderCategoryExercise => _kReminderCategoryExercise,
      _ => inferCategory(title),
    };
    final rawExerciseType = '${json['exerciseType'] ?? ''}'.trim();
    final exerciseType = switch (rawExerciseType) {
      _kExerciseTypeWalk => _kExerciseTypeWalk,
      _kExerciseTypeRun => _kExerciseTypeRun,
      _kExerciseTypeCycle => _kExerciseTypeCycle,
      _kExerciseTypeCustom => _kExerciseTypeCustom,
      _ => inferExerciseType(title),
    };
    final customExerciseName = '${json['customExerciseName'] ?? ''}'.trim();
    return _NotificationReminderItem(
      id: id,
      title: title,
      hour: hour,
      minute: minute,
      enabled: enabled,
      category: category,
      exerciseType: exerciseType,
      customExerciseName:
          customExerciseName.isEmpty ? null : customExerciseName,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'hour': hour,
      'minute': minute,
      'enabled': enabled,
      'category': normalizedCategory,
      'exerciseType': normalizedExerciseType,
      'customExerciseName': customExerciseName ?? '',
    };
  }
}

class _NotificationReminderService {
  _NotificationReminderService._();

  static final instance = _NotificationReminderService._();
  static const _androidChannelId = 'health_daily_reminders';
  static const _androidChannelName = '健康提醒';
  static const _androidChannelDescription = '每日自定义健康提醒';
  static const _testNotificationId = 900001;

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  bool _available = true;

  bool get isAvailable => _available;

  Future<void> init() async {
    if (_initialized || !_available) return;

    try {
      final initializationSettings = InitializationSettings(
        android: const AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: const DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
          defaultPresentAlert: true,
          defaultPresentBadge: true,
          defaultPresentSound: true,
          defaultPresentBanner: true,
          defaultPresentList: true,
        ),
        macOS: const DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
          defaultPresentAlert: true,
          defaultPresentBadge: true,
          defaultPresentSound: true,
          defaultPresentBanner: true,
          defaultPresentList: true,
        ),
      );
      await _plugin.initialize(initializationSettings);
      await _configureTimezone();
      _initialized = true;
    } on MissingPluginException {
      _available = false;
      _initialized = false;
    } on PlatformException catch (error) {
      // Some devices return channel-error before full reinstall after adding plugin.
      if (error.code == 'channel-error') {
        _available = false;
        _initialized = false;
        return;
      }
      rethrow;
    }
  }

  Future<void> _configureTimezone() async {
    tz.initializeTimeZones();
    try {
      final timezoneName = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(timezoneName));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('Asia/Shanghai'));
    }
  }

  Future<bool> hasPermission() async {
    await init();
    if (!_available) return false;
    if (_isAndroid) {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      return await android?.areNotificationsEnabled() ?? true;
    }
    if (_isIOS) {
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      final options = await ios?.checkPermissions();
      return options?.isEnabled ?? false;
    }
    if (_isMacOS) {
      final macos = _plugin.resolvePlatformSpecificImplementation<
          MacOSFlutterLocalNotificationsPlugin>();
      final options = await macos?.checkPermissions();
      return options?.isEnabled ?? false;
    }
    return true;
  }

  Future<bool> requestPermission() async {
    await init();
    if (!_available) return false;
    if (_isAndroid) {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final granted = await android?.requestNotificationsPermission();
      return granted ?? true;
    }
    if (_isIOS) {
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      final granted = await ios?.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      return granted ?? false;
    }
    if (_isMacOS) {
      final macos = _plugin.resolvePlatformSpecificImplementation<
          MacOSFlutterLocalNotificationsPlugin>();
      final granted = await macos?.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      return granted ?? false;
    }
    return true;
  }

  Future<void> scheduleDaily(_NotificationReminderItem reminder) async {
    await init();
    if (!_available) {
      debugPrint('[Notification] plugin not available, skip scheduling');
      return;
    }
    await requestExactAlarmPermissionIfNeeded();

    final details = NotificationDetails(
      android: const AndroidNotificationDetails(
        _androidChannelId,
        _androidChannelName,
        channelDescription: _androidChannelDescription,
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
        presentBanner: true,
        presentList: true,
      ),
      macOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
        presentBanner: true,
        presentList: true,
      ),
    );

    final preferredMode = await _resolveAndroidScheduleMode();
    await _plugin.cancel(reminder.id);
    final scheduleTime = _nextTime(reminder.hour, reminder.minute);

    debugPrint('[Notification] scheduling id=${reminder.id} '
        'title="${reminder.title}" '
        'at=$scheduleTime  mode=$preferredMode  '
        'now=${tz.TZDateTime.now(tz.local)}');

    try {
      await _plugin.zonedSchedule(
        reminder.id,
        reminder.title,
        '现在是 ${_formatReminderTime(reminder.hour, reminder.minute)}，请按计划执行。',
        scheduleTime,
        details,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.time,
        androidScheduleMode: preferredMode,
      );
      debugPrint('[Notification] zonedSchedule OK (mode=$preferredMode)');
    } on PlatformException catch (e) {
      debugPrint('[Notification] exact schedule failed: $e, trying inexact');
      await _plugin.zonedSchedule(
        reminder.id,
        reminder.title,
        '现在是 ${_formatReminderTime(reminder.hour, reminder.minute)}，请按计划执行。',
        scheduleTime,
        details,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.time,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
      debugPrint('[Notification] inexact schedule OK');
    }

    // Verify the notification is actually in the pending queue.
    final pending = await _plugin.pendingNotificationRequests();
    final found = pending.any((n) => n.id == reminder.id);
    debugPrint('[Notification] pending count=${pending.length}, '
        'id=${reminder.id} found=$found');
  }

  Future<void> cancel(int id) async {
    await init();
    if (!_available) return;
    await _plugin.cancel(id);
  }

  /// Returns `true` when the test notification was successfully posted.
  Future<bool> showTestNotificationNow() async {
    await init();
    if (!_available) {
      debugPrint('[Notification] plugin unavailable, cannot show test');
      return false;
    }
    final details = NotificationDetails(
      android: const AndroidNotificationDetails(
        _androidChannelId,
        _androidChannelName,
        channelDescription: _androidChannelDescription,
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
        presentBanner: true,
        presentList: true,
      ),
      macOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
        presentBanner: true,
        presentList: true,
        interruptionLevel: InterruptionLevel.timeSensitive,
      ),
    );
    try {
      await _plugin.show(
        _testNotificationId,
        '提醒测试',
        '本地通知链路已打通，后续会按你设置的时间提醒。',
        details,
      );
      debugPrint('[Notification] test notification posted successfully');
      return true;
    } catch (e) {
      debugPrint('[Notification] test notification failed: $e');
      return false;
    }
  }

  Future<void> requestExactAlarmPermissionIfNeeded() async {
    await init();
    if (!_available || !_isAndroid) return;
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return;
    try {
      final canExact = await android.canScheduleExactNotifications();
      if (canExact == false) {
        await android.requestExactAlarmsPermission();
      }
    } catch (_) {
      // Ignore on unsupported system versions.
    }
  }

  Future<AndroidScheduleMode> _resolveAndroidScheduleMode() async {
    if (!_isAndroid) {
      return AndroidScheduleMode.exactAllowWhileIdle;
    }
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) {
      return AndroidScheduleMode.inexactAllowWhileIdle;
    }
    try {
      final canExact = await android.canScheduleExactNotifications();
      if (canExact == true) {
        return AndroidScheduleMode.exactAllowWhileIdle;
      }
    } catch (_) {
      // Fallback below.
    }
    return AndroidScheduleMode.inexactAllowWhileIdle;
  }

  tz.TZDateTime _nextTime(int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    // Build target time with seconds = 0; compare only by hour:minute so that
    // a target in the *current* minute (but seconds already past :00) is NOT
    // mistakenly pushed to the next day.
    var scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    // Use hour:minute comparison instead of isBefore so that second-level
    // differences within the same minute don't cause a 1-day skip.
    final nowMinutes = now.hour * 60 + now.minute;
    final targetMinutes = hour * 60 + minute;
    if (targetMinutes <= nowMinutes) {
      // Target minute has arrived or already passed today → schedule tomorrow.
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }
}

String _formatReminderTime(int hour, int minute) {
  final hh = hour.toString().padLeft(2, '0');
  final mm = minute.toString().padLeft(2, '0');
  return '$hh:$mm';
}

int _toInt(Object? value, {required int fallback}) {
  if (value is int) return value;
  if (value is double) return value.round();
  if (value is String) {
    final parsed = int.tryParse(value.trim());
    if (parsed != null) return parsed;
  }
  return fallback;
}

bool _toBool(Object? value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    final normalized = value.trim().toLowerCase();
    if (normalized == 'true' || normalized == '1') return true;
  }
  return false;
}
