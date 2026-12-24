import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:paw_sos/features/admin/presentation/pages/admin_auth_screen.dart';
import 'package:paw_sos/features/auth/domain/entities/user_entity.dart';
import 'package:paw_sos/features/auth/domain/repositories/auth_repositories.dart';
import 'package:paw_sos/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:paw_sos/features/auth/presentation/pages/register_screen.dart';
import 'package:paw_sos/features/vet_clinic/data/models/vet_clinic_model.dart';
import 'package:paw_sos/features/vet_clinic/domain/repositories/vet_clinic_repository.dart';
import 'package:paw_sos/features/vet_clinic/presentation/bloc/vet_clinic_bloc.dart';
import 'package:paw_sos/features/vet_clinic/presentation/pages/vet_clinics_screen.dart';

class _CapturingAuthRepo implements IAuthRepository {
  String? registeredName;
  String? registeredPhone;
  String? registeredPassword;

  String? adminLoginId;
  String? adminRegInviteCode;

  bool failAdminLogin403 = false;

  @override
  Future<UserEntity> register({
    required String fullName,
    required String phone,
    required String password,
  }) async {
    registeredName = fullName;
    registeredPhone = phone;
    registeredPassword = password;
    throw Exception('MOCK_CAPTURED_REGISTER_OK');
  }

  @override
  Future<UserEntity> adminLogin(String identifier, String password) async {
    adminLoginId = identifier;
    if (failAdminLogin403) {
      throw Exception(
        'Truy cập bị từ chối (403 Forbidden): Tài khoản không có quyền Quản trị viên!',
      );
    }
    throw Exception('MOCK_CAPTURED_ADMIN_LOGIN');
  }

  @override
  Future<UserEntity> adminRegister({
    required String fullName,
    required String identifier,
    required String password,
    required String inviteCode,
  }) async {
    adminRegInviteCode = inviteCode;
    throw Exception('MOCK_CAPTURED_ADMIN_REGISTER');
  }

  @override
  Future<UserEntity> login(String phone, String password) => throw UnimplementedError();

  @override
  Future<void> logout() async {}

  @override
  Future<UserEntity?> getCurrentUser() async => null;

  @override
  Future<void> changePassword({required String currentPassword, required String newPassword}) async {}

  @override
  Future<String> sendPasswordReset(String identifier) async => '';
}

class _FakeVetRepo implements VetClinicRepository {
  final List<VetClinicModel> saved = [];
  final List<VetClinicModel> nearby;

  _FakeVetRepo(this.nearby);

  @override
  Future<List<VetClinicModel>> getSavedClinics() async => List.unmodifiable(saved);

  @override
  Future<void> removeSavedClinic(String clinicId) async {
    saved.removeWhere((c) => c.id == clinicId);
  }

  @override
  Future<void> saveClinic(VetClinicModel clinic) async {
    saved.removeWhere((c) => c.id == clinic.id);
    saved.insert(0, clinic);
  }

  @override
  Future<List<VetClinicModel>> searchNearbyVets({
    required double lat,
    required double lng,
    double radiusMeters = 8000,
  }) async => nearby;
}

class _MockGeoPlatform extends GeolocatorPlatform {
  @override
  Future<bool> isLocationServiceEnabled() async => true;
  @override
  Future<LocationPermission> checkPermission() async => LocationPermission.whileInUse;
  @override
  Future<Position?> getLastKnownPosition({bool forceLocationManager = false}) async => Position(
        latitude: 10.7769,
        longitude: 106.7009,
        timestamp: DateTime.now(),
        accuracy: 10,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: 0,
        headingAccuracy: 0,
        speed: 0,
        speedAccuracy: 0,
      );
  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) async =>
      (await getLastKnownPosition())!;
  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) => const Stream.empty();
}

void main() {
  setUp(() {
    GeolocatorPlatform.instance = _MockGeoPlatform();
  });

  group('Widget Tests: RegisterScreen (TC-01), AdminAuthScreen (TC-15), VetClinicsScreen (TC-22)', () {
    testWidgets('TC-01: RegisterScreen chuẩn hóa "0987 654 321" thành "+84987654321" khi gửi form',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _CapturingAuthRepo();

      await tester.pumpWidget(
        BlocProvider(
          create: (_) => AuthBloc(authRepository: repo),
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

      expect(repo.registeredName, equals('Nguyễn Văn An'));
      expect(repo.registeredPhone, equals('+84987654321'));
      expect(repo.registeredPassword, equals('123456'));
    });

    testWidgets('TC-15: AdminLoginScreen hiển thị thông báo 403 Forbidden khi reporter đăng nhập',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _CapturingAuthRepo()..failAdminLogin403 = true;

      await tester.pumpWidget(
        BlocProvider(
          create: (_) => AuthBloc(authRepository: repo),
          child: const MaterialApp(home: AdminLoginScreen()),
        ),
      );
      await tester.pump();

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), '0987654321');
      await tester.enterText(fields.at(1), '123456');
      await tester.pump();

      await tester.tap(find.text('ĐĂNG NHẬP QUẢN TRỊ'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(repo.adminLoginId, equals('0987654321'));
      expect(find.textContaining('403 Forbidden'), findsOneWidget);
    });

    testWidgets('TC-15: AdminRegisterScreen truyền đúng mã mời PAWS-ADMIN-2026', (tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _CapturingAuthRepo();

      await tester.pumpWidget(
        BlocProvider(
          create: (_) => AuthBloc(authRepository: repo),
          child: const MaterialApp(home: AdminRegisterScreen()),
        ),
      );
      await tester.pump();

      final fields = find.byType(TextFormField);
      expect(fields, findsNWidgets(5));

      await tester.enterText(fields.at(0), 'Admin QA Test');
      await tester.enterText(fields.at(1), 'admin.qa@pawssos.com');
      await tester.enterText(fields.at(2), '123456');
      await tester.enterText(fields.at(3), '123456');
      await tester.enterText(fields.at(4), 'PAWS-ADMIN-2026');
      await tester.pump();

      await tester.tap(find.text('TẠO TÀI KHOẢN ADMIN'));
      await tester.pump();
      // Mật khẩu Admin bắt buộc >= 8 ký tự
      expect(find.textContaining('tối thiểu 8 ký tự'), findsOneWidget);
      expect(repo.adminRegInviteCode, isNull);

      await tester.enterText(fields.at(2), 'Admin@2026');
      await tester.enterText(fields.at(3), 'Admin@2026');
      await tester.pump();

      await tester.tap(find.text('TẠO TÀI KHOẢN ADMIN'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(repo.adminRegInviteCode, equals('PAWS-ADMIN-2026'));
    });

    testWidgets('TC-22: VetClinicsScreen hiển thị phòng khám ưu tiên mở cửa & nút lọc 24/7',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _FakeVetRepo(const [
        VetClinicModel(
          id: 'osm_node_101',
          name: 'Bệnh viện Thú y Sài Gòn 24/7',
          address: '123 Lê Lợi, Q.1',
          phone: '02838123456',
          lat: 10.775,
          lng: 106.701,
          openingHours: '24/7',
          isOpenNow: true,
          distanceKm: 0.8,
        ),
      ]);

      await tester.pumpWidget(
        BlocProvider(
          create: (_) => VetClinicBloc(repository: repo),
          child: const MaterialApp(home: VetClinicsScreen()),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Trạm Thú Y Gần Đây'), findsOneWidget);
      expect(find.text('Chỉ hiện đang mở / 24/7'), findsOneWidget);
      expect(find.text('Bệnh viện Thú y Sài Gòn 24/7'), findsOneWidget);
    });
  });
}
