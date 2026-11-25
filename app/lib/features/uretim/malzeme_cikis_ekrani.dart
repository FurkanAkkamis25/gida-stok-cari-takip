import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/format.dart';
import '../../core/hata.dart';
import '../../core/kimlik.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import '../../shared/geri_al.dart';
import '../../shared/iptal_penceresi.dart';
import '../../shared/tarih_araligi.dart';
import '../../shared/yenile.dart';
import '../oturum/oturum.dart';
import '../oturum/profil.dart';
import '../stok/urun_arama_alani.dart';
import '../urun/urun.dart';
import '../urun/urun_deposu.dart';
import 'uretim.dart';

final _tarihSaat = DateFormat('dd.MM.yyyy HH:mm');

/// Üretime giren malzeme: depodan alınan un, krema, şeker stoktan düşer
class MalzemeCikisEkrani extends ConsumerStatefulWidget {
  const MalzemeCikisEkrani({super.key});

  @override
  ConsumerState<MalzemeCikisEkrani> createState() => _MalzemeCikisEkraniState();
}

class _MalzemeCikisEkraniState extends ConsumerState<MalzemeCikisEkrani> {
  final _liste = <(Urun, double)>[];
  String _id = yeniKimlik();
  bool _kaydediliyor = false;
  TarihAraligi? _aralik;

  Future<void> _gir(Urun u, {double? onerilen}) async {
    final i = _liste.indexWhere((k) => k.$1.id == u.id);
    final m = await showDialog<double>(
      context: context,
      builder: (_) => _MiktarPenceresi(urun: u, baslangic: i >= 0 ? _liste[i].$2 : onerilen),
    );
    if (m == null || !mounted) return;
    setState(() {
      final j = _liste.indexWhere((k) => k.$1.id == u.id);
      if (j >= 0) {
        _liste[j] = (u, m);
      } else {
        _liste.add((u, m));
      }
    });
  }

  Future<void> _kaydet() async {
    setState(() => _kaydediliyor = true);
    try {
      await ref.read(uretimDeposuProvider).cikisKaydet(_id, [for (final (u, m) in _liste) (u.id!, m)]);
      if (mounted) {
        final id = _id;
        ref.read(profilProvider).value!.rol.yapar(Yetki.iptal)
            ? bildirGeriAl(context, 'Malzeme çıkışı kaydedildi', (kap) => kap.read(uretimDeposuProvider).cikisIptal(id, 'Hemen geri alındı'))
            : bildir(context, 'Malzeme çıkışı kaydedildi');
        setState(() {
          _liste.clear();
          _id = yeniKimlik();
        });
      }
      ref.invalidate(malzemeCikislariProvider);
      verileriYenile(ref);
    } catch (e) {
      if (mounted) bildir(context, hataMesaji(e), hata: true);
    } finally {
      if (mounted) setState(() => _kaydediliyor = false);
    }
  }

