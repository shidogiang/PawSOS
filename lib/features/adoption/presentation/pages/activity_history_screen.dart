import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:io';
import 'dart:async';

import 'package:paw_sos/features/adoption/data/models/adoption_tracking_model.dart';
import 'package:paw_sos/features/adoption/presentation/bloc/adoption_bloc.dart';
import 'package:paw_sos/features/adoption/presentation/bloc/adoption_event.dart';
import 'package:paw_sos/features/adoption/presentation/bloc/adoption_state.dart';
import 'package:paw_sos/core/utils/image_compress_helper.dart';
import 'package:paw_sos/core/widgets/app_network_image.dart';
import 'package:paw_sos/features/dispute/presentation/widgets/report_dispute_sheet.dart';
import 'package:paw_sos/features/profile/data/models/trust_policy_config_model.dart';
import 'package:paw_sos/features/profile/presentation/bloc/profile_bloc.dart';
import 'package:paw_sos/features/profile/presentation/bloc/profile_event.dart';
import 'package:paw_sos/features/profile/presentation/bloc/trust_policy_bloc.dart';
import 'package:paw_sos/features/report/presentation/bloc/report_bloc.dart';
import 'package:paw_sos/features/report/presentation/bloc/report_event.dart';
import 'package:paw_sos/features/report/presentation/bloc/report_state.dart';
import 'package:paw_sos/features/message/presentation/pages/chat_screen.dart' as paw_sos;
import 'package:paw_sos/features/report/presentation/pages/edit_report_screen.dart';

class ActivityHistoryScreen extends StatefulWidget {
  const ActivityHistoryScreen({super.key});

  @override
  State<ActivityHistoryScreen> createState() => _ActivityHistoryScreenState();
}

