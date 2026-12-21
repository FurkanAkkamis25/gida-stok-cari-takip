import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/hata.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import '../cari/cari.dart';
import '../islem/barkod.dart';
import '../islem/islem.dart';
import '../islem/islem_deposu.dart';
import '../islem/islem_pencereleri.dart';
import '../oturum/oturum.dart';
import '../urun/kdv_secimi.dart';
import '../urun/urun.dart';
import '../urun/urun_deposu.dart';
import 'irsaliye_ayristirici.dart';
import 'irsaliye_deposu.dart';
import 'ocr.dart';

/// Benzerlik bu değerin altındaysa ürün otomatik seçilmez, kullanıcıya sorulur
const otomatikEslesmeEsigi = 0.45;

/// Okunan bir irsaliye satırı ve kullanıcının kararı
class _Satir {
  _Satir(this.okunan, {this.urun, this.skor = 0, this.ogrenilmis = false, this.oneri});

  final IrsaliyeSatiri okunan;
  Urun? urun;
  double skor;
  bool ogrenilmis;

  /// Eşik altında kalan en iyi aday (kullanıcıya önerilir)
  Urun? oneri;
  bool dahil = true;
  bool elleDuzeltildi = false;

  /// Koli satırında bir kolideki adet; ürün kartında tanımlı değilse kullanıcı yazar
  double? koliAdedi;

  bool get otomatik => urun != null && !elleDuzeltildi;
}

/// Yapay zeka destekli irsaliye okuma: fotoğraf -> metin -> satırlar -> ürün eşleştirme
/// -> kullanıcı onayı -> mal kabul ekranı. Yapay zeka hiçbir zaman doğrudan kayıt yapmaz.
class IrsaliyeEkrani extends ConsumerStatefulWidget {
  const IrsaliyeEkrani({super.key});

  @override
  ConsumerState<IrsaliyeEkrani> createState() => _IrsaliyeEkraniState();
}

class _IrsaliyeEkraniState extends ConsumerState<IrsaliyeEkrani> {
  Cari? _tedarikci;
  List<_Satir>? _satirlar;
  String? _durum; // işlem sürerken gösterilen mesaj

  Future<void> _tedarikciSec() async {
    final c = await cariSec(context, CariTip.tedarikci);
    if (c != null) setState(() => _tedarikci = c);
  }

  Future<void> _fotograftan(ImageSource kaynak) async {
    final dosya = await ImagePicker().pickImage(source: kaynak, maxWidth: 2400, imageQuality: 90);
    if (dosya == null) return;
    setState(() => _durum = 'İrsaliye okunuyor…');
    try {
      final parcalar = await resimdenMetinOku(dosya.path);
      await _coz(satirlariBirlestir(parcalar));
    } catch (e) {
      if (mounted) bildir(context, 'İrsaliye okunamadı. Fotoğrafı daha net ve düz çekmeyi deneyin.', hata: true);
      setState(() => _durum = null);
    }
  }

  Future<void> _metindan() async {
    final metin = await showDialog<String>(context: context, builder: (_) => const _MetinPenceresi());
    if (metin == null || metin.trim().isEmpty) return;
    setState(() => _durum = 'Satırlar ayrıştırılıyor…');
    await _coz(metin.split('\n'));
  }

