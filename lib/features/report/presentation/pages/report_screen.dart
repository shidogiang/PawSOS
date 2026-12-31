import 'package:flutter/material.dart';
import 'dart:async';
import 'dart:io';
import 'package:flutter_map/flutter_map.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:latlong2/latlong.dart';

import 'package:paw_sos/core/location/location_service.dart';
import 'package:paw_sos/core/widgets/app_map_tile_layer.dart';
import 'package:paw_sos/core/utils/image_compress_helper.dart';
import 'package:paw_sos/features/report/presentation/bloc/report_bloc.dart'; 
import 'package:paw_sos/features/report/presentation/bloc/report_event.dart';
import 'package:paw_sos/features/report/presentation/bloc/report_state.dart';

class ReportEmergencyScreen extends StatefulWidget {
  const ReportEmergencyScreen({super.key});

  @override
  State<ReportEmergencyScreen> createState() => _ReportEmergencyScreenState();
}

class _ReportEmergencyScreenState extends State<ReportEmergencyScreen> with SingleTickerProviderStateMixin {
  // Trạng thái Camera
  bool _hasPhoto = false;
  File? _photoFile; // Chứa file ảnh chụp thật
  final ImagePicker _picker = ImagePicker();
  
  // Trạng thái GPS
  bool _isFetchingGps = true;
  String _gpsLat = '';
  String _gpsLng = '';
  String _gpsAccuracy = '';
  
  // Trạng thái Lựa chọn Form
  String _selectedAnimalType = 'Mèo'; 
  final List<String> _selectedConditions = []; 
  final TextEditingController _noteCtrl = TextEditingController();
  late AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    context.read<ReportBloc>().add(ResetReportEvent());
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();