  Future<void> _iptal(MalzemeCikisi c) async {
    if (!ref.read(profilProvider).value!.rol.yapar(Yetki.iptal)) {
      return bildir(context, 'Malzeme çıkışını yalnızca yönetici veya iptal yetkisi olan iptal edebilir');
    }
    if (c.iptal) {
      if (!await iptaliGeriAlSor(context, 'Malzemeler yeniden stoktan düşer.') || !mounted) return;
      try {
        await ref.read(uretimDeposuProvider).iptalGeriAl(c.id);
        verileriYenile(ref);
        if (mounted) bildir(context, 'İptal geri alındı');
      } catch (e) {
        if (mounted) bildir(context, hataMesaji(e), hata: true);
      }
      return;
    }
    final neden = await iptalNedeniSor(context, baslik: 'Çıkış iptal edilsin mi?', aciklama: 'Malzemeler stoğa geri konur.');
    if (neden == null || !mounted) return;
    try {
      await ref.read(uretimDeposuProvider).cikisIptal(c.id, neden);
      ref.invalidate(malzemeCikislariProvider);
      verileriYenile(ref);
      if (mounted) {
        bildirGeriAl(context, 'Çıkış iptal edildi, malzemeler stoğa döndü', (kap) => kap.read(uretimDeposuProvider).iptalGeriAl(c.id),
            basari: 'İptal geri alındı');
      }
    } catch (e) {
      if (mounted) bildir(context, hataMesaji(e), hata: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final malzemeler = (ref.watch(urunListesiProvider).value ?? const <Urun>[]).where((u) => u.tur == UrunTur.malzeme).toList();
    final gecmis = ref.watch(malzemeCikislariProvider(_aralik));
    return CikisOnayi(
      degisti: () => _liste.isNotEmpty,
      child: Scaffold(
      appBar: AppBar(title: const Text('Malzeme Çıkışı')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('Üretimde kullanmak için depodan aldığınız malzemeyi girin; stoktan düşer, raporda maliyete yazılır.',
            style: TextStyle(color: Renk.soluk)),
        const SizedBox(height: 12),
        UrunAramaAlani(
          ipucu: 'Malzeme ara veya okut',
          uygun: (u) => u.tur != UrunTur.uretim,
          onSec: (u, m) => _gir(u, onerilen: m),
        ),
        const SizedBox(height: 8),
        // Aynı malzemeler her gün kullanıldığı için tek dokunuşla seçilir
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final u in malzemeler.take(30)) ActionChip(label: Text(u.ad), onPressed: () => _gir(u)),
        ]),
        if (malzemeler.isEmpty)
          Text('Henüz malzeme yok. Ürün kartında türünü "Malzeme" yapın.', style: TextStyle(color: Renk.soluk)),
        const SizedBox(height: 16),
        for (final (u, m) in _liste)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(u.ad, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('Stokta ${miktar(u.stok)} ${u.birim.kisa}', style: TextStyle(color: m > u.stok ? Renk.kirmizi : null)),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              Text('${miktar(m)} ${u.birim.kisa}', style: const TextStyle(fontWeight: FontWeight.w700)),
              IconButton(
                tooltip: 'Çıkar',
                icon: const Icon(Icons.close),
                onPressed: _kaydediliyor ? null : () => setState(() => _liste.removeWhere((k) => k.$1.id == u.id)),
              ),
            ]),
            onTap: _kaydediliyor ? null : () => _gir(u),
          ),
        const Divider(height: 32),
        Text(_aralik == null ? 'Son çıkışlar' : 'Çıkışlar', style: const TextStyle(fontWeight: FontWeight.w700)),
        Align(
          alignment: Alignment.centerLeft,
          child: TarihAraligiCipi(secili: _aralik, onSecim: (a) => setState(() => _aralik = a)),
        ),
        AsyncGorunum(
          deger: gecmis,
          tekrarDene: () => ref.invalidate(malzemeCikislariProvider),
          veri: (cikislar) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (cikislar.isEmpty)
              Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('Kayıtlı çıkış yok', style: TextStyle(color: Renk.soluk))),
            for (final c in cikislar)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  c.kalemler.map((k) => '${k.$1} ${miktar(k.$2)} ${Birim.values.byName(k.$3).kisa}').join(', '),
                  style: c.iptal ? TextStyle(decoration: TextDecoration.lineThrough, color: Renk.soluk) : null,
                ),
                subtitle: Text('${_tarihSaat.format(c.tarih)}${c.iptal ? ' · iptal' : ''}'),
                onTap: () => _iptal(c),
              ),
          ]),
        ),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            onPressed: _kaydediliyor || _liste.isEmpty ? null : _kaydet,
            child: _kaydediliyor
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                : Text(_liste.isEmpty ? 'Malzeme seçin' : 'Çıkışı Kaydet (${_liste.length} malzeme)'),
          ),
        ),
      ),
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
    if (m == null || m <= 0) return setState(() => _hata = 'Miktar girin');
    Navigator.pop(context, m);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.urun.ad),
        content: TextField(
          controller: _miktar,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Kullanılan miktar (${widget.urun.birim.kisa})',
            helperText: 'Stokta ${miktar(widget.urun.stok)} ${widget.urun.birim.kisa}',
            errorText: _hata,
          ),
          onSubmitted: (_) => _tamam(),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
          FilledButton(onPressed: _tamam, child: const Text('Ekle')),
        ],
      );
}
