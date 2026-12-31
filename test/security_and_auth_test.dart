import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paw_sos/core/notifications/device_notification_service.dart';
import 'package:paw_sos/core/utils/bloc_transformers.dart';
import 'package:paw_sos/core/utils/kyc_storage_helper.dart';
import 'package:paw_sos/core/utils/security_helpers.dart';
import 'package:paw_sos/features/admin/data/models/admin_models.dart';
import 'package:paw_sos/features/admin/presentation/pages/admin_auth_screen.dart';
import 'package:paw_sos/features/auth/data/models/user_model.dart';
import 'package:paw_sos/features/auth/domain/entities/user_entity.dart';
import 'package:paw_sos/features/auth/domain/repositories/auth_repositories.dart';
import 'package:paw_sos/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:paw_sos/features/auth/presentation/bloc/auth_event.dart';
import 'package:paw_sos/features/auth/presentation/bloc/auth_state.dart';
import 'package:paw_sos/features/auth/presentation/pages/register_screen.dart';
import 'package:paw_sos/features/message/data/models/message_model.dart';
import 'package:paw_sos/features/message/domain/repositories/message_repository.dart';
import 'package:paw_sos/features/message/domain/usecases/send_message_usecase.dart';
import 'package:paw_sos/features/message/domain/usecases/stream_message_usecase.dart';
import 'package:paw_sos/features/message/presentation/bloc/message_bloc.dart';
import 'package:paw_sos/features/message/presentation/bloc/message_event.dart';
import 'package:paw_sos/features/message/presentation/bloc/message_state.dart';
import 'package:paw_sos/features/profile/data/models/profile_model.dart';
import 'package:paw_sos/features/profile/data/models/trust_history_model.dart';
import 'package:paw_sos/features/profile/data/models/trust_policy_config_model.dart';
import 'package:paw_sos/features/profile/domain/repositories/profile_repository.dart';
import 'package:paw_sos/features/profile/domain/usecases/get_profile_usecase.dart';
import 'package:paw_sos/features/profile/domain/usecases/update_avatar_usecase.dart';
import 'package:paw_sos/features/profile/domain/usecases/update_profile_info_usecase.dart';
import 'package:paw_sos/features/profile/presentation/bloc/profile_bloc.dart';
import 'package:paw_sos/features/profile/presentation/bloc/profile_event.dart';
import 'package:paw_sos/features/profile/presentation/bloc/profile_state.dart';

class _FakeAuthRepo implements IAuthRepository {
  UserEntity? nextUser;
  Exception? nextError;
  bool captureOnly = false;

  String? registeredName;
  String? registeredPhone;
  String? registeredPassword;
  String? adminLoginId;
  String? adminRegInviteCode;

  @override
  Future<UserEntity> register({
    required String fullName,
    required String phone,
    required String password,
  }) async {
    registeredName = fullName;
    registeredPhone = phone;
    registeredPassword = password;
    if (captureOnly) throw Exception('MOCK_CAPTURED_REGISTER_OK');
    if (nextError != null) throw nextError!;
    return nextUser!;
  }

  @override
  Future<UserEntity> login(String phone, String password) async {
    if (nextError != null) throw nextError!;
    return nextUser!;
  }

  @override
  Future<UserEntity> adminLogin(String identifier, String password) async {
    adminLoginId = identifier;
    if (nextError != null) throw nextError!;
    return nextUser!;
  }

  @override
  Future<UserEntity> adminRegister({
    required String fullName,
    required String identifier,
    required String password,
    required String inviteCode,
  }) async {
    adminRegInviteCode = inviteCode;
    if (captureOnly) throw Exception('MOCK_CAPTURED_ADMIN_REGISTER');
    if (nextError != null) throw nextError!;
    return nextUser!;
  }

  @override
  Future<void> logout() async {}

  @override
  Future<UserEntity?> getCurrentUser() async => nextUser;

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {}

  @override
  Future<String> sendPasswordReset(String identifier) async => 'ok';
}

