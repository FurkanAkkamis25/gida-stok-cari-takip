import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/hata.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import '../../shared/geri_al.dart';
import '../../shared/geri_don.dart';
import '../../shared/yenile.dart';
import '../islem/islem_deposu.dart';
import '../oturum/oturum.dart';
import '../oturum/profil.dart';
import '../stok/stok.dart';
import '../stok/stok_deposu.dart';
import '../uretim/uretim.dart';
import 'kdv_secimi.dart';
import 'urun.dart';
import 'urun_deposu.dart';


/// Ürün kartı: yeni ürün ekleme ve düzenleme.
/// Yeni ürünü her rol ekleyebilir; mevcut ürünü yalnızca yönetici değiştirebilir.
class UrunFormuEkrani extends ConsumerStatefulWidget {
  const UrunFormuEkrani({super.key, this.urunId, this.barkod});

  final String? urunId;

  /// Tanınmayan barkod okutulduğunda formu bu barkodla açmak için
  final String? barkod;

  @override
  ConsumerState<UrunFormuEkrani> createState() => _UrunFormuEkraniState();
}

class _UrunFormuEkraniState extends ConsumerState<UrunFormuEkrani> {
  final _form = GlobalKey<FormState>();
  final _ad = TextEditingController();
  final _alis = TextEditingController();
  final _satis = TextEditingController();
  final _kritik = TextEditingController(text: '0');

  String? _kategoriId;
  Birim _birim = Birim.adet;
  double _kdv = 1;
  bool _sktTakibi = true;
  bool _sikKullanilan = false;
  double _stok = 0;

  /// Kartın açıldığı hali; güncelleme ve silme geri alınırken kullanılır
  Urun? _eski;
  List<UrunBarkod> _eskiBarkodlar = const [];
  UrunTur _tur = UrunTur.alsat;
  bool _aktif = true;
  List<UrunBarkod> _barkodlar = [];
  final List<String> _silinenBarkodlar = [];

  late final Future<void> _yukleme;
  bool _kaydediliyor = false;

  bool get _yeni => widget.urunId == null;

  @override
  void initState() {
    super.initState();
    if (widget.barkod != null) _barkodlar = [UrunBarkod(barkod: widget.barkod!)];
    _yukleme = _yeni ? Future.value() : _yukle();
  }

  Future<void> _yukle() async {
    final depo = ref.read(urunDeposuProvider);
    final (u, barkodlar) = await (depo.urun(widget.urunId!), depo.barkodlar(widget.urunId!)).wait;
    _eski = u;
    _eskiBarkodlar = barkodlar;
    _ad.text = u.ad;
    _alis.text = sayiYaz(u.alisFiyati);
    _satis.text = sayiYaz(u.satisFiyati);
    _kritik.text = sayiYaz(u.kritikStok);
    _kategoriId = u.kategoriId;
    _birim = u.birim;
    _kdv = u.kdvOrani;
    _sktTakibi = u.sktTakibi;
    _sikKullanilan = u.sikKullanilan;
    _stok = u.stok;
    _aktif = u.aktif;
    _tur = u.tur;
    _barkodlar = barkodlar;
  }