  Future<void> _coz(List<String> satirlar) async {
    final okunan = irsaliyeCoz(satirlar);
    if (okunan.isEmpty) {
      if (mounted) bildir(context, 'Ürün satırı bulunamadı', hata: true);
      setState(() => _durum = null);
      return;
    }
    setState(() => _durum = '${okunan.length} satır ürünlerle eşleştiriliyor…');
    try {
      final urunler = await ref.read(urunListesiProvider.future);
      final barkodlar = await ref.read(barkodHaritasiProvider.future);
      final depo = ref.read(irsaliyeDeposuProvider);
      final urunBul = {for (final u in urunler) if (u.stokTutulur) u.id: u};

      final sonuc = await Future.wait(okunan.map((r) async {
        // 1) Barkod varsa kesin eşleşme
        final b = r.barkod == null ? null : barkodCoz(r.barkod!, barkodlar);
        if (b != null && urunBul[b.urunId] != null) {
          return _Satir(r, urun: urunBul[b.urunId], skor: 1, ogrenilmis: true);
        }
        // 2) Öğrenilmiş eşleşme veya isim benzerliği
        final adaylar = await depo.adaylar(r.urunAdi, _tedarikci?.id);
        final enIyi = adaylar.firstOrNull;
        final urun = enIyi == null ? null : urunBul[enIyi.urunId];
        if (enIyi != null && urun != null && (enIyi.ogrenilmis || enIyi.skor >= otomatikEslesmeEsigi)) {
          return _Satir(r, urun: urun, skor: enIyi.skor, ogrenilmis: enIyi.ogrenilmis);
        }
        return _Satir(r, skor: enIyi?.skor ?? 0, oneri: urun);
      }));
      if (mounted) {
        setState(() {
          _satirlar = sonuc;
          _durum = null;
        });
      }
    } catch (e) {
      if (mounted) bildir(context, hataMesaji(e), hata: true);
      setState(() => _durum = null);
    }
  }

  Future<void> _urunDegistir(_Satir s) async {
    final u = await urunSec(context);
    if (u != null) {
      setState(() {
        s.urun = u;
        s.elleDuzeltildi = true;
      });
    }
  }

  /// Bir kolideki adet: kullanıcının yazdığı, yoksa ürünün koli barkodu. Bilinmiyorsa null.
  double? _koliAdedi(_Satir s, Map<String, (String, double)> barkodlar) =>
      s.koliAdedi ?? barkodlar.values.where((b) => b.$1 == s.urun?.id && b.$2 > 1).map((b) => b.$2).firstOrNull;

  /// Koli olarak okunan satırı adede çevirir
  double _temelMiktar(_Satir s, Map<String, (String, double)> barkodlar) =>
      s.okunan.birim == IrsaliyeBirimi.koli ? s.okunan.miktar * _koliAdedi(s, barkodlar)! : s.okunan.miktar;

  Future<void> _koliSor(_Satir s) async {
    final adet = await showDialog<double>(context: context, builder: (_) => _KoliPenceresi(ad: s.urun?.ad ?? s.okunan.urunAdi, baslangic: s.koliAdedi));
    if (adet != null && mounted) setState(() => s.koliAdedi = adet);
  }

