import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:android_intent_plus/android_intent.dart';
import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import 'package:pocketbase/pocketbase.dart';

import 'pocketbase_service.dart';

part 'widget/aux_screens.dart';
part 'widget/admin_panel_screen.dart';
part 'widget/bottom_nav_bar.dart';
part 'widget/chat_screen.dart';
part 'widget/files_screen.dart';
part 'widget/history_screen.dart';
part 'widget/home_screen.dart';
part 'widget/loginForm.dart';
part 'widget/login_screen.dart';
part 'widget/notification_settings_screen.dart';
part 'widget/profile_screen.dart';
part 'widget/register_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initPocketBase();
  runApp(const HealthAIGuardianApp());
}

bool get _isAndroid =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
bool get _isIOS => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
bool get _isMacOS => !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

class HealthAIGuardianApp extends StatefulWidget {
  const HealthAIGuardianApp({super.key});

  @override
  State<HealthAIGuardianApp> createState() => _HealthAIGuardianAppState();
}

class _HealthAIGuardianAppState extends State<HealthAIGuardianApp> {
  bool _loggedIn = false;
  bool _checkingSession = true;

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    if (pb.authStore.isValid) {
      final record = pb.authStore.record;
      // 先检查是否是管理员 session，避免 savePbUser 覆盖管理员角色
      if (await _AuthLocalStorage.isAdmin()) {
        // 管理员 token 仍有效，角色已在 SharedPreferences 中
      } else if (record != null) {
        await _AuthLocalStorage.savePbUser(record);
      } else {
        // Token 有效但无法关联到用户或管理员，清除
        pb.authStore.clear();
      }
      if (!mounted) return;
      setState(() {
        _loggedIn = true;
        _checkingSession = false;
      });
      return;
    }

    final hasLocalSession = await _AuthLocalStorage.hasSession();
    if (hasLocalSession) {
      await _AuthLocalStorage.clear();
    }

    if (!mounted) return;
    setState(() {
      _loggedIn = false;
      _checkingSession = false;
    });
  }

  Future<void> _handleLogout() async {
    pb.authStore.clear();
    await _AuthLocalStorage.clear();
    if (!mounted) return;
    setState(() => _loggedIn = false);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'HealthAI Guardian',
      theme: _buildTheme(),
      home: _checkingSession
          ? const Scaffold(
              body: Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              ),
            )
          : _loggedIn
              ? MainShell(onLogout: _handleLogout)
              : LoginScreen(
                  onLogin: () => setState(() => _loggedIn = true),
                ),
    );
  }
}

ThemeData _buildTheme() {
  final baseTextTheme = ThemeData(brightness: Brightness.dark).textTheme;
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: const ColorScheme.dark(
      primary: AppColors.primary,
      onPrimary: AppColors.backgroundDark,
      surface: AppColors.surfaceDark,
      onSurface: Colors.white,
      background: AppColors.backgroundDark,
      onBackground: Colors.white,
    ),
    scaffoldBackgroundColor: AppColors.backgroundDark,
    textTheme: baseTextTheme.apply(
      bodyColor: Colors.white,
      displayColor: Colors.white,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.backgroundDark,
      foregroundColor: Colors.white,
      elevation: 0,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surfaceDark,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      hintStyle: TextStyle(color: AppColors.muted.withOpacity(0.9)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.borderDark),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Colors.redAccent),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Colors.redAccent),
      ),
    ),
  );
}

class AppColors {
  static const primary = Color(0xFF13EC5B);
  static const backgroundLight = Color(0xFFF6F8F6);
  static const backgroundDark = Color(0xFF102216);
  static const surfaceDark = Color(0xFF162E20);
  static const surfaceCard = Color(0xFF1C3628);
  static const surfaceHighlight = Color(0xFF1E3B2A);
  static const borderDark = Color(0xFF326744);
  static const muted = Color(0xFF92C9A4);
}

const _kLocalDemoImageAsset = 'assets/images/logo.png';
const _kUseRemoteDemoImages =
    bool.fromEnvironment('USE_REMOTE_DEMO_IMAGES', defaultValue: false);
const _kHttpProxy = String.fromEnvironment('HTTP_PROXY', defaultValue: '');

ImageProvider<Object> _demoImageProvider(String remoteUrl) {
  if (_kUseRemoteDemoImages) {
    return NetworkImage(remoteUrl);
  }
  return const AssetImage(_kLocalDemoImageAsset);
}

Widget _demoImage({
  required String remoteUrl,
  BoxFit fit = BoxFit.cover,
  double? width,
  double? height,
}) {
  if (_kUseRemoteDemoImages) {
    return Image.network(
      remoteUrl,
      fit: fit,
      width: width,
      height: height,
      errorBuilder: (_, __, ___) => Image.asset(
        _kLocalDemoImageAsset,
        fit: fit,
        width: width,
        height: height,
      ),
    );
  }
  return Image.asset(
    _kLocalDemoImageAsset,
    fit: fit,
    width: width,
    height: height,
  );
}

