import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import '../../shared/tarih_araligi.dart';
import '../cari/cari.dart';
import '../cari/cari_deposu.dart';
import '../oturum/oturum.dart';
import '../urun/urun.dart';
import '../urun/urun_deposu.dart';
import 'barkod.dart';
import 'islem.dart';
import 'islem_deposu.dart';

final tarihBicimi = DateFormat('dd.MM.yyyy');

/// Sepetteki bir kalemin miktar, fiyat, iskonto (ve alışta SKT / parti) bilgisini düzenler.
/// Kalem kaldırılırsa `(null, true)`, vazgeçilirse null döner.
Future<(SepetKalemi?, bool)?> kalemDuzenle(
  BuildContext context, {
  required SepetKalemi kalem,
  required IslemTip tip,
  required bool fiyatGorunur,
}) =>
    showModalBottomSheet<(SepetKalemi?, bool)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _KalemPenceresi(kalem: kalem, tip: tip, fiyatGorunur: fiyatGorunur),
    );

class _KalemPenceresi extends StatefulWidget {
  const _KalemPenceresi({required this.kalem, required this.tip, required this.fiyatGorunur});

  final SepetKalemi kalem;
  final IslemTip tip;
  final bool fiyatGorunur;

  @override
  State<_KalemPenceresi> createState() => _KalemPenceresiState();
}

class _KalemPenceresiState extends State<_KalemPenceresi> {
  final _form = GlobalKey<FormState>();
  late final _miktar = TextEditingController(text: sayiYaz(widget.kalem.miktar));
  late final _fiyat = TextEditingController(text: sayiYaz(widget.kalem.birimFiyat));
  late final _iskonto = TextEditingController(text: sayiYaz(widget.kalem.iskontoOrani));
  late final _lot = TextEditingController(text: widget.kalem.lotNo ?? '');
  late DateTime? _skt = widget.kalem.skt;

  bool get _alis => widget.tip == IslemTip.alis;
  Urun get _urun => widget.kalem.urun;

  @override
  void dispose() {
    for (final c in [_miktar, _fiyat, _iskonto, _lot]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _sktSec() async {
    final simdi = DateTime.now();
    final ilk = DateTime(simdi.year - 1), son = DateTime(simdi.year + 10, 12, 31);
    final secilen = await showDatePicker(
      context: context,
      initialDate: sinirla(_skt ?? simdi.add(const Duration(days: 7)), ilk, son),
      firstDate: ilk,
      lastDate: son,
      helpText: 'Son kullanma tarihi',
    );
    if (secilen != null) setState(() => _skt = secilen);
  }

  void _kaydet() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(
      context,
      (
        SepetKalemi(
          urun: _urun,
          miktar: miktarOku(_miktar.text, tartili: _urun.birim != Birim.adet)!,
          birimFiyat: widget.fiyatGorunur ? (sayiOku(_fiyat.text) ?? 0) : widget.kalem.birimFiyat,
          iskontoOrani: sayiOku(_iskonto.text) ?? 0,
          lotNo: _alis ? _lot.text.trim() : null,
          skt: _alis ? _skt : null,
        ),
        false,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bugun = DateTime.now();
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Text(_urun.ad, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            if (!_alis && _urun.stokTutulur) Text('Stok: ${miktar(_urun.stok)} ${_urun.birim.kisa}', style: TextStyle(color: Renk.soluk)),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: TextFormField(
                  controller: _miktar,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: 'Miktar (${_urun.birim.kisa})'),
                  validator: (v) =>
                      ((miktarOku(v ?? '', tartili: _urun.birim != Birim.adet) ?? 0) <= 0) ? 'Sıfırdan büyük olmalı' : null,
                ),
              ),
              if (widget.fiyatGorunur) ...[
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _fiyat,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Birim fiyat (₺)'),
                    validator: (v) => ((sayiOku(v ?? '') ?? -1) < 0) ? 'Geçerli fiyat girin' : null,
                  ),
                ),
              ],
            ]),
            const SizedBox(height: 12),
            TextFormField(
              controller: _iskonto,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'İskonto (%)'),
              validator: (v) {
                final s = sayiOku(v ?? '') ?? 0;
                return (s < 0 || s > 100) ? '0 ile 100 arasında olmalı' : null;
              },
            ),
            if (_alis) ...[
              const SizedBox(height: 16),
              Text(_urun.sktTakibi ? 'Son kullanma tarihi' : 'Son kullanma tarihi (isteğe bağlı)',
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final (etiket, gun) in const [('+7 gün', 7), ('+1 ay', 30), ('+3 ay', 90), ('+1 yıl', 365)])
                  ActionChip(
                    label: Text(etiket),
                    onPressed: () => setState(() => _skt = DateTime(bugun.year, bugun.month, bugun.day + gun)),
                  ),
                ActionChip(
                  avatar: const Icon(Icons.calendar_month, size: 18),
                  label: Text(_skt == null ? 'Tarih seç' : tarihBicimi.format(_skt!)),
                  onPressed: _sktSec,
                ),
                if (_skt != null)
                  ActionChip(label: const Text('SKT yok'), onPressed: () => setState(() => _skt = null)),
              ]),
              const SizedBox(height: 12),
              TextFormField(
                controller: _lot,
                decoration: const InputDecoration(labelText: 'Parti / lot no', helperText: 'Boş bırakılırsa otomatik verilir'),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(onPressed: _kaydet, child: const Text('Tamam')),
            TextButton(
              onPressed: () => Navigator.pop(context, (null, true)),
              style: TextButton.styleFrom(foregroundColor: Renk.kirmizi),
              child: const Text('Sepetten çıkar'),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Müşteri / tedarikçi seçme penceresi. Yeni cari eklenebilir.
Future<Cari?> cariSec(BuildContext context, CariTip tip) => showModalBottomSheet<Cari>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _CariSecici(tip: tip),
    );

class _CariSecici extends ConsumerStatefulWidget {
  const _CariSecici({required this.tip});
  final CariTip tip;

  @override
  ConsumerState<_CariSecici> createState() => _CariSeciciState();
}

class _CariSeciciState extends ConsumerState<_CariSecici> {
  String _arama = '';

  @override
  Widget build(BuildContext context) {
    final cariler = ref.watch(cariListesiProvider);
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .75,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.viewInsetsOf(context).bottom),
        child: Column(children: [
          Row(children: [
            Expanded(child: Text('${widget.tip.etiket} seç', style: Theme.of(context).textTheme.titleMedium)),
            TextButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('Yeni'),
              onPressed: () async {
                await context.push('/cari/yeni?tip=${widget.tip.name}');
                ref.invalidate(cariListesiProvider);
              },
            ),
          ]),
          const SizedBox(height: 8),
          TextField(
            autofocus: true,
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: '${widget.tip.etiket} ara'),
            onChanged: (v) => setState(() => _arama = v),
          ),
          Expanded(
            child: AsyncGorunum(
              deger: cariler,
              tekrarDene: () => ref.invalidate(cariListesiProvider),
              veri: (liste) {
                final aranan = metinSade(_arama);
                final uygun = liste
                    .where((c) => c.tip == widget.tip && (aranan.isEmpty || metinSade(c.ad).contains(aranan)))
                    .toList()
                  ..sort((a, b) => a.ad.compareTo(b.ad));
                if (uygun.isEmpty) {
                  return Center(child: Text('Kayıt bulunamadı. "Yeni" ile ekleyebilirsiniz.', style: TextStyle(color: Renk.soluk)));
                }
                return ListView(children: [
                  for (final c in uygun)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(c.ad),
                      subtitle: c.telefon == null ? null : Text(c.telefon!),
                      trailing: c.bakiye == 0 ? null : Text(paraKisa(c.bakiye.abs())),
                      onTap: () => Navigator.pop(context, c),
                    ),
                ]);
              },
            ),
          ),
        ]),
      ),
    );
  }
}

