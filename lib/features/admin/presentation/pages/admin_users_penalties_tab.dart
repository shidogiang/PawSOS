import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:paw_sos/core/utils/dialog_controller_helper.dart';
import 'package:paw_sos/features/auth/data/models/user_model.dart';
import '../../data/models/admin_models.dart';
import '../bloc/admin_bloc.dart';
import '../bloc/admin_event.dart';
import '../bloc/admin_state.dart';
import '../widgets/admin_filter_chip.dart';

void showAdminImagePreviewDialog(BuildContext context, String imageUrl, String title) {
  showDialog(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: Colors.black,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.white),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            ),
          ),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.7,
            ),
            child: InteractiveViewer(
              child: Image.network(
                imageUrl,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const Padding(
                  padding: EdgeInsets.all(40),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.broken_image, color: Colors.white54, size: 64),
                      SizedBox(height: 12),
                      Text('Không thể tải hình ảnh', style: TextStyle(color: Colors.white70)),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
      ),
    ),
  );
}

void showApplyPenaltyDialog(
  BuildContext context, {
  required String userId,
  required String userName,
  String? relatedReportId,
}) {
  final reasonCtrl = TextEditingController();
  final pointsCtrl = TextEditingController(text: '-20');
  final suspendDaysCtrl = TextEditingController(text: '7');
  final reportIdCtrl = TextEditingController(text: relatedReportId ?? '');

  String selectedAction = 'TRUST_SCORE_DEDUCTION';

  final Map<String, String> actionLabels = {
    'WARNING': '⚠️ Cảnh cáo nhắc nhở (WARNING)',
    'TRUST_SCORE_DEDUCTION': '📉 Trừ điểm tín nhiệm (TRUST_SCORE_DEDUCTION)',
    'TRUST_SCORE_BONUS': '🏆 Cộng thưởng điểm tín nhiệm (TRUST_SCORE_BONUS)',
    'REVOKE_RESCUER': '🛡️ Tước danh hiệu Hiệp sĩ & Hủy KYC (REVOKE_RESCUER)',
    'SUSPEND_TEMP': '⏳ Đình chỉ tài khoản tạm thời (SUSPEND_TEMP)',
    'BAN_PERMANENT': '🚫 Khóa tài khoản vĩnh viễn (BAN_PERMANENT)',
    'RESTORE_ACCOUNT': '✅ Khôi phục tài khoản hoạt động (RESTORE_ACCOUNT)',
  };

  showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) {
        return AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.gavel_rounded, color: Color(0xFFF43F5E)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Chế tài / Điểm: $userName',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Loại hành động (RPC admin_apply_penalty):',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  initialValue: selectedAction,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                  items: actionLabels.entries
                      .map((e) => DropdownMenuItem(
                            value: e.key,
                            child: Text(e.value, style: const TextStyle(fontSize: 13)),
                          ))
                      .toList(),
                  onChanged: (val) {
                    if (val == null) return;
                    setModalState(() {
                      selectedAction = val;
                      if (val == 'WARNING') pointsCtrl.text = '0';
                      if (val == 'TRUST_SCORE_DEDUCTION') pointsCtrl.text = '-20';
                      if (val == 'TRUST_SCORE_BONUS') pointsCtrl.text = '20';
                      if (val == 'REVOKE_RESCUER') pointsCtrl.text = '-30';
                      if (val == 'SUSPEND_TEMP') pointsCtrl.text = '-30';
                      if (val == 'BAN_PERMANENT') pointsCtrl.text = '-100';
                      if (val == 'RESTORE_ACCOUNT') pointsCtrl.text = '50';
                    });
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: pointsCtrl,
                  keyboardType: const TextInputType.numberWithOptions(signed: true),
                  decoration: const InputDecoration(
                    labelText: 'Điểm tín nhiệm thay đổi (points_delta)',
                    helperText: 'Nhập số âm để trừ điểm (VD: -20), số dương để cộng điểm (VD: 15)',
                  ),
                ),
                if (selectedAction == 'SUSPEND_TEMP') ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: suspendDaysCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Số ngày đình chỉ (p_suspend_days)',
                      prefixIcon: Icon(Icons.calendar_today, size: 18),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: reportIdCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Mã ca SOS liên quan (Tùy chọn - UUID)',
                    hintText: 'Để trống nếu không gắn với ca cụ thể',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: reasonCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Lý do chế tài / thưởng phạt (Bắt buộc) *',
                    hintText: 'Ghi rõ lý do để lưu vào admin_audit_logs và gửi thông báo cho user...',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Hủy', style: TextStyle(color: Colors.grey)),
            ),
            ElevatedButton.icon(
              onPressed: () {
                final reason = reasonCtrl.text.trim();
                if (reason.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Vui lòng nhập lý do áp dụng chế tài!'),
                      backgroundColor: Colors.red,
                    ),
                  );
                  return;
                }
                final points = int.tryParse(pointsCtrl.text.trim()) ?? 0;
                final suspendDays = selectedAction == 'SUSPEND_TEMP'
                    ? (int.tryParse(suspendDaysCtrl.text.trim()) ?? 7)
                    : null;

                context.read<AdminBloc>().add(
                      ApplyUserPenaltyEvent(
                        userId: userId,
                        actionType: selectedAction,
                        pointsDelta: points,
                        reason: reason,
                        relatedReportId: reportIdCtrl.text.trim().isEmpty
                            ? null
                            : reportIdCtrl.text.trim(),
                        suspendDays: suspendDays,
                      ),
                    );
                Navigator.pop(ctx);
              },
              icon: const Icon(Icons.check_circle_outline, size: 18),
              label: const Text('Xác nhận Thực thi'),
            ),
          ],
        );
      },
    ),
  ).whenComplete(
    () => disposeControllersAfterDialog([reasonCtrl, pointsCtrl, suspendDaysCtrl, reportIdCtrl]),
  );
}

