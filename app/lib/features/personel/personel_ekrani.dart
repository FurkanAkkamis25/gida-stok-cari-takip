import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/format.dart';
import '../../core/hata.dart';
import '../../core/kimlik.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import '../../shared/geri_al.dart';
import '../../shared/yenile.dart';
import '../kasa/kasa.dart';
import '../kasa/kasa_deposu.dart';
import '../kasa/kasa_iptal.dart';
import '../oturum/oturum.dart';
import '../oturum/profil.dart';
import 'personel.dart';

final _ay = DateFormat('MMMM yyyy', 'tr_TR');
final _gun = DateFormat('dd.MM.yyyy');

String ayYaz(DateTime t) {
  final s = _ay.format(t);
  return s[0].toUpperCase() + s.substring(1);
}

/// Ay seçici: önceki / sonraki
class AySecici extends StatelessWidget {
  const AySecici({super.key, required this.ay, required this.onSecim});
  final DateTime ay;
  final ValueChanged<DateTime> onSecim;

  @override
  Widget build(BuildContext context) => Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        IconButton(
          tooltip: 'Önceki ay',
          icon: const Icon(Icons.chevron_left),
          onPressed: () => onSecim(DateTime(ay.year, ay.month - 1)),
        ),
        SizedBox(
          width: 150,
          child: Text(ayYaz(ay), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
        IconButton(
          tooltip: 'Sonraki ay',
          icon: const Icon(Icons.chevron_right),
          onPressed: () => onSecim(DateTime(ay.year, ay.month + 1)),
        ),
      ]);
}

/// Personel ve maaşlar: ay ay maaş, avans ve kalan
class PersonelEkrani extends ConsumerStatefulWidget {
  const PersonelEkrani({super.key});

  @override
  ConsumerState<PersonelEkrani> createState() => _PersonelEkraniState();
}

class _PersonelEkraniState extends ConsumerState<PersonelEkrani> {
  DateTime _donem = ayBasi(DateTime.now());
  bool _ayrilanlar = false;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Personel ve Maaş')),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => personelDuzenle(context, ref),
          icon: const Icon(Icons.person_add_alt),
          label: const Text('Personel Ekle'),
        ),
        body: AsyncGorunum(
          deger: ref.watch(personelProvider),
          tekrarDene: () => ref.invalidate(personelProvider),
          veri: (hepsi) {
            final liste = hepsi.where((p) => p.aktif != _ayrilanlar).toList();
            final ayrilanVar = hepsi.any((p) => !p.aktif);
            double topla(double Function(Personel) f) => liste.fold(0, (t, p) => t + f(p));
            return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 96), children: [
              AySecici(ay: _donem, onSecim: (a) => setState(() => _donem = a)),
              if (liste.isNotEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(children: [
                      _Satir('Toplam maaş', para(topla((p) => p.maas(_donem)))),
                      _Satir('Ödenen (maaş + avans)', para(topla((p) => p.odenen(_donem)))),
                      if (topla((p) => p.prim(_donem)) > 0) _Satir('Prim', para(topla((p) => p.prim(_donem)))),
                      _Satir('Kalan', para(topla((p) => p.kalan(_donem))), kalin: true),
                    ]),
                  ),
                ),
              if (ayrilanVar) ...[
                const SizedBox(height: 8),
                Wrap(spacing: 8, children: [
                  ChoiceChip(label: const Text('Çalışanlar'), selected: !_ayrilanlar, onSelected: (_) => setState(() => _ayrilanlar = false)),
                  ChoiceChip(label: const Text('Ayrılanlar'), selected: _ayrilanlar, onSelected: (_) => setState(() => _ayrilanlar = true)),
                ]),
              ],
              if (liste.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 48),
                  child: BosDurum(
                    ikon: Icons.badge_outlined,
                    baslik: 'Henüz personel yok',
                    aciklama: 'Uygulamayı kullanmayan çalışanları da ekleyebilirsiniz.',
                  ),
                ),
              for (final p in liste)
                Card(
                  margin: const EdgeInsets.only(top: 8),
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    onTap: () => context.push('/personel/${p.id}'),
                    title: Text(p.ad, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text([
                      if (p.gorev != null) p.gorev!,
                      p.maas(_donem) == 0 ? 'maaş girilmemiş' : 'maaş ${para(p.maas(_donem))}',
                    ].join(' · ')),
                    trailing: Text(
                      switch (p.kalan(_donem)) {
                        > 0 && final k => 'kalan ${paraKisa(k)}',
                        < 0 && final k => '${paraKisa(-k)} fazla',
                        _ => p.maas(_donem) == 0 ? '' : 'Ödendi',
                      },
                      style: TextStyle(fontWeight: FontWeight.w700, color: p.kalan(_donem) == 0 ? Renk.ana : Renk.sari),
                    ),
                  ),
                ),
            ]);
          },
        ),
      );
}

