import 'dart:convert';
import 'dart:io';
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
      title: 'PocketCAD 2D',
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
  WebViewController? _controller;
  HttpServer? _localServer;

  @override
  void initState() {
    super.initState();
    _startLocalAssetServerAndWebView();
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

  Future<void> _startLocalAssetServerAndWebView() async {
    // Local loopback HTTP server so WebAssembly (libredwg-web.wasm) and ES modules
    // work 100% offline inside Android WebView without file:// CORS blocks.
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _localServer = server;

    server.listen((HttpRequest req) async {
      try {
        var reqPath = req.uri.path;
        if (reqPath == '/' || reqPath.isEmpty) reqPath = '/index.html';
        final assetPath = 'assets/web$reqPath';
        final data = await rootBundle.load(assetPath);
        final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
        req.response.headers.set('Content-Type', _mimeType(reqPath));
        req.response.headers.set('Cross-Origin-Opener-Policy', 'same-origin');
        req.response.headers.set('Cross-Origin-Embedder-Policy', 'require-corp');
        req.response.add(bytes);
      } catch (_) {
        req.response.statusCode = HttpStatus.notFound;
      } finally {
        await req.response.close();
      }
    });

    final url = 'http://127.0.0.1:${server.port}/index.html';
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF0F141C))
      ..addJavaScriptChannel(
        'CadFileBridge',
        onMessageReceived: (JavaScriptMessage msg) {
          if (msg.message == 'pick_dxf') {
            _pickAndSendCadFile();
          }
        },
      )
      ..loadRequest(Uri.parse(url));

    if (mounted) {
      setState(() => _controller = controller);
    }
  }

  Future<void> _pickAndSendCadFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.any,
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;

      final file = result.files.first;
      final bytes = file.bytes ??
          (file.path != null ? await File(file.path!).readAsBytes() : null);
      if (bytes == null || _controller == null) return;

      final b64 = base64Encode(bytes);
      final safeName = jsonEncode(file.name);
      final safeB64 = jsonEncode(b64);

      await _controller!.runJavaScript(
        'window.onNativeDxfLoaded && window.onNativeDxfLoaded($safeName, $safeB64);',
      );
    } catch (_) {
      // Keep viewer responsive if user cancels or read fails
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
