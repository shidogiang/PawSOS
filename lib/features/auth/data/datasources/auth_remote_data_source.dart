import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:paw_sos/core/utils/security_helpers.dart';
import '../models/user_model.dart';

abstract class AuthRemoteDataSource {
  Future<UserModel> register(String fullName, String phone, String password);
  Future<UserModel> login(String phone, String password);
  Future<UserModel> adminLogin(String identifier, String password);
  Future<UserModel> adminRegister({
    required String fullName,
    required String identifier,
    required String password,
    required String inviteCode,
  });
  Future<void> logout();
  Future<UserModel?> getCurrentUser();
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  });
  Future<String> sendPasswordReset(String identifier);
}

class AuthRemoteDataSourceImpl implements AuthRemoteDataSource {
  final SupabaseClient supabaseClient;

  AuthRemoteDataSourceImpl(this.supabaseClient);

  String _mapAuthError(Object error) {
    final msg = error.toString();
    final lower = msg.toLowerCase();
    if (lower.contains('invalid login credentials')) {
      return 'Sai số điện thoại/email hoặc mật khẩu!';
    }
    if (lower.contains('user already registered') || lower.contains('already exists')) {
      return 'Tài khoản với số điện thoại/email này đã được đăng ký!';
    }
    if (lower.contains('email not confirmed')) {
      return 'Tài khoản chưa được kích hoạt email. Hãy tắt "Confirm email" trong Supabase Authentication → Providers → Email.';
    }
    if (lower.contains('password should be at least')) {
      return 'Mật khẩu quá ngắn, vui lòng nhập tối thiểu 6 ký tự.';
    }
    if (lower.contains('users_phone_number_key')) {
      return 'Số điện thoại này đã tồn tại trên hệ thống!';
    }
    return msg.replaceAll('Exception: ', '').replaceAll('AuthException(message: ', '').trim();
  }

  /// Kiểm tra trạng thái khóa / đình chỉ tài khoản & tự động khôi phục nếu hết hạn đình chỉ.
  Future<UserModel> _enforceAccountStatus(UserModel user) async {
    if (user.accountStatus == 'banned') {
      await supabaseClient.auth.signOut();
      throw Exception(
        'Tài khoản của bạn đã bị KHÓA VĨNH VIỄN do vi phạm chính sách bảo mật Paws SOS. Vui lòng liên hệ Quản trị viên.',
      );
    }

    if (user.accountStatus == 'suspended') {
      // Luôn gọi RPC check_and_restore_suspended_user() để kiểm tra theo đồng hồ UTC Server
      // (tránh lỗi clock skew khi đồng hồ thiết bị chạy chậm hơn giờ Server).
      try {
        final restored = await supabaseClient.rpc('check_and_restore_suspended_user');
        if (restored == true) {
          final refreshed = await _fetchUserProfile(user.id);
          if (refreshed.accountStatus == 'active') return refreshed;
        }
      } catch (_) {}

      final until = user.suspendedUntil;
      await supabaseClient.auth.signOut();
      final untilStr = until != null
          ? '${until.toLocal().day}/${until.toLocal().month}/${until.toLocal().year} ${until.toLocal().hour.toString().padLeft(2, '0')}:${until.toLocal().minute.toString().padLeft(2, '0')}'
          : 'khi có thông báo mới';
      throw Exception(
        'Tài khoản của bạn đang bị ĐÌNH CHỈ hoạt động đến $untilStr. Vui lòng liên hệ Quản trị viên để biết thêm chi tiết.',
      );
    }

    return user;
  }

  Future<UserModel> _fetchUserProfile(String userId) async {
    // Đợi nhẹ để trigger handle_new_user() kịp ghi vào public.users sau signUp
    for (int attempt = 0; attempt < 3; attempt++) {
      final row = await supabaseClient
          .from('users')
          .select()
          .eq('id', userId)
          .maybeSingle();
      if (row != null) {
        return UserModel.fromJson(Map<String, dynamic>.from(row));
      }
      await Future.delayed(const Duration(milliseconds: 350));
    }
    throw Exception(
      'Không tìm thấy hồ sơ người dùng trong public.users. Vui lòng kiểm tra trigger handle_new_user() trên Supabase.',
    );
  }

