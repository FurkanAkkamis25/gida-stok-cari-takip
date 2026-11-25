import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/hata.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import '../../shared/geri_don.dart';
import '../../shared/yenile.dart';
import '../oturum/oturum.dart';
import '../oturum/profil.dart';
import '../urun/urun.dart';
import '../urun/urun_deposu.dart';
import 'stok.dart';
import 'stok_deposu.dart';
import 'urun_arama_alani.dart';

/// Envanter sayımı: raflar dolaşılıp ürünler okutulur, sayılan miktar girilir.
/// Sayım tamamlanınca sistemdeki stok sayılan miktara eşitlenir. Yarım kalan sayıma
/// daha sonra devam edilebilir.
class SayimEkrani extends ConsumerStatefulWidget {
  const SayimEkrani({super.key});

  @override
  ConsumerState<SayimEkrani> createState() => _SayimEkraniState();
}

class _SayimEkraniState extends ConsumerState<SayimEkrani> {
  bool _calisiyor = false;

  Future<void> _calistir(Future<void> Function() is_, {String? basari}) async {
    setState(() => _calisiyor = true);
    try {
      await is_();
      if (basari != null && mounted) bildir(context, basari);
    } catch (e) {
      if (mounted) bildir(context, hataMesaji(e), hata: true);
    } finally {
      if (mounted) setState(() => _calisiyor = false);
    }
  }

  Future<void> _baslat() => _calistir(() async {
        await ref.read(stokDeposuProvider).sayimBaslat(ref.read(profilProvider).value!.firmaId);
        ref.invalidate(acikSayimProvider);
      });

  Future<void> _miktarGir(String sayimId, Urun urun, double? onerilen, double? mevcutSayilan) async {
    final sayilan = await showDialog<double>(
      context: context,
      builder: (_) => _MiktarPenceresi(urun: urun, baslangic: mevcutSayilan ?? onerilen),
    );
    if (sayilan == null) return;
    await _calistir(() async {
      await ref.read(stokDeposuProvider).sayimKalemiYaz(ref.read(profilProvider).value!.firmaId, sayimId, urun.id!, sayilan);
      ref.invalidate(acikSayimProvider);
    });
  }

