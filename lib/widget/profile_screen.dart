part of '../main.dart';

class _UserMedicalProfile {
  const _UserMedicalProfile({
    required this.userId,
    required this.name,
    required this.email,
    required this.age,
    required this.gender,
    required this.heightCm,
    required this.weightKg,
    required this.chronicHistory,
    required this.allergyHistory,
  });

  static const defaultUserId = 'guest-local';
  static const defaultName = 'Alex Doe';
  static const defaultEmail = '';
  static const defaultAge = 28;
  static const defaultGender = '男';
  static const defaultHeightCm = 180;
  static const defaultWeightKg = 75;
  static const defaultChronicHistory = <String>[];
  static const defaultAllergyHistory = <String>[];

  final String userId;
  final String name;
  final String email;
  final int age;
  final String gender;
  final int heightCm;
  final int weightKg;
  final List<String> chronicHistory;
  final List<String> allergyHistory;

  factory _UserMedicalProfile.defaults() {
    return const _UserMedicalProfile(
      userId: defaultUserId,
      name: defaultName,
      email: defaultEmail,
      age: defaultAge,
      gender: defaultGender,
      heightCm: defaultHeightCm,
      weightKg: defaultWeightKg,
      chronicHistory: defaultChronicHistory,
      allergyHistory: defaultAllergyHistory,
    );
  }

  _UserMedicalProfile copyWith({
    String? userId,
    String? name,
    String? email,
    int? age,
    String? gender,
    int? heightCm,
    int? weightKg,
    List<String>? chronicHistory,
    List<String>? allergyHistory,
  }) {
    return _UserMedicalProfile(
      userId: userId ?? this.userId,
      name: name ?? this.name,
      email: email ?? this.email,
      age: age ?? this.age,
      gender: gender ?? this.gender,
      heightCm: heightCm ?? this.heightCm,
      weightKg: weightKg ?? this.weightKg,
      chronicHistory: List<String>.from(chronicHistory ?? this.chronicHistory),
      allergyHistory: List<String>.from(allergyHistory ?? this.allergyHistory),
    );
  }
}

class _UserMedicalProfileStore {
  static _UserMedicalProfile _cached = _UserMedicalProfile.defaults();
  static bool _hasLoadedRemote = false;
  static Future<_UserMedicalProfile>? _loadingFuture;
  static String _activeUserId = _UserMedicalProfile.defaultUserId;
  static Object? _lastLoadError;

  static _UserMedicalProfile current() => _cached;
  static Object? get lastLoadError => _lastLoadError;

  static Future<_UserMedicalProfile> load({bool forceRefresh = false}) async {
    _syncFromAuth();

    if (await _AuthLocalStorage.isAdmin()) {
      _hasLoadedRemote = true;
      _lastLoadError = null;
      return _cached;
    }

    if (!forceRefresh && _hasLoadedRemote) {
      return _cached;
    }

    final existingFuture = _loadingFuture;
    if (existingFuture != null) {
      return existingFuture;
    }

    final future = _loadFromRemote();
    _loadingFuture = future;
    try {
      return await future;
    } finally {
      if (identical(_loadingFuture, future)) {
        _loadingFuture = null;
      }
    }
  }

  static Future<_UserMedicalProfile> _loadFromRemote() async {
    final userId = _cached.userId;
    if (userId == _UserMedicalProfile.defaultUserId) {
      _lastLoadError = null;
      _hasLoadedRemote = true;
      return _cached;
    }

    try {
      final record = await _withDbRetry(
        () => pb.collection('users').getOne(userId),
      );

      // 安全地读取 json 字段（支持 List 和 null）
      List<String> _safeReadJsonList(String field) {
        try {
          final raw = record.get<List<dynamic>>(field);
          if (raw == null) return const [];
          return _asStringList(raw);
        } catch (_) {
          // PocketBase json 字段可能编码异常，尝试作为字符串解析
          try {
            final text = record.getStringValue(field, '');
            if (text.isEmpty) return const [];
            final decoded = jsonDecode(text);
            if (decoded is List) return _asStringList(decoded);
            return const [];
          } catch (_) {
            return const [];
          }
        }
      }

      final chronic = _safeReadJsonList('chronicHistory');
      final allergy = _safeReadJsonList('allergyHistory');

      _cached = _cached.copyWith(
        name: record.getStringValue('name', _cached.name),
        email: record.getStringValue('email', _cached.email),
        age: record.getIntValue('age', _cached.age),
        gender: record.getStringValue('gender', _cached.gender),
        heightCm: record.getIntValue('heightCm', _cached.heightCm),
        weightKg: record.getIntValue('weightKg', _cached.weightKg),
        chronicHistory: chronic,
        allergyHistory: allergy,
      );

      _lastLoadError = null;
      _hasLoadedRemote = true;
    } catch (error) {
      _lastLoadError = error;
      // Keep cached data as fallback when offline or network fails.
    }

    return _cached;
  }

