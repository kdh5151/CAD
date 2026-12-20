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
  late final WebViewController _controller;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF0F141C))
      ..addJavaScriptChannel(
        'CadFileBridge',
        onMessageReceived: (JavaScriptMessage msg) {
          if (msg.message == 'pick_dxf') {
            _pickAndSendDxf();
          }
        },
      )
      ..loadFlutterAsset('assets/web/index.html');
  }

  Future<void> _pickAndSendDxf() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.any,
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;

      final file = result.files.first;
      final bytes = file.bytes ??
          (file.path != null ? await File(file.path!).readAsBytes() : null);
      if (bytes == null) return;

      final b64 = base64Encode(bytes);
      final safeName = jsonEncode(file.name);
      final safeB64 = jsonEncode(b64);

      await _controller.runJavaScript(
        'window.onNativeDxfLoaded && window.onNativeDxfLoaded($safeName, $safeB64);',
      );
    } catch (_) {
      // Keep viewer responsive if user cancels or read fails
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: WebViewWidget(controller: _controller),
      ),
    );
  }
}
