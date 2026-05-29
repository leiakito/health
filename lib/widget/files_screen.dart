part of '../main.dart';

class _CaseAnalysisInputDraft {
  const _CaseAnalysisInputDraft({
    required this.title,
    required this.content,
    required this.sourceLabel,
    this.fileName,
  });

  final String title;
  final String content;
  final String sourceLabel;
  final String? fileName;
}

class _LocalCaseAnalysisRecord {
  const _LocalCaseAnalysisRecord({
    required this.id,
    required this.title,
    required this.sourceLabel,
    required this.fileName,
    required this.inputText,
    required this.analysisText,
    required this.createdAtIso,
  });

  final String id;
  final String title;
  final String sourceLabel;
  final String? fileName;
  final String inputText;
  final String analysisText;
  final String createdAtIso;

  DateTime get createdAt => DateTime.tryParse(createdAtIso) ?? DateTime.now();

  factory _LocalCaseAnalysisRecord.fromJson(Map<String, dynamic> json) {
    final rawFileName = (json['fileName'] ?? '').toString().trim();
    return _LocalCaseAnalysisRecord(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      sourceLabel: (json['sourceLabel'] ?? '粘贴文本').toString(),
      fileName: rawFileName.isEmpty ? null : rawFileName,
      inputText: (json['inputText'] ?? '').toString(),
      analysisText: (json['analysisText'] ?? '').toString(),
      createdAtIso: (json['createdAtIso'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'sourceLabel': sourceLabel,
      'fileName': fileName,
      'inputText': inputText,
      'analysisText': analysisText,
      'createdAtIso': createdAtIso,
    };
  }
}

class FilesScreen extends StatefulWidget {
  const FilesScreen({super.key});

  @override
  State<FilesScreen> createState() => _FilesScreenState();
}

class _FilesScreenState extends State<FilesScreen> {
  static const _localCaseAnalysisStorageKey = 'local_case_analysis_records_v1';
  static const _maxStoredCaseRecords = 30;
  static const _maxInputCharsForAnalyze = 12000;
  static const _maxStoredInputChars = 20000;
  static const _maxStoredAnalysisChars = 12000;

  final _httpClient = _createAppHttpClient();
  List<_LocalCaseAnalysisRecord> _localCaseRecords = const [];
  bool _isAnalyzingCase = false;

  @override
  void initState() {
    super.initState();
    _restoreLocalCaseRecords();
  }

  @override
  void dispose() {
    _httpClient.close();
    super.dispose();
  }

  String get _resolvedApiKey {
    final envValue = _DeepSeekConfig.apiKeyFromEnv.trim();
    if (envValue.isNotEmpty) return envValue;
    return _DeepSeekConfig.apiKey.trim();
  }

  void _showHint(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _restoreLocalCaseRecords() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_localCaseAnalysisStorageKey);
    if (raw == null || raw.trim().isEmpty) return;

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      final restored = decoded
          .whereType<Map>()
          .map((item) => _LocalCaseAnalysisRecord.fromJson(
              Map<String, dynamic>.from(item)))
          .where((item) =>
              item.id.trim().isNotEmpty &&
              item.title.trim().isNotEmpty &&
              item.analysisText.trim().isNotEmpty)
          .toList();
      if (!mounted) return;
      setState(() => _localCaseRecords = restored);
    } catch (_) {
      // Ignore malformed local cache.
    }
  }

  Future<void> _persistLocalCaseRecords() async {
    final prefs = await SharedPreferences.getInstance();
    final payload = jsonEncode(
      _localCaseRecords.map((item) => item.toJson()).toList(),
    );
    await prefs.setString(_localCaseAnalysisStorageKey, payload);
  }