class _ActivityHistoryScreenState extends State<ActivityHistoryScreen> {
  @override
  void initState() {
    super.initState();
    context.read<AdoptionBloc>().add(LoadMyTrackings());
    context.read<MyReportBloc>().add(StartListeningMyReports());
    try {
      context.read<TrustPolicyBloc>().add(const LoadTrustPolicyConfig());
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(
          backgroundColor: theme.cardColor,
          elevation: 0,
          scrolledUnderElevation: 0,
          title: const Text(
            'Hoạt động',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(130),
            child: Column(
              children: [
                BlocBuilder<AdoptionBloc, AdoptionState>(
                  builder: (context, state) {
                    // Sửa Lỗi 6: Luôn hiển thị rescuedCount & reportedCount không bị reset về 0
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                      child: Row(
                        children: [
                          _buildStatCard(
                            context,
                            icon: Icons.volunteer_activism,
                            iconColor: Colors.green,
                            label: 'Đã cứu',
                            value: state.rescuedCount.toString(),
                            unit: 'bé',
                          ),
                          const SizedBox(width: 12),
                          _buildStatCard(
                            context,
                            icon: Icons.campaign,
                            iconColor: Colors.blue,
                            label: 'Báo cáo',
                            value: state.reportedCount.toString(),
                            unit: 'ca',
                          ),
                        ],
                      ),
                    );
                  },
                ),
                TabBar(
                  labelColor: Colors.red.shade500,
                  unselectedLabelColor: Colors.grey.shade500,
                  indicatorColor: Colors.red.shade500,
                  indicatorWeight: 3,
                  labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  tabs: const [
                    Tab(text: 'Theo dõi nhận nuôi'),
                    Tab(text: 'Ca tôi báo cáo'),
                  ],
                ),
              ],
            ),
          ),
        ),
        body: TabBarView(
          children: [
            _buildRescueTasksTab(),
            _buildMyReportsTab(),
          ],
        ),
      ),
    );
  }

  Widget _buildStatCard(
    BuildContext context, {
    required IconData icon,
    required Color iconColor,
    required String label,
    required String value,
    required String unit,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: iconColor.withValues(alpha: isDark ? 0.16 : 0.09),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: iconColor.withValues(alpha: isDark ? 0.35 : 0.22)),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: iconColor.withValues(alpha: 0.2), shape: BoxShape.circle),
              child: Icon(icon, color: iconColor),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, height: 1.1)),
                    const SizedBox(width: 2),
                    Text(unit, style: TextStyle(fontSize: 12, color: theme.colorScheme.onSurfaceVariant)),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRescueTasksTab() {
    return RefreshIndicator(
      onRefresh: () async {
        final bloc = context.read<AdoptionBloc>();
        bloc.add(LoadMyTrackings());
        await bloc.stream
            .firstWhere((s) => !s.isLoadingList)
            .timeout(const Duration(seconds: 8), onTimeout: () => bloc.state);
      },
      child: BlocConsumer<AdoptionBloc, AdoptionState>(
        listenWhen: (prev, curr) => prev.actionNonce != curr.actionNonce,
        listener: (context, state) {
          if (state.message == null) return;

          if (state.actionStatus == AdoptionActionStatus.photoSubmitted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(state.message!), backgroundColor: Colors.green),
            );
            context.read<ProfileBloc>().add(LoadProfileData());
            context.read<AdoptionBloc>().add(ClearAdoptionFeedbackEvent());
          } else if (state.actionStatus == AdoptionActionStatus.overduePenaltyTriggered) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(state.message!),
                backgroundColor: Colors.red.shade700,
                duration: const Duration(seconds: 5),
              ),
            );
            context.read<ProfileBloc>().add(LoadProfileData());
            context.read<AdoptionBloc>().add(ClearAdoptionFeedbackEvent());
          } else if (state.actionStatus == AdoptionActionStatus.error) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(state.message!), backgroundColor: Colors.red),
            );
            context.read<AdoptionBloc>().add(ClearAdoptionFeedbackEvent());
          }
        },
        builder: (context, state) {
          if (state.isLoadingList && !state.hasLoadedOnce) {
            return const Center(child: CircularProgressIndicator(color: Colors.purple));
          }

          if (state.trackings.isEmpty && state.otherRescues.isEmpty) {
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                _buildEmptyState(
                  Icons.pets,
                  "Chưa có hồ sơ cứu hộ / nhận nuôi nào.",
                  "Hãy đi cứu hộ để theo dõi tiến độ nhận nuôi 4 tuần và lưu lại lịch sử hỗ trợ của bạn!",
                ),
              ],
            );
          }

          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              ...state.trackings.map(
                (tracking) => _DynamicAdoptionCard(
                  model: tracking,
                  serverTimeOffset: state.serverTimeOffset,
                  isSubmitting: state.isSubmittingPhoto && state.submittingTrackingId == tracking.id,
                ),
              ),
              if (state.otherRescues.isNotEmpty)
                Card(
                  elevation: 0,
                  margin: const EdgeInsets.only(top: 4),
                  color: Theme.of(context).cardColor,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: Theme.of(context).dividerColor.withValues(alpha: 0.2)),
                  ),
                  child: ExpansionTile(
                    initiallyExpanded: state.trackings.isEmpty,
                    shape: const Border(),
                    leading: const Icon(Icons.history_rounded, color: Colors.blueGrey, size: 20),
                    title: Text(
                      'Lịch sử ca cứu hộ khác (${state.otherRescues.length})',
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                    ),
                    subtitle: const Text(
                      'Các ca Mất dấu / Không qua khỏi (không thuộc theo dõi 4 tuần)',
                      style: TextStyle(fontSize: 11),
                    ),
                    children: state.otherRescues.map((r) {
                      final isLost = r.status == 'LOST';
                      final chipColor = isLost ? Colors.orange : Colors.blueGrey;
                      final chipLabel = isLost ? 'MẤT DẤU' : 'ĐÃ ĐÓNG';
                      return ListTile(
                        dense: true,
                        leading: CircleAvatar(
                          radius: 16,
                          backgroundColor: chipColor.withValues(alpha: 0.14),
                          child: Icon(
                            isLost ? Icons.directions_run : Icons.check_circle_outline,
                            size: 16,
                            color: chipColor,
                          ),
                        ),
                        title: Text(
                          r.animalType,
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                        ),
                        subtitle: Text(
                          r.timeAgo,
                          style: const TextStyle(fontSize: 11),
                        ),
                        trailing: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: chipColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            chipLabel,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: chipColor,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  // --- TAB CA TÔI BÁO CÁO (CÓ SWIPE TO RELOAD, SWIPE TO DELETE CHỈ KHI OPEN & NÚT KHIẾU NẠI) ---
  Widget _buildMyReportsTab() {
    Future<void> reloadMyReports() async {
      context.read<MyReportBloc>().add(StartListeningMyReports());
      context.read<AdoptionBloc>().add(LoadMyTrackings());
      await Future.delayed(const Duration(milliseconds: 400));
    }

    return RefreshIndicator(
      onRefresh: reloadMyReports,
      child: BlocConsumer<MyReportBloc, ReportState>(
        listenWhen: (prev, curr) =>
            curr is MyReportLoaded &&
            curr.feedbackError != null &&
            (prev is! MyReportLoaded || prev.feedbackNonce != curr.feedbackNonce),
        listener: (context, state) {
          if (state is MyReportLoaded && state.feedbackError != null) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(state.feedbackError!),
                backgroundColor: Colors.red.shade700,
              ),
            );
          }
        },
        builder: (context, state) {
          if (state is MyReportLoading) {
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [
                SizedBox(height: 120),
                Center(child: CircularProgressIndicator(color: Colors.blue)),
              ],
            );
          }

          if (state is MyReportLoaded) {
            final data = state.reports;

            if (data.isEmpty) {
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: [
                  _buildEmptyState(
                    Icons.speaker_notes_off,
                    "Chưa có báo cáo nào.",
                    "Khi bạn báo cáo SOS, trạng thái sẽ cập nhật tại đây.",
                  ),
                ],
              );
            }

            return ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              itemCount: data.length,
              itemBuilder: (context, index) {
              final report = data[index];

              Color statusColor;
              String statusText;
              IconData statusIcon;
              switch (report.status) {
                case 'OPEN':
                  statusColor = Colors.red;
                  statusText = 'ĐANG CHỜ TÌM KIẾM';
                  statusIcon = Icons.wifi_tethering;
                  break;
                case 'IN_PROGRESS':
                  statusColor = Colors.blue;
                  statusText = 'ĐÃ CÓ NGƯỜI NHẬN CỨU';
                  statusIcon = Icons.directions_run;
                  break;
                case 'RESOLVED':
                  statusColor = Colors.green;
                  statusText = 'ĐÃ HOÀN TẤT';
                  statusIcon = Icons.check_circle;
                  break;
                case 'PENDING_REVIEW':
                  statusColor = Colors.amber.shade800;
                  statusText = 'CHỜ ADMIN XÁC MINH';
                  statusIcon = Icons.hourglass_top;
                  break;
                case 'FAKE_REPORT':
                  statusColor = Colors.red.shade900;
                  statusText = 'BÁO CÁO GIẢ';
                  statusIcon = Icons.gpp_bad;
                  break;
                case 'CANCELLED':
                  statusColor = Colors.grey;
                  statusText = 'ĐÃ HỦY';
                  statusIcon = Icons.cancel;
                  break;
                case 'LOST':
                  statusColor = Colors.orange;
                  statusText = 'MẤT DẤU';
                  statusIcon = Icons.help_outline;
                  break;
                default:
                  statusColor = Colors.blueGrey;
                  statusText = report.status;
                  statusIcon = Icons.info_outline;
              }

              final canReportDispute = report.status == 'IN_PROGRESS' ||
                  report.status == 'RESOLVED' ||
                  (report.rescuerId != null && report.rescuerId!.isNotEmpty);

              return Dismissible(
                key: Key(report.id),
                direction: report.status == 'OPEN'
                    ? DismissDirection.endToStart
                    : DismissDirection.none,
                background: Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.only(right: 20),
                  alignment: Alignment.centerRight,
                  decoration: BoxDecoration(color: Colors.red.shade500, borderRadius: BorderRadius.circular(16)),
                  child: const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.delete_sweep, color: Colors.white, size: 32),
                      Text('Xóa ca này', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                    ],
                  ),
                ),
                confirmDismiss: (direction) async {
                  if (report.status != 'OPEN') {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Không thể xóa ca đang được cứu hộ hoặc đã hoàn tất.'),
                        backgroundColor: Colors.red,
                      ),
                    );
                    return false;
                  }
                  return await showDialog(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Row(
                        children: [Icon(Icons.warning, color: Colors.red), SizedBox(width: 8), Text('Xác nhận xóa')],
                      ),
                      content: const Text(
                        'Bạn có chắc chắn muốn gỡ bỏ báo cáo SOS này không? Dữ liệu không thể khôi phục.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Hủy', style: TextStyle(color: Colors.grey)),
                        ),
                        ElevatedButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                          child: const Text('Xóa Báo Cáo', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  );
                },
                onDismissed: (direction) {
                  context.read<MyReportBloc>().add(DeleteReportEvent(report.id));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Đã gửi yêu cầu xóa báo cáo SOS!'), backgroundColor: Colors.orange),
                  );
                },
                child: Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardColor,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: 0.5)),
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 8)],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              report.animalType,
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              statusText,
                              style: TextStyle(color: statusColor, fontSize: 10, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(report.timeAgo, style: TextStyle(fontSize: 12, color: Colors.grey.shade500)),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            Icon(statusIcon, color: statusColor, size: 20),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                report.description.isEmpty ? "Không có mô tả" : report.description,
                                style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurface, height: 1.4),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          if (report.status == 'OPEN')
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(builder: (_) => EditReportScreen(report: report)),
                                  );
                                },
                                icon: const Icon(Icons.edit, size: 16),
                                label: const Text('Sửa'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Theme.of(context).brightness == Brightness.dark
                                      ? Colors.lightBlue.shade300
                                      : Colors.blue.shade700,
                                  side: BorderSide(color: Colors.blue.withValues(alpha: 0.45)),
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                ),
                              ),
                            ),
                          if (report.status == 'IN_PROGRESS')
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => paw_sos.ChatScreen(
                                        reporterName: 'Hiệp sĩ cứu hộ',
                                        reportId: report.id,
                                      ),
                                    ),
                                  );
                                },
                                icon: const Icon(Icons.chat, size: 16),
                                label: const Text('Nhắn tin', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.blue.shade600,
                                  foregroundColor: Colors.white,
                                  minimumSize: const Size(0, 40),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                ),
                              ),
                            ),
                          if (report.status == 'IN_PROGRESS' && canReportDispute) const SizedBox(width: 8),
                          if (canReportDispute)
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () {
                                  showReportDisputeSheet(
                                    context,
                                    reportId: report.id,
                                    reportTitle: report.title,
                                    accusedUserId: report.rescuerId,
                                    accusedLabel: 'Hiệp sĩ cứu hộ',
                                    defaultDisputeType: report.status == 'RESOLVED'
                                        ? 'ABUSE_SUSPECTED'
                                        : 'ABANDONED_MISSION',
                                  );
                                },
                                icon: const Icon(Icons.flag_outlined, size: 16, color: Colors.deepOrange),
                                label: const Text(
                                  'Khiếu nại',
                                  style: TextStyle(color: Colors.deepOrange, fontWeight: FontWeight.bold, fontSize: 13),
                                ),
                                style: OutlinedButton.styleFrom(
                                  side: BorderSide(color: Colors.deepOrange.shade200),
                                  padding: const EdgeInsets.symmetric(vertical: 9),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        }

        if (state is MyReportError) {
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(24),
            children: [
              const SizedBox(height: 100),
              Center(child: Text(state.message, style: const TextStyle(color: Colors.red))),
              const SizedBox(height: 12),
              Center(
                child: OutlinedButton.icon(
                  onPressed: reloadMyReports,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Tải lại'),
                ),
              ),
            ],
          );
        }
        return ListView(physics: const AlwaysScrollableScrollPhysics());
      },
      ),
    );
  }

  Widget _buildEmptyState(IconData icon, String title, String subtitle) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 60.0),
      child: Center(
        child: Column(
          children: [
            Icon(icon, size: 64, color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.35)),
            const SizedBox(height: 16),
            Text(
              title,
              style: TextStyle(
                color: theme.colorScheme.onSurface,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

class _DynamicAdoptionCard extends StatefulWidget {
  final AdoptionTrackingModel model;
  final Duration serverTimeOffset;
  final bool isSubmitting;

  const _DynamicAdoptionCard({
    required this.model,
    required this.serverTimeOffset,
    this.isSubmitting = false,
  });

  @override
  State<_DynamicAdoptionCard> createState() => _DynamicAdoptionCardState();
}

class _DynamicAdoptionCardState extends State<_DynamicAdoptionCard> {
  Timer? _timer;
  bool _triggeredAutoSync = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      final duration = widget.model.timeUntilNextWeekWithOffset(widget.serverTimeOffset);
      // Khi vừa qua ngưỡng chuyển tuần mới mà chưa đồng bộ -> tự động sync để kiểm tra quá hạn / mở tuần mới
      if (duration.inSeconds <= 0 &&
          !_triggeredAutoSync &&
          widget.model.trackingStatus != 'COMPLETED' &&
          widget.model.trackingStatus != 'FAILED') {
        _triggeredAutoSync = true;
        context.read<AdoptionBloc>().add(LoadMyTrackings());
      } else if (duration.inSeconds > 5) {
        _triggeredAutoSync = false;
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _takeAndSubmitPhoto(int targetWeek) async {
    final picker = ImagePicker();
    final photo = await picker.pickImage(source: ImageSource.camera, imageQuality: 100);

    if (photo != null) {
      final originalFile = File(photo.path);
      final compressedFile = await ImageCompressHelper.compressImage(originalFile);

      if (mounted) {
        context.read<AdoptionBloc>().add(
              SubmitWeeklyPhotoEvent(
                trackingId: widget.model.id,
                weekNumber: targetWeek,
                imageFile: compressedFile ?? originalFile,
              ),
            );
      }
    }
  }

  TrustPolicyConfigModel _currentPolicy(BuildContext context) {
    try {
      return context.watch<TrustPolicyBloc>().state.config;
    } catch (_) {
      return const TrustPolicyConfigModel();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final policy = _currentPolicy(context);
    final overduePenalty = policy.adoptionOverduePenaltyPoints;
    final model = widget.model;
    final offset = widget.serverTimeOffset;
    final int currentWeek = model.currentWeekWithOffset(offset);
    final List<int> missedWeeks = model.computeMissedWeeks(serverOffset: offset);
    final bool isExpired = model.isExpired(serverOffset: offset);
    final bool isCompleted = model.trackingStatus == 'COMPLETED' && model.allFourWeeksSubmitted;
    final bool isOverdue = !isCompleted && !isExpired && (model.trackingStatus == 'OVERDUE' || missedWeeks.isNotEmpty);
    final bool isCurrentSubmitted = model.isCurrentWeekSubmitted(serverOffset: offset);

    final duration = model.timeUntilNextWeekWithOffset(offset);
    final String countdown = AdoptionTrackingModel.formatCountdown(duration);

    Color accentColor = Colors.purple;
    Color badgeBg = Colors.purple.withValues(alpha: isDark ? 0.2 : 0.1);
    Color badgeFg = isDark ? Colors.purple.shade200 : Colors.purple.shade700;
    IconData badgeIcon = Icons.home;
    String badgeLabel = 'ĐANG THEO DÕI';

    if (isCompleted) {
      accentColor = Colors.green;
      badgeBg = Colors.green.withValues(alpha: isDark ? 0.2 : 0.1);
      badgeFg = isDark ? Colors.green.shade300 : Colors.green.shade700;
      badgeIcon = Icons.verified;
      badgeLabel = model.verifiedByAdmin ? 'ĐÃ HẬU KIỂM ADMIN ✅' : 'CHÍNH THỨC SỞ HỮU (4/4)';
    } else if (isExpired) {
      accentColor = Colors.red;
      badgeBg = Colors.red.withValues(alpha: isDark ? 0.2 : 0.1);
      badgeFg = isDark ? Colors.red.shade300 : Colors.red.shade700;
      badgeIcon = Icons.error_outline;
      badgeLabel = 'HẾT HẠN / KHÔNG ĐẠT';
    } else if (isOverdue) {
      accentColor = Colors.deepOrange;
      badgeBg = Colors.deepOrange.withValues(alpha: isDark ? 0.2 : 0.1);
      badgeFg = isDark ? Colors.deepOrange.shade200 : Colors.deepOrange.shade800;
      badgeIcon = Icons.warning_amber_rounded;
      badgeLabel = 'TRỄ HẠN ($overduePenaltyĐ/TUẦN)';
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border(left: BorderSide(color: accentColor, width: 4)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.05), blurRadius: 10)],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(color: badgeBg, borderRadius: BorderRadius.circular(4)),
                child: Row(
                  children: [
                    Icon(badgeIcon, size: 12, color: badgeFg),
                    const SizedBox(width: 4),
                    Text(badgeLabel, style: TextStyle(color: badgeFg, fontSize: 10, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
              Text(
                isCompleted
                    ? 'Hoàn thành 4/4'
                    : (isExpired ? 'Đã hết hạn' : 'Tuần $currentWeek / 4'),
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: accentColor),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              ClipOval(
                child: AppNetworkImage(
                  url: model.petImageUrl,
                  width: 48,
                  height: 48,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(model.petName ?? 'Thú cưng', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    Text(
                      'Ngày bắt đầu: ${model.createdAt.toLocal().day}/${model.createdAt.toLocal().month}/${model.createdAt.toLocal().year}',
                      style: TextStyle(fontSize: 12, color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _buildProgressDot(
                isActive: currentWeek >= 1 && !isExpired,
                isCompleted: model.imageForWeek(1) != null && model.imageForWeek(1)!.isNotEmpty,
                isMissed: missedWeeks.contains(1),
                label: '1',
                isPulsing: currentWeek == 1 && !isCurrentSubmitted && !isExpired,
              ),
              _buildProgressLine(isActive: currentWeek >= 2),
              _buildProgressDot(
                isActive: currentWeek >= 2 && !isExpired,
                isCompleted: model.imageForWeek(2) != null && model.imageForWeek(2)!.isNotEmpty,
                isMissed: missedWeeks.contains(2),
                label: '2',
                isPulsing: currentWeek == 2 && !isCurrentSubmitted && !isExpired,
              ),
              _buildProgressLine(isActive: currentWeek >= 3),
              _buildProgressDot(
                isActive: currentWeek >= 3 && !isExpired,
                isCompleted: model.imageForWeek(3) != null && model.imageForWeek(3)!.isNotEmpty,
                isMissed: missedWeeks.contains(3),
                label: '3',
                isPulsing: currentWeek == 3 && !isCurrentSubmitted && !isExpired,
              ),
              _buildProgressLine(isActive: currentWeek >= 4),
              _buildProgressDot(
                isActive: currentWeek >= 4 && !isExpired,
                isCompleted: model.imageForWeek(4) != null && model.imageForWeek(4)!.isNotEmpty,
                isMissed: missedWeeks.contains(4),
                label: '4',
                isPulsing: currentWeek == 4 && !isCurrentSubmitted && !isExpired,
              ),
            ],
          ),
          if (missedWeeks.isNotEmpty && !isCompleted) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: isDark ? 0.16 : 0.08),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.red.withValues(alpha: isDark ? 0.45 : 0.25)),
              ),
              child: Text(
                '⚠️ Đã bỏ lỡ Tuần ${missedWeeks.join(', ')} (tự động phạt $overduePenalty điểm/tuần). '
                'Không thể đạt "Chính thức sở hữu" tự động nếu thiếu tuần — hồ sơ cần Admin hậu kiểm.',
                style: TextStyle(fontSize: 11, color: isDark ? Colors.red.shade200 : Colors.red.shade800),
              ),
            ),
          ],
          const SizedBox(height: 14),
          if (!isCompleted && !isExpired)
            SizedBox(
              width: double.infinity,
              child: isCurrentSubmitted
                  ? OutlinedButton.icon(
                      onPressed: null,
                      icon: const Icon(Icons.timer),
                      label: Text(
                        currentWeek >= 4
                            ? 'Đã nộp Tuần 4 • Đang chờ Admin hậu kiểm'
                            : (duration.isNegative
                                ? 'Đang đồng bộ giờ Server...'
                                : 'Mở khóa Tuần ${currentWeek + 1} sau: $countdown'),
                      ),
                      style: OutlinedButton.styleFrom(
                        disabledForegroundColor: theme.colorScheme.onSurfaceVariant,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    )
                  : ElevatedButton.icon(
                      onPressed: widget.isSubmitting ? null : () => _takeAndSubmitPhoto(currentWeek),
                      icon: widget.isSubmitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                            )
                          : const Icon(Icons.camera_alt),
                      label: Text(
                        widget.isSubmitting
                            ? 'Đang tải ảnh & xác thực Server...'
                            : 'Chụp ảnh xác nhận Tuần $currentWeek (còn $countdown)',
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.purple.shade500,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
            )
          else if (isExpired)
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: null,
                icon: const Icon(Icons.lock_clock, color: Colors.red),
                label: const Text(
                  'Hồ sơ đã hết hạn 4 tuần (FAILED) • Liên hệ Admin',
                  style: TextStyle(color: Colors.red, fontSize: 12),
                ),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: Colors.red.withValues(alpha: 0.4)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildProgressDot({
    required bool isActive,
    required bool isCompleted,
    required bool isMissed,
    required String label,
    bool isPulsing = false,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    Color dotColor = isDark ? Colors.white24 : Colors.grey.shade300;
    if (isCompleted) {
      dotColor = Colors.green;
    } else if (isMissed) {
      dotColor = Colors.red;
    } else if (isActive) {
      dotColor = Colors.purple.shade500;
    }

    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        color: dotColor,
        shape: BoxShape.circle,
        border: isPulsing
            ? Border.all(color: Colors.purple.withValues(alpha: isDark ? 0.45 : 0.25), width: 4)
            : null,
      ),
      child: Center(
        child: isCompleted
            ? const Icon(Icons.check, size: 13, color: Colors.white)
            : isMissed
                ? const Icon(Icons.close, size: 13, color: Colors.white)
                : Text(
                    label,
                    style: TextStyle(
                      fontSize: 10,
                      color: isActive ? Colors.white : theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
      ),
    );
  }

  Widget _buildProgressLine({required bool isActive}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Expanded(
      child: Container(
        height: 2,
        color: isActive
            ? Colors.purple.shade500
            : (isDark ? Colors.white12 : Colors.grey.shade300),
      ),
    );
  }
}
