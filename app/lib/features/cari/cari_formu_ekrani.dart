import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:go_router/go_router.dart';

import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/hata.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import '../../shared/geri_al.dart';
import '../../shared/geri_don.dart';
import '../../shared/yenile.dart';
import '../oturum/oturum.dart';
import 'cari.dart';
import 'cari_deposu.dart';
import 'cari_listesi_ekrani.dart';
import 'telefon_eylemleri.dart';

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
  bool _aktif = true;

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
    _eski = c;
    _vade.text = '${c.varsayilanVadeGun}';
    _notlar.text = c.notlar ?? '';
    _aktif = c.aktif;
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

  /// Rehberden seçilen kişinin numarasını yazar; ad boşsa adını da doldurur
  Future<void> _rehberdenSec() async {
    try {
      final kisi = await ref.read(telefonEylemleriProvider).rehberdenSec();
      if (kisi == null || !mounted) return;
      if (kisi.telefon != null) _telefon.text = kisi.telefon!;
      if (_ad.text.trim().isEmpty && kisi.ad != null) _ad.text = kisi.ad!;
    } catch (_) {
      if (mounted) bildir(context, 'Rehber açılamadı', hata: true);
    }
  }

  /// Kartın açıldığı hali; güncelleme ve silme geri alınırken kullanılır
  Cari? _eski;

  bool get _degisti =>
      _ad.text.trim() != (_eski?.ad ?? '') ||
      _telefon.text.trim() != (_eski?.telefon ?? '') ||
      _vergiNo.text.trim() != (_eski?.vergiNo ?? '') ||
      _adres.text.trim() != (_eski?.adres ?? '') ||
      _notlar.text.trim() != (_eski?.notlar ?? '');

  Future<void> _kaydet(String firmaId) async {
    if (!_form.currentState!.validate()) return bildir(context, 'Eksik veya hatalı alanları düzeltin', hata: true);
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
      verileriYenile(ref);
      if (!mounted) return;
      final eski = _eski;
      eski == null
          ? bildir(context, '${_tip.etiket} eklendi')
          : bildirGeriAl(context, 'Kayıt güncellendi', (kap) => kap.read(cariDeposuProvider).kaydet(firmaId, eski));
      context.geriDon(yedek: '/cariler');
    } catch (e) {
      if (mounted) bildir(context, hataMesaji(e), hata: true);
    } finally {
      if (mounted) setState(() => _kaydediliyor = false);
    }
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
    if (arsivle) {
      final bakiye = ref.read(cariListesiProvider).value?.where((c) => c.id == widget.cariId).firstOrNull?.bakiye ?? 0;
      final uyari = switch (bakiye) {
        > 0 => 'Bu carinin ${para(bakiye)} borcu var. ',
        < 0 => 'Bu cariye ${para(-bakiye)} borcunuz var. ',
        _ => '',
      };
      if (!await _onayla(
        '${_tip.etiket} arşivlensin mi?',
        '${uyari}Arşivlenen kayıt listelerde ve işlem ekranlarında görünmez. Geçmiş hareketleri korunur, '
            'istediğiniz zaman arşivden çıkarabilirsiniz.',
        'Arşivle',
      )) {
        return;
      }
    }
    try {
      await ref.read(cariDeposuProvider).aktifligiDegistir(widget.cariId!, aktif: !arsivle);
      verileriYenile(ref);
      if (!mounted) return;
      final id = widget.cariId!;
      bildirGeriAl(context, arsivle ? '${_tip.etiket} arşivlendi' : '${_tip.etiket} arşivden çıkarıldı',
          (kap) => kap.read(cariDeposuProvider).aktifligiDegistir(id, aktif: arsivle));
      context.go('/cariler');
    } catch (e) {
      if (mounted) bildir(context, hataMesaji(e), hata: true);
    }
  }

  Future<void> _sil() async {
    if (!await _onayla(
      '${_tip.etiket} kalıcı olarak silinsin mi?',
      'Hareketi olan kayıtlar silinemez, onları arşivleyebilirsiniz.',
      'Sil',
      tehlikeli: true,
    )) {
      return;
    }
    try {
      await ref.read(cariDeposuProvider).sil(widget.cariId!);
      verileriYenile(ref);
      if (!mounted) return;
      final e = _eski!;
      final firmaId = ref.read(profilProvider).value!.firmaId;
      bildirGeriAl(
        context,
        '${_tip.etiket} silindi',
        (kap) => kap.read(cariDeposuProvider).kaydet(
              firmaId,
              Cari(tip: e.tip, ad: e.ad, telefon: e.telefon, vergiNo: e.vergiNo, adres: e.adres, varsayilanVadeGun: e.varsayilanVadeGun, notlar: e.notlar),
            ),
      );
      context.go('/cariler');
    } catch (e) {
      if (mounted) bildir(context, hataMesaji(e), hata: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profil = ref.watch(profilProvider).value!;
    final tipler = cariTipleri(profil.rol);

    return CikisOnayi(
      degisti: () => _degisti,
      child: Scaffold(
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
              // Kaydırılınca ekrandan çıkan alanlar da denetlensin (listeden düşen alan atlanırdı)
              cacheExtent: 10000,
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
                  decoration: InputDecoration(
                    labelText: 'Telefon',
                    prefixIcon: const Icon(Icons.phone_outlined),
                    suffixIcon: !Config.telefonOzellikleri
                        ? null
                        : IconButton(
                            tooltip: 'Rehberden seç',
                            icon: const Icon(Icons.contacts_outlined),
                            onPressed: _rehberdenSec,
                          ),
                  ),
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
                if (!_yeni && profil.rol.yonetici) ...[
                  const SizedBox(height: 12),
                  if (!_aktif)
                    Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: Text('Bu kayıt arşivde; listelerde ve işlem ekranlarında görünmüyor.',
                          textAlign: TextAlign.center, style: TextStyle(color: Renk.soluk)),
                    ),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _kaydediliyor ? null : _arsivDegistir,
                        icon: Icon(_aktif ? Icons.archive_outlined : Icons.unarchive_outlined),
                        label: Text(_aktif ? 'Arşivle' : 'Arşivden çıkar'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(foregroundColor: Renk.kirmizi),
                        onPressed: _kaydediliyor ? null : _sil,
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('Sil'),
                      ),
                    ),
                  ]),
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