http.Client _createAppHttpClient() {
  if (kIsWeb) return http.Client();
  final proxy = _kHttpProxy.trim();
  if (proxy.isEmpty) return http.Client();

  final ioClient = HttpClient();
  ioClient.findProxy = (_) => 'PROXY $proxy; DIRECT';
  return IOClient(ioClient);
}

class MainShell extends StatefulWidget {
  const MainShell({
    super.key,
    this.initialTabIndex = 0,
    required this.onLogout,
  });

  final int initialTabIndex;
  final Future<void> Function() onLogout;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _ShellTabDefinition {
  const _ShellTabDefinition({
    required this.icon,
    required this.label,
    required this.caption,
  });

  final IconData icon;
  final String label;
  final String caption;
}

const _kUserTabs = <_ShellTabDefinition>[
  _ShellTabDefinition(icon: Icons.home_filled, label: '首页', caption: '健康总览'),
  _ShellTabDefinition(
      icon: Icons.bar_chart_rounded, label: '历史', caption: '日周月数据'),
  _ShellTabDefinition(icon: Icons.folder_rounded, label: '档案', caption: '病例资料'),
  _ShellTabDefinition(
      icon: Icons.chat_bubble_rounded, label: 'AI 对话', caption: '智能问答'),
  _ShellTabDefinition(
      icon: Icons.person_rounded, label: '个人资料', caption: '账户信息'),
];

const _kAdminTab =
    _ShellTabDefinition(icon: Icons.admin_panel_settings, label: '管理', caption: '后台管理');

class _MainShellState extends State<MainShell> {
  int _tabIndex = 0;
  final PageController _pageController = PageController();
  bool _isAdmin = false;
  List<_ShellTabDefinition> _tabs = _kUserTabs;

  int get _tabCount => _tabs.length;