class _Satir extends StatelessWidget {
  const _Satir(this.sol, this.sag, {this.kalin = false});
  final String sol;
  final String sag;
  final bool kalin;

  @override
  Widget build(BuildContext context) {
    final stil = TextStyle(fontWeight: kalin ? FontWeight.w800 : FontWeight.w500);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [Expanded(child: Text(sol, style: stil)), Text(sag, style: stil)]),
    );
  }
}

Future<void> _dene(BuildContext context, WidgetRef ref, Future<void> Function() is_) async {
  try {
    await is_();
    verileriYenile(ref);
  } catch (e) {
    if (context.mounted) bildir(context, hataMesaji(e), hata: true);
  }
}

/// Personel kartını açar; yeni personelde maaş da sorulur
Future<void> personelDuzenle(BuildContext context, WidgetRef ref, {Personel? personel}) async {
  final s = await showDialog<(Personel, double?)>(context: context, builder: (_) => _PersonelPenceresi(personel: personel));
  if (s == null || !context.mounted) return;
  final (yeni, maas) = s;
  final firma = ref.read(profilProvider).value!.firmaId;
  final depo = ref.read(personelDeposuProvider);
  await _dene(context, ref, () async {
    final id = await depo.kaydet(firma, yeni);
    if (maas != null && maas > 0) {
      await depo.maasYaz(firma, id, yeni.iseGiris ?? DateTime.now(), maas);
    }
    if (!context.mounted) return;
    if (personel == null) {
      bildir(context, '${yeni.ad} eklendi');
    } else {
      bildirGeriAl(context, 'Kart güncellendi', (kap) => kap.read(personelDeposuProvider).kaydet(firma, personel));
    }
  });
}

class PersonelDetayEkrani extends ConsumerStatefulWidget {
  const PersonelDetayEkrani({super.key, required this.id});
  final String id;

  @override
  ConsumerState<PersonelDetayEkrani> createState() => _PersonelDetayEkraniState();
}

class _PersonelDetayEkraniState extends ConsumerState<PersonelDetayEkrani> {
  DateTime _donem = ayBasi(DateTime.now());

  String get _firma => ref.read(profilProvider).value!.firmaId;

  Future<void> _maas(Personel p) async {
    final s = await showDialog<(DateTime, double)>(
      context: context,
      builder: (_) => _MaasPenceresi(baslangic: _donem, mevcut: p.maas(_donem)),
    );
    if (s == null || !mounted) return;
    final (ay, tutar) = s;
    final eski = p.maaslar.where((m) => m.gecerli == ay).firstOrNull;
    final firma = _firma;
    await _dene(context, ref, () async {
      await ref.read(personelDeposuProvider).maasYaz(firma, p.id!, ay, tutar);
      if (!mounted) return;
      bildirGeriAl(context, 'Maaş ${ayYaz(ay)} ayından itibaren ${para(tutar)}', (kap) {
        final depo = kap.read(personelDeposuProvider);
        return eski == null ? depo.maasSil(p.id!, ay) : depo.maasYaz(firma, p.id!, ay, eski.tutar);
      });
    });
  }

  Future<void> _ode(Personel p) async {
    final s = await showDialog<(OdemeTuru, double, KasaYontemi)>(
      context: context,
      builder: (_) => _OdemePenceresi(personel: p, donem: _donem),
    );
    if (s == null || !mounted) return;
    final (tur, tutar, yontem) = s;
    final id = yeniKimlik();
    final iptalEder = ref.read(profilProvider).value!.rol.yapar(Yetki.iptal);
    await _dene(context, ref, () async {
      await ref.read(personelDeposuProvider).odemeYap(
            id: id,
            firmaId: _firma,
            personelId: p.id!,
            tur: tur,
            donem: _donem,
            tutar: tutar,
            yontem: yontem,
            aciklama: '${p.ad} · ${ayYaz(_donem)} ${tur.etiket.toLowerCase()}',
          );
      if (!mounted) return;
      final mesaj = '${tur.etiket} ödendi · ${para(tutar)}';
      iptalEder
          ? bildirGeriAl(context, mesaj, (kap) => kap.read(kasaDeposuProvider).iptalEt(id, 'Hemen geri alındı'))
          : bildir(context, mesaj);
    });
  }

  Future<void> _ayril(Personel p) => _dene(context, ref, () async {
        await ref.read(personelDeposuProvider).aktifligiDegistir(p.id!, aktif: !p.aktif);
        if (!mounted) return;
        bildirGeriAl(
          context,
          p.aktif ? '${p.ad} ayrılanlara taşındı' : '${p.ad} yeniden çalışıyor',
          (kap) => kap.read(personelDeposuProvider).aktifligiDegistir(p.id!, aktif: p.aktif),
        );
      });

