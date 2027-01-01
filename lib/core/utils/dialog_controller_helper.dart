import 'package:flutter/material.dart';

/// Giải phóng danh sách [TextEditingController] cục bộ sau khi hộp thoại đóng xong
/// hiệu ứng chuyển cảnh (tránh rò rỉ bộ nhớ đồng thời không văng lỗi dispose sớm).
void disposeControllersAfterDialog(Iterable<TextEditingController> controllers) {
  final list = controllers.toList(growable: false);
  Future<void>.delayed(const Duration(milliseconds: 350), () {
    for (final ctrl in list) {
      ctrl.dispose();
    }
  });
}
