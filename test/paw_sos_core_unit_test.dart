import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:paw_sos/core/config/app_config.dart';
import 'package:paw_sos/core/utils/bloc_transformers.dart';
import 'package:paw_sos/core/utils/security_helpers.dart';
import 'package:paw_sos/features/adoption/data/models/adoption_tracking_model.dart';
import 'package:paw_sos/features/auth/data/models/user_model.dart';
import 'package:paw_sos/features/notification/data/models/notification_model.dart';
import 'package:paw_sos/features/report/data/models/animal_report_model.dart';
import 'package:paw_sos/features/rescue/data/datasources/rescue_remote_data_source.dart';
import 'package:paw_sos/features/vet_clinic/data/models/vet_clinic_model.dart';

void main() {
  group('1. PhoneNormalizer (Chuẩn hóa SĐT Việt Nam E.164)', () {
    test('Chuẩn hóa đa dạng định dạng SĐT sang +84...', () {
      expect(PhoneNormalizer.normalizeVietnamPhone('0987 654 321'), '+84987654321');
      expect(PhoneNormalizer.normalizeVietnamPhone('987654321'), '+84987654321');
      expect(PhoneNormalizer.normalizeVietnamPhone('84987654321'), '+84987654321');
      expect(PhoneNormalizer.normalizeVietnamPhone('+84 (987)-654.321'), '+84987654321');
      expect(PhoneNormalizer.normalizeVietnamPhone('840987654321'), '+84987654321');
      expect(PhoneNormalizer.normalizeVietnamPhone('   '), '');
    });

    test('Kiểm tra tính hợp lệ SĐT Việt Nam (9–10 chữ số sau +84)', () {
      expect(PhoneNormalizer.isValidVietnamPhone('0987654321'), isTrue);
      expect(PhoneNormalizer.isValidVietnamPhone('+84901234567'), isTrue);
      expect(PhoneNormalizer.isValidVietnamPhone('12345'), isFalse);
      expect(PhoneNormalizer.isValidVietnamPhone('abc'), isFalse);
    });

    test('Chuyển đổi SĐT sang Auth Email nội bộ và giữ nguyên Email thật', () {
      expect(PhoneNormalizer.toAuthEmail('0987 654 321'), '84987654321@pawssos.com');
      expect(PhoneNormalizer.toAuthEmail('  Admin@PawsSOS.org '), 'admin@pawssos.org');
    });

    test('Che chữ số giữa SĐT khi hiển thị bảo mật (maskPhone)', () {
      expect(PhoneNormalizer.maskPhone('0987654321'), '+84987 *** 321');
      expect(PhoneNormalizer.maskPhone('123'), '123');
    });
  });

  group('2. PureDartSha256 (Chuẩn mật mã NIST FIPS 180-4 cho băm CCCD eKYC)', () {
    test('Khớp chính xác 3 vector kiểm chuẩn chính thức NIST FIPS 180-4', () {
      // Vector 1: chuỗi rỗng
      expect(
        PureDartSha256.hash(''),
        'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
      );
      // Vector 2: "abc"
      expect(
        PureDartSha256.hash('abc'),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
      // Vector 3: chuỗi 56 bytes (2 khối 512-bit)
      expect(
        PureDartSha256.hash('abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq'),
        '248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1',
      );
    });

    test('Băm số CCCD 12 chữ số ra chuỗi hex 64 ký tự nhất quán và không lộ bản rõ', () {
      const cccd = '079201012345';
      final h1 = PureDartSha256.hash(cccd);
      final h2 = PureDartSha256.hash(cccd);
      final hOther = PureDartSha256.hash('079201012346');

      expect(h1.length, 64);
      expect(h1, h2);
      expect(h1, isNot(hOther));
      expect(h1.contains(cccd), isFalse);
    });
  });

  group('3. Custom EventTransformer restartable() (Chống chồng stream Realtime)', () {
    test('Hủy ngay subscription cũ khi phát sự kiện mới', () async {
      final transformer = restartable<int>();
      final inputController = StreamController<int>();
      final cancelledStreams = <int>[];
      final emitted = <int>[];

      final outStream = transformer(inputController.stream, (event) {
        late StreamController<int> inner;
        inner = StreamController<int>(
          onCancel: () {
            cancelledStreams.add(event);
          },
        );
        // Phát giá trị ban đầu ngay lập tức
        Future.microtask(() {
          if (!inner.isClosed) inner.add(event * 10);
        });
        return inner.stream;
      });

      final sub = outStream.listen(emitted.add);

      inputController.add(1);
      await Future.delayed(const Duration(milliseconds: 20));
      inputController.add(2);
      await Future.delayed(const Duration(milliseconds: 20));

      expect(cancelledStreams, contains(1));
      expect(emitted, [10, 20]);

      await sub.cancel();
      await inputController.close();
    });
  });

  group('4. AdoptionTrackingModel (Theo dõi hậu nhận nuôi 4 tuần & Server Clock)', () {
    test('Chống nhảy cóc tuần: thiếu tuần 2 hoặc 3 thì allFourWeeksSubmitted = false', () {
      final skipped = AdoptionTrackingModel(
        id: 't1',
        reportId: 'r1',
        adopterId: 'u1',
        week1Image: 'https://example.com/w1.jpg',
        week2Image: null,
        week3Image: null,
        week4Image: 'https://example.com/w4.jpg',
        trackingStatus: 'OVERDUE',
        createdAt: DateTime.now().toUtc(),
      );
      expect(skipped.allFourWeeksSubmitted, isFalse);
      expect(skipped.imageForWeek(1), isNotNull);
      expect(skipped.imageForWeek(2), isNull);
      expect(skipped.imageForWeek(5), isNull);

      final complete = AdoptionTrackingModel(
        id: 't2',
        reportId: 'r2',
        adopterId: 'u1',
        week1Image: 'w1.jpg',
        week2Image: 'w2.jpg',
        week3Image: 'w3.jpg',
        week4Image: 'w4.jpg',
        trackingStatus: 'COMPLETED',
        createdAt: DateTime.now().toUtc(),
      );
      expect(complete.allFourWeeksSubmitted, isTrue);
      expect(complete.isExpired(), isFalse);
    });

    test('Phát hiện hết hạn (> 4 tuần thiếu ảnh) & tuần bỏ lỡ theo độ lệch giờ Server', () {
      final stage = AppConfig.trackingStageDuration;
      final createdAt = DateTime.now().toUtc().subtract(stage * 5);
      final expiredModel = AdoptionTrackingModel(
        id: 't3',
        reportId: 'r3',
        adopterId: 'u1',
        week1Image: 'w1.jpg',
        trackingStatus: 'IN_PROGRESS',
        createdAt: createdAt,
      );

      expect(expiredModel.rawElapsedWeek(), greaterThan(4));
      expect(expiredModel.currentWeek, 4);
      expect(expiredModel.isExpired(), isTrue);
      expect(expiredModel.computeMissedWeeks(), [2, 3, 4]);
    });

    test('Định dạng đếm ngược thông minh cho cả chế độ Demo (phút) và Thật (ngày)', () {
      expect(AdoptionTrackingModel.formatCountdown(Duration.zero), '00:00');
      expect(AdoptionTrackingModel.formatCountdown(const Duration(seconds: -5)), '00:00');
      expect(AdoptionTrackingModel.formatCountdown(const Duration(minutes: 1, seconds: 5)), '01:05');
      expect(
        AdoptionTrackingModel.formatCountdown(const Duration(hours: 2, minutes: 5, seconds: 9)),
        '2g 05p 09s',
      );
      expect(
        AdoptionTrackingModel.formatCountdown(const Duration(days: 6, hours: 23, minutes: 4)),
        '6 ngày 23g 04p',
      );
    });

    test('Parse JSON từ Supabase đầy đủ các trường hậu kiểm mới', () {
      final model = AdoptionTrackingModel.fromJson({
        'id': 'track-1',
        'report_id': 'rep-1',
        'adopter_id': 'user-1',
        'week_1_image': 'https://img/1.jpg',
        'tracking_status': 'OVERDUE',
        'created_at': '2026-12-01T00:00:00Z',
        'is_overdue': true,
        'verified_by_admin': false,
        'overdue_penalty_count': 1,
        'missed_weeks': [2],
      });
      expect(model.id, 'track-1');
      expect(model.isOverdue, isTrue);
      expect(model.overduePenaltyCount, 1);
      expect(model.missedWeeks, [2]);
    });
  });

  group('5. VetClinicModel (Đánh giá giờ mở cửa OSM & JSON ngoại tuyến)', () {
    test('evaluateOpenNow xử lý đúng 24/7, chuỗi rỗng và khung giờ mở cả ngày', () {
      expect(VetClinicModel.evaluateOpenNow('24/7'), isTrue);
      expect(VetClinicModel.evaluateOpenNow('Mo-Su 24/7'), isTrue);
      expect(VetClinicModel.evaluateOpenNow(''), isNull);
      expect(VetClinicModel.evaluateOpenNow('Không rõ'), isNull);
      expect(VetClinicModel.evaluateOpenNow('00:00-23:59'), isTrue);
    });

    test('Tuần tự hóa và giải tuần tự JSON lưu phòng khám ngoại tuyến', () {
      const clinic = VetClinicModel(
        id: 'osm_node_123',
        name: 'Phòng khám Thú y PawsCare',
        address: '123 Lê Văn Việt, Thủ Đức',
        phone: '0901234567',
        lat: 10.845,
        lng: 106.794,
        openingHours: '24/7',
        isOpenNow: true,
        isCustomSaved: true,
      );
      final restored = VetClinicModel.fromJson(clinic.toJson());
      expect(restored.id, clinic.id);
      expect(restored.name, clinic.name);
      expect(restored.isOpenNow, isTrue);
      expect(restored.isCustomSaved, isTrue);
    });
  });

  group('6. CancelMissionResult, UserModel, AnimalReportModel & NotificationModel', () {
    test('CancelMissionResult ánh xạ chính xác phản hồi phạt hủy giữa đường (-15 điểm)', () {
      final res = CancelMissionResult.fromJson({
        'success': true,
        'is_en_route': true,
        'moved_meters': 125.4,
        'penalty_points': -15,
        'new_trust_score': 85,
        'message': 'Đã hủy ca giữa đường.',
      });
      expect(res.success, isTrue);
      expect(res.isEnRoute, isTrue);
      expect(res.movedMeters, 125.4);
      expect(res.penaltyPoints, -15);
      expect(res.newTrustScore, 85);
    });

    test('UserModel ánh xạ đủ trường RBAC, KYC và trạng thái đình chỉ', () {
      final user = UserModel.fromJson({
        'id': 'u-admin',
        'full_name': 'Đỗ Trường Giang',
        'phone_number': '+84987654321',
        'trust_score': 100,
        'is_kyc_verified': true,
        'role': 'rescuer',
        'kyc_status': 'verified',
        'account_status': 'active',
        'created_at': '2026-12-01T10:00:00Z',
      });
      expect(user.role, 'rescuer');
      expect(user.isKycVerified, isTrue);
      expect(user.trustScore, 100);
      expect(user.toJson()['kyc_status'], 'verified');
    });

    test('AnimalReportModel ánh xạ đủ tọa độ nhiễu, tọa độ xuất phát và điều kiện', () {
      final report = AnimalReportModel.fromJson({
        'id': 'rep-99',
        'reporter_id': 'u1',
        'rescuer_id': 'u2',
        'animal_type': 'Chó cỏ',
        'conditions': ['Bị thương', 'Suy kiệt'],
        'status': 'IN_PROGRESS',
        'description': 'Chó bị thương chân sau',
        'image_url': 'https://example.com/a.jpg',
        'noise_lat': 10.776,
        'noise_lng': 106.701,
        'rescuer_start_lat': 10.770,
        'rescuer_start_lng': 106.695,
        'claimed_at': '2026-12-20T08:00:00Z',
        'created_at': '2026-12-20T07:55:00Z',
      });
      expect(report.conditions, ['Bị thương', 'Suy kiệt']);
      expect(report.rescuerStartLat, 10.770);
      expect(report.status, 'IN_PROGRESS');
    });

    test('NotificationModel ánh xạ reportId và tính timeAgo chuẩn', () {
      final now = DateTime.now().subtract(const Duration(minutes: 12));
      final noti = NotificationModel.fromJson({
        'id': 'n1',
        'user_id': 'u1',
        'report_id': 'rep-99',
        'title': 'SOS Đang Được Xử Lý',
        'body': 'Hiệp sĩ đang trên đường tới',
        'type': 'RESCUE',
        'is_read': false,
        'created_at': now.toIso8601String(),
      });
      expect(noti.reportId, 'rep-99');
      expect(noti.timeAgo, '12p trước');
    });
  });
}
