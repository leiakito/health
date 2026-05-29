part of '../main.dart';

const _kAdminPrefsKey = 'admin_config_v1';

class AdminPanelScreen extends StatefulWidget {
  const AdminPanelScreen({super.key});

  @override
  State<AdminPanelScreen> createState() => _AdminPanelScreenState();
}

class _AdminPanelScreenState extends State<AdminPanelScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  bool _authorized = false;
  bool _checking = true;

  static const _tabs = <_AdminTab>[
    _AdminTab(icon: Icons.dashboard_rounded, label: '概览'),
    _AdminTab(icon: Icons.people_alt_rounded, label: '用户'),
    _AdminTab(icon: Icons.bar_chart_rounded, label: '记录'),
    _AdminTab(icon: Icons.settings_rounded, label: '配置'),
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
    _checkAuth();
  }

  Future<void> _checkAuth() async {
    final isAdmin = await _AuthLocalStorage.isAdmin();
    if (!mounted) return;
    if (!isAdmin) {
      Navigator.of(context).maybePop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('无管理员权限')),
      );
      return;
    }
    setState(() {
      _authorized = true;
      _checking = false;
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_checking) {
      return Scaffold(
        backgroundColor: AppColors.backgroundDark,
        body: const Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      );
    }
    if (!_authorized) return const SizedBox.shrink();

    if (_isMacOS) return _buildDesktopLayout();
    return _buildMobileLayout();
  }

  Widget _buildMobileLayout() {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: SafeArea(
        child: Column(
          children: [
            const SimpleHeader(title: '管理员面板'),
            TabBar(
              controller: _tabController,
              isScrollable: false,
              indicatorColor: AppColors.primary,
              labelColor: AppColors.primary,
              unselectedLabelColor: Colors.white60,
              tabs: _tabs
                  .map((t) => Tab(icon: Icon(t.icon, size: 20), text: t.label))
                  .toList(),
            ),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: const [
                  _AdminDashboardTab(),
                  _AdminUsersTab(),
                  _AdminRecordsTab(),
                  _AdminConfigTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDesktopLayout() {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
          child: Row(
            children: [
              SizedBox(
                width: 220,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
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
                            onPressed: () => Navigator.of(context).maybePop(),
                            icon: const Icon(Icons.arrow_back, size: 18),
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Text(
                          '管理员面板',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _AdminDesktopSidebar(
                      tabs: _tabs,
                      tabController: _tabController,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.surfaceDark,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white.withOpacity(0.06)),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: TabBarView(
                      controller: _tabController,
                      children: const [
                        _AdminDashboardTab(),
                        _AdminUsersTab(),
                        _AdminRecordsTab(),
                        _AdminConfigTab(),
                      ],
                    ),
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

class _AdminTab {
  const _AdminTab({required this.icon, required this.label});
  final IconData icon;
  final String label;
}

class _AdminDesktopSidebar extends StatelessWidget {
  const _AdminDesktopSidebar({
    required this.tabs,
    required this.tabController,
  });

  final List<_AdminTab> tabs;
  final TabController tabController;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: tabController,
      builder: (context, _) {
        final index = tabController.index;
        return Column(
          children: List.generate(tabs.length, (i) {
            final selected = i == index;
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => tabController.animateTo(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? AppColors.primary.withOpacity(0.16)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: selected
                            ? AppColors.primary.withOpacity(0.3)
                            : Colors.white.withOpacity(0.04),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          tabs[i].icon,
                          size: 19,
                          color: selected ? AppColors.primary : Colors.white60,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          tabs[i].label,
                          style: TextStyle(
                            color: selected ? Colors.white : Colors.white70,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }
}

// ─── Dashboard Tab ───────────────────────────────────────────────

class _AdminDashboardTab extends StatefulWidget {
  const _AdminDashboardTab();

  @override
  State<_AdminDashboardTab> createState() => _AdminDashboardTabState();
}

class _AdminDashboardTabState extends State<_AdminDashboardTab> {
  int _totalUsers = 0;
  int _totalRecords = 0;
  int _todayRecords = 0;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  Future<void> _loadStats() async {
    try {
      final users = await pb.collection('users').getList(perPage: 1);
      _totalUsers = users.totalItems;

      final records = await pb
          .collection('daily_health_records')
          .getList(perPage: 1);
      _totalRecords = records.totalItems;

      // Today's records
      final today = DateTime.now();
      final todayStart = DateTime(today.year, today.month, today.day);
      final todayFilter = todayStart.toIso8601String();
      try {
        final todayResult = await pb
            .collection('daily_health_records')
            .getList(perPage: 1, filter: 'created>="$todayFilter"');
        _todayRecords = todayResult.totalItems;
      } catch (_) {
        _todayRecords = 0;
      }
    } catch (e) {
      _error = '加载失败: $e';
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: _loading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            )
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error!, style: const TextStyle(color: Colors.red)),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: () {
                          setState(() {
                            _loading = true;
                            _error = null;
                          });
                          _loadStats();
                        },
                        child: const Text('重试'),
                      ),
                    ],
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '系统概览',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'HealthAI Guardian 运行状态',
                      style: TextStyle(color: Colors.white54, fontSize: 13),
                    ),
                    const SizedBox(height: 20),
                    Wrap(
                      spacing: 16,
                      runSpacing: 16,
                      children: [
                        _StatCard(
                          icon: Icons.people_alt_rounded,
                          label: '注册用户',
                          value: '$_totalUsers',
                          color: const Color(0xFF60A5FA),
                        ),
                        _StatCard(
                          icon: Icons.edit_note_rounded,
                          label: '健康记录总数',
                          value: '$_totalRecords',
                          color: AppColors.primary,
                        ),
                        _StatCard(
                          icon: Icons.today_rounded,
                          label: '今日新增记录',
                          value: '$_todayRecords',
                          color: const Color(0xFFF59E0B),
                        ),
                        _StatCard(
                          icon: Icons.check_circle_rounded,
                          label: '系统状态',
                          value: '正常',
                          color: const Color(0xFF34D399),
                        ),
                      ],
                    ),
                    const SizedBox(height: 32),
                    const Text(
                      '管理员操作指南',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _guideStep(
                      '1',
                      '用户管理：查看所有注册用户，可禁用异常账户。',
                    ),
                    _guideStep(
                      '2',
                      '记录查阅：按邮箱搜索用户，查看其健康数据。',
                    ),
                    _guideStep(
                      '3',
                      '系统配置：调整 AI 调用限制、注册开关等参数。',
                    ),
                  ],
                ),
    );
  }

  Widget _guideStep(String num, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.primary.withOpacity(0.18),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              num,
              style: const TextStyle(
                color: AppColors.primary,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: const TextStyle(color: Colors.white60)),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 200,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceHighlight,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.05)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color.withOpacity(0.18),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(height: 12),
          Text(value,
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
              )),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(color: Colors.white54, fontSize: 12)),
        ],
      ),
    );
  }
}

// ─── User Management Tab ─────────────────────────────────────────

class _AdminUsersTab extends StatefulWidget {
  const _AdminUsersTab();

  @override
  State<_AdminUsersTab> createState() => _AdminUsersTabState();
}

class _AdminUsersTabState extends State<_AdminUsersTab> {
  final _searchController = TextEditingController();
  List<RecordModel> _users = const [];
  bool _loading = true;
  String? _error;
  int _totalItems = 0;
  int _page = 1;
  static const _perPage = 20;

  @override
  void initState() {
    super.initState();
    _fetchUsers();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchUsers({bool append = false}) async {
    try {
      final search = _searchController.text.trim();
      String? filter;
      if (search.isNotEmpty) {
        filter = 'email~"$search"||name~"$search"';
      }
      final result = await pb.collection('users').getList(
            page: _page,
            perPage: _perPage,
            filter: filter,
            sort: '-created',
          );
      if (!mounted) return;
      setState(() {
        _users = append ? [..._users, ...result.items] : result.items;
        _totalItems = result.totalItems;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '加载失败: $e';
        _loading = false;
      });
    }
  }

  void _onSearch() {
    _page = 1;
    setState(() => _loading = true);
    _fetchUsers();
  }

  Future<void> _toggleActive(RecordModel user) async {
    final currentActive = user.getBoolValue('active', true);
    try {
      await pb.collection('users').update(user.id, body: {
        'active': !currentActive,
      });
      _onSearch();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('操作失败: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: '搜索邮箱或姓名...',
                    prefixIcon:
                        const Icon(Icons.search_rounded, color: Colors.white38),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 18),
                            onPressed: () {
                              _searchController.clear();
                              _onSearch();
                            },
                          )
                        : null,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  onSubmitted: (_) => _onSearch(),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: _onSearch,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: AppColors.backgroundDark,
                ),
                child: const Text('搜索'),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Row(
            children: [
              Text(
                '共 $_totalItems 个用户',
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
              const Spacer(),
              if (_users.length < _totalItems)
                TextButton(
                  onPressed: () {
                    _page++;
                    _fetchUsers(append: true);
                  },
                  child: const Text('加载更多'),
                ),
            ],
          ),
        ),
        const Divider(height: 1, color: AppColors.borderDark),
        Expanded(
          child: _loading
              ? const Center(
                  child: CircularProgressIndicator(color: AppColors.primary),
                )
              : _error != null
                  ? Center(
                      child: Text(_error!,
                          style: const TextStyle(color: Colors.redAccent)),
                    )
                  : _users.isEmpty
                      ? const Center(
                          child: Text('暂无用户',
                              style: TextStyle(color: Colors.white54)),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(20),
                          itemCount: _users.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (_, i) {
                            final user = _users[i];
                            return _UserRow(
                              user: user,
                              onToggleActive: () => _toggleActive(user),
                            );
                          },
                        ),
        ),
      ],
    );
  }
}

class _UserRow extends StatelessWidget {
  const _UserRow({required this.user, required this.onToggleActive});

  final RecordModel user;
  final VoidCallback onToggleActive;

  @override
  Widget build(BuildContext context) {
    final name = user.getStringValue('name', '未知');
    final email = user.getStringValue('email', '');
    final role = user.getStringValue('role', 'user');
    final active = user.getBoolValue('active', true);
    final created = user.created;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceHighlight,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withOpacity(0.04)),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: role == 'admin'
                  ? const Color(0xFFF59E0B).withOpacity(0.18)
                  : AppColors.primary.withOpacity(0.14),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              name.isNotEmpty ? name[0].toUpperCase() : '?',
              style: TextStyle(
                color: role == 'admin'
                    ? const Color(0xFFF59E0B)
                    : AppColors.primary,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: role == 'admin'
                            ? const Color(0xFFF59E0B).withOpacity(0.2)
                            : Colors.white.withOpacity(0.06),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        role == 'admin' ? '管理员' : '用户',
                        style: TextStyle(
                          color: role == 'admin'
                              ? const Color(0xFFF59E0B)
                              : Colors.white54,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (!active) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.redAccent.withOpacity(0.18),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          '已禁用',
                          style: TextStyle(
                            color: Colors.redAccent,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  email,
                  style: const TextStyle(color: Colors.white54, fontSize: 12),
                ),
                const SizedBox(height: 2),
                Text(
                  '注册时间: ${created.toString().substring(0, 19)}',
                  style: const TextStyle(color: Colors.white38, fontSize: 11),
                ),
              ],
            ),
          ),
          OutlinedButton(
            onPressed: onToggleActive,
            style: OutlinedButton.styleFrom(
              foregroundColor: active ? Colors.redAccent : AppColors.primary,
              side: BorderSide(
                color: (active ? Colors.redAccent : AppColors.primary)
                    .withOpacity(0.4),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            child: Text(active ? '禁用' : '启用'),
          ),
        ],
      ),
    );
  }
}

