import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/hata.dart';
import '../../core/kimlik.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import '../../shared/geri_don.dart';
import '../../shared/masaustu.dart';
import '../../shared/geri_al.dart';
import '../../shared/tarih_araligi.dart';
import '../../shared/yenile.dart';
import '../cari/cari.dart';
import '../cari/cari_deposu.dart';
import '../oturum/oturum.dart';
import '../oturum/profil.dart';
import '../urun/urun.dart';
import '../urun/urun_deposu.dart';
import '../stok/stok.dart';
import '../stok/stok_deposu.dart';
import '../stok/urun_arama_alani.dart';
import 'barkod.dart';
import 'barkod_tarayici.dart';
import 'islem.dart';
import 'islem_deposu.dart';
import 'islem_pencereleri.dart';

/// Satış ve alış ("Mal Geldi") ekranı. İki adım:
///   1) Ürün seçimi: barkod, arama, sık kullanılanlar, kategori — ya da "sadece tutar gir"
///   2) Ödeme: cari, ödeme yöntemi, kısmi ödeme, vade
class IslemEkrani extends ConsumerStatefulWidget {
  const IslemEkrani({super.key, required this.tip, this.cariId, this.taslak});

  final IslemTip tip;

  /// İrsaliyeden okunan veya tekrarlanan işlemin bilgileri
  final IslemTaslagi? taslak;

  /// Cari detayından gelindiyse ödeme adımında önceden seçili cari
  final String? cariId;

  @override
  ConsumerState<IslemEkrani> createState() => _IslemEkraniState();
}

const _sikKullanilan = '_sik';
const _tumu = '_tumu';

class _IslemEkraniState extends ConsumerState<IslemEkrani> {
  // 1. adım
  int _adim = 0;
  List<SepetKalemi> _sepet = [];
  final _arama = TextEditingController();
  String _filtre = _sikKullanilan;
  bool _urunsuz = false;

  /// Ödeme yöntemini kullanıcı seçtiyse müşteri seçilince değiştirilmez
  bool _yontemElle = false;

  // 2. adım
  Cari? _cari;
  int _cariVadeGun = 0;
  OdemeYontemi _yontem = OdemeYontemi.nakit;
  final _odenen = TextEditingController();
  final _iskonto = TextEditingController();
  final _tutar = TextEditingController();
  final _aciklama = TextEditingController();
  DateTime? _vade;
  bool _vadeElle = false;
  bool _kaydediliyor = false;

  /// Alınan/ödenen tutarı kullanıcı elle değiştirmediyse toplamı izler
  bool _odenenElle = false;

  /// Bağlantı kopup "Kaydet"e yeniden basılırsa aynı işlem iki kez yazılmasın
  final _istekId = yeniKimlik();

  bool get _satis => widget.tip == IslemTip.satis;

  @override
  void initState() {
    super.initState();
    _sepet = [...?widget.taslak?.sepet];
    final tutar = widget.taslak?.urunsuzTutar;
    if (tutar != null) {
      _urunsuz = true;
      _adim = 1;
      _tutar.text = sayiYaz(tutar);
      // Cari varsa veresiye, yoksa tamamı peşin önerilir; kullanıcı değiştirebilir
      _yontem = widget.cariId != null ? OdemeYontemi.veresiye : OdemeYontemi.nakit;
      _odenen.text = sayiYaz(tutar);
    }
    if (widget.cariId != null) _onSeciliCariyiYukle();
  }

  Future<void> _onSeciliCariyiYukle() async {
    final cariler = await ref.read(cariListesiProvider.future);
    final c = cariler.where((c) => c.id == widget.cariId).firstOrNull;
    if (c != null && mounted) await _cariyiSec(c);
  }

  @override
  void dispose() {
    for (final c in [_arama, _odenen, _iskonto, _tutar, _aciklama]) {
      c.dispose();
    }
    super.dispose();
  }

  // ---------------------------------------------------------------- 1. adım

  bool _fiyatGorunur(Rol rol) => _satis ? rol.satisFiyatiGorur : true; // alış fiyatını irsaliyeden depocu da girer

  /// Malzeme satılmaz, kendi üretilen ürün alınmaz
  bool _islemeUygun(Urun u) => u.tur != (_satis ? UrunTur.malzeme : UrunTur.uretim);

