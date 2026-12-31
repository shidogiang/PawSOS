import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:paw_sos/core/utils/external_launcher.dart';
import 'package:paw_sos/core/widgets/app_map_tile_layer.dart';
import 'package:paw_sos/features/report/data/models/animal_report_model.dart';
import '../../data/datasources/admin_remote_data_source.dart';
import '../../data/models/admin_models.dart';
import '../bloc/admin_bloc.dart';
import '../bloc/admin_event.dart';
import '../bloc/admin_state.dart';
import '../widgets/admin_filter_chip.dart';
import 'admin_users_penalties_tab.dart';

class AdminSosMonitorTab extends StatefulWidget {
  const AdminSosMonitorTab({super.key});

  @override
  State<AdminSosMonitorTab> createState() => _AdminSosMonitorTabState();
}

class _AdminSosMonitorTabState extends State<AdminSosMonitorTab> {
  bool _showOverviewMap = false;

  static const List<Map<String, String>> _statusOptions = [
    {'value': 'ALL', 'label': 'Tất cả'},
    {'value': 'OPEN', 'label': 'Đang mở (OPEN)'},
    {'value': 'IN_PROGRESS', 'label': 'Đang cứu (IN_PROGRESS)'},
    {'value': 'PENDING_REVIEW', 'label': 'Chờ duyệt (PENDING_REVIEW)'},
    {'value': 'RESOLVED', 'label': 'Đã xong (RESOLVED)'},
    {'value': 'FAKE_REPORT', 'label': 'Báo giả (FAKE_REPORT)'},
    {'value': 'CANCELLED', 'label': 'Đã hủy (CANCELLED)'},
    {'value': 'LOST', 'label': 'Mất dấu (LOST)'},
  ];