class _FakeProfileRepo implements ProfileRepository {
  ProfileModel profile = ProfileModel(
    displayName: 'Nguyễn Văn An',
    phoneNumber: '+84987654321',
    joinDate: 'Thg 12, 2026',
    trustScore: 50,
    rescuedCount: 0,
    reportedCount: 1,
    adoptedCount: 0,
    role: 'reporter',
    kycStatus: 'unverified',
    isKycVerified: false,
    accountStatus: 'active',
  );
  Exception? updateError;
  String? lastUpdatedName;
  String? lastUpdatedEmail;

  @override
  Future<ProfileModel> getProfileData() async => profile;

  @override
  Future<String> uploadAvatar(File imageFile) async => 'https://example.com/avatar.jpg';

  @override
  Future<void> updateProfileInfo({required String fullName, String? email}) async {
    lastUpdatedName = fullName;
    lastUpdatedEmail = email;
    if (updateError != null) throw updateError!;
  }

  @override
  Future<List<TrustHistoryModel>> getTrustScoreHistory() async => const [];

  @override
  Future<TrustPolicyConfigModel> getTrustPolicyConfig() async => const TrustPolicyConfigModel();
}

class _FakeChatRepo implements ChatRepository {
  final Map<String, StreamController<List<ChatMessageModel>>> controllers;

  _FakeChatRepo(this.controllers);

  @override
  Stream<List<ChatMessageModel>> streamMessages(String reportId) =>
      controllers[reportId]!.stream;

  @override
  Future<void> sendMessage(String reportId, String message) async {}

  @override
  Future<void> sendImageMessage(String reportId, File imageFile) async {}
}

