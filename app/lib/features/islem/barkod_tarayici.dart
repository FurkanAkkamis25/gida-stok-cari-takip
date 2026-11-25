import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/theme.dart';
import 'barkod.dart';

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

  /// Okuma tamamlanamadı veya hatalı okundu; kamera aramayı sürdürür
  bool _bulunamadi = false;
  Timer? _sure;

  @override
  void initState() {
    super.initState();
    _sure = Timer(const Duration(seconds: 8), _uyar);
  }

  void _uyar() {
    if (mounted && !_bitti) setState(() => _bulunamadi = true);
  }

  @override
  void dispose() {
    _sure?.cancel();
    _kontrol.dispose();
    super.dispose();
  }

  void _okundu(BarcodeCapture yakalanan) {
    if (_bitti || yakalanan.barcodes.isEmpty) return;
    final deger = yakalanan.barcodes.where(_gecerli).firstOrNull?.rawValue?.trim();
    if (deger == null) return _uyar();
    _bitti = true;
    Navigator.of(context).pop(deger);
  }

  static const _kontrolluTurler = {BarcodeFormat.ean13, BarcodeFormat.ean8, BarcodeFormat.upcA};

  /// Kontrol rakamı yalnızca market barkodlarında vardır; işletmenin kendi etiketi denetlenmez
  bool _gecerli(Barcode b) {
    final s = b.rawValue?.trim() ?? '';
    return s.isNotEmpty && (!_kontrolluTurler.contains(b.format) || barkodGecerli(s));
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
        Positioned(
          left: 24,
          right: 24,
          bottom: 48,
          child: _bulunamadi
              ? Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Renk.kirmiziZemin, borderRadius: BorderRadius.circular(12)),
                  child: const Text(
                    'Barkod bulunamadı. Yaklaştırın, ışığı açın ya da geri dönüp numarayı elle yazın.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                  ),
                )
              : const Text('Barkodu çerçevenin içine getirin', textAlign: TextAlign.center, style: TextStyle(color: Colors.white)),
        ),
      ]),
    );
  }
}
