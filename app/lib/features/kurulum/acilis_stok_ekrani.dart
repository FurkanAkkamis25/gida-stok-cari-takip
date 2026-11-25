import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/hata.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import '../../shared/tarih_araligi.dart';
import '../../shared/yenile.dart';
import '../stok/urun_arama_alani.dart';
import '../urun/urun.dart';
import '../urun/urun_deposu.dart';
import 'aktarim.dart';
import 'kurulum_deposu.dart';

/// Kayıtlı ürünlerin eldeki miktarını (gerekirse son kullanma tarihlerine göre) girer
class AcilisStokEkrani extends ConsumerStatefulWidget {
  const AcilisStokEkrani({super.key});

  @override
  ConsumerState<AcilisStokEkrani> createState() => _AcilisStokEkraniState();
}

class _AcilisStokEkraniState extends ConsumerState<AcilisStokEkrani> {
  bool _yalnizBos = true;

  Future<void> _gir(Urun u) async {
    final partiler = await showDialog<List<Map<String, Object?>>>(context: context, builder: (_) => PartiPenceresi(urun: u));
    if (partiler == null || !mounted) return;
    try {
      await ref.read(kurulumDeposuProvider).acilisStok(u.id!, partiler);
      verileriYenile(ref);
      ref.invalidate(kurulumDurumuProvider);
      if (mounted) bildir(context, '${u.ad} · açılış stoğu kaydedildi');
    } catch (e) {
      if (mounted) bildir(context, hataMesaji(e), hata: true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Açılış Stoğu')),
        body: AsyncGorunum(
          deger: ref.watch(urunListesiProvider),
          tekrarDene: () => ref.invalidate(urunListesiProvider),
          veri: (urunler) {
            final liste = urunler.where((u) => u.stokTutulur).where((u) => !_yalnizBos || u.stok == 0).toList();
            return Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: UrunAramaAlani(ipucu: 'Ürün ara veya okut', onSec: (u, _) => _gir(u)),
              ),
              SwitchListTile(
                title: const Text('Yalnızca stoğu girilmemiş ürünler'),
                value: _yalnizBos,
                onChanged: (v) => setState(() => _yalnizBos = v),
              ),
              Expanded(
                child: liste.isEmpty
                    ? const BosDurum(ikon: Icons.check_circle_outline, baslik: 'Tüm ürünlerin stoğu girildi')
                    : ListView.builder(
                        itemCount: liste.length,
                        itemBuilder: (_, i) => ListTile(
                          title: Text(liste[i].ad),
                          trailing: Text('${miktar(liste[i].stok)} ${liste[i].birim.kisa}', style: TextStyle(color: Renk.soluk)),
                          onTap: () => _gir(liste[i]),
                        ),
                      ),
              ),
            ]);
          },
        ),
      );
}

/// Miktar ve SKT satırları; kaydedilirse partileri döndürür
class PartiPenceresi extends StatefulWidget {
  const PartiPenceresi({super.key, required this.urun});
  final Urun urun;

  @override
  State<PartiPenceresi> createState() => _PartiPenceresiState();
}

class _PartiPenceresiState extends State<PartiPenceresi> {
  final _satirlar = [(TextEditingController(), TextEditingController())];
  String? _hata;

  @override
  void dispose() {
    for (final (m, t) in _satirlar) {
      m.dispose();
      t.dispose();
    }
    super.dispose();
  }

  void _kaydet() {
    final partiler = <Map<String, Object?>>[];
    for (final (m, t) in _satirlar) {
      if (m.text.trim().isEmpty && t.text.trim().isEmpty) continue;
      final deger = miktarOku(m.text, tartili: widget.urun.birim != Birim.adet);
      if (deger == null || deger < 0) return setState(() => _hata = 'Miktar girin');
      final skt = tarihOku(t.text);
      if (t.text.trim().isNotEmpty && skt == null) return setState(() => _hata = 'SKT\'yi 31.12.2027 gibi yazın');
      partiler.add({'miktar': deger, if (skt != null) 'skt': tarihYaz(skt)});
    }
    if (partiler.isEmpty) return setState(() => _hata = 'Miktar girin');
    Navigator.pop(context, partiler);
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.urun;
    return AlertDialog(
      title: Text(u.ad),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (u.stok != 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                'Stokta ${miktar(u.stok)} ${u.birim.kisa} görünüyor. Kaydederseniz açılış stoğu yeni girdiğinizle değişir.',
                style: TextStyle(color: Renk.sari),
              ),
            ),
          for (final (m, t) in _satirlar)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(children: [
                Expanded(
                  child: TextField(
                    controller: m,
                    autofocus: m == _satirlar.first.$1,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: 'Miktar (${u.birim.kisa})'),
                  ),
                ),
                if (u.sktTakibi) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: t,
                      keyboardType: TextInputType.datetime,
                      decoration: InputDecoration(
                        labelText: 'SKT',
                        hintText: '31.12.2027',
                        suffixIcon: TakvimDugmesi(alan: t, baslangic: tarihOku),
                      ),
                    ),
                  ),
                ],
              ]),
            ),
          if (u.sktTakibi)
            TextButton.icon(
              onPressed: () => setState(() => _satirlar.add((TextEditingController(), TextEditingController()))),
              icon: const Icon(Icons.add),
              label: const Text('Farklı SKT ekle'),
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
}