  static Future<_UserMedicalProfile> save(_UserMedicalProfile profile) async {
    final isAdmin = await _AuthLocalStorage.isAdmin();
    if (isAdmin) {
      debugPrint('保存跳过: 管理员账号不保存个人医疗档案');
      return profile;
    }

    final record = pb.authStore.record;
    if (record == null) {
      debugPrint('保存医疗档案失败: 用户未登录');
      throw StateError('当前未登录，无法同步医疗记录到 PocketBase');
    }

    debugPrint('开始保存医疗档案到 PocketBase');
    debugPrint('  用户ID: ${record.id}');

    final next = profile.copyWith(
      userId: record.id,
      name: _asNonEmptyString(
        record.getStringValue('name'),
        fallback: _asNonEmptyString(
          profile.name,
          fallback: _UserMedicalProfile.defaultName,
        ),
      ),
      email: _asNonEmptyString(
        record.getStringValue('email'),
        fallback: _asNonEmptyString(
          profile.email,
          fallback: _UserMedicalProfile.defaultEmail,
        ),
      ),
      age: profile.age <= 0 ? _UserMedicalProfile.defaultAge : profile.age,
      gender: _asNonEmptyString(
        profile.gender,
        fallback: _UserMedicalProfile.defaultGender,
      ),
      heightCm: profile.heightCm <= 0
          ? _UserMedicalProfile.defaultHeightCm
          : profile.heightCm,
      weightKg: profile.weightKg <= 0
          ? _UserMedicalProfile.defaultWeightKg
          : profile.weightKg,
      chronicHistory: _normalize(profile.chronicHistory),
      allergyHistory: _normalize(profile.allergyHistory),
    );

    await _withDbRetry(
      () => pb.collection('users').update(next.userId, body: {
        'name': next.name,
        'age': next.age,
        'gender': next.gender,
        'heightCm': next.heightCm,
        'weightKg': next.weightKg,
        'chronicHistory': next.chronicHistory,
        'allergyHistory': next.allergyHistory,
      }),
    );

    debugPrint('PocketBase 保存成功: users/${next.userId}');
    debugPrint('  - 慢性病史: ${next.chronicHistory}');
    debugPrint('  - 过敏史: ${next.allergyHistory}');

    _activeUserId = next.userId;
    _cached = next;
    _hasLoadedRemote = true;
    return _cached;
  }

  static void _syncFromAuth() {
    final record = pb.authStore.record;
    final uid = (record?.id ?? '').trim();
    final resolvedUserId =
        uid.isEmpty ? _UserMedicalProfile.defaultUserId : uid;
    final isSwitched = _activeUserId != resolvedUserId;

    if (isSwitched) {
      _activeUserId = resolvedUserId;
      _hasLoadedRemote = false;
      _cached = _UserMedicalProfile.defaults().copyWith(
        userId: resolvedUserId,
        name: _asNonEmptyString(
          record?.getStringValue('name'),
          fallback: _UserMedicalProfile.defaultName,
        ),
        email: _asNonEmptyString(
          record?.getStringValue('email'),
          fallback: _UserMedicalProfile.defaultEmail,
        ),
        age: record?.getIntValue('age', _UserMedicalProfile.defaultAge) ?? _UserMedicalProfile.defaultAge,
        gender: _asNonEmptyString(
          record?.getStringValue('gender'),
          fallback: _UserMedicalProfile.defaultGender,
        ),
        heightCm: record?.getIntValue('heightCm', _UserMedicalProfile.defaultHeightCm) ?? _UserMedicalProfile.defaultHeightCm,
        weightKg: record?.getIntValue('weightKg', _UserMedicalProfile.defaultWeightKg) ?? _UserMedicalProfile.defaultWeightKg,
        chronicHistory: _asStringList(record?.get<List<dynamic>>('chronicHistory')),
        allergyHistory: _asStringList(record?.get<List<dynamic>>('allergyHistory')),
      );
      return;
    }

    _cached = _cached.copyWith(
      userId: resolvedUserId,
      name: _asNonEmptyString(
        record?.getStringValue('name'),
        fallback: _cached.name,
      ),
      email: _asNonEmptyString(
        record?.getStringValue('email'),
        fallback: _cached.email,
      ),
    );
  }

  static String _asNonEmptyString(dynamic raw, {required String fallback}) {
    final value = raw?.toString().trim() ?? '';
    if (value.isEmpty) return fallback;
    return value;
  }

  static List<String> _asStringList(dynamic raw) {
    if (raw is! List) return const [];
    return _normalize(raw.map((item) => item.toString()).toList());
  }

  static List<String> _normalize(List<String> raw) {
    final seen = <String>{};
    final values = <String>[];
    for (final item in raw) {
      final value = item.trim();
      if (value.isEmpty || seen.contains(value)) continue;
      seen.add(value);
      values.add(value);
    }
    return values;
  }

  static bool _isDbLockedError(Object error) {
    final message = error.toString().toLowerCase();
    return message.contains('database is locked') ||
        message.contains('sqlite_busy');
  }

  static bool _isTransientNetworkError(Object error) {
    if (error is ClientException) {
      final status = error.statusCode;
      if (status == 0 || status >= 500) return true;
    }

    final message = error.toString().toLowerCase();
    return message.contains('socketexception') ||
        message.contains('network is unreachable') ||
        message.contains('connection refused') ||
        message.contains('timed out') ||
        message.contains('unavailable');
  }

