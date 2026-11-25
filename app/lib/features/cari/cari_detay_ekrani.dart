import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import '../../shared/masaustu.dart';
import '../../shared/pdf_belge.dart';
import '../../shared/tarih_araligi.dart';
import '../kasa/kasa.dart';
import '../kasa/kasa_deposu.dart';
import '../kasa/kasa_iptal.dart';
import '../oturum/oturum.dart';
import '../oturum/profil.dart';
import 'cari.dart';
import 'cari_deposu.dart';
import 'cari_ekstre_pdf.dart';
import 'cari_formu_ekrani.dart';
import 'telefon_eylemleri.dart';

final _tarih = DateFormat('dd.MM.yyyy');
final _tarihSaat = DateFormat('dd.MM.yyyy HH:mm');

/// Veresiye defterinin bir sayfası: bakiye, vade durumu, hızlı işlemler ve hareket geçmişi.
/// Depocu para göremediği için doğrudan kartı (formu) görür.
class CariDetayEkrani extends ConsumerStatefulWidget {
  const CariDetayEkrani({super.key, required this.cariId});

  final String cariId;

  @override
  ConsumerState<CariDetayEkrani> createState() => _CariDetayEkraniState();
}

class _CariDetayEkraniState extends ConsumerState<CariDetayEkrani> {
  /// Hareket listesi ve ekstre bu günlerle sınırlanır
  TarihAraligi? _aralik;

  @override
  Widget build(BuildContext context) {
    final cariId = widget.cariId;
    final profil = ref.watch(profilProvider).value!;
    if (!profil.rol.paraGorur) return DarSayfa(child: CariFormuEkrani(cariId: cariId));

    final cari = ref.watch(cariListesiProvider).whenData((l) => l.where((c) => c.id == cariId).firstOrNull);
    final hareketler = ref.watch(cariHareketleriProvider(cariId)).whenData((l) => l.where((h) => aralikta(h.tarih, _aralik)).toList());
    final aralikSecimi = Align(
      alignment: Alignment.centerLeft,
      child: TarihAraligiCipi(secili: _aralik, onSecim: (a) => setState(() => _aralik = a)),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(cari.value?.ad ?? ''),
        actions: [
          if (cari.value case final c?)
            PdfDugmesi(
              ipucu: 'Ekstreyi PDF olarak paylaş',
              hazirla: () async {
                final simdi = DateTime.now();
                final veri = await ekstrePdf(
                  firmaAd: profil.firmaAd,
                  cari: c,
                  hareketler: await ref.read(cariHareketleriProvider(cariId).future),
                  olusturma: simdi,
                  aralik: _aralik,
                );
                return (veri, 'ekstre-${dosyaAdiParcasi(c.ad)}-${pdfTarih(simdi)}.pdf');
              },
            ),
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
          if (masaustu(context)) {
            return IcerikAlani(children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(
                  width: 340,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    _BakiyeKarti(cari: c),
                    const SizedBox(height: 12),
                    _Eylemler(cari: c, firmaAd: profil.firmaAd, rol: profil.rol),
                  ]),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const BolumBasligi('Hareketler'),
                    aralikSecimi,
                    const SizedBox(height: 8),
                    AsyncGorunum(
                      deger: hareketler,
                      tekrarDene: () => ref.invalidate(cariHareketleriProvider(cariId)),
                      veri: (liste) => liste.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.symmetric(vertical: 24),
                              child: Text(_aralik == null ? 'Henüz hareket yok' : 'Bu tarihlerde hareket yok',
                                  textAlign: TextAlign.center, style: TextStyle(color: Renk.soluk)),
                            )
                          : _HareketTablosu(liste),
                    ),
                  ]),
                ),
              ]),
            ]);
          }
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
                aralikSecimi,
                AsyncGorunum(
                  deger: hareketler,
                  tekrarDene: () => ref.invalidate(cariHareketleriProvider(cariId)),
                  veri: (liste) => liste.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 24),
                          child: Text(_aralik == null ? 'Henüz hareket yok' : 'Bu tarihlerde hareket yok',
                              textAlign: TextAlign.center, style: TextStyle(color: Renk.soluk)),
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
          Text(etiket, style: TextStyle(color: Renk.soluk)),
          const SizedBox(height: 4),
          Text(para(b.abs()), style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: b == 0 ? null : renk)),
          if (cari.gecikenTutar > 0)
            Text('Vadesi geçen: ${para(cari.gecikenTutar)}', style: TextStyle(color: Renk.kirmizi, fontWeight: FontWeight.w600))
          else if (cari.enYakinVade != null)
            Text('En yakın vade: ${_tarih.format(cari.enYakinVade!)}', style: TextStyle(color: Renk.soluk)),
          if (cari.telefon != null) Text(cari.telefon!, style: TextStyle(color: Renk.soluk)),
        ]),
      ),
    );
  }
}

