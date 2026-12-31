
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:http/http.dart' as http;
import 'package:paw_sos/core/location/location_service.dart';
import 'package:paw_sos/core/utils/external_launcher.dart';
import 'package:paw_sos/core/widgets/app_map_tile_layer.dart';
import 'package:paw_sos/features/rescue/presentation/bloc/rescue_bloc.dart';
import 'package:paw_sos/features/rescue/presentation/bloc/rescue_event.dart';
import 'package:paw_sos/features/rescue/presentation/bloc/rescue_state.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../report/data/models/animal_report_model.dart';
import 'package:paw_sos/features/dispute/presentation/widgets/report_dispute_sheet.dart';
import 'package:paw_sos/features/message/presentation/pages/chat_screen.dart';
import 'package:paw_sos/features/profile/data/models/trust_policy_config_model.dart';
import 'package:paw_sos/features/profile/presentation/bloc/profile_bloc.dart';
import 'package:paw_sos/features/profile/presentation/bloc/profile_event.dart';
import 'package:paw_sos/features/profile/presentation/bloc/trust_policy_bloc.dart';
import 'package:paw_sos/screen/main_function/contact/call_screen.dart';
import 'rescue_confirmation_screen.dart';

class ActiveRescueScreen extends StatefulWidget {
  final AnimalReportModel mission;
  final LatLng? initialStartLocation;

  const ActiveRescueScreen({
    super.key,
    required this.mission,
    this.initialStartLocation,
  });

  @override
  State<ActiveRescueScreen> createState() => _ActiveRescueScreenState();
}

class _ActiveRescueScreenState extends State<ActiveRescueScreen> {
  static const LatLng _defaultMapCenter = LatLng(10.762622, 106.660172);
  final MapController _mapController = MapController();

  LatLng? _startLocation;
  LatLng? _rescuerLocation;
  LatLng? _animalExactLocation;
  List<LatLng> _routePoints = [];

  bool _isLoading = true;
  bool _isCheckingCancelGps = false;
  bool _isCheckingArrivalGps = false;
  String _distanceStr = 'Đang tính...';
  String _durationStr = '-- phút';
  String _reporterName = 'Người báo cáo';
  String? _reporterPhone;
  StreamSubscription<Position>? _positionSub;

  double? get _directDistanceMeters {
    if (_rescuerLocation == null || _animalExactLocation == null) return null;
    return const Distance().as(
      LengthUnit.Meter,
      _rescuerLocation!,
      _animalExactLocation!,
    );
  }

  String _formatMeters(double meters) {
    if (meters >= 1000) return '${(meters / 1000).toStringAsFixed(1)} km';
    return '${meters.round()} m';
  }

  @override
  void initState() {
    super.initState();
    // Khôi phục tọa độ ban đầu lúc nhận ca từ tham số / DB / bộ nhớ RescueBloc
    if (widget.initialStartLocation != null) {
      _startLocation = widget.initialStartLocation;
    } else if (widget.mission.rescuerStartLat != null &&
        widget.mission.rescuerStartLng != null) {
      _startLocation = LatLng(
        widget.mission.rescuerStartLat!,
        widget.mission.rescuerStartLng!,
      );
    } else {
      _startLocation = context
          .read<RescueBloc>()
          .state
          .missionStartLocations[widget.mission.id];
    }

    // Nạp cấu hình chế tài động từ system_settings (OBS-01)
    try {
      context.read<TrustPolicyBloc>().add(const LoadTrustPolicyConfig());
    } catch (_) {}

    // Delay 600ms để màn hình trượt ra xong xuôi mới gọi GPS, chống giật lag UI
    Future.delayed(const Duration(milliseconds: 600), () {
      if (mounted) {
        _initializeTacticalMap();
        _startLivePositionTracking();
      }
    });
  }

  @override
  void dispose() {
    _positionSub?.cancel();
    super.dispose();
  }