// ─── Health Records Tab ───────────────────────────────────────────

class _AdminRecordsTab extends StatefulWidget {
  const _AdminRecordsTab();

  @override
  State<_AdminRecordsTab> createState() => _AdminRecordsTabState();
}

class _AdminRecordsTabState extends State<_AdminRecordsTab> {
  final _searchController = TextEditingController();

  // User list state
  List<RecordModel> _users = const [];
  bool _loadingUsers = true;
  String? _usersError;

  // Selected user records state
  RecordModel? _selectedUser;
  List<RecordModel> _records = const [];
  bool _loadingRecords = false;
  String? _recordsError;

  @override
  void initState() {
    super.initState();
    _fetchUsers();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchUsers() async {
    setState(() {
      _loadingUsers = true;
      _usersError = null;
    });
    try {
      final search = _searchController.text.trim();
      String? filter;
      if (search.isNotEmpty) {
        filter = 'email~"$search"||name~"$search"';
      }
      final result = await pb.collection('users').getList(
            perPage: 200,
            filter: filter,
            sort: '-created',
          );
      if (!mounted) return;
      setState(() {
        _users = result.items;
        _loadingUsers = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _usersError = '加载用户失败: $e';
        _loadingUsers = false;
      });
    }
  }

  Future<void> _selectUser(RecordModel user) async {
    setState(() {
      _selectedUser = user;
      _loadingRecords = true;
      _recordsError = null;
      _records = [];
    });

    try {
      final result = await pb.collection('daily_health_records').getList(
            perPage: 100,
            filter: 'user="${user.id}"',
            sort: '-dateKey',
          );
      if (!mounted) return;
      setState(() {
        _records = result.items;
        _loadingRecords = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingRecords = false;
        _recordsError = '查询失败: $e';
      });
    }
  }

  void _backToUserList() {
    setState(() {
      _selectedUser = null;
      _records = [];
      _recordsError = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    // 记录详情视图
    if (_selectedUser != null) {
      return _buildRecordsView();
    }
    // 用户列表视图
    return _buildUserListView();
  }

  Widget _buildUserListView() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: '搜索用户姓名或邮箱...',
                    prefixIcon: const Icon(Icons.search_rounded, color: Colors.white38),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 18),
                            onPressed: () {
                              _searchController.clear();
                              _fetchUsers();
                            },
                          )
                        : null,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  onSubmitted: (_) => _fetchUsers(),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: _loadingUsers ? null : _fetchUsers,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: AppColors.backgroundDark,
                ),
                child: const Text('搜索'),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Row(
            children: [
              Text(
                '共 ${_users.length} 个用户，点击查看健康记录',
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: AppColors.borderDark),
        Expanded(
          child: _loadingUsers
              ? const Center(
                  child: CircularProgressIndicator(color: AppColors.primary),
                )
              : _usersError != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_usersError!, style: const TextStyle(color: Colors.redAccent)),
                            const SizedBox(height: 12),
                            OutlinedButton(
                              onPressed: _fetchUsers,
                              child: const Text('重试'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : _users.isEmpty
                      ? const Center(
                          child: Text('暂无用户', style: TextStyle(color: Colors.white54)),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(20),
                          itemCount: _users.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (_, i) {
                            final user = _users[i];
                            return _UserRecordRow(
                              user: user,
                              onTap: () => _selectUser(user),
                            );
                          },
                        ),
        ),
      ],
    );
  }

