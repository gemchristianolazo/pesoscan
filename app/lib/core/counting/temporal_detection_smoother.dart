import 'package:ultralytics_yolo/ultralytics_yolo.dart';

/// Stabilizes detection labels across a bounded number of consecutive frames.
class TemporalDetectionSmoother {
  TemporalDetectionSmoother({this.windowSize = 5}) : assert(windowSize > 0);

  final int windowSize;
  final List<List<YOLOResult>> _frames = [];

  List<YOLOResult> addFrame(List<YOLOResult> detections) {
    final current = _sortByPosition(detections);
    _frames.add(current);
    if (_frames.length > windowSize) {
      _frames.removeAt(0);
    }

    return [
      for (var index = 0; index < current.length; index++)
        _withSmoothedClass(current[index], _majorityFor(index)),
    ];
  }

  void clear() => _frames.clear();

  String _majorityFor(int slot) {
    final labels = [
      for (final frame in _frames)
        if (slot < frame.length) frame[slot].className,
    ];
    if (labels.isEmpty) return '';

    final counts = <String, int>{};
    for (final label in labels) {
      counts.update(label, (count) => count + 1, ifAbsent: () => 1);
    }
    final majority = counts.entries.reduce(
      (best, entry) => entry.value > best.value ? entry : best,
    );
    return majority.value > _frames.length / 2 ? majority.key : '';
  }

  YOLOResult _withSmoothedClass(YOLOResult result, String className) {
    if (className.isEmpty || className == result.className) return result;
    return YOLOResult(
      classIndex: result.classIndex,
      className: className,
      confidence: result.confidence,
      boundingBox: result.boundingBox,
      normalizedBox: result.normalizedBox,
      mask: result.mask,
      keypoints: result.keypoints,
      keypointConfidences: result.keypointConfidences,
      angle: result.angle,
      obbPoints: result.obbPoints,
      obbPointsNormalized: result.obbPointsNormalized,
    );
  }

  static List<YOLOResult> _sortByPosition(List<YOLOResult> detections) {
    final sorted = [...detections];
    sorted.sort((a, b) {
      final aBox = a.normalizedBox;
      final bBox = b.normalizedBox;
      final vertical = aBox.center.dy.compareTo(bBox.center.dy);
      if (vertical != 0) return vertical;
      return aBox.center.dx.compareTo(bBox.center.dx);
    });
    return sorted;
  }
}
