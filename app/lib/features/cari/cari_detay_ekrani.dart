import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import '../kasa/kasa.dart';
import '../kasa/kasa_deposu.dart';
import '../oturum/oturum.dart';
import '../oturum/profil.dart';
import 'cari.dart';
import 'cari_deposu.dart';
import 'cari_formu_ekrani.dart';

final _tarih = DateFormat('dd.MM.yyyy');
final _tarihSaat = DateFormat('dd.MM.yyyy HH:mm');

/// Veresiye defterinin bir sayfası: bakiye, vade durumu, hızlı işlemler ve hareket geçmişi.
/// Depocu para göremediği için doğrudan kartı (formu) görür.
class CariDetayEkrani extends ConsumerWidget {
  const CariDetayEkrani({super.key, required this.cariId});

  final String cariId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profil = ref.watch(profilProvider).value!;
    if (!profil.rol.paraGorur) return CariFormuEkrani(cariId: cariId);

    final cari = ref.watch(cariListesiProvider).whenData((l) => l.where((c) => c.id == cariId).firstOrNull);
    final hareketler = ref.watch(cariHareketleriProvider(cariId));

    return Scaffold(
      appBar: AppBar(
        title: Text(cari.value?.ad ?? ''),
        actions: [
          IconButton(
            tooltip: 'Kartı düzenle',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => context.push('/cari/$cariId/duzenle'),
          ),
        ],
      ),
      body: AsyncGorunum(
        deger: cari,
        tekrarDene: () => ref.invalidate(cariListesiProvider),
        veri: (c) {
          if (c == null) return const HataMesaji(mesaj: 'Kayıt bulunamadı.');
          return RefreshIndicator(
            onRefresh: () => Future.wait([
              ref.refresh(cariListesiProvider.future),
              ref.refresh(cariHareketleriProvider(cariId).future),
            ]),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _BakiyeKarti(cari: c),
                const SizedBox(height: 12),
                _Eylemler(cari: c, firmaAd: profil.firmaAd, rol: profil.rol),
                const SizedBox(height: 20),
                const Text('Hareketler', style: TextStyle(fontWeight: FontWeight.w700)),
                AsyncGorunum(
                  deger: hareketler,
                  tekrarDene: () => ref.invalidate(cariHareketleriProvider(cariId)),
                  veri: (liste) => liste.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.symmetric(vertical: 24),
                          child: Text('Henüz hareket yok', textAlign: TextAlign.center, style: TextStyle(color: Renk.soluk)),
                        )
                      : Column(children: [for (final h in liste) _HareketSatiri(h)]),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _BakiyeKarti extends StatelessWidget {
  const _BakiyeKarti({required this.cari});
  final Cari cari;

  @override
  Widget build(BuildContext context) {
    final b = cari.bakiye;
    final (etiket, renk) = switch (b) {
      > 0 => (cari.tip == CariTip.musteri ? 'Bize borcu' : 'Bize borcu (alacağımız)', Renk.kirmizi),
      < 0 => (cari.tip == CariTip.tedarikci ? 'Borcumuz' : 'Alacaklı (bizim borcumuz)', Renk.sari),
      _ => ('Hesap temiz', Renk.ana),
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          Text(etiket, style: const TextStyle(color: Renk.soluk)),
          const SizedBox(height: 4),
          Text(para(b.abs()), style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: b == 0 ? null : renk)),
          if (cari.gecikenTutar > 0)
            Text('Vadesi geçen: ${para(cari.gecikenTutar)}', style: const TextStyle(color: Renk.kirmizi, fontWeight: FontWeight.w600))
          else if (cari.enYakinVade != null)
            Text('En yakın vade: ${_tarih.format(cari.enYakinVade!)}', style: const TextStyle(color: Renk.soluk)),
          if (cari.telefon != null) Text(cari.telefon!, style: const TextStyle(color: Renk.soluk)),
        ]),
      ),
    );
  }
}

class _Eylemler extends StatelessWidget {
  const _Eylemler({required this.cari, required this.firmaAd, required this.rol});

  final Cari cari;
  final String firmaAd;
  final Rol rol;

  Future<void> _whatsapp(BuildContext context, String numara) async {
    final mesaj = StringBuffer('Merhaba ${cari.ad}, $firmaAd hesabınızda ${para(cari.bakiye)} borç bulunmaktadır.');
    if (cari.gecikenTutar > 0) mesaj.write(' Bunun ${para(cari.gecikenTutar)} tutarındaki kısmının vadesi geçmiştir.');
    mesaj.write(' İyi günler dileriz.');
    final adres = Uri.https('wa.me', '/$numara', {'text': mesaj.toString()});
    if (!await launchUrl(adres, mode: LaunchMode.externalApplication) && context.mounted) {
      bildir(context, 'WhatsApp açılamadı', hata: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final musteri = cari.tip == CariTip.musteri;
    final wa = whatsappNumarasi(cari.telefon);
    // Tedarikçi ödemesi ve alış yalnızca yöneticide; satış elemanı müşteriyle çalışır
    final odemeYapabilir = rol == Rol.patron;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        if (musteri || odemeYapabilir)
          Expanded(
            child: FilledButton.icon(
              icon: Icon(musteri ? Icons.south_west : Icons.north_east),
              label: Text(musteri ? 'Tahsil Et' : 'Ödeme Yap'),
              onPressed: () => context.push('${musteri ? '/tahsilat' : '/odeme'}?cari=${cari.id}'),
            ),
          ),
        if (musteri || odemeYapabilir) const SizedBox(width: 12),
        if (musteri || odemeYapabilir)
          Expanded(
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              icon: Icon(musteri ? Icons.point_of_sale : Icons.local_shipping_outlined),
              label: Text(musteri ? 'Satış Yap' : 'Mal Al'),
              onPressed: () => context.push('${musteri ? '/satis' : '/alis'}?cari=${cari.id}'),
            ),
          ),
      ]),
      if (musteri && cari.bakiye > 0 && wa != null) ...[
        const SizedBox(height: 8),
        TextButton.icon(
          icon: const Icon(Icons.chat_outlined),
          label: const Text('WhatsApp ile borç hatırlat'),
          onPressed: () => _whatsapp(context, wa),
        ),
      ],
    ]);
  }
}

class _HareketSatiri extends StatelessWidget {
  const _HareketSatiri(this.h);
  final CariHareketi h;

  @override
  Widget build(BuildContext context) {
    final cizili = h.iptal ? const TextStyle(decoration: TextDecoration.lineThrough, color: Renk.soluk) : null;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: h.islemId == null ? null : () => context.push('/islem/${h.islemId}'),
      title: Text(h.iptal ? '${h.baslik} (iptal)' : h.baslik, style: cizili),
      subtitle: Text([_tarihSaat.format(h.tarih), ?h.detay].join(' · ')),
      trailing: Text(
        '${h.etki > 0 ? '+' : '−'}${para(h.etki.abs())}',
        style: (cizili ?? const TextStyle()).copyWith(
          fontWeight: FontWeight.w700,
          color: h.iptal ? Renk.soluk : (h.etki > 0 ? null : Renk.ana),
        ),
      ),
    );
  }
}