  static Future<T> _withDbRetry<T>(Future<T> Function() task) async {
    const delays = <Duration>[
      Duration(milliseconds: 120),
      Duration(milliseconds: 300),
      Duration(milliseconds: 600),
      Duration(milliseconds: 1000),
    ];

    for (var attempt = 0; attempt <= delays.length; attempt++) {
      try {
        return await task();
      } catch (error) {
        final isLocked = _isDbLockedError(error);
        final isNetworkTransient = _isTransientNetworkError(error);
        final hasRetry = attempt < delays.length;
        if ((!isLocked && !isNetworkTransient) || !hasRetry) rethrow;

        await Future.delayed(delays[attempt]);
      }
    }

    throw StateError('Unexpected PocketBase retry state');
  }
}

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.onLogout,
  });

  final Future<void> Function() onLogout;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static const _avatarStorageKey = 'profile_avatar_path';
  static const _defaultAvatarUrl =
      'https://lh3.googleusercontent.com/aida-public/AB6AXuAHZJXWwXLP1H5d5WLP1z7jDGL2cvqsZVxfkxiYyvDm9vqXYLXyW-OpPP_WwkvF3vnw7eFirqfFU_KIbHlOZ1EWGuHNmmB_kX9MoB_1dj3xHzsQCOo-ivx8GXYhfakKJvnkNQHeFxP7ntZl_oeeCdo1vsX-AOAy3HnS_ADtliF9myPXIuuEf2l_zBbJSv2wiSg1i0-uan9x4C-UDSaRCW0G8KHiwz69xB4Aspx-cf19abzp5AvV5a8M1u4nim2NiOjI8ARpc4B8YZXa';

  String? _avatarPath;
  bool _isUploadingAvatar = false;
  bool _isMedicalLoading = true;
  bool _isMedicalSaving = false;
  bool _isLoggingOut = false;
  bool _hasShownMedicalLoadError = false;
  bool _isAdmin = false;
  StreamSubscription<AuthStoreEvent>? _authSubscription;
  _UserMedicalProfile _medicalProfile = _UserMedicalProfileStore.current();

  @override
  void initState() {
    super.initState();
    _restoreAvatar();
    _loadMedicalProfile();
    _checkAdmin();
    _authSubscription = pb.authStore.onChange.listen((event) {
      if (!mounted) return;
      final nextUid = (event.record?.id ?? '').trim();
      final resolvedUid = nextUid.isEmpty
          ? _UserMedicalProfile.defaultUserId
          : nextUid;
      if (resolvedUid == _medicalProfile.userId && !_isMedicalLoading) return;
      _loadMedicalProfile();
    });
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  Future<void> _restoreAvatar() async {
    final prefs = await SharedPreferences.getInstance();
    final savedPath = prefs.getString(_avatarStorageKey);
    if (savedPath == null || savedPath.isEmpty) return;

    final exists = await File(savedPath).exists();
    if (!exists) {
      await prefs.remove(_avatarStorageKey);
      return;
    }

    if (!mounted) return;
    setState(() => _avatarPath = savedPath);
  }

  Future<Directory> _resolveAvatarDir() async {
    Directory baseDir;
    if (_isAndroid) {
      final externalDir = await getExternalStorageDirectory();
      baseDir = externalDir ?? await getApplicationDocumentsDirectory();
    } else {
      baseDir = await getApplicationDocumentsDirectory();
    }

    final avatarDir = Directory('${baseDir.path}/avatar');
    if (!await avatarDir.exists()) {
      await avatarDir.create(recursive: true);
    }
    return avatarDir;
  }

  String _safeImageExtension(String fileName) {
    final dot = fileName.lastIndexOf('.');
    if (dot <= 0 || dot == fileName.length - 1) return '.jpg';

    final ext = fileName.substring(dot).toLowerCase();
    const allowed = <String>{'.jpg', '.jpeg', '.png', '.webp', '.heic'};
    return allowed.contains(ext) ? ext : '.jpg';
  }

  Future<void> _pickAvatar() async {
    if (_isUploadingAvatar) return;
    setState(() => _isUploadingAvatar = true);

    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: false,
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;

      final picked = result.files.single;
      final avatarDir = await _resolveAvatarDir();
      final ext = _safeImageExtension(picked.name);
      final targetFile = File('${avatarDir.path}/profile_avatar$ext');

      if (picked.bytes != null) {
        await targetFile.writeAsBytes(picked.bytes!, flush: true);
      } else if (picked.path != null && picked.path!.isNotEmpty) {
        await File(picked.path!).copy(targetFile.path);
      } else {
        _showHint('无法读取所选文件');
        return;
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_avatarStorageKey, targetFile.path);

      if (!mounted) return;
      setState(() => _avatarPath = targetFile.path);
      _showHint('头像已保存到本地存储');
    } catch (_) {
      _showHint('上传头像失败，请重试');
    } finally {
      if (!mounted) return;
      setState(() => _isUploadingAvatar = false);
    }
  }

  ImageProvider<Object> _avatarProvider() {
    final path = _avatarPath;
    if (path != null && path.isNotEmpty) {
      final file = File(path);
      if (file.existsSync()) {
        return FileImage(file);
      }
    }
    return _demoImageProvider(_defaultAvatarUrl);
  }

  void _showHint(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text)),
    );
  }

  String _readableLoadError(Object error) {
    if (error is ClientException) {
      final status = error.statusCode;
      if (status == 401 || status == 403) {
        return '登录已失效，请重新登录';
      }
      if (status == 0 || status >= 500) {
        return 'PocketBase 服务当前不可用，请检查网络或稍后重试';
      }
      final msg = error.response['message']?.toString();
      if (msg != null && msg.isNotEmpty) {
        return '读取云端医疗记录失败: $msg';
      }
    }

    final raw = error.toString().toLowerCase();
    if (raw.contains('database is locked') || raw.contains('sqlite_busy')) {
      return '本地数据库繁忙，请稍后重试';
    }
    if (raw.contains('network') || raw.contains('socketexception')) {
      return '网络异常，读取云端医疗记录失败，请检查网络后重试';
    }
    return '读取云端医疗记录失败，当前显示本地缓存';
  }

  Future<void> _logout() async {
    if (_isLoggingOut) return;
    setState(() => _isLoggingOut = true);
    try {
      await widget.onLogout();
    } catch (_) {
      _showHint('退出登录失败，请重试');
    } finally {
      if (!mounted) return;
      setState(() => _isLoggingOut = false);
    }
  }

  String _displayUserId(String raw) {
    if (raw.length <= 16) return raw;
    return '${raw.substring(0, 8)}...${raw.substring(raw.length - 4)}';
  }

  Future<void> _openBasicProfileEditor() async {
    if (_isMedicalSaving) return;

    String ageText = '${_medicalProfile.age}';
    String heightText = '${_medicalProfile.heightCm}';
    String weightText = '${_medicalProfile.weightKg}';
    var genderValue = _normalizeGender(_medicalProfile.gender);
    String? errorText;

    final next = await showDialog<_UserMedicalProfile>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              backgroundColor: AppColors.surfaceDark,
              title: const Text('编辑基础档案'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextFormField(
                      keyboardType: TextInputType.number,
                      initialValue: ageText,
                      decoration: const InputDecoration(
                        labelText: '年龄',
                        hintText: '例如 28',
                      ),
                      onChanged: (value) => ageText = value,
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: genderValue,
                      decoration: const InputDecoration(labelText: '性别'),
                      items: const [
                        DropdownMenuItem(value: '男', child: Text('男')),
                        DropdownMenuItem(value: '女', child: Text('女')),
                        DropdownMenuItem(value: '其他', child: Text('其他')),
                      ],
                      onChanged: (value) {
                        if (value == null) return;
                        setDialogState(() => genderValue = value);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      keyboardType: TextInputType.number,
                      initialValue: heightText,
                      decoration: const InputDecoration(
                        labelText: '身高(cm)',
                        hintText: '例如 180',
                      ),
                      onChanged: (value) => heightText = value,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      keyboardType: TextInputType.number,
                      initialValue: weightText,
                      decoration: const InputDecoration(
                        labelText: '体重(kg)',
                        hintText: '例如 75',
                      ),
                      onChanged: (value) => weightText = value,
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
                    final age = int.tryParse(ageText.trim());
                    final height = int.tryParse(heightText.trim());
                    final weight = int.tryParse(weightText.trim());

                    if (age == null ||
                        height == null ||
                        weight == null ||
                        age < 1 ||
                        age > 120 ||
                        height < 50 ||
                        height > 260 ||
                        weight < 10 ||
                        weight > 350) {
                      setDialogState(
                        () => errorText = '请输入有效数据：年龄1-120，身高50-260，体重10-350',
                      );
                      return;
                    }

                    Navigator.of(dialogContext).pop(
                      _medicalProfile.copyWith(
                        age: age,
                        gender: genderValue,
                        heightCm: height,
                        weightKg: weight,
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

    if (next == null) return;
    await _persistMedicalProfile(next, successText: '个人档案已同步到云端');
  }

  String _normalizeGender(String gender) {
    const allowed = <String>{'男', '女', '其他'};
    if (allowed.contains(gender)) return gender;
    return '其他';
  }

  Future<void> _loadMedicalProfile() async {
    if (mounted && !_isMedicalLoading) {
      setState(() => _isMedicalLoading = true);
    }

    final loaded = await _UserMedicalProfileStore.load(forceRefresh: true);
    final loadError = _UserMedicalProfileStore.lastLoadError;
    if (!mounted) return;
    setState(() {
      _medicalProfile = loaded;
      _isMedicalLoading = false;
    });

    if (loadError == null) {
      _hasShownMedicalLoadError = false;
      return;
    }
    if (_hasShownMedicalLoadError) return;

    _hasShownMedicalLoadError = true;
    if (pb.authStore.record == null) {
      _showHint('当前登录状态失效，请重新登录后再拉取医疗记录');
      return;
    }
    _showHint(_readableLoadError(loadError));
  }

  Future<String?> _promptMedicalItemInput({
    required String title,
    required String hintText,
  }) async {
    String value = '';
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppColors.surfaceDark,
          title: Text(title),
          content: TextField(
            autofocus: true,
            decoration: InputDecoration(hintText: hintText),
            onChanged: (text) => value = text,
            onSubmitted: (_) => Navigator.of(dialogContext).pop(value.trim()),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(value.trim()),
              child: const Text('保存'),
            ),
          ],
        );
      },
    );
    return result;
  }

  Future<void> _persistMedicalProfile(
    _UserMedicalProfile next, {
    required String successText,
  }) async {
    debugPrint('准备保存医疗档案到 PocketBase');
    debugPrint('  - 慢性病史: ${next.chronicHistory}');
    debugPrint('  - 过敏史: ${next.allergyHistory}');
    debugPrint('  - 年龄: ${next.age}, 性别: ${next.gender}');
    debugPrint('  - 身高: ${next.heightCm}cm, 体重: ${next.weightKg}kg');

    setState(() {
      _medicalProfile = next;
      _isMedicalSaving = true;
    });

    try {
      final saved = await _UserMedicalProfileStore.save(next);
      debugPrint('医疗档案保存成功到 PocketBase');
      if (!mounted) return;
      setState(() => _medicalProfile = saved);
      final isAdmin = await _AuthLocalStorage.isAdmin();
      _showHint(isAdmin ? '档案已本地保存（管理员不启用云同步）' : successText);
    } catch (error) {
      debugPrint('医疗档案保存失败: $error');
      _showHint('同步到云端失败，请检查网络后重试');
    } finally {
      if (!mounted) return;
      setState(() => _isMedicalSaving = false);
    }
  }

  Future<void> _addMedicalRecord(_MedicalRecordType type) async {
    if (_isMedicalSaving) return;

    final title = type == _MedicalRecordType.chronic ? '新增慢性病史' : '新增过敏史';
    final hint = type == _MedicalRecordType.chronic ? '例如：糖尿病' : '例如：海鲜';
    final input = await _promptMedicalItemInput(title: title, hintText: hint);
    if (input == null || input.isEmpty) return;

    final source = type == _MedicalRecordType.chronic
        ? _medicalProfile.chronicHistory
        : _medicalProfile.allergyHistory;
    if (source.contains(input)) {
      _showHint('该记录已存在');
      return;
    }

    final next = type == _MedicalRecordType.chronic
        ? _medicalProfile.copyWith(chronicHistory: [...source, input])
        : _medicalProfile.copyWith(allergyHistory: [...source, input]);

    await _persistMedicalProfile(next, successText: '医疗记录已同步到云端');
  }

  Future<void> _removeMedicalRecord(
    _MedicalRecordType type,
    String value,
  ) async {
    if (_isMedicalSaving) return;

    final source = type == _MedicalRecordType.chronic
        ? _medicalProfile.chronicHistory
        : _medicalProfile.allergyHistory;
    final nextValues = source.where((item) => item != value).toList();

    final next = type == _MedicalRecordType.chronic
        ? _medicalProfile.copyWith(chronicHistory: nextValues)
        : _medicalProfile.copyWith(allergyHistory: nextValues);

    await _persistMedicalProfile(next, successText: '医疗记录已更新到云端');
  }

  Future<void> _openNotificationSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const NotificationSettingsScreen(),
      ),
    );
  }

  Future<void> _checkAdmin() async {
    final isAdmin = await _AuthLocalStorage.isAdmin();
    if (!mounted) return;
    setState(() => _isAdmin = isAdmin);
  }

  void _openAdminPanel() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const AdminPanelScreen(),
      ),
    );
  }

  Widget _buildAvatarStack({double radius = 56}) {
    final avatarSize = radius * 2;
    return Stack(
      alignment: Alignment.center,
      children: [
        GestureDetector(
          onTap: _pickAvatar,
          child: CircleAvatar(
            radius: radius,
            backgroundImage: _avatarProvider(),
            backgroundColor: Colors.white10,
          ),
        ),
        if (_isUploadingAvatar)
          Container(
            width: avatarSize,
            height: avatarSize,
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.4),
              shape: BoxShape.circle,
            ),
            child: const Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    AppColors.primary,
                  ),
                ),
              ),
            ),
          ),
        Positioned(
          bottom: 4,
          right: 4,
          child: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: AppColors.backgroundDark,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.surfaceDark),
            ),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: const BoxDecoration(
                color: AppColors.primary,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.photo_camera,
                size: 16,
                color: AppColors.backgroundDark,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMacSidebarCard() {
    final email = _medicalProfile.email.trim();
    final hasCloudAuth = pb.authStore.record != null;
    final syncText = !hasCloudAuth
        ? '未登录，无法读取云端医疗记录'
        : _isMedicalLoading
            ? '正在从云端拉取档案...'
            : _isMedicalSaving
                ? '正在同步到云端...'
                : '已同步到云端';

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        color: AppColors.surfaceDark.withOpacity(0.84),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(child: _buildAvatarStack(radius: 62)),
          const SizedBox(height: 10),
          Center(
            child: TextButton.icon(
              onPressed: _isUploadingAvatar ? null : _pickAvatar,
              icon: const Icon(Icons.upload_rounded, size: 16),
              label: Text(_isUploadingAvatar ? '上传中...' : '上传头像'),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.primary,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _medicalProfile.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 23,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            email.isEmpty ? '未绑定邮箱' : email,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white60,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.primary.withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.primary.withOpacity(0.2)),
            ),
            child: Text(
              '用户编号: ${_displayUserId(_medicalProfile.userId)}',
              style: const TextStyle(
                color: AppColors.primary,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Divider(color: Colors.white.withOpacity(0.08), height: 1),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _isMedicalSaving ? null : _openBasicProfileEditor,
              icon: const Icon(Icons.edit_rounded, size: 18),
              label: const Text('编辑基础档案'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.backgroundDark,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _openNotificationSettings,
              icon: const Icon(Icons.notifications_active_outlined, size: 18),
              label: const Text('提醒与通知设置'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white70,
                side: const BorderSide(color: AppColors.borderDark),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (_isAdmin)
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _openAdminPanel,
                icon: const Icon(Icons.admin_panel_settings, size: 18),
                label: const Text('管理员面板'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFF59E0B),
                  side: BorderSide(
                      color: const Color(0xFFF59E0B).withOpacity(0.4)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          if (_isAdmin) const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _isLoggingOut ? null : _logout,
              icon: const Icon(Icons.logout_rounded, size: 18),
              label: Text(_isLoggingOut ? '退出中...' : '退出登录'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.redAccent,
                side: BorderSide(color: Colors.redAccent.withOpacity(0.4)),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Icon(
                _isMedicalSaving ? Icons.cloud_sync : Icons.cloud_done,
                color:
                    _isMedicalSaving ? Colors.orangeAccent : AppColors.primary,
                size: 16,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  syncText,
                  style: const TextStyle(color: Colors.white60, fontSize: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Row(
            children: [
              Icon(Icons.lock, size: 14, color: Colors.white54),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  '个人健康数据已进行端到端加密',
                  style: TextStyle(color: Colors.white54, fontSize: 11),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMacDetailCard({required bool scrollable}) {
    Widget content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              '基础档案',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            FilledButton.icon(
              onPressed: _isMedicalSaving ? null : _openBasicProfileEditor,
              icon: const Icon(Icons.edit_rounded, size: 16),
              label: const Text('编辑'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.backgroundDark,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final metricCount = constraints.maxWidth > 860 ? 4 : 2;
            final metricRatio = constraints.maxWidth > 860 ? 1.7 : 1.4;
            return GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: metricCount,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: metricRatio,
              children: [
                _MacProfileMetricTile(
                  icon: Icons.cake,
                  label: '年龄',
                  value: '${_medicalProfile.age} 岁',
                  onTap: _isMedicalSaving ? null : _openBasicProfileEditor,
                ),
                _MacProfileMetricTile(
                  icon: Icons.person_outline_rounded,
                  label: '性别',
                  value: _medicalProfile.gender,
                  onTap: _isMedicalSaving ? null : _openBasicProfileEditor,
                ),
                _MacProfileMetricTile(
                  icon: Icons.straighten_rounded,
                  label: '身高',
                  value: '${_medicalProfile.heightCm} cm',
                  onTap: _isMedicalSaving ? null : _openBasicProfileEditor,
                ),
                _MacProfileMetricTile(
                  icon: Icons.monitor_weight_outlined,
                  label: '体重',
                  value: '${_medicalProfile.weightKg} kg',
                  onTap: _isMedicalSaving ? null : _openBasicProfileEditor,
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 14),
        _BmiCard(
          heightCm: _medicalProfile.heightCm,
          weightKg: _medicalProfile.weightKg,
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            const Text(
              '医疗记录',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            if (_isMedicalLoading || _isMedicalSaving) ...[
              const SizedBox(width: 8),
              const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        _MedicalSection(
          icon: Icons.description,
          title: '慢性病史',
          chipColor: const Color(0xFF2A4535),
          chips: _medicalProfile.chronicHistory,
          onAdd: () => _addMedicalRecord(_MedicalRecordType.chronic),
          onDeleteChip: (value) =>
              _removeMedicalRecord(_MedicalRecordType.chronic, value),
        ),
        const SizedBox(height: 12),
        _MedicalSection(
          icon: Icons.warning,
          title: '过敏史',
          chipColor: const Color(0x33262626),
          chipTextColor: const Color(0xFFFCA5A5),
          chips: _medicalProfile.allergyHistory,
          onAdd: () => _addMedicalRecord(_MedicalRecordType.allergy),
          onDeleteChip: (value) =>
              _removeMedicalRecord(_MedicalRecordType.allergy, value),
        ),
      ],
    );

    if (scrollable) {
      content = SingleChildScrollView(
        padding: const EdgeInsets.only(right: 4),
        child: content,
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        color: AppColors.surfaceDark.withOpacity(0.8),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: content,
    );
  }

  Widget _buildMacProfileLayout() {
    return SafeArea(
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF06140D),
              Color(0xFF0A1811),
              Color(0xFF07100C),
            ],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text(
                    '个人资料',
                    style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    'macOS 桌面档案中心',
                    style: TextStyle(
                      color: Colors.white54,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  OutlinedButton.icon(
                    onPressed: _openNotificationSettings,
                    icon: const Icon(Icons.settings, size: 16),
                    label: const Text('通知设置'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white70,
                      side: const BorderSide(color: AppColors.borderDark),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final useStackedLayout = constraints.maxWidth < 1000;
                    if (useStackedLayout) {
                      return SingleChildScrollView(
                        child: Column(
                          children: [
                            _buildMacSidebarCard(),
                            const SizedBox(height: 12),
                            _buildMacDetailCard(scrollable: false),
                          ],
                        ),
                      );
                    }

                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: 320,
                          child: _buildMacSidebarCard(),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: _buildMacDetailCard(scrollable: true),
                        ),
                      ],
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

  @override
  Widget build(BuildContext context) {
    if (_isMacOS) {
      return _buildMacProfileLayout();
    }
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  '个人资料',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                ),
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.surfaceDark,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: IconButton(
                    onPressed: _openNotificationSettings,
                    icon: const Icon(Icons.settings, size: 18),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Column(
              children: [
                _buildAvatarStack(radius: 56),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: _isUploadingAvatar ? null : _pickAvatar,
                  icon: const Icon(Icons.upload_rounded, size: 16),
                  label: Text(_isUploadingAvatar ? '上传中...' : '上传头像'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _medicalProfile.name,
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Text(
                        '尊享',
                        style: TextStyle(
                          color: AppColors.primary,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '编号: ${_displayUserId(_medicalProfile.userId)}',
                      style: const TextStyle(color: AppColors.muted),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  '基础档案',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                TextButton.icon(
                  onPressed: _isMedicalSaving ? null : _openBasicProfileEditor,
                  icon: const Icon(Icons.edit_rounded, size: 16),
                  label: const Text('编辑'),
                  style:
                      TextButton.styleFrom(foregroundColor: AppColors.primary),
                ),
              ],
            ),
            const SizedBox(height: 8),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.5,
              children: [
                _ProfileStatCard(
                  icon: Icons.cake,
                  label: '年龄',
                  value: '${_medicalProfile.age}',
                  unit: '岁',
                  onTap: _isMedicalSaving ? null : _openBasicProfileEditor,
                ),
                _ProfileStatCard(
                  icon: Icons.male,
                  label: '性别',
                  value: _medicalProfile.gender,
                  unit: '',
                  onTap: _isMedicalSaving ? null : _openBasicProfileEditor,
                ),
                _ProfileStatCard(
                  icon: Icons.straighten,
                  label: '身高',
                  value: '${_medicalProfile.heightCm}',
                  unit: 'cm',
                  onTap: _isMedicalSaving ? null : _openBasicProfileEditor,
                ),
                _ProfileStatCard(
                  icon: Icons.monitor_weight,
                  label: '体重',
                  value: '${_medicalProfile.weightKg}',
                  unit: 'kg',
                  onTap: _isMedicalSaving ? null : _openBasicProfileEditor,
                ),
              ],
            ),
            const SizedBox(height: 20),
            _BmiCard(
              heightCm: _medicalProfile.heightCm,
              weightKg: _medicalProfile.weightKg,
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                const Text(
                  '医疗记录',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                if (_isMedicalLoading || _isMedicalSaving) ...[
                  const SizedBox(width: 8),
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        AppColors.primary,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            _MedicalSection(
              icon: Icons.description,
              title: '慢性病史',
              chipColor: Color(0xFF2A4535),
              chips: _medicalProfile.chronicHistory,
              onAdd: () => _addMedicalRecord(_MedicalRecordType.chronic),
              onDeleteChip: (value) =>
                  _removeMedicalRecord(_MedicalRecordType.chronic, value),
            ),
            const SizedBox(height: 12),
            _MedicalSection(
              icon: Icons.warning,
              title: '过敏史',
              chipColor: Color(0x33262626),
              chipTextColor: Color(0xFFFCA5A5),
              chips: _medicalProfile.allergyHistory,
              onAdd: () => _addMedicalRecord(_MedicalRecordType.allergy),
              onDeleteChip: (value) =>
                  _removeMedicalRecord(_MedicalRecordType.allergy, value),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.lock, size: 16, color: Colors.white54),
                const SizedBox(width: 6),
                const Text(
                  '个人健康数据已进行端到端加密',
                  style: TextStyle(color: Colors.white54, fontSize: 12),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (_isAdmin)
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _openAdminPanel,
                  icon: const Icon(Icons.admin_panel_settings),
                  label: const Text('管理员面板'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFF59E0B),
                    side: BorderSide(
                        color: const Color(0xFFF59E0B).withOpacity(0.4)),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            if (_isAdmin) const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _isLoggingOut ? null : _logout,
                icon: const Icon(Icons.logout_rounded),
                label: Text(_isLoggingOut ? '退出中...' : '退出登录'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white70,
                  side: const BorderSide(color: AppColors.borderDark),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MacProfileMetricTile extends StatelessWidget {
  const _MacProfileMetricTile({
    required this.icon,
    required this.label,
    required this.value,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF112217), Color(0xFF0A1911)],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x332ED573)),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: AppColors.primary.withOpacity(0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: AppColors.primary, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white60,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          if (onTap != null)
            const Icon(
              Icons.arrow_forward_ios_rounded,
              size: 12,
              color: Colors.white38,
            ),
        ],
      ),
    );

    if (onTap == null) return card;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: card,
      ),
    );
  }
}

class _ProfileStatCard extends StatelessWidget {
  const _ProfileStatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.unit,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final String unit;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceDark,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF2A4535)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: AppColors.muted, size: 18),
              const SizedBox(width: 6),
              Text(
                label.toUpperCase(),
                style: const TextStyle(
                  color: AppColors.muted,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.1,
                ),
              ),
            ],
          ),
          const Spacer(),
          RichText(
            text: TextSpan(
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700),
              children: [
                TextSpan(text: value),
                TextSpan(
                  text: unit.isEmpty ? '' : ' $unit',
                  style: const TextStyle(
                      color: Colors.white54,
                      fontSize: 12,
                      fontWeight: FontWeight.w400),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    if (onTap == null) return card;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: card,
      ),
    );
  }
}

class _BmiCard extends StatelessWidget {
  const _BmiCard({
    required this.heightCm,
    required this.weightKg,
  });

  final int heightCm;
  final int weightKg;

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
        return AppColors.primary;
    }
  }

  String _statusMessage(String status) {
    switch (status) {
      case '偏瘦':
        return '当前体重偏低，建议适当增加营养摄入。';
      case '正常':
        return '做得好！你的体重处于健康范围内。';
      case '超重':
        return '体重略高，建议增加活动量并控制热量。';
      case '肥胖':
        return '建议尽快制定减重计划，并咨询专业医生。';
      default:
        return '保持规律作息和运动，持续关注 BMI 变化。';
    }
  }

  @override
  Widget build(BuildContext context) {
    final safeHeightCm =
        heightCm > 0 ? heightCm : _UserMedicalProfile.defaultHeightCm;
    final safeWeightKg =
        weightKg > 0 ? weightKg : _UserMedicalProfile.defaultWeightKg;
    final heightMeter = safeHeightCm / 100;
    final bmi = safeWeightKg / math.max(heightMeter * heightMeter, 0.0001);
    final status = _status(bmi);
    final statusColor = _statusColor(status);
    final statusMessage = _statusMessage(status);
    final progress = ((bmi - 15) / 20).clamp(0.05, 1.0);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceDark,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF2A4535)),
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
                  const Text(
                    '身体质量指数',
                    style: TextStyle(
                      color: AppColors.muted,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 8),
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
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: statusColor.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          status,
                          style: TextStyle(
                            color: statusColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              IconButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => BmiInfoScreen(
                        heightCm: safeHeightCm,
                        weightKg: safeWeightKg,
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.info_outline, color: Colors.white54),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: const [
              Text('15', style: TextStyle(color: Colors.white54, fontSize: 11)),
              Text('18.5',
                  style: TextStyle(color: Colors.white54, fontSize: 11)),
              Text('25', style: TextStyle(color: Colors.white54, fontSize: 11)),
              Text('30', style: TextStyle(color: Colors.white54, fontSize: 11)),
              Text('35', style: TextStyle(color: Colors.white54, fontSize: 11)),
            ],
          ),
          const SizedBox(height: 6),
          LayoutBuilder(
            builder: (context, constraints) {
              final barWidth = constraints.maxWidth * progress;
              return Stack(
                children: [
                  Container(
                    height: 10,
                    decoration: BoxDecoration(
                      color: const Color(0xFF112217),
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  Container(
                    height: 10,
                    width: barWidth,
                    decoration: BoxDecoration(
                      color: statusColor,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Container(width: 4, color: Colors.white70),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 10),
          Text(
            statusMessage,
            style: const TextStyle(color: Colors.white54, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

enum _MedicalRecordType {
  chronic,
  allergy,
}

class _MedicalSection extends StatelessWidget {
  const _MedicalSection({
    required this.icon,
    required this.title,
    required this.chipColor,
    required this.chips,
    this.chipTextColor = Colors.white70,
    this.onAdd,
    this.onDeleteChip,
  });

  final IconData icon;
  final String title;
  final Color chipColor;
  final List<String> chips;
  final Color chipTextColor;
  final VoidCallback? onAdd;
  final ValueChanged<String>? onDeleteChip;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceDark,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF2A4535)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: chipColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: chipTextColor, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(title,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
              IconButton(
                onPressed: onAdd,
                icon: const Icon(Icons.add, color: Colors.white54),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: chips.isEmpty
                  ? [
                      const Text(
                        '暂无记录',
                        style: TextStyle(color: Colors.white54, fontSize: 12),
                      ),
                    ]
                  : chips
                      .map(
                        (chip) => InputChip(
                          label: Text(
                            chip,
                            style:
                                TextStyle(color: chipTextColor, fontSize: 12),
                          ),
                          backgroundColor: chipColor,
                          side: BorderSide(
                            color: Colors.white.withOpacity(0.06),
                          ),
                          onDeleted: onDeleteChip == null
                              ? null
                              : () => onDeleteChip!(chip),
                          deleteIconColor: chipTextColor,
                        ),
                      )
                      .toList(),
            ),
          ),
        ],
      ),
    );
  }
}