  double _varsayilanFiyat(Urun u) => (_satis ? u.satisFiyati : u.alisFiyati) ?? 0;

  Future<void> _urunEkle(Urun urun, {double? miktar}) async {
    final rol = ref.read(profilProvider).value!.rol;
    final eklenecek = miktar ?? 1;
    // Alışta miktar, fiyat ve SKT hep sorulur; satışta tartılı ürün dışında doğrudan eklenir
    final sor = !_satis || (urun.birim != Birim.adet && miktar == null);
    if (!sor) {
      setState(() => _sepet = sepeteEkle(_sepet, urun, eklenecek, _varsayilanFiyat(urun)));
      return;
    }
    final sonuc = await kalemDuzenle(
      context,
      kalem: SepetKalemi(urun: urun, miktar: eklenecek, birimFiyat: _varsayilanFiyat(urun)),
      tip: widget.tip,
      fiyatGorunur: _fiyatGorunur(rol),
    );
    final kalem = sonuc?.$1;
    if (kalem != null) setState(() => _sepet = [..._sepet, kalem]);
  }

  Future<void> _kalemDuzenle(int i) async {
    final rol = ref.read(profilProvider).value!.rol;
    final sonuc = await kalemDuzenle(context, kalem: _sepet[i], tip: widget.tip, fiyatGorunur: _fiyatGorunur(rol));
    if (sonuc == null) return;
    setState(() {
      final (kalem, kaldir) = sonuc;
      _sepet = [
        for (var j = 0; j < _sepet.length; j++)
          if (j != i) _sepet[j] else if (!kaldir && kalem != null) kalem,
      ];
    });
  }

  Future<void> _barkodTara() async {
    final kod = await BarkodTarayici.ac(context);
    if (kod != null) await _barkodIsle(kod);
  }

  Future<void> _barkodIsle(String kod, {bool elle = false}) async {
    try {
      final harita = await ref.read(barkodHaritasiProvider.future);
      final urunler = await ref.read(urunListesiProvider.future);
      final sonuc = barkodCoz(kod, harita);
      final urun = sonuc == null ? null : urunler.where((u) => u.id == sonuc.urunId).firstOrNull;
      if (!mounted) return;
      if (urun == null) {
        // Barkod kayıtlı ama ürün listede yoksa ürün arşivlenmiştir
        if (sonuc != null) return bildir(context, 'Bu barkod arşivlenmiş bir ürüne ait', hata: true);
        if (elle && !barkodGecerli(kod)) return bildir(context, barkodBulunamadi, hata: true);
        // Ürün oluşturulduysa / bağlandıysa sepete ekle
        if (await bilinmeyenBarkodEkle(context, ref, kod) && mounted) await _barkodIsle(kod);
        return;
      }
      if (!_islemeUygun(urun)) {
        return bildir(context, '${urun.ad}: ${urun.tur == UrunTur.malzeme ? 'malzeme satılamaz' : 'kendi üretiminiz için alış girilmez'}', hata: true);
      }
      _arama.clear();
      await _urunEkle(urun, miktar: sonuc!.miktar);
    } catch (e) {
      if (mounted) bildir(context, hataMesaji(e), hata: true);
    }
  }

  void _aramaGonder(String metin) {
    // Rakamlardan oluşan uzun bir giriş barkod olarak yorumlanır (elle barkod yazma)
    if (RegExp(r'^\d{7,14}$').hasMatch(metin.trim())) _barkodIsle(metin.trim(), elle: true);
  }

  // ---------------------------------------------------------------- 2. adım

  double get _araToplam => _urunsuz ? (sayiOku(_tutar.text) ?? 0) : sepetToplami(_sepet);
  double get _iskontoTutar => sayiOku(_iskonto.text) ?? 0;
  double get _genelToplam => _araToplam - _iskontoTutar;
  double get _odenenTutar => _yontem == OdemeYontemi.veresiye ? 0 : (sayiOku(_odenen.text) ?? 0);
  double get _kalan => _genelToplam - _odenenTutar;

  void _odemeyeGec({bool urunsuz = false}) {
    setState(() {
      _urunsuz = urunsuz;
      _adim = 1;
      _odenenElle = false;
      _odenen.text = _genelToplam > 0 ? sayiYaz(_genelToplam) : '';
      // Müşteri yoksa perakendedir; veresiye ancak müşteriye yazılabilir
      _yontem = urunsuz && _satis && _cari != null ? OdemeYontemi.veresiye : OdemeYontemi.nakit;
      _yontemElle = false;
    });
  }

