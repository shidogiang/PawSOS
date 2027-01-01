import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart'; // IMPORT MAP
import 'package:latlong2/latlong.dart';

import 'package:paw_sos/core/location/geocoding_routing_service.dart';
import 'package:paw_sos/core/location/location_service.dart';
import 'package:paw_sos/core/widgets/app_map_tile_layer.dart';
import 'package:paw_sos/features/notification/presentation/bloc/noti_bloc.dart';
import 'package:paw_sos/features/notification/presentation/bloc/noti_event.dart';
import 'package:paw_sos/features/notification/presentation/bloc/noti_state.dart';
import 'package:paw_sos/features/notification/presentation/pages/notification_screen.dart';
import 'package:paw_sos/features/rescue/presentation/bloc/rescue_bloc.dart';
import 'package:paw_sos/features/rescue/presentation/bloc/rescue_event.dart';
import 'package:paw_sos/features/rescue/presentation/bloc/rescue_state.dart';
import 'package:paw_sos/screen/card/home_function_card/report_card.dart';
import 'package:paw_sos/screen/card/home_function_card/hero_service_card.dart';
import 'package:paw_sos/features/report/presentation/pages/report_screen.dart';
import 'package:paw_sos/features/rescue/presentation/pages/rescue_map_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const LatLng _defaultMapCenter = LatLng(10.762622, 106.660172);
  String _currentAddress = 'Đang định vị...';
  LatLng? _myLocation;
  bool _isLocating = true;

  @override
  void initState() {
    super.initState();
    context.read<RescueBloc>().add(LoadRadarReports());
    
    _fetchCurrentLocation();
  }

  Future<void> _fetchCurrentLocation({bool forceRefresh = false}) async {
    try {
      final result = await LocationService.instance.getCurrentLocation(
        highAccuracy: false,
        forceRefresh: forceRefresh,
        onQuickPosition: (quickPos) {
          if (!mounted) return;
          setState(() {
            _myLocation = LatLng(quickPos.latitude, quickPos.longitude);
            _isLocating = false;
            if (_currentAddress == 'Đang định vị...' ||
                _currentAddress == 'Chưa xác định vị trí') {
              _currentAddress =
                  '${quickPos.latitude.toStringAsFixed(4)}, ${quickPos.longitude.toStringAsFixed(4)}';
            }
          });
        },
      );

      if (!mounted) return;

      if (!result.isSuccess || result.position == null) {
        setState(() {
          _isLocating = false;
          if (result.status == LocationStatus.serviceDisabled) {
            _currentAddress = 'GPS đang tắt';
          } else if (result.status == LocationStatus.permissionDenied ||
              result.status == LocationStatus.permissionDeniedForever) {
            _currentAddress = 'Chưa cấp quyền GPS';
          } else {
            _currentAddress = 'Chưa xác định vị trí';
          }
        });
        return;
      }

      final pos = result.position!;
      setState(() {
        _myLocation = LatLng(pos.latitude, pos.longitude);
        _isLocating = false;
      });

      await _reverseGeocode(pos.latitude, pos.longitude);
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLocating = false;
          if (_currentAddress == 'Đang định vị...') {
            _currentAddress = 'Chưa xác định vị trí';
          }
        });
      }
    }
  }

  Future<void> _reverseGeocode(double lat, double lng) async {
    final resolved = await GeocodingRoutingService.instance.reverseGeocodeAddress(lat, lng);
    if (mounted) {
      setState(() => _currentAddress = resolved);
    }
  }

  Future<void> _reloadHome() async {
    final rescueBloc = context.read<RescueBloc>();
    rescueBloc.add(LoadRadarReports());
    context.read<NotificationBloc>().add(StartListeningNotifications());
    await Future.wait([
      _fetchCurrentLocation(forceRefresh: true),
      rescueBloc.stream
          .firstWhere((s) => !s.isLoadingRadar)
          .timeout(const Duration(seconds: 6), onTimeout: () => rescueBloc.state),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: RefreshIndicator(
        onRefresh: _reloadHome,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
          SliverAppBar(
            expandedHeight: 120,
            floating: true,
            pinned: true,
            backgroundColor: const Color(0xFFF43F5E),
            actions: [
              BlocBuilder<NotificationBloc, NotificationState>(
                builder: (context, state) {
                  int unreadCount = 0;
                  if (state is NotificationLoaded) {
                    unreadCount = state.unreadCount;
                  }

                  return Stack(
                    alignment: Alignment.center,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.notifications_outlined, color: Colors.white, size: 28),
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const NotificationScreen()),
                          );
                        },
                      ),
                      if (unreadCount > 0)
                        Positioned(
                          top: 10, right: 10,
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: const BoxDecoration(color: Colors.yellow, shape: BoxShape.circle),
                            child: Text(
                              unreadCount > 9 ? '9+' : unreadCount.toString(),
                              style: const TextStyle(color: Colors.red, fontSize: 10, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(width: 8),
            ],
            flexibleSpace: FlexibleSpaceBar(
              titlePadding: const EdgeInsets.only(left: 16, bottom: 16, right: 60), 
              title: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Vị trí hiện tại', style: TextStyle(fontSize: 10, color: Colors.white70)),
                  Row(
                    children: [
                      const Icon(Icons.location_on, size: 14, color: Colors.white),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          _currentAddress, 
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const Icon(Icons.keyboard_arrow_down, size: 16, color: Colors.white),
                    ],
                  ),
                ],
              ),
              background: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [const Color(0xFFF43F5E), Colors.red.shade400],
                  ),
                ),
              ),
            ),
          ),

          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Xin chào,👋', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 24),

                  Row(
                    children: [
                      HeroServiceCard(
                        title: 'Báo cáo\nKhẩn cấp', icon: Icons.add_a_photo_outlined, color: Colors.orange.shade600,
                        onTap: () {
                          Navigator.push(context, MaterialPageRoute(builder: (_) => const ReportEmergencyScreen()));
                        },
                      ),
                      const SizedBox(width: 16),
                      HeroServiceCard(
                        title: 'Nhận nuôi\n& Cứu hộ', icon: Icons.volunteer_activism_outlined, color: const Color(0xFFF43F5E),
                        onTap: () {
                          Navigator.push(context, MaterialPageRoute(builder: (_) => const RescueMapScreen()));
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 32),

                  const Text('Bản đồ khu vực của bạn', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  GestureDetector(
                    onTap: () {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const RescueMapScreen()));
                    },
                    child: Container(
                      height: 180,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: theme.dividerColor),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Stack(
                          children: [
                            if (!_isLocating)
                              FlutterMap(
                                options: MapOptions(
                                  initialCenter: _myLocation ?? _defaultMapCenter,
                                  initialZoom: 15.0,
                                  backgroundColor: theme.brightness == Brightness.dark
                                      ? const Color(0xFF1A1E26)
                                      : const Color(0xFFE8EEF3),
                                  interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
                                ),
                                children: [
                                  AppMapTileLayer.build(),
                                  if (_myLocation != null)
                                    MarkerLayer(
                                      markers: [
                                        Marker(
                                          point: _myLocation!, width: 40, height: 40,
                                          child: const Icon(Icons.location_on, color: Color(0xFFF43F5E), size: 40),
                                        )
                                      ],
                                    ),
                                ],
                              )
                            else
                              const Center(child: CircularProgressIndicator(color: Color(0xFFF43F5E))),
                            
                            Container(color: Colors.blue.withValues(alpha: 0.05)),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 32),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Cần cứu hộ khẩn cấp', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                      TextButton(
                        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RescueMapScreen())),
                        child: const Text('Xem tất cả', style: TextStyle(color: Color(0xFFF43F5E))),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  
                  BlocBuilder<RescueBloc, RescueState>(
                    builder: (context, state) {
                      // Tại Trang chủ chỉ hiển thị các ca SOS đang mở (OPEN) dạng kéo ngang,
                      // không lọc ẩn theo bán kính và ưu tiên sắp xếp gần vị trí người dùng nhất lên đầu.
                      final openReports = state.reports.where((r) => r.status == 'OPEN').toList();
                      final myLoc = _myLocation;
                      if (myLoc != null) {
                        openReports.sort((a, b) {
                          final da = a.distanceMetersFrom(myLoc) ?? double.infinity;
                          final db = b.distanceMetersFrom(myLoc) ?? double.infinity;
                          final cmp = da.compareTo(db);
                          if (cmp != 0) return cmp;
                          return b.createdAt.compareTo(a.createdAt);
                        });
                      }

                      if (state.isLoadingRadar && openReports.isEmpty) {
                        return const SizedBox(height: 180, child: Center(child: CircularProgressIndicator(color: Color(0xFFF43F5E))));
                      }

                      if (openReports.isEmpty) {
                        return SizedBox(
                          height: 180,
                          child: Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.verified, size: 48, color: Colors.green.withValues(alpha: 0.65)),
                                const SizedBox(height: 8),
                                Text(
                                  'Hiện chưa có ca SOS nào đang chờ cứu hộ!',
                                  style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                                ),
                              ],
                            ),
                          ),
                        );
                      }

                      return SizedBox(
                        height: 180,
                        child: ScrollConfiguration(
                          behavior: ScrollConfiguration.of(context).copyWith(
                            dragDevices: {
                              PointerDeviceKind.touch,
                              PointerDeviceKind.mouse,
                              PointerDeviceKind.trackpad,
                            },
                          ),
                          child: ListView.builder(
                            scrollDirection: Axis.horizontal,
                            itemCount: openReports.length,
                            itemBuilder: (context, index) {
                              return SOSItemCard(
                                report: openReports[index],
                                userLocation: _myLocation,
                                onTap: () {
                                  Navigator.push(context, MaterialPageRoute(
                                    builder: (_) => RescueMapScreen(initialReport: openReports[index]),
                                  ));
                                },
                              );
                            },
                          ),
                        ),
                      );
                    }
                  ),
                  const SizedBox(height: 40),
                ],
              ),
            ),
          ),
        ],
        ),
      ),
    );
  }
}