  Widget _buildRecordsView() {
    final user = _selectedUser!;
    final name = user.getStringValue('name', '未知');
    final email = user.getStringValue('email', '');

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          child: Row(
            children: [
              IconButton(
                onPressed: _backToUserList,
                icon: const Icon(Icons.arrow_back, size: 20),
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.surfaceHighlight,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                    Text(
                      email,
                      style: const TextStyle(color: Colors.white54, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Row(
            children: [
              Text(
                '${_records.length} 条健康记录',
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: AppColors.borderDark),
        Expanded(
          child: _loadingRecords
              ? const Center(
                  child: CircularProgressIndicator(color: AppColors.primary),
                )
              : _recordsError != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Text(_recordsError!, style: const TextStyle(color: Colors.redAccent)),
                      ),
                    )
                  : _records.isEmpty
                      ? const Center(
                          child: Text('该用户暂无健康记录', style: TextStyle(color: Colors.white54)),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(20),
                          itemCount: _records.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (_, i) => _RecordRow(record: _records[i]),
                        ),
        ),
      ],
    );
  }
}

class _UserRecordRow extends StatelessWidget {
  const _UserRecordRow({required this.user, required this.onTap});

  final RecordModel user;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final name = user.getStringValue('name', '未知');
    final email = user.getStringValue('email', '');
    final active = user.getBoolValue('active', true);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surfaceHighlight,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white.withOpacity(0.04)),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  name.isNotEmpty ? name[0].toUpperCase() : '?',
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            name,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                          ),
                        ),
                        if (!active) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.redAccent.withOpacity(0.18),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              '已禁用',
                              style: TextStyle(color: Colors.redAccent, fontSize: 10, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(email, style: const TextStyle(color: Colors.white54, fontSize: 12)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: Colors.white38),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecordRow extends StatelessWidget {
  const _RecordRow({required this.record});
  final RecordModel record;

  @override
  Widget build(BuildContext context) {
    final data = record.toJson();
    final dateKey = data['dateKey']?.toString() ?? '-';
    final steps = (data['steps'] as num?)?.toInt() ?? 0;
    final water = (data['waterLiters'] as num?)?.toDouble() ?? 0;
    final minutes = (data['minutes'] as num?)?.toInt() ?? 0;
    final kcal = (data['kcal'] as num?)?.toInt() ?? 0;
    final glucose = (data['fastingGlucose'] as num?)?.toDouble() ?? 0;
    final systolic = (data['systolic'] as num?)?.toInt() ?? 0;
    final diastolic = (data['diastolic'] as num?)?.toInt() ?? 0;
    final heartRate = (data['heartRate'] as num?)?.toInt() ?? 0;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceHighlight,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.04)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(dateKey,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14,
              )),
          const SizedBox(height: 6),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: [
              _field('步数', '$steps'),
              _field('饮水', '${water.toStringAsFixed(1)}L'),
              _field('运动', '$minutes分钟'),
              _field('卡路里', '$kcal'),
              _field('空腹糖分', glucose > 0 ? '${glucose.toStringAsFixed(1)} mmol/L' : '-'),
              _field('血压', systolic > 0 ? '$systolic/$diastolic' : '-'),
              _field('心率', heartRate > 0 ? '$heartRate' : '-'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _field(String label, String value) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('$label: ',
            style: const TextStyle(color: Colors.white54, fontSize: 12)),
        Text(value,
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 12,
            )),
      ],
    );
  }
}