  void _toplamDegisti() => setState(() {
        if (!_odenenElle) _odenen.text = _genelToplam > 0 ? sayiYaz(_genelToplam) : '';
      });

  void _yontemSec(OdemeYontemi y) => setState(() {
        _yontemElle = true;
        _yontem = y;
        if (y != OdemeYontemi.veresiye && (sayiOku(_odenen.text) ?? 0) == 0) _odenen.text = sayiYaz(_genelToplam);
      });

  Future<void> _cariSec() async {
    final secilen = await cariSec(context, widget.tip.cariTipi);
    if (secilen == null) return;
    // Tutar girip müşteri seçmek neredeyse hep veresiyedir
    if (_urunsuz && _satis && !_yontemElle && !_odenenElle) _yontem = OdemeYontemi.veresiye;
    await _cariyiSec(secilen);
  }

  Future<void> _cariyiSec(Cari secilen) async {
    setState(() => _cari = secilen);
    try {
      final tam = await ref.read(cariDeposuProvider).cari(secilen.id!);
      if (!mounted) return;
      setState(() {
        _cariVadeGun = tam.varsayilanVadeGun;
        if (!_vadeElle) _vade = _varsayilanVade();
      });
    } catch (_) {
      // Vade önerisi yapılamazsa kullanıcı elle seçebilir
    }
  }

  DateTime? _varsayilanVade() {
    if (_cariVadeGun <= 0) return null;
    final b = DateTime.now();
    return DateTime(b.year, b.month, b.day + _cariVadeGun);
  }

  Future<void> _vadeSec() async {
    final simdi = DateTime.now();
    final secilen = await showDatePicker(
      context: context,
      initialDate: sinirla(_vade ?? simdi.add(const Duration(days: 15)), simdi, simdi.add(const Duration(days: 365 * 5))),
      firstDate: simdi,
      lastDate: simdi.add(const Duration(days: 365 * 5)),
      helpText: 'Vade tarihi',
    );
    if (secilen != null) {
      setState(() {
        _vade = secilen;
        _vadeElle = true;
      });
    }
  }

  String? _odemeHatasi() {
    if (_urunsuz && _araToplam <= 0) return 'Tutar girin';
    if (_iskontoTutar < 0 || _iskontoTutar > _araToplam) return 'İskonto toplamdan büyük olamaz';
    if (_odenenTutar < 0) return 'Ödenen tutar negatif olamaz';
    if (_odenenTutar > _genelToplam + 0.001) return 'Ödenen tutar toplamdan büyük olamaz';
    if (_kalan > 0.001 && _cari == null) {
      return _satis
          ? 'Veresiye için müşteri seçin. Müşteri seçilmeyen satışta tutarın tamamı alınmalı.'
          : 'Borç yazmak için tedarikçi seçin ya da tutarın tamamını ödeyin.';
    }
    return null;
  }

  Future<void> _kaydet() async {
    final hata = _odemeHatasi();
    if (hata != null) return bildir(context, hata, hata: true);
    setState(() => _kaydediliyor = true);
    try {
      final id = await ref.read(islemDeposuProvider).kaydet(islemJson(
            tip: widget.tip,
            sepet: _urunsuz ? const [] : _sepet,
            urunsuzTutar: _urunsuz ? _araToplam : null,
            cariId: _cari?.id,
            yontem: _yontem,
            odenen: _odenenTutar,
            vade: _kalan > 0.001 ? _vade : null,
            iskontoTutar: _iskontoTutar,
            aciklama: _aciklama.text,
            istekId: _istekId,
          ));
      verileriYenile(ref);
      if (!mounted) return;
      final mesaj = '${widget.tip.baslik} kaydedildi · ${para(_genelToplam)}';
      ref.read(profilProvider).value!.rol.yapar(Yetki.iptal)
          ? bildirGeriAl(context, mesaj, (kap) => kap.read(islemDeposuProvider).iptalEt(id, 'Hemen geri alındı'))
          : bildir(context, mesaj);
      context.geriDon();
    } catch (e) {
      if (mounted) bildir(context, hataMesaji(e), hata: true);
    } finally {
      if (mounted) setState(() => _kaydediliyor = false);
    }
  }