  String _buildMedicalContextPrompt(_UserMedicalProfile profile) {
    final chronicText =
        profile.chronicHistory.isEmpty ? '无' : profile.chronicHistory.join('、');
    final allergyText =
        profile.allergyHistory.isEmpty ? '无' : profile.allergyHistory.join('、');

    return '用户基本信息：姓名=${profile.name}；年龄=${profile.age}岁；性别=${profile.gender}；'
        '身高=${profile.heightCm}cm；体重=${profile.weightKg}kg。'
        '既往信息：慢性病史=$chronicText；过敏史=$allergyText。';
  }

  Future<String> _requestCaseAnalysis(String caseText) async {
    final apiKey = _resolvedApiKey;
    if (apiKey.isEmpty) {
      throw Exception('请先配置 DeepSeek API Key');
    }

    final profile = await _UserMedicalProfileStore.load();
    final medicalContext = _buildMedicalContextPrompt(profile);
    final trimmed = caseText.trim();
    if (trimmed.isEmpty) {
      throw Exception('病例文本为空，无法分析');
    }

    final normalizedInput = trimmed.length > _maxInputCharsForAnalyze
        ? trimmed.substring(0, _maxInputCharsForAnalyze)
        : trimmed;
    final clippedFlag = trimmed.length > _maxInputCharsForAnalyze
        ? '\n注意：以下内容已截断到前$_maxInputCharsForAnalyze字。'
        : '';

    final body = {
      'model': _DeepSeekConfig.model,
      'messages': [
        {
          'role': 'system',
          'content': '${_DeepSeekConfig.systemPrompt}\n$medicalContext'
              '\n你是病例分析助手。只做风险评估和建议，不做确定诊断。'
              '\n请输出以下结构：'
              '\n1. 病例摘要'
              '\n2. 关键风险点'
              '\n3. 建议进一步检查'
              '\n4. 日常管理建议'
              '\n5. 何时尽快就医',
        },
        {
          'role': 'user',
          'content': '请分析以下病例材料：$clippedFlag\n\n$normalizedInput',
        },
      ],
      'temperature': 0.3,
      'stream': false,
    };

    final response = await _httpClient
        .post(
          Uri.parse(_DeepSeekConfig.endpoint),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $apiKey',
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 50));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        '请求失败(${response.statusCode})：${_extractCaseErrorMessage(response.body)}',
      );
    }
    return _extractCaseReplyText(response.body);
  }

  String _extractCaseReplyText(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw Exception('响应格式错误');
    }
    final choices = decoded['choices'];
    if (choices is! List || choices.isEmpty) {
      throw Exception('未返回有效分析结果');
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
    throw Exception('分析结果为空');
  }

  String _extractCaseErrorMessage(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final error = decoded['error'];
        if (error is Map<String, dynamic>) {
          final message = error['message']?.toString();
          if (message != null && message.isNotEmpty) return message;
        }
        final message = decoded['message']?.toString();
        if (message != null && message.isNotEmpty) return message;
      }
    } catch (_) {
      // Ignore parse error.
    }
    return raw.length <= 120 ? raw : '${raw.substring(0, 120)}...';
  }

  Future<void> _startCaseAnalysisFlow() async {
    if (_isAnalyzingCase) return;

    final input = await Navigator.of(context).push<_CaseAnalysisInputDraft>(
      MaterialPageRoute<_CaseAnalysisInputDraft>(
        builder: (_) => const _CaseAnalysisInputScreen(),
      ),
    );
    if (input == null) return;

    if (_resolvedApiKey.isEmpty) {
      _showHint('请先配置 DeepSeek API Key');
      return;
    }

    setState(() => _isAnalyzingCase = true);
    try {
      final result = await _requestCaseAnalysis(input.content);
      final now = DateTime.now();
      final storedInput = input.content.length > _maxStoredInputChars
          ? input.content.substring(0, _maxStoredInputChars)
          : input.content;
      final storedAnalysis = result.length > _maxStoredAnalysisChars
          ? result.substring(0, _maxStoredAnalysisChars)
          : result;

      final record = _LocalCaseAnalysisRecord(
        id: '${now.microsecondsSinceEpoch}',
        title: input.title,
        sourceLabel: input.sourceLabel,
        fileName: input.fileName,
        inputText: storedInput,
        analysisText: storedAnalysis,
        createdAtIso: now.toIso8601String(),
      );

      final nextRecords = [..._localCaseRecords, record];
      if (nextRecords.length > _maxStoredCaseRecords) {
        final overflow = nextRecords.length - _maxStoredCaseRecords;
        nextRecords.removeRange(0, overflow);
      }

      if (!mounted) return;
      setState(() {
        _localCaseRecords = nextRecords;
        _isAnalyzingCase = false;
      });
      await _persistLocalCaseRecords();
      _showHint('病例分析完成，已保存到本地');
    } catch (error) {
      if (!mounted) return;
      setState(() => _isAnalyzingCase = false);
      _showHint('分析失败：$error');
    }
  }

  Future<void> _removeCaseRecord(_LocalCaseAnalysisRecord record) async {
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            backgroundColor: AppColors.surfaceDark,
            title: const Text('删除本地记录'),
            content: const Text('删除后无法恢复，确认继续？'),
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
          ),
        ) ??
        false;
    if (!confirmed) return;

    final next = _localCaseRecords
        .where((item) => item.id != record.id)
        .toList(growable: false);
    if (!mounted) return;
    setState(() => _localCaseRecords = next);
    await _persistLocalCaseRecords();
    _showHint('已删除本地记录');
  }

  @override
  Widget build(BuildContext context) {
    final records = _localCaseRecords;

    return SafeArea(
      child: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 180),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _FilesHeader(
                  localCaseCount: _localCaseRecords.length,
                  isAnalyzingCase: _isAnalyzingCase,
                ),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: _LocalCaseAnalysisSection(
                    records: records,
                    isAnalyzing: _isAnalyzingCase,
                    onAddCase: _startCaseAnalysisFlow,
                    onOpenRecord: (record) {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => _CaseAnalysisDetailScreen(
                            record: record,
                          ),
                        ),
                      );
                    },
                    onDeleteRecord: _removeCaseRecord,
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            right: 16,
            bottom: 110,
            child: _UploadButton(onPressed: _startCaseAnalysisFlow),
          ),
        ],
      ),
    );
  }
}

