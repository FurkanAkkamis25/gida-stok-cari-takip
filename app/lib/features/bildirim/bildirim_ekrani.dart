import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import 'bildirim.dart';

class BildirimEkrani extends ConsumerWidget {
  const BildirimEkrani({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Bildirimler')),
      body: AsyncGorunum(
        deger: bildirimleriIzle(ref),
        tekrarDene: () => bildirimleriYenile(ref),
        veri: (liste) => liste.isEmpty
            ? const BosDurum(
                ikon: Icons.notifications_none,
                baslik: 'Her şey yolunda',
                aciklama: 'SKT riski, vadesi geçen borç veya tükenmek üzere ürün yok.',
              )
            : RefreshIndicator(
                onRefresh: () async => bildirimleriYenile(ref),
                child: ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: liste.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) => _BildirimKarti(liste[i]),
                ),
              ),
      ),
    );
  }
}

class _BildirimKarti extends StatelessWidget {
  const _BildirimKarti(this.b);
  final Bildirim b;

  @override
  Widget build(BuildContext context) {
    final (renk, zemin) = b.acil ? (Renk.kirmizi, Renk.kirmiziAcik) : (Renk.sari, Renk.sariAcik);
    final ikon = switch (b.tur) {
      BildirimTuru.skt => Icons.event_busy,
      BildirimTuru.vade => Icons.schedule,
      BildirimTuru.stok => Icons.inventory_2_outlined,
    };
    return Material(
      color: zemin,
      borderRadius: BorderRadius.circular(12),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        leading: Icon(ikon, color: renk),
        title: Text(b.baslik, style: TextStyle(color: renk, fontWeight: FontWeight.w600)),
        subtitle: Text(b.aciklama),
        trailing: Icon(Icons.chevron_right, color: renk),
        onTap: () => context.push(b.yol),
      ),
    );
  }
}

/// Ana sayfa başlığındaki zil: bekleyen bildirim sayısını gösterir
class BildirimZili extends ConsumerWidget {
  const BildirimZili({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sayi = bildirimleriIzle(ref).value?.length ?? 0;
    return IconButton(
      tooltip: 'Bildirimler',
      onPressed: () => context.push('/bildirimler'),
      icon: Badge(
        isLabelVisible: sayi > 0,
        label: Text('$sayi'),
        backgroundColor: Renk.kirmiziZemin,
        child: const Icon(Icons.notifications_outlined),
      ),
    );
  }
}