  /// Eşleşmeyen satırlardan ürün kartı açar; aynı ürünün iki satırı (farklı SKT) tek karttır.
  /// Hepsi eklendiyse true.
  Future<bool> _yeniUrunler(List<_Satir> eksik) async {
    final gruplar = <String, List<_Satir>>{};
    for (final s in eksik) {
      gruplar.putIfAbsent(s.okunan.urunAdi, () => []).add(s);
    }
    final rol = ref.read(profilProvider).value!.rol;
    final sonuc = await showModalBottomSheet<(List<_YeniUrun>, double)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _YeniUrunler(
        urunler: [for (final g in gruplar.values) _YeniUrun(g, urunAdiOner(g.first.okunan))],
        satisFiyati: rol.satisFiyatiGorur,
      ),
    );
    if (sonuc == null || !mounted) return false;
    final (urunler, kdv) = sonuc;
    final firmaId = ref.read(profilProvider).value!.firmaId;
    final depo = ref.read(urunDeposuProvider);
    setState(() => _durum = 'Ürünler ekleniyor…');
    try {
      final kayitli = await ref.read(urunListesiProvider.future);
      for (final y in urunler) {
        final o = y.satirlar.first.okunan;
        // Aynı adda ürün varsa ikincisi açılmaz
        var urun = kayitli.where((u) => u.stokTutulur && metinSade(u.ad) == metinSade(y.ad)).firstOrNull;
        if (urun == null) {
          final yeni = Urun(
            ad: y.ad,
            birim: switch (o.birim) { IrsaliyeBirimi.kg => Birim.kg, IrsaliyeBirimi.lt => Birim.lt, _ => Birim.adet },
            kdvOrani: kdv,
            alisFiyati: rol.alisFiyatiGorur && o.birim != IrsaliyeBirimi.koli ? o.birimFiyat : null,
            satisFiyati: y.satisFiyati,
            sktTakibi: y.satirlar.any((s) => s.okunan.skt != null),
          );
          final id = await depo.kaydet(
            firmaId: firmaId,
            urun: yeni,
            barkodlar: [if (o.barkod != null) UrunBarkod(barkod: o.barkod!)],
            silinenBarkodlar: const [],
          );
          urun = Urun(
            id: id,
            ad: yeni.ad,
            birim: yeni.birim,
            kdvOrani: kdv,
            alisFiyati: yeni.alisFiyati,
            satisFiyati: yeni.satisFiyati,
            sktTakibi: yeni.sktTakibi,
          );
        }
        // Yarıda hata olursa eklenenler eşleşmiş kalır, yeniden denenince ikinci kez açılmaz
        for (final s in y.satirlar) {
          s
            ..urun = urun
            ..elleDuzeltildi = true;
        }
      }
      return true;
    } catch (e) {
      if (mounted) bildir(context, hataMesaji(e), hata: true);
      return false;
    } finally {
      ref
        ..invalidate(urunListesiProvider)
        ..invalidate(barkodHaritasiProvider);
      if (mounted) setState(() => _durum = null);
    }
  }

  Future<void> _aktar() async {
    final secilen = _satirlar!.where((s) => s.dahil).toList();
    if (secilen.isEmpty) return bildir(context, 'Aktarılacak satır seçin', hata: true);
    final eksik = secilen.where((s) => s.urun == null).toList();
    if (eksik.isNotEmpty && (!await _yeniUrunler(eksik) || !mounted)) return;
    final barkodlar = await ref.read(barkodHaritasiProvider.future);
    if (!mounted) return;
    for (final s in secilen.where((s) => s.okunan.birim == IrsaliyeBirimi.koli)) {
      if (_koliAdedi(s, barkodlar) != null) continue;
      // Bilinmeden aktarılırsa 3 koli 3 adet sanılırdı
      await _koliSor(s);
      if (!mounted) return;
      if (s.koliAdedi == null) return bildir(context, '${s.urun!.ad}: bir kolide kaç adet olduğunu yazın', hata: true);
    }
    final depo = ref.read(irsaliyeDeposuProvider);
    // Onaylanan eşleşmeler öğrenilir (hata olsa bile mal kabule devam edilir)
    await Future.wait(secilen.map((s) => depo.ogren(s.okunan.urunAdi, s.urun!.id!, _tedarikci?.id).catchError((_) {})));

    final sepet = [
      for (final s in secilen)
        SepetKalemi(
          urun: s.urun!,
          miktar: _temelMiktar(s, barkodlar),
          birimFiyat: s.okunan.birim == IrsaliyeBirimi.koli
              ? _koliFiyati(s, barkodlar)
              : (s.okunan.birimFiyat ?? s.urun!.alisFiyati ?? 0),
          skt: s.okunan.skt,
        ),
    ];
    if (!mounted) return;
    context.pushReplacement('/alis${_tedarikci == null ? '' : '?cari=${_tedarikci!.id}'}', extra: IslemTaslagi(sepet: sepet));
  }

  /// Koli fiyatından adet fiyatı, kuruşa yuvarlanmış
  double _koliFiyati(_Satir s, Map<String, (String, double)> barkodlar) {
    final o = s.okunan;
    final tutar = o.tutar ?? (o.birimFiyat == null ? null : o.birimFiyat! * o.miktar);
    if (tutar == null) return s.urun!.alisFiyati ?? 0;
    return (tutar / _temelMiktar(s, barkodlar) * 100).round() / 100;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_satirlar != null ? 'İrsaliye Kontrolü' : (Config.telefonOzellikleri ? 'İrsaliye Okut' : 'İrsaliye Metni'))),
      body: _durum != null
          ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              Text(_durum!),
            ]))
          : (_satirlar == null ? _kaynakSecimi() : _kontrol()),
      bottomNavigationBar: _satirlar == null || _durum != null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton(
                  onPressed: _aktar,
                  child: Text(switch (_satirlar!.where((s) => s.dahil && s.urun == null).length) {
                    0 => 'Onayla ve Mal Kabule Aktar',
                    final n => '$n yeni ürünü ekle ve aktar',
                  }),
                ),
              ),
            ),
    );
  }

  Widget _tedarikciKarti() => Card(
        child: ListTile(
          leading: const Icon(Icons.local_shipping_outlined),
          title: Text(_tedarikci?.ad ?? 'Tedarikçi seç'),
          subtitle: const Text('Seçilirse bu tedarikçinin yazım şekilleri öğrenilir'),
          trailing: const Icon(Icons.chevron_right),
          onTap: _tedarikciSec,
        ),
      );

  Widget _kaynakSecimi() {
    // Tarayıcıda fotoğraf yok: metin yapıştırma tek ve ana yol olur
    if (!Config.telefonOzellikleri) {
      return ListView(padding: const EdgeInsets.all(16), children: [
        Text(
          'E-irsaliyenin metnini kopyalayıp yapıştırın; ürünler, miktarlar, fiyatlar ve son kullanma tarihleri otomatik okunur. '
          'Okunanları kaydetmeden önce kontrol edebilirsiniz.',
          style: TextStyle(color: Renk.soluk),
        ),
        const SizedBox(height: 16),
        _tedarikciKarti(),
        const SizedBox(height: 16),
        FilledButton.icon(
          icon: const Icon(Icons.content_paste),
          label: const Text('İrsaliye metnini yapıştır'),
          onPressed: _metindan,
        ),
      ]);
    }
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text(
        'İrsaliyenin fotoğrafını çekin; ürünler, miktarlar, fiyatlar ve son kullanma tarihleri otomatik okunur. '
        'Okunanları kaydetmeden önce kontrol edebilirsiniz.',
        style: TextStyle(color: Renk.soluk),
      ),
      const SizedBox(height: 16),
      _tedarikciKarti(),
      const SizedBox(height: 16),
      FilledButton.icon(
        icon: const Icon(Icons.photo_camera_outlined),
        label: const Text('Fotoğraf Çek'),
        onPressed: () => _fotograftan(ImageSource.camera),
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        icon: const Icon(Icons.photo_library_outlined),
        label: const Text('Galeriden Seç'),
        onPressed: () => _fotograftan(ImageSource.gallery),
      ),
      const SizedBox(height: 8),
      TextButton.icon(
        icon: const Icon(Icons.content_paste),
        label: const Text('İrsaliye metnini yapıştır'),
        onPressed: _metindan,
      ),
    ]);
  }

  Widget _kontrol() {
    final satirlar = _satirlar!;
    final otomatik = satirlar.where((s) => s.otomatik).length;
    final eksik = satirlar.where((s) => s.dahil && s.urun == null).length;
    return ListView(padding: const EdgeInsets.all(16), children: [
      _tedarikciKarti(),
      const SizedBox(height: 8),
      Text(
        'Okunan ${satirlar.length} satırdan $otomatik tanesi otomatik eşleşti.'
        '${eksik > 0 ? ' Sarı satırlar kayıtlı değil: varsa ürünü seçin, yoksa aşağıdaki düğmeyle yeni ürün olarak ekleyin.' : ''}',
        style: TextStyle(color: Renk.soluk),
      ),
      const SizedBox(height: 8),
      for (final s in satirlar) _SatirKarti(satir: s, onUrunSec: () => _urunDegistir(s), onKoli: () => _koliSor(s), onDahil: (v) => setState(() => s.dahil = v)),
    ]);
  }
}

