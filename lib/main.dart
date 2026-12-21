import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Color(0xFF171F2C),
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Color(0xFF171F2C),
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const PocketCadApp());
}

class PocketCadApp extends StatelessWidget {
  const PocketCadApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DDCAD',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0F141C),
      ),
      home: const CadViewerScreen(),
    );
  }
}

class CadViewerScreen extends StatefulWidget {
  const CadViewerScreen({super.key});

  @override
  State<CadViewerScreen> createState() => _CadViewerScreenState();
}

class _CadViewerScreenState extends State<CadViewerScreen> {
  static const _intentChannel = MethodChannel('com.pocketcad.viewer/intent');

  WebViewController? _controller;
  HttpServer? _localServer;
  Uint8List? _pendingBytes;
  String? _pendingName;
  bool _pageLoaded = false;
  String? _serverError;

  @override
  void initState() {
    super.initState();
    _intentChannel.setMethodCallHandler((call) async {
      if (call.method == 'onFileOpened' && call.arguments is Map) {
        final args = Map<String, dynamic>.from(call.arguments as Map);
        await _handleIncomingIntentFile(args);
      }
    });
    _initViewer();
  }

  String _mimeType(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.html')) return 'text/html; charset=utf-8';
    if (lower.endsWith('.js') || lower.endsWith('.mjs')) {
      return 'application/javascript; charset=utf-8';
    }
    if (lower.endsWith('.wasm')) return 'application/wasm';
    if (lower.endsWith('.css')) return 'text/css; charset=utf-8';
    if (lower.endsWith('.json')) return 'application/json; charset=utf-8';
    if (lower.endsWith('.svg')) return 'image/svg+xml';
    if (lower.endsWith('.png')) return 'image/png';
    return 'application/octet-stream';
  }