  @override
  Future<UserModel> register(String fullName, String phone, String password) async {
    final normalizedPhone = PhoneNormalizer.normalizeVietnamPhone(phone);
    if (!PhoneNormalizer.isValidVietnamPhone(normalizedPhone)) {
      throw Exception('Số điện thoại Việt Nam không hợp lệ (cần 9–10 chữ số sau +84).');
    }

    final authEmail = PhoneNormalizer.toAuthEmail(normalizedPhone);
    try {
      final AuthResponse res = await supabaseClient.auth.signUp(
        email: authEmail,
        password: password,
        data: {
          'full_name': fullName.trim(),
          'phone': normalizedPhone,
        },
      );

      if (res.user == null) {
        throw Exception('Không thể tạo tài khoản xác thực.');
      }

      if (res.session == null) {
        throw Exception(
          'Tài khoản đã được tạo nhưng Supabase đang bật "Confirm email". Hãy tắt Confirm email trong Supabase Auth để đăng nhập bằng SĐT ngay lập tức.',
        );
      }

      return await _fetchUserProfile(res.user!.id);
    } catch (e) {
      throw Exception(_mapAuthError(e));
    }
  }

  @override
  Future<UserModel> login(String phone, String password) async {
    final trimmed = phone.trim();
    final authEmail = PhoneNormalizer.toAuthEmail(trimmed);
    if (!trimmed.contains('@') && !PhoneNormalizer.isValidVietnamPhone(trimmed)) {
      throw Exception('Vui lòng nhập đúng số điện thoại Việt Nam (VD: 0987654321).');
    }

    try {
      final AuthResponse res = await supabaseClient.auth.signInWithPassword(
        email: authEmail,
        password: password,
      );

      if (res.user == null) {
        throw Exception('Sai số điện thoại hoặc mật khẩu!');
      }

      final userModel = await _fetchUserProfile(res.user!.id);
      return await _enforceAccountStatus(userModel);
    } catch (e) {
      throw Exception(_mapAuthError(e));
    }
  }

  @override
  Future<UserModel> adminLogin(String identifier, String password) async {
    final trimmed = identifier.trim();
    if (trimmed.isEmpty) {
      throw Exception('Vui lòng nhập Email hoặc Số điện thoại Quản trị viên.');
    }
    final authEmail = PhoneNormalizer.toAuthEmail(trimmed);

    try {
      final AuthResponse res = await supabaseClient.auth.signInWithPassword(
        email: authEmail,
        password: password,
      );

      if (res.user == null) {
        throw Exception('Sai thông tin đăng nhập Quản trị viên!');
      }

      final userModel = await _fetchUserProfile(res.user!.id);
      final checkedUser = await _enforceAccountStatus(userModel);

      // Kiểm tra chặt chẽ (Fail-Closed): bắt buộc RPC is_admin() == true VÀ checkedUser.isAdmin == true
      bool rpcCheck = false;
      try {
        final rpcRes = await supabaseClient.rpc('is_admin');
        rpcCheck = rpcRes == true;
      } catch (_) {
        rpcCheck = false;
      }

      if (!(rpcCheck && checkedUser.isAdmin)) {
        await supabaseClient.auth.signOut();
        throw Exception(
          'Truy cập bị từ chối (403 Forbidden): Tài khoản "${checkedUser.fullName}" có vai trò "${checkedUser.role}", không có quyền Quản trị viên!',
        );
      }

      // Ghi nhật ký đăng nhập Admin vào admin_audit_logs
      try {
        await supabaseClient.rpc('log_admin_session_event', params: {
          'p_action': 'ADMIN_LOGIN',
          'p_reason': 'Đăng nhập vào Trung tâm Quản trị Paws SOS',
        });
      } catch (_) {}

      return checkedUser;
    } catch (e) {
      throw Exception(_mapAuthError(e));
    }
  }