class _SatirKarti extends StatelessWidget {
  const _SatirKarti({required this.satir, required this.onUrunSec, required this.onKoli, required this.onDahil});

  final _Satir satir;
  final VoidCallback onUrunSec;
  final VoidCallback onKoli;
  final ValueChanged<bool> onDahil;

  @override
  Widget build(BuildContext context) {
    final r = satir.okunan;
    final eksik = satir.urun == null;
    final (etiket, renk, zemin) = switch (satir) {
      _Satir(urun: null) => ('kayıtlı değil', Renk.sari, Renk.sariAcik),
      _Satir(elleDuzeltildi: true) => ('elle seçildi', Renk.ana, Renk.anaAcik),
      _Satir(ogrenilmis: true) => ('öğrenildi', Renk.ana, Renk.anaAcik),
      _ => ('%${(satir.skor * 100).round()}', Renk.ana, Renk.anaAcik),
    };
    final birim = switch (r.birim) {
      IrsaliyeBirimi.adet => 'ad',
      IrsaliyeBirimi.kg => 'kg',
      IrsaliyeBirimi.lt => 'lt',
      IrsaliyeBirimi.koli => 'koli',
    };
    final t = r.skt;
    return Opacity(
      opacity: satir.dahil ? 1 : .45,
      child: Card(
        color: satir.dahil && eksik ? Renk.sariAcik : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 4, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: InkWell(
                  onTap: onUrunSec,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      satir.urun?.ad ?? (satir.oneri != null ? '${urunAdiOner(r)} · yeni (öneri: ${satir.oneri!.ad}) ▾' : '${urunAdiOner(r)} · yeni ▾'),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: zemin, borderRadius: BorderRadius.circular(6)),
                child: Text(etiket, style: TextStyle(color: renk, fontSize: 11, fontWeight: FontWeight.w600)),
              ),
              Checkbox(value: satir.dahil, onChanged: (v) => onDahil(v ?? true)),
            ]),
            Text('“${r.urunAdi}”', style: TextStyle(color: Renk.soluk, fontSize: 12)),
            Text(
              [
                '${miktar(r.miktar)} $birim',
                if (r.birimFiyat != null) '× ${para(r.birimFiyat!)}',
                if (r.tutar != null) '= ${para(r.tutar!)}',
                if (t != null) 'SKT ${t.day.toString().padLeft(2, '0')}.${t.month.toString().padLeft(2, '0')}.${t.year}',
              ].join('  '),
              style: const TextStyle(fontSize: 13),
            ),
            if (r.birim == IrsaliyeBirimi.koli)
              TextButton(
                style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
                onPressed: onKoli,
                child: Text(satir.koliAdedi == null ? 'Kolide kaç adet var?' : '1 koli = ${miktar(satir.koliAdedi!)} adet'),
              ),
          ]),
        ),
      ),
    );
  }
}