void main() {
  group('Nhóm Bảo mật, Xác thực & Mã hóa (TC-01, TC-02, TC-07, TC-10, TC-15)', () {
    testWidgets(
      'TC-01: Chuẩn hóa SĐT Việt Nam E.164 & Đăng ký tài khoản mới trên RegisterScreen (UC00-A)',
      (tester) async {
        // 1. Kiểm chứng PhoneNormalizer mọi biến thể định dạng Việt Nam
        const expectedPhone = '+84987654321';
        for (final raw in [
          '0987 654 321',
          '0987-654-321',
          '0987.654.321',
          '987654321',
          '84987654321',
          '+84 (0)987-654-321',
          '840987654321',
        ]) {
          expect(PhoneNormalizer.normalizeVietnamPhone(raw), equals(expectedPhone));
          expect(PhoneNormalizer.isValidVietnamPhone(raw), isTrue);
        }
        expect(PhoneNormalizer.isValidVietnamPhone('12345'), isFalse);
        expect(PhoneNormalizer.isValidVietnamPhone('abc'), isFalse);
        expect(PhoneNormalizer.toAuthEmail('0987 654 321'), equals('84987654321@pawssos.com'));
        expect(PhoneNormalizer.toAuthEmail('  Admin@PawsSOS.org '), equals('admin@pawssos.org'));
        expect(PhoneNormalizer.maskPhone('0987 654 321'), equals('+84987 *** 321'));

        // 2. Kiểm chứng AuthBloc phát AuthLoading -> AuthSuccess (role=reporter, trust_score=50)
        final blocRepo = _FakeAuthRepo()
          ..nextUser = UserModel.fromJson({
            'id': 'u-tc01',
            'full_name': 'Nguyễn Văn An',
            'phone_number': expectedPhone,
            'trust_score': 50,
            'is_kyc_verified': false,
            'role': 'reporter',
            'account_status': 'active',
            'created_at': '2026-12-23T00:00:00Z',
          });
        await tester.runAsync(() async {
          final authBloc = AuthBloc(authRepository: blocRepo);
          final states = <AuthState>[];
          final sub = authBloc.stream.listen(states.add);

          authBloc.add(const AuthRegisterSubmitted(
            fullName: 'Nguyễn Văn An',
            phone: expectedPhone,
            password: '123456',
          ));
          await Future<void>.delayed(const Duration(milliseconds: 20));

          expect(states.length, equals(2));
          expect(states[0], isA<AuthLoading>());
          expect(states[1], isA<AuthSuccess>());
          final user = (states[1] as AuthSuccess).user;
          expect(user.role, equals('reporter'));
          expect(user.trustScore, equals(50));
          expect(user.accountStatus, equals('active'));
          await sub.cancel();
          await authBloc.close();
        });

        // 3. Kiểm chứng RegisterScreen chuẩn hóa "0987 654 321" thành "+84987654321" khi gửi form
        tester.view.physicalSize = const Size(1080, 1920);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final widgetRepo = _FakeAuthRepo()..captureOnly = true;
        await tester.pumpWidget(
          BlocProvider(
            create: (_) => AuthBloc(authRepository: widgetRepo),
            child: const MaterialApp(home: RegisterScreen()),
          ),
        );
        await tester.pump();

        final fields = find.byType(TextField);
        expect(fields, findsNWidgets(4));
        await tester.enterText(fields.at(0), 'Nguyễn Văn An');
        await tester.enterText(fields.at(1), '0987 654 321');
        await tester.enterText(fields.at(2), '123456');
        await tester.enterText(fields.at(3), '123456');
        await tester.pump();

        await tester.tap(find.byType(Checkbox));
        await tester.pump();
        await tester.tap(find.byType(ElevatedButton));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(widgetRepo.registeredName, equals('Nguyễn Văn An'));
        expect(widgetRepo.registeredPhone, equals(expectedPhone));
        expect(widgetRepo.registeredPassword, equals('123456'));
      },
    );

    test(
      'TC-02: Chống leo thang đặc quyền cấp cột trên public.users (GAP-02)',
      () async {
        // ProfileBloc chỉ cho phép cập nhật fullName/email; cột nhạy cảm (trust_score, role) bất biến
        // và khi server trigger protect_user_sensitive_fields từ chối sẽ giữ nguyên đặc quyền gốc.
        final repo = _FakeProfileRepo()
          ..updateError = Exception(
            'Security Violation: Người dùng không được tự ý sửa role hoặc trust_score!',
          );
        final bloc = ProfileBloc(
          getProfileUseCase: GetProfileUseCase(repo),
          updateAvatarUseCase: UpdateAvatarUseCase(repo),
          updateProfileInfoUseCase: UpdateProfileInfoUseCase(repo),
        );

        bloc.add(LoadProfileData());
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(bloc.state, isA<ProfileLoaded>());
        expect((bloc.state as ProfileLoaded).role, equals('reporter'));
        expect((bloc.state as ProfileLoaded).trustScore, equals(50));
        expect((bloc.state as ProfileLoaded).isAdmin, isFalse);

        bloc.add(const UpdateProfileInfoRequested(fullName: 'Hacker', email: 'a@b.com'));
        await Future<void>.delayed(const Duration(milliseconds: 20));

        final after = bloc.state as ProfileLoaded;
        expect(after.isFeedbackError, isTrue);
        expect(after.feedbackMessage, contains('Security Violation'));
        expect(after.role, equals('reporter'));
        expect(after.trustScore, equals(50));
        expect(after.isAdmin, isFalse);

        await bloc.close();
      },
    );

    test(
      'TC-07: Cô lập phòng chat riêng tư rescue_chats & hủy stream phòng cũ chống ghép chồng (GAP-04)',
      () async {
        // 1. Kiểm chứng restartable<E>() hủy triệt để inner stream phòng A khi chuyển sang phòng B
        final roomACtrl = StreamController<List<ChatMessageModel>>();
        final roomBCtrl = StreamController<List<ChatMessageModel>>();
        final roomUnauthorizedCtrl = StreamController<List<ChatMessageModel>>();
        var roomACanceled = false;
        roomACtrl.onCancel = () => roomACanceled = true;

        final chatRepo = _FakeChatRepo({
          'room-A': roomACtrl,
          'room-B': roomBCtrl,
          'room-UserC': roomUnauthorizedCtrl,
        });
        final chatBloc = ChatBloc(
          streamMessagesUseCase: StreamMessagesUseCase(chatRepo),
          sendMessageUseCase: SendMessageUseCase(chatRepo),
        );

        // User C (bên thứ ba) truy cập phòng không thuộc ca cứu hộ -> RLS trả mảng rỗng []
        chatBloc.add(StartListeningChat('room-UserC'));
        await Future<void>.delayed(const Duration(milliseconds: 10));
        roomUnauthorizedCtrl.add(const []);
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(chatBloc.state, isA<ChatLoaded>());
        expect((chatBloc.state as ChatLoaded).messages, isEmpty);

        // Reporter/Rescuer mở phòng A, nhận tin nhắn GPS Realtime
        chatBloc.add(StartListeningChat('room-A'));
        await Future<void>.delayed(const Duration(milliseconds: 10));
        final gpsMsg = ChatMessageModel.fromJson({
          'id': 'm1',
          'report_id': 'room-A',
          'sender_id': 'rescuer-1',
          'message': '[LOC]10.7769,106.7009',
          'created_at': '2026-12-23T10:00:00Z',
        });
        roomACtrl.add([gpsMsg]);
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect((chatBloc.state as ChatLoaded).messages.single.message, equals('[LOC]10.7769,106.7009'));

        // Chuyển sang phòng B -> stream phòng A phải bị hủy ngay lập tức (BUG-02 / restartable)
        chatBloc.add(StartListeningChat('room-B'));
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(roomACanceled, isTrue);

        // Kiểm chứng thêm hàm restartable<String>() trực tiếp
        final outer = StreamController<String>();
        final inner1 = StreamController<String>();
        var inner1Canceled = false;
        inner1.onCancel = () => inner1Canceled = true;
        final sub = restartable<String>()(
          outer.stream,
          (e) => e == '1' ? inner1.stream : Stream.value('ok'),
        ).listen((_) {});
        outer.add('1');
        await Future<void>.delayed(const Duration(milliseconds: 10));
        outer.add('2');
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(inner1Canceled, isTrue);

        await sub.cancel();
        await outer.close();
        await inner1.close();
        await chatBloc.close();
        await roomACtrl.close();
        await roomBCtrl.close();
        await roomUnauthorizedCtrl.close();

        // Kiểm chứng định dạng xem trước & quy tắc ẩn thông báo đẩy trên thiết bị khi nhắn tin
        expect(
          DeviceNotificationService.formatMessagePreview('[IMG]https://example.com/pet.jpg'),
          equals('📷 Đã gửi một hình ảnh'),
        );
        expect(
          DeviceNotificationService.formatMessagePreview('[LOC]10.7769,106.7009'),
          equals('📍 Đã chia sẻ vị trí GPS'),
        );
        expect(
          DeviceNotificationService.formatMessagePreview('Bé đang nằm dưới gốc cây'),
          equals('Bé đang nằm dưới gốc cây'),
        );
        expect(
          DeviceNotificationService.shouldSuppressForActiveChat(
            reportId: 'room-A',
            activeChatReportId: 'room-A',
            isAppInForeground: true,
          ),
          isTrue,
        );
        expect(
          DeviceNotificationService.shouldSuppressForActiveChat(
            reportId: 'room-A',
            activeChatReportId: 'room-A',
            isAppInForeground: false,
          ),
          isFalse,
        );
        expect(
          DeviceNotificationService.shouldSuppressForActiveChat(
            reportId: 'room-B',
            activeChatReportId: 'room-A',
            isAppInForeground: true,
          ),
          isFalse,
        );
      },
    );

    test(
      'TC-10: Băm số CCCD chuẩn NIST FIPS 180-4 SHA-256 & không lộ bản rõ khi nộp eKYC (UC03)',
      () {
        // 3 vector kiểm chuẩn chính thức NIST FIPS 180-4
        expect(
          PureDartSha256.hash(''),
          equals('e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855'),
        );
        expect(
          PureDartSha256.hash('abc'),
          equals('ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad'),
        );
        expect(
          PureDartSha256.hash('abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq'),
          equals('248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1'),
        );

        // Băm số CCCD 12 chữ số -> đúng 64 ký tự hex thường, tất định, hiệu ứng tuyết lở, không chứa bản rõ
        const cccd = '079203012345';
        final digest = PureDartSha256.hash(cccd);
        expect(digest.length, equals(64));
        expect(RegExp(r'^[0-9a-f]{64}$').hasMatch(digest), isTrue);
        expect(digest.contains(cccd), isFalse);
        expect(PureDartSha256.hash(cccd), equals(digest));
        expect(PureDartSha256.hash('079203012346'), isNot(equals(digest)));

        // OBS-06: Kiểm chứng tham chiếu bucket private kyc_documents & trích xuất path cho Signed URL
        final ref = KycStorageHelper.buildStorageReference('uid-1/front.jpg');
        expect(ref, equals('kyc_documents/uid-1/front.jpg'));
        expect(KycStorageHelper.extractPrivateObjectPath(ref), equals('uid-1/front.jpg'));
        expect(
          KycStorageHelper.extractPrivateObjectPath(
            'https://example.supabase.co/storage/v1/object/public/kyc_documents/uid-1/front.jpg',
          ),
          equals('uid-1/front.jpg'),
        );
        expect(
          KycStorageHelper.extractPrivateObjectPath(
            'https://example.supabase.co/storage/v1/object/public/report_images/kyc/uid-1/front.jpg',
          ),
          isNull,
        );
      },
    );

    testWidgets(
      'TC-15: Đăng ký Admin bằng Mã mời PAWS-ADMIN-2026 & Bảo vệ is_admin() chặn 403 Forbidden (UC17)',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 1920);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        // 1. Kiểm chứng AdminInviteCodeModel.isUsable (hợp lệ / hết lượt / hết hạn)
        final validCode = AdminInviteCodeModel.fromJson({
          'id': 'inv-1',
          'code': 'PAWS-ADMIN-2026',
          'max_uses': 10,
          'current_uses': 2,
          'is_active': true,
          'expires_at': DateTime.now().toUtc().add(const Duration(days: 5)).toIso8601String(),
          'created_at': DateTime.now().toUtc().toIso8601String(),
        });
        final exhaustedCode = AdminInviteCodeModel.fromJson({
          'id': 'inv-2',
          'code': 'USED-UP',
          'max_uses': 1,
          'current_uses': 1,
          'is_active': true,
          'created_at': DateTime.now().toUtc().toIso8601String(),
        });
        expect(validCode.isUsable, isTrue);
        expect(exhaustedCode.isUsable, isFalse);

        // 2. AdminRegisterScreen bắt buộc mật khẩu >= 8 ký tự và truyền đúng PAWS-ADMIN-2026
        final regRepo = _FakeAuthRepo()..captureOnly = true;
        await tester.pumpWidget(
          BlocProvider(
            key: const ValueKey('tc15_admin_register'),
            create: (_) => AuthBloc(authRepository: regRepo),
            child: const MaterialApp(home: AdminRegisterScreen()),
          ),
        );
        await tester.pump();

        final regFields = find.byType(TextFormField);
        expect(regFields, findsNWidgets(5));
        await tester.enterText(regFields.at(0), 'Admin QA Test');
        await tester.enterText(regFields.at(1), 'admin.qa@pawssos.com');
        await tester.enterText(regFields.at(2), '123456');
        await tester.enterText(regFields.at(3), '123456');
        await tester.enterText(regFields.at(4), 'PAWS-ADMIN-2026');
        await tester.pump();

        await tester.tap(find.text('TẠO TÀI KHOẢN ADMIN'));
        await tester.pump();
        expect(find.textContaining('tối thiểu 8 ký tự'), findsOneWidget);
        expect(regRepo.adminRegInviteCode, isNull);

        await tester.enterText(regFields.at(2), 'Admin@2026');
        await tester.enterText(regFields.at(3), 'Admin@2026');
        await tester.pump();
        await tester.tap(find.text('TẠO TÀI KHOẢN ADMIN'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(regRepo.adminRegInviteCode, equals('PAWS-ADMIN-2026'));

        // 3. AdminLoginScreen chặn tài khoản reporter với thông báo 403 Forbidden
        final loginRepo = _FakeAuthRepo()
          ..nextError = Exception(
            'Truy cập bị từ chối (403 Forbidden): Tài khoản "An" có vai trò "reporter", không có quyền Quản trị viên!',
          );
        await tester.pumpWidget(
          BlocProvider(
            key: const ValueKey('tc15_admin_login'),
            create: (_) => AuthBloc(authRepository: loginRepo),
            child: const MaterialApp(home: AdminLoginScreen()),
          ),
        );
        await tester.pump();

        final loginFields = find.byType(TextFormField);
        await tester.enterText(loginFields.at(0), '0987654321');
        await tester.enterText(loginFields.at(1), '123456');
        await tester.pump();
        await tester.tap(find.text('ĐĂNG NHẬP QUẢN TRỊ'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(loginRepo.adminLoginId, equals('0987654321'));
        expect(find.textContaining('403 Forbidden'), findsOneWidget);
      },
    );
  });
}
