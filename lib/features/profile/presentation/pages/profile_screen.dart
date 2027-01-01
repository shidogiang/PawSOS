import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:paw_sos/core/utils/image_compress_helper.dart';
import 'package:paw_sos/core/utils/security_helpers.dart';
import 'package:paw_sos/core/widgets/app_network_image.dart';
import 'package:paw_sos/features/auth/presentation/pages/login_screen.dart';
import 'package:paw_sos/features/dispute/presentation/widgets/report_dispute_sheet.dart';
import 'package:paw_sos/features/profile/data/models/trust_policy_config_model.dart';
import 'package:paw_sos/features/profile/presentation/bloc/profile_bloc.dart';
import 'package:paw_sos/features/profile/presentation/bloc/profile_event.dart';
import 'package:paw_sos/features/profile/presentation/bloc/profile_state.dart';
import 'package:paw_sos/features/profile/presentation/bloc/trust_policy_bloc.dart';
import 'package:paw_sos/features/profile/presentation/pages/settings_screen.dart';
import 'package:paw_sos/features/profile/presentation/pages/trust_policy_screen.dart';
import 'package:paw_sos/features/profile/presentation/pages/trust_score_history_screen.dart';
import 'package:paw_sos/features/vet_clinic/presentation/pages/vet_clinics_screen.dart';
import 'package:paw_sos/screen/start/profile/kyc_screen.dart';
import '../../../auth/presentation/bloc/auth_bloc.dart';
import '../../../auth/presentation/bloc/auth_event.dart';
import '../../../auth/presentation/bloc/auth_state.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    context.read<ProfileBloc>().add(LoadProfileData());
    try {
      context.read<TrustPolicyBloc>().add(const LoadTrustPolicyConfig());
    } catch (_) {}
  }

  TrustPolicyConfigModel _currentPolicy(BuildContext context) {
    try {
      return context.watch<TrustPolicyBloc>().state.config;
    } catch (_) {
      return const TrustPolicyConfigModel();
    }
  }

  Future<void> _reloadProfile() async {
    final bloc = context.read<ProfileBloc>();
    bloc.add(LoadProfileData());
    try {
      context.read<TrustPolicyBloc>().add(const LoadTrustPolicyConfig());
    } catch (_) {}
    await bloc.stream
        .firstWhere((s) => s is ProfileLoaded || s is ProfileError)
        .timeout(const Duration(seconds: 8), onTimeout: () => bloc.state);
  }

  Future<void> _pickAndUploadAvatar() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Đổi ảnh đại diện',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined),
                title: const Text('Chụp ảnh trực tiếp'),
                onTap: () => Navigator.pop(ctx, ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Chọn từ thư viện'),
                onTap: () => Navigator.pop(ctx, ImageSource.gallery),
              ),
            ],
          ),
        ),
      ),
    );

    if (source == null) return;

    try {
      final XFile? picked = await _picker.pickImage(
        source: source,
        preferredCameraDevice: CameraDevice.front,
        imageQuality: 90,
      );
      if (picked == null) return;

      final rawFile = File(picked.path);
      final compressed = await ImageCompressHelper.compressImage(rawFile);
      if (mounted) {
        context.read<ProfileBloc>().add(UpdateAvatarRequested(compressed ?? rawFile));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Không thể mở ảnh: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _handleLogout(BuildContext context) {
    context.read<AuthBloc>().add(AuthLogoutRequested());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return MultiBlocListener(
      listeners: [
        BlocListener<AuthBloc, AuthState>(
          listener: (context, state) {
            if (state is AuthUnauthenticated) {
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (_) => const LoginScreen()),
                (route) => false,
              );
            }
          },
        ),
        BlocListener<ProfileBloc, ProfileState>(
          listenWhen: (prev, curr) =>
              curr is ProfileLoaded &&
              curr.feedbackMessage != null &&
              (prev is! ProfileLoaded || prev.feedbackMessage != curr.feedbackMessage),
          listener: (context, state) {
            if (state is ProfileLoaded && state.feedbackMessage != null) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(state.feedbackMessage!),
                  backgroundColor: state.isFeedbackError ? Colors.red : Colors.green,
                ),
              );
              context.read<ProfileBloc>().add(ClearProfileFeedback());
            }
          },
        ),
      ],
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        body: BlocBuilder<ProfileBloc, ProfileState>(
          builder: (context, state) {
            if (state is ProfileLoading) {
              return Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircularProgressIndicator(color: theme.colorScheme.primary),
                    const SizedBox(height: 16),
                    Text(
                      'Đang đồng bộ hồ sơ...',
                      style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              );
            }

            if (state is ProfileError) {
              return RefreshIndicator(
                onRefresh: _reloadProfile,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(24),
                  children: [
                    const SizedBox(height: 120),
                    const Icon(Icons.error_outline, color: Colors.red, size: 48),
                    const SizedBox(height: 12),
                    Text(
                      'Lỗi tải hồ sơ: ${state.message}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.red),
                    ),
                    const SizedBox(height: 16),
                    Center(
                      child: OutlinedButton.icon(
                        onPressed: _reloadProfile,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Thử lại'),
                      ),
                    ),
                  ],
                ),
              );
            }

            if (state is ProfileLoaded) {
              return RefreshIndicator(
                onRefresh: _reloadProfile,
                child: _buildProfileContent(context, state),
              );
            }

            return const SizedBox.shrink();
          },
        ),
      ),
    );
  }

  Widget _buildProfileContent(BuildContext context, ProfileLoaded data) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    Color badgeColor;
    IconData badgeIcon;
    String badgeText;

    if (data.accountStatus == 'banned') {
      badgeColor = Colors.red;
      badgeIcon = Icons.block;
      badgeText = 'Tài khoản bị khóa';
    } else if (data.accountStatus == 'suspended') {
      badgeColor = Colors.orange;
      badgeIcon = Icons.pause_circle_filled;
      badgeText = 'Đang bị đình chỉ';
    } else if (data.role == 'admin') {
      badgeColor = Colors.deepPurple;
      badgeIcon = Icons.admin_panel_settings;
      badgeText = 'Quản trị viên';
    } else if (data.role == 'rescuer' && data.isKycVerified) {
      badgeColor = Colors.green;
      badgeIcon = Icons.shield;
      badgeText = 'Bậc Hiệp Sĩ';
    } else {
      badgeColor = Colors.blue;
      badgeIcon = Icons.person;
      badgeText = 'Người báo cáo';
    }

    String kycSubtitle;
    Color kycSubtitleColor;
    switch (data.kycStatus) {
      case 'verified':
        kycSubtitle = 'Đã xác minh an toàn';
        kycSubtitleColor = Colors.green;
        break;
      case 'pending':
        kycSubtitle = 'Đang chờ Admin xét duyệt...';
        kycSubtitleColor = Colors.orange;
        break;
      case 'rejected':
        kycSubtitle = data.latestKycRejectionReason != null &&
                data.latestKycRejectionReason!.isNotEmpty
            ? 'Bị từ chối: ${data.latestKycRejectionReason}'
            : 'Bị từ chối — Chạm để nộp lại';
        kycSubtitleColor = Colors.red;
        break;
      default:
        kycSubtitle = 'Chưa xác thực — Nộp CCCD để nhận ca';
        kycSubtitleColor = Colors.blue;
    }

    final minRescueScore = _currentPolicy(context).minTrustScoreToRescue;
    String privilegeText;
    final scoreColor = data.trustScore >= minRescueScore ? Colors.green : Colors.red;
    if (data.accountStatus != 'active') {
      privilegeText = 'Tài khoản đang bị hạn chế quyền hoạt động do chế tài bảo mật.';
    } else if (data.isKycVerified && data.trustScore >= minRescueScore) {
      privilegeText = 'Quyền lợi: Đủ điều kiện nhận ca cứu hộ & mở khóa GPS thật.';
    } else if (!data.isKycVerified) {
      privilegeText = 'Hoàn tất KYC và đạt ≥ $minRescueScore điểm để mở khóa quyền nhận ca cứu hộ.';
    } else {
      privilegeText = 'Điểm tín nhiệm dưới $minRescueScore: Tạm bị hạn chế nhận ca cứu hộ mới.';
    }

    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Container(
                height: 175,
                width: double.infinity,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.red.shade500, Colors.red.shade600],
                  ),
                  borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
                ),
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Tài khoản',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.2),
                            shape: BoxShape.circle,
                          ),
                          child: IconButton(
                            tooltip: 'Cài đặt',
                            icon: const Icon(Icons.settings, color: Colors.white, size: 20),
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => const SettingsScreen()),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: -50,
                child: GestureDetector(
                  onTap: data.isUploadingAvatar ? null : _pickAndUploadAvatar,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: theme.cardColor,
                        ),
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: data.isKycVerified ? Colors.amber : theme.dividerColor,
                              width: 3,
                            ),
                          ),
                          child: CircleAvatar(
                            radius: 46,
                            backgroundColor: theme.colorScheme.primaryContainer,
                            backgroundImage: AppNetworkImage.isValidHttpUrl(data.avatarUrl)
                                ? NetworkImage(data.avatarUrl!)
                                : null,
                            onBackgroundImageError: AppNetworkImage.isValidHttpUrl(data.avatarUrl)
                                ? (_, _) {}
                                : null,
                            child: data.isUploadingAvatar
                                ? const CircularProgressIndicator(strokeWidth: 2.5)
                                : (!AppNetworkImage.isValidHttpUrl(data.avatarUrl))
                                    ? Text(
                                        data.displayName.isNotEmpty
                                            ? data.displayName[0].toUpperCase()
                                            : 'P',
                                        style: TextStyle(
                                          fontSize: 32,
                                          fontWeight: FontWeight.bold,
                                          color: theme.colorScheme.onPrimaryContainer,
                                        ),
                                      )
                                    : null,
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: 2,
                        right: 2,
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary,
                            shape: BoxShape.circle,
                            border: Border.all(color: theme.cardColor, width: 2),
                          ),
                          child: const Icon(Icons.camera_alt, color: Colors.white, size: 15),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                const SizedBox(height: 60),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        data.displayName,
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (data.isKycVerified) ...[
                      const SizedBox(width: 6),
                      const Icon(Icons.verified, color: Colors.blue, size: 20),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${data.phoneNumber.isNotEmpty ? '${PhoneNormalizer.maskPhone(data.phoneNumber)} • ' : ''}Thành viên từ ${data.joinDate}',
                  style: TextStyle(fontSize: 13, color: theme.colorScheme.onSurfaceVariant),
                ),

                if (data.accountStatus != 'active') ...[
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.red.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.red.withValues(alpha: 0.35)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.gpp_bad, color: Colors.red),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            data.accountStatus == 'banned'
                                ? 'Tài khoản này đã bị KHÓA VĨNH VIỄN bởi hệ thống bảo mật.'
                                : 'Tài khoản đang bị ĐÌNH CHỈ${data.suspendedUntil != null ? ' đến ${data.suspendedUntil!.toLocal().toString().substring(0, 16)}' : ''}.',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.red,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 20),

                // Card Điểm Tín Nhiệm
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: theme.cardColor,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: theme.dividerColor.withValues(alpha: 0.12)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'ĐIỂM TÍN NHIỆM',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: theme.colorScheme.onSurfaceVariant,
                                  letterSpacing: 1,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  Text(
                                    data.trustScore.toString(),
                                    style: TextStyle(
                                      fontSize: 28,
                                      fontWeight: FontWeight.w900,
                                      color: scoreColor,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '/ 200',
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: badgeColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: badgeColor.withValues(alpha: 0.3)),
                            ),
                            child: Row(
                              children: [
                                Icon(badgeIcon, size: 14, color: badgeColor),
                                const SizedBox(width: 6),
                                Text(
                                  badgeText,
                                  style: TextStyle(
                                    color: badgeColor,
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: (data.trustScore / 200).clamp(0.0, 1.0),
                          minHeight: 8,
                          backgroundColor: theme.dividerColor.withValues(alpha: 0.18),
                          color: scoreColor,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Icon(
                            Icons.info_outline,
                            size: 14,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              privilegeText,
                              style: TextStyle(
                                fontSize: 11,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Khối Thống Kê
                Row(
                  children: [
                    _buildStatBox(
                      context,
                      icon: Icons.volunteer_activism,
                      iconColor: Colors.red,
                      value: data.rescuedCount.toString(),
                      label: 'Đã Cứu',
                    ),
                    const SizedBox(width: 12),
                    _buildStatBox(
                      context,
                      icon: Icons.campaign,
                      iconColor: Colors.blue,
                      value: data.reportedCount.toString(),
                      label: 'Báo Cáo',
                    ),
                    const SizedBox(width: 12),
                    _buildStatBox(
                      context,
                      icon: Icons.home,
                      iconColor: Colors.purple,
                      value: data.adoptedCount.toString(),
                      label: 'Nhận Nuôi',
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // Danh sách chức năng tinh gọn (không nút chết)
                Container(
                  decoration: BoxDecoration(
                    color: theme.cardColor,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: theme.dividerColor.withValues(alpha: 0.12)),
                  ),
                  child: Column(
                    children: [
                      _buildMenuItem(
                        context,
                        icon: Icons.badge,
                        iconColor: Colors.blue,
                        title: 'Xác thực CCCD (KYC)',
                        subtitle: kycSubtitle,
                        subtitleColor: kycSubtitleColor,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const KycScreen()),
                          ).then((_) {
                            if (context.mounted) {
                              context.read<ProfileBloc>().add(LoadProfileData());
                            }
                          });
                        },
                      ),
                      _buildDivider(context),
                      _buildMenuItem(
                        context,
                        icon: Icons.history,
                        iconColor: Colors.teal,
                        title: 'Lịch sử Trừ/Cộng điểm',
                        subtitle: 'Xem chi tiết điểm tín nhiệm & chế tài',
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const TrustScoreHistoryScreen(),
                          ),
                        ),
                      ),
                      _buildDivider(context),
                      _buildMenuItem(
                        context,
                        icon: Icons.policy_outlined,
                        iconColor: Colors.indigo,
                        title: 'Quy định & Chế tài Điểm uy tín',
                        subtitle: 'Điều khoản cộng thưởng, trừ điểm & ngưỡng khóa tài khoản',
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const TrustPolicyScreen(),
                          ),
                        ),
                      ),
                      _buildDivider(context),
                      _buildMenuItem(
                        context,
                        icon: Icons.local_hospital_outlined,
                        iconColor: Colors.amber.shade800,
                        title: 'Trạm thú y gần đây & Đã lưu',
                        subtitle: 'Tìm phòng khám đang mở qua Google & lưu hotline',
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const VetClinicsScreen(),
                          ),
                        ),
                      ),
                      _buildDivider(context),
                      _buildMenuItem(
                        context,
                        icon: Icons.flag_outlined,
                        iconColor: Colors.deepOrange,
                        title: 'Khiếu nại vi phạm đã gửi',
                        subtitle: 'Theo dõi kết quả xác minh từ Admin Portal',
                        onTap: () => showMyDisputesSheet(context),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Đăng Xuất
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => _handleLogout(context),
                    icon: const Icon(Icons.logout, color: Colors.red),
                    label: const Text(
                      'Đăng xuất',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.red),
                    ),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.red.withValues(alpha: isDark ? 0.14 : 0.06),
                      side: BorderSide(color: Colors.red.withValues(alpha: 0.25)),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                  ),
                ),
                const SizedBox(height: 36),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStatBox(
    BuildContext context, {
    required IconData icon,
    required Color iconColor,
    required String value,
    required String label,
  }) {
    final theme = Theme.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: theme.cardColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: theme.dividerColor.withValues(alpha: 0.12)),
        ),
        child: Column(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: iconColor),
            ),
            const SizedBox(height: 8),
            Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, height: 1)),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMenuItem(
    BuildContext context, {
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    Color? subtitleColor,
    VoidCallback? onTap,
  }) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: iconColor, size: 18),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: subtitleColor ?? theme.colorScheme.onSurfaceVariant,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: theme.colorScheme.onSurfaceVariant, size: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildDivider(BuildContext context) {
    return Divider(
      height: 1,
      thickness: 1,
      color: Theme.of(context).dividerColor.withValues(alpha: 0.12),
      indent: 68,
    );
  }
}
