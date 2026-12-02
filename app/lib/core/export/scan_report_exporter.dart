import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';

class ScanReportDetection {
  const ScanReportDetection({
    required this.className,
    required this.confidence,
    required this.value,
    required this.angle,
    required this.boundingBox,
  });

  final String className;
  final double confidence;
  final double value;
  final double angle;
  final List<double> boundingBox;

  Map<String, Object> toJson() => {
    'class': className,
    'confidence': confidence,
    'value': value,
    'angle': angle,
    'bbox': boundingBox,
  };

  factory ScanReportDetection.fromJson(Object? value) {
    if (value is! Map ||
        value['class'] is! String ||
        value['confidence'] is! num ||
        value['value'] is! num ||
        value['angle'] is! num ||
        value['bbox'] is! List) {
      throw const FormatException('Invalid saved scan detection.');
    }

    final bbox = value['bbox'] as List;
    if (bbox.length != 4 || bbox.any((coordinate) => coordinate is! num)) {
      throw const FormatException('Invalid saved detection bounding box.');
    }

    return ScanReportDetection(
      className: value['class'] as String,
      confidence: (value['confidence'] as num).toDouble(),
      value: (value['value'] as num).toDouble(),
      angle: (value['angle'] as num).toDouble(),
      boundingBox: bbox
          .map((coordinate) => (coordinate as num).toDouble())
          .toList(),
    );
  }
}

class ScanReportScan {
  const ScanReportScan({required this.timestamp, required this.detections});

  final DateTime timestamp;
  final List<ScanReportDetection> detections;

  int get itemCount => detections.length;

  double get totalValue =>
      detections.fold(0, (total, detection) => total + detection.value);

  Map<String, Object> toJson() => {
    'timestamp': timestamp.toUtc().toIso8601String(),
    'total_value': totalValue,
    'item_count': itemCount,
    'detections': detections.map((detection) => detection.toJson()).toList(),
  };

  factory ScanReportScan.fromJson(Object? value) {
    if (value is! Map || value['timestamp'] is! String) {
      throw const FormatException('Invalid saved scan.');
    }
    final timestamp = DateTime.tryParse(value['timestamp'] as String);
    final rawDetections = value['detections'];
    if (timestamp == null || rawDetections is! List) {
      throw const FormatException('Invalid saved scan data.');
    }

    return ScanReportScan(
      timestamp: timestamp,
      detections: rawDetections
          .map(ScanReportDetection.fromJson)
          .toList(growable: false),
    );
  }
}

class ScanReportFiles {
  const ScanReportFiles({
    required this.jsonFile,
    required this.csvFile,
    required this.scanHistoryComplete,
    required this.unrecordedItemCount,
  });

  final File jsonFile;
  final File csvFile;
  final bool scanHistoryComplete;
  final int unrecordedItemCount;
}

class ScanReportExporter {
  ScanReportExporter({Future<Directory> Function()? documentsDirectoryProvider})
    : _documentsDirectoryProvider =
          documentsDirectoryProvider ?? getApplicationDocumentsDirectory;

  final Future<Directory> Function() _documentsDirectoryProvider;

  Future<ScanReportFiles> exportRunningTotal({
    required DateTime exportedAt,
    required double runningTotal,
    required int itemCount,
    required Map<String, int> denominationCounts,
    required List<ScanReportScan> scans,
  }) async {
    final documentsDirectory = await _documentsDirectoryProvider();
    final reportsDirectory = Directory(
      '${documentsDirectory.path}${Platform.pathSeparator}reports',
    );
    await reportsDirectory.create(recursive: true);

    final fileTimestamp = DateFormat('yyyyMMdd_HHmmss').format(exportedAt);
    final baseName = 'peso_scan_$fileTimestamp';
    final exportedAtIso = exportedAt.toUtc().toIso8601String();
    final recordedCounts = <String, int>{};
    var recordedItemCount = 0;
    var recordedTotal = 0.0;
    for (final scan in scans) {
      recordedItemCount += scan.itemCount;
      recordedTotal += scan.totalValue;
      for (final detection in scan.detections) {
        recordedCounts.update(
          detection.className,
          (count) => count + 1,
          ifAbsent: () => 1,
        );
      }
    }
    final scanHistoryComplete =
        denominationCounts.length == recordedCounts.length &&
        denominationCounts.entries.every(
          (entry) => recordedCounts[entry.key] == entry.value,
        );
    final unrecordedItemCount = math.max(0, itemCount - recordedItemCount);
    final legacyTotal = math.max(0.0, runningTotal - recordedTotal);
    var cumulativeTotal = legacyTotal;
    final report = {
      'generated_at': exportedAtIso,
      'total_value': runningTotal,
      'running_total': runningTotal,
      'item_count': itemCount,
      'denomination_counts': denominationCounts,
      'scan_history_complete': scanHistoryComplete,
      'unrecorded_item_count': unrecordedItemCount,
      'scans': scans.map((scan) => scan.toJson()).toList(),
    };

    final jsonFile = File(
      '${reportsDirectory.path}${Platform.pathSeparator}$baseName.json',
    );
    await jsonFile.writeAsString(
      const JsonEncoder.withIndent('  ').convert(report),
    );

    const headers = [
      'timestamp',
      'class',
      'confidence',
      'value',
      'angle',
      'bbox_x',
      'bbox_y',
      'bbox_w',
      'bbox_h',
      'scan_total',
      'item_count',
      'running_total',
      'record_type',
      'history_complete',
      'unrecorded_item_count',
    ];
    final rows = <List<String>>[headers];
    for (final scan in scans) {
      cumulativeTotal += scan.totalValue;
      for (final detection in scan.detections) {
        rows.add([
          scan.timestamp.toUtc().toIso8601String(),
          detection.className,
          detection.confidence.toString(),
          detection.value.toString(),
          detection.angle.toString(),
          ...detection.boundingBox.map((coordinate) => coordinate.toString()),
          scan.totalValue.toString(),
          scan.itemCount.toString(),
          cumulativeTotal.toString(),
          'detection',
          scanHistoryComplete.toString(),
          '',
        ]);
      }
    }
    rows.add([
      exportedAtIso,
      '',
      '',
      '',
      '',
      '',
      '',
      '',
      '',
      runningTotal.toString(),
      itemCount.toString(),
      runningTotal.toString(),
      'report_summary',
      scanHistoryComplete.toString(),
      unrecordedItemCount.toString(),
    ]);

    final csv = rows.map((row) => row.map(_escapeCsv).join(',')).join('\n');
    final csvFile = File(
      '${reportsDirectory.path}${Platform.pathSeparator}$baseName.csv',
    );
    await csvFile.writeAsString('$csv\n');
    return ScanReportFiles(
      jsonFile: jsonFile,
      csvFile: csvFile,
      scanHistoryComplete: scanHistoryComplete,
      unrecordedItemCount: unrecordedItemCount,
    );
  }

  String _escapeCsv(String value) {
    if (!value.contains(',') &&
        !value.contains('"') &&
        !value.contains('\n') &&
        !value.contains('\r')) {
      return value;
    }
    return '"${value.replaceAll('"', '""')}"';
  }
}
