import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:paw_sos/core/utils/dialog_controller_helper.dart';
import '../../data/models/admin_models.dart';
import '../bloc/admin_bloc.dart';
import '../bloc/admin_event.dart';
import '../bloc/admin_state.dart';

class AdminSystemControlTab extends StatefulWidget {
  const AdminSystemControlTab({super.key});

  @override
  State<AdminSystemControlTab> createState() => _AdminSystemControlTabState();
}

class _AdminSystemControlTabState extends State<AdminSystemControlTab> {
  final TextEditingController _broadcastTitleCtrl = TextEditingController();
  final TextEditingController _broadcastBodyCtrl = TextEditingController();
  String _broadcastTargetRole = 'ALL';

  @override
  void dispose() {
    _broadcastTitleCtrl.dispose();
    _broadcastBodyCtrl.dispose();
    super.dispose();
  }

  void _sendBroadcast() {
    final title = _broadcastTitleCtrl.text.trim();
    final body = _broadcastBodyCtrl.text.trim();
    if (title.isEmpty || body.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng nhập đầy đủ Tiêu đề và Nội dung thông báo!'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    context.read<AdminBloc>().add(
          AdminBroadcastNotificationEvent(
            title: title,
            body: body,
            targetRole: _broadcastTargetRole,
          ),
        );
    _broadcastTitleCtrl.clear();
    _broadcastBodyCtrl.clear();
  }

