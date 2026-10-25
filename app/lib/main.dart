import 'dart:math' as math;
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ultralytics_yolo/ultralytics_yolo.dart';

import 'core/counting/running_total.dart';
import 'core/model_catalog/model_config.dart';

void main() => runApp(const PesoScanApp());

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
      home: const ScanHome(),
    );
  }
}

class ScanHome extends StatefulWidget {
  const ScanHome({super.key});

  @override
  State<ScanHome> createState() => _ScanHomeState();
}

class _ScanHomeState extends State<ScanHome> {
  final _controller = YOLOViewController();
  final _picker = ImagePicker();
  final _moneyFormat = NumberFormat('#,##0.00');
  late YOLO _yolo;
  ModelConfig? _modelConfig;

  List<YOLOResult> _liveResults = const [];
  List<YOLOResult> _stillResults = const [];
  Uint8List? _stillBytes;
  Uint8List? _annotatedBytes;
  int _tab = 0;
  bool _modelReady = false;
  bool _busy = false;
  bool _currentScanAdded = false;
  bool _showCurrentDetails = false;
  bool _showRunningDetails = false;
  final _runningSession = RunningTotal();
  static const _runningTotalStorageKey = 'running_total_counts';

  double get _total => (_tab == 0 ? _liveResults : _stillResults).fold(
    0,
    (sum, result) =>
        sum + (_modelConfig?.denominationFor(result.className)?.value ?? 0),
  );

  List<YOLOResult> get _results => _tab == 0 ? _liveResults : _stillResults;

  double get _runningTotal => _runningSession.valueFor(
    (className) => _modelConfig?.denominationFor(className)?.value ?? 0,
  );

  @override
  void initState() {
    super.initState();
    _prepareModel();
    _requestCamera();
    _restoreRunningTotal();
    _controller.setShowOverlays(false);
  }

  Future<void> _restoreRunningTotal() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(_runningTotalStorageKey);
    if (raw == null) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final counts = <String, int>{
        for (final entry in decoded.entries)
          if (entry.key is String && entry.value is int)
            entry.key as String: entry.value as int,
      };
      if (mounted) {
        setState(() => _runningSession.restore(counts));
      }
    } catch (_) {
      _showMessage('Saved running total could not be restored.');
    }
  }

  Future<void> _persistRunningTotal() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      _runningTotalStorageKey,
      jsonEncode(_runningSession.counts),
    );
  }

  Future<void> _prepareModel() async {
    try {
      final config = await ModelCatalog.loadActive();
      _modelConfig = config;
      _yolo = YOLO(modelPath: config.assetPath, task: YOLOTask.obb);
      await _yolo.loadModel();
      if (mounted) {
        setState(() => _modelReady = true);
      }
    } catch (error) {
      _showMessage('Could not load the active model: $error');
    }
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
    if (file == null || !_modelReady) return;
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
        _tab = 2;
        _currentScanAdded = false;
        _showCurrentDetails = false;
      });
    } catch (error) {
      _showMessage('Image inference failed: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _capture() async {
    if (!_modelReady || _busy) return;
    setState(() => _busy = true);
    try {
      final bytes = await _controller.captureFrame();
      if (bytes == null) throw StateError('The camera did not return a frame.');
      final result = await _yolo.predict(bytes);
      if (!mounted) return;
      setState(() {
        _stillBytes = bytes;
        _annotatedBytes = result['annotatedImage'] as Uint8List?;
        _stillResults = _detectionsFrom(result);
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
    await _controller.resume();
    if (mounted) {
      setState(() {
        _tab = 0;
        _stillBytes = null;
        _annotatedBytes = null;
        _stillResults = const [];
        _currentScanAdded = false;
        _showCurrentDetails = false;
      });
    }
  }

  Future<void> _scanAgain() async {
    final bytes = _stillBytes;
    if (bytes == null || _busy) return;
    setState(() => _busy = true);
    try {
      final result = await _yolo.predict(bytes);
      if (mounted) {
        setState(() {
          _annotatedBytes = result['annotatedImage'] as Uint8List?;
          _stillResults = _detectionsFrom(result);
          _currentScanAdded = false;
          _showCurrentDetails = false;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<YOLOResult> _detectionsFrom(Map<dynamic, dynamic> result) {
    final raw = result['detections'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map(YOLOResult.fromMap)
        .where((item) => _modelConfig?.denominationFor(item.className) != null)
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
    setState(() {
      _runningSession.add(_stillResults.map((result) => result.className));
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
    _controller.dispose();
    if (_modelReady) _yolo.dispose();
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
    if (!_modelReady) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_tab == 0) {
      return Stack(
        fit: StackFit.expand,
        children: [
          YOLOView(
            modelPath: _modelConfig!.assetPath,
            task: YOLOTask.obb,
            controller: _controller,
            onResult: (results) => setState(() => _liveResults = results),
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
                label: const Text('Retake'),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : _scanAgain,
                icon: const Icon(Icons.replay),
                label: const Text('Scan Again'),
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
              FilledButton.icon(
                onPressed: _saveToGallery,
                icon: const Icon(Icons.save_alt),
                label: const Text('Save to Gallery'),
              ),
            ],
          ),
        ),
      ],
    );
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
              '${entry.value}× ₱${_moneyFormat.format(_modelConfig?.denominationFor(entry.key)?.value ?? 0)}',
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