  void _startLivePositionTracking() {
    _positionSub?.cancel();
    try {
      _positionSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 5,
        ),
      ).listen(
        (pos) {
          if (!mounted) return;
          setState(() {
            _rescuerLocation = LatLng(pos.latitude, pos.longitude);
            _startLocation ??= _rescuerLocation;
          });
        },
        onError: (_) {},
      );
    } catch (_) {}
  }

  Future<void> _handleArrivedTap(BuildContext context) async {
    if (_isCheckingArrivalGps) return;
    setState(() => _isCheckingArrivalGps = true);

    try {
      try {
        context.read<TrustPolicyBloc>().add(const LoadTrustPolicyConfig());
      } catch (_) {}

      final liveResult = await LocationService.instance.getCurrentLocation(
        highAccuracy: true,
        forceRefresh: true,
      );
      if (!mounted) return;

      LatLng? currentLoc = _rescuerLocation;
      if (liveResult.isSuccess && liveResult.position != null) {
        currentLoc = LatLng(liveResult.position!.latitude, liveResult.position!.longitude);
        setState(() => _rescuerLocation = currentLoc);
      }

      if (!context.mounted) return;
      final maxDist = _currentTrustPolicy(context).completeMissionMaxDistanceMeters;

      if (currentLoc == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              liveResult.errorMessage ??
                  'Không xác định được GPS hiện tại. Vui lòng bật GPS để xác minh bạn đang ở trong bán kính $maxDist m!',
            ),
            backgroundColor: Colors.orange.shade800,
          ),
        );
        return;
      }

      final target = _animalExactLocation;
      if (target != null) {
        final distMeters = const Distance().as(LengthUnit.Meter, currentLoc, target);
        if (distMeters > maxDist) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Bạn còn cách vị trí ca cứu hộ ${_formatMeters(distMeters)} (yêu cầu ≤ $maxDist m). Hãy di chuyển sát hiện trường trước khi bấm "Đã tới nơi"!',
              ),
              backgroundColor: Colors.red.shade700,
              duration: const Duration(seconds: 4),
            ),
          );
          return;
        }
      }

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => RescueConfirmationScreen(
            mission: widget.mission,
            exactTargetLocation: target,
            initialRescuerLocation: currentLoc,
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isCheckingArrivalGps = false);
    }
  }

  Future<void> _initializeTacticalMap() async {
    try {
      // Lấy tọa độ GPS đa tầng (có timeout ngắn + fallback LocationManager trên Android)
      final locResult = await LocationService.instance.getCurrentLocation(
        highAccuracy: true,
        forceRefresh: false,
      );
      if (locResult.isSuccess && locResult.position != null) {
        _rescuerLocation = LatLng(
          locResult.position!.latitude,
          locResult.position!.longitude,
        );
      }

      // Không gán tọa độ cứng Q.10 khi GPS tắt/lỗi để tránh vẽ sai lộ trình hoặc phạt oan khi hủy ca
      if (_rescuerLocation != null) {
        _startLocation ??= _rescuerLocation;
      }

      // Tải thông tin liên hệ thật của Người báo cáo (phục vụ gọi điện / gọi Wi-Fi & chat)
      if (widget.mission.reporterId.isNotEmpty) {
        try {
          final userRow = await Supabase.instance.client
              .from('users')
              .select('full_name, phone_number')
              .eq('id', widget.mission.reporterId)
              .maybeSingle();
          if (userRow != null) {
            final name = userRow['full_name']?.toString().trim();
            final phone = userRow['phone_number']?.toString().trim();
            if (name != null && name.isNotEmpty) _reporterName = name;
            if (phone != null && phone.isNotEmpty) _reporterPhone = phone;
          }
        } catch (e) {
          debugPrint('Lỗi tải thông tin Người báo cáo: $e');
        }
      }

      // Lấy tọa độ thật thú cưng từ bảng chuẩn report_locations_secure
      try {
        final response = await Supabase.instance.client
            .from('report_locations_secure')
            .select('exact_lat, exact_lng')
            .eq('report_id', widget.mission.id)
            .maybeSingle();

        if (response != null && response['exact_lat'] != null && response['exact_lng'] != null) {
          _animalExactLocation = LatLng(
            (response['exact_lat'] as num).toDouble(),
            (response['exact_lng'] as num).toDouble(),
          );
        } else if (widget.mission.noiseLat != null && widget.mission.noiseLng != null) {
          _animalExactLocation = LatLng(widget.mission.noiseLat!, widget.mission.noiseLng!);
        }
      } catch (e) {
        debugPrint("Lỗi RLS Két sắt: $e");
        if (widget.mission.noiseLat != null && widget.mission.noiseLng != null) {
          _animalExactLocation = LatLng(widget.mission.noiseLat!, widget.mission.noiseLng!);
        }
      }

      // vẽ đường đi 
      await _fetchRouteOSRM();

    } catch (e) {
      debugPrint("Lỗi tổng: $e");
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
        Future.delayed(const Duration(milliseconds: 300), () {
          if (mounted) _fitMapBounds();
        });
      }
    }
  }

  Future<void> _fetchRouteOSRM() async {
    if (_rescuerLocation == null || _animalExactLocation == null) return;

    final start = '${_rescuerLocation!.longitude},${_rescuerLocation!.latitude}';
    final end = '${_animalExactLocation!.longitude},${_animalExactLocation!.latitude}';
    
    final url = Uri.parse('https://router.project-osrm.org/route/v1/driving/$start;$end?overview=full&geometries=geojson');

    try {
      final response = await http.get(url).timeout(const Duration(seconds: 6));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final routes = data['routes'] as List;
        
        if (routes.isNotEmpty) {
          final geometry = routes[0]['geometry']['coordinates'] as List;
          _routePoints = geometry.map((coord) => LatLng(coord[1], coord[0])).toList();
          
          final distance = routes[0]['distance'] as num; 
          final duration = routes[0]['duration'] as num; 
          
          if (mounted) {
            setState(() {
              _distanceStr = distance > 1000 ? '${(distance / 1000).toStringAsFixed(1)} km' : '${distance.toStringAsFixed(0)} m';
              _durationStr = '${(duration / 60).ceil()} phút';
            });
          }
        }
      }
    } catch(e) {
      debugPrint("Lỗi OSRM: $e");
    }
  }

  void _fitMapBounds() {
    if (_routePoints.isEmpty || _isLoading) return;
    final bounds = LatLngBounds.fromPoints(_routePoints);
    _mapController.move(bounds.center, 14.5); 
  }

  Future<void> _launchGoogleMaps() async {
    if (_animalExactLocation == null) return;
    final ok = await ExternalLauncher.openGoogleMapsDirections(
      destLat: _animalExactLocation!.latitude,
      destLng: _animalExactLocation!.longitude,
    );
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Không thể mở Google Maps trên máy này')),
      );
    }
  }

  Future<LatLng?> _captureCurrentLocationForCancel() async {
    try {
      final result = await LocationService.instance.getCurrentLocation(
        highAccuracy: true,
        forceRefresh: true,
      );
      if (result.isSuccess && result.position != null) {
        return LatLng(result.position!.latitude, result.position!.longitude);
      }
    } catch (e) {
      debugPrint('Lỗi lấy GPS live lúc hủy: $e');
    }
    // Chỉ fallback về vị trí GPS thật đã định vị trong phiên (nếu có); tuyệt đối không dùng tọa độ cứng Q.10
    return _rescuerLocation;
  }

  Future<void> _showCancelDialog(BuildContext context) async {
    if (_isCheckingCancelGps) return;
    setState(() => _isCheckingCancelGps = true);

    // Làm mới cấu hình chế tài động từ system_settings song song lúc đo GPS (OBS-01)
    try {
      context.read<TrustPolicyBloc>().add(const LoadTrustPolicyConfig());
    } catch (_) {}

    // Tự động lấy vị trí GPS thật hiện tại của Hiệp sĩ trước khi hủy cứu hộ
    final currentCancelLocation = await _captureCurrentLocationForCancel();
    if (!mounted) return;
    setState(() {
      _isCheckingCancelGps = false;
      if (currentCancelLocation != null) {
        _rescuerLocation = currentCancelLocation;
      }
    });

    if (!context.mounted) return;
    final policy = _currentTrustPolicy(context);
    final thresholdMeters = policy.cancelEnRouteThresholdMeters;
    final penaltyPoints = policy.cancelEnRoutePenaltyPoints;

    final startLoc = _startLocation ?? currentCancelLocation;
    final hasValidCoords = startLoc != null && currentCancelLocation != null;
    final movedMeters = hasValidCoords
        ? const Distance().as(
            LengthUnit.Meter,
            startLoc,
            currentCancelLocation,
          )
        : 0.0;
    final isEnRoute = hasValidCoords && movedMeters >= thresholdMeters;
    final reasonCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) {
        final dialogTheme = Theme.of(ctx);
        final isDark = dialogTheme.brightness == Brightness.dark;
        return AlertDialog(
          title: Row(
            children: [
              Icon(
                isEnRoute ? Icons.gpp_bad_rounded : Icons.warning_amber_rounded,
                color: isEnRoute ? Colors.red : Colors.orange,
                size: 28,
              ),
              const SizedBox(width: 8),
              const Expanded(child: Text('Xác minh GPS & Hủy cứu hộ')),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: dialogTheme.colorScheme.surfaceContainerHighest.withValues(alpha: isDark ? 0.65 : 0.8),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: dialogTheme.dividerColor),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ĐỐI CHIẾU VỊ TRÍ TỰ ĐỘNG (ANTI-ABANDON)',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: dialogTheme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        startLoc != null
                            ? '• Xuất phát: ${startLoc.latitude.toStringAsFixed(5)}, ${startLoc.longitude.toStringAsFixed(5)}'
                            : '• Xuất phát: Chưa ghi nhận GPS',
                        style: const TextStyle(fontSize: 12),
                      ),
                      Text(
                        currentCancelLocation != null
                            ? '• Hiện tại:  ${currentCancelLocation.latitude.toStringAsFixed(5)}, ${currentCancelLocation.longitude.toStringAsFixed(5)}'
                            : '• Hiện tại:  Không đo được tín hiệu GPS',
                        style: const TextStyle(fontSize: 12),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        hasValidCoords
                            ? '• Quãng đường đã di chuyển: ${movedMeters.round()} m (ngưỡng: $thresholdMeters m)'
                            : '• Quãng đường: Không thể đo do mất tín hiệu GPS',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: isEnRoute
                              ? (isDark ? Colors.red.shade300 : Colors.red.shade700)
                              : (isDark ? Colors.green.shade300 : Colors.green.shade700),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: (isEnRoute ? Colors.red : Colors.orange).withValues(alpha: isDark ? 0.16 : 0.1),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: (isEnRoute ? Colors.red : Colors.orange).withValues(alpha: isDark ? 0.45 : 0.35),
                    ),
                  ),
                  child: Text(
                    !hasValidCoords
                        ? 'ℹ️ Hiện không lấy được tín hiệu GPS để đo khoảng cách. Hệ thống sẽ không dùng tọa độ giả và chỉ ghi cảnh cáo (0 điểm) rồi mở lại ca trên Radar.'
                        : isEnRoute
                            ? '⚠️ Phát hiện bạn ĐANG ĐI GIỮA ĐƯỜNG (đã di chuyển ${movedMeters.round()} m ≥ ${thresholdMeters}m). Nếu xác nhận hủy, hệ thống sẽ TỰ ĐỘNG TRỪ $penaltyPoints ĐIỂM TÍN NHIỆM và ghi lịch sử chế tài!'
                            : 'ℹ️ Bạn vẫn ở khu vực xuất phát (${movedMeters.round()} m < ${thresholdMeters}m). Hủy ngay lúc này sẽ ghi cảnh cáo (0 điểm) và mở lại ca trên Radar.',
                    style: TextStyle(
                      fontSize: 12,
                      color: isEnRoute
                          ? (isDark ? Colors.red.shade200 : Colors.red.shade900)
                          : (isDark ? Colors.orange.shade200 : Colors.orange.shade900),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: reasonCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Lý do hủy nhiệm vụ (Tùy chọn)',
                    hintText: 'VD: Xe hỏng giữa đường, không liên lạc được...',
                  ),
                ),
              ],
            ),
          ),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('QUAY LẠI', style: TextStyle(color: Colors.grey)),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                context.read<RescueBloc>().add(
                      CancelMissionEvent(
                        widget.mission.id,
                        cancelLat: currentCancelLocation?.latitude,
                        cancelLng: currentCancelLocation?.longitude,
                        fallbackStartLat: startLoc?.latitude,
                        fallbackStartLng: startLoc?.longitude,
                        reason: reasonCtrl.text.trim(),
                      ),
                    );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                minimumSize: const Size(0, 42),
              ),
              child: Text(
                isEnRoute ? 'HỦY ($penaltyPoints ĐIỂM)' : 'ĐỒNG Ý HỦY',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        );
      },
    );
  }

  TrustPolicyConfigModel _currentTrustPolicy(BuildContext context, {bool listen = false}) {
    try {
      return listen
          ? context.watch<TrustPolicyBloc>().state.config
          : context.read<TrustPolicyBloc>().state.config;
    } catch (_) {
      return const TrustPolicyConfigModel();
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<RescueBloc, RescueState>(
      listenWhen: (prev, curr) => prev.actionNonce != curr.actionNonce,
      listener: (context, state) {
        if (ModalRoute.of(context)?.isCurrent != true) return;

        if (state.actionStatus == RescueActionStatus.canceled &&
            state.lastActionReportId == widget.mission.id) {
          final isEnRoute = state.lastCancelResult?.isEnRoute == true;
          final msg = state.actionMessage ?? 'Đã hủy nhiệm vụ!';
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(msg),
              backgroundColor: isEnRoute ? Colors.red.shade700 : Colors.orange,
              duration: const Duration(seconds: 4),
            ),
          );
          final rescueBloc = context.read<RescueBloc>();
          final profileBloc = context.read<ProfileBloc>();
          rescueBloc.add(ClearRescueActionFeedback());
          rescueBloc.add(LoadRadarReports());
          profileBloc.add(LoadProfileData());
          Navigator.pop(context);
        } else if (state.actionStatus == RescueActionStatus.error &&
            state.actionMessage != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Lỗi: ${state.actionMessage!}'),
              backgroundColor: Colors.red,
            ),
          );
          context.read<RescueBloc>().add(ClearRescueActionFeedback());
        }
      },
      child: Scaffold(
        backgroundColor: Colors.grey.shade900,
        body: Stack(
          children: [
            Positioned.fill(
              child: _isLoading 
                  ? const Center(child: CircularProgressIndicator(color: Colors.white))
                  : FlutterMap(
                      mapController: _mapController,
                      options: MapOptions(
                        initialCenter: _rescuerLocation ?? _animalExactLocation ?? _defaultMapCenter,
                        initialZoom: 15.5,
                        backgroundColor: Theme.of(context).brightness == Brightness.dark
                            ? const Color(0xFF1A1E26)
                            : const Color(0xFFE8EEF3),
                      ),
                      children: [
                        AppMapTileLayer.build(),
                        if (_animalExactLocation != null)
                          CircleLayer(
                            circles: [
                              CircleMarker(
                                point: _animalExactLocation!,
                                radius: _currentTrustPolicy(context, listen: true)
                                    .completeMissionMaxDistanceMeters
                                    .toDouble(),
                                useRadiusInMeter: true,
                                color: Colors.green.withValues(alpha: 0.18),
                                borderColor: Colors.green.shade600,
                                borderStrokeWidth: 2,
                              ),
                            ],
                          ),
                        if (_routePoints.isNotEmpty)
                          PolylineLayer(
                            polylines: [
                              Polyline(points: _routePoints, strokeWidth: 5.0, color: Colors.blueAccent.shade400),
                            ],
                          ),
                        MarkerLayer(
                          markers: [
                            if (_rescuerLocation != null)
                              Marker(
                                point: _rescuerLocation!, width: 50, height: 50,
                                child: Container(decoration: BoxDecoration(color: Colors.blue.withValues(alpha: 0.3), shape: BoxShape.circle), child: const Center(child: Icon(Icons.my_location, color: Colors.blue, size: 24))),
                              ),
                            if (_animalExactLocation != null)
                              Marker(
                                point: _animalExactLocation!, width: 76, height: 62,
                                child: Column(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                      decoration: BoxDecoration(color: Colors.red, borderRadius: BorderRadius.circular(4)),
                                      child: Text(
                                        _distanceStr != 'Đang tính...' ? _distanceStr : 'Vị trí bé',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                    const Icon(Icons.location_on, color: Colors.red, size: 40),
                                  ],
                                ),
                              )
                          ],
                        ),
                      ],
                    ),
            ),

            Positioned(
              top: 50, left: 16, right: 16,
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: Theme.of(context).cardColor.withValues(alpha: 0.95),
                    child: _isCheckingCancelGps
                        ? const Padding(
                            padding: EdgeInsets.all(10),
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.red),
                          )
                        : IconButton(
                            tooltip: 'Hủy cứu hộ (đối chiếu GPS)',
                            icon: const Icon(Icons.close, color: Colors.red),
                            onPressed: () => _showCancelDialog(context),
                          ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: Theme.of(context).cardColor.withValues(alpha: 0.95),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.green.shade400),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.directions_run, color: Colors.green), const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('ĐANG TRONG NHIỆM VỤ', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.green, fontSize: 12)),
                                if (!_isLoading)
                                  Text(
                                    'Cách đích $_distanceStr • $_durationStr',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  CircleAvatar(
                    backgroundColor: Theme.of(context).cardColor.withValues(alpha: 0.95),
                    child: IconButton(
                      tooltip: 'Khiếu nại sai GPS / Báo giả',
                      icon: const Icon(Icons.flag_rounded, color: Colors.deepOrange),
                      onPressed: () {
                        showReportDisputeSheet(
                          context,
                          reportId: widget.mission.id,
                          reportTitle: widget.mission.title,
                          accusedUserId: widget.mission.reporterId,
                          accusedLabel: 'Người báo cáo',
                          defaultDisputeType: 'GPS_MISMATCH',
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),

            Positioned(
              bottom: 0, left: 0, right: 0,
              child: Container(
                decoration: BoxDecoration(
                  color: Theme.of(context).cardColor,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                  boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 20, offset: Offset(0, -5))],
                ),
                child: SafeArea(
                  top: false,
                  child: RefreshIndicator(
                    onRefresh: _initializeTacticalMap,
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                      Row(
                        children: [
                          ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.network(widget.mission.imageUrl, width: 50, height: 50, fit: BoxFit.cover)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(widget.mission.title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                const Text('Đã mở khóa tọa độ thật', style: TextStyle(color: Colors.green, fontSize: 12, fontWeight: FontWeight.w500)),
                              ],
                            ),
                          )
                        ],
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                        decoration: BoxDecoration(
                          color: Colors.blue.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.blue.withValues(alpha: 0.25)),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(backgroundColor: Colors.blue.shade200, radius: 18, child: const Icon(Icons.person, color: Colors.white, size: 20)),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Người báo cáo',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Theme.of(context).brightness == Brightness.dark
                                          ? Colors.lightBlue.shade300
                                          : Colors.blue.shade700,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    _reporterName,
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Nhắn tin / Gửi ảnh & GPS',
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ChatScreen(
                                    reporterName: _reporterName,
                                    reportId: widget.mission.id,
                                  ),
                                ),
                              ),
                              icon: const Icon(Icons.chat_bubble_rounded, color: Colors.blue, size: 20),
                              style: IconButton.styleFrom(backgroundColor: Theme.of(context).cardColor, shadowColor: Colors.black12, elevation: 1),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              tooltip: 'Gọi điện / Gọi Wi-Fi',
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => CallScreen(
                                    reporterName: _reporterName,
                                    phoneNumber: _reporterPhone,
                                  ),
                                ),
                              ),
                              icon: const Icon(Icons.phone_in_talk, color: Colors.green, size: 20),
                              style: IconButton.styleFrom(backgroundColor: Theme.of(context).cardColor, shadowColor: Colors.black12, elevation: 1),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _isLoading ? null : _launchGoogleMaps, 
                              icon: const Icon(Icons.directions), label: const Text('Google Maps'),
                              style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16), side: const BorderSide(color: Colors.blue)),
                            )
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Builder(
                              builder: (ctx) {
                                final maxArrival = _currentTrustPolicy(ctx, listen: true)
                                    .completeMissionMaxDistanceMeters;
                                final directDist = _directDistanceMeters;
                                final isWithinRange =
                                    directDist != null && directDist <= maxArrival;
                                final buttonLabel = _isCheckingArrivalGps
                                    ? 'Đang đo GPS...'
                                    : isWithinRange
                                        ? 'Đã tới nơi (${directDist.round()} m)'
                                        : directDist != null
                                            ? 'Cách ${_formatMeters(directDist)} (≤ ${maxArrival}m)'
                                            : 'Đo GPS tới nơi';
                                return ElevatedButton.icon(
                                  onPressed: _isCheckingArrivalGps
                                      ? null
                                      : () => _handleArrivedTap(ctx),
                                  icon: _isCheckingArrivalGps
                                      ? const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            color: Colors.white,
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : Icon(
                                          isWithinRange
                                              ? Icons.camera_alt
                                              : Icons.my_location,
                                          size: 18,
                                        ),
                                  label: Text(
                                    buttonLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: isWithinRange
                                        ? Colors.green.shade600
                                        : Colors.orange.shade700,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 16,
                                      horizontal: 10,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      )
                    ],
                  ),
                    ),
                  ),
                ),
              ),
            )
          ],
        ),
      ),
    );
  }
}