  @override
  void initState() {
    super.initState();
    _checkAdmin();
    _tabIndex = widget.initialTabIndex.clamp(0, _tabCount - 1).toInt();
    if (_tabIndex != 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_pageController.hasClients) return;
        _pageController.jumpToPage(_tabIndex);
      });
    }
  }

  Future<void> _checkAdmin() async {
    final isAdmin = await _AuthLocalStorage.isAdmin();
    if (!mounted) return;
    setState(() {
      _isAdmin = isAdmin;
      _tabs = isAdmin ? [..._kUserTabs, _kAdminTab] : _kUserTabs;
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _handleTabSelected(int index) {
    if (index == _tabIndex) return;
    setState(() => _tabIndex = index);
    if (_pageController.hasClients) {
      _pageController.animateToPage(
        index,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _handlePageChanged(int index) {
    if (index == _tabIndex) return;
    setState(() => _tabIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      const DashboardScreen(),
      HistoryScreen(onBack: () => _handleTabSelected(0)),
      const FilesScreen(),
      const ChatScreen(),
      ProfileScreen(onLogout: widget.onLogout),
      if (_isAdmin) const AdminPanelScreen(),
    ];

    if (kIsWeb) {
      return _buildWebDesktopShell(screens);
    }
    if (_isMacOS) {
      return _buildMacDesktopShell(screens);
    }
    return _buildMobileShell(screens);
  }

  Widget _buildMobileShell(List<Widget> screens) {
    return Scaffold(
      body: Container(
        color: AppColors.backgroundDark,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              children: [
                Expanded(
                  child: PageView(
                    controller: _pageController,
                    physics: const BouncingScrollPhysics(),
                    onPageChanged: _handlePageChanged,
                    children: screens,
                  ),
                ),
                _BottomNavBar(
                  currentIndex: _tabIndex,
                  onSelect: _handleTabSelected,
                  tabs: _tabs,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWebDesktopShell(List<Widget> screens) {
    final currentTab = _tabs[_tabIndex];

    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF09150E),
              AppColors.backgroundDark,
              Color(0xFF152A1F),
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1460),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 18, 24, 22),
                child: Row(
                  children: [
                    Container(
                      width: 282,
                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceDark.withOpacity(0.84),
                        borderRadius: BorderRadius.circular(26),
                        border:
                            Border.all(color: Colors.white.withOpacity(0.07)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
                            decoration: BoxDecoration(
                              color:
                                  AppColors.surfaceHighlight.withOpacity(0.8),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: Colors.white.withOpacity(0.06),
                              ),
                            ),
                            child: const Row(
                              children: [
                                Icon(
                                  Icons.monitor_heart_rounded,
                                  color: AppColors.primary,
                                  size: 22,
                                ),
                                SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'HealthAI Guardian',
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      SizedBox(height: 2),
                                      Text(
                                        'Web 控制台',
                                        style: TextStyle(
                                          color: Colors.white60,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                          const Text(
                            '导航',
                            style: TextStyle(
                              color: Colors.white60,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 10),
                          ...List.generate(
                            _tabs.length,
                            (index) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: _WebSidebarTab(
                                item: _tabs[index],
                                selected: index == _tabIndex,
                                onTap: () => _handleTabSelected(index),
                              ),
                            ),
                          ),
                          const Spacer(),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) =>
                                        const NotificationSettingsScreen(),
                                  ),
                                );
                              },
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                foregroundColor: AppColors.backgroundDark,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              icon: const Icon(Icons.notifications, size: 18),
                              label: const Text(
                                '提醒设置',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            '当前：${currentTab.label}',
                            style: const TextStyle(
                              color: Colors.white54,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _desktopDateLabel(),
                            style: const TextStyle(
                              color: Colors.white38,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 20),
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: AppColors.surfaceDark.withOpacity(0.74),
                          borderRadius: BorderRadius.circular(28),
                          border:
                              Border.all(color: Colors.white.withOpacity(0.07)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(24, 18, 20, 14),
                              child: Row(
                                children: [
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        currentTab.label,
                                        style: const TextStyle(
                                          fontSize: 27,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        currentTab.caption,
                                        style: const TextStyle(
                                          color: Colors.white60,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const Spacer(),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withOpacity(0.04),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: Colors.white.withOpacity(0.08),
                                      ),
                                    ),
                                    child: const Row(
                                      children: [
                                        Icon(
                                          Icons.public_rounded,
                                          size: 14,
                                          color: Colors.white60,
                                        ),
                                        SizedBox(width: 6),
                                        Text(
                                          'Web 模式',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: Colors.white70,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Divider(
                              height: 1,
                              color: Colors.white.withOpacity(0.07),
                            ),
                            Expanded(
                              child: ClipRRect(
                                borderRadius: const BorderRadius.only(
                                  bottomLeft: Radius.circular(28),
                                  bottomRight: Radius.circular(28),
                                ),
                                child: IndexedStack(
                                  index: _tabIndex,
                                  children: screens,
                                ),
                              ),
                            ),
                          ],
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

  Widget _buildMacDesktopShell(List<Widget> screens) {
    final currentTab = _tabs[_tabIndex];

    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF0A1811),
              AppColors.backgroundDark,
              Color(0xFF142A1E),
            ],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
            child: Row(
              children: [
                Container(
                  width: 248,
                  padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceDark.withOpacity(0.82),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: Colors.white.withOpacity(0.06)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceHighlight.withOpacity(0.75),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Row(
                          children: [
                            Icon(
                              Icons.health_and_safety_rounded,
                              color: AppColors.primary,
                              size: 22,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'HealthAI',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    'macOS 工作台',
                                    style: TextStyle(
                                      color: Colors.white60,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      ...List.generate(
                        _tabs.length,
                        (index) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _MacSidebarTab(
                            item: _tabs[index],
                            selected: index == _tabIndex,
                            onTap: () => _handleTabSelected(index),
                          ),
                        ),
                      ),
                      const Spacer(),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    const NotificationSettingsScreen(),
                              ),
                            );
                          },
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: AppColors.backgroundDark,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          icon:
                              const Icon(Icons.notifications_active, size: 18),
                          label: const Text(
                            '提醒设置',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '当前：${currentTab.label}',
                        style: const TextStyle(
                          color: Colors.white54,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.surfaceDark.withOpacity(0.72),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: Colors.white.withOpacity(0.06)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(22, 18, 18, 14),
                          child: Row(
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    currentTab.label,
                                    style: const TextStyle(
                                      fontSize: 24,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    currentTab.caption,
                                    style: const TextStyle(
                                      color: Colors.white60,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                              const Spacer(),
                              Text(
                                _desktopDateLabel(),
                                style: const TextStyle(
                                  color: Colors.white60,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Divider(
                          height: 1,
                          color: Colors.white.withOpacity(0.06),
                        ),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: const BorderRadius.only(
                              bottomLeft: Radius.circular(24),
                              bottomRight: Radius.circular(24),
                            ),
                            child: PageView(
                              controller: _pageController,
                              physics: const NeverScrollableScrollPhysics(),
                              onPageChanged: _handlePageChanged,
                              children: screens,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _desktopDateLabel() {
    final now = DateTime.now();
    final month = now.month.toString().padLeft(2, '0');
    final day = now.day.toString().padLeft(2, '0');
    final hour = now.hour.toString().padLeft(2, '0');
    final minute = now.minute.toString().padLeft(2, '0');
    return '${now.year}-$month-$day  $hour:$minute';
  }
}

class _MacSidebarTab extends StatelessWidget {
  const _MacSidebarTab({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final _ShellTabDefinition item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.primary.withOpacity(0.18)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? AppColors.primary.withOpacity(0.35)
                  : Colors.white.withOpacity(0.04),
            ),
          ),
          child: Row(
            children: [
              Icon(
                item.icon,
                size: 20,
                color: selected ? AppColors.primary : Colors.white70,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  item.label,
                  style: TextStyle(
                    color: selected ? Colors.white : Colors.white70,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WebSidebarTab extends StatelessWidget {
  const _WebSidebarTab({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final _ShellTabDefinition item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.primary.withOpacity(0.16)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected
                  ? AppColors.primary.withOpacity(0.34)
                  : Colors.white.withOpacity(0.05),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: selected
                      ? AppColors.primary.withOpacity(0.2)
                      : Colors.white.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  item.icon,
                  size: 17,
                  color: selected ? AppColors.primary : Colors.white70,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  item.label,
                  style: TextStyle(
                    color: selected ? Colors.white : Colors.white70,
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
