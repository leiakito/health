part of '../main.dart';

class _DeepSeekConfig {
  // 优先使用运行参数注入：
  // flutter run --dart-define=DEEPSEEK_API_KEY=你的key
  static const apiKeyFromEnv = String.fromEnvironment('DEEPSEEK_API_KEY',
      defaultValue: 'sk-e5e65276b40a4b3595cd7f7a63830d35');

  // 如果不使用 --dart-define，可直接把 key 填在这里。
  static const apiKey = '';

  static const endpoint = 'https://api.deepseek.com/chat/completions';
  static const model = 'deepseek-chat';
  static const systemPrompt = '你是健康管理助手。回答简洁清晰，不要编造数据，不做明确医疗诊断。';
}

class _ChatDraftMemoryStore {
  static final Map<String, String> _draftByUser = <String, String>{};

  static String _sessionKey() {
    final uid = (pb.authStore.record?.id ?? '').trim();
    return uid.isEmpty ? 'guest' : uid;
  }

  static String read() {
    return _draftByUser[_sessionKey()] ?? '';
  }

  static void write(String text) {
    final key = _sessionKey();
    if (text.trim().isEmpty) {
      _draftByUser.remove(key);
      return;
    }
    _draftByUser[key] = text;
  }

  static void clear() {
    _draftByUser.remove(_sessionKey());
  }
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  static const _chatHistoryStorageKey = 'chat_history_v1';
  static const _maxStoredMessages = 100;
  static const _maxContextMessages = 12;
  static const _maxContextCharsPerMessage = 900;

  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  final _focusNode = FocusNode();
  final _httpClient = _createAppHttpClient();

  bool _isLoading = false;
  bool _isStreamingReply = false;
  final List<_ChatMessage> _messages = [];
  _UserMedicalProfile _medicalProfile = _UserMedicalProfileStore.current();

  int _todayCallCount = 0;
  int _dailyLimit = 0;
  bool _limitLoaded = false;

  static const _welcomeSuffix = '！我是你的专属 HealthAI。今天需要我帮什么？';

  String get _resolvedApiKey {
    final envValue = _DeepSeekConfig.apiKeyFromEnv.trim();
    if (envValue.isNotEmpty) return envValue;
    return _DeepSeekConfig.apiKey.trim();
  }

  @override
  void initState() {
    super.initState();
    _messages.add(_welcomeMessage());
    final draft = _ChatDraftMemoryStore.read();
    if (draft.isNotEmpty) {
      _controller.text = draft;
      // 确保 selection offset 不超过实际文本长度
      final textLength = _controller.text.length;
      final offset = draft.length.clamp(0, textLength);
      _controller.selection = TextSelection.collapsed(offset: offset);
    }
    _controller.addListener(_handleDraftChanged);
    _restoreHistory();
    _loadMedicalProfile();
    _loadDailyUsage();
  }

  @override
  void dispose() {
    _controller.removeListener(_handleDraftChanged);
    _controller.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    _httpClient.close();
    super.dispose();
  }

  void _handleDraftChanged() {
    _ChatDraftMemoryStore.write(_controller.text);
  }

  _ChatMessage _welcomeMessage() {
    final userName = _resolvedUserName();
    return _ChatMessage(
      isUser: false,
      text: '你好，$userName$_welcomeSuffix',
      timestamp: DateTime.now(),
    );
  }

  String _resolvedUserName({_UserMedicalProfile? profile}) {
    final resolvedProfile = profile ?? _medicalProfile;
    final profileName = resolvedProfile.name.trim();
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

  Future<void> _loadMedicalProfile() async {
    debugPrint('开始加载医疗档案...');
    final profile = await _UserMedicalProfileStore.load(forceRefresh: true);
    debugPrint('医疗档案加载完成:');
    debugPrint('  - 慢性病史: ${profile.chronicHistory}');
    debugPrint('  - 过敏史: ${profile.allergyHistory}');

    if (!mounted) return;
    setState(() {
      _medicalProfile = profile;
      if (_messages.isNotEmpty &&
          !_messages.first.isUser &&
          _messages.length == 1 &&
          _messages.first.text.contains(_welcomeSuffix)) {
        final current = _messages.first;
        _messages[0] = _ChatMessage(
          isUser: false,
          text: '你好，${_resolvedUserName(profile: profile)}$_welcomeSuffix',
          timestamp: current.timestamp,
        );
      }
    });
  }

  Future<void> _restoreHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_chatHistoryStorageKey);
    if (raw == null || raw.isEmpty) return;

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;

