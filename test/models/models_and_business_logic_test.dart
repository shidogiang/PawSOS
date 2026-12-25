import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:paw_sos/core/config/app_config.dart';
import 'package:paw_sos/features/admin/data/models/admin_models.dart';
import 'package:paw_sos/features/adoption/data/models/adoption_tracking_model.dart';
import 'package:paw_sos/features/auth/data/models/user_model.dart';
import 'package:paw_sos/features/report/data/models/animal_report_model.dart';
import 'package:paw_sos/features/rescue/data/datasources/rescue_remote_data_source.dart';
import 'package:paw_sos/features/vet_clinic/data/models/vet_clinic_model.dart';

void main() {
  group('TC-08 & TC-09: CancelMissionResult mapping (Hủy tại chỗ vs Hủy giữa đường)', () {
    test('parse kết quả hủy tại chỗ (< 50m) không trừ điểm', () {
      final res = CancelMissionResult.fromJson({
        'success': true,
        'is_en_route': false,
        'moved_meters': 18.4,
        'penalty_points': 0,
        'new_trust_score': 100,
        'message': 'Đã hủy ca tại vị trí xuất phát (di chuyển 18 m < 50 m). Không bị trừ điểm.',
      });
      expect(res.success, isTrue);
      expect(res.isEnRoute, isFalse);
      expect(res.movedMeters, closeTo(18.4, 0.01));
      expect(res.penaltyPoints, equals(0));
      expect(res.newTrustScore, equals(100));
    });

    test('parse kết quả hủy giữa đường (>= 50m) tự động trừ -15 điểm', () {
      final res = CancelMissionResult.fromJson({
        'success': true,
        'is_en_route': true,
        'moved_meters': 120.0,
        'penalty_points': -15,
        'new_trust_score': 85,
        'message': 'Đã hủy ca giữa đường (di chuyển 120 m). Hệ thống tự động trừ 15 điểm tín nhiệm!',
      });
      expect(res.success, isTrue);
      expect(res.isEnRoute, isTrue);
      expect(res.movedMeters, equals(120.0));
      expect(res.penaltyPoints, equals(-15));
      expect(res.newTrustScore, equals(85));
    });
  });

  group('TC-13 & TC-14: AdoptionTrackingModel (Chống chỉnh giờ & Chống nhảy cóc 4 tuần)', () {
    test('serverOffset vô hiệu hóa gian lận chỉnh đồng hồ thiết bị tiến 14 ngày', () {
      final realServerNow = DateTime.now().toUtc();
      // Giả lập hồ sơ vừa tạo 10 giây trước theo giờ server
      final createdAt = realServerNow.subtract(const Duration(seconds: 10));
      final model = AdoptionTrackingModel(
        id: 'trk-1',
        reportId: 'rep-1',
        adopterId: 'usr-1',
        trackingStatus: 'IN_PROGRESS',
        createdAt: createdAt,
      );

      // Khi đồng hồ thiết bị chạy nhanh hơn server 14 ngày => serverOffset = -14 ngày
      // Nếu áp dụng offset (serverNow - deviceNow), vẫn nằm ở Tuần 1 (không nhảy sang Tuần 3/4)
      final fakeCreatedAtIfDeviceAhead = createdAt.subtract(const Duration(days: 14));
      final tamperedView = AdoptionTrackingModel(
        id: 'trk-1',
        reportId: 'rep-1',
        adopterId: 'usr-1',
        trackingStatus: 'IN_PROGRESS',
        createdAt: fakeCreatedAtIfDeviceAhead,
      );
      // Nếu không có serverOffset, device nghĩ đã quá 4 tuần (expired!)
      expect(tamperedView.rawElapsedWeek(serverOffset: Duration.zero), greaterThan(4));
      // Có serverOffset = -14 ngày -> tính lại chính xác Tuần 1!
      final correctedOffset = const Duration(days: -14);
      expect(tamperedView.rawElapsedWeek(serverOffset: correctedOffset), equals(1));
      expect(tamperedView.currentWeekWithOffset(correctedOffset), equals(1));
      expect(model.currentWeek, equals(1));
    });

    test('chống nhảy cóc: có ảnh Tuần 1 và Tuần 4 nhưng thiếu Tuần 2-3 => chưa hoàn thành', () {
      final stage = AppConfig.trackingStageDuration;
      final createdAt = DateTime.now().toUtc().subtract(stage * 3 + const Duration(seconds: 15));
      final model = AdoptionTrackingModel(
        id: 'trk-skip',
        reportId: 'rep-2',
        adopterId: 'usr-2',
        week1Image: 'https://example.com/w1.jpg',
        week2Image: null,
        week3Image: null,
        week4Image: 'https://example.com/w4.jpg',
        trackingStatus: 'OVERDUE',
        createdAt: createdAt,
        isOverdue: true,
        missedWeeks: const [2, 3],
      );

      expect(model.allFourWeeksSubmitted, isFalse);
      expect(model.computeMissedWeeks(), equals([2, 3]));
      expect(model.isCurrentWeekSubmitted(), isTrue); // Tuần 4 đã nộp
    });

    test('đủ 4/4 ảnh => allFourWeeksSubmitted == true và không bị isExpired', () {
      final stage = AppConfig.trackingStageDuration;
      final model = AdoptionTrackingModel(
        id: 'trk-done',
        reportId: 'rep-3',
        adopterId: 'usr-3',
        week1Image: 'https://example.com/1.jpg',
        week2Image: 'https://example.com/2.jpg',
        week3Image: 'https://example.com/3.jpg',
        week4Image: 'https://example.com/4.jpg',
        trackingStatus: 'COMPLETED',
        createdAt: DateTime.now().toUtc().subtract(stage * 6),
      );
      expect(model.allFourWeeksSubmitted, isTrue);
      expect(model.isExpired(), isFalse);
    });

    test('formatCountdown hiển thị đúng định dạng giây/phút/giờ/ngày', () {
      expect(AdoptionTrackingModel.formatCountdown(const Duration(seconds: -5)), equals('00:00'));
      expect(AdoptionTrackingModel.formatCountdown(const Duration(minutes: 1, seconds: 5)), equals('01:05'));
      expect(AdoptionTrackingModel.formatCountdown(const Duration(hours: 2, minutes: 3, seconds: 4)), equals('2g 03p 04s'));
      expect(AdoptionTrackingModel.formatCountdown(const Duration(days: 6, hours: 5, minutes: 9)), equals('6 ngày 5g 09p'));
    });
  });

  group('TC-15..TC-19: AdminModels, UserModel & AnimalReportModel parsing', () {
    test('AdminInviteCodeModel.isUsable kiểm tra active, lượt dùng và hạn dùng', () {
      final valid = AdminInviteCodeModel.fromJson({
        'id': 'inv-1',
        'code': 'PAWS-ADMIN-2026',
        'max_uses': 10,
        'current_uses': 2,
        'is_active': true,
        'expires_at': DateTime.now().toUtc().add(const Duration(days: 5)).toIso8601String(),
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });
      expect(valid.isUsable, isTrue);

      final exhausted = AdminInviteCodeModel.fromJson({
        'id': 'inv-2',
        'code': 'USED-UP',
        'max_uses': 1,
        'current_uses': 1,
        'is_active': true,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });
      expect(exhausted.isUsable, isFalse);

      final expired = AdminInviteCodeModel.fromJson({
        'id': 'inv-3',
        'code': 'EXPIRED',
        'max_uses': 5,
        'current_uses': 0,
        'is_active': true,
        'expires_at': DateTime.now().toUtc().subtract(const Duration(minutes: 1)).toIso8601String(),
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });
      expect(expired.isUsable, isFalse);
    });

    test('UserModel.isAdmin & AdminAuditLogModel old_data/new_data & ExactLocationResult', () {
      final admin = UserModel.fromJson({
        'id': 'u-admin',
        'full_name': 'Admin QA',
        'phone_number': '+84999000111',
        'trust_score': 200,
        'is_kyc_verified': true,
        'role': 'admin',
        'kyc_status': 'verified',
        'account_status': 'active',
        'created_at': '2026-12-20T00:00:00Z',
      });
      expect(admin.isAdmin, isTrue);

      final reporter = UserModel.fromJson({
        'id': 'u-rep',
        'full_name': 'Nguyễn Văn An',
        'phone_number': '+84987654321',
        'trust_score': 50,
        'is_kyc_verified': false,
        'role': 'reporter',
        'account_status': 'active',
        'created_at': '2026-12-20T00:00:00Z',
      });
      expect(reporter.isAdmin, isFalse);
      expect(reporter.trustScore, equals(50));

      final log = AdminAuditLogModel.fromJson({
        'id': 'log-1',
        'admin_id': 'u-admin',
        'admin': {'full_name': 'Admin QA'},
        'action': 'ADMIN_UPDATE_SYSTEM_SETTING',
        'target_table': 'system_settings',
        'target_id': 'u-admin',
        'reason': 'Tăng mức phạt hủy giữa đường',
        'old_data': {'key': 'cancel_en_route_penalty_points', 'value': '-15'},
        'new_data': {'key': 'cancel_en_route_penalty_points', 'value': '-20'},
        'created_at': '2026-12-23T00:00:00Z',
      });
      expect(log.oldData?['value'], equals('-15'));
      expect(log.newData?['value'], equals('-20'));

      final exact = ExactLocationResult.fromJson({
        'report_id': 'r-1',
        'exact_lat': 10.7769,
        'exact_lng': 106.7009,
      });
      expect(exact.exactLat, closeTo(10.7769, 1e-6));
      expect(exact.exactLng, closeTo(106.7009, 1e-6));

      final report = AnimalReportModel.fromJson({
        'id': 'r-1',
        'reporter_id': 'u-rep',
        'animal_type': 'Chó',
        'conditions': ['Bị thương'],
        'status': 'OPEN',
        'description': 'Chó bị thương ở chân',
        'image_url': 'https://example.com/dog.jpg',
        'noise_lat': 10.7795,
        'noise_lng': 106.7021,
        'created_at': '2026-12-23T00:00:00Z',
      });
      expect(report.noiseLat, isNotNull);
      expect(report.noiseLng, isNotNull);

      // OBS-08: Kiểm chứng tính khoảng cách thực tế thay thế mock '~ 2.5 km'
      expect(report.distanceLabelFrom(null), equals('Chưa rõ vị trí'));
      // Cách ~317m -> hiển thị theo mét
      final nearLabel = report.distanceLabelFrom(const LatLng(10.7769, 106.7009));
      expect(nearLabel, matches(RegExp(r'^~ \d+ m$')));
      // Cách ~15km -> hiển thị theo km
      final farLabel = report.distanceLabelFrom(const LatLng(10.9000, 106.7009));
      expect(farLabel, matches(RegExp(r'^~ \d+\.\d km$')));
    });
  });

  group('TC-22: VetClinicModel (Phân tích opening_hours & JSON ngoại tuyến)', () {
    test('evaluateOpenNow nhận diện 24/7, rỗng và khung giờ hợp lệ', () {
      expect(VetClinicModel.evaluateOpenNow('24/7'), isTrue);
      expect(VetClinicModel.evaluateOpenNow('Mo-Su 24/7'), isTrue);
      expect(VetClinicModel.evaluateOpenNow(''), isNull);
      expect(VetClinicModel.evaluateOpenNow('by appointment'), isNull);
      // Khung giờ bao phủ trọn ngày 00:00-23:59 luôn mở
      expect(VetClinicModel.evaluateOpenNow('00:00-23:59'), isTrue);
    });

    test('toJson / fromJson bảo toàn đầy đủ thông tin phòng khám đã lưu ngoại tuyến', () {
      const clinic = VetClinicModel(
        id: 'osm_node_12345',
        name: 'Phòng khám Thú y PetPro 24/7',
        address: '123 Nguyễn Văn Cừ, Q.5, TP.HCM',
        phone: '0912345678',
        lat: 10.7626,
        lng: 106.6822,
        openingHours: '24/7',
        isOpenNow: true,
        note: 'Cấp cứu đêm',
        isCustomSaved: true,
      );

      final roundTrip = VetClinicModel.fromJson(clinic.toJson());
      expect(roundTrip.id, equals(clinic.id));
      expect(roundTrip.name, equals(clinic.name));
      expect(roundTrip.phone, equals(clinic.phone));
      expect(roundTrip.isOpenNow, isTrue);
      expect(roundTrip.isCustomSaved, isTrue);
    });
  });
}