class _FilesHeader extends StatelessWidget {
  const _FilesHeader({
    required this.localCaseCount,
    required this.isAnalyzingCase,
  });

  final int localCaseCount;
  final bool isAnalyzingCase;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      decoration: BoxDecoration(
        color: AppColors.backgroundDark,
        border: Border(
          bottom: BorderSide(color: Colors.white.withOpacity(0.05)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text('健康档案',
                      style:
                          TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                  SizedBox(height: 4),
                ],
              ),
              Text(
                isAnalyzingCase
                    ? '本地上传 $localCaseCount 条 • 分析中'
                    : '本地上传 $localCaseCount 条',
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            '仅展示你本机上传/粘贴并分析过的记录，不再显示演示数据。',
            style: TextStyle(color: Colors.white60, fontSize: 12),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              const Expanded(
                child: Text(
                  '最近上传',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const Icon(Icons.lock_outline, size: 14, color: Colors.white38),
              const SizedBox(width: 4),
              const Text(
                '本地',
                style: TextStyle(color: Colors.white54, fontSize: 11),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LocalCaseAnalysisSection extends StatelessWidget {
  const _LocalCaseAnalysisSection({
    required this.records,
    required this.isAnalyzing,
    required this.onAddCase,
    required this.onOpenRecord,
    required this.onDeleteRecord,
  });

  final List<_LocalCaseAnalysisRecord> records;
  final bool isAnalyzing;
  final VoidCallback onAddCase;
  final ValueChanged<_LocalCaseAnalysisRecord> onOpenRecord;
  final ValueChanged<_LocalCaseAnalysisRecord> onDeleteRecord;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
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
              const Icon(Icons.auto_awesome,
                  color: AppColors.primary, size: 18),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  '最近上传（本地）',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
              ),
              TextButton.icon(
                onPressed: onAddCase,
                icon: const Icon(Icons.add, size: 16),
                label: const Text('新增'),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.primary,
                ),
              ),
            ],
          ),
          const Text(
            '只显示你上传/粘贴并完成分析的记录。支持 .txt/.doc/.docx，结果仅保存在本机。',
            style: TextStyle(color: Colors.white60, fontSize: 12),
          ),
          if (isAnalyzing) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(color: AppColors.primary),
            const SizedBox(height: 6),
            const Text(
              'DeepSeek 正在分析病例，请稍候...',
              style: TextStyle(color: Colors.white60, fontSize: 11),
            ),
          ],
          const SizedBox(height: 10),
          if (records.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF112217),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white.withOpacity(0.05)),
              ),
              child: const Text(
                '暂无本地病例分析记录，点击“新增”开始。',
                style: TextStyle(color: Colors.white60, fontSize: 12),
              ),
            )
          else
            Column(
              children: records.map((record) {
                final createdAt = _formatLocalRecordTime(record.createdAt);
                return Container(
                  margin: const EdgeInsets.only(top: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF112217),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white.withOpacity(0.05)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              record.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () => onDeleteRecord(record),
                            icon: const Icon(Icons.delete_outline,
                                size: 18, color: Colors.white60),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${record.sourceLabel}${record.fileName == null ? '' : ' · ${record.fileName}'} · $createdAt',
                        style: const TextStyle(
                            color: Colors.white54, fontSize: 11),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        record.analysisText,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 12),
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: OutlinedButton.icon(
                          onPressed: () => onOpenRecord(record),
                          icon: const Icon(Icons.article_outlined, size: 16),
                          label: const Text('查看详情'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white70,
                            side: const BorderSide(color: AppColors.borderDark),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }

  String _formatLocalRecordTime(DateTime time) {
    final month = time.month.toString().padLeft(2, '0');
    final day = time.day.toString().padLeft(2, '0');
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return '$month-$day $hour:$minute';
  }
}

class _UploadButton extends StatelessWidget {
  const _UploadButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return ElevatedButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.add, size: 20),
      label:
          const Text('新增病例分析', style: TextStyle(fontWeight: FontWeight.w700)),
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.backgroundDark,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        shape: const StadiumBorder(),
        elevation: 8,
        shadowColor: AppColors.primary.withOpacity(0.35),
      ),
    );
  }
}