  @override
  void dispose() {
    for (final c in [_ad, _alis, _satis, _kritik]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _kaydet(Profil profil) async {
    if (!_form.currentState!.validate()) return bildir(context, 'Eksik veya hatalı alanları düzeltin', hata: true);
    setState(() => _kaydediliyor = true);
    try {
      final eski = _eski;
      final eskiBarkodlar = _eskiBarkodlar;
      final id = await ref.read(urunDeposuProvider).kaydet(
            firmaId: profil.firmaId,
            urun: Urun(
              id: widget.urunId,
              ad: _ad.text,
              kategoriId: _kategoriId,
              birim: _birim,
              kdvOrani: _kdv,
              // Rolün göremediği fiyat gönderilmez, veritabanındaki değer korunur
              alisFiyati: profil.rol.alisFiyatiGorur ? (sayiOku(_alis.text) ?? 0) : null,
              satisFiyati: profil.rol.satisFiyatiGorur ? (sayiOku(_satis.text) ?? 0) : null,
              kritikStok: sayiOku(_kritik.text) ?? 0,
              sktTakibi: _sktTakibi && _tur != UrunTur.uretim,
              sikKullanilan: _sikKullanilan,
              tur: _tur,
              turYaz: _turGorunur,
            ),
            barkodlar: _barkodlar,
            silinenBarkodlar: _silinenBarkodlar,
          );
      _listeleriYenile();
      if (!mounted) return;
      if (eski == null) {
        bildir(context, 'Ürün eklendi');
      } else {
        bildirGeriAl(context, 'Ürün güncellendi', (kap) async {
          final depo = kap.read(urunDeposuProvider);
          final simdiki = await depo.barkodlar(id);
          await depo.kaydet(
            firmaId: profil.firmaId,
            urun: eski,
            // Silinen barkodlar yeniden eklenir, yeni eklenenler kalkar
            barkodlar: [
              for (final b in eskiBarkodlar)
                if (!simdiki.any((s) => s.id == b.id)) UrunBarkod(barkod: b.barkod, carpan: b.carpan, aciklama: b.aciklama),
            ],
            silinenBarkodlar: [
              for (final s in simdiki)
                if (!eskiBarkodlar.any((b) => b.id == s.id)) s.id!,
            ],
          );
        });
      }
      context.geriDon(yedek: '/urunler');
    } catch (e) {
      if (mounted) bildir(context, hataMesaji(e), hata: true);
    } finally {
      if (mounted) setState(() => _kaydediliyor = false);
    }
  }

  void _listeleriYenile() {
    verileriYenile(ref);
    ref.invalidate(barkodHaritasiProvider);
  }

  Future<bool> _onayla(String baslik, String metin, String eylem, {bool tehlikeli = false}) async {
    final onay = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(baslik),
        content: Text(metin),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          TextButton(
            style: tehlikeli ? TextButton.styleFrom(foregroundColor: Renk.kirmizi) : null,
            onPressed: () => Navigator.pop(c, true),
            child: Text(eylem),
          ),
        ],
      ),
    );
    return onay ?? false;
  }

  Future<void> _arsivDegistir() async {
    final arsivle = _aktif;
    if (arsivle &&
        !await _onayla(
          'Ürün arşivlensin mi?',
          '${_stok != 0 ? 'Stokta ${miktar(_stok)} ${_birim.kisa} var. ' : ''}'
              'Arşivlenen ürün listelerde ve satışta görünmez. Geçmiş işlemleri korunur, '
              'istediğiniz zaman arşivden çıkarabilirsiniz.',
          'Arşivle',
        )) {
      return;
    }
    try {
      await ref.read(urunDeposuProvider).aktifligiDegistir(widget.urunId!, aktif: !arsivle);
      _listeleriYenile();
      if (!mounted) return;
      final id = widget.urunId!;
      bildirGeriAl(context, arsivle ? 'Ürün arşivlendi' : 'Ürün arşivden çıkarıldı',
          (kap) => kap.read(urunDeposuProvider).aktifligiDegistir(id, aktif: arsivle));
      context.geriDon(yedek: '/urunler');
    } catch (e) {
      if (mounted) bildir(context, hataMesaji(e), hata: true);
    }
  }

  Future<void> _sil() async {
    if (!await _onayla(
      'Ürün kalıcı olarak silinsin mi?',
      'İşlem geçmişi olan ürünler silinemez, onları arşivleyebilirsiniz.',
      'Sil',
      tehlikeli: true,
    )) {
      return;
    }
    try {
      await ref.read(urunDeposuProvider).sil(widget.urunId!);
      _listeleriYenile();
      if (!mounted) return;
      final eski = _eski!;
      final barkodlar = [for (final b in _eskiBarkodlar) UrunBarkod(barkod: b.barkod, carpan: b.carpan, aciklama: b.aciklama)];
      final firmaId = ref.read(profilProvider).value!.firmaId;
      bildirGeriAl(
        context,
        'Ürün silindi',
        (kap) => kap
            .read(urunDeposuProvider)
            .kaydet(firmaId: firmaId, urun: eski.kopya(), barkodlar: barkodlar, silinenBarkodlar: const []),
      );
      context.geriDon(yedek: '/urunler');
    } catch (e) {
      if (mounted) bildir(context, hataMesaji(e), hata: true);
    }
  }

  Future<void> _barkodEkle() async {
    final yeni = await showDialog<UrunBarkod>(context: context, builder: (_) => const _BarkodPenceresi());
    if (yeni == null) return;
    if (_barkodlar.any((b) => b.barkod == yeni.barkod)) {
      if (mounted) bildir(context, 'Bu barkod zaten listede', hata: true);
      return;
    }
    setState(() => _barkodlar = [..._barkodlar, yeni]);
  }

  void _barkodSil(UrunBarkod b) => setState(() {
        if (b.id != null) _silinenBarkodlar.add(b.id!);
        _barkodlar = _barkodlar.where((x) => x != b).toList();
      });

  bool get _degisti {
    final e = _eski ?? const Urun(ad: '');
    return _ad.text.trim() != e.ad ||
        _kategoriId != e.kategoriId ||
        _birim != e.birim ||
        _kdv != e.kdvOrani ||
        (sayiOku(_alis.text) ?? 0) != (e.alisFiyati ?? 0) ||
        (sayiOku(_satis.text) ?? 0) != (e.satisFiyati ?? 0) ||
        (sayiOku(_kritik.text) ?? 0) != e.kritikStok ||
        _tur != e.tur ||
        _silinenBarkodlar.isNotEmpty ||
        _barkodlar.any((b) => b.id == null && b.barkod != widget.barkod);
  }

  Future<void> _kategoriEkle(Profil profil) async {
    final ad = await showDialog<String>(context: context, builder: (_) => const _MetinPenceresi(baslik: 'Yeni kategori'));
    if (ad == null || ad.trim().isEmpty) return;
    try {
      final k = await ref.read(urunDeposuProvider).kategoriEkle(profil.firmaId, ad);
      ref.invalidate(kategorilerProvider);
      setState(() => _kategoriId = k.id);
    } catch (e) {
      if (mounted) bildir(context, hataMesaji(e), hata: true);
    }
  }

  /// Üretim yapmayan işletmede tür hiç sorulmaz
  bool get _turGorunur => (ref.read(uretimYaparProvider).value ?? false) || _tur != UrunTur.alsat;

  @override
  Widget build(BuildContext context) {
    ref.watch(uretimYaparProvider);
    final stokTutulur = _tur != UrunTur.uretim;
    final profil = ref.watch(profilProvider).value!;
    final duzenlenebilir = _yeni || profil.rol.yapar(Yetki.urun);
    final lotlar = _yeni ? const <Lot>[] : (ref.watch(acikLotlarProvider).value?[widget.urunId] ?? const <Lot>[]);

    return CikisOnayi(
      degisti: () => _degisti,
      child: Scaffold(
      appBar: AppBar(title: Text(_yeni ? 'Yeni Ürün' : 'Ürün Kartı')),
      body: FutureBuilder(
        future: _yukleme,
        builder: (context, durum) {
          if (durum.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (durum.hasError) return HataMesaji(mesaj: hataMesaji(durum.error!));
          return Form(
            key: _form,
            child: ListView(
              // Kaydırılınca ekrandan çıkan alanlar da denetlensin (listeden düşen alan atlanırdı)
              cacheExtent: 10000,
              padding: const EdgeInsets.all(16),
              children: [
                if (!_aktif) const _Bilgi('Bu ürün arşivde. Listelerde ve satışta görünmez.'),
                if (!duzenlenebilir) const _Bilgi('Ürün kartını değiştirme yetkiniz yok.'),
                if (!_yeni && stokTutulur) _Bilgi('Mevcut stok: ${miktar(_stok)} ${_birim.kisa} · Stok, alış ve satış işlemleriyle değişir.'),
                if (lotlar.isNotEmpty) ...[
                  const Text('Partiler (önce çıkacak olan üstte)', style: TextStyle(fontWeight: FontWeight.w600)),
                  for (final l in lotlar)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(l.sktGecti ? Icons.warning_amber_rounded : Icons.inventory_2_outlined,
                          color: l.sktGecti ? Renk.kirmizi : Renk.soluk),
                      title: Text('${l.lotNo} · ${miktar(l.kalan)} ${_birim.kisa}'),
                      subtitle: Text(
                        l.skt == null
                            ? 'SKT yok'
                            : '${l.sktGecti ? 'SKT geçti' : 'SKT'} ${l.skt!.day.toString().padLeft(2, '0')}.${l.skt!.month.toString().padLeft(2, '0')}.${l.skt!.year}',
                        style: TextStyle(color: l.sktGecti ? Renk.kirmizi : null),
                      ),
                    ),
                  const SizedBox(height: 12),
                ],
                TextFormField(
                  controller: _ad,
                  enabled: duzenlenebilir,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Ürün adı *'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Ürün adı gerekli' : null,
                ),
                const SizedBox(height: 12),
                _KategoriSecimi(
                  secili: _kategoriId,
                  etkin: duzenlenebilir,
                  onSecim: (id) => setState(() => _kategoriId = id),
                  onYeni: () => _kategoriEkle(profil),
                ),
                if (_turGorunur) ...[
                  const _Baslik('Bu ürünü ne yapıyorsunuz?'),
                  Wrap(spacing: 8, children: [
                    for (final t in UrunTur.values)
                      ChoiceChip(
                        label: Text(t.etiket),
                        selected: _tur == t,
                        onSelected: duzenlenebilir ? (_) => setState(() => _tur = t) : null,
                      ),
                  ]),
                  const SizedBox(height: 4),
                  Text(
                    switch (_tur) {
                      UrunTur.alsat => 'Aldığınız gibi satarsınız. Stoğu tutulur.',
                      UrunTur.malzeme => 'Üretimde kullanırsınız. Stoğu tutulur, satış ekranında görünmez.',
                      UrunTur.uretim => 'Malzemelerle yapıp satarsınız. Stoğu tutulmaz.',
                    },
                    style: TextStyle(color: Renk.soluk, fontSize: 12),
                  ),
                ],
                const _Baslik('Birim'),
                SegmentedButton<Birim>(
                  segments: [for (final b in Birim.values) ButtonSegment(value: b, label: Text(b.etiket))],
                  selected: {_birim},
                  onSelectionChanged: duzenlenebilir ? (s) => setState(() => _birim = s.first) : null,
                ),
                const _Baslik('KDV oranı'),
                KdvSecimi(oran: _kdv, onSecim: duzenlenebilir ? (o) => setState(() => _kdv = o) : null),
                const SizedBox(height: 16),
                Row(children: [
                  if (profil.rol.alisFiyatiGorur && stokTutulur)
                    Expanded(child: _SayiAlani(_alis, 'Alış fiyatı (₺)', etkin: duzenlenebilir)),
                  if (profil.rol.alisFiyatiGorur && profil.rol.satisFiyatiGorur && _tur == UrunTur.alsat) const SizedBox(width: 12),
                  if (profil.rol.satisFiyatiGorur && _tur != UrunTur.malzeme)
                    Expanded(child: _SayiAlani(_satis, 'Satış fiyatı (₺)', etkin: duzenlenebilir)),
                ]),
                if (profil.rol.satisFiyatiGorur) const SizedBox(height: 4),
                Text('Fiyatlar KDV dahil girilir.', style: TextStyle(color: Renk.soluk, fontSize: 12)),
                const SizedBox(height: 12),
                if (stokTutulur) _SayiAlani(_kritik, 'Kritik stok seviyesi (${_birim.kisa})', etkin: duzenlenebilir,
                    yardim: 'Stok bu miktara inince uyarı verilir'),
                const SizedBox(height: 4),
                if (stokTutulur) SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Son kullanma tarihi takibi'),
                  subtitle: const Text('Alışta SKT ve parti sorulur, satışta önce SKT\'si yakın olan çıkar'),
                  value: _sktTakibi,
                  onChanged: duzenlenebilir ? (v) => setState(() => _sktTakibi = v) : null,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Sık kullanılan'),
                  subtitle: const Text('Satış ekranında listenin başında gösterilir'),
                  value: _sikKullanilan,
                  onChanged: duzenlenebilir ? (v) => setState(() => _sikKullanilan = v) : null,
                ),
                const _Baslik('Barkodlar'),
                if (_barkodlar.isEmpty)
                  Text('Barkod eklenmemiş. Barkodsuz ürünler isimle aranarak satılabilir.',
                      style: TextStyle(color: Renk.soluk)),
                for (final b in _barkodlar)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.qr_code_2),
                    title: Text(b.barkod),
                    subtitle: Text([
                      if (b.carpan != 1) '1 okutma = ${sayiYaz(b.carpan)} ${_birim.kisa}',
                      ?b.aciklama,
                    ].join(' · ')),
                    trailing: duzenlenebilir
                        ? IconButton(tooltip: 'Barkodu sil', icon: const Icon(Icons.delete_outline), onPressed: () => _barkodSil(b))
                        : null,
                  ),
                if (duzenlenebilir)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(onPressed: _barkodEkle, icon: const Icon(Icons.add), label: const Text('Barkod ekle')),
                  ),
                const SizedBox(height: 24),
                if (duzenlenebilir)
                  FilledButton(
                    onPressed: _kaydediliyor ? null : () => _kaydet(profil),
                    child: _kaydediliyor
                        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                        : const Text('Kaydet'),
                  ),
                if (!_yeni && profil.rol.yapar(Yetki.urun)) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                    icon: Icon(_aktif ? Icons.archive_outlined : Icons.unarchive_outlined),
                    label: Text(_aktif ? 'Arşivle' : 'Arşivden Çıkar'),
                    onPressed: _arsivDegistir,
                  ),
                  if (profil.rol.yonetici) TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: Renk.kirmizi),
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Kalıcı Olarak Sil'),
                    onPressed: _sil,
                  ),
                ],
              ],
            ),
          );
        },
      ),
      ),
    );
  }
}