  @override
  Future<UserModel> adminRegister({
    required String fullName,
    required String identifier,
    required String password,
    required String inviteCode,
  }) async {
    final trimmedId = identifier.trim();
    final trimmedCode = inviteCode.trim();
    if (trimmedCode.isEmpty) {
      throw Exception('Vui lòng nhập Mã mời Quản trị viên (Admin Invite Code).');
    }

    final isEmail = trimmedId.contains('@');
    final normalizedPhone = isEmail
        ? '+84${DateTime.now().millisecondsSinceEpoch.toString().substring(4, 13)}'
        : PhoneNormalizer.normalizeVietnamPhone(trimmedId);

    if (!isEmail && !PhoneNormalizer.isValidVietnamPhone(normalizedPhone)) {
      throw Exception('Vui lòng nhập Email hợp lệ hoặc Số điện thoại Việt Nam hợp lệ.');
    }

    final authEmail = isEmail ? trimmedId.toLowerCase() : PhoneNormalizer.toAuthEmail(normalizedPhone);

    try {
      // Bước 1: Xác thực mã mời Admin trước khi tạo tài khoản Auth
      final validRes = await supabaseClient.rpc('verify_admin_invite_code', params: {
        'p_code': trimmedCode,
      });
      if (validRes != true) {
        throw Exception('Mã mời Quản trị viên không hợp lệ, đã hết lượt hoặc đã hết hạn!');
      }

      // Bước 2: Đăng ký tài khoản Supabase Auth
      final AuthResponse res = await supabaseClient.auth.signUp(
        email: authEmail,
        password: password,
        data: {
          'full_name': fullName.trim(),
          'phone': normalizedPhone,
          'email': isEmail ? authEmail : null,
        },
      );

      if (res.user == null) {
        throw Exception('Không thể khởi tạo tài khoản Quản trị viên.');
      }

      if (res.session == null) {
        throw Exception(
          'Tài khoản đã tạo nhưng chưa có phiên đăng nhập (Supabase đang bật Confirm email). Hãy tắt Confirm email rồi thử lại.',
        );
      }

      // Đảm bảo trigger handle_new_user đã tạo dòng trong public.users
      await _fetchUserProfile(res.user!.id);

      // Bước 3: Gọi RPC SECURITY DEFINER để xác nhận mã mời & nâng quyền lên role = 'admin' + ghi Audit Log
      final claimed = await supabaseClient.rpc('claim_admin_role_with_invite', params: {
        'p_code': trimmedCode,
      });

      if (claimed != true) {
        await supabaseClient.auth.signOut();
        throw Exception('Không thể kích hoạt quyền Admin từ mã mời này. Vui lòng kiểm tra lại.');
      }

      return await _fetchUserProfile(res.user!.id);
    } on PostgrestException catch (e) {
      if (e.code == 'PGRST202' || e.message.contains('Could not find the function')) {
        throw Exception(
          'Chưa tìm thấy hàm verify_admin_invite_code / claim_admin_role_with_invite. Hãy chạy file SQL supabase/paws_sos_complete_update.sql trên Supabase SQL Editor trước!',
        );
      }
      throw Exception(_mapAuthError(e));
    } catch (e) {
      throw Exception(_mapAuthError(e));
    }
  }

  @override
  Future<void> logout() async {
    await supabaseClient.auth.signOut();
  }

  @override
  Future<UserModel?> getCurrentUser() async {
    final current = supabaseClient.auth.currentUser;
    if (current == null) return null;
    try {
      final row = await supabaseClient
          .from('users')
          .select()
          .eq('id', current.id)
          .maybeSingle();
      if (row == null) return null;
      return UserModel.fromJson(Map<String, dynamic>.from(row));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final user = supabaseClient.auth.currentUser;
    if (user == null || user.email == null) {
      throw Exception('Vui lòng đăng nhập lại để đổi mật khẩu.');
    }
    if (newPassword.length < 6) {
      throw Exception('Mật khẩu mới phải có tối thiểu 6 ký tự.');
    }

    try {
      // Xác thực lại mật khẩu hiện tại trước khi cho phép đổi
      await supabaseClient.auth.signInWithPassword(
        email: user.email!,
        password: currentPassword,
      );
      await supabaseClient.auth.updateUser(
        UserAttributes(password: newPassword),
      );
    } catch (e) {
      final msg = e.toString().toLowerCase();
      if (msg.contains('invalid login credentials')) {
        throw Exception('Mật khẩu hiện tại không chính xác.');
      }
      if (msg.contains('different from the old password')) {
        throw Exception('Mật khẩu mới không được trùng mật khẩu cũ.');
      }
      throw Exception(_mapAuthError(e));
    }
  }

  @override
  Future<String> sendPasswordReset(String identifier) async {
    final trimmed = identifier.trim();
    if (trimmed.isEmpty) {
      throw Exception('Vui lòng nhập Email hoặc Số điện thoại tài khoản.');
    }

    if (trimmed.contains('@') && !trimmed.toLowerCase().endsWith('@pawssos.com')) {
      try {
        await supabaseClient.auth.resetPasswordForEmail(trimmed.toLowerCase());
        return 'Đã gửi liên kết đặt lại mật khẩu tới $trimmed. Vui lòng kiểm tra hộp thư (kể cả mục Spam).';
      } catch (e) {
        throw Exception(_mapAuthError(e));
      }
    }

    // Tài khoản đăng ký bằng SĐT dùng định danh nội bộ (@pawssos.com), chưa bật cổng SMS OTP
    throw Exception(
      'Tài khoản đăng ký bằng SĐT cần cổng SMS OTP (hoặc Email thật đã liên kết) để đặt lại mật khẩu tự động. '
      'Hãy nhập Email thật nếu bạn đăng ký bằng Email, hoặc liên hệ Quản trị viên để hỗ trợ cấp lại.',
    );
  }
}
