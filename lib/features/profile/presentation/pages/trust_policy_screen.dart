import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:paw_sos/features/profile/presentation/bloc/profile_bloc.dart';
import 'package:paw_sos/features/profile/presentation/bloc/profile_event.dart';
import 'package:paw_sos/features/profile/presentation/bloc/profile_state.dart';
import 'package:paw_sos/features/profile/presentation/bloc/trust_policy_bloc.dart';
import 'package:paw_sos/features/profile/presentation/pages/trust_score_history_screen.dart';

class TrustPolicyScreen extends StatefulWidget {
  final bool isGuestPreview;

  const TrustPolicyScreen({
    super.key,
    this.isGuestPreview = false,
  });

  @override
  State<TrustPolicyScreen> createState() => _TrustPolicyScreenState();
}

class _TrustPolicyScreenState extends State<TrustPolicyScreen> {
  @override
  void initState() {
    super.initState();
    context.read<TrustPolicyBloc>().add(const LoadTrustPolicyConfig());
  }

  Future<void> _reload() async {
    final policyBloc = context.read<TrustPolicyBloc>();
    policyBloc.add(const LoadTrustPolicyConfig());
    if (!widget.isGuestPreview) {
      context.read<ProfileBloc>().add(LoadProfileData());
    }
    await policyBloc.stream
        .firstWhere((s) => !s.isLoading)
        .timeout(const Duration(seconds: 6), onTimeout: () => policyBloc.state);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Quy định & Chế tài Điểm uy tín',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
        ),
        centerTitle: true,
      ),
      body: BlocBuilder<TrustPolicyBloc, TrustPolicyState>(
        builder: (context, state) {
          final cfg = state.config;
          final ProfileLoaded? profile;
          if (widget.isGuestPreview) {
            profile = null;
          } else {
            final profileState = context.watch<ProfileBloc>().state;
            profile = profileState is ProfileLoaded ? profileState : null;
          }

          return RefreshIndicator(
            onRefresh: _reload,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                if (profile != null)
                  _CurrentStatusBanner(
                    trustScore: profile.trustScore,
                    minRescueScore: cfg.minTrustScoreToRescue,
                    isKycVerified: profile.isKycVerified,
                    role: profile.role,
                  ),
                if (profile != null) const SizedBox(height: 16),

                // 1. QUY ĐỊNH CHUNG & NGƯỠNG ĐIỂM
                const _SectionTitle(title: '1. THANG ĐIỂM & NGƯỠNG HỆ THỐNG'),
                _PolicyCard(
                  children: [
                    const _PolicyRow(
                      icon: Icons.person_add_alt_1_outlined,
                      iconColor: Colors.blue,
                      badgeText: '50 điểm',
                      badgeColor: Colors.blue,
                      title: 'Điểm khởi tạo tài khoản mới',
                      description:
                          'Mọi thành viên mới đăng ký đều bắt đầu với 50/200 điểm ở vai trò Người báo cáo (được gửi tín hiệu SOS khẩn cấp).',
                    ),
                    const _RowDivider(),
                    _PolicyRow(
                      icon: Icons.shield_outlined,
                      iconColor: Colors.green,
                      badgeText: '≥ ${cfg.minTrustScoreToRescue} điểm',
                      badgeColor: Colors.green,
                      title: 'Điều kiện nhận ca cứu hộ (Hiệp sĩ)',
                      description:
                          'Tài khoản đang hoạt động, đã xác thực CCCD (KYC) và duy trì điểm uy tín từ ${cfg.minTrustScoreToRescue} điểm trở lên mới được mở khóa tọa độ thật để đi cứu hộ.',
                    ),
                    const _RowDivider(),
                    _PolicyRow(
                      icon: Icons.my_location_rounded,
                      iconColor: Colors.indigo,
                      badgeText: '≤ ${cfg.completeMissionMaxDistanceMeters} m',
                      badgeColor: Colors.indigo,
                      title: 'Yêu cầu có mặt tại hiện trường để xác nhận cứu hộ',
                      description:
                          'Khi bấm xác nhận hoàn tất ca cứu hộ, hệ thống bắt buộc kiểm tra GPS thực tế của Hiệp sĩ phải nằm trong bán kính ≤ ${cfg.completeMissionMaxDistanceMeters} m tính từ tọa độ hiện trường để chống xác nhận khống từ xa.',
                    ),
                    const _RowDivider(),
                    _PolicyRow(
                      icon: Icons.trending_down_rounded,
                      iconColor: Colors.orange,
                      badgeText: '< ${cfg.minTrustScoreToRescue} điểm',
                      badgeColor: Colors.orange,
                      title: 'Tự động thu hồi quyền Hiệp sĩ',
                      description:
                          'Khi điểm uy tín tụt xuống dưới ${cfg.minTrustScoreToRescue} điểm, hệ thống tự động hạ vai trò từ Hiệp sĩ về Người báo cáo và chặn nhận ca cứu hộ mới.',
                    ),
                    const _RowDivider(),
                    const _PolicyRow(
                      icon: Icons.block_rounded,
                      iconColor: Colors.red,
                      badgeText: '0 điểm',
                      badgeColor: Colors.red,
                      title: 'Tự động khóa tài khoản vĩnh viễn',
                      description:
                          'Khi điểm uy tín bị trừ về 0 (tối thiểu 0, tối đa 200), tài khoản tự động chuyển sang trạng thái Khóa vĩnh viễn (Banned).',
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // 2. CƠ CHẾ CỘNG ĐIỂM
                const _SectionTitle(title: '2. CÁC TRƯỜNG HỢP ĐƯỢC CỘNG ĐIỂM'),
                _PolicyCard(
                  children: [
                    const _PolicyRow(
                      icon: Icons.verified_user_outlined,
                      iconColor: Colors.teal,
                      badgeText: 'Mốc 100đ',
                      badgeColor: Colors.teal,
                      title: 'Xác thực CCCD (KYC) thành công',
                      description:
                          'Sau khi Quản trị viên duyệt hồ sơ KYC hợp lệ, tài khoản được nâng lên Bậc Hiệp Sĩ và nâng điểm uy tín lên tối thiểu 100 điểm.',
                    ),
                    const _RowDivider(),
                    _PolicyRow(
                      icon: Icons.volunteer_activism_outlined,
                      iconColor: Colors.green,
                      badgeText: '+10 điểm',
                      badgeColor: Colors.green,
                      title: 'Hoàn thành ca cứu hộ thành công',
                      description:
                          'Mỗi ca cứu hộ xác nhận kết quả "Thành công" khi đứng trong bán kính ≤ ${cfg.completeMissionMaxDistanceMeters} m kèm ảnh minh chứng tại hiện trường được cộng +10 điểm (tối đa 200 điểm) và mở hồ sơ hậu kiểm nhận nuôi 4 tuần.',
                    ),
                    const _RowDivider(),
                    const _PolicyRow(
                      icon: Icons.emoji_events_outlined,
                      iconColor: Colors.amber,
                      badgeText: '+Điểm thưởng',
                      badgeColor: Colors.amber,
                      title: 'Cộng thưởng hoặc khôi phục từ Quản trị viên',
                      description:
                          'Quản trị viên có thể cộng thưởng điểm uy tín cho thành viên đóng góp tích cực (thường +20 điểm) hoặc cấp lại điểm khi khôi phục tài khoản.',
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // 3. CHẾ TÀI TỰ ĐỘNG TỪ HỆ THỐNG
                const _SectionTitle(title: '3. CHẾ TÀI TRỪ ĐIỂM TỰ ĐỘNG'),
                _PolicyCard(
                  children: [
                    _PolicyRow(
                      icon: Icons.place_outlined,
                      iconColor: Colors.blueGrey,
                      badgeText: '0 điểm',
                      badgeColor: Colors.blueGrey,
                      title:
                          'Hủy ca ngay tại vị trí xuất phát (< ${cfg.cancelEnRouteThresholdMeters}m)',
                      description:
                          'Nếu bấm hủy khi chưa di chuyển quá ${cfg.cancelEnRouteThresholdMeters}m so với vị trí lúc nhận ca, hệ thống không trừ điểm, chỉ ghi nhắc nhở và mở lại ca SOS trên Radar.',
                    ),
                    const _RowDivider(),
                    _PolicyRow(
                      icon: Icons.wrong_location_outlined,
                      iconColor: Colors.red,
                      badgeText: '${cfg.cancelEnRoutePenaltyPoints} điểm',
                      badgeColor: Colors.red,
                      title:
                          'Hủy ca cứu hộ giữa đường (≥ ${cfg.cancelEnRouteThresholdMeters}m)',
                      description:
                          'Hệ thống tự động đối chiếu GPS hiện tại với vị trí lúc bắt đầu nhận ca. Nếu đã di chuyển từ ${cfg.cancelEnRouteThresholdMeters}m trở lên mới hủy ca, tài khoản bị trừ ngay ${cfg.cancelEnRoutePenaltyPoints.abs()} điểm.',
                    ),
                    const _RowDivider(),
                    _PolicyRow(
                      icon: Icons.schedule_rounded,
                      iconColor: Colors.deepOrange,
                      badgeText: '${cfg.adoptionOverduePenaltyPoints}đ / tuần',
                      badgeColor: Colors.deepOrange,
                      title: 'Trễ hạn nộp ảnh hậu kiểm nhận nuôi (4 tuần)',
                      description:
                          'Sau khi nhận cứu hộ/nhận nuôi, người nhận phải chụp ảnh cập nhật tình trạng thú cưng mỗi tuần trong 4 tuần (tính theo giờ chuẩn máy chủ${cfg.demoModeEnabled ? ", chế độ Demo: 2 phút/tuần" : ": 7 ngày/tuần"}). Mỗi tuần bỏ lỡ bị tự động trừ ${cfg.adoptionOverduePenaltyPoints.abs()} điểm.',
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // 4. CHẾ TÀI XỬ LÝ KHIẾU NẠI TỪ ADMIN
                const _SectionTitle(title: '4. CHẾ TÀI XỬ LÝ VI PHẠM TỪ QUẢN TRỊ VIÊN'),
                const _PolicyCard(
                  children: [
                    _PolicyRow(
                      icon: Icons.warning_amber_rounded,
                      iconColor: Colors.amber,
                      badgeText: '0 điểm',
                      badgeColor: Colors.amber,
                      title: 'Cảnh cáo nhắc nhở (WARNING)',
                      description:
                          'Áp dụng với sai sót nhẹ lần đầu (mô tả thiếu rõ ràng, nhầm lẫn nhỏ), ghi nhận vào lịch sử để nhắc nhở.',
                    ),
                    _RowDivider(),
                    _PolicyRow(
                      icon: Icons.remove_circle_outline,
                      iconColor: Colors.deepOrange,
                      badgeText: 'Trừ điểm',
                      badgeColor: Colors.deepOrange,
                      title: 'Vi phạm khiếu nại / Báo cáo sai vị trí GPS',
                      description:
                          'Khi khiếu nại được xác minh là đúng (báo cáo sai lệch, thiếu hợp tác, bỏ dở không lý do chính đáng), Quản trị viên áp dụng mức trừ điểm tương ứng (thường -20 điểm).',
                    ),
                    _RowDivider(),
                    _PolicyRow(
                      icon: Icons.gpp_bad_outlined,
                      iconColor: Colors.red,
                      badgeText: 'Hủy KYC',
                      badgeColor: Colors.red,
                      title: 'Tước danh hiệu Hiệp sĩ & Hủy KYC',
                      description:
                          'Áp dụng khi Hiệp sĩ lạm dụng quyền mở khóa tọa độ thật hoặc vi phạm quy tắc cứu hộ (thường kèm mức phạt -30 điểm và hủy trạng thái xác thực CCCD).',
                    ),
                    _RowDivider(),
                    _PolicyRow(
                      icon: Icons.timer_off_outlined,
                      iconColor: Colors.purple,
                      badgeText: 'Có thời hạn',
                      badgeColor: Colors.purple,
                      title: 'Đình chỉ tạm thời & Tự động mở khóa',
                      description:
                          'Tài khoản bị đình chỉ theo số ngày quy định sẽ tạm ngừng quyền gửi SOS và nhận ca. Khi hết thời hạn đình chỉ, hệ thống tự động khôi phục trạng thái hoạt động.',
                    ),
                    _RowDivider(),
                    _PolicyRow(
                      icon: Icons.dangerous_outlined,
                      iconColor: Colors.red,
                      badgeText: 'Vĩnh viễn',
                      badgeColor: Colors.red,
                      title: 'Khóa vĩnh viễn ( Báo giả / Ngược đãi )',
                      description:
                          'Mọi hành vi cố tình tạo báo cáo SOS giả mạo, trục lợi hoặc gây tổn hại đến động vật đều bị khóa tài khoản vĩnh viễn.',
                    ),
                  ],
                ),
                if (!widget.isGuestPreview) ...[
                  const SizedBox(height: 20),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const TrustScoreHistoryScreen(),
                        ),
                      );
                    },
                    icon: const Icon(Icons.history, size: 18),
                    label: const Text(
                      'Xem lịch sử trừ/cộng điểm của tôi',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 24),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _CurrentStatusBanner extends StatelessWidget {
  final int trustScore;
  final int minRescueScore;
  final bool isKycVerified;
  final String role;

  const _CurrentStatusBanner({
    required this.trustScore,
    required this.minRescueScore,
    required this.isKycVerified,
    required this.role,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isEligible = isKycVerified && trustScore >= minRescueScore;
    final statusColor = trustScore < minRescueScore
        ? Colors.red
        : (isEligible ? Colors.green : Colors.blue);

    String summary;
    if (role == 'admin') {
      summary = 'Tài khoản Quản trị viên điều hành hệ thống.';
    } else if (isEligible) {
      summary =
          'Đủ điều kiện Hiệp sĩ cứu hộ (≥ $minRescueScore điểm & đã xác thực KYC).';
    } else if (!isKycVerified) {
      summary =
          'Cần xác thực CCCD (KYC) và duy trì ≥ $minRescueScore điểm để nhận ca cứu hộ.';
    } else {
      summary =
          'Điểm hiện tại thấp hơn ngưỡng $minRescueScore điểm nên tạm thời chưa thể nhận ca cứu hộ.';
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: statusColor.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Text(
                  '$trustScore',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: statusColor,
                  ),
                ),
                Text(
                  '/ 200',
                  style: TextStyle(
                    fontSize: 11,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Mức tín nhiệm hiện tại của bạn',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 4),
                Text(
                  summary,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.35,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  const _SectionTitle({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.8,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _PolicyCard extends StatelessWidget {
  final List<Widget> children;
  const _PolicyCard({required this.children});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: theme.dividerColor.withValues(alpha: 0.15),
        ),
      ),
      child: Column(children: children),
    );
  }
}

class _RowDivider extends StatelessWidget {
  const _RowDivider();

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 1,
      indent: 56,
      endIndent: 16,
      color: Theme.of(context).dividerColor.withValues(alpha: 0.15),
    );
  }
}

class _PolicyRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String badgeText;
  final Color badgeColor;
  final String title;
  final String description;

  const _PolicyRow({
    required this.icon,
    required this.iconColor,
    required this.badgeText,
    required this.badgeColor,
    required this.title,
    required this.description,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: badgeColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        badgeText,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: badgeColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  description,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