class _KategoriSecimi extends ConsumerWidget {
  const _KategoriSecimi({required this.secili, required this.etkin, required this.onSecim, required this.onYeni});

  final String? secili;
  final bool etkin;
  final ValueChanged<String?> onSecim;
  final VoidCallback onYeni;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kategoriler = ref.watch(kategorilerProvider).value ?? const <Kategori>[];
    return Row(children: [
      Expanded(
        child: DropdownButtonFormField<String?>(
          initialValue: kategoriler.any((k) => k.id == secili) ? secili : null,
          decoration: const InputDecoration(labelText: 'Kategori'),
          items: [
            const DropdownMenuItem(value: null, child: Text('Kategorisiz')),
            for (final k in kategoriler) DropdownMenuItem(value: k.id, child: Text(k.ad)),
          ],
          onChanged: etkin ? onSecim : null,
        ),
      ),
      if (etkin) IconButton(tooltip: 'Yeni kategori', onPressed: onYeni, icon: const Icon(Icons.add)),
    ]);
  }
}

class _SayiAlani extends StatelessWidget {
  const _SayiAlani(this.denetleyici, this.etiket, {this.etkin = true, this.yardim});

  final TextEditingController denetleyici;
  final String etiket;
  final bool etkin;
  final String? yardim;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: denetleyici,
      enabled: etkin,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(labelText: etiket, helperText: yardim),
      validator: (v) {
        if (v == null || v.trim().isEmpty) return null;
        final s = sayiOku(v);
        if (s == null) return 'Geçerli bir sayı girin';
        if (s < 0) return 'Negatif olamaz';
        return null;
      },
    );
  }
}

