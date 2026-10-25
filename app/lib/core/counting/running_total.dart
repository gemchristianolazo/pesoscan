class RunningTotal {
  final Map<String, int> _counts = <String, int>{};

  Map<String, int> get counts => Map.unmodifiable(_counts);

  bool get isEmpty => _counts.isEmpty;

  void restore(Map<String, int> counts) {
    _counts
      ..clear()
      ..addAll(counts);
  }

  void add(Iterable<String> classNames) {
    for (final className in classNames) {
      _counts.update(className, (count) => count + 1, ifAbsent: () => 1);
    }
  }

  double valueFor(double Function(String className) denominationValue) {
    return _counts.entries.fold(
      0,
      (total, entry) => total + entry.value * denominationValue(entry.key),
    );
  }

  void reset() => _counts.clear();
}
