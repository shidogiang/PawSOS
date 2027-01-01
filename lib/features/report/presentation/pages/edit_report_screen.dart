import 'package:flutter/material.dart';
import 'dart:io';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:paw_sos/core/utils/image_compress_helper.dart';
import 'package:paw_sos/core/widgets/app_network_image.dart';
import 'package:paw_sos/features/report/data/models/animal_report_model.dart';
import 'package:paw_sos/features/report/presentation/bloc/report_bloc.dart';
import 'package:paw_sos/features/report/presentation/bloc/report_event.dart';
import 'package:paw_sos/features/report/presentation/bloc/report_state.dart';

class EditReportScreen extends StatefulWidget {
  final AnimalReportModel report;

  const EditReportScreen({super.key, required this.report});

  @override
  State<EditReportScreen> createState() => _EditReportScreenState();
}

class _EditReportScreenState extends State<EditReportScreen> {
  File? _newPhotoFile;
  final ImagePicker _picker = ImagePicker();
  
  late String _selectedAnimalType;
  late List<String> _selectedConditions;
  late TextEditingController _noteCtrl;

  @override
  void initState() {
    super.initState();
    // Pre-fill dữ liệu từ ca báo cáo cũ
    context.read<ReportBloc>().add(ResetReportEvent());
    _selectedAnimalType = widget.report.animalType;
    _selectedConditions = List.from(widget.report.conditions);
    _noteCtrl = TextEditingController(text: widget.report.description);
  }

  @override
  void dispose() {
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
        setState(() => _newPhotoFile = compressedFile ?? originalFile);
      }
    } catch (e) {
      _showError("Không thể mở Camera: $e");
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message), backgroundColor: Colors.red));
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

  void _submitUpdate() {
    FocusScope.of(context).unfocus();
    context.read<ReportBloc>().add(UpdateEmergencyReport(
      reportId: widget.report.id,
      newImageFile: _newPhotoFile,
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
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Cập nhật báo cáo thành công!"), backgroundColor: Colors.green));
          Future.delayed(const Duration(seconds: 1), () {
            if (context.mounted) Navigator.pop(context, true); // Pop về và báo refresh list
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
            backgroundColor: theme.cardColor, elevation: 0,
            leading: IconButton(icon: const Icon(Icons.arrow_back_ios_new, size: 20), onPressed: () => Navigator.pop(context)),
            title: const Text('Chỉnh sửa báo cáo', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            centerTitle: true,
          ),
          body: Stack(
            children: [
              GestureDetector(
                onTap: () => FocusScope.of(context).unfocus(),
                child: RefreshIndicator(
                  onRefresh: () async {
                    setState(() {
                      _newPhotoFile = null;
                      _selectedAnimalType = widget.report.animalType;
                      _selectedConditions = List<String>.from(widget.report.conditions);
                      _noteCtrl.text = widget.report.description;
                    });
                  },
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: 100),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildCameraSection(),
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
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), offset: const Offset(0, -5), blurRadius: 10)],
                  ),
                  child: ElevatedButton.icon(
                    onPressed: isSubmitting ? null : _submitUpdate,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.orange.shade600, foregroundColor: Colors.white,
                      disabledBackgroundColor: theme.brightness == Brightness.dark
                          ? Colors.white12
                          : Colors.grey.shade300,
                      padding: const EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: const Icon(Icons.save),
                    label: const Text('LƯU THAY ĐỔI', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  ),
                ),
              ),

              if (isSubmitting || isSuccess)
                Container(
                  color: theme.scaffoldBackgroundColor.withValues(alpha: 0.92),
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (!isSuccess) ...[
                          const CircularProgressIndicator(color: Colors.orange),
                          const SizedBox(height: 16),
                          const Text('Đang cập nhật dữ liệu...', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                        ] else ...[
                          const Icon(Icons.check_circle, color: Colors.green, size: 60),
                          const SizedBox(height: 16),
                          const Text('Cập nhật thành công!', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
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

  Widget _buildCameraSection() {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Ảnh hiện trường', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          GestureDetector(
            onTap: _openCamera,
            child: AspectRatio(
              aspectRatio: 4 / 3,
              child: Container(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Theme.of(context).dividerColor, width: 2),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (_newPhotoFile != null)
                      Image.file(_newPhotoFile!, fit: BoxFit.cover)
                    else
                      AppNetworkImage(
                        url: widget.report.imageUrl,
                        fit: BoxFit.cover,
                      ),
                    Positioned(
                      bottom: 12, right: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(20)),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.camera_alt, color: Colors.white, size: 16),
                            SizedBox(width: 4),
                            Text('Đổi ảnh', style: TextStyle(color: Colors.white, fontSize: 12)),
                          ],
                        ),
                      ),
                    )
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTypeSelection() {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Phân loại', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Row(
            children: [
              _buildTypeItem('Chó', Icons.pets), const SizedBox(width: 12),
              _buildTypeItem('Mèo', Icons.pets), const SizedBox(width: 12),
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
            color: isSelected ? Colors.orange.withValues(alpha: 0.14) : theme.cardColor,
            border: Border.all(color: isSelected ? Colors.orange : theme.dividerColor.withValues(alpha: 0.35)),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              Icon(icon, color: isSelected ? Colors.orange : theme.colorScheme.onSurfaceVariant),
              const SizedBox(height: 4),
              Text(type, style: TextStyle(fontWeight: FontWeight.bold, color: isSelected ? Colors.orange : theme.colorScheme.onSurface)),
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
                    color: isSelected ? Colors.orange.shade600 : theme.cardColor,
                    border: Border.all(color: isSelected ? Colors.orange.shade600 : theme.dividerColor.withValues(alpha: 0.35)),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(cond, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: isSelected ? Colors.white : theme.colorScheme.onSurface)),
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
            controller: _noteCtrl, maxLines: 3,
            decoration: InputDecoration(
              filled: true, fillColor: theme.cardColor,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: theme.dividerColor.withValues(alpha: 0.35))),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Colors.orange)),
            ),
          )
        ],
      ),
    );
  }
}