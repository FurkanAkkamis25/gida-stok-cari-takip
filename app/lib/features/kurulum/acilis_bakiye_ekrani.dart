import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/hata.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import '../../shared/yenile.dart';
import '../cari/cari.dart';
import '../cari/cari_deposu.dart';
import '../oturum/oturum.dart';
import 'kurulum_deposu.dart';

/// Veresiye defterindeki son borçları girer: yeni kişi eklenir ya da kayıtlı kişinin açılışı yazılır
class AcilisBakiyeEkrani extends ConsumerStatefulWidget {
  const AcilisBakiyeEkrani({super.key});

  @override
  ConsumerState<AcilisBakiyeEkrani> createState() => _AcilisBakiyeEkraniState();
}

class _AcilisBakiyeEkraniState extends ConsumerState<AcilisBakiyeEkrani> {
  CariTip _tip = CariTip.musteri;

  Future<void> _gir([Cari? cari]) async {
    final sonuc = await showDialog<(String, String, double)>(
      context: context,
      builder: (_) => _BakiyePenceresi(tip: _tip, cari: cari),
    );
    if (sonuc == null || !mounted) return;
    final (ad, telefon, borc) = sonuc;
    try {
      final kayitli = ref.read(cariListesiProvider).value ?? const <Cari>[];
      if (cari == null && kayitli.any((c) => c.tip == _tip && metinSade(c.ad) == metinSade(ad))) {
        return bildir(context, '$ad zaten kayıtlı. Listeden seçin ya da ayırt edici bir ad yazın.', hata: true);
      }
      final id = cari?.id ??
          await ref.read(cariDeposuProvider).kaydet(
                ref.read(profilProvider).value!.firmaId,
                Cari(tip: _tip, ad: ad, telefon: telefon),
              );
      if (cari != null || borc != 0) {
        await ref.read(kurulumDeposuProvider).acilisBakiye(id, _tip == CariTip.musteri ? borc : -borc);
      }
      if (mounted) bildir(context, '$ad kaydedildi');
    } catch (e) {
      if (mounted) bildir(context, hataMesaji(e), hata: true);
    } finally {
      verileriYenile(ref);
      ref.invalidate(kurulumDurumuProvider);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Veresiye ve Borçlar')),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _gir,
          icon: const Icon(Icons.add),
          label: Text('${_tip.etiket} ekle'),
        ),
        body: AsyncGorunum(
          deger: ref.watch(cariListesiProvider),
          tekrarDene: () => ref.invalidate(cariListesiProvider),
          veri: (hepsi) {
            final liste = hepsi.where((c) => c.tip == _tip).toList();
            return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
              Wrap(spacing: 8, children: [
                for (final t in CariTip.values)
                  ChoiceChip(label: Text(t.cogul), selected: _tip == t, onSelected: (_) => setState(() => _tip = t)),
              ]),
              const SizedBox(height: 8),
              Text(
                _tip == CariTip.musteri ? 'Müşterinin size olan son borcunu yazın.' : 'Sizin tedarikçiye olan son borcunuzu yazın.',
                style: TextStyle(color: Renk.soluk),
              ),
              if (liste.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text('Henüz ${_tip.etiket.toLowerCase()} yok', textAlign: TextAlign.center, style: TextStyle(color: Renk.soluk)),
                ),
              for (final c in liste)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(c.ad),
                  subtitle: c.telefon == null ? null : Text(c.telefon!),
                  trailing: Text(c.bakiye == 0 ? 'Borç yok' : para(_tip == CariTip.musteri ? c.bakiye : -c.bakiye)),
                  onTap: () => _gir(c),
                ),
            ]);
          },
        ),
      );
}

class _BakiyePenceresi extends StatefulWidget {
  const _BakiyePenceresi({required this.tip, this.cari});
  final CariTip tip;
  final Cari? cari;

  @override
  State<_BakiyePenceresi> createState() => _BakiyePenceresiState();
}

class _BakiyePenceresiState extends State<_BakiyePenceresi> {
  final _ad = TextEditingController();
  final _telefon = TextEditingController();
  final _borc = TextEditingController();
  String? _hata;

  @override
  void dispose() {
    _ad.dispose();
    _telefon.dispose();
    _borc.dispose();
    super.dispose();
  }

  void _kaydet() {
    final ad = widget.cari?.ad ?? _ad.text.trim();
    if (ad.isEmpty) return setState(() => _hata = 'Ad girin');
    if (widget.cari != null && _borc.text.trim().isEmpty) return setState(() => _hata = 'Borcu girin (yoksa 0 yazın)');
    final borc = _borc.text.trim().isEmpty ? 0.0 : sayiOku(_borc.text);
    if (borc == null || borc < 0) return setState(() => _hata = 'Geçerli bir tutar girin');
    Navigator.pop(context, (ad, _telefon.text.trim(), borc));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.cari?.ad ?? 'Yeni ${widget.tip.etiket.toLowerCase()}'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (widget.cari == null) ...[
              TextField(controller: _ad, autofocus: true, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Ad')),
              const SizedBox(height: 12),
              TextField(controller: _telefon, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Telefon (isteğe bağlı)')),
              const SizedBox(height: 12),
            ] else
              Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text(
                  'Uygulamaya geçtiğiniz gün var olan borcu yazın. Sonraki satış ve tahsilatlar buna eklenir. 0 yazarsanız açılış kaldırılır.',
                  style: TextStyle(color: Renk.soluk),
                ),
              ),
            TextField(
              controller: _borc,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: widget.tip == CariTip.musteri ? 'Size borcu (₺)' : 'Sizin borcunuz (₺)',
                errorText: _hata,
              ),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
          FilledButton(onPressed: _kaydet, child: const Text('Kaydet')),
        ],
      );
}
