import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:paw_sos/core/utils/dialog_controller_helper.dart';
import 'package:paw_sos/core/widgets/app_network_image.dart';
import '../../data/models/admin_models.dart';
import '../bloc/admin_bloc.dart';
import '../bloc/admin_event.dart';
import '../bloc/admin_state.dart';
import 'admin_users_penalties_tab.dart';

class AdminDisputesAndAdoptionTab extends StatelessWidget {
  const AdminDisputesAndAdoptionTab({super.key});

  int _overduePenaltyFromState(AdminState state) {
    for (final s in state.systemSettings) {
      if (s.key == 'adoption_overdue_penalty_points') {
        return int.tryParse(s.value.trim()) ?? -10;
      }
    }
    return -10;
  }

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
    ).whenComplete(() => disposeControllersAfterDialog([noteCtrl]));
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
    ).whenComplete(() => disposeControllersAfterDialog([noteCtrl]));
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
        context.read<AdminBloc>().add(LoadAdminDashboard());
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
    final overduePenalty = _overduePenaltyFromState(state);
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
                  'Quét quá hạn & tự động phạt $overduePenalty điểm/tuần (giờ Server)',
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
              context.read<AdminBloc>().add(LoadAdminDashboard());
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
                      final totalPenalty = a.overduePenaltyCount * overduePenalty.abs();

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
                                    color: (a.verifiedByAdmin ? Colors.green : Colors.purple)
                                        .withValues(alpha: isDark ? 0.2 : 0.1),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    a.verifiedByAdmin ? 'ĐÃ HẬU KIỂM ✅' : a.trackingStatus,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: a.verifiedByAdmin
                                          ? (isDark ? Colors.green.shade300 : Colors.green.shade700)
                                          : (isDark ? Colors.purple.shade200 : Colors.purple.shade700),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'SĐT: ${a.adopterPhone} • Đã nộp: ${a.submittedWeeksCount}/4 tuần'
                              '${a.missedWeeks.isNotEmpty ? ' • Trễ Tuần: ${a.missedWeeks.join(", ")} (-$totalPenaltyđ)' : ''}',
                              style: TextStyle(
                                fontSize: 12,
                                color: a.missedWeeks.isNotEmpty
                                    ? (isDark ? Colors.red.shade300 : Colors.red.shade700)
                                    : theme.colorScheme.onSurfaceVariant,
                                fontWeight: a.missedWeeks.isNotEmpty ? FontWeight.w600 : FontWeight.normal,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: List.generate(4, (wIdx) {
                                final img = weekUrls[wIdx];
                                final hasImg = AppNetworkImage.isValidHttpUrl(img);
                                return Expanded(
                                  child: GestureDetector(
                                    onTap: hasImg
                                        ? () => showAdminImagePreviewDialog(context, img!, 'Ảnh Nhận nuôi Tuần ${wIdx + 1}')
                                        : null,
                                    child: Container(
                                      height: 68,
                                      margin: EdgeInsets.only(right: wIdx < 3 ? 8 : 0),
                                      decoration: BoxDecoration(
                                        color: hasImg
                                            ? Colors.green.withValues(alpha: isDark ? 0.16 : 0.1)
                                            : theme.colorScheme.surfaceContainerHighest,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: hasImg ? Colors.green.shade400 : theme.dividerColor,
                                        ),
                                      ),
                                      clipBehavior: Clip.antiAlias,
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          if (hasImg)
                                            AppNetworkImage(
                                              url: img,
                                              fit: BoxFit.cover,
                                              fallbackIcon: Icons.broken_image_outlined,
                                              fallbackIconSize: 20,
                                            ),
                                          if (!hasImg)
                                            Center(
                                              child: Icon(
                                                Icons.hourglass_empty,
                                                size: 18,
                                                color: theme.colorScheme.onSurfaceVariant,
                                              ),
                                            ),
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
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isDark ? Colors.green.shade300 : Colors.green.shade800,
                                  fontStyle: FontStyle.italic,
                                ),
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
