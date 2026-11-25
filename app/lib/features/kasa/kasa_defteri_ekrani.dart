import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import '../../shared/masaustu.dart';
import '../../shared/tarih_araligi.dart';
import '../oturum/oturum.dart';
import '../oturum/profil.dart';
import 'kasa.dart';
import 'kasa_deposu.dart';
import 'kasa_iptal.dart';

final _tarihSaat = DateFormat('dd.MM.yyyy HH:mm');

/// Kasaya giren ve çıkan paralar: tahsilatlar, ödemeler, giderler. Yanlış girilen
/// kayıt buradan iptal edilir (yalnızca yönetici).
class KasaDefteriEkrani extends ConsumerStatefulWidget {
  const KasaDefteriEkrani({super.key});

  @override
  ConsumerState<KasaDefteriEkrani> createState() => _KasaDefteriEkraniState();
}

class _KasaDefteriEkraniState extends ConsumerState<KasaDefteriEkrani> {
  /// null: tümü
  KasaTur? _tur;

  void _dokun(KasaKaydi k) {
    if (k.islemli) {
      return bildir(context, 'Bu ödeme bir satış / alışla birlikte kaydedildi. İptal için İşlem Geçmişi\'nden o işlemi açın.');
    }
    if (!ref.read(profilProvider).value!.rol.yapar(Yetki.iptal)) {
      return bildir(context, 'Kasa kaydını yalnızca yönetici veya iptal yetkisi olan iptal edebilir');
    }
    final ozet = '${k.tur.baslik} · ${k.kimNe} · ${para(k.tutar)}';
    k.iptal ? kasaIptaliniGeriAl(context, ref, k.id, ozet) : kasaKaydiniIptalEt(context, ref, k.id, ozet);
  }

  /// null: son kayıtlar
  TarihAraligi? _aralik;

  FutureProvider<List<KasaKaydi>> get _kaynak => _aralik == null ? kasaHareketleriProvider : kasaAraligiProvider(_aralik!);

  void _yenile() => ref.invalidate(_kaynak);

  @override
  Widget build(BuildContext context) {
    final genis = masaustu(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Kasa Defteri'),
        actions: genis
            ? [
                IconButton(
                  tooltip: 'Yenile',
                  icon: const Icon(Icons.refresh),
                  onPressed: () => _yenile(),
                ),
              ]
            : null,
      ),
      body: AsyncGorunum(
        deger: ref.watch(_kaynak),
        tekrarDene: () => _yenile(),
        veri: (liste) {
          if (liste.isEmpty && _aralik == null) {
            return const BosDurum(
              ikon: Icons.account_balance_wallet_outlined,
              baslik: 'Henüz kasa hareketi yok',
              aciklama: 'Tahsilat, ödeme ve giderler burada listelenir.',
            );
          }
          final gorunen = liste.where((k) => _tur == null || k.tur == _tur).toList();
          final filtreler = Wrap(spacing: 8, children: [
            ChoiceChip(label: const Text('Tümü'), selected: _tur == null, onSelected: (_) => setState(() => _tur = null)),
            for (final t in KasaTur.values)
              ChoiceChip(label: Text(t.baslik), selected: _tur == t, onSelected: (_) => setState(() => _tur = t)),
            TarihAraligiCipi(secili: _aralik, onSecim: (a) => setState(() => _aralik = a)),
          ]);
          final bos = Padding(
            padding: EdgeInsets.all(24),
            child: Text('Bu filtrede kayıt yok', textAlign: TextAlign.center, style: TextStyle(color: Renk.soluk)),
          );
          if (genis) {
            return IcerikAlani(children: [
              Align(alignment: Alignment.centerLeft, child: filtreler),
              const SizedBox(height: 16),
              if (gorunen.isEmpty) bos else _KasaTablosu(kayitlar: gorunen, onTap: _dokun),
            ]);
          }
          return RefreshIndicator(
            onRefresh: () => ref.refresh(_kaynak.future),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              children: [
                filtreler,
                const SizedBox(height: 4),
                if (gorunen.isEmpty) bos,
                for (final k in gorunen) _KasaSatiri(kayit: k, onTap: () => _dokun(k)),
              ],
            ),
          );
        },
      ),
    );
  }
}

String _turAdi(KasaKaydi k) => '${k.tur.baslik}${k.iptal ? ' (iptal)' : ''}';

class _KasaTablosu extends StatelessWidget {
  const _KasaTablosu({required this.kayitlar, required this.onTap});
  final List<KasaKaydi> kayitlar;
  final void Function(KasaKaydi) onTap;

  @override
  Widget build(BuildContext context) => VeriTablosu(
        sutunlar: const [
          TabloSutunu('Tarih', esnek: 3),
          TabloSutunu('Tür', esnek: 2),
          TabloSutunu('Kimden / kime', esnek: 4),
          TabloSutunu('Yöntem', esnek: 2),
          TabloSutunu('Açıklama', esnek: 4),
          TabloSutunu('Tutar', esnek: 2, sagda: true),
        ],
        satirlar: [
          for (final k in kayitlar)
            TabloSatiri(
              onTap: () => onTap(k),
              [
                TabloMetni(_tarihSaat.format(k.tarih), renk: Renk.soluk),
                TabloMetni(_turAdi(k), kalin: true, cizili: k.iptal, renk: k.iptal ? Renk.soluk : null),
                TabloMetni(k.kimNe, cizili: k.iptal, renk: k.iptal ? Renk.soluk : null),
                TabloMetni(k.yontem.etiket, renk: Renk.soluk),
                TabloMetni(k.aciklama ?? (k.islemli ? 'Satış / alışla birlikte' : ''), renk: Renk.soluk),
                TabloMetni(
                  isaretliPara(k.etki),
                  kalin: true,
                  cizili: k.iptal,
                  renk: k.iptal ? Renk.soluk : (k.etki > 0 ? Renk.ana : null),
                ),
              ],
            ),
        ],
      );
}

class _KasaSatiri extends StatelessWidget {
  const _KasaSatiri({required this.kayit, required this.onTap});
  final KasaKaydi kayit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final k = kayit;
    final cizili = k.iptal ? TextStyle(decoration: TextDecoration.lineThrough, color: Renk.soluk) : null;
    final ikon = switch (k.tur) {
      KasaTur.tahsilat => Icons.south_west,
      KasaTur.odeme => Icons.north_east,
      KasaTur.gider => Icons.receipt_long_outlined,
    };
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: onTap,
      leading: CircleAvatar(
        backgroundColor: k.iptal ? Renk.cizgi : Renk.anaAcik,
        child: Icon(ikon, color: k.iptal ? Renk.soluk : Renk.ana, size: 20),
      ),
      title: Text('${_turAdi(k)} · ${k.kimNe}', style: cizili),
      subtitle: Text([_tarihSaat.format(k.tarih), k.yontem.etiket.toLowerCase(), ?k.aciklama].join(' · ')),
      trailing: Text(
        isaretliPara(k.etki),
        style: (cizili ?? const TextStyle()).copyWith(fontWeight: FontWeight.w700, color: k.iptal ? Renk.soluk : (k.etki > 0 ? Renk.ana : null)),
      ),
    );
  }
}
