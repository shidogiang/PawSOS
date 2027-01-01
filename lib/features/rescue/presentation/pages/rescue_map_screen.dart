import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:paw_sos/screen/card/radar_item_card.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'active_rescue_screen.dart';
import 'package:paw_sos/core/location/location_service.dart';
import 'package:paw_sos/core/settings/app_settings_bloc.dart';
import 'package:paw_sos/core/widgets/app_map_tile_layer.dart';
import 'package:paw_sos/core/widgets/app_network_image.dart';
import 'package:paw_sos/features/dispute/presentation/widgets/report_dispute_sheet.dart';
import 'package:paw_sos/features/profile/data/models/trust_policy_config_model.dart';
import 'package:paw_sos/features/profile/presentation/bloc/trust_policy_bloc.dart';
import 'package:paw_sos/features/profile/presentation/pages/settings_screen.dart';
import 'package:paw_sos/features/report/data/models/animal_report_model.dart';
import 'package:paw_sos/features/rescue/presentation/bloc/rescue_bloc.dart';
import 'package:paw_sos/features/rescue/presentation/bloc/rescue_event.dart';
import 'package:paw_sos/features/rescue/presentation/bloc/rescue_state.dart';
class RescueMapScreen extends StatefulWidget {
  final AnimalReportModel? initialReport; 
  final bool isMainTab; 

  const RescueMapScreen({super.key, this.initialReport, this.isMainTab = false});

  @override
  State<RescueMapScreen> createState() => _RescueMapScreenState();
}

class _RescueMapScreenState extends State<RescueMapScreen> with TickerProviderStateMixin {
  final MapController _mapController = MapController();
  
  bool _showDetailPanel = false;
  bool _showRadarPanel = true;
  AnimalReportModel? _selectedReport;
  String _animalFilter = 'Tất cả';

  static const List<String> _filterOptions = ['Tất cả', 'Chó', 'Mèo', 'Khác', 'Khẩn cấp'];

  // Chống duplicate listener/navigation giữa tab Radar và Radar được push từ Home (Lỗi 6)
  String? _pendingAcceptReportId;
  LatLng? _pendingStartLocation;

  // Chỉ dùng làm tâm camera bản đồ khi chưa có GPS thật; tuyệt đối không dùng làm tọa độ xuất phát nhận ca
  static const LatLng _defaultMapCenter = LatLng(10.762622, 106.660172);
  LatLng? _myLocation;
  bool _isLocating = true;
  bool _isMapReady = false;
  LatLng? _pendingCameraTarget;
  double _pendingCameraZoom = 14.0;

  void _safeMoveCamera(LatLng target, double zoom) {
    if (_isMapReady) {
      _mapController.move(target, zoom);
    } else {
      _pendingCameraTarget = target;
      _pendingCameraZoom = zoom;
    }
  }

  @override
  void initState() {
    super.initState();
    context.read<RescueBloc>().add(LoadRadarReports());
    try {
      context.read<TrustPolicyBloc>().add(const LoadTrustPolicyConfig());
    } catch (_) {}
    _fetchMyLocation(); // Gọi hàm lấy GPS

    if (widget.initialReport != null) {
      _selectedReport = widget.initialReport;
      _showDetailPanel = true; 
    } else {
      _showRadarPanel = !widget.isMainTab;
    }
  }

  TrustPolicyConfigModel _currentPolicy(BuildContext context) {
    try {
      return context.watch<TrustPolicyBloc>().state.config;
    } catch (_) {
      return const TrustPolicyConfigModel();
    }
  }

  void _openDetail(AnimalReportModel report) {
    setState(() {
      _selectedReport = report;
      _showDetailPanel = true;
    });
    
    if (report.noiseLat != null && report.noiseLng != null) {
      _safeMoveCamera(LatLng(report.noiseLat! - 0.005, report.noiseLng!), 14.5);
    }
  }

  void _closeDetail() {
    setState(() {
      _showDetailPanel = false;
      _selectedReport = null; 
    });
  }