class _MetinPenceresi extends StatefulWidget {
  const _MetinPenceresi();

  @override
  State<_MetinPenceresi> createState() => _MetinPenceresiState();
}

class _MetinPenceresiState extends State<_MetinPenceresi> {
  final _metin = TextEditingController();

  @override
  void dispose() {
    _metin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('İrsaliye metni'),
      content: SizedBox(
        width: 480,
        child: TextField(
          controller: _metin,
          autofocus: true,
          minLines: 6,
          maxLines: 14,
          decoration: const InputDecoration(hintText: 'Her ürün bir satırda, ör.\nGÜNLÜK SÜT 1 LT  24 AD  30,00  720,00'),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
        TextButton(onPressed: () => Navigator.pop(context, _metin.text), child: const Text('Oku')),
      ],
    );
  }
}

class _KoliPenceresi extends StatefulWidget {
  const _KoliPenceresi({required this.ad, this.baslangic});
  final String ad;
  final double? baslangic;

  @override
  State<_KoliPenceresi> createState() => _KoliPenceresiState();
}

class _KoliPenceresiState extends State<_KoliPenceresi> {
  late final _adet = TextEditingController(text: sayiYaz(widget.baslangic));
  String? _hata;

  @override
  void dispose() {
    _adet.dispose();
    super.dispose();
  }