  void _showCreateInviteCodeDialog() {
    final codeCtrl = TextEditingController(
      text: 'PAWS-ADM-${DateTime.now().millisecondsSinceEpoch.toString().substring(8)}',
    );
    final maxUsesCtrl = TextEditingController(text: '3');
    final expiresDaysCtrl = TextEditingController(text: '30');
    final noteCtrl = TextEditingController(text: 'Mã mời tạo từ Admin Portal');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.vpn_key_rounded, color: Color(0xFFF43F5E)),
            SizedBox(width: 8),
            Expanded(child: Text('Tạo Mã mời Quản trị viên', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: codeCtrl,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Mã mời (Code) *',
                  hintText: 'VD: PAWS-ADMIN-VIP',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: maxUsesCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Số lượt sử dụng tối đa *'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: expiresDaysCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Hạn sử dụng (số ngày, để trống = không giới hạn)'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteCtrl,
                decoration: const InputDecoration(labelText: 'Ghi chú mục đích cấp mã'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          ElevatedButton(
            onPressed: () {
              final code = codeCtrl.text.trim();
              if (code.length < 4) return;
              context.read<AdminBloc>().add(
                    AdminCreateInviteCodeEvent(
                      code: code,
                      maxUses: int.tryParse(maxUsesCtrl.text.trim()) ?? 1,
                      expiresDays: int.tryParse(expiresDaysCtrl.text.trim()),
                      note: noteCtrl.text.trim(),
                    ),
                  );
              Navigator.pop(ctx);
            },
            child: const Text('Tạo mã mời'),
          ),
        ],
      ),
    ).whenComplete(
      () => disposeControllersAfterDialog([codeCtrl, maxUsesCtrl, expiresDaysCtrl, noteCtrl]),
    );
  }

  static final List<SystemSettingModel> _defaultCatalog = [
    SystemSettingModel(
      key: 'complete_mission_max_distance_meters',
      value: '30',
      description: 'Bán kính GPS tối đa (mét) cho phép Hiệp sĩ xác nhận hoàn tất ca cứu hộ tại hiện trường.',
      updatedAt: DateTime.fromMillisecondsSinceEpoch(0),
    ),
    SystemSettingModel(
      key: 'min_trust_score_to_rescue',
      value: '30',
      description: 'Điểm tín nhiệm tối thiểu để tài khoản KYC được nhận ca cứu hộ mới.',
      updatedAt: DateTime.fromMillisecondsSinceEpoch(0),
    ),
    SystemSettingModel(
      key: 'cancel_en_route_threshold_meters',
      value: '50',
      description: 'Khoảng cách di chuyển (mét) tính từ lúc nhận ca để kích hoạt phạt hủy giữa đường.',
      updatedAt: DateTime.fromMillisecondsSinceEpoch(0),
    ),
    SystemSettingModel(
      key: 'cancel_en_route_penalty_points',
      value: '-15',
      description: 'Số điểm tín nhiệm tự động trừ khi Hiệp sĩ hủy ca cứu hộ giữa đường.',
      updatedAt: DateTime.fromMillisecondsSinceEpoch(0),
    ),
    SystemSettingModel(
      key: 'adoption_overdue_penalty_points',
      value: '-10',
      description: 'Số điểm tín nhiệm tự động trừ cho mỗi tuần bỏ lỡ nộp ảnh hậu kiểm nhận nuôi.',
      updatedAt: DateTime.fromMillisecondsSinceEpoch(0),
    ),
    SystemSettingModel(
      key: 'demo_mode_enabled',
      value: 'true',
      description: 'Bật/tắt chế độ Demo cho chu kỳ hậu kiểm nhận nuôi (1 tuần = 2 phút hoặc 7 ngày thực tế).',
      updatedAt: DateTime.fromMillisecondsSinceEpoch(0),
    ),
  ];

  List<SystemSettingModel> _mergedSettings(List<SystemSettingModel> fromDb) {
    final byKey = <String, SystemSettingModel>{
      for (final item in fromDb) item.key: item,
    };
    final merged = <SystemSettingModel>[];
    for (final fallback in _defaultCatalog) {
      merged.add(byKey.remove(fallback.key) ?? fallback);
    }
    merged.addAll(byKey.values);
    return merged;
  }

  String _settingLabel(String key) {
    switch (key) {
      case 'complete_mission_max_distance_meters':
        return 'Bán kính xác nhận có mặt tại hiện trường';
      case 'min_trust_score_to_rescue':
        return 'Điểm uy tín tối thiểu nhận ca cứu hộ';
      case 'cancel_en_route_threshold_meters':
        return 'Ngưỡng quãng đường tính hủy ca giữa đường';
      case 'cancel_en_route_penalty_points':
        return 'Mức phạt hủy ca cứu hộ giữa đường';
      case 'adoption_overdue_penalty_points':
        return 'Mức phạt trễ hạn nộp ảnh nhận nuôi / tuần';
      case 'demo_mode_enabled':
        return 'Chế độ Demo thời gian hậu kiểm (2 phút/tuần)';
      default:
        return key;
    }
  }

  String _settingUnit(String key) {
    switch (key) {
      case 'complete_mission_max_distance_meters':
      case 'cancel_en_route_threshold_meters':
        return 'm';
      case 'min_trust_score_to_rescue':
      case 'cancel_en_route_penalty_points':
      case 'adoption_overdue_penalty_points':
        return 'điểm';
      default:
        return '';
    }
  }

  List<String> _settingPresets(String key) {
    switch (key) {
      case 'complete_mission_max_distance_meters':
        return const ['15', '30', '50', '100'];
      case 'cancel_en_route_threshold_meters':
        return const ['30', '50', '100', '200'];
      case 'min_trust_score_to_rescue':
        return const ['20', '30', '50', '80'];
      case 'cancel_en_route_penalty_points':
        return const ['-10', '-15', '-20', '-30'];
      case 'adoption_overdue_penalty_points':
        return const ['-5', '-10', '-15', '-20'];
      default:
        return const [];
    }
  }

  String? _validateSettingValue(String key, String raw) {
    if (key == 'demo_mode_enabled') return null;
    final parsed = int.tryParse(raw);
    if (parsed == null) return 'Vui lòng nhập một số nguyên hợp lệ.';
    switch (key) {
      case 'complete_mission_max_distance_meters':
        if (parsed < 10 || parsed > 5000) {
          return 'Bán kính hiện trường phải từ 10 m đến 5000 m.';
        }
        return null;
      case 'cancel_en_route_threshold_meters':
        if (parsed < 10 || parsed > 5000) {
          return 'Ngưỡng hủy giữa đường phải từ 10 m đến 5000 m.';
        }
        return null;
      case 'min_trust_score_to_rescue':
        if (parsed < 0 || parsed > 200) {
          return 'Điểm uy tín tối thiểu phải nằm trong khoảng 0 - 200.';
        }
        return null;
      case 'cancel_en_route_penalty_points':
      case 'adoption_overdue_penalty_points':
        if (parsed >= 0 || parsed < -200) {
          return 'Mức phạt điểm phải là số âm (từ -1 đến -200).';
        }
        return null;
      default:
        return null;
    }
  }

  void _showEditSettingDialog(SystemSettingModel setting) {
    final isBooleanSetting = setting.key == 'demo_mode_enabled';
    bool boolVal = setting.value.trim().toLowerCase() == 'true';
    final valCtrl = TextEditingController(text: setting.value);
    final reasonCtrl = TextEditingController(text: 'Điều chỉnh chính sách bảo mật vận hành');
    final unit = _settingUnit(setting.key);
    final presets = _settingPresets(setting.key);
    String? errorText;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final theme = Theme.of(ctx);
          return AlertDialog(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _settingLabel(setting.key),
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 2),
                Text(
                  setting.key,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    setting.description,
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (isBooleanSetting)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        boolVal ? 'ĐANG BẬT Demo (1 tuần = 2 phút)' : 'ĐANG TẮT Demo (1 tuần = 7 ngày thực tế)',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                      ),
                      subtitle: const Text(
                        'Thay đổi áp dụng trực tiếp cho Server RPC & bộ đếm User App không cần build lại.',
                        style: TextStyle(fontSize: 11),
                      ),
                      value: boolVal,
                      onChanged: (v) {
                        setDialogState(() {
                          boolVal = v;
                          valCtrl.text = v ? 'true' : 'false';
                        });
                      },
                    )
                  else ...[
                    TextField(
                      controller: valCtrl,
                      keyboardType: const TextInputType.numberWithOptions(signed: true),
                      onChanged: (_) {
                        if (errorText != null) {
                          setDialogState(() => errorText = null);
                        }
                      },
                      decoration: InputDecoration(
                        labelText: unit.isEmpty ? 'Giá trị mới *' : 'Giá trị mới ($unit) *',
                        suffixText: unit.isEmpty ? null : unit,
                        errorText: errorText,
                      ),
                    ),
                    if (presets.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: presets.map((preset) {
                          final isPicked = valCtrl.text.trim() == preset;
                          return ChoiceChip(
                            label: Text(
                              unit.isEmpty ? preset : '$preset $unit',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                            selected: isPicked,
                            visualDensity: VisualDensity.compact,
                            onSelected: (_) {
                              setDialogState(() {
                                valCtrl.text = preset;
                                errorText = null;
                              });
                            },
                          );
                        }).toList(),
                      ),
                    ],
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    controller: reasonCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(labelText: 'Lý do thay đổi (Lưu vào Audit Log) *'),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
              ElevatedButton(
                onPressed: () {
                  final newValue = isBooleanSetting ? (boolVal ? 'true' : 'false') : valCtrl.text.trim();
                  if (newValue.isEmpty || reasonCtrl.text.trim().isEmpty) return;
                  final validationError = _validateSettingValue(setting.key, newValue);
                  if (validationError != null) {
                    setDialogState(() => errorText = validationError);
                    return;
                  }
                  context.read<AdminBloc>().add(
                        AdminUpdateSystemSettingEvent(
                          key: setting.key,
                          value: newValue,
                          reason: reasonCtrl.text.trim(),
                        ),
                      );
                  Navigator.pop(ctx);
                },
                child: const Text('Lưu & Ghi Log'),
              ),
            ],
          );
        },
      ),
    ).whenComplete(() => disposeControllersAfterDialog([valCtrl, reasonCtrl]));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final borderColor = isDark ? Colors.white12 : Colors.grey.shade200;
    final mutedColor = isDark ? Colors.white70 : Colors.grey.shade700;

    return BlocBuilder<AdminBloc, AdminState>(
      builder: (context, state) {
        return RefreshIndicator(
          onRefresh: () async {
            context.read<AdminBloc>().add(LoadAdminDashboard());
            await Future.delayed(const Duration(milliseconds: 350));
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
            // 1. PHÁT THÔNG BÁO TOÀN HỆ THỐNG (BROADCAST)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: theme.cardColor,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: isDark ? Colors.white12 : Colors.blue.shade100),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.campaign_rounded, color: Color(0xFFF43F5E)),
                      SizedBox(width: 8),
                      Text(
                        'Phát Thông báo Toàn Hệ thống (Realtime Broadcast)',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: _broadcastTargetRole,
                    decoration: const InputDecoration(labelText: 'Đối tượng nhận thông báo'),
                    items: const [
                      DropdownMenuItem(value: 'ALL', child: Text('🌐 Toàn bộ người dùng (ALL)')),
                      DropdownMenuItem(value: 'rescuer', child: Text('🛡️ Chỉ Hiệp sĩ cứu hộ (rescuer)')),
                      DropdownMenuItem(value: 'reporter', child: Text('📢 Chỉ Người báo cáo (reporter)')),
                      DropdownMenuItem(value: 'admin', child: Text('⚙️ Chỉ Quản trị viên (admin)')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _broadcastTargetRole = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _broadcastTitleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Tiêu đề thông báo *',
                      hintText: 'VD: Cảnh báo mưa lớn khu vực TP.HCM — tăng cường hỗ trợ SOS!',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _broadcastBodyCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Nội dung chi tiết *',
                      hintText: 'Nhập nội dung thông báo sẽ đẩy tức thì về mục chuông trên App User...',
                    ),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: state.isSubmittingAction ? null : _sendBroadcast,
                    icon: const Icon(Icons.send_rounded, size: 18),
                    label: const Text('Phát thông báo ngay & Ghi Audit Log'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 2. QUẢN LÝ MÃ MỜI QUẢN TRỊ VIÊN (ADMIN INVITE CODES)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: theme.cardColor,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: borderColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Row(
                          children: [
                            Icon(Icons.vpn_key_rounded, color: Colors.indigo),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Mã mời Đăng ký Admin (admin_invite_codes)',
                                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                      ),
                      ElevatedButton.icon(
                        onPressed: _showCreateInviteCodeDialog,
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('Tạo mã', style: TextStyle(fontSize: 12)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.indigo,
                          minimumSize: const Size(0, 36),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (state.inviteCodes.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'Chưa có mã mời Quản trị viên nào trên máy chủ. Nhấn "Tạo mã" để khởi tạo.',
                        style: TextStyle(color: Colors.grey, fontSize: 12),
                      ),
                    )
                  else
                    ...state.inviteCodes.map((inv) {
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: inv.isUsable
                              ? (isDark ? Colors.green.withValues(alpha: 0.14) : Colors.green.shade50)
                              : (isDark ? Colors.white.withValues(alpha: 0.05) : Colors.grey.shade100),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: inv.isUsable
                                ? (isDark ? Colors.green.shade400.withValues(alpha: 0.4) : Colors.green.shade200)
                                : borderColor,
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        inv.code,
                                        style: const TextStyle(
                                          fontFamily: 'monospace',
                                          fontWeight: FontWeight.w900,
                                          fontSize: 14,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: inv.isUsable ? Colors.green : Colors.grey,
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          inv.isUsable ? 'CÒN HIỆU LỰC' : 'ĐÃ KHÓA / HẾT',
                                          style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Đã dùng: ${inv.currentUses}/${inv.maxUses} lượt'
                                    '${inv.note != null && inv.note!.isNotEmpty ? ' • ${inv.note}' : ''}',
                                    style: TextStyle(fontSize: 11, color: mutedColor),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Sao chép mã',
                              icon: const Icon(Icons.copy, size: 18),
                              onPressed: () {
                                Clipboard.setData(ClipboardData(text: inv.code));
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('Đã sao chép mã: ${inv.code}')),
                                );
                              },
                            ),
                            if (inv.isActive)
                              IconButton(
                                tooltip: 'Thu hồi mã mời',
                                icon: const Icon(Icons.block, color: Colors.red, size: 18),
                                onPressed: () => context.read<AdminBloc>().add(AdminRevokeInviteCodeEvent(inv.id)),
                              ),
                          ],
                        ),
                      );
                    }),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 3. CẤU HÌNH THAM SỐ BẢO MẬT ĐỘNG (SYSTEM SETTINGS)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: theme.cardColor,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: borderColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.tune_rounded, color: Colors.deepOrange),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Tham số Chính sách Bảo mật Động (system_settings)',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Mọi quy định hiển thị trên App User và hàm kiểm tra bảo mật phía máy chủ (bán kính hiện trường, hủy giữa đường, trễ hạn nhận nuôi) đều tự động cập nhật theo các tham số này.',
                    style: TextStyle(fontSize: 11, color: mutedColor),
                  ),
                  const SizedBox(height: 10),
                  ..._mergedSettings(state.systemSettings).map((st) {
                    final unit = _settingUnit(st.key);
                    final displayVal = st.key == 'demo_mode_enabled'
                        ? (st.value.trim().toLowerCase() == 'true' ? 'BẬT' : 'TẮT')
                        : (unit.isEmpty ? st.value : '${st.value} $unit');
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                      title: Text(
                        _settingLabel(st.key),
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            st.key,
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 10.5,
                              color: mutedColor,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(st.description, style: const TextStyle(fontSize: 11)),
                        ],
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? Colors.deepOrange.withValues(alpha: 0.18)
                                  : Colors.deepOrange.shade50,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: isDark ? Colors.deepOrange.shade400 : Colors.deepOrange.shade200,
                              ),
                            ),
                            child: Text(
                              displayVal,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.deepOrange.shade200 : Colors.deepOrange.shade800,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Chỉnh sửa tham số',
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            onPressed: () => _showEditSettingDialog(st),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
            const SizedBox(height: 30),
          ],
          ),
        );
      },
    );
  }
}
