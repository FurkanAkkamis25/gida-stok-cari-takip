import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/hata.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import '../../shared/tarih_araligi.dart';
import '../../shared/yenile.dart';
import '../islem/barkod.dart';
import '../islem/barkod_tarayici.dart';
import '../islem/islem_deposu.dart';
import '../uretim/uretim.dart';
import '../urun/kdv_secimi.dart';
import '../urun/urun.dart';
import '../urun/urun_deposu.dart';
import 'aktarim.dart';
import 'kurulum_deposu.dart';

/// Raf raf dolaşarak ürün girme: barkod, ad, fiyat, stok; kaydedince form sıradaki ürün için boşalır
class HizliUrunEkrani extends ConsumerStatefulWidget {
  const HizliUrunEkrani({super.key});

  @override
  ConsumerState<HizliUrunEkrani> createState() => _HizliUrunEkraniState();
}

class _HizliUrunEkraniState extends ConsumerState<HizliUrunEkrani> {
  final _barkod = TextEditingController();
  final _ad = TextEditingController();
  final _alis = TextEditingController();
  final _satis = TextEditingController();
  final _stok = TextEditingController();
  final _skt = TextEditingController();
  final _adOdak = FocusNode();
  Birim _birim = Birim.adet;
  double _kdv = 1;
  UrunTur _tur = UrunTur.alsat;
  bool _sktTakibi = true;
  bool _kaydediliyor = false;
  int _eklenen = 0;

  /// Barkod kamerayla okundu; elle yazılan gibi denetlenmez
  bool _okutuldu = false;

  List<TextEditingController> get _alanlar => [_barkod, _ad, _alis, _satis, _stok, _skt];

  @override
  void dispose() {
    for (final a in _alanlar) {
      a.dispose();
    }
    _adOdak.dispose();
    super.dispose();
  }

  Future<void> _okut() async {
    final kod = await BarkodTarayici.ac(context);
    if (kod == null || !mounted) return;
    _barkod.text = kod;
    _okutuldu = true;
    _adOdak.requestFocus();
  }