  void _tamam() {
    final a = sayiOku(_adet.text);
    if (a == null || a <= 0) return setState(() => _hata = 'Adet girin');
    Navigator.pop(context, a);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.ad),
        content: TextField(
          controller: _adet,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: 'Bir kolide kaç adet var?', errorText: _hata),
          onSubmitted: (_) => _tamam(),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
          FilledButton(onPressed: _tamam, child: const Text('Tamam')),
        ],
      );
}

/// İrsaliyeden açılacak ürün kartı
class _YeniUrun {
  _YeniUrun(this.satirlar, this.ad);
  final List<_Satir> satirlar;
  String ad;
  double? satisFiyati;
}

/// Eşleşmeyen satırlar ürün olarak eklenmeden önce ad ve satış fiyatı kontrol edilir
class _YeniUrunler extends StatefulWidget {
  const _YeniUrunler({required this.urunler, required this.satisFiyati});
  final List<_YeniUrun> urunler;
  final bool satisFiyati;

  @override
  State<_YeniUrunler> createState() => _YeniUrunlerState();
}

class _YeniUrunlerState extends State<_YeniUrunler> {
  late final _adlar = [for (final u in widget.urunler) TextEditingController(text: u.ad)];
  late final _fiyatlar = [for (final _ in widget.urunler) TextEditingController()];
  double _kdv = 1;
  String? _hata;

  @override
  void dispose() {
    for (final c in [..._adlar, ..._fiyatlar]) {
      c.dispose();
    }
    super.dispose();
  }

  void _ekle() {
    for (final (i, u) in widget.urunler.indexed) {
      final ad = _adlar[i].text.trim(), fiyat = _fiyatlar[i].text.trim();
      if (ad.isEmpty) return setState(() => _hata = '${i + 1}. ürünün adını yazın');
      final f = fiyat.isEmpty ? null : sayiOku(fiyat);
      if (fiyat.isNotEmpty && (f == null || f < 0)) return setState(() => _hata = '$ad: satış fiyatını kontrol edin');
      u
        ..ad = ad
        ..satisFiyati = f;
    }
    Navigator.pop(context, (widget.urunler, _kdv));
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        height: MediaQuery.sizeOf(context).height * .85,
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('${widget.urunler.length} yeni ürün', style: Theme.of(context).textTheme.titleMedium),
            Text(
              'Adları kontrol edin. ${widget.satisFiyati ? 'Satış fiyatını şimdi ya da sonra ürün kartından yazabilirsiniz.' : ''}',
              style: TextStyle(color: Renk.soluk),
            ),
            const SizedBox(height: 8),
            Expanded(
              // Kaydırılınca ekrandan çıkan alanlar da korunsun
              child: ListView(cacheExtent: 20000, children: [
                for (final (i, u) in widget.urunler.indexed)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: _adlar[i],
                          decoration: InputDecoration(
                            labelText: 'Ürün ${i + 1}',
                            helperText: u.satirlar.first.okunan.birimFiyat == null
                                ? null
                                : 'alış ${para(u.satirlar.first.okunan.birimFiyat!)}${u.satirlar.first.okunan.birim == IrsaliyeBirimi.koli ? ' / koli' : ''}',
                          ),
                        ),
                      ),
                      if (widget.satisFiyati) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: _fiyatlar[i],
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: const InputDecoration(labelText: 'Satış (₺)', helperText: ''),
                          ),
                        ),
                      ],
                    ]),
                  ),
                const SizedBox(height: 8),
                const Text('KDV oranı (hepsi için)', style: TextStyle(fontWeight: FontWeight.w600)),
                KdvSecimi(oran: _kdv, onSecim: (o) => setState(() => _kdv = o)),
              ]),
            ),
            if (_hata != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(_hata!, style: TextStyle(color: Renk.kirmizi))),
            FilledButton(onPressed: _ekle, child: const Text('Ürünleri ekle')),
          ]),
        ),
      );
}
