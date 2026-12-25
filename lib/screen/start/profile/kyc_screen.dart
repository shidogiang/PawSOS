import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:paw_sos/core/utils/image_compress_helper.dart';
import 'package:paw_sos/core/utils/kyc_storage_helper.dart';
import 'package:paw_sos/core/utils/security_helpers.dart';

class KycScreen extends StatefulWidget {
  const KycScreen({super.key});

  @override
  State<KycScreen> createState() => _KycScreenState();
}

class _KycScreenState extends State<KycScreen> {
  final ImagePicker _picker = ImagePicker();
  final TextEditingController _cccdCtrl = TextEditingController();

  bool _isLoadingStatus = true;
  bool _isSubmitting = false;

  String _phoneNumber = '';
  String _kycStatus = 'unverified'; // unverified, pending, verified, rejected
  bool _isKycVerified = false;
  Map<String, dynamic>? _latestRequest;

  File? _frontIdFile;
  File? _backIdFile;
  File? _selfieFile;

  @override
  void initState() {
    super.initState();
    _cccdCtrl.addListener(() => setState(() {}));
    _loadCurrentKycState();
  }

  @override
  void dispose() {
    _cccdCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadCurrentKycState() async {
    setState(() => _isLoadingStatus = true);
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) return;

      final userRow = await client
          .from('users')
          .select('phone_number, kyc_status, is_kyc_verified')
          .eq('id', user.id)
          .maybeSingle();

      final reqRows = await client
          .from('kyc_requests')
          .select()
          .eq('user_id', user.id)
          .order('created_at', ascending: false)
          .limit(1);

      Map<String, dynamic>? latestRequest;
      if ((reqRows as List).isNotEmpty) {
        final rawReq = Map<String, dynamic>.from(reqRows.first as Map);
        final signedUrls = await Future.wait([
          KycStorageHelper.resolveSignedUrl(client, rawReq['front_id_image_url']?.toString()),
          KycStorageHelper.resolveSignedUrl(client, rawReq['back_id_image_url']?.toString()),
          KycStorageHelper.resolveSignedUrl(client, rawReq['selfie_image_url']?.toString()),
        ]);
        rawReq['front_id_image_url'] = signedUrls[0];
        rawReq['back_id_image_url'] = signedUrls[1];
        rawReq['selfie_image_url'] = signedUrls[2];
        latestRequest = rawReq;
      }

      if (mounted) {
        setState(() {
          _phoneNumber = userRow?['phone_number']?.toString() ??
              user.userMetadata?['phone']?.toString() ??
              '';
          _kycStatus = userRow?['kyc_status']?.toString() ?? 'unverified';
          _isKycVerified = userRow?['is_kyc_verified'] == true;
          _latestRequest = latestRequest;
          // Đồng bộ nếu bảng kyc_requests đã có bản ghi pending dù users chưa kịp cập nhật
          if (!_isKycVerified && _latestRequest?['status'] == 'pending') {
            _kycStatus = 'pending';
          }
        });
      }
    } catch (e) {
      debugPrint('Lỗi tải trạng thái KYC: $e');
    } finally {
      if (mounted) setState(() => _isLoadingStatus = false);
    }
  }

  Future<File?> _pickPhotoWithChoice(String title, {bool preferFrontCamera = false}) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              ListTile(
                leading: const CircleAvatar(child: Icon(Icons.camera_alt)),
                title: const Text('Chụp trực tiếp bằng Camera'),
                onTap: () => Navigator.pop(ctx, ImageSource.camera),
              ),
              ListTile(
                leading: const CircleAvatar(child: Icon(Icons.photo_library)),
                title: const Text('Chọn ảnh từ Thư viện (Tiện kiểm thử)'),
                onTap: () => Navigator.pop(ctx, ImageSource.gallery),
              ),
            ],
          ),
        ),
      ),
    );

    if (source == null) return null;

    try {
      final XFile? picked = await _picker.pickImage(
        source: source,
        preferredCameraDevice: preferFrontCamera ? CameraDevice.front : CameraDevice.rear,
        imageQuality: 95,
      );
      if (picked == null) return null;
      final raw = File(picked.path);
      final compressed = await ImageCompressHelper.compressImage(raw);
      return compressed ?? raw;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Không thể lấy ảnh: $e'), backgroundColor: Colors.red),
        );
      }
      return null;
    }
  }

  Future<void> _captureFront() async {
    final file = await _pickPhotoWithChoice('Chụp CCCD Mặt trước');
    if (file != null && mounted) setState(() => _frontIdFile = file);
  }

  Future<void> _captureBack() async {
    final file = await _pickPhotoWithChoice('Chụp CCCD Mặt sau');
    if (file != null && mounted) setState(() => _backIdFile = file);
  }

  Future<void> _captureSelfie() async {
    final file = await _pickPhotoWithChoice('Chụp Chân dung Selfie', preferFrontCamera: true);
    if (file != null && mounted) setState(() => _selfieFile = file);
  }

  bool get _isCccdValid => RegExp(r'^\d{9,12}$').hasMatch(_cccdCtrl.text.trim());

  bool get _isAllDone =>
      _isCccdValid && _frontIdFile != null && _backIdFile != null && _selfieFile != null;

  Future<String> _uploadKycImage(File file, String userId, String label) async {
    final client = Supabase.instance.client;
    final ext = file.path.split('.').last;
    final path = '$userId/${DateTime.now().millisecondsSinceEpoch}_$label.$ext';

    // Ưu tiên bucket private `kyc_documents` (lưu tham chiếu nội bộ, hiển thị qua Signed URL)
    // Fallback sang `report_images/kyc/...` chỉ khi bucket chưa tồn tại
    try {
      await client.storage.from(KycStorageHelper.kycBucket).upload(path, file);
      return KycStorageHelper.buildStorageReference(path);
    } catch (_) {
      final fallbackPath = 'kyc/$path';
      await client.storage.from('report_images').upload(fallbackPath, file);
      return client.storage.from('report_images').getPublicUrl(fallbackPath);
    }
  }

  Future<void> _submitKyc() async {
    if (!_isAllDone || _isSubmitting) return;
    FocusScope.of(context).unfocus();

    setState(() => _isSubmitting = true);

    try {
      final client = Supabase.instance.client;
      final userId = client.auth.currentUser?.id;
      if (userId == null) {
        throw Exception('Vui lòng đăng nhập lại trước khi nộp KYC.');
      }

      // 1. Băm số CCCD bằng SHA-256 trên máy (không bao giờ lưu bản rõ lên DB)
      final cccdHash = PureDartSha256.hash(_cccdCtrl.text.trim());

      // 2. Upload đồng thời 3 ảnh nén lên Supabase Storage
      final urls = await Future.wait([
        _uploadKycImage(_frontIdFile!, userId, 'front'),
        _uploadKycImage(_backIdFile!, userId, 'back'),
        _uploadKycImage(_selfieFile!, userId, 'selfie'),
      ]);

      final frontUrl = urls[0];
      final backUrl = urls[1];
      final selfieUrl = urls[2];
      final phone = _phoneNumber.isNotEmpty ? _phoneNumber : '+84000000000';

      // 3. Gọi RPC bảo mật submit_kyc_request (cập nhật cả kyc_requests, users.kyc_status='pending' & báo cho Admin)
      try {
        await client.rpc('submit_kyc_request', params: {
          'p_id_card_number_hash': cccdHash,
          'p_front_id_image_url': frontUrl,
          'p_back_id_image_url': backUrl,
          'p_selfie_image_url': selfieUrl,
          'p_submitted_phone': phone,
        });
      } on PostgrestException catch (e) {
        if (e.code == 'PGRST202' || e.message.contains('Could not find the function')) {
          // Fallback nếu user chưa chạy SQL update
          await client.from('kyc_requests').insert({
            'user_id': userId,
            'id_card_number_hash': cccdHash,
            'front_id_image_url': frontUrl,
            'back_id_image_url': backUrl,
            'selfie_image_url': selfieUrl,
            'submitted_phone': phone,
            'status': 'pending',
          });
        } else {
          throw Exception(e.message);
        }
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Row(
              children: [
                Icon(Icons.check_circle, color: Colors.white),
                SizedBox(width: 8),
                Expanded(child: Text('Đã băm SHA-256 & gửi hồ sơ KYC chờ Admin xét duyệt!')),
              ],
            ),
            backgroundColor: Colors.green.shade700,
            behavior: SnackBarBehavior.floating,
          ),
        );
        await _loadCurrentKycState();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Lỗi gửi KYC: ${e.toString().replaceAll('Exception: ', '')}'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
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
          'Xác thực Định danh (KYC)',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
      ),
      body: _isLoadingStatus
          ? const Center(child: CircularProgressIndicator())
          : _isKycVerified || _kycStatus == 'verified'
              ? RefreshIndicator(
                  onRefresh: _loadCurrentKycState,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [_buildVerifiedView()],
                  ),
                )
              : _kycStatus == 'pending'
                  ? RefreshIndicator(
                      onRefresh: _loadCurrentKycState,
                      child: _buildPendingView(),
                    )
                  : _buildSubmitFormView(),
    );
  }

  Widget _buildVerifiedView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.green.shade200, width: 1.5),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 40,
                backgroundColor: Colors.green.shade50,
                child: Icon(Icons.verified_user, color: Colors.green.shade600, size: 48),
              ),
              const SizedBox(height: 16),
              const Text(
                'Định danh Hiệp Sĩ Đã Xác Thực ✅',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black87),
              ),
              const SizedBox(height: 8),
              Text(
                'Tài khoản của bạn đã vượt qua quy trình kiểm duyệt KYC của Quản trị viên. Bạn có quyền nhận ca cứu hộ và mở khóa tọa độ GPS chính xác.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: Colors.grey.shade700, height: 1.5),
              ),
              if (_phoneNumber.isNotEmpty) ...[
                const SizedBox(height: 16),
                Chip(
                  avatar: const Icon(Icons.phone, size: 16, color: Colors.green),
                  label: Text('SĐT xác thực: ${PhoneNormalizer.maskPhone(_phoneNumber)}'),
                  backgroundColor: Colors.green.shade50,
                ),
              ],
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: () => Navigator.pop(context),
                style: ElevatedButton.styleFrom(backgroundColor: Colors.green.shade600),
                child: const Text('Quay về Hồ sơ'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPendingView() {
    final hash = _latestRequest?['id_card_number_hash']?.toString() ?? '';
    final created = _latestRequest?['created_at']?.toString() ?? '';
    final frontUrl = _latestRequest?['front_id_image_url']?.toString();
    final backUrl = _latestRequest?['back_id_image_url']?.toString();
    final selfieUrl = _latestRequest?['selfie_image_url']?.toString();

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(20),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.orange.shade200),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            CircleAvatar(
              radius: 36,
              backgroundColor: Colors.orange.shade50,
              child: Icon(Icons.hourglass_top_rounded, color: Colors.orange.shade700, size: 40),
            ),
            const SizedBox(height: 14),
            const Text(
              'Hồ sơ KYC đang chờ Admin duyệt',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              'Hồ sơ của bạn đã được mã hóa SHA-256 và gửi lên Admin Portal. Sau khi Quản trị viên phê duyệt, bạn sẽ nhận được thông báo ngay lập tức.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
            ),
            if (hash.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'SHA-256 CCCD: ${hash.length > 24 ? '${hash.substring(0, 24)}...' : hash}',
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                ),
              ),
            ],
            if (created.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Thời gian nộp: ${DateTime.tryParse(created)?.toLocal().toString().substring(0, 16) ?? created}',
                style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                if (frontUrl != null) Expanded(child: _buildNetworkPreview(frontUrl, 'Mặt trước')),
                if (backUrl != null) ...[
                  const SizedBox(width: 8),
                  Expanded(child: _buildNetworkPreview(backUrl, 'Mặt sau')),
                ],
                if (selfieUrl != null) ...[
                  const SizedBox(width: 8),
                  Expanded(child: _buildNetworkPreview(selfieUrl, 'Selfie')),
                ],
              ],
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: _loadCurrentKycState,
              icon: const Icon(Icons.refresh),
              label: const Text('Kiểm tra lại kết quả duyệt'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNetworkPreview(String url, String label) {
    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Image.network(
            url,
            height: 76,
            width: double.infinity,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => Container(
              height: 76,
              color: Colors.grey.shade200,
              child: const Icon(Icons.image_not_supported, color: Colors.grey),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(label, style: const TextStyle(fontSize: 11)),
      ],
    );
  }

  Widget _buildSubmitFormView() {
    final rejectionReason =
        (_latestRequest != null && _latestRequest!['status'] == 'rejected')
            ? _latestRequest!['rejection_reason']?.toString()
            : null;

    return Stack(
      children: [
        Positioned.fill(
          child: RefreshIndicator(
            onRefresh: _loadCurrentKycState,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 100),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  color: Colors.blue.shade50,
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.admin_panel_settings, color: Colors.blue.shade600),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Bảo vệ an toàn cộng đồng & Két sắt GPS',
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.blue.shade800),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Số CCCD của bạn được băm SHA-256 trên thiết bị trước khi gửi. Sau khi Admin duyệt, tài khoản được nâng lên bậc Hiệp Sĩ.',
                              style: TextStyle(fontSize: 12, color: Colors.blue.shade700),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (rejectionReason != null && rejectionReason.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.red.shade200),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.warning_amber_rounded, color: Colors.red.shade700),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Hồ sơ lần trước bị từ chối: $rejectionReason. Vui lòng chụp lại rõ nét và gửi lại.',
                            style: TextStyle(fontSize: 12, color: Colors.red.shade800, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'BƯỚC 1: THÔNG TIN ĐỊNH DANH',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey, letterSpacing: 1),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(color: Colors.green.shade50, shape: BoxShape.circle),
                                  child: Icon(Icons.phone, color: Colors.green.shade500, size: 20),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text('Số điện thoại tài khoản', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.black87)),
                                      Text(
                                        _phoneNumber.isNotEmpty ? PhoneNormalizer.maskPhone(_phoneNumber) : 'Chưa cập nhật',
                                        style: const TextStyle(fontSize: 12, color: Colors.grey, fontFamily: 'monospace'),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(color: Colors.green.shade50, borderRadius: BorderRadius.circular(8)),
                                  child: Row(
                                    children: [
                                      Icon(Icons.check, color: Colors.green.shade600, size: 12),
                                      const SizedBox(width: 4),
                                      Text('Đã liên kết', style: TextStyle(color: Colors.green.shade700, fontSize: 10, fontWeight: FontWeight.bold)),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            TextField(
                              controller: _cccdCtrl,
                              keyboardType: TextInputType.number,
                              maxLength: 12,
                              decoration: InputDecoration(
                                labelText: 'Số CCCD / CMND (9–12 chữ số) *',
                                hintText: 'VD: 079203012345',
                                prefixIcon: const Icon(Icons.credit_card),
                                counterText: '',
                                helperText: _isCccdValid
                                    ? 'SHA-256: ${PureDartSha256.hash(_cccdCtrl.text.trim()).substring(0, 18)}...'
                                    : 'Tự động băm SHA-256 trước khi lưu vào DB',
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'BƯỚC 2: ẢNH CĂN CƯỚC CÔNG DÂN',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey, letterSpacing: 1),
                          ),
                          Text('* Ảnh rõ nét', style: TextStyle(fontSize: 10, color: Colors.red.shade400, fontWeight: FontWeight.bold)),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(child: _buildIdCardBox(title: 'Mặt trước CCCD', file: _frontIdFile, onTap: _captureFront)),
                          const SizedBox(width: 12),
                          Expanded(child: _buildIdCardBox(title: 'Mặt sau CCCD', file: _backIdFile, onTap: _captureBack)),
                        ],
                      ),
                      const SizedBox(height: 22),
                      const Text(
                        'BƯỚC 3: ẢNH CHÂN DUNG SELFIE',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey, letterSpacing: 1),
                      ),
                      const SizedBox(height: 8),
                      GestureDetector(
                        onTap: _captureSelfie,
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: _selfieFile != null ? Colors.green.shade50 : Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: _selfieFile != null ? Colors.green.shade400 : Colors.grey.shade200),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 76,
                                height: 76,
                                decoration: BoxDecoration(
                                  color: Colors.blue.shade50,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: _selfieFile != null ? Colors.green.shade400 : Colors.blue.shade300,
                                    width: 2,
                                  ),
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(38),
                                  child: _selfieFile != null
                                      ? Image.file(_selfieFile!, fit: BoxFit.cover)
                                      : Icon(Icons.face_retouching_natural, color: Colors.blue.shade400, size: 36),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: _selfieFile != null
                                    ? Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Icon(Icons.check_circle, color: Colors.green.shade600, size: 16),
                                              const SizedBox(width: 6),
                                              Text(
                                                'Đã chụp ảnh chân dung',
                                                style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.green.shade700),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          const Text('Chạm để chụp lại nếu muốn thay ảnh khác.', style: TextStyle(fontSize: 12, color: Colors.grey)),
                                        ],
                                      )
                                    : const Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text('Chụp ảnh chân dung đối chiếu', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.black87)),
                                          SizedBox(height: 4),
                                          Text(
                                            'Ảnh chân dung giúp Quản trị viên đối chiếu trực tiếp với khuôn mặt trên CCCD trước khi cấp quyền Hiệp Sĩ.',
                                            style: TextStyle(fontSize: 12, color: Colors.grey, height: 1.4),
                                          ),
                                        ],
                                      ),
                              ),
                            ],
                          ),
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
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, -5))],
            ),
            child: SafeArea(
              child: ElevatedButton.icon(
                onPressed: _isAllDone && !_isSubmitting ? _submitKyc : null,
                icon: const Icon(Icons.send),
                label: const Text('GỬI HỒ SƠ KYC CHO ADMIN DUYỆT', style: TextStyle(fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue.shade600,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: Colors.grey.shade300,
                  disabledForegroundColor: Colors.grey.shade500,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
          ),
        ),
        if (_isSubmitting)
          Positioned.fill(
            child: Container(
              color: Colors.white.withValues(alpha: 0.92),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const CircularProgressIndicator(color: Colors.blue),
                  const SizedBox(height: 20),
                  const Text('Đang băm SHA-256 & tải ảnh bảo mật...', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Text('Đang đồng bộ lên Supabase Storage & kyc_requests', style: TextStyle(color: Colors.grey.shade600)),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildIdCardBox({
    required String title,
    required File? file,
    required VoidCallback onTap,
  }) {
    final isDone = file != null;
    return GestureDetector(
      onTap: onTap,
      child: AspectRatio(
        aspectRatio: 4 / 3,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: isDone ? Colors.blue.shade500 : Colors.grey.shade300, width: isDone ? 2 : 1),
          ),
          child: isDone
              ? Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Image.file(file, fit: BoxFit.cover),
                    ),
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(color: Colors.green, shape: BoxShape.circle),
                        child: const Icon(Icons.check, color: Colors.white, size: 12),
                      ),
                    ),
                  ],
                )
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(color: Colors.blue.shade50, shape: BoxShape.circle),
                      child: Icon(Icons.badge, color: Colors.blue.shade400),
                    ),
                    const SizedBox(height: 8),
                    Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.black87)),
                    const SizedBox(height: 2),
                    Text('Chạm để chụp / chọn', style: TextStyle(fontSize: 10, color: Colors.grey.shade500)),
                  ],
                ),
        ),
      ),
    );
  }
}
