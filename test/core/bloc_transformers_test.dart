import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:paw_sos/core/utils/bloc_transformers.dart';

void main() {
  group('TC-07 / BUG-02: Custom restartable<E>() EventTransformer', () {
    test('hủy triệt để inner stream cũ khi có event mới (chống ghép chồng phòng chat)', () async {
      final outerController = StreamController<String>();
      final roomAController = StreamController<String>();
      final roomBController = StreamController<String>();

      var roomACanceled = false;
      roomAController.onCancel = () {
        roomACanceled = true;
      };

      final transformer = restartable<String>();
      final output = <String>[];

      final transformed = transformer(
        outerController.stream,
        (event) => event == 'roomA' ? roomAController.stream : roomBController.stream,
      );

      final sub = transformed.listen(output.add);

      outerController.add('roomA');
      await Future<void>.delayed(const Duration(milliseconds: 10));
      roomAController.add('msg_A1');
      await Future<void>.delayed(const Duration(milliseconds: 10));

      // Chuyển sang phòng chat B -> stream phòng A phải bị hủy ngay lập tức
      outerController.add('roomB');
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(roomACanceled, isTrue);

      // Tin nhắn mới từ phòng B đi qua bình thường
      roomBController.add('msg_B1');
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(output, equals(['msg_A1', 'msg_B1']));

      await sub.cancel();
      await roomAController.close();
      await roomBController.close();
      await outerController.close();
    });
  });
}