enum BilinmeyenBarkodSecimi { yeniUrun, mevcutaBagla }

/// Kayıtlı olmayan barkod için: yeni ürün açtırır veya mevcut ürüne bağlatır.
/// Barkod artık kayıtlıysa true döner; çağıran ekran barkodu yeniden işler.
Future<bool> bilinmeyenBarkodEkle(BuildContext context, WidgetRef ref, String kod) async {
  final secim = await bilinmeyenBarkodSor(context, kod);
  if (secim == null || !context.mounted) return false;
  switch (secim) {
    case BilinmeyenBarkodSecimi.yeniUrun:
      await context.push('/urun/yeni?barkod=${Uri.encodeComponent(kod)}');
    case BilinmeyenBarkodSecimi.mevcutaBagla:
      final urun = await urunSec(context);
      if (urun == null) return false;
      await ref.read(islemDeposuProvider).barkodBagla(ref.read(profilProvider).value!.firmaId, urun.id!, kod);
  }
  if (!context.mounted) return false;
  ref.invalidate(barkodHaritasiProvider);
  ref.invalidate(urunListesiProvider);
  return barkodCoz(kod, await ref.read(barkodHaritasiProvider.future)) != null;
}

/// Kayıtlı olmayan barkod okutulduğunda ne yapılacağını sorar.
Future<BilinmeyenBarkodSecimi?> bilinmeyenBarkodSor(BuildContext context, String barkod) =>
    showModalBottomSheet<BilinmeyenBarkodSecimi>(
      context: context,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Barkod mevcut değil, lütfen ekleyin', style: Theme.of(context).textTheme.titleMedium),
          Text(barkod, style: TextStyle(color: Renk.soluk)),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => Navigator.pop(context, BilinmeyenBarkodSecimi.yeniUrun),
            child: const Text('Yeni ürün olarak ekle'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => Navigator.pop(context, BilinmeyenBarkodSecimi.mevcutaBagla),
            child: const Text('Mevcut bir ürüne bağla'),
          ),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
        ]),
      ),
    );

/// Ürün listesinden bir ürün seçtirir (barkodu mevcut ürüne bağlamak için)
Future<Urun?> urunSec(BuildContext context) => showModalBottomSheet<Urun>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _UrunSecici(),
    );

class _UrunSecici extends ConsumerStatefulWidget {
  const _UrunSecici();

  @override
  ConsumerState<_UrunSecici> createState() => _UrunSeciciState();
}

class _UrunSeciciState extends ConsumerState<_UrunSecici> {
  String _arama = '';

  @override
  Widget build(BuildContext context) {
    final urunler = ref.watch(urunListesiProvider).value ?? const <Urun>[];
    final aranan = metinSade(_arama);
    final uygun = urunler.where((u) => aranan.isEmpty || metinSade(u.ad).contains(aranan)).toList();
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .75,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.viewInsetsOf(context).bottom),
        child: Column(children: [
          TextField(
            autofocus: true,
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Barkodun bağlanacağı ürün'),
            onChanged: (v) => setState(() => _arama = v),
          ),
          Expanded(
            child: ListView(children: [
              for (final u in uygun)
                ListTile(contentPadding: EdgeInsets.zero, title: Text(u.ad), onTap: () => Navigator.pop(context, u)),
            ]),
          ),
        ]),
      ),
    );
  }
}
