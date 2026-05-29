part of '../main.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _showPassword = false;
  bool _showConfirmPassword = false;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  String _authErrorMessage(dynamic error) {
    if (error is ClientException) {
      final status = error.statusCode;
      final msg = (error.response['message']?.toString() ?? '').toLowerCase();
      if (status == 400) {
        if (msg.contains('email') && (msg.contains('exist') || msg.contains('taken'))) {
          return '该邮箱已注册，请直接登录';
        }
        if (msg.contains('email') || msg.contains('invalid')) {
          return '邮箱格式不正确';
        }
        if (msg.contains('password') && msg.contains('length')) {
          return '密码强度过低，请至少使用 8 位';
        }
        return '注册失败：${error.response['message']}';
      }
      return error.response['message']?.toString() ?? '注册失败，请稍后重试';
    }
    return '注册失败，请稍后重试';
  }

  void _showHint(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _register() async {
    if (_isSubmitting) return;

    // 检查管理员是否关闭了注册
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kAdminPrefsKey);
    if (raw != null) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        final open = map['registrationOpen'] as bool? ?? true;
        if (!open) {
          _showHint('注册功能已被管理员关闭');
          return;
        }
      } catch (_) {}
    }

    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();
    final confirmPassword = _confirmPasswordController.text.trim();

    if (name.isEmpty || email.isEmpty || password.isEmpty) {
      _showHint('请完整填写注册信息');
      return;
    }
    if (!email.contains('@')) {
      _showHint('请输入正确的邮箱格式');
      return;
    }
    if (password.length < 8) {
      _showHint('密码长度至少 8 位（PocketBase 要求）');
      return;
    }
    if (password != confirmPassword) {
      _showHint('两次输入的密码不一致');
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      // PocketBase: 一步创建用户（含自定义字段）
      final record = await pb.collection('users').create(body: {
        'email': email,
        'password': password,
        'passwordConfirm': password,
        'name': name,
        'age': _UserMedicalProfile.defaultAge,
        'gender': _UserMedicalProfile.defaultGender,
        'heightCm': _UserMedicalProfile.defaultHeightCm,
        'weightKg': _UserMedicalProfile.defaultWeightKg,
        'chronicHistory': <String>[],
        'allergyHistory': <String>[],
      });

      // 创建成功后立即登录获取 Token
      await pb.collection('users').authWithPassword(email, password);

      await _AuthLocalStorage.savePbUser(record);

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ClientException catch (error) {
      _showHint(_authErrorMessage(error));
    } catch (_) {
      _showHint('注册失败，请检查网络或 PocketBase 服务');
    } finally {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
    }
  }

  Widget _buildRegisterForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '姓名',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _nameController,
          decoration: const InputDecoration(hintText: '请输入昵称'),
        ),
        const SizedBox(height: 16),
        const Text(
          '邮箱',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _emailController,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(hintText: 'name@example.com'),
        ),
        const SizedBox(height: 16),
        const Text(
          '密码',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _passwordController,
          obscureText: !_showPassword,
          decoration: InputDecoration(
            hintText: '至少 6 位',
            suffixIcon: IconButton(
              icon: Icon(
                _showPassword ? Icons.visibility_off : Icons.visibility,
                color: AppColors.muted,
              ),
              onPressed: () => setState(
                () => _showPassword = !_showPassword,
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          '确认密码',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _confirmPasswordController,
          obscureText: !_showConfirmPassword,
          decoration: InputDecoration(
            hintText: '请再次输入密码',
            suffixIcon: IconButton(
              icon: Icon(
                _showConfirmPassword ? Icons.visibility_off : Icons.visibility,
                color: AppColors.muted,
              ),
              onPressed: () => setState(
                () => _showConfirmPassword = !_showConfirmPassword,
              ),
            ),
          ),
        ),
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _isSubmitting ? null : _register,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.backgroundDark,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: _isSubmitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        AppColors.backgroundDark,
                      ),
                    ),
                  )
                : const Text(
                    '注册并登录',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final form = _buildRegisterForm();
    final width = MediaQuery.of(context).size.width;
    if (kIsWeb && width >= 920) {
      return _WebAuthShell(
        tag: '创建账号',
        headline: '创建你的健康账户',
        subtitle: '注册后可在 Web 与移动端同步健康数据和提醒设置。',
        leading: TextButton.icon(
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back_rounded, size: 18),
          label: const Text('返回登录'),
          style: TextButton.styleFrom(
            foregroundColor: Colors.white70,
            padding: EdgeInsets.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
        form: form,
      );
    }

    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: SafeArea(
        child: Column(
          children: [
            const SimpleHeader(title: '创建账号'),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
                child: form,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
