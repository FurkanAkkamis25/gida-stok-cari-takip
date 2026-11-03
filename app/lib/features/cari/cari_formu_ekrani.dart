import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/hata.dart';
import '../../shared/async_gorunum.dart';
import '../ana_sayfa/ozet.dart';
import '../oturum/oturum.dart';
import 'cari.dart';
import 'cari_deposu.dart';
import 'cari_listesi_ekrani.dart';

/// Müşteri / tedarikçi kartı. Hareket geçmişi ve tahsilat 7. haftada eklenecek.
class CariFormuEkrani extends ConsumerStatefulWidget {
  const CariFormuEkrani({super.key, this.cariId, this.tip = CariTip.musteri});

  final String? cariId;
  final CariTip tip;

  @override
  ConsumerState<CariFormuEkrani> createState() => _CariFormuEkraniState();
}

class _CariFormuEkraniState extends ConsumerState<CariFormuEkrani> {
  final _form = GlobalKey<FormState>();
  final _ad = TextEditingController();
  final _telefon = TextEditingController();
  final _vergiNo = TextEditingController();
  final _adres = TextEditingController();
  final _vade = TextEditingController(text: '0');
  final _notlar = TextEditingController();
  late CariTip _tip = widget.tip;

  late final Future<void> _yukleme;
  bool _kaydediliyor = false;

  bool get _yeni => widget.cariId == null;

  @override
  void initState() {
    super.initState();
    _yukleme = _yeni ? Future.value() : _yukle();
  }

  Future<void> _yukle() async {
    final c = await ref.read(cariDeposuProvider).cari(widget.cariId!);
    _tip = c.tip;
    _ad.text = c.ad;
    _telefon.text = c.telefon ?? '';
    _vergiNo.text = c.vergiNo ?? '';
    _adres.text = c.adres ?? '';
    _vade.text = '${c.varsayilanVadeGun}';
    _notlar.text = c.notlar ?? '';
    // Başlık (Müşteri / Tedarikçi Kartı) form dışında; yüklenen türle yenilensin
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final c in [_ad, _telefon, _vergiNo, _adres, _vade, _notlar]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _kaydet(String firmaId) async {
    if (!_form.currentState!.validate()) return;
    setState(() => _kaydediliyor = true);
    try {
      await ref.read(cariDeposuProvider).kaydet(
            firmaId,
            Cari(
              id: widget.cariId,
              tip: _tip,
              ad: _ad.text,
              telefon: _telefon.text,
              vergiNo: _vergiNo.text,
              adres: _adres.text,
              varsayilanVadeGun: int.tryParse(_vade.text.trim()) ?? 0,
              notlar: _notlar.text,
            ),
          );
      ref.invalidate(cariListesiProvider);
      ref.invalidate(anaSayfaOzetiProvider);
      if (!mounted) return;
      bildir(context, _yeni ? '${_tip.etiket} eklendi' : 'Kayıt güncellendi');
      context.pop();
    } catch (e) {
      if (mounted) bildir(context, hataMesaji(e), hata: true);
    } finally {
      if (mounted) setState(() => _kaydediliyor = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profil = ref.watch(profilProvider).value!;
    final tipler = cariTipleri(profil.rol);

    return Scaffold(
      appBar: AppBar(title: Text(_yeni ? 'Yeni ${_tip.etiket}' : '${_tip.etiket} Kartı')),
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
              padding: const EdgeInsets.all(16),
              children: [
                if (_yeni && tipler.length > 1) ...[
                  SegmentedButton<CariTip>(
                    segments: [for (final t in tipler) ButtonSegment(value: t, label: Text(t.etiket))],
                    selected: {_tip},
                    onSelectionChanged: (s) => setState(() => _tip = s.first),
                  ),
                  const SizedBox(height: 16),
                ],
                TextFormField(
                  controller: _ad,
                  autofocus: _yeni,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: _tip == CariTip.musteri ? 'Ad soyad / işletme adı *' : 'Firma adı *',
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Ad gerekli' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _telefon,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Telefon', prefixIcon: Icon(Icons.phone_outlined)),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _vade,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Varsayılan vade (gün)',
                    helperText: _tip == CariTip.musteri
                        ? 'Veresiye satışta borcun kaç gün içinde ödenmesi bekleniyor'
                        : 'Tedarikçiye borcun kaç gün içinde ödenmesi gerekiyor',
                  ),
                  validator: (v) {
                    final g = int.tryParse((v ?? '').trim());
                    return (g == null || g < 0) ? '0 veya daha büyük bir tam sayı girin' : null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(controller: _vergiNo, decoration: const InputDecoration(labelText: 'Vergi no / TC kimlik no')),
                const SizedBox(height: 12),
                TextFormField(controller: _adres, maxLines: 2, decoration: const InputDecoration(labelText: 'Adres')),
                const SizedBox(height: 12),
                TextFormField(controller: _notlar, maxLines: 2, decoration: const InputDecoration(labelText: 'Notlar')),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _kaydediliyor ? null : () => _kaydet(profil.firmaId),
                  child: _kaydediliyor
                      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                      : const Text('Kaydet'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
