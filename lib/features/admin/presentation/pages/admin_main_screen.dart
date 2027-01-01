import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:paw_sos/core/utils/dialog_controller_helper.dart';
import 'package:paw_sos/core/settings/app_settings_bloc.dart';
import 'package:paw_sos/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:paw_sos/features/auth/presentation/bloc/auth_event.dart';
import 'package:paw_sos/features/auth/presentation/bloc/auth_state.dart';
import '../../data/models/admin_models.dart';
import '../bloc/admin_bloc.dart';
import '../bloc/admin_event.dart';
import '../bloc/admin_state.dart';
import '../widgets/admin_filter_chip.dart';
import 'admin_auth_screen.dart';
import 'admin_sos_disputes_tabs.dart';
import 'admin_system_control_tab.dart';
import 'admin_users_penalties_tab.dart';

class AdminMainScreen extends StatefulWidget {
  const AdminMainScreen({super.key});

  @override
  State<AdminMainScreen> createState() => _AdminMainScreenState();
}

class _AdminMainScreenState extends State<AdminMainScreen> {
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    context.read<AdminBloc>().add(LoadAdminDashboard());
  }

  void _navigateToTab(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocListener(
      listeners: [
        BlocListener<AuthBloc, AuthState>(
          listener: (context, state) {
            if (state is AuthUnauthenticated) {
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (_) => const AdminLoginScreen()),
                (route) => false,
              );
            }
          },
        ),
        BlocListener<AdminBloc, AdminState>(
          listenWhen: (prev, curr) =>
              prev.successMessage != curr.successMessage ||
              prev.errorMessage != curr.errorMessage,
          listener: (context, state) {
            if (state.successMessage != null) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(state.successMessage!),
                  backgroundColor: Colors.green.shade700,
                  behavior: SnackBarBehavior.floating,
                ),
              );
              context.read<AdminBloc>().add(ClearAdminFeedbackEvent());
            } else if (state.errorMessage != null) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(state.errorMessage!),
                  backgroundColor: Colors.red.shade700,
                  behavior: SnackBarBehavior.floating,
                ),
              );
              context.read<AdminBloc>().add(ClearAdminFeedbackEvent());
            }
          },
        ),
      ],
      child: BlocBuilder<AdminBloc, AdminState>(
        builder: (context, state) {
          final theme = Theme.of(context);
          final isDark = theme.brightness == Brightness.dark;
          final isWide = MediaQuery.of(context).size.width >= 850;
          final pages = [
            _AdminOverviewTab(onSelectTab: _navigateToTab),
            const _AdminKycTab(),
            const AdminSosMonitorTab(),
            const AdminDisputesAndAdoptionTab(),
            const AdminUsersTab(),
            const AdminSystemControlTab(),
          ];

          return Scaffold(
            backgroundColor: theme.scaffoldBackgroundColor,
            appBar: AppBar(
              backgroundColor: const Color(0xFF0F172A),
              foregroundColor: Colors.white,
              elevation: 2,
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF43F5E),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.admin_panel_settings, color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Paws SOS • Admin Command Center',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          'Quản trị KYC • Két sắt GPS • Chế tài • Hậu kiểm Nhận nuôi',
                          style: TextStyle(fontSize: 10, color: Colors.white70),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              actions: [
                if (state.isLoading || state.isSubmittingAction)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12),
                    child: Center(
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      ),
                    ),
                  ),
                IconButton(
                  tooltip: isDark ? 'Chuyển sang Giao diện Sáng' : 'Chuyển sang Giao diện Tối',
                  icon: Icon(isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
                  onPressed: () {
                    try {
                      context.read<AppSettingsBloc>().add(
                            ChangeThemeModeEvent(isDark ? ThemeMode.light : ThemeMode.dark),
                          );
                    } catch (_) {}
                  },
                ),
                IconButton(
                  tooltip: 'Làm mới dữ liệu',
                  icon: const Icon(Icons.refresh),
                  onPressed: () => context.read<AdminBloc>().add(LoadAdminDashboard()),
                ),
                IconButton(
                  tooltip: 'Đăng xuất',
                  icon: const Icon(Icons.logout, color: Colors.redAccent),
                  onPressed: () => context.read<AuthBloc>().add(AuthLogoutRequested()),
                ),
              ],
            ),
            body: Column(
              children: [
                if (!state.isAdminAuthorized)
                  Container(
                    width: double.infinity,
                    color: Colors.amber.shade100,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Row(
                      children: [
                        Icon(Icons.warning_amber_rounded, color: Colors.amber.shade900, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Lưu ý: Tài khoản hiện tại chưa có role = "admin" trong bảng public.users. Các thao tác RPC bảo mật (duyệt KYC, mở két sắt GPS, phạt điểm) sẽ yêu cầu quyền Admin.',
                            style: TextStyle(fontSize: 12, color: Colors.amber.shade900, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: isWide
                      ? Row(
                          children: [
                            NavigationRail(
                              selectedIndex: _selectedIndex,
                              onDestinationSelected: _navigateToTab,
                              extended: MediaQuery.of(context).size.width >= 1100,
                              backgroundColor: theme.cardColor,
                              selectedIconTheme: const IconThemeData(color: Color(0xFFF43F5E)),
                              selectedLabelTextStyle: const TextStyle(
                                color: Color(0xFFF43F5E),
                                fontWeight: FontWeight.bold,
                              ),
                              destinations: [
                                const NavigationRailDestination(
                                  icon: Icon(Icons.dashboard_outlined),
                                  selectedIcon: Icon(Icons.dashboard),
                                  label: Text('Tổng quan & Audit'),
                                ),
                                NavigationRailDestination(
                                  icon: Badge(
                                    isLabelVisible: state.stats.pendingKycCount > 0,
                                    label: Text('${state.stats.pendingKycCount}'),
                                    child: const Icon(Icons.badge_outlined),
                                  ),
                                  selectedIcon: const Icon(Icons.badge),
                                  label: const Text('Duyệt KYC'),
                                ),
                                NavigationRailDestination(
                                  icon: Badge(
                                    isLabelVisible: state.stats.openReportsCount > 0,
                                    label: Text('${state.stats.openReportsCount}'),
                                    child: const Icon(Icons.radar_outlined),
                                  ),
                                  selectedIcon: const Icon(Icons.radar),
                                  label: const Text('Giám sát SOS'),
                                ),
                                NavigationRailDestination(
                                  icon: Badge(
                                    isLabelVisible: state.stats.pendingDisputesCount > 0,
                                    label: Text('${state.stats.pendingDisputesCount}'),
                                    child: const Icon(Icons.fact_check_outlined),
                                  ),
                                  selectedIcon: const Icon(Icons.fact_check),
                                  label: const Text('Khiếu nại & Nhận nuôi'),
                                ),
                                const NavigationRailDestination(
                                  icon: Icon(Icons.people_outline),
                                  selectedIcon: Icon(Icons.people),
                                  label: Text('Người dùng & Chế tài'),
                                ),
                                const NavigationRailDestination(
                                  icon: Icon(Icons.tune_outlined),
                                  selectedIcon: Icon(Icons.tune),
                                  label: Text('Hệ thống & Mã mời'),
                                ),
                              ],
                            ),
                            const VerticalDivider(width: 1),
                            Expanded(child: pages[_selectedIndex]),
                          ],
                        )
                      : pages[_selectedIndex],
                ),
              ],
            ),
            bottomNavigationBar: isWide
                ? null
                : NavigationBar(
                    selectedIndex: _selectedIndex,
                    onDestinationSelected: _navigateToTab,
                    backgroundColor: theme.cardColor,
                    indicatorColor: const Color(0xFFF43F5E).withValues(alpha: 0.15),
                    destinations: [
                      const NavigationDestination(
                        icon: Icon(Icons.dashboard_outlined),
                        selectedIcon: Icon(Icons.dashboard, color: Color(0xFFF43F5E)),
                        label: 'Tổng quan',
                      ),
                      NavigationDestination(
                        icon: Badge(
                          isLabelVisible: state.stats.pendingKycCount > 0,
                          label: Text('${state.stats.pendingKycCount}'),
                          child: const Icon(Icons.badge_outlined),
                        ),
                        selectedIcon: const Icon(Icons.badge, color: Color(0xFFF43F5E)),
                        label: 'Duyệt KYC',
                      ),
                      NavigationDestination(
                        icon: Badge(
                          isLabelVisible: state.stats.openReportsCount > 0,
                          label: Text('${state.stats.openReportsCount}'),
                          child: const Icon(Icons.radar_outlined),
                        ),
                        selectedIcon: const Icon(Icons.radar, color: Color(0xFFF43F5E)),
                        label: 'Giám sát SOS',
                      ),
                      NavigationDestination(
                        icon: Badge(
                          isLabelVisible: state.stats.pendingDisputesCount > 0,
                          label: Text('${state.stats.pendingDisputesCount}'),
                          child: const Icon(Icons.policy_outlined),
                        ),
                        selectedIcon: const Icon(Icons.policy, color: Color(0xFFF43F5E)),
                        label: 'Hậu kiểm',
                      ),
                      const NavigationDestination(
                        icon: Icon(Icons.people_outline),
                        selectedIcon: Icon(Icons.people, color: Color(0xFFF43F5E)),
                        label: 'Người dùng',
                      ),
                      const NavigationDestination(
                        icon: Icon(Icons.tune_outlined),
                        selectedIcon: Icon(Icons.tune, color: Color(0xFFF43F5E)),
                        label: 'Hệ thống',
                      ),
                    ],
                  ),
          );
        },
      ),
    );
  }
}

