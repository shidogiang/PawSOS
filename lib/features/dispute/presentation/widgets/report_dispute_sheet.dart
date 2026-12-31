import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:paw_sos/core/utils/image_compress_helper.dart';
import '../../data/datasources/dispute_remote_data_source.dart';

const Map<String, String> kDisputeTypeLabels = {
  'FAKE_SOS': 'Báo cáo SOS giả / Spam',
  'GPS_MISMATCH': 'Sai lệch tọa độ GPS cố ý',
  'ABANDONED_MISSION': 'Hiệp sĩ bỏ ngang nhiệm vụ / Không tới',
  'ABUSE_SUSPECTED': 'Nghi ngờ ngược đãi / Lừa đảo nhận nuôi',
};

Future<bool> showReportDisputeSheet(
  BuildContext context, {
  required String reportId,
  required String reportTitle,
  String? accusedUserId,
  String? accusedLabel,
  String defaultDisputeType = 'FAKE_SOS',
}) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).cardColor,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => _ReportDisputeSheetBody(
      reportId: reportId,
      reportTitle: reportTitle,
      accusedUserId: accusedUserId,
      accusedLabel: accusedLabel,
      defaultDisputeType: defaultDisputeType,
    ),
  );
  return result == true;
}

class _ReportDisputeSheetBody extends StatefulWidget {
  final String reportId;
  final String reportTitle;
  final String? accusedUserId;
  final String? accusedLabel;
  final String defaultDisputeType;

  const _ReportDisputeSheetBody({
    required this.reportId,
    required this.reportTitle,
    this.accusedUserId,
    this.accusedLabel,
    required this.defaultDisputeType,
  });

  @override
  State<_ReportDisputeSheetBody> createState() => _ReportDisputeSheetBodyState();
}

class _ReportDisputeSheetBodyState extends State<_ReportDisputeSheetBody> {
  final TextEditingController _descCtrl = TextEditingController();
  final ImagePicker _picker = ImagePicker();

