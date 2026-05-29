part of '../main.dart';

/// 登录页整体结构：标题栏 + 头部卡片 + 表单
class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key, required this.onLogin});

  final VoidCallback onLogin;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    if (kIsWeb && width >= 920) {
      return _WebAuthShell(
        tag: '登录',
        headline: '欢迎回来',
        subtitle: '在 Web 工作台统一管理健康档案、提醒与 AI 对话。',
        form: _LoginForm(onLogin: onLogin),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 顶部标题栏
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Row(
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        color: AppColors.surfaceDark,
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    const Expanded(
                      child: Text(
                        '登录',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(width: 48),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              // 头部欢迎卡片
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _HeaderCard(),
              ),
              const SizedBox(height: 20),
              // 登录表单
              _LoginForm(onLogin: onLogin),
            ],
          ),
        ),
      ),
    );
  }
}

/// 登录页头部展示卡片（背景图 + 渐变蒙层 + 文案）
class _HeaderCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Stack(
        children: [
          SizedBox(
            height: 240,
            width: double.infinity,
            child: _demoImage(
              remoteUrl:
                  'https://lh3.googleusercontent.com/aida-public/AB6AXuDtbB-QeAJA2TfWplE1UnbfLFebUHTvL9AbhH5bm84GgL3HVNWN1iqPqDUfP8CG9vA55gv3N6dSmKPwMyDQx8JkMjJNbekSBZ_uN8n8pYLHQk6kxLcCEcxxUGVcMH-TcPOXnLyRXXAPdQSqlS6u7QgXNfo6m7buJSbQwBVUne93-LkQUJWeD_7xu8jSbNqPgmlISSoP_X1yG4P_FhB-Z6mL_nsl08mR8agHvhiGomHAtpbwqlIpYvlsztH7LDNT5SruOctx98uQafuQ',
              fit: BoxFit.cover,
            ),
          ),
          Positioned.fill(
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [
                    Color(0xE6102216),
                    Color(0x80102216),
                    Color(0x00102216),
                  ],
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: Container(
              color: AppColors.primary.withOpacity(0.1),
            ),
          ),
          const Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.favorite, color: AppColors.primary, size: 26),
                    SizedBox(width: 8),
                    Text(
                      'HealthAI',
                      style: TextStyle(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 8),
                Text(
                  '欢迎回来',
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
                ),
                SizedBox(height: 4),
                Text(
                  '你的个人健康守护者已准备就绪。',
                  style: TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WebAuthShell extends StatelessWidget {
  const _WebAuthShell({
    required this.tag,
    required this.headline,
    required this.subtitle,
    required this.form,
    this.leading,
  });

  final String tag;
  final String headline;
  final String subtitle;
  final Widget form;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: SafeArea(
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFF0B1710),
                AppColors.backgroundDark,
                Color(0xFF162A20),
              ],
            ),
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1180),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                child: Row(
                  children: [
                    Expanded(
                      flex: 6,
                      child: Container(
                        height: 620,
                        padding: const EdgeInsets.fromLTRB(28, 28, 28, 28),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceDark.withOpacity(0.78),
                          borderRadius: BorderRadius.circular(30),
                          border:
                              Border.all(color: Colors.white.withOpacity(0.07)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withOpacity(0.18),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                tag,
                                style: const TextStyle(
                                  color: AppColors.primary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              headline,
                              style: const TextStyle(
                                fontSize: 36,
                                height: 1.2,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              subtitle,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 15,
                                height: 1.45,
                              ),
                            ),
                            const SizedBox(height: 20),
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(22),
                                child: _demoImage(
                                  remoteUrl:
                                      'https://lh3.googleusercontent.com/aida-public/AB6AXuDtbB-QeAJA2TfWplE1UnbfLFebUHTvL9AbhH5bm84GgL3HVNWN1iqPqDUfP8CG9vA55gv3N6dSmKPwMyDQx8JkMjJNbekSBZ_uN8n8pYLHQk6kxLcCEcxxUGVcMH-TcPOXnLyRXXAPdQSqlS6u7QgXNfo6m7buJSbQwBVUne93-LkQUJWeD_7xu8jSbNqPgmlISSoP_X1yG4P_FhB-Z6mL_nsl08mR8agHvhiGomHAtpbwqlIpYvlsztH7LDNT5SruOctx98uQafuQ',
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 24),
                    Expanded(
                      flex: 5,
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 460),
                        padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceDark.withOpacity(0.88),
                          borderRadius: BorderRadius.circular(26),
                          border:
                              Border.all(color: Colors.white.withOpacity(0.07)),
                        ),
                        child: SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (leading != null) ...[
                                leading!,
                                const SizedBox(height: 10),
                              ],
                              form,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
