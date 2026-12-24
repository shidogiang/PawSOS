import 'package:flutter_test/flutter_test.dart';
import 'package:paw_sos/core/utils/security_helpers.dart';

void main() {
  group('TC-01: PhoneNormalizer (Chuẩn hóa SĐT Việt Nam E.164)', () {
    test('chuẩn hóa số điện thoại dạng 0987 654 321 thành +84987654321', () {
      expect(
        PhoneNormalizer.normalizeVietnamPhone('0987 654 321'),
        equals('+84987654321'),
      );
      expect(PhoneNormalizer.isValidVietnamPhone('0987 654 321'), isTrue);
      expect(
        PhoneNormalizer.toAuthEmail('0987 654 321'),
        equals('84987654321@pawssos.com'),
      );
    });

    test('chuẩn hóa nhất quán mọi biến thể định dạng SĐT Việt Nam', () {
      const expected = '+84987654321';
      final variants = [
        '0987654321',
        '0987-654-321',
        '0987.654.321',
        '987654321',
        '84987654321',
        '+84 987 654 321',
        '+84 (0)987-654-321',
        '840987654321',
      ];
      for (final raw in variants) {
        expect(
          PhoneNormalizer.normalizeVietnamPhone(raw),
          equals(expected),
          reason: 'Variant "$raw" phải chuẩn hóa về $expected',
        );
        expect(PhoneNormalizer.isValidVietnamPhone(raw), isTrue);
      }
    });

    test('từ chối SĐT rỗng, quá ngắn, quá dài hoặc chứa ký tự không hợp lệ', () {
      expect(PhoneNormalizer.normalizeVietnamPhone('   '), isEmpty);
      expect(PhoneNormalizer.isValidVietnamPhone(''), isFalse);
      expect(PhoneNormalizer.isValidVietnamPhone('098765'), isFalse);
      expect(PhoneNormalizer.isValidVietnamPhone('0987654321098'), isFalse);
      expect(PhoneNormalizer.isValidVietnamPhone('abcdef'), isFalse);
    });

    test('toAuthEmail giữ nguyên email thật (lowercase) và che SĐT bằng maskPhone', () {
      expect(
        PhoneNormalizer.toAuthEmail('  Admin@PawsSOS.com '),
        equals('admin@pawssos.com'),
      );
      expect(
        PhoneNormalizer.maskPhone('0987 654 321'),
        equals('+84987 *** 321'),
      );
    });
  });

  group('TC-10: PureDartSha256 (Chuẩn FIPS 180-4 SHA-256 cho băm CCCD eKYC)', () {
    test('khớp vector chuẩn NIST FIPS 180-4 cho chuỗi rỗng ""', () {
      expect(
        PureDartSha256.hash(''),
        equals('e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855'),
      );
    });

    test('khớp vector chuẩn NIST FIPS 180-4 cho "abc"', () {
      expect(
        PureDartSha256.hash('abc'),
        equals('ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad'),
      );
    });

    test('khớp vector chuẩn NIST FIPS 180-4 đa khối (448-bit / 2 blocks)', () {
      expect(
        PureDartSha256.hash('abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq'),
        equals('248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1'),
      );
    });

    test('băm số CCCD 12 chữ số ra đúng 64 ký tự hex, không chứa bản rõ', () {
      const cccd = '079203012345';
      final digest = PureDartSha256.hash(cccd);
      expect(digest.length, equals(64));
      expect(RegExp(r'^[0-9a-f]{64}$').hasMatch(digest), isTrue);
      expect(digest.contains(cccd), isFalse);
      // Tính tất định & nhạy thay đổi 1 ký tự (avalanche effect)
      expect(PureDartSha256.hash(cccd), equals(digest));
      expect(PureDartSha256.hash('079203012346'), isNot(equals(digest)));
    });
  });
}
