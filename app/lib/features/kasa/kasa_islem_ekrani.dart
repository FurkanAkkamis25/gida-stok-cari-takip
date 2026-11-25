import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/hata.dart';
import '../../core/kimlik.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import '../../shared/geri_al.dart';
import '../../shared/geri_don.dart';
import '../../shared/yenile.dart';
import '../cari/cari.dart';
import '../cari/cari_deposu.dart';
import '../islem/islem_pencereleri.dart';
import '../oturum/oturum.dart';
import '../oturum/profil.dart';
import 'kasa.dart';
import 'kasa_deposu.dart';

/// Tahsilat (müşteriden para alma), ödeme (tedarikçiye para verme) ve gider ekranı.
class KasaIslemEkrani extends ConsumerStatefulWidget {
  const KasaIslemEkrani({super.key, required this.tur, this.cariId});

  final KasaTur tur;

  /// Cari detayından gelindiyse önceden seçili cari
  final String? cariId;

  @override
  ConsumerState<KasaIslemEkrani> createState() => _KasaIslemEkraniState();
}

class _KasaIslemEkraniState extends ConsumerState<KasaIslemEkrani> {
  final _tutar = TextEditingController();
  final _aciklama = TextEditingController();
  Cari? _cari;
  String? _kategoriId;
  KasaYontemi _yontem = KasaYontemi.nakit;
  bool _kaydediliyor = false;
  final _kayitId = yeniKimlik();

  bool get _gider => widget.tur == KasaTur.gider;

  @override
  void initState() {
    super.initState();
    if (widget.cariId != null) _onSeciliCariyiYukle();
  }

  Future<void> _onSeciliCariyiYukle() async {
    final cariler = await ref.read(cariListesiProvider.future);
    final c = cariler.where((c) => c.id == widget.cariId).firstOrNull;
    if (c != null && mounted) setState(() => _cari = c);
  }

  @override
  void dispose() {
    _tutar.dispose();
    _aciklama.dispose();
    super.dispose();
  }

  /// Carinin kapatılabilecek borcu: müşteride alacağımız, tedarikçide borcumuz
  double get _acikBorc {
    final b = _cari?.bakiye ?? 0;
    return widget.tur == KasaTur.tahsilat ? (b > 0 ? b : 0) : (b < 0 ? -b : 0);
  }

  String? get _hata {
    final t = sayiOku(_tutar.text);
    if (t == null || t <= 0) return 'Tutar girin';
    if (!_gider && _cari == null) return '${widget.tur.cariTipi!.etiket} seçin';
    if (_gider && _kategoriId == null) return 'Gider türünü seçin';
    return null;
  }

  Future<void> _cariSec() async {
    final c = await cariSec(context, widget.tur.cariTipi!);
    if (c != null) setState(() => _cari = c);
  }