class _CaseAnalysisInputScreen extends StatefulWidget {
  const _CaseAnalysisInputScreen();

  @override
  State<_CaseAnalysisInputScreen> createState() =>
      _CaseAnalysisInputScreenState();
}

class _CaseAnalysisInputScreenState extends State<_CaseAnalysisInputScreen> {
  final _titleController = TextEditingController();
  final _contentController = TextEditingController();
  bool _readingFile = false;
  String? _fileName;
  String? _sourceLabel;

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  void _showHint(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _pickDocument() async {
    if (_readingFile) return;
    setState(() => _readingFile = true);
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['txt', 'doc', 'docx'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;

      final file = result.files.single;
      final text = await _readMedicalTextFromPickedFile(file);
      if (!mounted) return;

      _contentController.text = text;
      _fileName = file.name;
      _sourceLabel = '文件上传';

      if (_titleController.text.trim().isEmpty) {
        _titleController.text = _suggestTitleByFileName(file.name);
      }
      setState(() {});
    } catch (error) {
      _showHint('读取文件失败：$error');
    } finally {
      if (mounted) {
        setState(() => _readingFile = false);
      }
    }
  }

  String _suggestTitleByFileName(String fileName) {
    final dot = fileName.lastIndexOf('.');
    final base = dot > 0 ? fileName.substring(0, dot) : fileName;
    final trimmed = base.trim();
    if (trimmed.isEmpty) return '病例文档分析';
    return '病例：$trimmed';
  }

  void _submit() {
    final title = _titleController.text.trim();
    final content = _contentController.text.trim();
    if (content.isEmpty) {
      _showHint('请输入或导入病例文本内容');
      return;
    }
    if (content.length < 20) {
      _showHint('文本内容过短，至少输入20个字');
      return;
    }
    final resolvedTitle = title.isEmpty ? '病例分析 ${_todayText()}' : title;

    Navigator.of(context).pop(
      _CaseAnalysisInputDraft(
        title: resolvedTitle,
        content: content,
        sourceLabel: _sourceLabel ?? '粘贴文本',
        fileName: _fileName,
      ),
    );
  }

  String _todayText() {
    final now = DateTime.now();
    final month = now.month.toString().padLeft(2, '0');
    final day = now.day.toString().padLeft(2, '0');
    return '$month-$day';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: SafeArea(
        child: Column(
          children: [
            const SimpleHeader(title: '新增病例分析'),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '可直接粘贴长文本，或上传 .txt/.doc/.docx 文档提取内容后分析。',
                      style: TextStyle(color: Colors.white60, fontSize: 12),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _titleController,
                      maxLength: 30,
                      decoration: const InputDecoration(
                        labelText: '标题（可选）',
                        hintText: '例如：2026-门诊复诊记录',
                        counterText: '',
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _readingFile ? null : _pickDocument,
                            icon: _readingFile
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: AppColors.primary,
                                    ),
                                  )
                                : const Icon(Icons.attach_file, size: 16),
                            label: Text(_readingFile ? '读取中...' : '上传文档'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white70,
                              side:
                                  const BorderSide(color: AppColors.borderDark),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              _contentController.clear();
                              _titleController.clear();
                              setState(() {
                                _fileName = null;
                                _sourceLabel = null;
                              });
                            },
                            icon: const Icon(Icons.clear, size: 16),
                            label: const Text('清空'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white70,
                              side:
                                  const BorderSide(color: AppColors.borderDark),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_fileName != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        '已导入：$_fileName',
                        style: const TextStyle(
                            color: Colors.white54, fontSize: 11),
                      ),
                    ],
                    const SizedBox(height: 10),
                    TextField(
                      controller: _contentController,
                      maxLines: 16,
                      minLines: 10,
                      decoration: const InputDecoration(
                        labelText: '病例文本内容',
                        hintText: '粘贴就诊记录、检查结果、处方内容或病程描述...',
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _submit,
                        icon: const Icon(Icons.auto_awesome, size: 18),
                        label: const Text('提交 DeepSeek 分析'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: AppColors.backgroundDark,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      '说明：分析结果只存储在本机 SharedPreferences，不上传云端文件存储。',
                      style: TextStyle(color: Colors.white54, fontSize: 11),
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

class _CaseAnalysisDetailScreen extends StatelessWidget {
  const _CaseAnalysisDetailScreen({required this.record});

  final _LocalCaseAnalysisRecord record;

  void _copy(BuildContext context, String text, String label) {
    final value = text.trim();
    if (value.isEmpty) return;
    Clipboard.setData(ClipboardData(text: value));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已复制$label')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: SafeArea(
        child: Column(
          children: [
            const SimpleHeader(title: '病例分析详情'),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      record.title,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${record.sourceLabel}${record.fileName == null ? '' : ' · ${record.fileName}'}',
                      style:
                          const TextStyle(color: Colors.white54, fontSize: 12),
                    ),
                    const SizedBox(height: 12),
                    _CaseDetailCard(
                      title: 'DeepSeek 分析结果',
                      onCopy: () => _copy(context, record.analysisText, '分析结果'),
                      child: SelectableText(
                        record.analysisText,
                        style: const TextStyle(
                            color: Colors.white70, height: 1.45),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _CaseDetailCard(
                      title: '原始病例文本',
                      onCopy: () => _copy(context, record.inputText, '原始文本'),
                      child: SelectableText(
                        record.inputText,
                        style:
                            const TextStyle(color: Colors.white60, height: 1.4),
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

class _CaseDetailCard extends StatelessWidget {
  const _CaseDetailCard({
    required this.title,
    required this.child,
    this.onCopy,
  });

  final String title;
  final Widget child;
  final VoidCallback? onCopy;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceDark,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (onCopy != null)
                IconButton(
                  onPressed: onCopy,
                  icon: const Icon(Icons.copy_rounded,
                      size: 18, color: Colors.white70),
                ),
            ],
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

Future<String> _readMedicalTextFromPickedFile(PlatformFile file) async {
  var extension = (file.extension ?? '').toLowerCase();
  if (extension.isEmpty) {
    final dot = file.name.lastIndexOf('.');
    if (dot >= 0 && dot < file.name.length - 1) {
      extension = file.name.substring(dot + 1).toLowerCase();
    }
  }
  var bytes = file.bytes;
  if ((bytes == null || bytes.isEmpty) &&
      file.path != null &&
      file.path!.isNotEmpty) {
    bytes = await File(file.path!).readAsBytes();
  }
  if (bytes == null || bytes.isEmpty) {
    throw Exception('无法读取文件内容');
  }

  switch (extension) {
    case 'txt':
      return _normalizeCaseText(_decodeTxtBytes(bytes));
    case 'docx':
      return _extractTextFromDocx(bytes);
    case 'doc':
      return _extractTextFromLegacyDoc(bytes);
    default:
      throw Exception('仅支持 .txt/.doc/.docx');
  }
}

String _decodeTxtBytes(List<int> bytes) {
  final utf8Text = utf8.decode(bytes, allowMalformed: true).trim();
  if (utf8Text.isNotEmpty) return utf8Text;
  return latin1.decode(bytes, allowInvalid: true).trim();
}

String _extractTextFromDocx(List<int> bytes) {
  final archive = ZipDecoder().decodeBytes(bytes, verify: false);
  ArchiveFile? documentXml;
  for (final file in archive.files) {
    if (file.name == 'word/document.xml') {
      documentXml = file;
      break;
    }
  }
  if (documentXml == null) {
    throw Exception('docx 内容不完整，缺少 document.xml');
  }

  final content = documentXml.content;
  final xmlText = content is String
      ? content
      : utf8.decode((content as List).cast<int>(), allowMalformed: true);
  var plain = xmlText
      .replaceAll(RegExp(r'</w:p>'), '\n')
      .replaceAll(RegExp(r'<w:tab[^>]*/>'), '\t')
      .replaceAll(RegExp(r'<w:br[^>]*/>'), '\n')
      .replaceAll(RegExp(r'<[^>]+>'), ' ');
  plain = plain
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'");

  final normalized = _normalizeCaseText(plain);
  if (normalized.length < 10) {
    throw Exception('docx 文本过短，无法分析');
  }
  return normalized;
}

String _extractTextFromLegacyDoc(List<int> bytes) {
  final units = <int>[];
  for (var i = 0; i + 1 < bytes.length; i += 2) {
    final unit = bytes[i] | (bytes[i + 1] << 8);
    final readable = (unit >= 0x20 && unit <= 0x7E) ||
        (unit >= 0x4E00 && unit <= 0x9FFF) ||
        (unit >= 0x3000 && unit <= 0x303F) ||
        (unit >= 0xFF00 && unit <= 0xFFEF);
    units.add(readable ? unit : 0x20);
  }

  final utf16Guess = _normalizeCaseText(String.fromCharCodes(units));
  if (utf16Guess.length >= 30) return utf16Guess;

  final fallback = _normalizeCaseText(utf8.decode(bytes, allowMalformed: true));
  if (fallback.length >= 30) return fallback;

  throw Exception('当前 .doc 无法稳定解析，请转为 .docx 或粘贴文本');
}

String _normalizeCaseText(String raw) {
  return raw
      .replaceAll('\u0000', ' ')
      .replaceAll(RegExp(r'[ \t]+\n'), '\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .replaceAll(RegExp(r'[ \t]{2,}'), ' ')
      .trim();
}
