import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/format.dart';
import '../../core/hata.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import '../../shared/yenile.dart';
import '../oturum/oturum.dart';
import '../oturum/profil.dart';
import '../urun/urun.dart';
import '../urun/urun_deposu.dart';
import 'islem.dart';
import 'islem_deposu.dart';

final _tarihSaat = DateFormat('dd.MM.yyyy HH:mm');

/// İşlem fişi: kalemler, toplam ve iade / iptal.
/// İptal kaydı silmez, etkilerini geri alır (yalnızca yönetici).
/// İade yeni bir işlemdir: ürünler stoğa döner, tutar cariden düşülür veya para iade edilir.
class IslemDetayEkrani extends ConsumerWidget {
  const IslemDetayEkrani({super.key, required this.islemId});

  final String islemId;

  Future<void> _iptal(BuildContext context, WidgetRef ref) async {
    final neden = await showDialog<String>(context: context, builder: (_) => const _IptalPenceresi());
    if (neden == null) return;
    try {
      await ref.read(islemDeposuProvider).iptalEt(islemId, neden);
      verileriYenile(ref);
      if (context.mounted) bildir(context, 'İşlem iptal edildi; stok ve kasa geri alındı');
    } catch (e) {
      if (context.mounted) bildir(context, hataMesaji(e), hata: true);
    }
  }

  /// Aynı işlemi yeni bir kayıt olarak hazırlar: fiyat ve miktarlar dolu gelir,
  /// kullanıcı kontrol edip kendisi kaydeder. Arşivlenmiş ürünler atlanır.
  Future<void> _tekrarla(BuildContext context, WidgetRef ref, IslemOzeti i, List<IslemKalemi> kalemler) async {
    final urunler = await ref.read(urunListesiProvider.future);
    final sepet = [
      for (final k in kalemler)
        if (urunler.where((u) => u.id == k.urunId).firstOrNull case final u?)
          SepetKalemi(urun: u, miktar: k.miktar, birimFiyat: k.birimFiyat, iskontoOrani: k.iskontoOrani),
    ];
    if (!context.mounted) return;
    if (kalemler.isNotEmpty && sepet.isEmpty) {
      return bildir(context, 'Bu işlemdeki ürünler arşivlenmiş', hata: true);
    }
    if (sepet.length < kalemler.length) bildir(context, 'Arşivlenmiş ürünler atlandı');
    final yol = i.tip == 'satis' ? '/satis' : '/alis';
    await context.push(
      '$yol${i.cariId == null ? '' : '?cari=${i.cariId}'}',
      extra: IslemTaslagi(sepet: sepet, urunsuzTutar: kalemler.isEmpty ? i.genelToplam : null),
    );
  }

  Future<void> _iade(BuildContext context, WidgetRef ref, IslemOzeti islem, List<IslemKalemi> kalemler) async {
    final iade = await showModalBottomSheet<(List<(String, double)>, bool)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _IadePenceresi(islem: islem, kalemler: kalemler),
    );
    if (iade == null) return;
    try {
      await ref.read(islemDeposuProvider).iadeKaydet(islem.id, iade.$1, paraIadesi: iade.$2);
      verileriYenile(ref);
      if (context.mounted) bildir(context, 'İade kaydedildi');
    } catch (e) {
      if (context.mounted) bildir(context, hataMesaji(e), hata: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rol = ref.watch(profilProvider).value!.rol;
    return Scaffold(
      appBar: AppBar(title: const Text('İşlem')),
      body: AsyncGorunum(
        deger: ref.watch(islemDetayProvider(islemId)),
        tekrarDene: () => ref.invalidate(islemDetayProvider(islemId)),
        veri: (veri) {
          final (i, kalemler) = veri;
          final iadeYetkisi = i.tip == 'satis' ? rol != Rol.depo : rol != Rol.satis;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Text(i.tipAdi, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                      const Spacer(),
                      if (i.iptal)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(color: Renk.kirmiziAcik, borderRadius: BorderRadius.circular(6)),
                          child: const Text('İPTAL', style: TextStyle(color: Renk.kirmizi, fontWeight: FontWeight.w700)),
                        ),
                    ]),
                    const SizedBox(height: 4),
                    Text(_tarihSaat.format(i.tarih), style: const TextStyle(color: Renk.soluk)),
                    Text(i.cariAd ?? 'Perakende', style: const TextStyle(color: Renk.soluk)),
                    if (i.aciklama != null) Text(i.aciklama!, style: const TextStyle(color: Renk.soluk)),
                    if (i.iptal && i.iptalNedeni != null)
                      Text('İptal nedeni: ${i.iptalNedeni}', style: const TextStyle(color: Renk.kirmizi)),
                    const Divider(height: 24),
                    Row(children: [
                      const Text('Toplam'),
                      const Spacer(),
                      Text(para(i.genelToplam), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                    ]),
                  ]),
                ),
              ),
              const SizedBox(height: 16),
              if (kalemler.isEmpty)
                const Text('Ürünsüz işlem (sadece tutar)', style: TextStyle(color: Renk.soluk))
              else
                for (final k in kalemler)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(k.urunAd),
                    subtitle: Text([
                      '${miktar(k.miktar)} ${k.birim.kisa} × ${para(k.birimFiyat)}',
                      if (k.iskontoOrani > 0) '%${sayiYaz(k.iskontoOrani)} iskonto',
                      if (k.iadeEdilen > 0) '${miktar(k.iadeEdilen)} ${k.birim.kisa} iade edildi',
                    ].join(' · ')),
                    trailing: Text(para(k.satirToplam), style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
              const SizedBox(height: 24),
              if ((i.tip == 'satis' || i.tip == 'alis') && iadeYetkisi) ...[
                FilledButton.icon(
                  icon: const Icon(Icons.repeat),
                  label: const Text('Bu İşlemi Tekrarla'),
                  onPressed: () => _tekrarla(context, ref, i, kalemler),
                ),
                const SizedBox(height: 8),
              ],
              if (i.iadeEdilebilir && iadeYetkisi && kalemler.any((k) => k.iadeEdilebilir > 0))
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  icon: const Icon(Icons.undo),
                  label: Text(i.tip == 'satis' ? 'Müşteriden İade Al' : 'Tedarikçiye İade Et'),
                  onPressed: () => _iade(context, ref, i, kalemler),
                ),
              if (!i.iptal && rol == Rol.patron) ...[
                const SizedBox(height: 8),
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: Renk.kirmizi),
                  icon: const Icon(Icons.cancel_outlined),
                  label: const Text('İşlemi İptal Et'),
                  onPressed: () => _iptal(context, ref),
                ),
                const Text(
                  'Yanlış girilen işlemler için. Kayıt silinmez; stok, cari ve kasa etkileri geri alınır.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Renk.soluk, fontSize: 12),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _IptalPenceresi extends StatefulWidget {
  const _IptalPenceresi();

  @override
  State<_IptalPenceresi> createState() => _IptalPenceresiState();
}

