import 'dart:io';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:qr_code_scanner_plus/qr_code_scanner_plus.dart';

class QrScannerScreen extends StatefulWidget {
  const QrScannerScreen({Key? key}) : super(key: key);

  @override
  State<QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends State<QrScannerScreen> {
  final GlobalKey qrKey = GlobalKey(debugLabel: 'QR');
  QRViewController? _controller;
  bool _handled = false;

  @override
  void reassemble() {
    super.reassemble();
    // Hot reload fix for camera on Android/iOS
    if (Platform.isAndroid) {
      _controller?.pauseCamera();
    }
    _controller?.resumeCamera();
  }

  Future<bool> _ensureCameraPermission() async {
    final status = await Permission.camera.request();
    return status.isGranted;
  }

  @override
  void initState() {
    super.initState();
    // We can also request permission lazily when building the view
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _ensureCameraPermission(),
      builder: (context, snap) {
        final granted = snap.data == true;
        return Scaffold(
          appBar: AppBar(title: const Text('Escanear QR')),
          body: granted
              ? Stack(
                  children: [
                    QRView(
                      key: qrKey,
                      onQRViewCreated: (c) {
                        _controller = c;
                        c.scannedDataStream.listen((code) async {
                          if (_handled) return;
                          _handled = true;
                          await _controller?.stopCamera();
                          final value = code.code; // string or null
                          if (!mounted) return;
                          Navigator.of(context).pop<String>(value ?? '');
                        });
                      },
                      overlay: QrScannerOverlayShape(
                        borderColor: Colors.white,
                        borderRadius: 12,
                        borderLength: 28,
                        borderWidth: 8,
                        cutOutSize: MediaQuery.of(context).size.width * 0.7,
                      ),
                    ),
                    Positioned(
                      bottom: 24,
                      left: 16,
                      right: 16,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          ElevatedButton.icon(
                            onPressed: () async {
                              final flashStatus = await _controller?.getFlashStatus();
                              if (flashStatus == null) return;
                              if (flashStatus == true) {
                                await _controller?.toggleFlash();
                              } else {
                                await _controller?.toggleFlash();
                              }
                              setState(() {});
                            },
                            icon: const Icon(Icons.flash_on),
                            label: const Text('Flash'),
                          ),
                          ElevatedButton.icon(
                            onPressed: () => Navigator.of(context).pop<String>(),
                            icon: const Icon(Icons.close),
                            label: const Text('Cancelar'),
                          ),
                        ],
                      ),
                    )
                  ],
                )
              : Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Text('Se requiere permiso de cámara para escanear QR', textAlign: TextAlign.center),
                  ),
                ),
        );
      },
    );
  }
}