  Future<void> _tamamla(String sayimId, int urunSayisi, int farkli, int malzeme) async {
    final onay = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Sayım tamamlansın mı?'),
        content: Text('$urunSayisi ürün sayıldı, $farkli üründe fark var.\n\n'
            'Farklı olan ürünlerin stoğu sayılan miktara eşitlenecek. '
            '${malzeme > 0 ? '$malzeme malzemede eksilen miktar üretimde kullanılmış sayılacak. ' : ''}Gerekirse sayımı geri alabilirsiniz.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Tamamla')),
        ],
      ),
    );
    if (onay != true) return;
    await _calistir(() async {
      await ref.read(stokDeposuProvider).sayimTamamla(sayimId);
      ref.invalidate(acikSayimProvider);
      verileriYenile(ref);
      if (mounted) context.geriDon();
    }, basari: 'Sayım tamamlandı, stoklar güncellendi');
  }

  Future<void> _geriAl(GecmisSayim s) async {
    final onay = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Son sayım geri alınsın mı?'),
        content: Text('${s.urunSayisi} üründe sayımın yaptığı düzeltmeler geri alınır. '
            'Sayımdan sonra yapılan satış ve alışlar korunur.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Geri al')),
        ],
      ),
    );
    if (onay != true) return;
    await _calistir(() async {
      await ref.read(stokDeposuProvider).sayimGeriAl(s.id);
      verileriYenile(ref);
    }, basari: 'Sayım geri alındı');
  }

  Future<void> _vazgec(String sayimId) async {
    final onay = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Sayımdan vazgeçilsin mi?'),
        content: const Text('Girilen sayım miktarları silinecek. Stoklar değişmeyecek.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Devam et')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Sayımı sil')),
        ],
      ),
    );
    if (onay != true) return;
    await _calistir(() async {
      await ref.read(stokDeposuProvider).sayimVazgec(sayimId);
      ref.invalidate(acikSayimProvider);
    }, basari: 'Sayım silindi, stoklar değişmedi');
  }

  @override
  Widget build(BuildContext context) {
    final sayim = ref.watch(acikSayimProvider);
    final urunler = ref.watch(urunListesiProvider).value ?? const <Urun>[];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Sayım'),
        actions: [
          if (sayim.value case (final id, _)?)
            IconButton(
              tooltip: 'Sayımdan vazgeç',
              icon: const Icon(Icons.delete_outline),
              onPressed: _calisiyor ? null : () => _vazgec(id),
            ),
        ],
      ),
      body: AsyncGorunum(
        deger: sayim,
        tekrarDene: () => ref.invalidate(acikSayimProvider),
        veri: (s) {
          if (s == null) {
            return BosDurum(
              ikon: Icons.fact_check_outlined,
              baslik: 'Açık sayım yok',
              aciklama: 'Sayım başlatın, rafları dolaşıp ürünleri okutun ve saydığınız miktarı girin. '
                  'Yarım kalırsa daha sonra devam edebilirsiniz.',
              eylem: Column(children: [
                SizedBox(
                  width: 240,
                  child: FilledButton(onPressed: _calisiyor ? null : _baslat, child: const Text('Sayım Başlat')),
                ),
                if (ref.watch(profilProvider).value!.rol.yapar(Yetki.iptal))
                  if (ref.watch(gecmisSayimlarProvider).value?.where((g) => !g.geriAlindi).firstOrNull case final son?)
                    TextButton.icon(
                      onPressed: _calisiyor ? null : () => _geriAl(son),
                      icon: const Icon(Icons.undo),
                      label: Text('Son sayımı geri al (${son.urunSayisi} ürün)'),
                    ),
              ]),
            );
          }
          final (sayimId, kalemler) = s;
          final urunHaritasi = {for (final u in urunler) u.id: u};
          final satirlar = [
            for (final k in kalemler)
              if (urunHaritasi[k.urunId] case final u?) (u, k.sayilan),
          ]..sort((a, b) => a.$1.ad.compareTo(b.$1.ad));
          final farkli = satirlar.where((r) => r.$2 != r.$1.stok).length;
          final malzeme = satirlar.where((r) => r.$1.tur == UrunTur.malzeme && r.$2 < r.$1.stok).length;

          return Column(children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  UrunAramaAlani(
                    ipucu: 'Sayılacak ürünü ara veya okut',
                    onSec: (u, m) {
                      final mevcut = kalemler.where((k) => k.urunId == u.id).firstOrNull?.sayilan;
                      // Koli barkodu okutulduysa koli miktarını mevcut sayıma ekle
                      _miktarGir(sayimId, u, m == null ? null : (mevcut ?? 0) + m, m == null ? mevcut : null);
                    },
                  ),
                  const SizedBox(height: 16),
                  Row(children: [
                    Expanded(
                      child: Text('Sayılan ürünler (${satirlar.length})',
                          overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                    if (farkli > 0) Text('$farkli farklı', style: TextStyle(color: Renk.sari, fontWeight: FontWeight.w600)),
                  ]),
                  if (satirlar.isEmpty)
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text('Henüz ürün sayılmadı.', style: TextStyle(color: Renk.soluk)),
                    ),
                  for (final (u, sayilan) in satirlar) _SayimSatiri(urun: u, sayilan: sayilan, onTap: () => _miktarGir(sayimId, u, null, sayilan)),
                ],
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton(
                  onPressed: (_calisiyor || satirlar.isEmpty) ? null : () => _tamamla(sayimId, satirlar.length, farkli, malzeme),
                  child: Text(satirlar.isEmpty ? 'Ürün sayın' : 'Sayımı Tamamla (${satirlar.length} ürün)'),
                ),
              ),
            ),
          ]);
        },
      ),
    );
  }
}

class _SayimSatiri extends StatelessWidget {
  const _SayimSatiri({required this.urun, required this.sayilan, required this.onTap});

  final Urun urun;
  final double sayilan;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ham = sayilan - urun.stok;
    final fark = ham.abs() < .0005 ? 0.0 : ham; // Ondalık hesap kalıntısı "−0" yazmasın
    final b = urun.birim.kisa;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: onTap,
      title: Text(urun.ad),
      subtitle: Text('Sistemde ${miktar(urun.stok)} $b · sayılan ${miktar(sayilan)} $b'),
      trailing: Text(
        fark == 0 ? 'Doğru' : '${fark > 0 ? '+' : '−'}${miktar(fark.abs())} $b',
        style: TextStyle(fontWeight: FontWeight.w700, color: fark == 0 ? Renk.ana : (fark < 0 ? Renk.kirmizi : Renk.sari)),
      ),
    );
  }
}

class _MiktarPenceresi extends StatefulWidget {
  const _MiktarPenceresi({required this.urun, this.baslangic});

  final Urun urun;
  final double? baslangic;

  @override
  State<_MiktarPenceresi> createState() => _MiktarPenceresiState();
}

class _MiktarPenceresiState extends State<_MiktarPenceresi> {
  late final _miktar = TextEditingController(text: sayiYaz(widget.baslangic));
  String? _hata;

  @override
  void dispose() {
    _miktar.dispose();
    super.dispose();
  }

  void _tamam() {
    final m = miktarOku(_miktar.text, tartili: widget.urun.birim != Birim.adet);
    if (m == null || m < 0) return setState(() => _hata = '0 veya daha büyük bir sayı girin');
    Navigator.pop(context, m);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.urun.ad),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Sistemde: ${miktar(widget.urun.stok)} ${widget.urun.birim.kisa}', style: TextStyle(color: Renk.soluk)),
        const SizedBox(height: 12),
        TextField(
          controller: _miktar,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: 'Sayılan (${widget.urun.birim.kisa})', errorText: _hata),
          onSubmitted: (_) => _tamam(),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
        TextButton(onPressed: _tamam, child: const Text('Kaydet')),
      ],
    );
  }
}