  Future<void> _kaydet() async {
    void hata(String m) => bildir(context, m, hata: true);
    final ad = _ad.text.trim();
    if (ad.isEmpty) return hata('Ürün adını girin');
    double? oku(TextEditingController c) => c.text.trim().isEmpty ? 0 : sayiOku(c.text);
    final alis = oku(_alis), satis = oku(_satis);
    final stok = _stok.text.trim().isEmpty ? 0.0 : miktarOku(_stok.text, tartili: _birim != Birim.adet);
    if (alis == null || satis == null || alis < 0 || satis < 0) return hata('Fiyatı kontrol edin');
    if (stok == null || stok < 0) return hata('Stok miktarını kontrol edin');
    final skt = _sktTakibi ? tarihOku(_skt.text) : null;
    if (_sktTakibi && _skt.text.trim().isNotEmpty && skt == null) return hata('SKT\'yi 31.12.2027 gibi yazın');
    final barkod = _barkod.text.trim();

    if (barkod.isNotEmpty && !_okutuldu && !barkodGecerli(barkod)) return hata(barkodBulunamadi);

    setState(() => _kaydediliyor = true);
    try {
      // Var olan ürün sessizce atlanmasın (kartı değişmez, stoğu ise değişirdi)
      final harita = await ref.read(barkodHaritasiProvider.future);
      final urunler = await ref.read(urunListesiProvider.future);
      if (!mounted) return;
      if (barkod.isNotEmpty && harita.containsKey(barkod)) return hata('Bu barkod zaten kayıtlı');
      if (urunler.any((u) => metinSade(u.ad) == metinSade(ad))) {
        return hata('$ad zaten kayıtlı. Stoğunu "Kayıtlı ürünlerin stoğunu gir" bölümünden girin.');
      }
      await ref.read(kurulumDeposuProvider).urunAktar([
        {
          'ad': ad,
          if (barkod.isNotEmpty) 'barkod': barkod,
          'birim': _birim.name,
          'kdv_orani': _kdv,
          'alis_fiyati': alis,
          'satis_fiyati': satis,
          if (_tur != UrunTur.alsat) 'tur': _tur.name,
          'skt_takibi': _sktTakibi && _tur != UrunTur.uretim,
          'partiler': [
            if (stok > 0 && _tur != UrunTur.uretim) {'miktar': stok, if (skt != null) 'skt': tarihYaz(skt)},
          ],
        },
      ]);
      verileriYenile(ref);
      ref
        ..invalidate(barkodHaritasiProvider)
        ..invalidate(kurulumDurumuProvider);
      if (!mounted) return;
      for (final a in _alanlar) {
        a.clear();
      }
      _okutuldu = false;
      setState(() => _eklenen++);
      bildir(context, '$ad eklendi');
    } catch (e) {
      if (mounted) hata(hataMesaji(e));
    } finally {
      if (mounted) setState(() => _kaydediliyor = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(barkodHaritasiProvider);
    ref.watch(urunListesiProvider);
    const sayi = TextInputType.numberWithOptions(decimal: true);
    Widget alan(TextEditingController c, String etiket, {TextInputType? tur, String? ipucu, FocusNode? odak, Widget? son}) => TextField(
          controller: c,
          focusNode: odak,
          keyboardType: tur,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(labelText: etiket, hintText: ipucu, suffixIcon: son),
        );
    const bosluk = SizedBox(height: 12);
    return Scaffold(
      appBar: AppBar(title: Text(_eklenen == 0 ? 'Ürün Gir' : 'Ürün Gir · $_eklenen eklendi')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Row(children: [
          Expanded(child: alan(_barkod, 'Barkod (isteğe bağlı)', tur: TextInputType.number)),
          if (Config.telefonOzellikleri) ...[
            const SizedBox(width: 8),
            IconButton.filled(
              tooltip: 'Kamerayla barkod okut',
              style: IconButton.styleFrom(minimumSize: const Size(52, 52)),
              onPressed: _okut,
              icon: const Icon(Icons.qr_code_scanner),
            ),
          ],
        ]),
        bosluk,
        alan(_ad, 'Ürün adı', odak: _adOdak),
        bosluk,
        if (ref.watch(uretimYaparProvider).value ?? false) ...[
          Wrap(spacing: 8, children: [
            for (final t in UrunTur.values)
              ChoiceChip(label: Text(t.etiket), selected: _tur == t, onSelected: (_) => setState(() => _tur = t)),
          ]),
          bosluk,
        ],
        Wrap(spacing: 8, children: [
          for (final b in Birim.values)
            ChoiceChip(label: Text(b.etiket), selected: _birim == b, onSelected: (_) => setState(() => _birim = b)),
        ]),
        bosluk,
        Row(children: [
          if (_tur != UrunTur.malzeme) Expanded(child: alan(_satis, 'Satış fiyatı (₺)', tur: sayi)),
          if (_tur == UrunTur.alsat) const SizedBox(width: 8),
          if (_tur != UrunTur.uretim) Expanded(child: alan(_alis, 'Alış fiyatı (₺)', tur: sayi)),
        ]),
        bosluk,
        if (_tur != UrunTur.uretim) Row(children: [
          Expanded(child: alan(_stok, 'Eldeki stok (${_birim.kisa})', tur: sayi)),
          if (_sktTakibi) ...[
            const SizedBox(width: 8),
            Expanded(child: alan(_skt, 'SKT', tur: TextInputType.datetime, ipucu: '31.12.2027', son: TakvimDugmesi(alan: _skt, baslangic: tarihOku))),
          ],
        ]),
        if (_tur != UrunTur.uretim) SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Son kullanma tarihi takip edilsin'),
          value: _sktTakibi,
          onChanged: (v) => setState(() => _sktTakibi = v),
        ),
        const Text('KDV oranı', style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        KdvSecimi(oran: _kdv, onSecim: (o) => setState(() => _kdv = o)),
        bosluk,
        Text('Kategori gibi ayrıntıları sonra ürün kartından düzenleyebilirsiniz.', style: TextStyle(color: Renk.soluk)),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            onPressed: _kaydediliyor ? null : _kaydet,
            child: _kaydediliyor
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                : const Text('Kaydet ve Sıradakine Geç'),
          ),
        ),
      ),
    );
  }
}
