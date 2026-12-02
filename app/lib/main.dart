import 'dart:math' as math;
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ultralytics_yolo/ultralytics_yolo.dart';

import 'core/counting/running_total.dart';
import 'core/counting/temporal_detection_smoother.dart';
import 'core/export/scan_report_exporter.dart';
import 'core/model_catalog/model_config.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PesoScanApp());
}

class PesoScanApp extends StatelessWidget {
  const PesoScanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PesoScan',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xff0b6e4f),
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xfff8f7f2),
        useMaterial3: true,
      ),
      home: const StartupScreen(),
    );
  }
}

class StartupScreen extends StatefulWidget {
  const StartupScreen({super.key});

  @override
  State<StartupScreen> createState() => _StartupScreenState();
}

class _StartupScreenState extends State<StartupScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animationController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat(reverse: true);
  late Future<_InitializedModel> _initialization;

  @override
  void initState() {
    super.initState();
    _initialization = _initialize();
  }

  Future<_InitializedModel> _initialize() async {
    final config = await ModelCatalog.loadActive();
    final yolo = YOLO(modelPath: config.assetPath, task: YOLOTask.obb);
    await yolo.loadModel();
    return _InitializedModel(config: config, yolo: yolo);
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_InitializedModel>(
      future: _initialization,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _StartupError(
            error: snapshot.error!,
            onRetry: () => setState(() => _initialization = _initialize()),
          );
        }
        if (snapshot.hasData) {
          return ScanHome(
            modelConfig: snapshot.data!.config,
            yolo: snapshot.data!.yolo,
          );
        }
        return _BrandedLoadingScreen(animation: _animationController);
      },
    );
  }
}

class _InitializedModel {
  const _InitializedModel({required this.config, required this.yolo});

  final ModelConfig config;
  final YOLO yolo;
}

