import 'dart:convert';
import 'dart:typed_data';

/// Chuẩn hóa và kiểm tra số điện thoại Việt Nam nhất quán giữa Đăng ký, Đăng nhập & KYC.
class PhoneNormalizer {
  /// Chuẩn hóa mọi định dạng: `0987 654 321`, `987654321`, `84987654321`, `+84 987-654-321`
  /// về dạng chuẩn E.164 `+84987654321`.
  static String normalizeVietnamPhone(String rawInput) {
    final stripped = rawInput.trim().replaceAll(RegExp(r'[\s\-\.\(\)]'), '');
    if (stripped.isEmpty) return '';

    String digits = stripped.replaceAll(RegExp(r'[^\d]'), '');
    if (digits.isEmpty) return '';

    if (digits.startsWith('840') && digits.length >= 11) {
      digits = '84${digits.substring(3)}';
    } else if (digits.startsWith('0')) {
      digits = '84${digits.substring(1)}';
    } else if (!digits.startsWith('84')) {
      digits = '84$digits';
    }

    return '+$digits';
  }

  /// Kiểm tra SĐT Việt Nam hợp lệ (sau `+84` có 9–10 chữ số).
  static bool isValidVietnamPhone(String rawInput) {
    final normalized = normalizeVietnamPhone(rawInput);
    return RegExp(r'^\+84\d{9,10}$').hasMatch(normalized);
  }

  /// Chuyển SĐT chuẩn hóa thành email nội bộ cho Supabase Auth (không có dấu + hay khoảng trắng).
  static String toAuthEmail(String rawInput) {
    final trimmed = rawInput.trim();
    if (trimmed.contains('@')) {
      return trimmed.toLowerCase();
    }
    final normalized = normalizeVietnamPhone(trimmed);
    final digitsOnly = normalized.replaceAll('+', '');
    return '$digitsOnly@pawssos.com';
  }

  /// Che bớt chữ số giữa để hiển thị bảo mật: `+84 987 *** 321`.
  static String maskPhone(String phone) {
    final normalized = normalizeVietnamPhone(phone);
    if (normalized.length < 10) return phone;
    final prefix = normalized.substring(0, 6);
    final suffix = normalized.substring(normalized.length - 3);
    return '$prefix *** $suffix';
  }
}

/// Thuật toán băm SHA-256 thuần Dart chuẩn FIPS 180-4 (không cần cài thêm package).
/// Dùng để băm số CCCD trước khi gửi lên `kyc_requests.id_card_number_hash`.
class PureDartSha256 {
  static const List<int> _k = <int>[
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
    0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
    0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
    0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
    0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
    0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
  ];

  static int _rotr(int x, int n) => ((x & 0xffffffff) >>> n) | ((x << (32 - n)) & 0xffffffff);

  static String hash(String input) {
    final bytes = utf8.encode(input);
    final bitLength = bytes.length * 8;

    final paddedLength = ((bytes.length + 9 + 63) ~/ 64) * 64;
    final data = Uint8List(paddedLength);
    data.setRange(0, bytes.length, bytes);
    data[bytes.length] = 0x80;

    final view = ByteData.sublistView(data);
    view.setUint32(paddedLength - 8, (bitLength ~/ 0x100000000) & 0xffffffff, Endian.big);
    view.setUint32(paddedLength - 4, bitLength & 0xffffffff, Endian.big);

    var h0 = 0x6a09e667;
    var h1 = 0xbb67ae85;
    var h2 = 0x3c6ef372;
    var h3 = 0xa54ff53a;
    var h4 = 0x510e527f;
    var h5 = 0x9b05688c;
    var h6 = 0x1f83d9ab;
    var h7 = 0x5be0cd19;

    final w = Uint32List(64);

    for (var offset = 0; offset < paddedLength; offset += 64) {
      for (var i = 0; i < 16; i++) {
        w[i] = view.getUint32(offset + i * 4, Endian.big);
      }
      for (var i = 16; i < 64; i++) {
        final s0 = _rotr(w[i - 15], 7) ^ _rotr(w[i - 15], 18) ^ (w[i - 15] >>> 3);
        final s1 = _rotr(w[i - 2], 17) ^ _rotr(w[i - 2], 19) ^ (w[i - 2] >>> 10);
        w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
      }

      var a = h0, b = h1, c = h2, d = h3, e = h4, f = h5, g = h6, h = h7;

      for (var i = 0; i < 64; i++) {
        final s1 = _rotr(e, 6) ^ _rotr(e, 11) ^ _rotr(e, 25);
        final ch = (e & f) ^ ((~e & 0xffffffff) & g);
        final temp1 = (h + s1 + ch + _k[i] + w[i]) & 0xffffffff;
        final s0 = _rotr(a, 2) ^ _rotr(a, 13) ^ _rotr(a, 22);
        final maj = (a & b) ^ (a & c) ^ (b & c);
        final temp2 = (s0 + maj) & 0xffffffff;

        h = g;
        g = f;
        f = e;
        e = (d + temp1) & 0xffffffff;
        d = c;
        c = b;
        b = a;
        a = (temp1 + temp2) & 0xffffffff;
      }

      h0 = (h0 + a) & 0xffffffff;
      h1 = (h1 + b) & 0xffffffff;
      h2 = (h2 + c) & 0xffffffff;
      h3 = (h3 + d) & 0xffffffff;
      h4 = (h4 + e) & 0xffffffff;
      h5 = (h5 + f) & 0xffffffff;
      h6 = (h6 + g) & 0xffffffff;
      h7 = (h7 + h) & 0xffffffff;
    }

    final digest = [h0, h1, h2, h3, h4, h5, h6, h7];
    return digest.map((v) => v.toRadixString(16).padLeft(8, '0')).join();
  }
}