  @override
  Widget build(BuildContext context) {
    final iptalEder = ref.watch(profilProvider).value!.rol.yapar(Yetki.iptal);
    final p = ref.watch(personelProvider).whenData((l) => l.where((p) => p.id == widget.id).firstOrNull);
    return Scaffold(
      appBar: AppBar(
        title: Text(p.value?.ad ?? ''),
        actions: [
          if (p.value case final k?)
            IconButton(tooltip: 'Kartı düzenle', icon: const Icon(Icons.edit_outlined), onPressed: () => personelDuzenle(context, ref, personel: k)),
        ],
      ),
      body: AsyncGorunum(
        deger: p,
        tekrarDene: () => ref.invalidate(personelProvider),
        veri: (p) {
          if (p == null) return const HataMesaji(mesaj: 'Kayıt bulunamadı.');
          final odemeler = p.odemeler.where((o) => o.donem == _donem).toList();
          return ListView(padding: const EdgeInsets.all(16), children: [
            AySecici(ay: _donem, onSecim: (a) => setState(() => _donem = a)),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(children: [
                  _Satir('Maaş', para(p.maas(_donem))),
                  _Satir('Ödenen (maaş + avans)', para(p.odenen(_donem))),
                  if (p.prim(_donem) > 0) _Satir('Prim (maaşa ek)', para(p.prim(_donem))),
                  _Satir(p.kalan(_donem) < 0 ? 'Fazla ödenen' : 'Kalan', para(p.kalan(_donem).abs()), kalin: true),
                ]),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(onPressed: () => _ode(p), icon: const Icon(Icons.payments_outlined), label: const Text('Ödeme Yap')),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              onPressed: () => _maas(p),
              icon: const Icon(Icons.edit_outlined),
              label: Text(p.maas(_donem) == 0 ? 'Maaş Gir' : 'Maaşı Değiştir'),
            ),
            const SizedBox(height: 16),
            Text('${ayYaz(_donem)} ödemeleri', style: const TextStyle(fontWeight: FontWeight.w700)),
            if (odemeler.isEmpty)
              Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text('Bu ay için ödeme yok', style: TextStyle(color: Renk.soluk))),
            for (final o in odemeler)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  '${o.tur.etiket}${o.iptal ? ' (iptal)' : ''}',
                  style: o.iptal ? TextStyle(decoration: TextDecoration.lineThrough, color: Renk.soluk) : null,
                ),
                subtitle: Text('${_gun.format(o.tarih)} · ${o.yontem.etiket.toLowerCase()}'),
                trailing: Text(para(o.tutar), style: const TextStyle(fontWeight: FontWeight.w700)),
                onTap: !iptalEder
                    ? null
                    : o.iptal
                        ? () => kasaIptaliniGeriAl(context, ref, o.id, '${o.tur.etiket} · ${para(o.tutar)}')
                        : () => kasaKaydiniIptalEt(context, ref, o.id, '${o.tur.etiket} · ${para(o.tutar)}'),
              ),
            if (p.maaslar.length > 1) ...[
              const SizedBox(height: 12),
              const Text('Maaş geçmişi', style: TextStyle(fontWeight: FontWeight.w700)),
              for (final m in p.maaslar)
                ListTile(dense: true, contentPadding: EdgeInsets.zero, title: Text('${ayYaz(m.gecerli)} itibarıyla'), trailing: Text(para(m.tutar))),
            ],
            const SizedBox(height: 12),
            TextButton(onPressed: () => _ayril(p), child: Text(p.aktif ? 'İşten ayrıldı' : 'Yeniden işe al')),
          ]);
        },
      ),
    );
  }
}

class _PersonelPenceresi extends StatefulWidget {
  const _PersonelPenceresi({this.personel});
  final Personel? personel;

  @override
  State<_PersonelPenceresi> createState() => _PersonelPenceresiState();
}

class _PersonelPenceresiState extends State<_PersonelPenceresi> {
  late final _ad = TextEditingController(text: widget.personel?.ad);
  late final _gorev = TextEditingController(text: widget.personel?.gorev);
  late final _telefon = TextEditingController(text: widget.personel?.telefon);
  final _maas = TextEditingController();
  late DateTime? _giris = widget.personel?.iseGiris;
  String? _hata;