    Future.delayed(const Duration(milliseconds: 500), () {
      if (mounted) _getCurrentLocation();
    });
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  // Lấy tọa độ GPS đa tầng (hiển thị nhanh từ cache, tự tinh chỉnh GPS thật)
  Future<void> _getCurrentLocation() async {
    if (mounted) {
      setState(() => _isFetchingGps = true);
    }

    try {
      final result = await LocationService.instance.getCurrentLocation(
        highAccuracy: true,
        forceRefresh: true,
        onQuickPosition: (quickPos) {
          if (!mounted) return;
          setState(() {
            _gpsLat = quickPos.latitude.toStringAsFixed(6);
            _gpsLng = quickPos.longitude.toStringAsFixed(6);
            _gpsAccuracy = '${quickPos.accuracy.toStringAsFixed(0)}m (đang tinh chỉnh...)';
            _isFetchingGps = false;
          });
        },
      );

      if (!mounted) return;

      if (result.isSuccess && result.position != null) {
        final pos = result.position!;
        setState(() {
          _gpsLat = pos.latitude.toStringAsFixed(6);
          _gpsLng = pos.longitude.toStringAsFixed(6);
          _gpsAccuracy = result.isFromCache
              ? '${pos.accuracy.toStringAsFixed(0)}m (vị trí gần nhất)'
              : '${pos.accuracy.toStringAsFixed(0)}m';
          _isFetchingGps = false;
        });
      } else {
        setState(() => _isFetchingGps = false);
        final msg = result.errorMessage ?? 'Không thể lấy tọa độ hiện tại.';
        if (result.status == LocationStatus.serviceDisabled ||
            result.status == LocationStatus.permissionDeniedForever) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(msg),
              backgroundColor: Colors.red.shade600,
              action: SnackBarAction(
                label: 'Cài đặt',
                textColor: Colors.white,
                onPressed: () {
                  if (result.status == LocationStatus.serviceDisabled) {
                    LocationService.instance.openLocationSettings();
                  } else {
                    LocationService.instance.openAppSettings();
                  }
                },
              ),
            ),
          );
        } else {
          _showError(msg);
        }
      }
    } catch (e) {
      if (mounted) setState(() => _isFetchingGps = false);
      _showError('Lỗi hệ thống GPS: $e');
    }
  }

  // Mở camera chụp ảnh
  Future<void> _openCamera() async {
    try {
      final XFile? photo = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 100, 
      );

      if (photo != null) {
        File originalFile = File(photo.path);
        // thuật toán nén ảnh
        File? compressedFile = await ImageCompressHelper.compressImage(originalFile);

        setState(() {
          _photoFile = compressedFile ?? originalFile;
          _hasPhoto = true;
        });
      }
    } catch (e) {
      _showError("Không thể mở Camera: $e");
    }
  }

  void _retakePhoto() {
    setState(() {
      _hasPhoto = false;
      _photoFile = null;
    });
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red),
    );
  }

  void _toggleCondition(String condition) {
    setState(() {
      if (_selectedConditions.contains(condition)) {
        _selectedConditions.remove(condition);
      } else {
        _selectedConditions.add(condition);
      }
    });
  }

  void _submitReport() {
    if (_gpsLat.isEmpty || _gpsLng.isEmpty) {
      _showError("Chưa lấy được tọa độ GPS!");
      return;
    }
    
    if (_photoFile == null) {
      _showError("Vui lòng chụp ảnh hiện trường!");
      return;
    }
    
    FocusScope.of(context).unfocus();
    
    context.read<ReportBloc>().add(SubmitEmergencyReport(
      imageFile: _photoFile!,
      lat: double.parse(_gpsLat),
      lng: double.parse(_gpsLng),
      animalType: _selectedAnimalType,
      conditions: _selectedConditions,
      note: _noteCtrl.text,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<ReportBloc, ReportState>(
      listener: (context, state) {
        if (state is ReportSuccess) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("Phát tín hiệu SOS thành công!"),
              backgroundColor: Colors.green,
            ),
          );
          Future.delayed(const Duration(seconds: 2), () {
            if (context.mounted) Navigator.pop(context);
          });
        } else if (state is ReportFailure) {
          _showError(state.message);
        }
      },
      builder: (context, state) {
        final isSubmitting = state is ReportLoading;
        final isSuccess = state is ReportSuccess;

        final theme = Theme.of(context);
        return Scaffold(
          backgroundColor: theme.scaffoldBackgroundColor,
          appBar: AppBar(
            backgroundColor: theme.cardColor,
            elevation: 0,
            scrolledUnderElevation: 0,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_ios_new, size: 20),
              onPressed: () => Navigator.pop(context),
            ),
            title: const Text(
              'Báo cáo khẩn cấp',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            centerTitle: true,
          ),
          body: Stack(
            children: [
              GestureDetector(
                onTap: () => FocusScope.of(context).unfocus(),
                child: RefreshIndicator(
                  onRefresh: () async {
                    setState(() => _isFetchingGps = true);
                    await _getCurrentLocation();
                  },
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: 100),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildCameraSection(),
                        _buildGPSSection(),
                        Divider(color: theme.dividerColor, thickness: 2, height: 32),
                        _buildTypeSelection(),
                        _buildConditionSelection(),
                        _buildNoteSection(),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0, right: 0, bottom: 0,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                  decoration: BoxDecoration(
                    color: theme.cardColor,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.08),
                        offset: const Offset(0, -5),
                        blurRadius: 10,
                      ),
                    ],
                  ),
                  child: ElevatedButton(
                    onPressed: (_hasPhoto && !isSubmitting) ? _submitReport : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFF43F5E),
                      disabledBackgroundColor: theme.brightness == Brightness.dark
                          ? Colors.white12
                          : Colors.grey.shade300,
                      foregroundColor: Colors.white,
                      disabledForegroundColor: theme.colorScheme.onSurfaceVariant,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      elevation: _hasPhoto ? 2 : 0,
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.send, size: 20),
                        SizedBox(width: 8),
                        Text('Phát Tín Hiệu SOS', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                ),
              ),

              if (isSubmitting || isSuccess)
                Container(
                  color: theme.scaffoldBackgroundColor.withValues(alpha: 0.92),
                  width: double.infinity,
                  height: double.infinity,
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (!isSuccess) ...[
                          const CircularProgressIndicator(color: Color(0xFFF43F5E)),
                          const SizedBox(height: 16),
                          const Text('Đang tải ảnh và tọa độ...', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 8),
                          const Text('Vui lòng không đóng ứng dụng', style: TextStyle(color: Colors.grey)),
                        ] else ...[
                          Container(
                            width: 60, height: 60,
                            decoration: BoxDecoration(color: Colors.green.shade100, shape: BoxShape.circle),
                            child: const Icon(Icons.check, color: Colors.green, size: 36),
                          ),
                          const SizedBox(height: 16),
                          const Text('Tín hiệu đã phát!', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 8),
                          const Text('Hệ thống đã tạo vùng nhiễu an toàn trên bản đồ.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)),
                        ]
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  // Components

  Widget _buildCameraSection() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              RichText(
                text: TextSpan(
                  text: 'Ảnh hiện trường ',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.onSurface,
                  ),
                  children: const [TextSpan(text: '*', style: TextStyle(color: Colors.red))],
                ),
              ),
              Text('Chỉ chụp trực tiếp', style: TextStyle(fontSize: 12, color: theme.colorScheme.onSurfaceVariant)),
            ],
          ),
          const SizedBox(height: 12),
          GestureDetector(
            onTap: _hasPhoto ? null : _openCamera,
            child: AspectRatio(
              aspectRatio: 4 / 3,
              child: Container(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: theme.dividerColor, width: 2), 
                  image: _hasPhoto && _photoFile != null 
                    ? DecorationImage(image: FileImage(_photoFile!), fit: BoxFit.cover) 
                    : null,
                ),
                child: _hasPhoto 
                  ? Stack(
                      children: [
                        Positioned(
                          bottom: 12, right: 12,
                          child: InkWell(
                            onTap: _retakePhoto,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.refresh, color: Colors.white, size: 16),
                                  SizedBox(width: 4),
                                  Text('Chụp lại', style: TextStyle(color: Colors.white, fontSize: 12)),
                                ],
                              ),
                            ),
                          ),
                        )
                      ],
                    )
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AnimatedBuilder(
                          animation: _pulseController,
                          builder: (context, child) {
                            return Container(
                              width: 60, height: 60,
                              decoration: BoxDecoration(
                                color: Colors.red.withValues(alpha: isDark ? 0.24 : 0.14),
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.red.withValues(alpha: (1 - _pulseController.value) * 0.6),
                                    spreadRadius: _pulseController.value * 20,
                                  )
                                ],
                              ),
                              child: Icon(Icons.camera_alt, color: Colors.red.shade400, size: 30),
                            );
                          },
                        ),
                        const SizedBox(height: 16),
                        const Text('Chạm để mở Camera', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                        const SizedBox(height: 4),
                        Text('Hệ thống sẽ nén ảnh tự động', style: TextStyle(color: theme.colorScheme.onSurfaceVariant, fontSize: 12)),
                      ],
                    ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openManualMapPinPicker() async {
    final initLat = double.tryParse(_gpsLat) ?? 10.762622;
    final initLng = double.tryParse(_gpsLng) ?? 106.660172;
    LatLng picked = LatLng(initLat, initLng);

    final result = await showModalBottomSheet<LatLng>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          child: SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.72,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
                  child: Row(
                    children: [
                      const Icon(Icons.pin_drop_outlined, color: Color(0xFFF43F5E)),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Chỉnh ghim vị trí thú cưng',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                            Text(
                              'Chạm trực tiếp vào đúng vị trí trên bản đồ để tinh chỉnh GPS',
                              style: TextStyle(fontSize: 11.5, color: Colors.grey),
                            ),
                          ],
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
                      initialCenter: picked,
                      initialZoom: 16.5,
                      onTap: (_, point) => setModalState(() => picked = point),
                    ),
                    children: [
                      AppMapTileLayer.build(),
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: picked,
                            width: 48,
                            height: 48,
                            child: const Icon(
                              Icons.location_on,
                              color: Color(0xFFF43F5E),
                              size: 42,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${picked.latitude.toStringAsFixed(6)}, ${picked.longitude.toStringAsFixed(6)}',
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                        ),
                      ),
                      ElevatedButton.icon(
                        onPressed: () => Navigator.pop(ctx, picked),
                        icon: const Icon(Icons.check, size: 18),
                        label: const Text('Xác nhận vị trí'),
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(0, 42),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (result != null && mounted) {
      setState(() {
        _gpsLat = result.latitude.toStringAsFixed(6);
        _gpsLng = result.longitude.toStringAsFixed(6);
        _gpsAccuracy = 'Đã ghim thủ công';
        _isFetchingGps = false;
      });
    }
  }

  Widget _buildGPSSection() {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.blue.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.blue.withValues(alpha: 0.25)),
        ),
        child: Row(
          children: [
            Container(
              width: 40, height: 40,
              decoration: BoxDecoration(
                color: Colors.blue.withValues(alpha: 0.16),
                shape: BoxShape.circle,
              ),
              child: _isFetchingGps
                  ? const Padding(padding: EdgeInsets.all(12.0), child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.location_on, color: Colors.blue),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('ĐỊNH VỊ GPS TỰ ĐỘNG', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.blue)),
                  const SizedBox(height: 2),
                  Text(
                    _isFetchingGps
                        ? 'Đang thu thập tọa độ...'
                        : (_gpsLat.isEmpty ? 'Chưa lấy được tọa độ' : 'Lat: $_gpsLat, Lng: $_gpsLng'),
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: theme.colorScheme.onSurface),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _isFetchingGps
                        ? 'Độ chính xác: Đang tính...'
                        : (_gpsLat.isEmpty ? 'Nhấn nút làm mới hoặc ghim bản đồ' : 'Sai số khoảng: $_gpsAccuracy'),
                    style: TextStyle(
                      fontSize: 11,
                      color: _isFetchingGps
                          ? theme.colorScheme.onSurfaceVariant
                          : (_gpsLat.isEmpty ? Colors.orange.shade700 : Colors.green.shade600),
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Chỉnh ghim thủ công trên bản đồ',
              icon: const Icon(Icons.edit_location_alt_outlined, color: Color(0xFFF43F5E), size: 22),
              onPressed: _openManualMapPinPicker,
            ),
            IconButton(
              tooltip: 'Lấy lại vị trí GPS',
              icon: Icon(Icons.my_location, color: Colors.blue.shade600, size: 20),
              onPressed: _isFetchingGps ? null : _getCurrentLocation,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTypeSelection() {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RichText(
            text: TextSpan(
              text: 'Phân loại ',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.onSurface,
              ),
              children: const [TextSpan(text: '*', style: TextStyle(color: Colors.red))],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _buildTypeItem('Chó', Icons.pets),
              const SizedBox(width: 12),
              _buildTypeItem('Mèo', Icons.pets),
              const SizedBox(width: 12),
              _buildTypeItem('Khác', Icons.help_outline),
            ],
          )
        ],
      ),
    );
  }

  Widget _buildTypeItem(String type, IconData icon) {
    final theme = Theme.of(context);
    final isSelected = _selectedAnimalType == type;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedAnimalType = type),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: isSelected
                ? const Color(0xFFF43F5E).withValues(alpha: 0.12)
                : theme.cardColor,
            border: Border.all(
              color: isSelected
                  ? const Color(0xFFF43F5E)
                  : theme.dividerColor.withValues(alpha: 0.35),
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              Icon(icon, color: isSelected ? const Color(0xFFF43F5E) : theme.colorScheme.onSurfaceVariant),
              const SizedBox(height: 4),
              Text(
                type,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: isSelected ? const Color(0xFFF43F5E) : theme.colorScheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildConditionSelection() {
    final theme = Theme.of(context);
    final conditions = ['🩸 Bị thương', '⛓️ Mắc kẹt', '🥺 Suy kiệt / Đói', '🌧️ Dầm mưa/Lạnh', '❓ Không rõ'];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Tình trạng hiện tại (Chọn nhiều)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8, runSpacing: 8,
            children: conditions.map((cond) {
              final isSelected = _selectedConditions.contains(cond);
              return GestureDetector(
                onTap: () => _toggleCondition(cond),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: isSelected ? theme.colorScheme.primary : theme.cardColor,
                    border: Border.all(
                      color: isSelected
                          ? theme.colorScheme.primary
                          : theme.dividerColor.withValues(alpha: 0.35),
                    ),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    cond,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: isSelected ? Colors.white : theme.colorScheme.onSurface,
                    ),
                  ),
                ),
              );
            }).toList(),
          )
        ],
      ),
    );
  }

  Widget _buildNoteSection() {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Mô tả thêm (Tùy chọn)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          TextField(
            controller: _noteCtrl,
            maxLines: 3,
            decoration: InputDecoration(
              hintText: 'Ví dụ: Bé mèo con nằm dưới gầm xe màu đen...',
              hintStyle: TextStyle(color: theme.colorScheme.onSurfaceVariant, fontSize: 13),
              filled: true,
              fillColor: theme.cardColor,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: theme.dividerColor)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: theme.dividerColor)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFF43F5E))),
            ),
          )
        ],
      ),
    );
  }
}