class _IptalPenceresiState extends State<_IptalPenceresi> {
  final _neden = TextEditingController();
  String? _hata;

  @override
  void dispose() {
    _neden.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('İşlem iptal edilsin mi?'),
      content: TextField(
        controller: _neden,
        autofocus: true,
        decoration: InputDecoration(labelText: 'İptal nedeni', hintText: 'Örn. yanlış müşteri seçildi', errorText: _hata),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: Renk.kirmizi),
          onPressed: () {
            if (_neden.text.trim().isEmpty) return setState(() => _hata = 'Neden yazın');
            Navigator.pop(context, _neden.text.trim());
          },
          child: const Text('İptal Et'),
        ),
      ],
    );
  }
}

class _IadePenceresi extends StatefulWidget {
  const _IadePenceresi({required this.islem, required this.kalemler});

  final IslemOzeti islem;
  final List<IslemKalemi> kalemler;

  @override
  State<_IadePenceresi> createState() => _IadePenceresiState();
}

class _IadePenceresiState extends State<_IadePenceresi> {
  late final List<double> _miktarlar = [for (final _ in widget.kalemler) 0];
  late bool _paraIadesi = widget.islem.cariId == null;

  bool get _satis => widget.islem.tip == 'satis';

  double get _toplam {
    var t = 0.0;
    for (var i = 0; i < widget.kalemler.length; i++) {
      final k = widget.kalemler[i];
      t += (_miktarlar[i] * k.birimFiyat * (1 - k.iskontoOrani / 100) * 100).roundToDouble() / 100;
    }
    // Fişin genel iskontosu da yansır; asıl hesap sunucuda aynı kuralla yapılır
    return (t * widget.islem.odemeOrani * 100).roundToDouble() / 100;
  }

  void _degistir(int i, double fark) {
    final k = widget.kalemler[i];
    setState(() => _miktarlar[i] = (_miktarlar[i] + fark).clamp(0, k.iadeEdilebilir).toDouble());
  }

  @override
  Widget build(BuildContext context) {
    final perakende = widget.islem.cariId == null;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(_satis ? 'Müşteriden iade al' : 'Tedarikçiye iade et', style: Theme.of(context).textTheme.titleMedium),
        const Text('İade edilecek miktarları seçin', style: TextStyle(color: Renk.soluk)),
        const SizedBox(height: 8),
        Flexible(
          child: ListView(shrinkWrap: true, children: [
            for (var i = 0; i < widget.kalemler.length; i++)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(widget.kalemler[i].urunAd),
                subtitle: Text('En fazla ${miktar(widget.kalemler[i].iadeEdilebilir)} ${widget.kalemler[i].birim.kisa}'),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(tooltip: 'Azalt', onPressed: () => _degistir(i, -1), icon: const Icon(Icons.remove_circle_outline)),
                  SizedBox(
                    width: 44,
                    child: Text(miktar(_miktarlar[i]), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                  IconButton(tooltip: 'Artır', onPressed: () => _degistir(i, 1), icon: const Icon(Icons.add_circle_outline)),
                  if (widget.kalemler[i].birim != Birim.adet)
                    TextButton(onPressed: () => _degistir(i, widget.kalemler[i].iadeEdilebilir), child: const Text('Tümü')),
                ]),
              ),
          ]),
        ),
        const Divider(),
        if (!perakende)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _paraIadesi,
            onChanged: (v) => setState(() => _paraIadesi = v),
            title: Text(_satis ? 'Parayı nakit iade et' : 'Parayı nakit geri al'),
            subtitle: Text(_paraIadesi
                ? (_satis ? 'Tutar kasadan çıkar' : 'Tutar kasaya girer')
                : (_satis ? 'Tutar müşterinin borcundan düşülür' : 'Tutar tedarikçiye borcumuzdan düşülür')),
          )
        else
          const Text('Perakende satışta iade tutarı nakit olarak geri ödenir.', style: TextStyle(color: Renk.soluk)),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _toplam <= 0
              ? null
              : () => Navigator.pop(
                    context,
                    (
                      [for (var i = 0; i < widget.kalemler.length; i++) (widget.kalemler[i].id, _miktarlar[i])],
                      _paraIadesi,
                    ),
                  ),
          child: Text(_toplam <= 0 ? 'Miktar seçin' : 'İadeyi Kaydet · ${para(_toplam)}'),
        ),
      ]),
    );
  }
}