  @override
  void dispose() {
    for (final c in [_ad, _gorev, _telefon, _maas]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _girisSec() async {
    final t = await showDatePicker(
      context: context,
      initialDate: _giris ?? DateTime.now(),
      firstDate: DateTime(1980),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      helpText: 'İşe giriş tarihi',
    );
    if (t != null) setState(() => _giris = t);
  }

  void _kaydet() {
    if (_ad.text.trim().isEmpty) return setState(() => _hata = 'Ad girin');
    final maas = _maas.text.trim().isEmpty ? null : sayiOku(_maas.text);
    if (_maas.text.trim().isNotEmpty && (maas == null || maas < 0)) return setState(() => _hata = 'Maaşı kontrol edin');
    Navigator.pop(context, (
      Personel(id: widget.personel?.id, ad: _ad.text.trim(), gorev: _gorev.text, telefon: _telefon.text, iseGiris: _giris),
      maas,
    ));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.personel == null ? 'Personel ekle' : 'Personel kartı'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextField(controller: _ad, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Ad soyad')),
            const SizedBox(height: 12),
            TextField(controller: _gorev, decoration: const InputDecoration(labelText: 'Görevi (isteğe bağlı)')),
            const SizedBox(height: 12),
            TextField(controller: _telefon, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Telefon (isteğe bağlı)')),
            if (widget.personel == null) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _maas,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Aylık maaş (₺)', helperText: 'Sonra istediğiniz zaman değiştirebilirsiniz'),
              ),
            ],
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: _girisSec,
              icon: const Icon(Icons.calendar_month),
              label: Text(_giris == null ? 'İşe giriş tarihi seç' : 'İşe giriş: ${_gun.format(_giris!)}'),
            ),
            if (_hata != null) Text(_hata!, style: TextStyle(color: Renk.kirmizi)),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
          FilledButton(onPressed: _kaydet, child: const Text('Kaydet')),
        ],
      );
}

class _MaasPenceresi extends StatefulWidget {
  const _MaasPenceresi({required this.baslangic, required this.mevcut});
  final DateTime baslangic;
  final double mevcut;

  @override
  State<_MaasPenceresi> createState() => _MaasPenceresiState();
}

class _MaasPenceresiState extends State<_MaasPenceresi> {
  late final _tutar = TextEditingController(text: widget.mevcut == 0 ? '' : sayiYaz(widget.mevcut));
  late DateTime _ayi = widget.baslangic;
  String? _hata;

  @override
  void dispose() {
    _tutar.dispose();
    super.dispose();
  }

  void _kaydet() {
    final t = sayiOku(_tutar.text);
    if (t == null || t < 0) return setState(() => _hata = 'Geçerli bir tutar girin');
    Navigator.pop(context, (_ayi, t));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Aylık maaş'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: _tutar,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: 'Maaş (₺)', errorText: _hata),
          ),
          const SizedBox(height: 12),
          const Text('Hangi aydan itibaren geçerli?'),
          FittedBox(fit: BoxFit.scaleDown, child: AySecici(ay: _ayi, onSecim: (a) => setState(() => _ayi = a))),
          Text('Önceki ayların maaşı değişmez.', style: TextStyle(color: Renk.soluk, fontSize: 12)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
          FilledButton(onPressed: _kaydet, child: const Text('Kaydet')),
        ],
      );
}

class _OdemePenceresi extends StatefulWidget {
  const _OdemePenceresi({required this.personel, required this.donem});
  final Personel personel;
  final DateTime donem;

  @override
  State<_OdemePenceresi> createState() => _OdemePenceresiState();
}

class _OdemePenceresiState extends State<_OdemePenceresi> {
  late final _kalan = widget.personel.kalan(widget.donem);
  late OdemeTuru _tur = _kalan > 0 ? OdemeTuru.maas : OdemeTuru.avans;
  late final _tutar = TextEditingController(text: _kalan > 0 ? sayiYaz(_kalan) : '');
  KasaYontemi _yontem = KasaYontemi.nakit;
  String? _hata;

  @override
  void dispose() {
    _tutar.dispose();
    super.dispose();
  }

  void _kaydet() {
    final t = sayiOku(_tutar.text);
    if (t == null || t <= 0) return setState(() => _hata = 'Tutar girin');
    Navigator.pop(context, (_tur, t, _yontem));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('${widget.personel.ad} · ${ayYaz(widget.donem)}'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(spacing: 8, children: [
              for (final t in OdemeTuru.values)
                ChoiceChip(label: Text(t.etiket), selected: _tur == t, onSelected: (_) => setState(() => _tur = t)),
            ]),
            const SizedBox(height: 4),
            Text(
              _tur == OdemeTuru.prim ? 'Prim maaşa ektir, kalandan düşülmez.' : 'Kalan maaş: ${para(_kalan)}',
              style: TextStyle(color: Renk.soluk, fontSize: 12),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _tutar,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: 'Tutar (₺)', errorText: _hata),
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 8, children: [
              for (final y in KasaYontemi.values)
                ChoiceChip(label: Text(y.etiket), selected: _yontem == y, onSelected: (_) => setState(() => _yontem = y)),
            ]),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
          FilledButton(onPressed: _kaydet, child: const Text('Öde')),
        ],
      );
}
