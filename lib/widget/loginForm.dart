part of '../main.dart';

class _AuthLocalStorage {
  static const _isLoggedInKey = 'auth_is_logged_in';
  static const _sessionKey = 'auth_session_key';
  static const _userUidKey = 'auth_user_uid';
  static const _userEmailKey = 'auth_user_email';
  static const _userNameKey = 'auth_user_name';
  static const _userRoleKey = 'auth_user_role';
  static const _updatedAtKey = 'auth_user_updated_at';

  /// PocketBase 登录后保存用户信息到本地
  static Future<void> savePbUser(RecordModel record) async {
    final prefs = await SharedPreferences.getInstance();
    final uid = record.id;
    final email = record.getStringValue('email', '');
    final name = record.getStringValue('name', '');
    final role = record.getStringValue('role', 'user');
    await prefs.setBool(_isLoggedInKey, true);
    await prefs.setString(_sessionKey, uid);
    await prefs.setString(_userUidKey, uid);
    await prefs.setString(_userEmailKey, email);
    await prefs.setString(_userNameKey, name);
    await prefs.setString(_userRoleKey, role);
    await prefs.setString(_updatedAtKey, DateTime.now().toIso8601String());
  }

  /// 管理员登录后保存信息
  static Future<void> saveAdmin(String email) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_isLoggedInKey, true);
    await prefs.setString(_sessionKey, 'admin:$email');
    await prefs.setString(_userUidKey, 'admin:$email');
    await prefs.setString(_userEmailKey, email);
    await prefs.setString(_userNameKey, '管理员');
    await prefs.setString(_userRoleKey, 'admin');
    await prefs.setString(_updatedAtKey, DateTime.now().toIso8601String());
  }

  /// 获取当前登录用户的角色，未登录返回 'user'
  static Future<String> getRole() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_userRoleKey) ?? 'user';
  }

  static Future<bool> isAdmin() async {
    return (await getRole()) == 'admin';
  }

  static Future<bool> hasSession() async {
    final prefs = await SharedPreferences.getInstance();
    final isLoggedIn = prefs.getBool(_isLoggedInKey) ?? false;
    final sessionValue =
        (prefs.getString(_sessionKey) ?? prefs.getString(_userUidKey) ?? '')
            .trim();
    return isLoggedIn && sessionValue.isNotEmpty;
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_isLoggedInKey);
    await prefs.remove(_sessionKey);
    await prefs.remove(_userUidKey);
    await prefs.remove(_userEmailKey);
    await prefs.remove(_userNameKey);
    await prefs.remove(_userRoleKey);
    await prefs.remove(_updatedAtKey);
  }
}

class _LoginForm extends StatefulWidget {
  const _LoginForm({required this.onLogin});

  final VoidCallback onLogin;

  @override
  State<_LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends State<_LoginForm> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _showPassword = false;
  bool _isSubmitting = false;
  bool _isAdminLogin = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  String _authErrorMessage(dynamic error) {
    if (error is ClientException) {
      final status = error.statusCode;
      final msg = (error.response['message']?.toString() ?? '').toLowerCase();
      if (status == 400) {
        if (msg.contains('invalid') || msg.contains('password') || msg.contains('email')) {
          return '邮箱或密码错误';
        }
        return '登录失败：${error.response['message']}';
      }
      if (status == 0 || status >= 500) {
        return '网络异常，请检查 PocketBase 服务是否正常运行';
      }
      return error.response['message']?.toString() ?? '登录失败，请稍后重试';
    }
    return '登录失败，请稍后重试';
  }

  void _showHint(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;

    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();

    if (email.isEmpty || password.isEmpty) {
      _showHint('请输入邮箱和密码');
      return;
    }
    if (!email.contains('@')) {
      _showHint('请输入正确的邮箱格式');
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      if (_isAdminLogin) {
        // 管理员登录：使用 PocketBase 内置的 admin 认证
        await pb.admins.authWithPassword(email, password);
        await _AuthLocalStorage.saveAdmin(email);
      } else {
        // 用户登录
        final auth = await pb.collection('users').authWithPassword(
          email,
          password,
        );
        await _AuthLocalStorage.savePbUser(auth.record);
      }

      if (!mounted) return;
      widget.onLogin();
    } on ClientException catch (error) {
      _showHint(_authErrorMessage(error));
    } catch (_) {
      _showHint('登录失败，请检查网络或 PocketBase 服务');
    } finally {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
    }
  }

  Future<void> _openRegisterScreen() async {
    if (_isSubmitting) return;
    final registered = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => const RegisterScreen(),
      ),
    );
    if (!mounted) return;
    if (registered == true) {
      widget.onLogin();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 登录类型切换
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppColors.surfaceDark,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withOpacity(0.06)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _isAdminLogin = false),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: !_isAdminLogin
                            ? AppColors.primary
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '用户登录',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: !_isAdminLogin
                              ? AppColors.backgroundDark
                              : Colors.white60,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _isAdminLogin = true),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: _isAdminLogin
                            ? const Color(0xFFF59E0B)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '管理员登录',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: _isAdminLogin
                              ? Colors.black
                              : Colors.white60,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            '邮箱',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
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
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _passwordController,
            obscureText: !_showPassword,
            decoration: InputDecoration(
              hintText: '请输入密码',
              suffixIcon: IconButton(
                icon: Icon(
                  _showPassword ? Icons.visibility_off : Icons.visibility,
                  color: AppColors.muted,
                ),
                onPressed: () => setState(() => _showPassword = !_showPassword),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _isSubmitting ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.backgroundDark,
                elevation: 6,
                shadowColor: AppColors.primary.withOpacity(0.4),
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
                      '登录',
                      style:
                          TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                    ),
            ),
          ),
          const SizedBox(height: 24),
          if (!_isAdminLogin) ...[
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _openRegisterScreen,
                icon: const Icon(Icons.person_add_alt_1_rounded, size: 20),
                label: const Text('创建账号'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: AppColors.borderDark),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Center(
              child: GestureDetector(
                onTap: _openRegisterScreen,
                child: RichText(
                  text: TextSpan(
                    style: TextStyle(color: Colors.white54),
                    children: [
                      TextSpan(text: '还没有账号？'),
                      TextSpan(
                        text: '创建账号',
                        style: TextStyle(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          if (_isAdminLogin)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  '使用 PocketBase 管理员账号登录',
                  style: TextStyle(color: Colors.white38, fontSize: 12),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
