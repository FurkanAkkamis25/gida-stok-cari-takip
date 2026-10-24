import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/theme.dart';

/// Tam ekran kamera ile barkod okur; okunan ilk barkodu geri döndürür.
/// Kamera açılamazsa kullanıcı elle girişe yönlendirilir.
class BarkodTarayici extends StatefulWidget {
  const BarkodTarayici({super.key});

  static Future<String?> ac(BuildContext context) => Navigator.of(context).push<String>(
        MaterialPageRoute(fullscreenDialog: true, builder: (_) => const BarkodTarayici()),
      );

  @override
  State<BarkodTarayici> createState() => _BarkodTarayiciState();
}

class _BarkodTarayiciState extends State<BarkodTarayici> {
  final _kontrol = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    formats: const [BarcodeFormat.ean13, BarcodeFormat.ean8, BarcodeFormat.upcA, BarcodeFormat.code128, BarcodeFormat.qrCode],
  );
  bool _bitti = false;

  @override
  void dispose() {
    _kontrol.dispose();
    super.dispose();
  }

  void _okundu(BarcodeCapture yakalanan) {
    final deger = yakalanan.barcodes.map((b) => b.rawValue).nonNulls.firstOrNull;
    if (deger == null || _bitti) return;
    _bitti = true;
    Navigator.of(context).pop(deger);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Barkod okut', style: TextStyle(color: Colors.white)),
        actions: [
          IconButton(tooltip: 'Fener', icon: const Icon(Icons.flashlight_on_outlined), onPressed: _kontrol.toggleTorch),
        ],
      ),
      body: Stack(children: [
        MobileScanner(
          controller: _kontrol,
          onDetect: _okundu,
          errorBuilder: (context, hata) => const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Kamera açılamadı. Kamera iznini kontrol edin ya da barkodu elle yazın.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white),
              ),
            ),
          ),
        ),
        // Hedef çerçevesi
        Center(
          child: Container(
            width: 280,
            height: 160,
            decoration: BoxDecoration(
              border: Border.all(color: Colors.white, width: 2),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Center(child: Container(height: 2, margin: const EdgeInsets.symmetric(horizontal: 16), color: Renk.kirmizi)),
          ),
        ),
        const Positioned(
          left: 0,
          right: 0,
          bottom: 48,
          child: Text('Barkodu çerçevenin içine getirin', textAlign: TextAlign.center, style: TextStyle(color: Colors.white)),
        ),
      ]),
    );
  }
}
