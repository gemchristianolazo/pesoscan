import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:ultralytics_yolo/ultralytics_yolo.dart';

import 'package:app/core/counting/temporal_detection_smoother.dart';

void main() {
  test('uses the five-frame majority while preserving current geometry', () {
    final smoother = TemporalDetectionSmoother();
    final first = _detection('coin_1', 0.1);
    final second = _detection('coin_5', 0.1);

    smoother.addFrame([first]);
    smoother.addFrame([first]);
    smoother.addFrame([second]);
    smoother.addFrame([second]);
    final smoothed = smoother.addFrame([second]).single;

    expect(smoothed.className, 'coin_5');
    expect(smoothed.normalizedBox, second.normalizedBox);
    expect(smoothed.obbPointsNormalized, second.obbPointsNormalized);
  });

  test('clear removes previous frame history', () {
    final smoother = TemporalDetectionSmoother();
    smoother.addFrame([_detection('coin_1', 0.1)]);
    smoother.addFrame([_detection('coin_1', 0.1)]);
    smoother.clear();

    final result = smoother.addFrame([_detection('coin_5', 0.1)]).single;

    expect(result.className, 'coin_5');
  });
}

YOLOResult _detection(String className, double left) {
  final box = Rect.fromLTWH(left, 0.2, 0.2, 0.2);
  return YOLOResult(
    classIndex: 0,
    className: className,
    confidence: 0.9,
    boundingBox: box,
    normalizedBox: box,
    obbPointsNormalized: [
      {'x': left, 'y': 0.2},
      {'x': left + 0.2, 'y': 0.2},
      {'x': left + 0.2, 'y': 0.4},
      {'x': left, 'y': 0.4},
    ],
  );
}
