import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:paw_sos/core/utils/dialog_controller_helper.dart';

import 'package:paw_sos/core/utils/external_launcher.dart';
import 'package:paw_sos/features/vet_clinic/data/models/vet_clinic_model.dart';
import 'package:paw_sos/features/vet_clinic/presentation/bloc/vet_clinic_bloc.dart';

class VetClinicsScreen extends StatefulWidget {
  const VetClinicsScreen({super.key});

  @override
  State<VetClinicsScreen> createState() => _VetClinicsScreenState();
}

class _VetClinicsScreenState extends State<VetClinicsScreen> {
  @override
  void initState() {
    super.initState();
    context.read<VetClinicBloc>().add(const LoadVetClinicsEvent());
  }

  Future<void> _reload() async {
    final bloc = context.read<VetClinicBloc>();
    bloc.add(const LoadVetClinicsEvent(forceRefresh: true));
    await bloc.stream
        .firstWhere((s) => !s.isLoading)
        .timeout(const Duration(seconds: 10), onTimeout: () => bloc.state);
  }

  Future<void> _openGoogleSearchOpenVets(VetClinicState state) async {
    final ok = await ExternalLauncher.openGoogleSearch('phòng khám thú y gần đây đang mở cửa');
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Không thể mở Google Search trên trình duyệt thiết bị này.')),
      );
    }
  }

  Future<void> _openGoogleMapsOpenVets(VetClinicState state) async {
    final ok = await ExternalLauncher.openGoogleMapsSearch(
      query: 'phòng khám thú y đang mở cửa',
      lat: state.userLat,
      lng: state.userLng,
    );
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Không thể mở Google Maps trên thiết bị này.')),
      );
    }
  }

  void _showAddCustomClinicDialog() {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final addressCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Lưu liên hệ Phòng khám Thú y'),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Tên phòng khám *',
                    hintText: 'VD: Phòng khám Thú y PetPro 24/7',
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Vui lòng nhập tên phòng khám' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Số điện thoại / Hotline *',
                    hintText: 'VD: 0912345678',
                  ),
                  validator: (v) =>
                      (v == null || v.trim().length < 8) ? 'Vui lòng nhập số điện thoại hợp lệ' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: addressCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Địa chỉ',
                    hintText: 'VD: 123 Nguyễn Văn Cừ, Q.5',
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Ghi chú (giờ mở cửa, bác sĩ...)',
                    hintText: 'VD: Có cấp cứu đêm 24/7',
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          ElevatedButton.icon(
            onPressed: () {
              if (!formKey.currentState!.validate()) return;
              final clinic = VetClinicModel(
                id: 'custom_${DateTime.now().millisecondsSinceEpoch}',
                name: nameCtrl.text.trim(),
                phone: phoneCtrl.text.trim(),
                address: addressCtrl.text.trim(),
                note: noteCtrl.text.trim(),
                isCustomSaved: true,
              );
              context.read<VetClinicBloc>().add(AddCustomVetClinicEvent(clinic));
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Đã lưu liên hệ "${clinic.name}"!'),
                  backgroundColor: Colors.green,
                ),
              );
            },
            icon: const Icon(Icons.bookmark_add_outlined, size: 18),
            label: const Text('Lưu liên hệ'),
            style: ElevatedButton.styleFrom(minimumSize: const Size(120, 40)),
          ),
        ],
      ),
    ).whenComplete(
      () => disposeControllersAfterDialog([nameCtrl, phoneCtrl, addressCtrl, noteCtrl]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return DefaultTabController(
      length: 2,
      child: BlocBuilder<VetClinicBloc, VetClinicState>(
        builder: (context, state) {
          return Scaffold(
            appBar: AppBar(
              title: const Text(
                'Trạm Thú Y Gần Đây',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
              ),
              centerTitle: true,
              actions: [
                IconButton(
                  tooltip: 'Thêm & lưu liên hệ phòng khám mới',
                  icon: const Icon(Icons.add_business_outlined),
                  onPressed: _showAddCustomClinicDialog,
                ),
              ],
              bottom: TabBar(
                labelColor: theme.colorScheme.primary,
                indicatorColor: theme.colorScheme.primary,
                tabs: [
                  Tab(text: 'Gần bạn (${state.filteredNearby.length})'),
                  Tab(text: 'Đã lưu (${state.savedClinics.length})'),
                ],
              ),
            ),
            body: Column(
              children: [
                // Khối tìm nhanh qua Google Chrome / Google Maps (100% miễn phí, kiểm tra giờ mở cửa thực tế)
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  decoration: BoxDecoration(
                    color: theme.cardColor,
                    border: Border(
                      bottom: BorderSide(color: theme.dividerColor.withValues(alpha: 0.15)),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _openGoogleSearchOpenVets(state),
                          icon: const Icon(Icons.travel_explore, size: 17),
                          label: const Text(
                            'Google (Đang mở)',
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                            overflow: TextOverflow.ellipsis,
                          ),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _openGoogleMapsOpenVets(state),
                          icon: const Icon(Icons.map_outlined, size: 17, color: Colors.green),
                          label: const Text(
                            'Google Maps',
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                            overflow: TextOverflow.ellipsis,
                          ),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      _buildNearbyTab(context, state),
                      _buildSavedTab(context, state),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildNearbyTab(BuildContext context, VetClinicState state) {
    final list = state.filteredNearby;
    final theme = Theme.of(context);

    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (state.userLat != null && state.userLng != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Icon(
                    state.isUsingFallbackLocation ? Icons.info_outline : Icons.gps_fixed,
                    size: 14,
                    color: state.isUsingFallbackLocation ? Colors.orange : Colors.green,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      state.isUsingFallbackLocation
                          ? 'Đang quét API OpenStreetMap quanh tọa độ mặc định (thiết bị chưa cấp GPS)'
                          : 'Đang quét API OpenStreetMap quanh GPS thật (${state.userLat!.toStringAsFixed(4)}, ${state.userLng!.toStringAsFixed(4)})',
                      style: TextStyle(
                        fontSize: 11,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              FilterChip(
                label: const Text('Chỉ hiện đang mở / 24/7', style: TextStyle(fontSize: 12)),
                selected: state.onlyOpenNow,
                onSelected: (_) =>
                    context.read<VetClinicBloc>().add(const ToggleOpenOnlyFilterEvent()),
              ),
              TextButton.icon(
                onPressed: _showAddCustomClinicDialog,
                icon: const Icon(Icons.bookmark_add_outlined, size: 16),
                label: const Text('Lưu thủ công', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (state.isLoading && state.nearbyClinics.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 80),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (state.errorMessage != null && state.nearbyClinics.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 60),
              child: Column(
                children: [
                  const Icon(Icons.local_hospital_outlined, size: 48, color: Colors.orange),
                  const SizedBox(height: 12),
                  Text(state.errorMessage!, textAlign: TextAlign.center),
                  const SizedBox(height: 14),
                  ElevatedButton.icon(
                    onPressed: () => _openGoogleSearchOpenVets(state),
                    icon: const Icon(Icons.search, size: 18),
                    label: const Text('Mở Google tìm phòng khám đang mở'),
                    style: ElevatedButton.styleFrom(minimumSize: const Size(0, 42)),
                  ),
                ],
              ),
            )
          else if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 60),
              child: Column(
                children: [
                  const Icon(Icons.search_off_rounded, size: 48, color: Colors.grey),
                  const SizedBox(height: 12),
                  Text(
                    state.onlyOpenNow
                        ? 'Chưa có phòng khám nào ghi nhận giờ mở cửa trên OSM quanh đây.\nBạn có thể tắt bộ lọc hoặc mở Google (Đang mở) ở trên.'
                        : 'Chưa tìm thấy trạm thú y trong bán kính 8km trên OSM.\nHãy bấm "Google (Đang mở)" phía trên để tìm và lưu liên hệ.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.grey, fontSize: 13),
                  ),
                ],
              ),
            )
          else
            ...list.map((c) => _buildClinicCard(context, c, state.isSaved(c.id), isSavedTab: false)),
        ],
      ),
    );
  }

  Widget _buildSavedTab(BuildContext context, VetClinicState state) {
    return RefreshIndicator(
      onRefresh: _reload,
      child: state.savedClinics.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(24),
              children: [
                const SizedBox(height: 80),
                const Icon(Icons.bookmark_border_rounded, size: 56, color: Colors.grey),
                const SizedBox(height: 12),
                const Text(
                  'Chưa có phòng khám thú y nào được lưu',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Bấm biểu tượng Lưu ở danh sách gần bạn, hoặc tìm phòng khám trên Google rồi bấm "+ Lưu liên hệ" để gọi khẩn cấp chỉ với 1 chạm.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey, fontSize: 12.5),
                ),
                const SizedBox(height: 18),
                Center(
                  child: ElevatedButton.icon(
                    onPressed: _showAddCustomClinicDialog,
                    icon: const Icon(Icons.add_business_outlined, size: 18),
                    label: const Text('Lưu phòng khám mới'),
                    style: ElevatedButton.styleFrom(minimumSize: const Size(0, 42)),
                  ),
                ),
              ],
            )
          : ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              itemCount: state.savedClinics.length,
              itemBuilder: (context, index) {
                final c = state.savedClinics[index];
                return _buildClinicCard(context, c, true, isSavedTab: true);
              },
            ),
    );
  }

  Widget _buildClinicCard(
    BuildContext context,
    VetClinicModel clinic,
    bool isSaved, {
    required bool isSavedTab,
  }) {
    final theme = Theme.of(context);
    final hasPhone = clinic.phone.trim().isNotEmpty;
    final hasCoords = clinic.lat != null && clinic.lng != null;

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      color: theme.cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: theme.dividerColor.withValues(alpha: 0.16)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: Colors.teal.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.local_hospital_rounded, color: Colors.teal, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        clinic.name,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (clinic.distanceKm != null)
                            _SmallBadge(
                              label: '${clinic.distanceKm!.toStringAsFixed(1)} km',
                              color: Colors.blue,
                            ),
                          if (clinic.isOpenNow == true)
                            const _SmallBadge(label: 'Đang mở cửa', color: Colors.green)
                          else if (clinic.isOpenNow == false)
                            const _SmallBadge(label: 'Ngoài giờ', color: Colors.orange),
                          if (clinic.openingHours.isNotEmpty)
                            _SmallBadge(label: clinic.openingHours, color: Colors.blueGrey),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: isSaved ? 'Bỏ lưu liên hệ' : 'Lưu liên hệ phòng khám',
                  icon: Icon(
                    isSavedTab
                        ? Icons.delete_outline
                        : (isSaved ? Icons.bookmark : Icons.bookmark_border),
                    color: isSavedTab ? Colors.red : (isSaved ? theme.colorScheme.primary : null),
                  ),
                  onPressed: () {
                    if (isSavedTab) {
                      context.read<VetClinicBloc>().add(RemoveSavedVetClinicEvent(clinic.id));
                    } else {
                      context.read<VetClinicBloc>().add(ToggleSaveVetClinicEvent(clinic));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            isSaved
                                ? 'Đã xóa "${clinic.name}" khỏi danh sách đã lưu.'
                                : 'Đã lưu liên hệ "${clinic.name}"!',
                          ),
                          duration: const Duration(seconds: 2),
                        ),
                      );
                    }
                  },
                ),
              ],
            ),
            if (clinic.address.isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.location_on_outlined, size: 15, color: theme.colorScheme.onSurfaceVariant),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      clinic.address,
                      style: TextStyle(fontSize: 12.5, color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
            ],
            if (hasPhone) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(Icons.phone_outlined, size: 15, color: theme.colorScheme.onSurfaceVariant),
                  const SizedBox(width: 6),
                  Text(
                    clinic.phone,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ],
            if (clinic.note.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Ghi chú: ${clinic.note}',
                style: TextStyle(
                  fontSize: 12,
                  fontStyle: FontStyle.italic,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (hasPhone)
                  OutlinedButton.icon(
                    onPressed: () => ExternalLauncher.openPhoneCall(context, clinic.phone),
                    icon: const Icon(Icons.call, size: 15, color: Colors.green),
                    label: const Text('Gọi ngay', style: TextStyle(fontSize: 12)),
                  )
                else
                  OutlinedButton.icon(
                    onPressed: () async {
                      final ok = await ExternalLauncher.openGoogleSearch(
                        '${clinic.name} ${clinic.address} số điện thoại',
                      );
                      if (!ok && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Không thể mở Google Search.')),
                        );
                      }
                    },
                    icon: const Icon(Icons.search, size: 15),
                    label: const Text('Tìm SĐT trên Google', style: TextStyle(fontSize: 12)),
                  ),
                OutlinedButton.icon(
                  onPressed: () async {
                    final ok = hasCoords
                        ? await ExternalLauncher.openGoogleMapsDirections(
                            destLat: clinic.lat!,
                            destLng: clinic.lng!,
                          )
                        : await ExternalLauncher.openGoogleMapsSearch(
                            query: '${clinic.name} ${clinic.address}',
                          );
                    if (!ok && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Không thể mở Google Maps.')),
                      );
                    }
                  },
                  icon: const Icon(Icons.directions_outlined, size: 15, color: Colors.blue),
                  label: const Text('Chỉ đường', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SmallBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _SmallBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: color),
      ),
    );
  }
}