  void _promptUnlockExactLocation(BuildContext context, AnimalReportModel report) {
    final reasonCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.lock_open_rounded, color: Colors.deepOrange),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Mở khóa Két sắt Tọa độ Thật',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.amber.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.amber.shade200),
              ),
              child: const Text(
                '⚠️ Yêu cầu Kiểm toán (RPC admin_get_exact_location): Thao tác này sẽ được ghi bất biến vào bảng admin_audit_logs. Vui lòng nhập lý do tối thiểu 5 ký tự.',
                style: TextStyle(fontSize: 12, color: Colors.black87),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Lý do mở khóa tọa độ thật *',
                hintText: 'VD: Xác minh khiếu nại sai lệch vị trí GPS...',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton.icon(
            onPressed: () {
              final reason = reasonCtrl.text.trim();
              if (reason.length < 5) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Lý do phải có tối thiểu 5 ký tự theo quy định Audit!'),
                    backgroundColor: Colors.red,
                  ),
                );
                return;
              }
              context.read<AdminBloc>().add(
                    UnlockExactLocationEvent(reportId: report.id, reason: reason),
                  );
              Navigator.pop(ctx);
            },
            icon: const Icon(Icons.key, size: 18),
            label: const Text('Mở khóa & Ghi Log'),
          ),
        ],
      ),
    );
  }

  void _showTacticalMapDialog(
    BuildContext context,
    AnimalReportModel report,
    ExactLocationResult? exactLoc,
  ) {
    final noisePoint = LatLng(report.noiseLat ?? 10.762622, report.noiseLng ?? 106.660172);
    final exactPoint = exactLoc != null ? LatLng(exactLoc.exactLat, exactLoc.exactLng) : null;

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: SizedBox(
          height: 460,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'Bản đồ Giám sát SOS: ${report.animalType}',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: FlutterMap(
                  options: MapOptions(
                    initialCenter: exactPoint ?? noisePoint,
                    initialZoom: 15.5,
                  ),
                  children: [
                    AppMapTileLayer.build(isAdmin: true),
                    CircleLayer(
                      circles: [
                        CircleMarker(
                          point: noisePoint,
                          radius: 500,
                          useRadiusInMeter: true,
                          color: Colors.blue.withValues(alpha: 0.15),
                          borderColor: Colors.blue,
                          borderStrokeWidth: 2,
                        ),
                      ],
                    ),
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: noisePoint,
                          width: 80,
                          height: 55,
                          child: Column(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.blue.shade700,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text(
                                  'Tâm nhiễu',
                                  style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold),
                                ),
                              ),
                              const Icon(Icons.radar, color: Colors.blue, size: 28),
                            ],
                          ),
                        ),
                        if (exactPoint != null)
                          Marker(
                            point: exactPoint,
                            width: 90,
                            height: 60,
                            child: Column(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.red.shade700,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: const Text(
                                    'TỌA ĐỘ THẬT',
                                    style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold),
                                  ),
                                ),
                                const Icon(Icons.location_on, color: Colors.red, size: 34),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      exactPoint != null
                          ? 'Tọa độ thật: ${exactPoint.latitude.toStringAsFixed(6)}, ${exactPoint.longitude.toStringAsFixed(6)}'
                          : 'Đang hiển thị vùng nhiễu 500m (Chưa mở khóa két sắt)',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ElevatedButton.icon(
                          onPressed: () {
                            final target = exactPoint ?? noisePoint;
                            ExternalLauncher.openGoogleMapsDirectionsWithFeedback(
                              context,
                              destLat: target.latitude,
                              destLng: target.longitude,
                              originLat: report.rescuerStartLat,
                              originLng: report.rescuerStartLng,
                            );
                          },
                          icon: const Icon(Icons.directions, size: 16),
                          label: Text(
                            exactPoint != null ? 'Lộ tuyến (Tọa độ thật)' : 'Lộ tuyến (Vùng 500m)',
                            style: const TextStyle(fontSize: 12),
                          ),
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(0, 36),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: () async {
                            final target = exactPoint ?? noisePoint;
                            final ok = await ExternalLauncher.openGoogleMapsLocation(
                              target.latitude,
                              target.longitude,
                            );
                            if (!ok && context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Không thể mở Google Maps trên thiết bị này.'),
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.open_in_new, size: 15),
                          label: const Text('Xem ghim', style: TextStyle(fontSize: 12)),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 36),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showReportAuditSheet(BuildContext context, AnimalReportModel report) {
    final dataSource = AdminRemoteDataSourceImpl(Supabase.instance.client);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => DefaultTabController(
        length: 2,
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          maxChildSize: 0.9,
          builder: (_, scrollController) => Column(
            children: [
              const SizedBox(height: 12),
              Text(
                'Hồ sơ Ca #${report.id.substring(0, 8)} • ${report.animalType}',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const TabBar(
                labelColor: Color(0xFFF43F5E),
                unselectedLabelColor: Colors.grey,
                tabs: [
                  Tab(icon: Icon(Icons.history), text: 'Lịch sử Trạng thái'),
                  Tab(icon: Icon(Icons.forum_outlined), text: 'Giám sát Chat Cứu hộ'),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    FutureBuilder<List<Map<String, dynamic>>>(
                      future: dataSource.getReportHistory(report.id),
                      builder: (context, snapshot) {
                        if (snapshot.connectionState == ConnectionState.waiting) {
                          return const Center(child: CircularProgressIndicator());
                        }
                        final items = snapshot.data ?? [];
                        if (items.isEmpty) {
                          return const Center(
                            child: Text('Chưa có lịch sử chuyển trạng thái.', style: TextStyle(color: Colors.grey)),
                          );
                        }
                        return ListView.separated(
                          controller: scrollController,
                          padding: const EdgeInsets.all(16),
                          itemCount: items.length,
                          separatorBuilder: (_, _) => const Divider(),
                          itemBuilder: (_, idx) {
                            final h = items[idx];
                            final changer = h['changer'] is Map ? h['changer']['full_name'] : 'Hệ thống';
                            return ListTile(
                              leading: const Icon(Icons.swap_horiz, color: Colors.blue),
                              title: Text(
                                '${h['old_status'] ?? 'START'} → ${h['new_status']}',
                                style: const TextStyle(fontWeight: FontWeight.bold),
                              ),
                              subtitle: Text(
                                'Bởi: $changer\nLý do: ${h['change_reason'] ?? ''}\nLúc: ${h['created_at'] ?? ''}',
                              ),
                            );
                          },
                        );
                      },
                    ),
                    FutureBuilder<List<Map<String, dynamic>>>(
                      future: dataSource.getReportChats(report.id),
                      builder: (context, snapshot) {
                        if (snapshot.connectionState == ConnectionState.waiting) {
                          return const Center(child: CircularProgressIndicator());
                        }
                        final chats = snapshot.data ?? [];
                        if (chats.isEmpty) {
                          return const Center(
                            child: Text('Không có tin nhắn trao đổi trong ca này.', style: TextStyle(color: Colors.grey)),
                          );
                        }
                        return ListView.builder(
                          padding: const EdgeInsets.all(16),
                          itemCount: chats.length,
                          itemBuilder: (_, idx) {
                            final c = chats[idx];
                            final senderId = c['sender_id']?.toString() ?? '';
                            final isReporter = senderId == report.reporterId;
                            return Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: isReporter ? Colors.blue.shade50 : Colors.green.shade50,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isReporter ? '👤 Người báo cáo ($senderId)' : '🦸 Hiệp sĩ / Khác ($senderId)',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: isReporter ? Colors.blue.shade800 : Colors.green.shade800,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(c['message']?.toString() ?? ''),
                                  const SizedBox(height: 2),
                                  Text(
                                    c['created_at']?.toString() ?? '',
                                    style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
                                  ),
                                ],
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _promptChangeReportStatus(BuildContext context, AnimalReportModel report) {
    String selectedStatus = report.status;
    final noteCtrl = TextEditingController();
    final statuses = ['OPEN', 'IN_PROGRESS', 'PENDING_REVIEW', 'RESOLVED', 'FAKE_REPORT', 'CANCELLED', 'LOST'];

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Cập nhật Trạng thái SOS (Admin)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: statuses.contains(selectedStatus) ? selectedStatus : 'OPEN',
                items: statuses
                    .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                    .toList(),
                onChanged: (val) {
                  if (val != null) setModalState(() => selectedStatus = val);
                },
                decoration: const InputDecoration(labelText: 'Trạng thái mới'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Ghi chú quản trị (Lưu vào lịch sử)',
                  hintText: 'VD: Đánh dấu báo cáo giả sau khi xác minh...',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
            ElevatedButton(
              onPressed: () {
                context.read<AdminBloc>().add(
                      AdminUpdateReportStatusEvent(
                        reportId: report.id,
                        newStatus: selectedStatus,
                        adminNote: noteCtrl.text,
                      ),
                    );
                Navigator.pop(ctx);
              },
              child: const Text('Lưu trạng thái'),
            ),
          ],
        ),
      ),
    );
  }

  void _promptDeleteReport(BuildContext context, AnimalReportModel report) {
    final reasonCtrl = TextEditingController(text: 'Báo cáo spam / giả mạo đã xác minh');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.delete_forever, color: Colors.red),
            SizedBox(width: 8),
            Expanded(child: Text('Xóa ca SOS Spam / Vi phạm', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Hành động này sẽ xóa vĩnh viễn ca SOS và lưu bản sao lý do vào bảng kiểm toán bất biến admin_audit_logs.',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Lý do xóa ca SOS (Bắt buộc) *'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () {
              if (reasonCtrl.text.trim().length < 5) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Nhập lý do tối thiểu 5 ký tự để ghi Audit Log!'), backgroundColor: Colors.red),
                );
                return;
              }
              context.read<AdminBloc>().add(
                    AdminDeleteReportEvent(reportId: report.id, reason: reasonCtrl.text.trim()),
                  );
              Navigator.pop(ctx);
            },
            child: const Text('Xác nhận Xóa & Ghi Log'),
          ),
        ],
      ),
    );
  }

  Widget _buildOverviewCommandMap(BuildContext context, AdminState state) {
    final validReports = state.reports.where((r) => r.noiseLat != null && r.noiseLng != null).toList();
    final initialCenter = validReports.isNotEmpty
        ? LatLng(validReports.first.noiseLat!, validReports.first.noiseLng!)
        : const LatLng(10.7769, 106.7009);

    return Stack(
      children: [
        FlutterMap(
          options: MapOptions(initialCenter: initialCenter, initialZoom: 13.0),
          children: [
            AppMapTileLayer.build(isAdmin: true),
            CircleLayer(
              circles: validReports.map((r) {
                Color color = Colors.orange;
                if (r.status == 'OPEN') color = Colors.red;
                if (r.status == 'IN_PROGRESS') color = Colors.blue;
                if (r.status == 'RESOLVED') color = Colors.green;
                if (r.status == 'FAKE_REPORT') color = Colors.grey;
                return CircleMarker(
                  point: LatLng(r.noiseLat!, r.noiseLng!),
                  radius: 500,
                  useRadiusInMeter: true,
                  color: color.withValues(alpha: 0.18),
                  borderColor: color,
                  borderStrokeWidth: 1.5,
                );
              }).toList(),
            ),
            MarkerLayer(
              markers: validReports.map((r) {
                final unlocked = state.unlockedLocations[r.id];
                final point = unlocked != null
                    ? LatLng(unlocked.exactLat, unlocked.exactLng)
                    : LatLng(r.noiseLat!, r.noiseLng!);
                Color pinColor = Colors.orange;
                if (r.status == 'OPEN') pinColor = Colors.red;
                if (r.status == 'IN_PROGRESS') pinColor = Colors.blue;
                if (r.status == 'RESOLVED') pinColor = Colors.green;
                return Marker(
                  point: point,
                  width: 84,
                  height: 54,
                  child: GestureDetector(
                    onTap: () => _showTacticalMapDialog(context, r, unlocked),
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                          decoration: BoxDecoration(
                            color: pinColor,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            '${r.animalType} (${r.status})',
                            style: const TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.bold),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Icon(
                          unlocked != null ? Icons.gps_fixed : Icons.location_on,
                          color: pinColor,
                          size: 26,
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
        Positioned(
          top: 12,
          left: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor.withValues(alpha: 0.95),
                borderRadius: BorderRadius.circular(12),
                boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 8)],
              ),
              child: Text(
                'Bản đồ Chỉ huy: ${validReports.length} ca SOS (Đỏ: OPEN • Xanh: IN_PROGRESS • Lá: RESOLVED)',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
        ),
      ],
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
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: _statusOptions.map((opt) {
                          final val = opt['value']!;
                          final isSelected = state.reportStatusFilter == val;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: AdminFilterChip(
                              label: opt['label']!,
                              selected: isSelected,
                              selectedColor: const Color(0xFFF43F5E),
                              onSelected: (_) {
                                context.read<AdminBloc>().add(LoadAdminDashboard(reportStatusFilter: val));
                              },
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: () => setState(() => _showOverviewMap = !_showOverviewMap),
                    icon: Icon(_showOverviewMap ? Icons.list : Icons.map_outlined, size: 16),
                    label: Text(_showOverviewMap ? 'Danh sách' : 'Bản đồ tổng', style: const TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _showOverviewMap
                  ? _buildOverviewCommandMap(context, state)
                  : RefreshIndicator(
                      onRefresh: () async {
                        context.read<AdminBloc>().add(
                              LoadAdminDashboard(reportStatusFilter: state.reportStatusFilter),
                            );
                        await Future.delayed(const Duration(milliseconds: 350));
                      },
                      child: state.reports.isEmpty
                          ? ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              children: const [
                                SizedBox(height: 160),
                                Center(
                                  child: Text(
                                    'Không có báo cáo SOS nào trong bộ lọc này.',
                                    style: TextStyle(color: Colors.grey),
                                  ),
                                ),
                              ],
                            )
                          : ListView.builder(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.all(16),
                              itemCount: state.reports.length,
                              itemBuilder: (context, index) {
                                final r = state.reports[index];
                                final unlocked = state.unlockedLocations[r.id];
                                return _buildReportAdminCard(context, r, unlocked);
                              },
                            ),
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildReportAdminCard(
    BuildContext context,
    AnimalReportModel report,
    ExactLocationResult? unlocked,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    Color badgeColor = Colors.orange;
    if (report.status == 'RESOLVED') badgeColor = Colors.green;
    if (report.status == 'IN_PROGRESS') badgeColor = Colors.blue;
    if (report.status == 'FAKE_REPORT' || report.status == 'CANCELLED') badgeColor = Colors.red;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GestureDetector(
                onTap: () => showAdminImagePreviewDialog(context, report.imageUrl, 'Ảnh hiện trường: ${report.animalType}'),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.network(
                    report.imageUrl,
                    width: 72,
                    height: 72,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Container(
                      width: 72,
                      height: 72,
                      color: Colors.grey.shade200,
                      child: const Icon(Icons.pets, color: Colors.grey),
                    ),
                  ),
                ),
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
                            '${report.animalType} • #${report.id.substring(0, 8)}',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: badgeColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            report.status,
                            style: TextStyle(color: badgeColor, fontSize: 10, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      report.description.isEmpty ? 'Không có ghi chú' : report.description,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: theme.colorScheme.onSurface),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Tọa độ nhiễu: (${report.noiseLat?.toStringAsFixed(5) ?? '--'}, ${report.noiseLng?.toStringAsFixed(5) ?? '--'}) • ${report.timeAgo}',
                      style: TextStyle(fontSize: 11, color: isDark ? Colors.white60 : Colors.grey.shade600),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (unlocked != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: isDark ? Colors.red.withValues(alpha: 0.16) : Colors.red.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: isDark ? Colors.red.shade400 : Colors.red.shade200),
              ),
              child: Row(
                children: [
                  const Icon(Icons.gps_fixed, color: Colors.red, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Tọa độ thật đã mở khóa: ${unlocked.exactLat.toStringAsFixed(6)}, ${unlocked.exactLng.toStringAsFixed(6)}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.red.shade200 : Colors.red.shade800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => _promptUnlockExactLocation(context, report),
                icon: const Icon(Icons.key, size: 15, color: Colors.deepOrange),
                label: Text(
                  unlocked == null ? 'Mở Két sắt GPS' : 'Mở lại GPS',
                  style: const TextStyle(fontSize: 12, color: Colors.deepOrange),
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => _showTacticalMapDialog(context, report, unlocked),
                icon: const Icon(Icons.map_outlined, size: 15),
                label: const Text('Bản đồ', style: TextStyle(fontSize: 12)),
              ),
              if (unlocked != null)
                OutlinedButton.icon(
                  onPressed: () {
                    ExternalLauncher.openGoogleMapsDirectionsWithFeedback(
                      context,
                      destLat: unlocked.exactLat,
                      destLng: unlocked.exactLng,
                      originLat: report.rescuerStartLat,
                      originLng: report.rescuerStartLng,
                    );
                  },
                  icon: const Icon(Icons.directions, size: 15, color: Colors.blue),
                  label: const Text('Lộ tuyến Maps', style: TextStyle(fontSize: 12, color: Colors.blue)),
                ),
              OutlinedButton.icon(
                onPressed: () => _showReportAuditSheet(context, report),
                icon: const Icon(Icons.forum_outlined, size: 15),
                label: const Text('Chat & Lịch sử', style: TextStyle(fontSize: 12)),
              ),
              OutlinedButton.icon(
                onPressed: () => _promptChangeReportStatus(context, report),
                icon: const Icon(Icons.edit_note, size: 16),
                label: const Text('Đổi trạng thái', style: TextStyle(fontSize: 12)),
              ),
              if (report.reporterId.isNotEmpty)
                OutlinedButton.icon(
                  onPressed: () => showApplyPenaltyDialog(
                    context,
                    userId: report.reporterId,
                    userName: 'Người báo cáo (${report.reporterId.substring(0, 6)})',
                    relatedReportId: report.id,
                  ),
                  icon: const Icon(Icons.gavel, size: 15, color: Colors.red),
                  label: const Text('Chế tài Reporter', style: TextStyle(fontSize: 12, color: Colors.red)),
                ),
              OutlinedButton.icon(
                onPressed: () => _promptDeleteReport(context, report),
                icon: const Icon(Icons.delete_outline, size: 15, color: Colors.red),
                label: const Text('Xóa Spam (Audit)', style: TextStyle(fontSize: 12, color: Colors.red)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class AdminDisputesAndAdoptionTab extends StatelessWidget {
  const AdminDisputesAndAdoptionTab({super.key});

  void _promptResolveDispute(BuildContext context, ReportDisputeAdminModel dispute, String decision) {
    final noteCtrl = TextEditingController();
    final isViolation = decision == 'CONFIRMED_VIOLATION';
    bool markReportFake = isViolation && (dispute.disputeType == 'FAKE_SOS' || dispute.disputeType == 'GPS_MISMATCH');

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text(
            isViolation ? 'Xác nhận Vi phạm Khiếu nại' : 'Bác bỏ Khiếu nại',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: noteCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Kết luận xử lý của Admin (resolution_note) *',
                  hintText: 'Nhập kết luận xác minh thực tế...',
                ),
              ),
              if (isViolation) ...[
                const SizedBox(height: 10),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: markReportFake,
                  onChanged: (v) => setModalState(() => markReportFake = v ?? false),
                  title: const Text(
                    'Đồng thời đánh dấu ca SOS là FAKE_REPORT',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: isViolation ? Colors.red : Colors.blueGrey,
              ),
              onPressed: () {
                if (noteCtrl.text.trim().isEmpty) return;
                context.read<AdminBloc>().add(
                      ResolveDisputeEvent(
                        disputeId: dispute.id,
                        decision: decision,
                        resolutionNote: noteCtrl.text.trim(),
                        markReportFake: markReportFake,
                      ),
                    );
                Navigator.pop(ctx);
              },
              child: Text(isViolation ? 'Xác nhận Vi phạm' : 'Bác bỏ'),
            ),
          ],
        ),
      ),
    );
  }

  void _promptVerifyAdoption(BuildContext context, AdoptionAdminModel adoption, bool isApproved) {
    final noteCtrl = TextEditingController(
      text: isApproved ? 'Đã kiểm tra đủ ảnh 4 tuần, thú cưng khỏe mạnh.' : 'Không nộp đủ ảnh hậu kiểm đúng hạn.',
    );

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          isApproved ? 'Xác nhận Hoàn tất Hậu kiểm 4 Tuần' : 'Đánh dấu Hậu kiểm Không Đạt (FAILED)',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        content: TextField(
          controller: noteCtrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Nhận xét hậu kiểm của Admin (admin_note) *',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: isApproved ? Colors.green : Colors.red,
            ),
            onPressed: () {
              context.read<AdminBloc>().add(
                    VerifyAdoptionEvent(
                      trackingId: adoption.id,
                      isApproved: isApproved,
                      adminNote: noteCtrl.text.trim(),
                    ),
                  );
              Navigator.pop(ctx);
            },
            child: Text(isApproved ? 'Duyệt Hậu kiểm' : 'Đánh dấu FAILED'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: BlocBuilder<AdminBloc, AdminState>(
        builder: (context, state) {
          return Column(
            children: [
              Container(
                color: Theme.of(context).cardColor,
                child: TabBar(
                  labelColor: const Color(0xFFF43F5E),
                  unselectedLabelColor: Colors.grey,
                  indicatorColor: const Color(0xFFF43F5E),
                  tabs: [
                    Tab(text: 'Khiếu nại / Tố cáo (${state.disputes.length})'),
                    Tab(text: 'Hậu kiểm Nhận nuôi (${state.adoptions.length})'),
                  ],
                ),
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    _buildDisputesView(context, state),
                    _buildAdoptionsView(context, state),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildDisputesView(BuildContext context, AdminState state) {
    return RefreshIndicator(
      onRefresh: () async {
        context.read<AdminBloc>().add( LoadAdminDashboard());
        await Future.delayed(const Duration(milliseconds: 350));
      },
      child: state.disputes.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [
                SizedBox(height: 160),
                Center(
                  child: Text(
                    'Hiện không có khiếu nại / tố cáo nào.',
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
              ],
            )
          : ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              itemCount: state.disputes.length,
              itemBuilder: (context, index) {
        final theme = Theme.of(context);
        final isDark = theme.brightness == Brightness.dark;
        final d = state.disputes[index];
        final isPending = d.status == 'PENDING';
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: theme.cardColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isPending ? Colors.orange.shade300 : (isDark ? Colors.white12 : Colors.grey.shade200),
              width: isPending ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: isDark ? Colors.red.withValues(alpha: 0.18) : Colors.red.shade50,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      d.disputeType,
                      style: TextStyle(
                        color: isDark ? Colors.red.shade200 : Colors.red.shade700,
                        fontWeight: FontWeight.bold,
                        fontSize: 11,
                      ),
                    ),
                  ),
                  Text(
                    d.status,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: isPending ? Colors.orange.shade600 : Colors.green.shade600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Ca SOS: ${d.reportAnimalType} (#${d.reportId.length >= 8 ? d.reportId.substring(0, 8) : d.reportId})',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: theme.colorScheme.onSurface),
              ),
              const SizedBox(height: 4),
              Text(
                'Người báo cáo vi phạm: ${d.flaggedByName} • Người bị tố cáo: ${d.accusedUserName}',
                style: TextStyle(fontSize: 12, color: isDark ? Colors.white70 : Colors.grey.shade700),
              ),
              const SizedBox(height: 6),
              Text('Bằng chứng: ${d.evidenceDescription}', style: const TextStyle(fontSize: 13)),
              if (d.evidenceImageUrl != null && d.evidenceImageUrl!.isNotEmpty) ...[
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () => showAdminImagePreviewDialog(context, d.evidenceImageUrl!, 'Ảnh bằng chứng khiếu nại'),
                  icon: const Icon(Icons.image, size: 16),
                  label: const Text('Xem ảnh bằng chứng'),
                ),
              ],
              if (d.resolutionNote != null && d.resolutionNote!.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  'Kết luận Admin: ${d.resolutionNote}',
                  style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: Colors.blueGrey),
                ),
              ],
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (isPending) ...[
                    ElevatedButton.icon(
                      onPressed: () => _promptResolveDispute(context, d, 'CONFIRMED_VIOLATION'),
                      icon: const Icon(Icons.report_gmailerrorred, size: 16),
                      label: const Text('Xác nhận Vi phạm', style: TextStyle(fontSize: 12)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _promptResolveDispute(context, d, 'DISMISSED'),
                      icon: const Icon(Icons.close, size: 16),
                      label: const Text('Bác bỏ', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                  if (d.accusedUserId != null && d.accusedUserId!.isNotEmpty)
                    OutlinedButton.icon(
                      onPressed: () => showApplyPenaltyDialog(
                        context,
                        userId: d.accusedUserId!,
                        userName: d.accusedUserName,
                        relatedReportId: d.reportId,
                      ),
                      icon: const Icon(Icons.gavel, size: 16, color: Colors.deepOrange),
                      label: const Text('Phạt người bị tố cáo', style: TextStyle(fontSize: 12, color: Colors.deepOrange)),
                    ),
                ],
              ),
            ],
          ),
        );
      },
            ),
    );
  }

  Widget _buildAdoptionsView(BuildContext context, AdminState state) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      children: [
        Container(
          width: double.infinity,
          color: isDark ? Colors.purple.withValues(alpha: 0.16) : Colors.purple.shade50,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Icon(Icons.auto_fix_high, color: isDark ? Colors.purple.shade200 : Colors.purple, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Quét quá hạn & tự động trừ -10 điểm/tuần (giờ Server)',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.purple.shade100 : Colors.purple,
                  ),
                ),
              ),
              ElevatedButton.icon(
                onPressed: state.isSubmittingAction
                    ? null
                    : () => context.read<AdminBloc>().add(TriggerOverdueAdoptionScanEvent()),
                icon: const Icon(Icons.radar, size: 15),
                label: const Text('Quét ngay', style: TextStyle(fontSize: 12)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.purple.shade600,
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async {
              context.read<AdminBloc>().add( LoadAdminDashboard());
              await Future.delayed(const Duration(milliseconds: 350));
            },
            child: state.adoptions.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: const [
                      SizedBox(height: 160),
                      Center(
                        child: Text(
                          'Chưa có hồ sơ theo dõi nhận nuôi nào.',
                          style: TextStyle(color: Colors.grey),
                        ),
                      ),
                    ],
                  )
                : ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    itemCount: state.adoptions.length,
                    itemBuilder: (context, index) {
                    final theme = Theme.of(context);
                    final a = state.adoptions[index];
                    final weekUrls = [a.week1Image, a.week2Image, a.week3Image, a.week4Image];

        return Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: theme.cardColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: a.verifiedByAdmin
                  ? Colors.green.shade400
                  : (isDark ? Colors.purple.shade300.withValues(alpha: 0.4) : Colors.purple.shade200),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      '${a.animalType} • Người nhận nuôi: ${a.adopterName}',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: a.verifiedByAdmin ? Colors.green.shade50 : Colors.purple.shade50,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      a.verifiedByAdmin ? 'ĐÃ HẬU KIỂM ✅' : a.trackingStatus,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: a.verifiedByAdmin ? Colors.green.shade700 : Colors.purple.shade700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'SĐT: ${a.adopterPhone} • Đã nộp: ${a.submittedWeeksCount}/4 tuần'
                '${a.missedWeeks.isNotEmpty ? ' • Trễ Tuần: ${a.missedWeeks.join(", ")} (-${a.overduePenaltyCount * 10}đ)' : ''}',
                style: TextStyle(
                  fontSize: 12,
                  color: a.missedWeeks.isNotEmpty ? Colors.red.shade700 : Colors.grey.shade600,
                  fontWeight: a.missedWeeks.isNotEmpty ? FontWeight.w600 : FontWeight.normal,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: List.generate(4, (wIdx) {
                  final img = weekUrls[wIdx];
                  final hasImg = img != null && img.isNotEmpty;
                  return Expanded(
                    child: GestureDetector(
                      onTap: hasImg
                          ? () => showAdminImagePreviewDialog(context, img, 'Ảnh Nhận nuôi Tuần ${wIdx + 1}')
                          : null,
                      child: Container(
                        height: 68,
                        margin: EdgeInsets.only(right: wIdx < 3 ? 8 : 0),
                        decoration: BoxDecoration(
                          color: hasImg ? Colors.green.shade50 : Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: hasImg ? Colors.green.shade400 : Colors.grey.shade300,
                          ),
                          image: hasImg
                              ? DecorationImage(image: NetworkImage(img), fit: BoxFit.cover)
                              : null,
                        ),
                        child: Stack(
                          children: [
                            Positioned(
                              bottom: 4,
                              left: 4,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                decoration: BoxDecoration(
                                  color: Colors.black54,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  'Tuần ${wIdx + 1}',
                                  style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ),
                            if (!hasImg)
                              const Center(
                                child: Icon(Icons.hourglass_empty, size: 18, color: Colors.grey),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ),
              if (a.adminNote != null && a.adminNote!.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'Ghi chú hậu kiểm: ${a.adminNote}',
                  style: TextStyle(fontSize: 12, color: Colors.green.shade800, fontStyle: FontStyle.italic),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => _promptVerifyAdoption(context, a, true),
                      icon: const Icon(Icons.verified, size: 16),
                      label: const Text('Xác nhận Hậu kiểm', style: TextStyle(fontSize: 12)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green.shade600,
                        minimumSize: const Size(0, 38),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _promptVerifyAdoption(context, a, false),
                      icon: const Icon(Icons.cancel_outlined, size: 16, color: Colors.red),
                      label: const Text('Không đạt (FAILED)', style: TextStyle(fontSize: 12, color: Colors.red)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    ),
          ),
        ),
      ],
    );
  }
}