  late String _selectedType;
  File? _evidencePhoto;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _selectedType = kDisputeTypeLabels.containsKey(widget.defaultDisputeType)
        ? widget.defaultDisputeType
        : 'FAKE_SOS';
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(source: source, imageQuality: 95);
      if (picked != null) {
        final rawFile = File(picked.path);
        final compressed = await ImageCompressHelper.compressImage(rawFile);
        if (mounted) {
          setState(() => _evidencePhoto = compressed ?? rawFile);
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không thể mở Camera / Thư viện ảnh')),
        );
      }
    }
  }

  Future<void> _submit() async {
    final desc = _descCtrl.text.trim();
    if (desc.length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng mô tả chi tiết bằng chứng (tối thiểu 10 ký tự).'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final ds = DisputeRemoteDataSource(Supabase.instance.client);
      await ds.submitDispute(
        reportId: widget.reportId,
        accusedUserId: widget.accusedUserId,
        disputeType: _selectedType,
        evidenceDescription: desc,
        evidenceImageFile: _evidencePhoto,
      );
      if (mounted) {
        Navigator.pop(context, true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Đã gửi khiếu nại lên Trung tâm Quản trị (Admin Portal) thành công!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Lỗi gửi khiếu nại: ${e.toString().replaceAll('Exception: ', '')}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, bottomInset + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.dividerColor,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: isDark ? 0.2 : 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.flag_rounded, color: Colors.red),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Gửi Khiếu nại / Tố cáo Vi phạm',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        'Ca: ${widget.reportTitle} (#${widget.reportId.length >= 8 ? widget.reportId.substring(0, 8) : widget.reportId})'
                        '${widget.accusedLabel != null ? ' • Đối tượng: ${widget.accusedLabel}' : ''}',
                        style: TextStyle(fontSize: 12, color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text(
              'Loại vi phạm',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _selectedType,
              isExpanded: true,
              items: kDisputeTypeLabels.entries
                  .map((e) => DropdownMenuItem(
                        value: e.key,
                        child: Text(e.value, style: const TextStyle(fontSize: 13)),
                      ))
                  .toList(),
              onChanged: _isSubmitting
                  ? null
                  : (val) {
                      if (val != null) setState(() => _selectedType = val);
                    },
            ),
            const SizedBox(height: 14),
            const Text(
              'Mô tả bằng chứng chi tiết *',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _descCtrl,
              maxLines: 3,
              enabled: !_isSubmitting,
              decoration: const InputDecoration(
                hintText:
                    'VD: Đã tới đúng vị trí tọa độ thật nhưng không có động vật, gọi người báo cáo không liên lạc được...',
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Ảnh bằng chứng (Tùy chọn)',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                ),
                Row(
                  children: [
                    TextButton.icon(
                      onPressed: _isSubmitting ? null : () => _pickImage(ImageSource.camera),
                      icon: const Icon(Icons.camera_alt, size: 16),
                      label: const Text('Chụp ảnh', style: TextStyle(fontSize: 12)),
                    ),
                    TextButton.icon(
                      onPressed: _isSubmitting ? null : () => _pickImage(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library, size: 16),
                      label: const Text('Thư viện', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
              ],
            ),
            if (_evidencePhoto != null) ...[
              const SizedBox(height: 8),
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.file(
                      _evidencePhoto!,
                      height: 130,
                      width: double.infinity,
                      fit: BoxFit.cover,
                    ),
                  ),
                  Positioned(
                    top: 6,
                    right: 6,
                    child: CircleAvatar(
                      radius: 14,
                      backgroundColor: Colors.black54,
                      child: IconButton(
                        padding: EdgeInsets.zero,
                        icon: const Icon(Icons.close, size: 16, color: Colors.white),
                        onPressed: () => setState(() => _evidencePhoto = null),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: isDark ? 0.14 : 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.amber.withValues(alpha: isDark ? 0.4 : 0.45)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.security, size: 18, color: Colors.deepOrange),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Khiếu nại sẽ chuyển về Admin Portal để xác minh két sắt GPS, lịch sử chat và áp dụng chế tài nếu vi phạm.',
                      style: TextStyle(fontSize: 11, color: theme.colorScheme.onSurface),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _isSubmitting ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red.shade600,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                icon: _isSubmitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : const Icon(Icons.send_rounded),
                label: Text(
                  _isSubmitting ? 'Đang gửi khiếu nại...' : 'GỬI KHIẾU NẠI TỚI ADMIN',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

void showMyPenaltiesSheet(BuildContext context) {
  final ds = DisputeRemoteDataSource(Supabase.instance.client);
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.65,
      maxChildSize: 0.9,
      builder: (_, scrollCtrl) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Lịch sử Điểm Tín Nhiệm & Chế Tài',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            ),
            const Divider(),
            Expanded(
              child: FutureBuilder<List<UserPenaltyItem>>(
                future: ds.getMyPenalties(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return Center(
                      child: Text('Lỗi tải lịch sử: ${snapshot.error}', style: const TextStyle(color: Colors.red)),
                    );
                  }
                  final items = snapshot.data ?? [];
                  if (items.isEmpty) {
                    return const Center(
                      child: Text(
                        'Bạn chưa có ghi nhận chế tài hoặc biến động điểm nào.',
                        style: TextStyle(color: Colors.grey),
                      ),
                    );
                  }
                  return ListView.separated(
                    controller: scrollCtrl,
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, idx) {
                      final p = items[idx];
                      final isPositive = p.pointsDelta > 0 || p.actionType == 'RESTORE_ACCOUNT';
                      final isWarning = p.pointsDelta == 0;
                      final color = isPositive
                          ? Colors.green
                          : (isWarning ? Colors.orange : Colors.red);

                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(vertical: 8),
                        leading: CircleAvatar(
                          backgroundColor: color.withValues(alpha: 0.12),
                          child: Icon(
                            p.isAutoSystem ? Icons.smart_toy_outlined : Icons.gavel_rounded,
                            color: color,
                            size: 20,
                          ),
                        ),
                        title: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                '${p.isAutoSystem ? '[Tự động] ' : '[Admin] '}${p.actionType}',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                              ),
                            ),
                            Text(
                              '${p.pointsDelta > 0 ? '+${p.pointsDelta}' : p.pointsDelta} đ',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: color,
                              ),
                            ),
                          ],
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 4),
                            Text(p.reason, style: const TextStyle(fontSize: 12)),
                            const SizedBox(height: 2),
                            Text(
                              p.createdAt.toLocal().toString().substring(0, 16),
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
      ),
    ),
  );
}

void showMyDisputesSheet(BuildContext context) {
  final ds = DisputeRemoteDataSource(Supabase.instance.client);
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.65,
      maxChildSize: 0.9,
      builder: (_, scrollCtrl) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Khiếu nại Vi phạm Đã gửi',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            ),
            const Divider(),
            Expanded(
              child: FutureBuilder<List<UserDisputeItem>>(
                future: ds.getMySubmittedDisputes(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return Center(
                      child: Text('Lỗi tải khiếu nại: ${snapshot.error}', style: const TextStyle(color: Colors.red)),
                    );
                  }
                  final items = snapshot.data ?? [];
                  if (items.isEmpty) {
                    return const Center(
                      child: Text(
                        'Bạn chưa gửi khiếu nại vi phạm nào.',
                        style: TextStyle(color: Colors.grey),
                      ),
                    );
                  }
                  return ListView.separated(
                    controller: scrollCtrl,
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, idx) {
                      final d = items[idx];
                      Color badgeColor = Colors.orange;
                      String badgeLabel = 'CHỜ ADMIN DUYỆT';
                      if (d.status == 'CONFIRMED_VIOLATION') {
                        badgeColor = Colors.red;
                        badgeLabel = 'XÁC NHẬN VI PHẠM';
                      } else if (d.status == 'DISMISSED') {
                        badgeColor = Colors.grey;
                        badgeLabel = 'ĐÃ BÁC BỎ';
                      }
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(vertical: 8),
                        title: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                '${kDisputeTypeLabels[d.disputeType] ?? d.disputeType} (${d.reportAnimalType})',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: badgeColor.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                badgeLabel,
                                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: badgeColor),
                              ),
                            ),
                          ],
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 4),
                            Text(d.evidenceDescription, style: const TextStyle(fontSize: 12)),
                            if (d.resolutionNote != null && d.resolutionNote!.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                'Phản hồi Admin: ${d.resolutionNote}',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.blue),
                              ),
                            ],
                            const SizedBox(height: 2),
                            Text(
                              d.createdAt.toLocal().toString().substring(0, 16),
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
      ),
    ),
  );
}