      final restored = decoded
          .whereType<Map>()
          .map((item) => _ChatMessage.fromJson(Map<String, dynamic>.from(item)))
          .where((item) => item.text.trim().isNotEmpty)
          .toList();

      if (restored.isEmpty) return;
      if (!mounted) return;

      setState(() {
        _messages
          ..clear()
          ..addAll(restored);
      });
      _scrollToBottom(animated: false);
    } catch (_) {
      // Ignore malformed local history.
    }
  }

  Future<void> _persistHistory() async {
    _trimHistory();
    final prefs = await SharedPreferences.getInstance();
    final payload = jsonEncode(
      _messages.map((message) => message.toJson()).toList(),
    );
    await prefs.setString(_chatHistoryStorageKey, payload);
  }

  void _trimHistory() {
    if (_messages.length <= _maxStoredMessages) return;
    _messages.removeRange(0, _messages.length - _maxStoredMessages);
  }

  void _scrollToBottom({bool animated = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      final target = _scrollController.position.maxScrollExtent;
      if (!animated) {
        _scrollController.jumpTo(target);
        return;
      }
      _scrollController.animateTo(
        target,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _clearHistory() async {
    if (_isLoading) return;

    setState(() {
      _messages
        ..clear()
        ..add(_welcomeMessage());
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_chatHistoryStorageKey);
    _scrollToBottom(animated: false);
    _showHint('聊天记录已清除');
  }

  Future<String> _requestDeepSeekReply({
    void Function(String chunk)? onChunk,
  }) async {
    final apiKey = _resolvedApiKey;
    if (apiKey.isEmpty) {
      throw Exception(
        '请先填写 DeepSeek API Key（_DeepSeekConfig.apiKey 或 --dart-define）',
      );
    }

    final profile = _medicalProfile;
    final medicalContext = _buildMedicalContextPrompt(profile);
    final recentMessages = _messages
        .where((message) => message.text.trim().isNotEmpty)
        .toList(growable: false);
    final contextMessages = recentMessages.length > _maxContextMessages
        ? recentMessages.sublist(recentMessages.length - _maxContextMessages)
        : recentMessages;

    final body = {
      'model': _DeepSeekConfig.model,
      'messages': [
        {
          'role': 'system',
          'content': '${_DeepSeekConfig.systemPrompt}\n$medicalContext',
        },
        ...contextMessages.map(
          (message) => {
            'role': message.isUser ? 'user' : 'assistant',
            'content': _truncateContextText(message.text),
          },
        ),
      ],
      'temperature': 0.6,
      'stream': true,
    };

    final request = http.Request('POST', Uri.parse(_DeepSeekConfig.endpoint))
      ..headers.addAll({
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $apiKey',
      })
      ..body = jsonEncode(body);

    final streamedResponse =
        await _httpClient.send(request).timeout(const Duration(seconds: 45));
    if (streamedResponse.statusCode < 200 ||
        streamedResponse.statusCode >= 300) {
      final errorBody = await streamedResponse.stream.bytesToString();
      final message = _extractErrorMessage(errorBody);
      throw Exception('请求失败(${streamedResponse.statusCode}): $message');
    }

    final fullText = StringBuffer();
    final rawResponse = StringBuffer();
    final lineStream = streamedResponse.stream
        .transform(utf8.decoder)
        .transform(const LineSplitter());

    await for (final line in lineStream) {
      rawResponse.writeln(line);
      final trimmed = line.trim();
      if (!trimmed.startsWith('data:')) continue;
      final data = trimmed.substring(5).trim();
      if (data.isEmpty || data == '[DONE]') continue;

      try {
        final decoded = jsonDecode(data);
        if (decoded is! Map<String, dynamic>) continue;
        final choices = decoded['choices'];
        if (choices is! List || choices.isEmpty) continue;
        final first = choices.first;
        if (first is! Map<String, dynamic>) continue;
        final delta = first['delta'];
        if (delta is! Map<String, dynamic>) continue;

        final chunk = _extractDeltaContent(delta['content']);
        if (chunk.isEmpty) continue;
        fullText.write(chunk);
        onChunk?.call(chunk);
      } catch (_) {
        // Ignore malformed SSE chunks.
      }
    }

    final streamedText = fullText.toString().trim();
    if (streamedText.isNotEmpty) {
      return streamedText;
    }

    final raw = rawResponse.toString().trim();
    if (raw.startsWith('{') || raw.startsWith('[')) {
      return _extractReplyText(raw);
    }
    throw Exception('回复内容为空');
  }

  String _buildMedicalContextPrompt(_UserMedicalProfile profile) {
    final chronic = profile.chronicHistory;
    final allergy = profile.allergyHistory;

    debugPrint('构建医疗上下文 - 慢性病史: $chronic');
    debugPrint('构建医疗上下文 - 过敏史: $allergy');

    final chronicText = chronic.isEmpty
        ? '无'
        : chronic
            .take(8)
            .map((item) => item.trim())
            .where((v) => v.isNotEmpty)
            .join('、');
    final allergyText = allergy.isEmpty
        ? '无'
        : allergy
            .take(8)
            .map((item) => item.trim())
            .where((v) => v.isNotEmpty)
            .join('、');

    final contextPrompt = '用户个人档案：姓名=${profile.name}；年龄=${profile.age}岁；性别=${profile.gender}；'
        '身高=${profile.heightCm}cm；体重=${profile.weightKg}kg。'
        '医疗记录：慢性病史=$chronicText；过敏史=$allergyText。'
        '请在回答相关健康问题时考虑这些信息，避免推荐可能触发过敏或加重慢性病的方案。';

    debugPrint('医疗上下文: $contextPrompt');
    return contextPrompt;
  }

  String _extractDeltaContent(dynamic content) {
    if (content is String) {
      return content;
    }
    if (content is List) {
      final merged = content
          .whereType<Map>()
          .map((item) => item['text']?.toString() ?? '')
          .join();
      return merged;
    }
    return '';
  }

  String _truncateContextText(String text) {
    final trimmed = text.trim();
    if (trimmed.length <= _maxContextCharsPerMessage) return trimmed;
    return '${trimmed.substring(0, _maxContextCharsPerMessage)}...';
  }

  String _extractReplyText(String raw) {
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
      if (merged.isNotEmpty) {
        return merged;
      }
    }
    throw Exception('回复内容为空');
  }

  String _extractErrorMessage(String raw) {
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
      // ignore
    }
    if (raw.length <= 100) return raw;
    return '${raw.substring(0, 100)}...';
  }

  void _showHint(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  String _formatMessageTime(DateTime time) {
    final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
    final minute = time.minute.toString().padLeft(2, '0');
    final suffix = time.hour >= 12 ? '下午' : '上午';
    return '$hour:$minute $suffix';
  }

  Future<void> _copyMessage(_ChatMessage message) async {
    final text = message.text.trim();
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    _showHint(message.isUser ? '已复制你的消息' : '已复制 AI 回复');
  }

  String _buildConversationText() {
    final lines = _messages
        .where((message) => message.text.trim().isNotEmpty)
        .map(
          (message) =>
              '${message.isUser ? "我" : "AI"} [${_formatMessageTime(message.timestamp)}]\n${message.text}',
        )
        .toList();
    return lines.join('\n\n');
  }

  Future<void> _copyConversation() async {
    final content = _buildConversationText();
    if (content.isEmpty) {
      _showHint('暂无可复制的对话内容');
      return;
    }
    await Clipboard.setData(ClipboardData(text: content));
    _showHint('已复制全部对话');
  }

  String _getDailyUsageKey() {
    final uid = (pb.authStore.record?.id ?? 'guest').trim();
    final today = DateTime.now();
    final dateKey = '${today.year}${today.month.toString().padLeft(2, '0')}${today.day.toString().padLeft(2, '0')}';
    return 'ai_usage_${uid}_$dateKey';
  }

  Future<void> _loadDailyUsage() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kAdminPrefsKey);
    if (raw != null) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        _dailyLimit = (map['dailyAiLimit'] as num?)?.toInt() ?? 0;
      } catch (_) {
        _dailyLimit = 0;
      }
    }
    _todayCallCount = prefs.getInt(_getDailyUsageKey()) ?? 0;
    if (mounted) setState(() => _limitLoaded = true);
  }

  Future<bool> _checkDailyLimit() async {
    // 刷新配置和今日计数（管理员可能已更新配置）
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kAdminPrefsKey);
    if (raw != null) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        _dailyLimit = (map['dailyAiLimit'] as num?)?.toInt() ?? 0;
      } catch (_) {}
    }
    // 无限制 或 管理员登录时不限制
    if (_dailyLimit <= 0) return true;
    final isAdmin = await _AuthLocalStorage.isAdmin();
    if (isAdmin) return true;
    // 刷新今日计数
    _todayCallCount = prefs.getInt(_getDailyUsageKey()) ?? 0;
    return _todayCallCount < _dailyLimit;
  }

  Future<void> _incrementDailyUsage() async {
    if (_dailyLimit <= 0) return;
    final isAdmin = await _AuthLocalStorage.isAdmin();
    if (isAdmin) return;
    _todayCallCount++;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_getDailyUsageKey(), _todayCallCount);
  }

  Future<void> _sendMessage() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _isLoading) return;

    if (_resolvedApiKey.isEmpty) {
      _showHint('请先填写 DeepSeek API Key');
      return;
    }

    if (!(await _checkDailyLimit())) {
      _showHint('今日 AI 对话次数已达上限（$_dailyLimit次），请明日再试');
      return;
    }

    // 发送消息前重新加载医疗档案，确保使用最新数据
    debugPrint('发送消息前重新加载医疗档案...');
    try {
      final latestProfile = await _UserMedicalProfileStore.load(forceRefresh: true);
      if (mounted) {
        setState(() {
          _medicalProfile = latestProfile;
        });
      }
      debugPrint('医疗档案已更新: 慢性病史=${latestProfile.chronicHistory}, 过敏史=${latestProfile.allergyHistory}');
    } catch (error) {
      debugPrint('加载医疗档案失败: $error，使用缓存数据');
    }

    setState(() {
      _messages.add(
        _ChatMessage(
          isUser: true,
          text: text,
          timestamp: DateTime.now(),
        ),
      );
      _controller.clear();
      _ChatDraftMemoryStore.clear();
      _isLoading = true;
      _isStreamingReply = false;
    });
    final pendingHistorySave = _persistHistory();
    _scrollToBottom();

    var hasInsertedAssistant = false;
    var assistantTimestamp = DateTime.now();

    try {
      final reply = await _requestDeepSeekReply(
        onChunk: (chunk) {
          if (!mounted) return;
          setState(() {
            if (!hasInsertedAssistant) {
              assistantTimestamp = DateTime.now();
              _messages.add(
                _ChatMessage(
                  isUser: false,
                  text: chunk,
                  timestamp: assistantTimestamp,
                ),
              );
              hasInsertedAssistant = true;
              _isStreamingReply = true;
            } else {
              final last = _messages.last;
              _messages[_messages.length - 1] = last.copyWith(
                text: '${last.text}$chunk',
              );
            }
          });
          _scrollToBottom(animated: false);
        },
      );
      if (!mounted) return;
      setState(() {
        if (!hasInsertedAssistant) {
          _messages.add(
            _ChatMessage(
              isUser: false,
              text: reply,
              timestamp: DateTime.now(),
            ),
          );
        }
        _isLoading = false;
        _isStreamingReply = false;
      });
      _incrementDailyUsage();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        final failText = '调用 DeepSeek 失败：$error';
        if (hasInsertedAssistant) {
          final last = _messages.last;
          _messages[_messages.length - 1] = last.copyWith(text: failText);
        } else {
          _messages.add(
            _ChatMessage(
              isUser: false,
              text: failText,
              timestamp: DateTime.now(),
            ),
          );
        }
        _isLoading = false;
        _isStreamingReply = false;
      });
    } finally {
      await pendingHistorySave;
      await _persistHistory();
      _scrollToBottom();
    }
  }

  @override
  Widget build(BuildContext context) {
    final keyConfigured = _resolvedApiKey.isNotEmpty;
    final medicalRecordCount = _medicalProfile.chronicHistory.length +
        _medicalProfile.allergyHistory.length;
    final limitInfo = _dailyLimit > 0
        ? ' · 今日已用$_todayCallCount/$_dailyLimit次'
        : '';
    final statusText = keyConfigured
        ? 'DeepSeek 已连接 · 已载入$medicalRecordCount条医疗记录$limitInfo'
        : '请先配置 API Key';
    return SafeArea(
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            decoration: BoxDecoration(
              color: AppColors.surfaceDark,
              border: Border(
                bottom: BorderSide(color: Colors.white.withOpacity(0.05)),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withOpacity(0.2),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.auto_awesome,
                      color: AppColors.primary, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'AI 助手',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        statusText,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color:
                              keyConfigured ? AppColors.primary : Colors.orange,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: _copyConversation,
                  tooltip: '复制全部对话',
                  icon: const Icon(
                    Icons.copy_all_rounded,
                    size: 20,
                    color: Colors.white70,
                  ),
                ),
                IconButton(
                  onPressed: _isLoading ? null : _clearHistory,
                  tooltip: '清空聊天记录',
                  icon: const Icon(
                    Icons.delete_sweep_rounded,
                    size: 20,
                    color: Colors.white70,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
              itemCount:
                  _messages.length + (_isLoading && !_isStreamingReply ? 1 : 0),
              itemBuilder: (context, index) {
                if (_isLoading && index == _messages.length) {
                  return const _TypingIndicator();
                }
                final message = _messages[index];
                return _ChatBubble(
                  message: message,
                  onCopy: () => _copyMessage(message),
                );
              },
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            decoration: BoxDecoration(
              color: AppColors.backgroundDark.withOpacity(0.95),
              border: Border(
                top: BorderSide(color: Colors.white.withOpacity(0.06)),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.surfaceDark,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.white.withOpacity(0.08)),
                    ),
                    child: Row(
                      children: [
                        const SizedBox(width: 12),
                        const Icon(Icons.chat_bubble_outline,
                            size: 18, color: AppColors.muted),
                        const SizedBox(width: 6),
                        Expanded(
                          child: TextField(
                            controller: _controller,
                            focusNode: _focusNode,
                            autofocus: false,
                            enableInteractiveSelection: true,
                            decoration: const InputDecoration(
                              hintText: '询问你的健康数据...',
                              border: InputBorder.none,
                              filled: false,
                            ),
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) => _sendMessage(),
                            onTap: () {
                              if (!_focusNode.hasFocus) {
                                _focusNode.requestFocus();
                              }
                            },
                          ),
                        ),
                        IconButton(
                          onPressed: _sendMessage,
                          icon:
                              const Icon(Icons.send, color: AppColors.primary),
                        ),
                      ],
                    ),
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

class _ChatMessage {
  _ChatMessage({
    required this.isUser,
    required this.text,
    required this.timestamp,
  });

  final bool isUser;
  final String text;
  final DateTime timestamp;

  _ChatMessage copyWith({
    bool? isUser,
    String? text,
    DateTime? timestamp,
  }) {
    return _ChatMessage(
      isUser: isUser ?? this.isUser,
      text: text ?? this.text,
      timestamp: timestamp ?? this.timestamp,
    );
  }

  factory _ChatMessage.fromJson(Map<String, dynamic> json) {
    return _ChatMessage(
      isUser: json['isUser'] == true,
      text: (json['text'] ?? '').toString(),
      timestamp: DateTime.tryParse((json['timestamp'] ?? '').toString()) ??
          DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'isUser': isUser,
      'text': text,
      'timestamp': timestamp.toIso8601String(),
    };
  }
}

class _ChatBubble extends StatelessWidget {
  const _ChatBubble({
    required this.message,
    this.onCopy,
  });

  final _ChatMessage message;
  final VoidCallback? onCopy;

  @override
  Widget build(BuildContext context) {
    final alignment =
        message.isUser ? Alignment.centerRight : Alignment.centerLeft;
    final bubbleColor =
        message.isUser ? AppColors.primary : AppColors.surfaceCard;
    final textColor =
        message.isUser ? AppColors.backgroundDark : Colors.white70;

    return Align(
      alignment: alignment,
      child: GestureDetector(
        onLongPress: onCopy,
        child: Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(12),
          constraints: const BoxConstraints(maxWidth: 280),
          decoration: BoxDecoration(
            color: bubbleColor,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(message.isUser ? 18 : 4),
              bottomRight: Radius.circular(message.isUser ? 4 : 18),
            ),
            border: message.isUser
                ? null
                : Border.all(color: Colors.white.withOpacity(0.06)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                message.text,
                style: TextStyle(color: textColor, height: 1.4),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _formatTime(message.timestamp),
                    style: TextStyle(
                      color: textColor.withOpacity(0.6),
                      fontSize: 10,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '长按复制',
                    style: TextStyle(
                      color: textColor.withOpacity(0.52),
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatTime(DateTime time) {
    final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
    final minute = time.minute.toString().padLeft(2, '0');
    final suffix = time.hour >= 12 ? '下午' : '上午';
    return '$hour:$minute $suffix';
  }
}

class _TypingIndicator extends StatelessWidget {
  const _TypingIndicator();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.surfaceCard,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(18),
            topRight: Radius.circular(18),
            bottomRight: Radius.circular(18),
            bottomLeft: Radius.circular(4),
          ),
          border: Border.all(color: Colors.white.withOpacity(0.06)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: const [
            _Dot(),
            _Dot(delay: 0.2),
            _Dot(delay: 0.4),
          ],
        ),
      ),
    );
  }
}

class _Dot extends StatefulWidget {
  const _Dot({this.delay = 0});

  final double delay;

  @override
  State<_Dot> createState() => _DotState();
}

class _DotState extends State<_Dot> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    )..repeat(reverse: true, period: const Duration(milliseconds: 900));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: CurvedAnimation(
        parent: _controller,
        curve: Interval(widget.delay, 1.0, curve: Curves.easeInOut),
      ),
      child: Container(
        width: 6,
        height: 6,
        margin: const EdgeInsets.only(right: 4),
        decoration: BoxDecoration(
          color: AppColors.primary.withOpacity(0.6),
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}
