import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';

import 'package:paw_sos/core/location/location_service.dart';
import 'package:paw_sos/core/utils/image_compress_helper.dart';
import 'package:paw_sos/core/widgets/app_network_image.dart';
import 'package:paw_sos/features/adoption/presentation/bloc/adoption_bloc.dart';
import 'package:paw_sos/features/adoption/presentation/bloc/adoption_event.dart';
import 'package:paw_sos/features/profile/data/models/trust_policy_config_model.dart';
import 'package:paw_sos/features/profile/presentation/bloc/profile_bloc.dart';
import 'package:paw_sos/features/profile/presentation/bloc/profile_event.dart';
import 'package:paw_sos/features/profile/presentation/bloc/trust_policy_bloc.dart';
import 'package:paw_sos/features/rescue/presentation/bloc/rescue_bloc.dart';
import 'package:paw_sos/features/report/data/models/animal_report_model.dart';
import 'package:paw_sos/features/rescue/presentation/bloc/rescue_event.dart';
import 'package:paw_sos/features/rescue/presentation/bloc/rescue_state.dart';

class RescueConfirmationScreen extends StatefulWidget {
  final AnimalReportModel mission;
  final LatLng? exactTargetLocation;
  final LatLng? initialRescuerLocation;

  const RescueConfirmationScreen({
    super.key,
    required this.mission,
    this.exactTargetLocation,
    this.initialRescuerLocation,
  });

  @override
  State<RescueConfirmationScreen> createState() => _RescueConfirmationScreenState();
}

class _RescueConfirmationScreenState extends State<RescueConfirmationScreen> with SingleTickerProviderStateMixin {
  File? _photoFile;
  final ImagePicker _picker = ImagePicker();

  String _selectedStatus = 'Thành công';
  final TextEditingController _noteCtrl = TextEditingController();

  LatLng? _currentRescuerLocation;
  bool _isVerifyingGps = false;