class _Baslik extends StatelessWidget {
  const _Baslik(this.metin);
  final String metin;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Text(metin, style: const TextStyle(fontWeight: FontWeight.w600)),
      );
}

class _Bilgi extends StatelessWidget {
  const _Bilgi(this.metin);
  final String metin;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Renk.anaAcik, borderRadius: BorderRadius.circular(12)),
        child: Text(metin),
      );
}

class _BarkodPenceresi extends StatefulWidget {
  const _BarkodPenceresi();

  @override
  State<_BarkodPenceresi> createState() => _BarkodPenceresiState();
}

class _BarkodPenceresiState extends State<_BarkodPenceresi> {
  final _form = GlobalKey<FormState>();
  final _barkod = TextEditingController();
  final _carpan = TextEditingController(text: '1');
  final _aciklama = TextEditingController();

  @override
  void dispose() {
    _barkod.dispose();
    _carpan.dispose();
    _aciklama.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Barkod ekle'),
      content: Form(
        key: _form,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextFormField(
            controller: _barkod,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Barkod numarası'),
            validator: (v) => (v == null || v.trim().isEmpty) ? 'Barkod gerekli' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _carpan,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Bir okutmada kaç birim', helperText: 'Adet barkodu 1, koli barkodu ör. 12'),
            validator: (v) => ((sayiOku(v ?? '') ?? 0) <= 0) ? 'Sıfırdan büyük olmalı' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(controller: _aciklama, decoration: const InputDecoration(labelText: 'Açıklama (ör. Koli)')),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
        TextButton(
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            Navigator.pop(
              context,
              UrunBarkod(
                barkod: _barkod.text.trim(),
                carpan: sayiOku(_carpan.text)!,
                aciklama: _aciklama.text.trim().isEmpty ? null : _aciklama.text.trim(),
              ),
            );
          },
          child: const Text('Ekle'),
        ),
      ],
    );
  }
}

class _MetinPenceresi extends StatefulWidget {
  const _MetinPenceresi({required this.baslik});
  final String baslik;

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
      title: Text(widget.baslik),
      content: TextField(controller: _metin, autofocus: true, textCapitalization: TextCapitalization.sentences),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
        TextButton(onPressed: () => Navigator.pop(context, _metin.text), child: const Text('Ekle')),
      ],
    );
  }
}