class _Eylemler extends ConsumerWidget {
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
  Widget build(BuildContext context, WidgetRef ref) {
    final musteri = cari.tip == CariTip.musteri;
    final wa = whatsappNumarasi(cari.telefon);
    final numara = Config.telefonOzellikleri ? aranacakNumara(cari.telefon) : null;
    // Tedarikçi ödemesi ve alış yalnızca yöneticide; satış elemanı müşteriyle çalışır
    final odemeYapabilir = rol.yapar(Yetki.depo) && rol.paraGorur;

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
      if (numara != null) ...[
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              icon: const Icon(Icons.call_outlined),
              label: const Text('Ara'),
              onPressed: () => telefonuAra(context, ref, numara),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              icon: const Icon(Icons.person_add_alt),
              label: const Text('Rehbere Kaydet'),
              onPressed: () => rehbereKaydet(context, ref, cari.ad, cari.telefon!),
            ),
          ),
        ]),
      ],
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

/// Satış / alış satırı işlem detayını açar; tek başına girilmiş tahsilat / ödemeyi
/// yönetici dokunarak iptal edebilir.
VoidCallback? _hareketeDokun(BuildContext context, WidgetRef ref, CariHareketi h) {
  if (h.islemId != null) return () => context.push('/islem/${h.islemId}');
  final iptalEder = ref.watch(profilProvider).value?.rol.yapar(Yetki.iptal) ?? false;
  if (h.kasaId == null || !iptalEder) return null;
  final ozet = '${h.baslik} · ${para(h.etki.abs())}';
  return () => h.iptal ? kasaIptaliniGeriAl(context, ref, h.kasaId!, ozet) : kasaKaydiniIptalEt(context, ref, h.kasaId!, ozet);
}

class _HareketTablosu extends ConsumerWidget {
  const _HareketTablosu(this.liste);
  final List<CariHareketi> liste;

  @override
  Widget build(BuildContext context, WidgetRef ref) => VeriTablosu(
        sutunlar: const [
          TabloSutunu('Tarih', esnek: 3),
          TabloSutunu('Hareket', esnek: 3),
          TabloSutunu('Açıklama', esnek: 4),
          TabloSutunu('Tutar', esnek: 2, sagda: true),
        ],
        satirlar: [
          for (final h in liste)
            TabloSatiri(
              onTap: _hareketeDokun(context, ref, h),
              [
                TabloMetni(_tarihSaat.format(h.tarih), renk: Renk.soluk),
                TabloMetni(h.iptal ? '${h.baslik} (iptal)' : h.baslik, kalin: true, cizili: h.iptal, renk: h.iptal ? Renk.soluk : null),
                TabloMetni(h.detay ?? '', renk: Renk.soluk),
                TabloMetni(
                  isaretliPara(h.etki),
                  kalin: true,
                  cizili: h.iptal,
                  renk: h.iptal ? Renk.soluk : (h.etki < 0 ? Renk.ana : null),
                ),
              ],
            ),
        ],
      );
}

class _HareketSatiri extends ConsumerWidget {
  const _HareketSatiri(this.h);
  final CariHareketi h;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cizili = h.iptal ? TextStyle(decoration: TextDecoration.lineThrough, color: Renk.soluk) : null;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: _hareketeDokun(context, ref, h),
      title: Text(h.iptal ? '${h.baslik} (iptal)' : h.baslik, style: cizili),
      subtitle: Text([_tarihSaat.format(h.tarih), ?h.detay].join(' · ')),
      trailing: Text(
        isaretliPara(h.etki),
        style: (cizili ?? const TextStyle()).copyWith(
          fontWeight: FontWeight.w700,
          color: h.iptal ? Renk.soluk : (h.etki < 0 ? Renk.ana : null),
        ),
      ),
    );
  }
}