  late AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _currentRescuerLocation = widget.initialRescuerLocation;
    _pulseController = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat();
    if (_currentRescuerLocation == null) {
      _refreshArrivalGps();
    }
  }

  TrustPolicyConfigModel _currentPolicy(BuildContext context, {bool listen = false}) {
    try {
      return listen
          ? context.watch<TrustPolicyBloc>().state.config
          : context.read<TrustPolicyBloc>().state.config;
    } catch (_) {
      return const TrustPolicyConfigModel();
    }
  }

  double? get _currentDistanceMeters {
    if (_currentRescuerLocation == null || widget.exactTargetLocation == null) return null;
    return const Distance().as(
      LengthUnit.Meter,
      _currentRescuerLocation!,
      widget.exactTargetLocation!,
    );
  }

  Future<LatLng?> _refreshArrivalGps() async {
    if (_isVerifyingGps) return _currentRescuerLocation;
    setState(() => _isVerifyingGps = true);
    try {
      final res = await LocationService.instance.getCurrentLocation(
        highAccuracy: true,
        forceRefresh: true,
      );
      if (res.isSuccess && res.position != null) {
        final loc = LatLng(res.position!.latitude, res.position!.longitude);
        if (mounted) setState(() => _currentRescuerLocation = loc);
        return loc;
      }
      return _currentRescuerLocation;
    } finally {
      if (mounted) setState(() => _isVerifyingGps = false);
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _openCamera() async {
    try {
      final XFile? photo = await _picker.pickImage(
        source: ImageSource.camera, imageQuality: 100,
      );
      if (photo != null) {
        File originalFile = File(photo.path);
        File? compressedFile = await ImageCompressHelper.compressImage(originalFile);
        if (!mounted) return;
        setState(() => _photoFile = compressedFile ?? originalFile);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Lỗi mở Camera')));
    }
  }

  Future<void> _submitConfirmation() async {
    if (_photoFile == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng chụp ảnh minh chứng!'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    // Luôn xác minh lại tọa độ GPS thực tế trước khi gửi RPC lên CSDL (yêu cầu <= 30m)
    final liveLoc = await _refreshArrivalGps();
    if (!mounted) return;

    final maxDist = _currentPolicy(context).completeMissionMaxDistanceMeters;
    if (liveLoc == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Không thể xác minh vị trí GPS hiện tại. Hãy bật GPS và đứng trong bán kính $maxDist m quanh ca cứu hộ!',
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    if (widget.exactTargetLocation != null) {
      final distMeters = const Distance().as(
        LengthUnit.Meter,
        liveLoc,
        widget.exactTargetLocation!,
      );
      if (distMeters > maxDist) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Bạn đang cách hiện trường ${distMeters.round()} m (vượt quá giới hạn $maxDist m). Không thể xác nhận hoàn tất từ xa!',
            ),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }
    }

    context.read<RescueBloc>().add(
          CompleteMission(
            widget.mission.id,
            _photoFile,
            _selectedStatus,
            _noteCtrl.text,
            rescuerLat: liveLoc.latitude,
            rescuerLng: liveLoc.longitude,
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<RescueBloc, RescueState>(
      listenWhen: (prev, curr) => prev.actionNonce != curr.actionNonce,
      listener: (context, state) {
        if (ModalRoute.of(context)?.isCurrent != true) return;

        if (state.actionStatus == RescueActionStatus.completed &&
            state.lastActionReportId == widget.mission.id) {
          final msg = _selectedStatus == 'Thành công'
              ? 'Tuyệt vời! Đã hoàn tất cứu hộ (+10 điểm tín nhiệm) & khởi tạo theo dõi nhận nuôi 4 tuần.'
              : 'Đã ghi nhận kết quả cứu hộ ("$_selectedStatus"). Cảm ơn bạn đã hỗ trợ!';
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(msg), backgroundColor: Colors.green),
          );
          final rescueBloc = context.read<RescueBloc>();
          final adoptionBloc = context.read<AdoptionBloc>();
          final profileBloc = context.read<ProfileBloc>();
          rescueBloc.add(ClearRescueActionFeedback());
          rescueBloc.add(LoadRadarReports());
          adoptionBloc.add(LoadMyTrackings());
          profileBloc.add(LoadProfileData());
          Navigator.of(context).popUntil((route) => route.isFirst);
        } else if (state.actionStatus == RescueActionStatus.error &&
            state.actionMessage != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(state.actionMessage!), backgroundColor: Colors.red),
          );
          context.read<RescueBloc>().add(ClearRescueActionFeedback());
        }
      },
      builder: (context, state) {
        final isSubmitting = state.isCompleting;

        final theme = Theme.of(context);
        return Scaffold(
          backgroundColor: theme.scaffoldBackgroundColor,
          appBar: AppBar(
            backgroundColor: theme.cardColor, elevation: 0,
            leading: IconButton(icon: const Icon(Icons.arrow_back_ios_new, size: 20), onPressed: () => Navigator.pop(context)),
            title: const Text('Báo cáo kết quả', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            centerTitle: true,
          ),
          body: Stack(
            children: [
              GestureDetector(
                onTap: () => FocusScope.of(context).unfocus(),
                child: RefreshIndicator(
                  onRefresh: () async {
                    context.read<RescueBloc>().add(LoadRadarReports());
                    await Future.delayed(const Duration(milliseconds: 300));
                  },
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: 100),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildMissionSummary(),
                        const SizedBox(height: 12),
                        _buildArrivalGpsBanner(),
                        const SizedBox(height: 16),
                        _buildCameraSection(),
                        const SizedBox(height: 16),
                        _buildResultSelection(),
                        const SizedBox(height: 16),
                        _buildNoteSection(),
                      ],
                    ),
                  ),
                ),
              ),

              Positioned(
                left: 0, right: 0, bottom: 0,
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: theme.cardColor,
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), offset: const Offset(0, -5), blurRadius: 10)],
                  ),
                  child: SafeArea(
                    child: ElevatedButton.icon(
                      onPressed: (isSubmitting || _isVerifyingGps) ? null : _submitConfirmation,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green.shade600, foregroundColor: Colors.white,
                        disabledBackgroundColor: theme.brightness == Brightness.dark
                            ? Colors.white12
                            : Colors.grey.shade300,
                        padding: const EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      icon: isSubmitting ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : const Icon(Icons.verified),
                      label: Text(isSubmitting ? 'Đang cập nhật...' : 'HOÀN TẤT NHIỆM VỤ', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMissionSummary() {
    return Container(
      color: Theme.of(context).cardColor, padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          AppNetworkImage(
            url: widget.mission.imageUrl,
            width: 60,
            height: 60,
            borderRadius: BorderRadius.circular(8),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.mission.title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 4),
                Text('Mã ca: #${widget.mission.id.substring(0, 8)}', style: const TextStyle(color: Colors.grey, fontSize: 12)),
              ],
            ),
          )
        ],
      ),
    );
  }

  Widget _buildArrivalGpsBanner() {
    final maxDist = _currentPolicy(context, listen: true).completeMissionMaxDistanceMeters;
    final dist = _currentDistanceMeters;
    final isOk = _currentRescuerLocation != null && (dist == null || dist <= maxDist);
    final bannerColor = isOk ? Colors.green : Colors.red;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bannerColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: bannerColor.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(
            isOk ? Icons.verified_user_rounded : Icons.gps_off_rounded,
            color: bannerColor,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _isVerifyingGps
                  ? 'Đang xác minh khoảng cách GPS thực tế...'
                  : dist != null
                      ? (isOk
                          ? 'Đã xác minh hiện trường: cách mục tiêu ${dist.round()} m (≤ $maxDist m).'
                          : 'Quá xa hiện trường: cách ${dist.round()} m (yêu cầu ≤ $maxDist m).')
                      : (_currentRescuerLocation != null
                          ? 'Đã ghi nhận GPS hiện tại — CSDL sẽ đối chiếu bán kính ≤ $maxDist m khi gửi.'
                          : 'Chưa có GPS hiện tại (bắt buộc ≤ $maxDist m để hoàn tất).'),
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: bannerColor),
            ),
          ),
          TextButton(
            onPressed: _isVerifyingGps ? null : _refreshArrivalGps,
            child: const Text('Đo lại', style: TextStyle(fontSize: 12)),
          ),
        ],
      ),
    );
  }

  Widget _buildCameraSection() {
    final theme = Theme.of(context);
    return Container(
      color: theme.cardColor, padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Ảnh minh chứng', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
              Text('* Bắt buộc', style: TextStyle(fontSize: 12, color: Colors.red, fontWeight: FontWeight.w500)),
            ],
          ),
          const SizedBox(height: 12),
          GestureDetector(
            onTap: _openCamera,
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: Container(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: theme.dividerColor.withValues(alpha: 0.35), style: BorderStyle.solid),
                  image: _photoFile != null ? DecorationImage(image: FileImage(_photoFile!), fit: BoxFit.cover) : null,
                ),
                child: _photoFile == null
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          AnimatedBuilder(
                            animation: _pulseController,
                            builder: (context, child) => Container(
                              width: 60, height: 60,
                              decoration: BoxDecoration(
                                color: Colors.blue.withValues(
                                  alpha: theme.brightness == Brightness.dark ? 0.22 : 0.12,
                                ),
                                shape: BoxShape.circle,
                                boxShadow: [BoxShadow(color: Colors.blue.withValues(alpha: (1 - _pulseController.value) * 0.5), spreadRadius: _pulseController.value * 15)],
                              ),
                              child: Icon(Icons.camera_alt, color: Colors.blue.shade400, size: 30),
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Text('Chạm để chụp ảnh hiện trường', style: TextStyle(fontWeight: FontWeight.w500)),
                        ],
                      )
                    : Container(
                        alignment: Alignment.bottomRight, padding: const EdgeInsets.all(8),
                        child: CircleAvatar(backgroundColor: Colors.black54, child: IconButton(icon: const Icon(Icons.refresh, color: Colors.white), onPressed: () => setState(() => _photoFile = null))),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultSelection() {
    final statuses = [
      {'label': 'Thành công', 'icon': Icons.favorite, 'color': Colors.green},
      {'label': 'Bé đã bỏ chạy', 'icon': Icons.directions_run, 'color': Colors.orange},
      {'label': 'Đã tử vong', 'icon': Icons.sentiment_very_dissatisfied, 'color': Colors.grey},
    ];

    final theme = Theme.of(context);
    return Container(
      color: theme.cardColor, padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Kết quả cứu hộ', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Column(
            children: statuses.map((s) {
              final isSelected = _selectedStatus == s['label'];
              final color = s['color'] as Color;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: InkWell(
                  onTap: () => setState(() => _selectedStatus = s['label'] as String),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isSelected ? color.withValues(alpha: 0.14) : theme.scaffoldBackgroundColor,
                      border: Border.all(color: isSelected ? color : theme.dividerColor.withValues(alpha: 0.35)),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(s['icon'] as IconData, color: isSelected ? color : theme.colorScheme.onSurfaceVariant),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            s['label'] as String,
                            style: TextStyle(
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                              color: isSelected ? color : theme.colorScheme.onSurface,
                            ),
                          ),
                        ),
                        if (isSelected) Icon(Icons.check_circle, color: color),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildNoteSection() {
    final theme = Theme.of(context);
    return Container(
      color: theme.cardColor, padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Ghi chú thêm (Tùy chọn)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          TextField(
            controller: _noteCtrl, maxLines: 3,
            decoration: InputDecoration(
              hintText: 'Nhập tình trạng chi tiết của bé (vết thương, phản ứng)...',
              hintStyle: TextStyle(color: theme.colorScheme.onSurfaceVariant, fontSize: 13),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: theme.dividerColor.withValues(alpha: 0.35))),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Colors.green)),
            ),
          )
        ],
      ),
    );
  }
}