class _BrandedLoadingScreen extends StatelessWidget {
  const _BrandedLoadingScreen({required this.animation});

  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xff03164a),
      body: AnimatedBuilder(
        animation: animation,
        builder: (context, child) => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Transform.scale(
                scale: 0.96 + animation.value * 0.04,
                child: Container(
                  width: 156,
                  height: 156,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(34),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(
                          0xff00d9ff,
                        ).withValues(alpha: 0.28 + animation.value * 0.18),
                        blurRadius: 28,
                        spreadRadius: 3,
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Image.asset(
                    'assets/branding/pesoscan_icon.png',
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              const SizedBox(height: 28),
              const Text(
                'PesoScan',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 34,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Smart Philippine Currency Detection',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Color(0xff9edfff),
                  fontSize: 14,
                  letterSpacing: 0.2,
                ),
              ),
              const SizedBox(height: 32),
              SizedBox(
                width: 120,
                child: LinearProgressIndicator(
                  minHeight: 3,
                  borderRadius: BorderRadius.circular(3),
                  backgroundColor: const Color(0xff173b82),
                  color: const Color(0xff00d9ff),
                  value: 0.45 + animation.value * 0.35,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Preparing scanner...',
                style: TextStyle(color: Color(0xff7ca9d6), fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StartupError extends StatelessWidget {
  const _StartupError({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xff03164a),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.error_outline,
                color: Color(0xffffcc66),
                size: 48,
              ),
              const SizedBox(height: 18),
              const Text(
                'PesoScan could not start',
                style: TextStyle(color: Colors.white, fontSize: 20),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Text(
                '$error',
                style: const TextStyle(color: Color(0xffb7c9e8), fontSize: 12),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 22),
              FilledButton(onPressed: onRetry, child: const Text('Try again')),
            ],
          ),
        ),
      ),
    );
  }
}

class ScanHome extends StatefulWidget {
  const ScanHome({super.key, required this.modelConfig, required this.yolo});

  final ModelConfig modelConfig;
  final YOLO yolo;

  @override
  State<ScanHome> createState() => _ScanHomeState();
}

class _ScanHomeState extends State<ScanHome> {
  final _controller = YOLOViewController();
  final _picker = ImagePicker();
  final _moneyFormat = NumberFormat('#,##0.00');
  final _reportExporter = ScanReportExporter();
  late final YOLO _yolo = widget.yolo;
  late final ModelConfig _modelConfig = widget.modelConfig;

  List<YOLOResult> _liveResults = const [];
  List<YOLOResult> _stillResults = const [];
  Uint8List? _stillBytes;
  Uint8List? _annotatedBytes;
  DateTime? _stillTimestamp;
  final List<ScanReportScan> _runningScans = [];
  int _tab = 0;
  bool _busy = false;
  bool _exportingReport = false;
  bool _currentScanAdded = false;
  bool _showCurrentDetails = false;
  bool _showRunningDetails = false;
  final _runningSession = RunningTotal();
  final _liveSmoother = TemporalDetectionSmoother();
  static const _runningTotalStorageKey = 'running_total_counts';
  static const _runningScansStorageKey = 'running_total_scans';

  double get _total => (_tab == 0 ? _liveResults : _stillResults).fold(
    0,
    (sum, result) =>
        sum + (_modelConfig.denominationFor(result.className)?.value ?? 0),
  );

  List<YOLOResult> get _results => _tab == 0 ? _liveResults : _stillResults;

  double get _runningTotal => _runningSession.valueFor(
    (className) => _modelConfig.denominationFor(className)?.value ?? 0,
  );

  @override
  void initState() {
    super.initState();
    _requestCamera();
    _restoreRunningTotal();
    _controller.setShowOverlays(false);
  }

  Future<void> _restoreRunningTotal() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(_runningTotalStorageKey);
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final counts = <String, int>{
            for (final entry in decoded.entries)
              if (entry.key is String && entry.value is int)
                entry.key as String: entry.value as int,
          };
          if (mounted) {
            setState(() => _runningSession.restore(counts));
          }
        }
      } catch (_) {
        _showMessage('Saved running total could not be restored.');
      }
    }

    final rawScans = preferences.getString(_runningScansStorageKey);
    if (rawScans == null) return;
    try {
      final decoded = jsonDecode(rawScans);
      if (decoded is! List) {
        throw const FormatException('Saved scan history is not a list.');
      }
      final scans = decoded
          .map(ScanReportScan.fromJson)
          .toList(growable: false);
      if (mounted) {
        setState(() {
          _runningScans
            ..clear()
            ..addAll(scans);
        });
      }
    } catch (error) {
      _showMessage('Saved scan details could not be restored: $error');
    }
  }

  Future<void> _persistRunningTotal() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      _runningTotalStorageKey,
      jsonEncode(_runningSession.counts),
    );
    await preferences.setString(
      _runningScansStorageKey,
      jsonEncode(_runningScans.map((scan) => scan.toJson()).toList()),
    );
  }

  Future<bool> _requestCamera() async {
    final status = await Permission.camera.request();
    if (!status.isGranted && mounted) {
      await _showPermissionDialog('Camera access is needed for live scanning.');
    }
    return status.isGranted;
  }

  Future<bool> _requestPhotos() async {
    final statuses = await <Permission>[
      Permission.photos,
      Permission.storage,
    ].request();
    final granted = statuses.values.any((status) => status.isGranted);
    if (!granted && mounted) {
      await _showPermissionDialog(
        'Photo access is needed to choose an image and save scans.',
      );
    }
    return granted;
  }

  Future<void> _pickImage() async {
    if (!await _requestPhotos()) return;
    final file = await _picker.pickImage(source: ImageSource.gallery);
    if (file == null) return;
    final scanTimestamp = DateTime.now();
    setState(() => _busy = true);
    try {
      final bytes = await file.readAsBytes();
      final result = await _yolo.predict(bytes);
      final detections = _detectionsFrom(result);
      if (!mounted) return;
      setState(() {
        _stillBytes = bytes;
        _annotatedBytes = result['annotatedImage'] as Uint8List?;
        _stillResults = detections;
        _stillTimestamp = scanTimestamp;
        _tab = 2;
        _currentScanAdded = false;
        _showCurrentDetails = false;
      });
      _liveSmoother.clear();
    } catch (error) {
      _showMessage('Image inference failed: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _capture() async {
    if (_busy) return;
    _liveSmoother.clear();
    setState(() => _busy = true);
    try {
      final bytes = await _controller.captureFrame();
      if (bytes == null) throw StateError('The camera did not return a frame.');
      final scanTimestamp = DateTime.now();
      final result = await _yolo.predict(bytes);
      if (!mounted) return;
      setState(() {
        _stillBytes = bytes;
        _annotatedBytes = result['annotatedImage'] as Uint8List?;
        _stillResults = _detectionsFrom(result);
        _stillTimestamp = scanTimestamp;
        _tab = 1;
        _currentScanAdded = false;
        _showCurrentDetails = false;
      });
      await _controller.pause();
    } catch (error) {
      _showMessage('Capture failed: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _retake() async {
    _liveSmoother.clear();
    await _controller.resume();
    if (mounted) {
      setState(() {
        _tab = 0;
        _stillBytes = null;
        _annotatedBytes = null;
        _stillResults = const [];
        _stillTimestamp = null;
        _currentScanAdded = false;
        _showCurrentDetails = false;
      });
    }
  }

  List<YOLOResult> _detectionsFrom(Map<dynamic, dynamic> result) {
    final raw = result['detections'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map(YOLOResult.fromMap)
        .where((item) => _modelConfig.denominationFor(item.className) != null)
        .toList(growable: false);
  }

  Future<void> _addCurrentScanToRunningTotal() async {
    if (_stillResults.isEmpty) {
      _showMessage('No denominations detected in this scan.');
      return;
    }
    if (_currentScanAdded) {
      _showMessage('This scan is already included in the running total.');
      return;
    }
    final timestamp = _stillTimestamp;
    if (timestamp == null) {
      _showMessage('This scan has no timestamp and could not be added.');
      return;
    }
    final scan = ScanReportScan(
      timestamp: timestamp,
      detections: _scanReportDetections(_stillResults),
    );
    setState(() {
      _runningSession.add(_stillResults.map((result) => result.className));
      _runningScans.add(scan);
      _currentScanAdded = true;
    });
    await _persistRunningTotal();
    _showMessage(
      'Added ₱${_moneyFormat.format(_total)}. Running total: '
      '₱${_moneyFormat.format(_runningTotal)}',
    );
    await _retake();
  }

  void _resetRunningTotal() {
    if (_runningSession.isEmpty) return;
    setState(() {
      _runningSession.reset();
      _runningScans.clear();
      _currentScanAdded = false;
    });
    _persistRunningTotal();
    _showMessage('Running total reset.');
  }

  Future<void> _saveToGallery() async {
    final bytes = _annotatedBytes;
    if (bytes == null) {
      _showMessage('Run a scan before saving.');
      return;
    }
    if (!await _requestPhotos()) return;
    try {
      final export = await _addTotalBanner(bytes);
      final name =
          'pesoscan_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}';
      await Gal.putImageBytes(export, name: name, album: 'PesoScan');
      _showMessage('Saved to Gallery');
    } on GalException catch (error) {
      _showMessage('Could not save to Gallery: ${error.type}');
    } catch (error) {
      _showMessage('Could not save to Gallery: $error');
    }
  }

  Future<void> _exportRunningTotal() async {
    if (_exportingReport) return;
    if (_runningSession.isEmpty) {
      _showMessage('Add scans to the running total before exporting.');
      return;
    }
    setState(() => _exportingReport = true);
    try {
      final files = await _reportExporter.exportRunningTotal(
        exportedAt: DateTime.now(),
        runningTotal: _runningTotal,
        itemCount: _runningSession.counts.values.fold(
          0,
          (total, count) => total + count,
        ),
        denominationCounts: _runningSession.counts,
        scans: List.unmodifiable(_runningScans),
      );
      try {
        await SharePlus.instance.share(
          ShareParams(
            files: [
              XFile(files.jsonFile.path, mimeType: 'application/json'),
              XFile(files.csvFile.path, mimeType: 'text/csv'),
            ],
            subject: 'PesoScan running-total report',
            text: files.scanHistoryComplete
                ? 'Running-total report: ₱${_moneyFormat.format(_runningTotal)}'
                : 'Some previously saved items do not have detection details.',
          ),
        );
        _showMessage(
          files.scanHistoryComplete
              ? 'Running-total reports saved and ready to share.'
              : 'Report saved; details are unavailable for '
                    '${files.unrecordedItemCount} previously saved item(s).',
        );
      } catch (error) {
        _showMessage('Reports saved, but sharing failed: $error');
      }
    } catch (error) {
      _showMessage('Could not export report: $error');
    } finally {
      if (mounted) setState(() => _exportingReport = false);
    }
  }

  Future<Uint8List> _addTotalBanner(Uint8List source) async {
    final codec = await ui.instantiateImageCodec(source);
    final image = (await codec.getNextFrame()).image;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawImage(image, Offset.zero, Paint());
    final bannerHeight = math.max(72.0, image.width * 0.12).toDouble();
    final banner = Paint()..color = const Color(0xdd0b6e4f);
    canvas.drawRect(
      Rect.fromLTWH(
        0,
        image.height.toDouble() - bannerHeight,
        image.width.toDouble(),
        bannerHeight,
      ),
      banner,
    );
    final paragraph =
        ui.ParagraphBuilder(
            ui.ParagraphStyle(
              fontSize: image.width * 0.045,
              fontWeight: FontWeight.bold,
              textAlign: TextAlign.center,
            ),
          )
          ..pushStyle(ui.TextStyle(color: const Color(0xffffffff)))
          ..addText('Total: ₱${_moneyFormat.format(_total)}');
    final text = paragraph.build()
      ..layout(ui.ParagraphConstraints(width: image.width.toDouble()));
    canvas.drawParagraph(
      text,
      Offset(0, image.height - bannerHeight + (bannerHeight - text.height) / 2),
    );
    return (await recorder.endRecording().toImage(image.width, image.height))
        .toByteData(format: ui.ImageByteFormat.png)
        .then((data) => data!.buffer.asUint8List());
  }

  Future<void> _showPermissionDialog(String message) async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Permission needed'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              openAppSettings();
            },
            child: const Text('Open settings'),
          ),
        ],
      ),
    );
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    _liveSmoother.clear();
    _controller.dispose();
    _yolo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('PesoScan')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(child: _buildBody()),
            _TotalBanner(
              currentTotal: _total,
              currentBreakdown: _breakdown(_results),
              format: _moneyFormat,
              itemCount: _results.length,
              runningTotal: _runningTotal,
              runningBreakdown: _breakdownFromCounts(_runningSession.counts),
              onExportReport:
                  _runningSession.isEmpty || _busy || _exportingReport
                  ? null
                  : _exportRunningTotal,
              showCurrentDetails: _showCurrentDetails,
              showRunningDetails: _showRunningDetails,
              onToggleCurrentDetails: () =>
                  setState(() => _showCurrentDetails = !_showCurrentDetails),
              onToggleRunningDetails: () =>
                  setState(() => _showRunningDetails = !_showRunningDetails),
              onResetRunningTotal: _resetRunningTotal,
            ),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab == 2 ? 1 : 0,
        onDestinationSelected: (index) {
          if (index == 1) {
            _pickImage();
          } else if (index == 0) {
            _retake();
          }
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.camera_alt_outlined),
            selectedIcon: Icon(Icons.camera_alt),
            label: 'Live',
          ),
          NavigationDestination(
            icon: Icon(Icons.photo_library_outlined),
            selectedIcon: Icon(Icons.photo_library),
            label: 'Gallery',
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_tab == 0) {
      return Stack(
        fit: StackFit.expand,
        children: [
          YOLOView(
            modelPath: _modelConfig.assetPath,
            task: YOLOTask.obb,
            controller: _controller,
            onResult: _onLiveResult,
          ),
          IgnorePointer(
            child: CustomPaint(painter: _DetectionPainter(_liveResults)),
          ),
          Positioned(
            left: 20,
            right: 20,
            bottom: 20,
            child: FilledButton.icon(
              onPressed: _busy ? null : _capture,
              icon: const Icon(Icons.camera),
              label: const Text('Capture'),
            ),
          ),
        ],
      );
    }

    return Column(
      children: [
        Expanded(
          child: _stillBytes == null
              ? const Center(child: Text('No scan yet'))
              : _FrameWithOverlay(bytes: _stillBytes!, results: _stillResults),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: _retake,
                icon: const Icon(Icons.refresh),
                label: const Text('Scan again'),
              ),
              FilledButton.icon(
                onPressed: _busy || _currentScanAdded
                    ? null
                    : _addCurrentScanToRunningTotal,
                icon: const Icon(Icons.add),
                label: Text(
                  _currentScanAdded ? 'Added to Total' : 'Add to Total',
                ),
              ),
              IconButton.filledTonal(
                onPressed: _saveToGallery,
                tooltip: 'Save to gallery',
                icon: const Icon(Icons.save_alt),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _onLiveResult(List<YOLOResult> results) {
    if (!mounted || _tab != 0) return;
    final supportedResults = results
        .where(
          (result) => _modelConfig.denominationFor(result.className) != null,
        )
        .toList(growable: false);
    setState(() => _liveResults = _liveSmoother.addFrame(supportedResults));
  }

  List<ScanReportDetection> _scanReportDetections(List<YOLOResult> results) {
    final detections = <ScanReportDetection>[];
    for (final result in results) {
      final denomination = _modelConfig.denominationFor(result.className);
      if (denomination == null) continue;
      detections.add(
        ScanReportDetection(
          className: result.className,
          confidence: result.confidence,
          value: denomination.value,
          angle: result.angle ?? 0,
          boundingBox: [
            result.normalizedBox.left,
            result.normalizedBox.top,
            result.normalizedBox.width,
            result.normalizedBox.height,
          ],
        ),
      );
    }
    return detections;
  }

  String _breakdown(List<YOLOResult> results) {
    final counts = <String, int>{};
    for (final result in results) {
      counts.update(result.className, (value) => value + 1, ifAbsent: () => 1);
    }
    return _breakdownFromCounts(counts);
  }

  String _breakdownFromCounts(Map<String, int> counts) {
    return counts.entries
        .map(
          (entry) =>
              '${entry.value}× ₱${_moneyFormat.format(_modelConfig.denominationFor(entry.key)?.value ?? 0)}',
        )
        .join(' · ');
  }
}

class _TotalBanner extends StatelessWidget {
  const _TotalBanner({
    required this.currentTotal,
    required this.currentBreakdown,
    required this.format,
    required this.itemCount,
    required this.runningTotal,
    required this.runningBreakdown,
    required this.onExportReport,
    required this.showCurrentDetails,
    required this.showRunningDetails,
    required this.onToggleCurrentDetails,
    required this.onToggleRunningDetails,
    required this.onResetRunningTotal,
  });

  final double currentTotal;
  final String currentBreakdown;
  final NumberFormat format;
  final int itemCount;
  final double runningTotal;
  final String runningBreakdown;
  final VoidCallback? onExportReport;
  final bool showCurrentDetails;
  final bool showRunningDetails;
  final VoidCallback onToggleCurrentDetails;
  final VoidCallback onToggleRunningDetails;
  final VoidCallback onResetRunningTotal;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: Column(
        children: [
          _SummaryCard(
            title: 'Current scan',
            amount: currentTotal,
            format: format,
            subtitle: '$itemCount item${itemCount == 1 ? '' : 's'}',
            details: currentBreakdown,
            expanded: showCurrentDetails,
            enabled: itemCount > 0,
            onToggle: onToggleCurrentDetails,
            color: colors.secondaryContainer,
          ),
          const SizedBox(height: 6),
          _SummaryCard(
            title: 'Running total',
            amount: runningTotal,
            format: format,
            subtitle: runningTotal > 0 ? 'Saved on this device' : 'Not started',
            details: runningBreakdown,
            expanded: showRunningDetails,
            enabled: runningTotal > 0,
            onToggle: onToggleRunningDetails,
            onReset: runningTotal > 0 ? onResetRunningTotal : null,
            onExport: onExportReport,
            color: colors.primaryContainer,
          ),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.title,
    required this.amount,
    required this.format,
    required this.subtitle,
    required this.details,
    required this.expanded,
    required this.enabled,
    required this.onToggle,
    required this.color,
    this.onReset,
    this.onExport,
  });

  final String title;
  final double amount;
  final NumberFormat format;
  final String subtitle;
  final String details;
  final bool expanded;
  final bool enabled;
  final VoidCallback onToggle;
  final VoidCallback? onReset;
  final VoidCallback? onExport;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      color: color,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      Text(
                        '₱${format.format(amount)}',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: colors.onSecondaryContainer,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: enabled
                      ? (expanded ? 'Hide details' : 'View details')
                      : 'No details available',
                  onPressed: enabled ? onToggle : null,
                  icon: Icon(expanded ? Icons.expand_less : Icons.expand_more),
                  visualDensity: VisualDensity.compact,
                ),
                if (onReset != null)
                  IconButton(
                    tooltip: 'Reset running total',
                    onPressed: onReset,
                    icon: const Icon(Icons.restart_alt),
                    visualDensity: VisualDensity.compact,
                  ),
                if (onExport != null)
                  IconButton(
                    tooltip: 'Export and share scan report',
                    onPressed: onExport,
                    icon: const Icon(Icons.file_download_outlined),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
            if (expanded && details.isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 4),
                  child: Text(
                    details,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FrameWithOverlay extends StatefulWidget {
  const _FrameWithOverlay({required this.bytes, required this.results});

  final Uint8List bytes;
  final List<YOLOResult> results;

  @override
  State<_FrameWithOverlay> createState() => _FrameWithOverlayState();
}

class _FrameWithOverlayState extends State<_FrameWithOverlay> {
  Size? _imageSize;

  @override
  void initState() {
    super.initState();
    _readImageSize();
  }

  Future<void> _readImageSize() async {
    final codec = await ui.instantiateImageCodec(widget.bytes);
    final frame = await codec.getNextFrame();
    codec.dispose();
    if (mounted) {
      setState(
        () => _imageSize = Size(
          frame.image.width.toDouble(),
          frame.image.height.toDouble(),
        ),
      );
      frame.image.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.memory(widget.bytes, fit: BoxFit.contain),
        IgnorePointer(
          child: CustomPaint(
            painter: _DetectionPainter(widget.results, imageSize: _imageSize),
          ),
        ),
      ],
    );
  }
}

class _DetectionPainter extends CustomPainter {
  const _DetectionPainter(this.results, {this.imageSize});

  final List<YOLOResult> results;
  final Size? imageSize;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = const Color(0xff00e676)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    final imageRect = imageSize == null
        ? Offset.zero & size
        : _containRect(imageSize!, size);
    for (final result in results) {
      final points = _normalizedPoints(result.obbPointsNormalized);
      final path = Path();
      if (points != null && points.length >= 4) {
        for (var i = 0; i < points.length; i++) {
          final point = points[i];
          final offset = Offset(
            imageRect.left + (point['x'] ?? 0).toDouble() * imageRect.width,
            imageRect.top + (point['y'] ?? 0).toDouble() * imageRect.height,
          );
          if (i == 0) {
            path.moveTo(offset.dx, offset.dy);
          } else {
            path.lineTo(offset.dx, offset.dy);
          }
        }
        path.close();
      } else {
        final box = result.normalizedBox;
        path.addRect(
          Rect.fromLTRB(
            imageRect.left + box.left * imageRect.width,
            imageRect.top + box.top * imageRect.height,
            imageRect.left + box.right * imageRect.width,
            imageRect.top + box.bottom * imageRect.height,
          ),
        );
      }
      canvas.drawPath(path, stroke);
      final box = result.normalizedBox;
      final label =
          '${result.className} ${(result.confidence * 100).toStringAsFixed(0)}%';
      final builder =
          ui.ParagraphBuilder(
              ui.ParagraphStyle(fontSize: 13, fontWeight: FontWeight.bold),
            )
            ..pushStyle(ui.TextStyle(color: const Color(0xffffffff)))
            ..addText(label);
      final paragraph = builder.build()
        ..layout(const ui.ParagraphConstraints(width: 180));
      final labelOffset = Offset(
        imageRect.left + box.left * imageRect.width,
        imageRect.top + box.top * imageRect.height - 18,
      );
      canvas.drawRect(
        Rect.fromLTWH(
          labelOffset.dx,
          math.max(0, labelOffset.dy),
          paragraph.maxIntrinsicWidth + 8,
          18,
        ),
        Paint()..color = const Color(0xdd00695c),
      );
      canvas.drawParagraph(
        paragraph,
        Offset(labelOffset.dx + 4, math.max(0, labelOffset.dy)),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DetectionPainter oldDelegate) =>
      oldDelegate.results != results || oldDelegate.imageSize != imageSize;

  static List<Map<String, num>>? _normalizedPoints(
    List<Map<String, num>>? points,
  ) {
    if (points == null ||
        points.isEmpty ||
        points.any(
          (point) =>
              point['x']! < 0 ||
              point['x']! > 1 ||
              point['y']! < 0 ||
              point['y']! > 1,
        )) {
      return null;
    }
    return points;
  }

  static Rect _containRect(Size image, Size viewport) {
    final scale = math.min(
      viewport.width / image.width,
      viewport.height / image.height,
    );
    final width = image.width * scale;
    final height = image.height * scale;
    return Rect.fromLTWH(
      (viewport.width - width) / 2,
      (viewport.height - height) / 2,
      width,
      height,
    );
  }
}