  // ---------------------------------------------------------------- arayüz

  Future<bool> _cikisOnayi() async {
    if (_sepet.isEmpty && !_urunsuz) return true;
    final onay = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('İşlemden çıkılsın mı?'),
        content: const Text('Girilen bilgiler kaydedilmeyecek.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Devam et')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Çık')),
        ],
      ),
    );
    return onay ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final rol = ref.watch(profilProvider).value!.rol;
    final iskelet = Scaffold(
      appBar: AppBar(
        // Sayfa adresle açıldıysa geri okuyla ürün adımına dönülebilsin
        leading: _adim == 1
            ? BackButton(
                onPressed: () => setState(() {
                  _adim = 0;
                  _urunsuz = false;
                }),
              )
            : null,
        title: Text(widget.tip.baslik),
        actions: [Padding(padding: const EdgeInsets.only(right: 16), child: Center(child: Text('${_adim + 1} / 2')))],
      ),
      body: _adim == 0 ? _urunAdimi(rol) : _odemeAdimi(),
      bottomNavigationBar: masaustu(context) && _adim == 0
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: _ilerlemeDugmesi(),
              ),
            ),
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (cikti, _) async {
        if (cikti) return;
        if (_adim == 1) {
          return setState(() {
            _adim = 0;
            _urunsuz = false;
          });
        }
        if (await _cikisOnayi() && context.mounted) context.geriDon();
      },
      // Masaüstünde ürün adımı iki sütunludur (düğme sepetin altında); ödeme adımı ortada durur
      child: _adim == 0 ? iskelet : DarSayfa(child: iskelet),
    );
  }

  Widget _ilerlemeDugmesi() => _adim == 0
      ? FilledButton(
          onPressed: _sepet.isEmpty ? null : _odemeyeGec,
          child: Text(_sepet.isEmpty ? 'Ürün ekleyin' : 'Devam · ${para(sepetToplami(_sepet))}'),
        )
      : FilledButton(
          onPressed: _kaydediliyor ? null : _kaydet,
          child: _kaydediliyor
              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
              : Text(widget.tip.kaydetEtiketi),
        );

  Widget _urunAdimi(Rol rol) {
    final urunler = ref.watch(urunListesiProvider);
    final kategoriler = ref.watch(kategorilerProvider).value ?? const <Kategori>[];
    final lotlar = ref.watch(acikLotlarProvider).value ?? const <String, List<Lot>>{};
    // Barkod haritasını önceden yükle; ilk okutma beklemesin
    ref.watch(barkodHaritasiProvider);

    return AsyncGorunum(
      deger: urunler,
      tekrarDene: () => ref.invalidate(urunListesiProvider),
      veri: (hepsi) {
        final liste = hepsi.where(_islemeUygun).toList();
        final aranan = metinSade(_arama.text);
        final sikVar = liste.any((u) => u.sikKullanilan);
        final filtre = (_filtre == _sikKullanilan && !sikVar) ? _tumu : _filtre;
        final gorunen = liste.where((u) {
          if (aranan.isNotEmpty) return metinSade(u.ad).contains(aranan);
          if (filtre == _sikKullanilan) return u.sikKullanilan;
          if (filtre == _tumu) return true;
          return u.kategoriId == filtre;
        }).take(40).toList();

        final urunBolumu = <Widget>[
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _arama,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: 'Ürün ara veya barkod yaz',
                    suffixIcon: _arama.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Temizle',
                            icon: const Icon(Icons.close),
                            onPressed: () => setState(_arama.clear),
                          ),
                  ),
                  onChanged: (_) => setState(() {}),
                  onSubmitted: _aramaGonder,
                ),
              ),
              if (Config.telefonOzellikleri) ...[
                const SizedBox(width: 8),
                IconButton.filled(
                  tooltip: 'Kamerayla barkod okut',
                  iconSize: 28,
                  style: IconButton.styleFrom(minimumSize: const Size(52, 52)),
                  onPressed: _barkodTara,
                  icon: const Icon(Icons.qr_code_scanner),
                ),
              ],
            ]),
            if (!_satis && _sepet.isEmpty) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                icon: Icon(Config.telefonOzellikleri ? Icons.document_scanner_outlined : Icons.content_paste),
                label: Text(Config.telefonOzellikleri ? 'İrsaliyeden oku (yapay zeka)' : 'İrsaliye metnini yapıştır'),
                onPressed: () => context.pushReplacement('/irsaliye'),
              ),
            ],
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                if (sikVar) _Cip('Sık kullanılan', filtre == _sikKullanilan, () => setState(() => _filtre = _sikKullanilan)),
                _Cip('Tümü', filtre == _tumu, () => setState(() => _filtre = _tumu)),
                for (final k in kategoriler) _Cip(k.ad, filtre == k.id, () => setState(() => _filtre = k.id)),
              ]),
            ),
            const SizedBox(height: 4),
            if (gorunen.isEmpty)
              Padding(
                padding: EdgeInsets.all(16),
                child: Text('Ürün bulunamadı', textAlign: TextAlign.center, style: TextStyle(color: Renk.soluk)),
              ),
            for (final u in gorunen)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(u.ad, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(sktOzeti(u, lotlar[u.id]),
                    style: TextStyle(
                        color: (_satis && u.stokTutulur && (u.stok <= 0 || (lotlar[u.id]?.firstOrNull?.sktGecti ?? false)))
                            ? Renk.kirmizi
                            : Renk.soluk)),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (_fiyatGorunur(rol) && _varsayilanFiyat(u) > 0)
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 96),
                      child: FittedBox(fit: BoxFit.scaleDown, child: Text(para(_varsayilanFiyat(u)))),
                    ),
                  const SizedBox(width: 8),
                  Icon(Icons.add_circle, color: Renk.ana),
                ]),
                onTap: () => _urunEkle(u),
              ),
        ];
        final sepetBolumu = <Widget>[
            Row(children: [
              Expanded(
                child: Text('Sepet (${_sepet.length})', overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
              if (_sepet.isNotEmpty)
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(para(sepetToplami(_sepet)), style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ),
            ]),
            if (_sepet.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  _satis ? 'Ürün okutun veya listeden seçin.' : 'Gelen ürünleri okutun veya listeden seçin.',
                  style: TextStyle(color: Renk.soluk),
                ),
              ),
            for (var i = 0; i < _sepet.length; i++) _SepetSatiri(kalem: _sepet[i], tip: widget.tip, onTap: () => _kalemDuzenle(i)),
            if (_satis)
              for (final u in stokUyarilari(_sepet))
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(u, style: TextStyle(color: Renk.kirmizi, fontWeight: FontWeight.w600)),
                ),
        ];
        final urunsuzDevam = Center(
          child: TextButton(
            onPressed: () => _odemeyeGec(urunsuz: true),
            child: const Text('Ürün seçmeden devam: sadece tutar gir'),
          ),
        );

        if (masaustu(context)) {
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(24, 4, 12, 24), children: urunBolumu)),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 24, 24),
              child: SizedBox(
                width: 380,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Expanded(child: ListView(children: sepetBolumu)),
                      urunsuzDevam,
                      const SizedBox(height: 8),
                      _ilerlemeDugmesi(),
                    ]),
                  ),
                ),
              ),
            ),
          ]);
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          children: [
            ...urunBolumu,
            const Divider(height: 32),
            ...sepetBolumu,
            const SizedBox(height: 8),
            urunsuzDevam,
          ],
        );
      },
    );
  }

  Widget _odemeAdimi() {
    final hata = _odemeHatasi();
    final odenenEtiketi = _satis ? 'Alınan' : 'Ödenen';
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_urunsuz) ...[
          TextField(
            controller: _tutar,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
            decoration: const InputDecoration(labelText: 'Tutar (₺)'),
            onChanged: (_) => _toplamDegisti(),
          ),
          const SizedBox(height: 12),
        ] else
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                Text('${_sepet.length} kalem', style: TextStyle(color: Renk.soluk)),
                const SizedBox(width: 12),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(para(_genelToplam), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            leading: Icon(_satis ? Icons.person_outline : Icons.local_shipping_outlined),
            title: Text(_cari?.ad ?? (_satis ? 'Perakende satış' : '${widget.tip.cariTipi.etiket} seç')),
            subtitle: Text(_cari == null
                ? (_satis ? 'Veresiye için dokunup müşteri seçin' : 'Seçmezseniz tutarın tamamı ödenmelidir')
                : 'Mevcut bakiye: ${para(_cari!.bakiye.abs())}${_cari!.bakiye < 0 ? ' (borcumuz)' : ''}'),
            trailing: _cari == null
                ? const Icon(Icons.chevron_right)
                : IconButton(
                    tooltip: 'Seçimi kaldır',
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(() {
                      _cari = null;
                      // Müşterisiz veresiye olmaz
                      if (_yontem == OdemeYontemi.veresiye) {
                        _yontem = OdemeYontemi.nakit;
                        _odenen.text = sayiYaz(_genelToplam);
                      }
                      _yontemElle = false;
                      _vade = null;
                      _cariVadeGun = 0;
                    }),
                  ),
            onTap: _cariSec,
          ),
        ),
        const SizedBox(height: 16),
        const Text('Ödeme', style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        SegmentedButton<OdemeYontemi>(
          showSelectedIcon: false,
          segments: [for (final y in OdemeYontemi.values) ButtonSegment(value: y, label: Text(y.etiket))],
          selected: {_yontem},
          onSelectionChanged: (s) => _yontemSec(s.first),
        ),
        if (_yontem != OdemeYontemi.veresiye) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _odenen,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: '$odenenEtiketi tutar (₺)',
              helperText: 'Bir kısmı ödendiyse ödenen kadarını yazın',
            ),
            onChanged: (_) => setState(() => _odenenElle = true),
          ),
        ],
        if (_kalan > 0.001 && _genelToplam > 0) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Renk.sariAcik, borderRadius: BorderRadius.circular(12)),
            child: Text(
              _satis ? 'Kalan ${para(_kalan)} müşterinin borcuna yazılacak' : 'Kalan ${para(_kalan)} tedarikçiye borç olarak yazılacak',
              style: TextStyle(color: Renk.sari, fontWeight: FontWeight.w500),
            ),
          ),
          if (_cari != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event),
              title: const Text('Vade'),
              trailing: Text(_vade == null ? 'Belirtilmedi' : tarihBicimi.format(_vade!),
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              onTap: _vadeSec,
            ),
        ],
        const SizedBox(height: 12),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('İskonto ve açıklama'),
          children: [
            TextField(
              controller: _iskonto,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Toplamdan iskonto (₺)'),
              onChanged: (_) => _toplamDegisti(),
            ),
            const SizedBox(height: 12),
            TextField(controller: _aciklama, decoration: const InputDecoration(labelText: 'Açıklama')),
            const SizedBox(height: 8),
          ],
        ),
        if (hata != null && (!_urunsuz || _tutar.text.isNotEmpty)) ...[
          const SizedBox(height: 8),
          Text(hata, style: TextStyle(color: Renk.kirmizi)),
        ],
      ],
    );
  }
}

