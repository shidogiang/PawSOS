import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Custom EventTransformer tương đương `restartable()` của `bloc_concurrency`.
/// Khi có event mới được bắn vào, tự động hủy subscription của luồng xử lý cũ
/// (ví dụ `emit.forEach(...)`) trước khi mở luồng mới, tránh rò rỉ và ghép chồng stream.
EventTransformer<E> restartable<E>() {
  return (events, mapper) {
    return Stream<E>.multi((controller) {
      StreamSubscription<E>? innerSub;
      var outerDone = false;

      final outerSub = events.listen(
        (event) {
          innerSub?.cancel();
          innerSub = mapper(event).listen(
            controller.add,
            onError: controller.addError,
            onDone: () {
              innerSub = null;
              if (outerDone) controller.close();
            },
          );
        },
        onError: controller.addError,
        onDone: () {
          outerDone = true;
          if (innerSub == null) controller.close();
        },
      );

      controller.onCancel = () async {
        await innerSub?.cancel();
        await outerSub.cancel();
      };
    });
  };
}