class _AdminOverviewTab extends StatelessWidget {
  final ValueChanged<int> onSelectTab;

  const _AdminOverviewTab({required this.onSelectTab});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AdminBloc, AdminState>(
      builder: (context, state) {
        final theme = Theme.of(context);
        final isDark = theme.brightness == Brightness.dark;
        final textColor = theme.colorScheme.onSurface;
        final mutedColor = isDark ? Colors.white60 : Colors.grey.shade600;
        final s = state.stats;
        return RefreshIndicator(
          onRefresh: () async {
            context.read<AdminBloc>().add(LoadAdminDashboard());
          },
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Chỉ số Vận hành Thời gian thực',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: textColor),
              ),
              const SizedBox(height: 12),
              GridView.count(
                crossAxisCount: MediaQuery.of(context).size.width > 700 ? 4 : 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                childAspectRatio: 1.55,
                children: [
                  _buildKpiCard(
                    context,
                    title: 'KYC chờ duyệt',
                    value: '${s.pendingKycCount}',
                    subtitle: 'Cần xác minh CCCD',
                    icon: Icons.badge,
                    color: Colors.blue,
                    onTap: () => onSelectTab(1),
                  ),
                  _buildKpiCard(
                    context,
                    title: 'Khiếu nại chờ xử lý',
                    value: '${s.pendingDisputesCount}',
                    subtitle: 'Tố cáo SOS / Vi phạm',
                    icon: Icons.gavel,
                    color: Colors.red,
                    onTap: () => onSelectTab(3),
                  ),
                  _buildKpiCard(
                    context,
                    title: 'SOS đang mở / cứu hộ',
                    value: '${s.openReportsCount} / ${s.inProgressReportsCount}',
                    subtitle: 'Mở / Đang thực hiện',
                    icon: Icons.radar,
                    color: Colors.orange.shade800,
                    onTap: () => onSelectTab(2),
                  ),
                  _buildKpiCard(
                    context,
                    title: 'Chờ hậu kiểm nhận nuôi',
                    value: '${s.pendingAdoptionVerifyCount}',
                    subtitle: 'Theo dõi 4 tuần',
                    icon: Icons.pets,
                    color: Colors.purple,
                    onTap: () => onSelectTab(3),
                  ),
                  _buildKpiCard(
                    context,
                    title: 'Tổng người dùng',
                    value: '${s.totalUsersCount}',
                    subtitle: '${s.rescuersCount} Hiệp sĩ cứu hộ',
                    icon: Icons.people,
                    color: Colors.teal,
                    onTap: () => onSelectTab(4),
                  ),
                  _buildKpiCard(
                    context,
                    title: 'Tài khoản bị hạn chế',
                    value: '${s.restrictedUsersCount}',
                    subtitle: 'Suspended / Banned',
                    icon: Icons.block,
                    color: Colors.blueGrey,
                    onTap: () => onSelectTab(4),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Icon(
                          Icons.security,
                          size: 20,
                          color: isDark ? const Color(0xFFF43F5E) : const Color(0xFF0F172A),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Nhật ký Kiểm toán Bất biến (admin_audit_logs)',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: textColor),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${state.filteredAuditLogs.length}/${state.auditLogs.length} bản ghi',
                    style: TextStyle(fontSize: 12, color: mutedColor),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final item in const [
                      {'key': 'ALL', 'label': 'Tất cả'},
                      {'key': 'KYC', 'label': 'KYC'},
                      {'key': 'LOCATION', 'label': 'Két sắt GPS'},
                      {'key': 'PENALTY', 'label': 'Chế tài'},
                      {'key': 'REPORT', 'label': 'SOS'},
                      {'key': 'DISPUTE', 'label': 'Khiếu nại'},
                      {'key': 'ADOPTION', 'label': 'Nhận nuôi'},
                      {'key': 'ADMIN', 'label': 'Hệ thống / Admin'},
                    ])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: AdminFilterChip(
                          label: item['label']!,
                          fontSize: 12,
                          selected: state.auditCategoryFilter == item['key'],
                          selectedColor: const Color(0xFF0F172A),
                          onSelected: (_) {
                            context.read<AdminBloc>().add(FilterAuditLogsEvent(item['key']!));
                          },
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              if (state.filteredAuditLogs.isEmpty)
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: theme.cardColor,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: isDark ? Colors.white12 : Colors.grey.shade200),
                  ),
                  child: Center(
                    child: Text(
                      'Chưa có bản ghi kiểm toán nào khớp bộ lọc. Mọi thao tác Admin (duyệt KYC, mở két sắt GPS, phạt điểm, đổi cấu hình, phát thông báo...) đều được lưu bất biến tại đây.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: mutedColor, fontSize: 13),
                    ),
                  ),
                )
              else
                ...state.filteredAuditLogs.map((log) => _buildAuditLogTile(context, log)),
            ],
          ),
        );
      },
    );
  }

  Widget _buildKpiCard(
    BuildContext context, {
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: theme.cardColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: isDark ? 0.38 : 0.25)),
          boxShadow: isDark ? null : [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 8)],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white70 : Colors.grey.shade700,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: isDark ? 0.2 : 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 16, color: color),
                ),
              ],
            ),
            Text(
              value,
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: color),
            ),
            Text(
              subtitle,
              style: TextStyle(fontSize: 11, color: isDark ? Colors.white54 : Colors.grey.shade500),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAuditLogTile(BuildContext context, AdminAuditLogModel log) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    IconData icon = Icons.verified_user_outlined;
    Color color = Colors.indigo;
    if (log.action.contains('LOCATION')) {
      icon = Icons.gps_fixed;
      color = Colors.deepOrange;
    } else if (log.action.contains('PENALTY')) {
      icon = Icons.gavel;
      color = Colors.red;
    } else if (log.action.contains('KYC')) {
      icon = Icons.badge;
      color = Colors.green;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: isDark ? Colors.white12 : Colors.grey.shade200),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: color.withValues(alpha: isDark ? 0.22 : 0.12),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        log.action,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                    Text(
                      log.createdAt.toLocal().toString().substring(0, 16),
                      style: TextStyle(fontSize: 11, color: isDark ? Colors.white54 : Colors.grey.shade500),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  'Admin: ${log.adminName} • Bảng: ${log.targetTable} (#${log.targetId.length >= 8 ? log.targetId.substring(0, 8) : log.targetId})',
                  style: TextStyle(fontSize: 11, color: isDark ? Colors.white70 : Colors.grey.shade700),
                ),
                if (log.reason != null && log.reason!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Lý do: ${log.reason}',
                    style: TextStyle(fontSize: 12, color: theme.colorScheme.onSurface),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AdminKycTab extends StatelessWidget {
  const _AdminKycTab();

  void _promptRejectKyc(BuildContext context, KycRequestAdminModel req) {
    final reasonCtrl = TextEditingController(text: 'Ảnh chụp CCCD bị mờ hoặc không khớp chân dung');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Từ chối Hồ sơ KYC', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        content: TextField(
          controller: reasonCtrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Lý do từ chối (Gửi thông báo tới người dùng) *',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () {
              context.read<AdminBloc>().add(
                    ReviewKycEvent(
                      requestId: req.id,
                      decision: 'rejected',
                      rejectionReason: reasonCtrl.text.trim(),
                    ),
                  );
              Navigator.pop(ctx);
            },
            child: const Text('Xác nhận Từ chối'),
          ),
        ],
      ),
    ).whenComplete(() => disposeControllersAfterDialog([reasonCtrl]));
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AdminBloc, AdminState>(
      builder: (context, state) {
        final filters = [
          {'value': 'ALL', 'label': 'Tất cả'},
          {'value': 'pending', 'label': 'Chờ duyệt (pending)'},
          {'value': 'verified', 'label': 'Đã duyệt (verified)'},
          {'value': 'rejected', 'label': 'Từ chối (rejected)'},
        ];

        return Column(
          children: [
            Container(
              color: Theme.of(context).cardColor,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: filters.map((f) {
                    final val = f['value']!;
                    final isSelected = state.kycStatusFilter == val;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: AdminFilterChip(
                        label: f['label']!,
                        selected: isSelected,
                        selectedColor: const Color(0xFFF43F5E),
                        onSelected: (_) {
                          context.read<AdminBloc>().add(LoadAdminDashboard(kycStatusFilter: val));
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () async {
                  context.read<AdminBloc>().add(LoadAdminDashboard());
                  await Future.delayed(const Duration(milliseconds: 350));
                },
                child: state.kycRequests.isEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: const [
                          SizedBox(height: 120),
                          Center(
                            child: Text(
                              'Không có hồ sơ KYC nào trong danh mục này.',
                              style: TextStyle(color: Colors.grey),
                            ),
                          ),
                        ],
                      )
                    : ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(16),
                        itemCount: state.kycRequests.length,
                        itemBuilder: (context, index) {
                          final req = state.kycRequests[index];
                          return _buildKycCard(context, req);
                        },
                      ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildKycCard(BuildContext context, KycRequestAdminModel req) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isPending = req.status == 'pending';
    Color badgeColor = Colors.orange;
    if (req.status == 'verified') badgeColor = Colors.green;
    if (req.status == 'rejected') badgeColor = Colors.red;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isPending ? Colors.blue.shade300 : (isDark ? Colors.white12 : Colors.grey.shade200),
          width: isPending ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      req.userFullName,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: theme.colorScheme.onSurface),
                    ),
                    Text(
                      'SĐT: ${req.submittedPhone} • Điểm hiện tại: ${req.userTrustScore}',
                      style: TextStyle(fontSize: 12, color: isDark ? Colors.white60 : Colors.grey.shade600),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: isDark ? 0.22 : 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  req.status.toUpperCase(),
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: badgeColor),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Hash CCCD: ${req.idCardNumberHash}',
            style: TextStyle(
              fontSize: 11,
              fontFamily: 'monospace',
              color: isDark ? Colors.white70 : Colors.grey.shade700,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildKycPhotoThumb(
                  context,
                  label: 'CCCD Mặt trước',
                  imageUrl: req.frontIdImageUrl,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildKycPhotoThumb(
                  context,
                  label: 'CCCD Mặt sau',
                  imageUrl: req.backIdImageUrl,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildKycPhotoThumb(
                  context,
                  label: 'Chân dung Selfie',
                  imageUrl: req.selfieImageUrl,
                ),
              ),
            ],
          ),
          if (req.rejectionReason != null && req.rejectionReason!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Lý do từ chối: ${req.rejectionReason}',
              style: const TextStyle(fontSize: 12, color: Colors.red, fontWeight: FontWeight.w500),
            ),
          ],
          if (isPending) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      context.read<AdminBloc>().add(
                            ReviewKycEvent(requestId: req.id, decision: 'verified'),
                          );
                    },
                    icon: const Icon(Icons.check_circle, size: 18),
                    label: const Text('Duyệt lên Hiệp sĩ (RPC)'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green.shade600,
                      minimumSize: const Size(0, 42),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _promptRejectKyc(context, req),
                    icon: const Icon(Icons.cancel_outlined, size: 18, color: Colors.red),
                    label: const Text('Từ chối', style: TextStyle(color: Colors.red)),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Colors.red),
                      minimumSize: const Size(0, 42),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildKycPhotoThumb(
    BuildContext context, {
    required String label,
    required String imageUrl,
  }) {
    return GestureDetector(
      onTap: () => showAdminImagePreviewDialog(context, imageUrl, label),
      child: Column(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.network(
              imageUrl,
              height: 84,
              width: double.infinity,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Container(
                height: 84,
                color: Theme.of(context).brightness == Brightness.dark
                    ? const Color(0xFF262A36)
                    : Colors.grey.shade200,
                child: const Center(child: Icon(Icons.broken_image, color: Colors.grey)),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }
}