class _Cip extends StatelessWidget {
  const _Cip(this.etiket, this.secili, this.onTap);
  final String etiket;
  final bool secili;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(label: Text(etiket), selected: secili, onSelected: (_) => onTap()),
      );
}

class _SepetSatiri extends StatelessWidget {
  const _SepetSatiri({required this.kalem, required this.tip, required this.onTap});

  final SepetKalemi kalem;
  final IslemTip tip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final u = kalem.urun;
    final sktEksik = tip == IslemTip.alis && u.sktTakibi && kalem.skt == null;
    final fiyatEksik = kalem.birimFiyat == 0;
    final detay = [
      '${miktar(kalem.miktar)} ${u.birim.kisa} × ${para(kalem.birimFiyat)}',
      if (kalem.iskontoOrani > 0) '%${sayiYaz(kalem.iskontoOrani)} iskonto',
      if (kalem.skt != null) 'SKT ${tarihBicimi.format(kalem.skt!)}',
    ].join(' · ');
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: onTap,
      title: Text(u.ad),
      subtitle: Text.rich(TextSpan(children: [
        TextSpan(text: detay),
        if (sktEksik) TextSpan(text: '\nSKT girilmedi', style: TextStyle(color: Renk.sari)),
        if (fiyatEksik) TextSpan(text: '\nFiyat girilmedi', style: TextStyle(color: Renk.sari)),
      ])),
      trailing: Text(para(kalem.satirToplam), style: const TextStyle(fontWeight: FontWeight.w700)),
    );
  }
}
