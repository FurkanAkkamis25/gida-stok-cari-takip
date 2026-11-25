import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/hata.dart';
import '../core/theme.dart';

/// Yükleniyor / hata / veri durumlarını tek yerden gösterir.
class AsyncGorunum<T> extends StatelessWidget {
  const AsyncGorunum({super.key, required this.deger, required this.veri, this.tekrarDene});

  final AsyncValue<T> deger;
  final Widget Function(T veri) veri;
  final VoidCallback? tekrarDene;

  @override
  Widget build(BuildContext context) {
    return switch (deger) {
      AsyncData(:final value) => veri(value),
      AsyncError(:final error) => HataMesaji(mesaj: hataMesaji(error), tekrarDene: tekrarDene),
      _ => const Center(child: CircularProgressIndicator()),
    };
  }
}

class HataMesaji extends StatelessWidget {
  const HataMesaji({super.key, required this.mesaj, this.tekrarDene});

  final String mesaj;
  final VoidCallback? tekrarDene;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.cloud_off, size: 40, color: Renk.soluk),
          const SizedBox(height: 8),
          Text(mesaj, textAlign: TextAlign.center),
          if (tekrarDene != null) ...[
            const SizedBox(height: 12),
            OutlinedButton(onPressed: tekrarDene, child: const Text('Tekrar dene')),
          ],
        ]),
      ),
    );
  }
}

class BosDurum extends StatelessWidget {
  const BosDurum({super.key, required this.ikon, required this.baslik, this.aciklama, this.eylem});

  final IconData ikon;
  final String baslik;
  final String? aciklama;
  final Widget? eylem;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          CircleAvatar(
            radius: 40,
            backgroundColor: Renk.anaAcik,
            child: Icon(ikon, size: 36, color: Renk.ana),
          ),
          const SizedBox(height: 16),
          Text(baslik, style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
          if (aciklama != null) ...[
            const SizedBox(height: 4),
            Text(aciklama!, style: TextStyle(color: Renk.soluk), textAlign: TextAlign.center),
          ],
          if (eylem != null) ...[const SizedBox(height: 16), eylem!],
        ]),
      ),
    );
  }
}

void bildir(BuildContext context, String mesaj, {bool hata = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(bildirimCubugu(mesaj, hata: hata));
}

SnackBar bildirimCubugu(String mesaj, {bool hata = false}) => SnackBar(
      content: Text(mesaj, style: hata ? const TextStyle(color: Colors.white) : null),
      backgroundColor: hata ? Renk.kirmiziZemin : null,
      behavior: SnackBarBehavior.floating,
    );
