import 'dart:convert';

import 'package:flutter/services.dart';

class DenominationConfig {
  const DenominationConfig({
    required this.label,
    required this.value,
    required this.kind,
  });

  final String label;
  final double value;
  final String kind;

  factory DenominationConfig.fromJson(Map<String, dynamic> json) {
    final value = (json['value'] as num?)?.toDouble();
    if (value == null || value < 0) {
      throw FormatException(
        'Denomination value must be a non-negative number.',
      );
    }
    return DenominationConfig(
      label: json['label'] as String? ?? '',
      value: value,
      kind: json['kind'] as String? ?? 'unknown',
    );
  }
}

class ModelConfig {
  const ModelConfig({
    required this.id,
    required this.displayName,
    required this.assetPath,
    required this.task,
    required this.inputWidth,
    required this.inputHeight,
    required this.modelVersion,
    required this.confidenceThreshold,
    required this.classes,
  });

  final String id;
  final String displayName;
  final String assetPath;
  final String task;
  final int inputWidth;
  final int inputHeight;
  final String modelVersion;
  final double confidenceThreshold;
  final Map<String, DenominationConfig> classes;

  DenominationConfig? denominationFor(String className) => classes[className];

  factory ModelConfig.fromJson(Map<String, dynamic> json) {
    final classesJson = json['classes'];
    if (classesJson is! Map) {
      throw const FormatException('Model manifest must define classes.');
    }
    final task = json['task'] as String? ?? '';
    if (task != 'obb') {
      throw FormatException('Unsupported model task: $task. Expected obb.');
    }
    final width = json['inputWidth'] as int?;
    final height = json['inputHeight'] as int?;
    if (width == null || height == null || width <= 0 || height <= 0) {
      throw const FormatException('Model input dimensions are invalid.');
    }
    final threshold = (json['confidenceThreshold'] as num?)?.toDouble() ?? 0.25;
    if (threshold <= 0 || threshold > 1) {
      throw const FormatException(
        'Confidence threshold must be between 0 and 1.',
      );
    }
    return ModelConfig(
      id:
          json['id'] as String? ??
          (throw const FormatException('Missing model id.')),
      displayName: json['displayName'] as String? ?? 'Unnamed model',
      assetPath:
          json['assetPath'] as String? ??
          (throw const FormatException('Missing model asset path.')),
      task: task,
      inputWidth: width,
      inputHeight: height,
      modelVersion: json['modelVersion'] as String? ?? 'unknown',
      confidenceThreshold: threshold,
      classes: {
        for (final entry in classesJson.entries)
          entry.key as String: DenominationConfig.fromJson(
            Map<String, dynamic>.from(entry.value as Map),
          ),
      },
    );
  }
}

class ModelCatalog {
  const ModelCatalog._();

  static Future<ModelConfig> loadActive() async {
    final raw = await rootBundle.loadString('assets/models/catalog.json');
    final json = jsonDecode(raw);
    if (json is! Map<String, dynamic>) {
      throw const FormatException('Model catalog must be a JSON object.');
    }
    final activeId = json['activeModelId'] as String?;
    final models = json['models'];
    if (activeId == null || models is! List) {
      throw const FormatException(
        'Model catalog is missing activeModelId or models.',
      );
    }
    final match = models
        .whereType<Map>()
        .map((model) => ModelConfig.fromJson(Map<String, dynamic>.from(model)))
        .where((model) => model.id == activeId)
        .toList(growable: false);
    if (match.length != 1) {
      throw FormatException(
        'Active model "$activeId" was not found exactly once.',
      );
    }
    return match.single;
  }
}