  Future<void> _kategoriEkle() async {
    final ad = await showDialog<String>(
      context: context,
      builder: (c) {
        final metin = TextEditingController();
        return AlertDialog(
          title: const Text('Yeni gider türü'),
          content: TextField(controller: metin, autofocus: true, textCapitalization: TextCapitalization.sentences),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Vazgeç')),
            TextButton(onPressed: () => Navigator.pop(c, metin.text), child: const Text('Ekle')),
          ],
        );
      },
    );
    if (ad == null || ad.trim().isEmpty) return;
    try {
      final k = await ref.read(kasaDeposuProvider).giderKategorisiEkle(ref.read(profilProvider).value!.firmaId, ad);
      ref.invalidate(giderKategorileriProvider);
      setState(() => _kategoriId = k.id);
    } catch (e) {
      if (mounted) bildir(context, hataMesaji(e), hata: true);
    }
  }

  Future<void> _kaydet() async {
    final hata = _hata;
    if (hata != null) return bildir(context, hata, hata: true);
    final tutar = sayiOku(_tutar.text)!;
    setState(() => _kaydediliyor = true);
    try {
      await ref.read(kasaDeposuProvider).kaydet(
            firmaId: ref.read(profilProvider).value!.firmaId,
            tur: widget.tur,
            tutar: tutar,
            yontem: _yontem,
            kayitId: _kayitId,
            cariId: _cari?.id,
            giderKategoriId: _gider ? _kategoriId : null,
            aciklama: _aciklama.text,
          );
      verileriYenile(ref);
      if (!mounted) return;
      final mesaj = '${widget.tur.baslik} kaydedildi · ${para(tutar)}';
      final id = _kayitId;
      ref.read(profilProvider).value!.rol.yapar(Yetki.iptal)
          ? bildirGeriAl(context, mesaj, (kap) => kap.read(kasaDeposuProvider).iptalEt(id, 'Hemen geri alındı'))
          : bildir(context, mesaj);
      context.geriDon();
    } catch (e) {
      if (mounted) bildir(context, hataMesaji(e), hata: true);
    } finally {
      if (mounted) setState(() => _kaydediliyor = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final aciklamaYardimi = switch (widget.tur) {
      KasaTur.tahsilat => 'Müşteriden alınan para kasaya girer, müşterinin borcundan düşülür.',
      KasaTur.odeme => 'Tedarikçiye ödenen para kasadan çıkar, borcumuzdan düşülür.',
      KasaTur.gider => 'Kira, fatura gibi ürünle ilgisi olmayan harcamalar.',
    };

    return CikisOnayi(
      degisti: () => _tutar.text.trim().isNotEmpty,
      child: Scaffold(
      appBar: AppBar(title: Text(widget.tur.baslik)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(aciklamaYardimi, style: TextStyle(color: Renk.soluk)),
          const SizedBox(height: 16),
          if (_gider)
            _GiderTurleri(secili: _kategoriId, onSecim: (id) => setState(() => _kategoriId = id), onYeni: _kategoriEkle)
          else
            Card(
              child: ListTile(
                leading: Icon(widget.tur == KasaTur.tahsilat ? Icons.person_outline : Icons.local_shipping_outlined),
                title: Text(_cari?.ad ?? '${widget.tur.cariTipi!.etiket} seç'),
                subtitle: _cari == null
                    ? null
                    : Text(_acikBorc > 0
                        ? (widget.tur == KasaTur.tahsilat ? 'Borcu: ${para(_acikBorc)}' : 'Borcumuz: ${para(_acikBorc)}')
                        : 'Açık borç yok'),
                trailing: const Icon(Icons.chevron_right),
                onTap: _cariSec,
              ),
            ),
          const SizedBox(height: 16),
          TextField(
            controller: _tutar,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
            decoration: const InputDecoration(labelText: 'Tutar (₺)'),
            onChanged: (_) => setState(() {}),
          ),
          if (_acikBorc > 0) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: ActionChip(
                avatar: const Icon(Icons.done_all, size: 18),
                label: Text('Tamamı · ${para(_acikBorc)}'),
                onPressed: () => setState(() => _tutar.text = sayiYaz(_acikBorc)),
              ),
            ),
          ],
          if (!_gider && (sayiOku(_tutar.text) ?? 0) > _acikBorc && _cari != null) ...[
            const SizedBox(height: 8),
            Text(
              'Tutar açık borçtan fazla. Fazlası ${_cari!.tip.etiket.toLowerCase()} lehine alacak olarak kalır.',
              style: TextStyle(color: Renk.sari),
            ),
          ],
          const SizedBox(height: 16),
          SegmentedButton<KasaYontemi>(
            showSelectedIcon: false,
            segments: [for (final y in KasaYontemi.values) ButtonSegment(value: y, label: Text(y.etiket))],
            selected: {_yontem},
            onSelectionChanged: (s) => setState(() => _yontem = s.first),
          ),
          const SizedBox(height: 16),
          TextField(controller: _aciklama, decoration: const InputDecoration(labelText: 'Açıklama (isteğe bağlı)')),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            onPressed: _kaydediliyor ? null : _kaydet,
            child: _kaydediliyor
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                : Text(widget.tur.kaydetEtiketi),
          ),
        ),
      ),
      ),
    );
  }
}

class _GiderTurleri extends ConsumerWidget {
  const _GiderTurleri({required this.secili, required this.onSecim, required this.onYeni});

  final String? secili;
  final ValueChanged<String> onSecim;
  final VoidCallback onYeni;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Gider türü', style: TextStyle(fontWeight: FontWeight.w600)),
      const SizedBox(height: 8),
      AsyncGorunum(
        deger: ref.watch(giderKategorileriProvider),
        tekrarDene: () => ref.invalidate(giderKategorileriProvider),
        veri: (kategoriler) => Wrap(spacing: 8, runSpacing: 8, children: [
          for (final k in kategoriler)
            ChoiceChip(label: Text(k.ad), selected: secili == k.id, onSelected: (_) => onSecim(k.id)),
          ActionChip(avatar: const Icon(Icons.add, size: 18), label: const Text('Yeni tür'), onPressed: onYeni),
        ]),
      ),
    ]);
  }
}
