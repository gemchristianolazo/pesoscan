import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:app/core/export/scan_report_exporter.dart';

void main() {
  late Directory documentsDirectory;

  setUp(() async {
    documentsDirectory = await Directory.systemTemp.createTemp(
      'pesoscan_report_test_',
    );
  });

  tearDown(() async {
    await documentsDirectory.delete(recursive: true);
  });

  test('exports all accumulated scans and detection details', () async {
    final exporter = ScanReportExporter(
      documentsDirectoryProvider: () async => documentsDirectory,
    );
    final firstScan = ScanReportScan(
      timestamp: DateTime.utc(2025, 1, 2, 3, 4, 5),
      detections: [
        _detection('bill_50', value: 50),
        _detection('coin_5', value: 5),
      ],
    );
    final secondScan = ScanReportScan(
      timestamp: DateTime.utc(2025, 1, 2, 3, 6, 5),
      detections: [_detection('coin_10', value: 10)],
    );

    final files = await exporter.exportRunningTotal(
      exportedAt: DateTime.utc(2025, 1, 2, 3, 7),
      runningTotal: 65,
      itemCount: 3,
      denominationCounts: {'bill_50': 1, 'coin_5': 1, 'coin_10': 1},
      scans: [firstScan, secondScan],
    );

    final json = jsonDecode(await files.jsonFile.readAsString()) as Map;
    final csvLines = (await files.csvFile.readAsString()).trim().split('\n');

    expect(files.scanHistoryComplete, isTrue);
    expect(files.unrecordedItemCount, 0);
    expect(files.jsonFile.path, endsWith('peso_scan_20250102_030700.json'));
    expect(json['generated_at'], '2025-01-02T03:07:00.000Z');
    expect(json['total_value'], 65);
    expect(json['running_total'], 65);
    expect(json['item_count'], 3);
    expect(json['denomination_counts'], {
      'bill_50': 1,
      'coin_5': 1,
      'coin_10': 1,
    });
    expect(json['scan_history_complete'], isTrue);
    expect(json['scans'], [
      {
        'timestamp': '2025-01-02T03:04:05.000Z',
        'total_value': 55,
        'item_count': 2,
        'detections': [
          _detection('bill_50', value: 50).toJson(),
          _detection('coin_5', value: 5).toJson(),
        ],
      },
      {
        'timestamp': '2025-01-02T03:06:05.000Z',
        'total_value': 10,
        'item_count': 1,
        'detections': [_detection('coin_10', value: 10).toJson()],
      },
    ]);
    expect(csvLines.first, contains('timestamp,class,confidence,value,angle'));
    expect(csvLines[1].split(',').sublist(0, 3), [
      '2025-01-02T03:04:05.000Z',
      'bill_50',
      '0.9',
    ]);
    expect(csvLines[3].split(',').sublist(9, 15), [
      '10.0',
      '1',
      '65.0',
      'detection',
      'true',
      '',
    ]);
    expect(csvLines.last.split(',').sublist(9), [
      '65.0',
      '3',
      '65.0',
      'report_summary',
      'true',
      '0',
    ]);
  });

  test('marks details missing from previously saved totals', () async {
    final exporter = ScanReportExporter(
      documentsDirectoryProvider: () async => documentsDirectory,
    );

    final files = await exporter.exportRunningTotal(
      exportedAt: DateTime.utc(2025, 1, 2),
      runningTotal: 150,
      itemCount: 2,
      denominationCounts: {'bill_50': 1, 'bill_100': 1},
      scans: [
        ScanReportScan(
          timestamp: DateTime.utc(2025, 1, 1),
          detections: [_detection('bill_50', value: 50)],
        ),
      ],
    );
    final json = jsonDecode(await files.jsonFile.readAsString()) as Map;

    expect(files.scanHistoryComplete, isFalse);
    expect(files.unrecordedItemCount, 1);
    expect(json['scan_history_complete'], isFalse);
    expect(json['unrecorded_item_count'], 1);
  });

  test('restores a persisted scan record', () {
    final scan = ScanReportScan(
      timestamp: DateTime.utc(2025, 1, 2, 3, 4, 5),
      detections: [_detection('bill_50', value: 50)],
    );

    final restored = ScanReportScan.fromJson(scan.toJson());

    expect(restored.timestamp, scan.timestamp);
    expect(restored.totalValue, scan.totalValue);
    expect(
      restored.detections.single.toJson(),
      scan.detections.single.toJson(),
    );
  });
}

ScanReportDetection _detection(String className, {required double value}) {
  return ScanReportDetection(
    className: className,
    confidence: 0.9,
    value: value,
    angle: 0.12,
    boundingBox: [0.1, 0.2, 0.3, 0.4],
  );
}