  Future<void> _fetchMyLocation({bool forceRefresh = false}) async {
    try {
      final result = await LocationService.instance.getCurrentLocation(
        highAccuracy: false,
        forceRefresh: forceRefresh,
        onQuickPosition: (quickPos) {
          if (!mounted) return;
          final quickLatLng = LatLng(quickPos.latitude, quickPos.longitude);
          setState(() {
            _myLocation = quickLatLng;
            _isLocating = false;
          });
          if (_selectedReport == null) {
            _safeMoveCamera(quickLatLng, 14.0);
          }
        },
      );

      if (!mounted) return;
      if (result.isSuccess && result.position != null) {
        final liveLatLng = LatLng(result.position!.latitude, result.position!.longitude);
        setState(() {
          _myLocation = liveLatLng;
          _isLocating = false;
        });
        if (_selectedReport == null) {
          _safeMoveCamera(liveLatLng, 14.0);
        }
      } else {
        setState(() => _isLocating = false);
      }
    } catch (e) {
      debugPrint('Lỗi GPS Radar: $e');
      if (mounted) setState(() => _isLocating = false);
    }
  }

  Future<void> _handleClaimRescue() async {
    if (_selectedReport == null) return;

    // Ghi nhận tọa độ GPS THẬT ngay lúc Hiệp sĩ nhận ca để đối chiếu nếu hủy giữa đường.
    // Tuyệt đối KHÔNG fallback về tọa độ cứng Q.10 (10.762622, 106.660172) để tránh phạt oan -15 điểm.
    LatLng? startPoint = _myLocation;
    LocationResult? gpsResult;
    try {
      gpsResult = await LocationService.instance.getCurrentLocation(
        highAccuracy: true,
        forceRefresh: true,
      );
      if (gpsResult.isSuccess && gpsResult.position != null) {
        startPoint = LatLng(gpsResult.position!.latitude, gpsResult.position!.longitude);
        if (mounted) {
          setState(() {
            _myLocation = startPoint;
            _isLocating = false;
          });
        }
      }
    } catch (_) {
      // Nếu đã định vị GPS thật trước đó trong phiên thì giữ nguyên startPoint = _myLocation
    }

    if (!mounted || _selectedReport == null) return;

    if (startPoint == null) {
      final errMsg = gpsResult?.errorMessage ??
          'Chưa xác định được vị trí GPS thật của bạn. Vui lòng bật GPS để ghi nhận điểm xuất phát trước khi nhận ca.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(errMsg),
          backgroundColor: Colors.orange.shade800,
          action: (gpsResult?.status == LocationStatus.serviceDisabled ||
                  gpsResult?.status == LocationStatus.permissionDeniedForever)
              ? SnackBarAction(
                  label: 'Cài đặt',
                  textColor: Colors.white,
                  onPressed: () {
                    if (gpsResult?.status == LocationStatus.serviceDisabled) {
                      LocationService.instance.openLocationSettings();
                    } else {
                      LocationService.instance.openAppSettings();
                    }
                  },
                )
              : null,
        ),
      );
      return;
    }

    _pendingAcceptReportId = _selectedReport!.id;
    _pendingStartLocation = startPoint;

    context.read<RescueBloc>().add(
          AcceptMission(
            _selectedReport!.id,
            startLat: startPoint.latitude,
            startLng: startPoint.longitude,
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;

    return BlocConsumer<RescueBloc, RescueState>(
      listenWhen: (prev, curr) => prev.actionNonce != curr.actionNonce,
      listener: (context, state) {
        if (ModalRoute.of(context)?.isCurrent != true) return;

        if (state.actionStatus == RescueActionStatus.accepted) {
          // Chỉ màn hình đã chủ động bấm nhận ca này mới xử lý điều hướng (chống push 2 màn hình)
          if (_pendingAcceptReportId == null ||
              state.lastActionReportId != _pendingAcceptReportId) {
            return;
          }

          final missionToRescue = _selectedReport;
          final startLoc = _pendingStartLocation;
          _pendingAcceptReportId = null;
          _pendingStartLocation = null;

          _closeDetail();
          context.read<RescueBloc>().add(ClearRescueActionFeedback());

          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Đã nhận ca & lưu vị trí xuất phát! Đang mở tọa độ thật...'),
              backgroundColor: Colors.green,
              duration: Duration(seconds: 2),
            ),
          );

          if (missionToRescue != null) {
            Future.delayed(const Duration(milliseconds: 300), () {
              if (!context.mounted) return;
              Navigator.of(context, rootNavigator: true)
                  .push(
                    MaterialPageRoute(
                      builder: (_) => ActiveRescueScreen(
                        mission: missionToRescue,
                        initialStartLocation: startLoc,
                      ),
                    ),
                  )
                  .then((_) {
                if (context.mounted) {
                  context.read<RescueBloc>().add(LoadRadarReports());
                }
              });
            });
          }
        } else if (state.actionStatus == RescueActionStatus.error &&
            state.actionMessage != null) {
          final isMyPendingAcceptError = _pendingAcceptReportId != null &&
              state.lastActionReportId == _pendingAcceptReportId;
          final isGeneralRadarError = state.lastActionReportId == null && !widget.isMainTab;

          if (isMyPendingAcceptError || isGeneralRadarError) {
            _pendingAcceptReportId = null;
            _pendingStartLocation = null;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(state.actionMessage!),
                backgroundColor: Colors.red,
              ),
            );
            context.read<RescueBloc>().add(ClearRescueActionFeedback());
          }
        }
      },
      builder: (context, state) {
        final settings = context.watch<AppSettingsBloc>().state;
        final radiusKm = settings.radarRadiusKm;

        // Lọc thật theo bán kính Radar SOS + bộ lọc nhanh loại động vật / khẩn cấp
        final myLoc = _myLocation;
        final List<AnimalReportModel> radiusFiltered = (radiusKm <= 0 || _isLocating || myLoc == null)
            ? state.reports
            : state.reports.where((r) {
                if (r.noiseLat == null || r.noiseLng == null) return true;
                final distKm = const Distance().as(
                  LengthUnit.Kilometer,
                  myLoc,
                  LatLng(r.noiseLat!, r.noiseLng!),
                );
                return distKm <= radiusKm;
              }).toList();

        final List<AnimalReportModel> nearbyReports = radiusFiltered.where((r) {
          if (_animalFilter == 'Tất cả') return true;
          if (_animalFilter == 'Khẩn cấp') {
            return r.conditions.any(
              (c) =>
                  c.toLowerCase().contains('thương') ||
                  c.toLowerCase().contains('mắc kẹt') ||
                  c.toLowerCase().contains('suy kiệt'),
            );
          }
          return r.animalType.toLowerCase() == _animalFilter.toLowerCase();
        }).toList();
        if (myLoc != null) {
          nearbyReports.sort((a, b) {
            final da = a.distanceMetersFrom(myLoc) ?? double.infinity;
            final db = b.distanceMetersFrom(myLoc) ?? double.infinity;
            return da.compareTo(db);
          });
        }
        final AnimalReportModel? ongoingMission = state.ongoingMission;

        final isClaiming = state.isAccepting && _selectedReport != null;
        final isLoadingRadar = state.isLoadingRadar;

        return Scaffold(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          body: Stack(
            children: [
              Positioned.fill(
                child: FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: _myLocation ?? _defaultMapCenter,
                    initialZoom: 14.0,
                    backgroundColor: Theme.of(context).brightness == Brightness.dark
                        ? const Color(0xFF1A1E26)
                        : const Color(0xFFE8EEF3),
                    onMapReady: () {
                      _isMapReady = true;
                      if (_pendingCameraTarget != null) {
                        _mapController.move(_pendingCameraTarget!, _pendingCameraZoom);
                        _pendingCameraTarget = null;
                      }
                    },
                  ),
                  children: [
                    AppMapTileLayer.build(),
                    CircleLayer(
                      circles: _buildRadarCircles(nearbyReports),
                    ),
                    MarkerLayer(
                      markers: [
                        ..._buildReportMarkers(nearbyReports),
                        if (!_isLocating && _myLocation != null)
                          Marker(
                            point: _myLocation!,
                            width: 44,
                            height: 44,
                            child: Container(
                              decoration: BoxDecoration(
                                color: Colors.blue.withValues(alpha: 0.22),
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 2.5),
                              ),
                              child: const Center(
                                child: Icon(Icons.my_location, color: Colors.blue, size: 22),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),

              Positioned(
                top: 50, left: 16, right: 16,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    if (!widget.isMainTab)
                      CircleAvatar(
                        backgroundColor: Theme.of(context).cardColor.withValues(alpha: 0.95),
                        child: IconButton(
                          icon: Icon(Icons.arrow_back, color: Theme.of(context).colorScheme.onSurface),
                          onPressed: () => Navigator.pop(context),
                        ),
                      )
                    else
                      CircleAvatar(
                        backgroundColor: Theme.of(context).cardColor.withValues(alpha: 0.95),
                        child: IconButton(
                          tooltip: 'Định vị lại vị trí của tôi',
                          icon: const Icon(Icons.my_location, color: Colors.blue),
                          onPressed: () => _fetchMyLocation(forceRefresh: true),
                        ),
                      ),

                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: Theme.of(context).cardColor.withValues(alpha: 0.96),
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 10)],
                      ),
                      child: Row(
                        children: [
                          if (isLoadingRadar)
                            const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          else
                            const Icon(Icons.radar, color: Color(0xFFF43F5E), size: 16),
                          const SizedBox(width: 8),
                          Text(
                            'Radar Paws SOS',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                        ],
                      ),
                    ),
                    CircleAvatar(
                      backgroundColor: Theme.of(context).cardColor.withValues(alpha: 0.95),
                      child: IconButton(
                        tooltip: 'Cấu hình bán kính Radar',
                        icon: Icon(Icons.tune, color: Theme.of(context).colorScheme.onSurface),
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

              if (ongoingMission != null && !_showDetailPanel)
                Positioned(
                  top: 110, left: 16, right: 16,
                  child: GestureDetector(
                    onTap: () {
                      Navigator.of(context, rootNavigator: true)
                          .push(
                            MaterialPageRoute(
                              builder: (_) => ActiveRescueScreen(mission: ongoingMission),
                            ),
                          )
                          .then((_) {
                        if (context.mounted) {
                          context.read<RescueBloc>().add(LoadRadarReports());
                        }
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.blue.shade900,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 10, offset: Offset(0, 4))],
                      ),
                      child: Row(
                        children: [
                          const SizedBox(
                            width: 24, height: 24,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('NHIỆM VỤ ĐANG THỰC HIỆN', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                                Text('Chạm để tiếp tục đi cứu ${ongoingMission.animalType}', style: const TextStyle(color: Colors.white70, fontSize: 12), maxLines: 1, overflow: TextOverflow.ellipsis),
                              ],
                            ),
                          ),
                          const Icon(Icons.arrow_forward_ios, color: Colors.white, size: 16)
                        ],
                      ),
                    ),
                  ),
                ),

              AnimatedPositioned(
                duration: const Duration(milliseconds: 400),
                curve: Curves.fastOutSlowIn,
                left: 0, right: 0,
                bottom: (_showRadarPanel && !_showDetailPanel) ? 0 : -screenHeight,
                child: _buildRadarPanel(nearbyReports, isLoadingRadar),
              ),

              AnimatedPositioned(
                duration: const Duration(milliseconds: 400),
                curve: Curves.fastOutSlowIn,
                left: 0, right: 0,
                bottom: _showDetailPanel ? 0 : -screenHeight,
                child: _buildDetailPanel(isClaiming),
              ),

              if (widget.isMainTab && !_showDetailPanel)
                Positioned(
                  bottom: 24, right: 16,
                  child: FloatingActionButton(
                    backgroundColor: Theme.of(context).cardColor,
                    foregroundColor: const Color(0xFFF43F5E),
                    onPressed: () => setState(() => _showRadarPanel = !_showRadarPanel),
                    child: Icon(_showRadarPanel ? Icons.map : Icons.format_list_bulleted, color: const Color(0xFFF43F5E)),
                  ),
                )
            ],
          ),
        );
      }
    );
  }

  List<CircleMarker> _buildRadarCircles(List<AnimalReportModel> nearbyReports) {
    final circles = <CircleMarker>[];
    if (_selectedReport != null && _selectedReport!.noiseLat != null && _selectedReport!.noiseLng != null) {
      circles.add(CircleMarker(
        point: LatLng(_selectedReport!.noiseLat!, _selectedReport!.noiseLng!),
        color: const Color(0xFFF43F5E).withValues(alpha: 0.24),
        borderColor: const Color(0xFFF43F5E),
        borderStrokeWidth: 2,
        useRadiusInMeter: true,
        radius: 500,
      ));
    } else {
      for (final report in nearbyReports) {
        if (report.noiseLat != null && report.noiseLng != null) {
          circles.add(CircleMarker(
            point: LatLng(report.noiseLat!, report.noiseLng!),
            color: const Color(0xFFF43F5E).withValues(alpha: 0.14),
            borderColor: const Color(0xFFF43F5E).withValues(alpha: 0.75),
            borderStrokeWidth: 1.5,
            useRadiusInMeter: true,
            radius: 500,
          ));
        }
      }
    }
    return circles;
  }

  List<Marker> _buildReportMarkers(List<AnimalReportModel> nearbyReports) {
    final targets = _selectedReport != null ? [_selectedReport!] : nearbyReports;
    final markers = <Marker>[];
    for (final report in targets) {
      if (report.noiseLat == null || report.noiseLng == null) continue;
      final isSelected = _selectedReport?.id == report.id;
      markers.add(
        Marker(
          point: LatLng(report.noiseLat!, report.noiseLng!),
          width: isSelected ? 46 : 38,
          height: isSelected ? 46 : 38,
          child: GestureDetector(
            onTap: () => _openDetail(report),
            child: Container(
              decoration: BoxDecoration(
                color: isSelected ? const Color(0xFFE11D48) : const Color(0xFFF43F5E),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2.5),
                boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 6, offset: Offset(0, 2))],
              ),
              child: const Icon(Icons.pets, color: Colors.white, size: 18),
            ),
          ),
        ),
      );
    }
    return markers;
  }

  Widget _buildRadarPanel(List<AnimalReportModel> reports, bool isLoading) {
    final theme = Theme.of(context);
    final radiusLabel = context.watch<AppSettingsBloc>().state.radarRadiusLabel;

    Future<void> reloadRadar() async {
      final bloc = context.read<RescueBloc>();
      bloc.add(LoadRadarReports());
      await Future.wait([
        _fetchMyLocation(forceRefresh: true),
        bloc.stream
            .firstWhere((s) => !s.isLoadingRadar)
            .timeout(const Duration(seconds: 6), onTimeout: () => bloc.state),
      ]);
    }

    return Container(
      height: MediaQuery.of(context).size.height * 0.45,
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 20, offset: Offset(0, -5))],
      ),
      child: Column(
        children: [
          const SizedBox(height: 12),
          Container(
            width: 40,
            height: 5,
            decoration: BoxDecoration(color: theme.dividerColor, borderRadius: BorderRadius.circular(10)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Gần bạn nhất', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    Text(
                      'Quét thấy ${reports.length} ca • Bán kính: $radiusLabel',
                      style: TextStyle(fontSize: 12, color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
                TextButton.icon(
                  onPressed: reloadRadar,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('Làm mới'),
                ),
              ],
            ),
          ),
          // Thanh lọc nhanh 1 hàng tối giản UX (chạm 1 lần lọc ngay cả danh sách & vòng bản đồ)
          SizedBox(
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _filterOptions.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final opt = _filterOptions[index];
                final selected = _animalFilter == opt;
                return ChoiceChip(
                  label: Text(opt, style: const TextStyle(fontSize: 12)),
                  selected: selected,
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  onSelected: (_) => setState(() => _animalFilter = opt),
                );
              },
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: RefreshIndicator(
              onRefresh: reloadRadar,
              child: isLoading && reports.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: const [
                        SizedBox(height: 80),
                        Center(child: CircularProgressIndicator()),
                      ],
                    )
                  : reports.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            const SizedBox(height: 60),
                            Center(
                              child: Text(
                                'Không có ca SOS trong bán kính $radiusLabel 🐾',
                                style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                              ),
                            ),
                          ],
                        )
                      : ListView.builder(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: reports.length,
                          itemBuilder: (context, index) {
                            return RadarItemCard(
                              report: reports[index],
                              userLocation: _myLocation,
                              onTap: () => _openDetail(reports[index]),
                            );
                          },
                        ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailPanel(bool isClaiming) {
    if (_selectedReport == null) return const SizedBox.shrink();
    
    final currentUserId = Supabase.instance.client.auth.currentUser?.id;
    final isMyOwnReport = _selectedReport!.reporterId == currentUserId;
    final cfg = _currentPolicy(context);

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      height: MediaQuery.of(context).size.height * 0.65,
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 30, offset: Offset(0, -10))],
      ),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(icon: const Icon(Icons.close), onPressed: _closeDetail),
              Expanded(
                child: Center(
                  child: SizedBox(
                    width: 40,
                    height: 5,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: theme.dividerColor,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 48), 
            ],
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.red.withValues(alpha: isDark ? 0.18 : 0.1),
                      border: Border.all(color: Colors.red.withValues(alpha: isDark ? 0.45 : 0.3)),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'KHẨN CẤP (${_selectedReport!.status})',
                      style: TextStyle(
                        color: isDark ? Colors.red.shade300 : Colors.red.shade700,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(_selectedReport!.title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Stack(
                    children: [
                      AppNetworkImage(
                        url: _selectedReport!.imageUrl,
                        width: double.infinity,
                        height: 200,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      Positioned(
                        bottom: 8, right: 8,
                        child: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.white24)), child: const Row(children: [Icon(Icons.lock, color: Colors.yellow, size: 14), SizedBox(width: 6), Text('Tọa độ đang bảo mật', style: TextStyle(color: Colors.white, fontSize: 11))])),
                      )
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.orange.withValues(alpha: isDark ? 0.14 : 0.09),
                      border: Border.all(color: Colors.orange.withValues(alpha: isDark ? 0.35 : 0.25)),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: RichText(
                      text: TextSpan(
                        style: TextStyle(
                          color: theme.colorScheme.onSurface,
                          fontSize: 14,
                          height: 1.5,
                        ),
                        children: [
                          TextSpan(
                            text: 'Mô tả từ Reporter: ',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.orange.shade300 : Colors.orange.shade900,
                            ),
                          ),
                          TextSpan(
                            text: _selectedReport!.description.isEmpty ? "Không có" : _selectedReport!.description,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: isDark ? 0.55 : 0.7),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: theme.dividerColor.withValues(alpha: 0.2)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.info_outline, color: isDark ? Colors.lightBlue.shade300 : Colors.blue.shade500),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Nhấn Tiếp nhận để ghi nhận GPS xuất phát & mở khóa tọa độ thật. Khi xác nhận hoàn tất cứu hộ, bạn cần có mặt trong bán kính ≤ ${cfg.completeMissionMaxDistanceMeters}m quanh hiện trường. Nếu hủy cứu hộ khi đang di chuyển giữa đường (≥ ${cfg.cancelEnRouteThresholdMeters}m), hệ thống sẽ tự động trừ ${cfg.cancelEnRoutePenaltyPoints} điểm tín nhiệm.',
                            style: TextStyle(fontSize: 12, height: 1.4, color: theme.colorScheme.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: isMyOwnReport ? null : (isClaiming ? null : _handleClaimRescue),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isMyOwnReport
                            ? (isDark ? Colors.white12 : Colors.grey.shade400)
                            : Colors.red.shade500,
                        disabledBackgroundColor: isDark ? Colors.white12 : Colors.grey.shade400,
                        padding: const EdgeInsets.symmetric(vertical: 16), 
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))
                      ),
                      icon: isClaiming 
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) 
                          : Icon(isMyOwnReport ? Icons.pan_tool : Icons.favorite, color: Colors.white),
                      label: Text(
                        isMyOwnReport 
                            ? 'BẠN KHÔNG THỂ TỰ NHẬN CA CỦA MÌNH' 
                            : (isClaiming ? 'Đang gửi yêu cầu...' : 'TÔI SẼ ĐI CỨU BÉ NÀY!'), 
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)
                      ),
                    ),
                  ),
                  if (!isMyOwnReport) ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () {
                          showReportDisputeSheet(
                            context,
                            reportId: _selectedReport!.id,
                            reportTitle: _selectedReport!.title,
                            accusedUserId: _selectedReport!.reporterId,
                            accusedLabel: 'Người báo cáo',
                            defaultDisputeType: 'FAKE_SOS',
                          );
                        },
                        icon: const Icon(Icons.flag_outlined, color: Colors.deepOrange, size: 18),
                        label: const Text(
                          'Báo cáo SOS giả / Gửi khiếu nại',
                          style: TextStyle(color: Colors.deepOrange, fontWeight: FontWeight.w600),
                        ),
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(color: Colors.deepOrange.withValues(alpha: isDark ? 0.5 : 0.35)),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                  ]
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}