  Future<void> _initViewer() async {
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF0F141C))
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) async {
            _pageLoaded = true;
            if (_serverError != null) {
              await _notifyJsError('로컬 서버 시작 실패: $_serverError');
            }
            await _checkInitialIntent();
            if (_pendingBytes != null && _pendingName != null) {
              await _dispatchPendingFile();
            }
          },
        ),
      )
      ..addJavaScriptChannel(
        'CadFileBridge',
        onMessageReceived: (JavaScriptMessage msg) {
          final raw = msg.message;
          if (raw == 'pick_dxf') {
            _pickAndSendCadFile();
            return;
          }
          _handleExportMessage(raw);
        },
      );

    try {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      _localServer = server;

      server.listen((HttpRequest req) async {
        try {
          var reqPath = req.uri.path;
          if (reqPath == '/__cad_file__') {
            final bytes = _pendingBytes;
            if (bytes == null) {
              req.response.statusCode = HttpStatus.notFound;
            } else {
              req.response.headers.set('Content-Type', 'application/octet-stream');
              req.response.headers.set('Cache-Control', 'no-store');
              req.response.add(bytes);
            }
            return;
          }
          if (reqPath == '/' || reqPath.isEmpty) reqPath = '/index.html';
          final data = await rootBundle.load('assets/web$reqPath');
          final bytes =
              data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
          req.response.headers.set('Content-Type', _mimeType(reqPath));
          req.response.headers.set('Access-Control-Allow-Origin', '*');
          req.response.contentLength = bytes.length;
          req.response.add(bytes);
        } catch (e) {
          req.response.statusCode = HttpStatus.notFound;
          req.response.headers.set('Content-Type', 'text/plain; charset=utf-8');
          req.response.write('Asset load failed for ${req.uri.path}: $e');
        } finally {
          await req.response.close();
        }
      });

      await controller
          .loadRequest(Uri.parse('http://127.0.0.1:${server.port}/index.html'));
    } catch (e) {
      _serverError = e.toString();
      await controller.loadFlutterAsset('assets/web/index.html');
    }

    if (mounted) {
      setState(() => _controller = controller);
    }
  }

  Future<void> _checkInitialIntent() async {
    try {
      final res = await _intentChannel.invokeMethod('getInitialFile');
      if (res is Map) {
        final args = Map<String, dynamic>.from(res);
        await _handleIncomingIntentFile(args);
      }
    } catch (_) {}
  }

  Future<void> _handleIncomingIntentFile(Map<String, dynamic> args) async {
    try {
      final path = args['path']?.toString();
      final name = args['name']?.toString() ?? 'drawing.dwg';
      if (path == null || path.isEmpty) return;
      final bytes = await File(path).readAsBytes();
      _pendingBytes = bytes;
      _pendingName = name;
      if (_pageLoaded && _controller != null) {
        await _dispatchPendingFile();
      }
    } catch (e) {
      _notifyJsError('외부 파일 읽기 실패: $e');
    }
  }

  Future<void> _dispatchPendingFile() async {
    final controller = _controller;
    final name = _pendingName;
    if (controller == null || name == null || _pendingBytes == null) return;

    final safeName = jsonEncode(name);
    if (_localServer != null) {
      final url = jsonEncode('/__cad_file__?t=${DateTime.now().millisecondsSinceEpoch}');
      await controller.runJavaScript(
        'window.onNativeFileReady && window.onNativeFileReady($safeName, $url);',
      );
    } else {
      final b64 = base64Encode(_pendingBytes!);
      await controller.runJavaScript(
        'window.onNativeDxfLoaded && window.onNativeDxfLoaded($safeName, ${jsonEncode(b64)});',
      );
    }
  }

  Future<void> _notifyJsError(String msg) async {
    final controller = _controller;
    if (controller == null) return;
    try {
      await controller.runJavaScript(
        'window.onNativeError && window.onNativeError(${jsonEncode(msg)});',
      );
    } catch (_) {}
  }

  Future<void> _pickAndSendCadFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.any,
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;

      final file = result.files.first;
      Uint8List? bytes = file.bytes;
      if (bytes == null && file.path != null) {
        bytes = await File(file.path!).readAsBytes();
      }
      if (bytes == null) {
        await _notifyJsError('선택한 파일의 데이터를 읽을 수 없습니다.');
        return;
      }

      _pendingBytes = bytes;
      _pendingName = file.name;
      await _dispatchPendingFile();
    } catch (e) {
      await _notifyJsError('파일 선택 오류: $e');
    }
  }


  Future<void> _handleExportMessage(String raw) async {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final action = decoded['action']?.toString() ?? '';
      final filename = decoded['filename']?.toString() ?? 'DDCAD_export.png';
      final mimeType = decoded['mimeType']?.toString() ?? 'image/png';
      final dataBase64 = decoded['dataBase64']?.toString() ?? '';
      if (dataBase64.isEmpty) return;

      final bytes = base64Decode(dataBase64);
      String? msg;
      if (action == 'save_gallery') {
        msg = await _intentChannel.invokeMethod<String>('saveToGallery', {
          'bytes': bytes,
          'filename': filename,
          'mimeType': mimeType,
        });
      } else if (action == 'save_pdf') {
        msg = await _intentChannel.invokeMethod<String>('saveToDownloads', {
          'bytes': bytes,
          'filename': filename,
          'mimeType': mimeType,
        });
      } else if (action == 'share') {
        msg = await _intentChannel.invokeMethod<String>('shareFile', {
          'bytes': bytes,
          'filename': filename,
          'mimeType': mimeType,
        });
      }
      final safeMsg = jsonEncode(msg ?? '완료되었습니다');
      await _controller?.runJavaScript(
        'window.onNativeExportDone && window.onNativeExportDone(true, $safeMsg);',
      );
    } catch (e) {
      final safeErr = jsonEncode('내보내기 오류: $e');
      try {
        await _controller?.runJavaScript(
          'window.onNativeExportDone && window.onNativeExportDone(false, $safeErr);',
        );
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _localServer?.close(force: true);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Scaffold(
      body: SafeArea(
        child: controller == null
            ? const Center(child: CircularProgressIndicator())
            : WebViewWidget(controller: controller),
      ),
    );
  }
}