// ─── System Config Tab ────────────────────────────────────────────

class _AdminConfigTab extends StatefulWidget {
  const _AdminConfigTab();

  @override
  State<_AdminConfigTab> createState() => _AdminConfigTabState();
}

class _AdminConfigTabState extends State<_AdminConfigTab> {
  bool _registrationOpen = true;
  int _dailyAiLimit = 50;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadConfig();
  }

  Future<void> _loadConfig() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kAdminPrefsKey);
    if (raw != null) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        _registrationOpen = map['registrationOpen'] as bool? ?? true;
        _dailyAiLimit = (map['dailyAiLimit'] as num?)?.toInt() ?? 50;
      } catch (_) {}
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _saveConfig() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kAdminPrefsKey,
      jsonEncode({
        'registrationOpen': _registrationOpen,
        'dailyAiLimit': _dailyAiLimit,
      }),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('配置已保存')),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '系统配置',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          const Text(
            '修改后请点击底部保存按钮',
            style: TextStyle(color: Colors.white54, fontSize: 13),
          ),
          const SizedBox(height: 24),
          _configCard(
            icon: Icons.app_registration_rounded,
            title: '新用户注册',
            subtitle: '关闭后新用户将无法注册账号',
            child: Switch(
              value: _registrationOpen,
              activeColor: AppColors.primary,
              onChanged: (v) => setState(() => _registrationOpen = v),
            ),
          ),
          const SizedBox(height: 12),
          _configCard(
            icon: Icons.smart_toy_rounded,
            title: 'AI 每日调用上限',
            subtitle: '每位用户每天最大 AI 对话次数',
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.remove_circle_outline,
                      color: Colors.white60),
                  onPressed: _dailyAiLimit > 5
                      ? () => setState(() => _dailyAiLimit -= 5)
                      : null,
                ),
                SizedBox(
                  width: 48,
                  child: Text(
                    '$_dailyAiLimit',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.add_circle_outline,
                      color: Colors.white60),
                  onPressed: _dailyAiLimit < 500
                      ? () => setState(() => _dailyAiLimit += 5)
                      : null,
                ),
              ],
            ),
          ),
          const SizedBox(height: 32),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _saveConfig,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.backgroundDark,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: const Text('保存配置',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _configCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceHighlight,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withOpacity(0.05)),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.primary.withOpacity(0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: AppColors.primary, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    )),
                const SizedBox(height: 2),
                Text(subtitle,
                    style: const TextStyle(color: Colors.white54, fontSize: 12)),
              ],
            ),
          ),
          child,
        ],
      ),
    );
  }
}