class AdminUsersTab extends StatefulWidget {
  const AdminUsersTab({super.key});

  @override
  State<AdminUsersTab> createState() => _AdminUsersTabState();
}

class _AdminUsersTabState extends State<AdminUsersTab> {
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _showChangeRoleDialog(BuildContext context, UserModel user) {
    String selectedRole = user.role;
    final reasonCtrl = TextEditingController(text: 'Điều chỉnh phân quyền hệ thống');
    const roles = ['reporter', 'rescuer', 'admin'];

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text('Đổi vai trò (RBAC): ${user.fullName}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: roles.contains(selectedRole) ? selectedRole : 'reporter',
                decoration: const InputDecoration(labelText: 'Vai trò mới'),
                items: const [
                  DropdownMenuItem(value: 'reporter', child: Text('Người báo cáo (reporter)')),
                  DropdownMenuItem(value: 'rescuer', child: Text('Hiệp sĩ cứu hộ (rescuer)')),
                  DropdownMenuItem(value: 'admin', child: Text('Quản trị viên (admin)')),
                ],
                onChanged: (v) {
                  if (v != null) setModalState(() => selectedRole = v);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reasonCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Lý do thay đổi vai trò (Audit Log) *'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
            ElevatedButton(
              onPressed: () {
                if (reasonCtrl.text.trim().isEmpty) return;
                context.read<AdminBloc>().add(
                      AdminUpdateUserRoleEvent(
                        userId: user.id,
                        newRole: selectedRole,
                        reason: reasonCtrl.text.trim(),
                      ),
                    );
                Navigator.pop(ctx);
              },
              child: const Text('Cập nhật vai trò'),
            ),
          ],
        ),
      ),
    ).whenComplete(() => disposeControllersAfterDialog([reasonCtrl]));
  }

  void _showDirectNotificationDialog(BuildContext context, UserModel user) {
    final titleCtrl = TextEditingController(text: 'Thông báo từ Quản trị viên Paws SOS');
    final bodyCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Gửi thông báo: ${user.fullName}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Tiêu đề *')),
            const SizedBox(height: 10),
            TextField(controller: bodyCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Nội dung *')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          ElevatedButton(
            onPressed: () {
              if (titleCtrl.text.trim().isEmpty || bodyCtrl.text.trim().isEmpty) return;
              context.read<AdminBloc>().add(
                    AdminSendDirectNotificationEvent(
                      userId: user.id,
                      title: titleCtrl.text.trim(),
                      body: bodyCtrl.text.trim(),
                    ),
                  );
              Navigator.pop(ctx);
            },
            child: const Text('Gửi ngay'),
          ),
        ],
      ),
    ).whenComplete(() => disposeControllersAfterDialog([titleCtrl, bodyCtrl]));
  }

  void _showUserPenaltyHistory(BuildContext context, UserModel user) async {
    final dataSource = context.read<AdminBloc>().remoteDataSource;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.6,
          maxChildSize: 0.9,
          builder: (_, scrollController) {
            return Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'Lịch sử Chế tài: ${user.fullName}',
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const Divider(),
                  Expanded(
                    child: FutureBuilder<List<UserPenaltyAdminModel>>(
                      future: dataSource.getUserPenalties(user.id),
                      builder: (context, snapshot) {
                        if (snapshot.connectionState == ConnectionState.waiting) {
                          return const Center(child: CircularProgressIndicator());
                        }
                        final items = snapshot.data ?? [];
                        if (items.isEmpty) {
                          return const Center(
                            child: Text(
                              'Người dùng này chưa có lịch sử chế tài nào.',
                              style: TextStyle(color: Colors.grey),
                            ),
                          );
                        }
                        return ListView.separated(
                          controller: scrollController,
                          itemCount: items.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (_, idx) {
                            final p = items[idx];
                            final isBonus = p.pointsDelta > 0 || p.actionType == 'RESTORE_ACCOUNT';
                            return ListTile(
                              contentPadding: const EdgeInsets.symmetric(vertical: 8),
                              leading: CircleAvatar(
                                backgroundColor: isBonus ? Colors.green.shade50 : Colors.red.shade50,
                                child: Icon(
                                  isBonus ? Icons.trending_up : Icons.gavel,
                                  color: isBonus ? Colors.green : Colors.red,
                                  size: 20,
                                ),
                              ),
                              title: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${p.adminId == null ? '[Tự động] ' : '[Admin] '}${p.actionType}',
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                    ),
                                  ),
                                  Text(
                                    '${p.pointsDelta >= 0 ? '+${p.pointsDelta}' : p.pointsDelta} điểm',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: p.pointsDelta >= 0 ? Colors.green.shade700 : Colors.red.shade700,
                                    ),
                                  ),
                                ],
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const SizedBox(height: 4),
                                  Text('Lý do: ${p.reason}'),
                                  if (p.expiresAt != null)
                                    Text(
                                      'Hết hạn đình chỉ: ${p.expiresAt!.toLocal()}',
                                      style: const TextStyle(fontSize: 11, color: Colors.orange),
                                    ),
                                  Text(
                                    'Thời gian: ${p.createdAt.toLocal().toString().substring(0, 16)}',
                                    style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                                  ),
                                ],
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AdminBloc, AdminState>(
      builder: (context, state) {
        return Column(
          children: [
            Container(
              color: Theme.of(context).cardColor,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                children: [
                  TextField(
                    controller: _searchCtrl,
                    decoration: InputDecoration(
                      hintText: 'Tìm theo tên, số điện thoại hoặc UUID...',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _searchCtrl.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                _searchCtrl.clear();
                                context.read<AdminBloc>().add(LoadAdminDashboard(userSearchQuery: ''));
                              },
                            )
                          : null,
                    ),
                    onSubmitted: (val) {
                      context.read<AdminBloc>().add(LoadAdminDashboard(userSearchQuery: val));
                    },
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildRoleChip(context, state, 'ALL', 'Tất cả vai trò'),
                        const SizedBox(width: 8),
                        _buildRoleChip(context, state, 'reporter', 'Người báo cáo'),
                        const SizedBox(width: 8),
                        _buildRoleChip(context, state, 'rescuer', 'Hiệp sĩ cứu hộ'),
                        const SizedBox(width: 8),
                        _buildRoleChip(context, state, 'admin', 'Quản trị viên'),
                        const SizedBox(width: 16),
                        _buildStatusChip(context, state, 'ALL', 'Mọi trạng thái'),
                        const SizedBox(width: 8),
                        _buildStatusChip(context, state, 'active', 'Đang hoạt động'),
                        const SizedBox(width: 8),
                        _buildStatusChip(context, state, 'suspended', 'Đình chỉ'),
                        const SizedBox(width: 8),
                        _buildStatusChip(context, state, 'banned', 'Đã khóa'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () async {
                  context.read<AdminBloc>().add(LoadAdminDashboard());
                  await Future.delayed(const Duration(milliseconds: 350));
                },
                child: state.users.isEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: const [
                          SizedBox(height: 120),
                          Center(
                            child: Text('Không tìm thấy người dùng phù hợp.', style: TextStyle(color: Colors.grey)),
                          ),
                        ],
                      )
                    : ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(16),
                        itemCount: state.users.length,
                        itemBuilder: (context, index) {
                          final u = state.users[index];
                          return _buildUserCard(context, u);
                        },
                      ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildRoleChip(BuildContext context, AdminState state, String value, String label) {
    final isSelected = state.userRoleFilter == value;
    return AdminFilterChip(
      label: label,
      selected: isSelected,
      selectedColor: const Color(0xFFF43F5E),
      onSelected: (_) {
        context.read<AdminBloc>().add(LoadAdminDashboard(userRoleFilter: value));
      },
    );
  }

  Widget _buildStatusChip(BuildContext context, AdminState state, String value, String label) {
    final isSelected = state.userStatusFilter == value;
    return AdminFilterChip(
      label: label,
      selected: isSelected,
      selectedColor: Colors.indigo,
      onSelected: (_) {
        context.read<AdminBloc>().add(LoadAdminDashboard(userStatusFilter: value));
      },
    );
  }

  Widget _buildUserCard(BuildContext context, UserModel user) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    Color statusColor = Colors.green;
    if (user.accountStatus == 'suspended') statusColor = Colors.orange;
    if (user.accountStatus == 'banned') statusColor = Colors.red;

    Color roleColor = Colors.blueGrey;
    if (user.role == 'rescuer') roleColor = Colors.blue.shade600;
    if (user.role == 'admin') roleColor = Colors.deepPurple.shade300;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isDark ? Colors.white12 : Colors.grey.shade200),
        boxShadow: isDark ? null : [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 8)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: roleColor.withValues(alpha: 0.12),
                child: Icon(
                  user.role == 'admin'
                      ? Icons.admin_panel_settings
                      : (user.role == 'rescuer' ? Icons.shield : Icons.person),
                  color: roleColor,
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
                            user.fullName,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (user.isKycVerified) ...[
                          const SizedBox(width: 6),
                          const Icon(Icons.verified, color: Colors.blue, size: 16),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${user.phoneNumber} • KYC: ${user.kycStatus.toUpperCase()}',
                      style: TextStyle(fontSize: 12, color: isDark ? Colors.white60 : Colors.grey.shade600),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: roleColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      user.role.toUpperCase(),
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: roleColor),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      user.accountStatus.toUpperCase(),
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: statusColor),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Text(
                'Điểm tín nhiệm: ',
                style: TextStyle(fontSize: 12, color: isDark ? Colors.white70 : Colors.black54),
              ),
              Text(
                '${user.trustScore} / 200',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: user.trustScore >= 50 ? Colors.green.shade500 : Colors.red.shade400,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: (user.trustScore / 200).clamp(0.0, 1.0),
                    minHeight: 6,
                    backgroundColor: isDark ? Colors.white12 : Colors.grey.shade200,
                    color: user.trustScore >= 50 ? Colors.green : Colors.red,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => _showUserPenaltyHistory(context, user),
                icon: const Icon(Icons.history, size: 15),
                label: const Text('Lịch sử điểm', style: TextStyle(fontSize: 12)),
              ),
              OutlinedButton.icon(
                onPressed: () => _showChangeRoleDialog(context, user),
                icon: const Icon(Icons.manage_accounts, size: 15, color: Colors.indigo),
                label: const Text('Đổi vai trò', style: TextStyle(fontSize: 12, color: Colors.indigo)),
              ),
              OutlinedButton.icon(
                onPressed: () => _showDirectNotificationDialog(context, user),
                icon: const Icon(Icons.notifications_active_outlined, size: 15, color: Colors.teal),
                label: const Text('Nhắn tin hệ thống', style: TextStyle(fontSize: 12, color: Colors.teal)),
              ),
              ElevatedButton.icon(
                onPressed: () => showApplyPenaltyDialog(
                  context,
                  userId: user.id,
                  userName: user.fullName,
                ),
                icon: const Icon(Icons.gavel, size: 15),
                label: const Text('Chế tài / Điểm', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFF43F5E),
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
