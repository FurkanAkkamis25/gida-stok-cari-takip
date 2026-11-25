import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/hata.dart';
import 'async_gorunum.dart';
import 'geri_don.dart';
import 'yenile.dart';

/// "Kaydedildi · GERİ AL" bildirimi. Sayfa kapanmış olsa da çalışsın diye geri alma,
/// ekranın değil uygulamanın sağlayıcılarını kullanır.
void bildirGeriAl(
  BuildContext context,
  String mesaj,
  Future<void> Function(ProviderContainer kap) geriAl, {
  String basari = 'Geri alındı',
}) {
  final kap = ProviderScope.containerOf(context, listen: false);
  final haberci = ScaffoldMessenger.of(context);
  haberci
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(mesaj),
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 8),
      persist: false,
      action: SnackBarAction(
        label: 'GERİ AL',
        onPressed: () async {
          String sonuc;
          var hata = false;
          try {
            await geriAl(kap);
            sonuc = basari;
          } catch (e) {
            sonuc = hataMesaji(e);
            hata = true;
          }
          tumunuYenile(kap.invalidate);
          haberci.showSnackBar(bildirimCubugu(sonuc, hata: hata));
        },
      ),
    ));
}

/// Girilenler kaydedilmeden geri çıkılırsa sorar
class CikisOnayi extends StatelessWidget {
  const CikisOnayi({super.key, required this.degisti, required this.child});

  final bool Function() degisti;
  final Widget child;

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (cikti, _) async {
          if (cikti) return;
          if (degisti()) {
            final onay = await showDialog<bool>(
              context: context,
              builder: (c) => AlertDialog(
                title: const Text('Sayfadan çıkılsın mı?'),
                content: const Text('Girilen bilgiler kaydedilmeyecek.'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Devam et')),
                  TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Çık')),
                ],
              ),
            );
            if (onay != true || !context.mounted) return;
          }
          if (context.mounted) context.geriDon();
        },
        child: child,
      );
}
