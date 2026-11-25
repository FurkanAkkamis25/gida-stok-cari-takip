import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/format.dart';
import '../../core/hata.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import '../../shared/geri_al.dart';
import '../../shared/iptal_penceresi.dart';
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
    final neden = await iptalNedeniSor(context);
    if (neden == null) return;
    try {
      await ref.read(islemDeposuProvider).iptalEt(islemId, neden);
      verileriYenile(ref);
      if (context.mounted) {
        bildirGeriAl(context, 'İşlem iptal edildi; stok ve kasa geri alındı',
            (kap) => kap.read(islemDeposuProvider).iptalGeriAl(islemId), basari: 'İptal geri alındı');
      }
    } catch (e) {
      if (context.mounted) bildir(context, hataMesaji(e), hata: true);
    }
  }

  Future<void> _iptalGeriAl(BuildContext context, WidgetRef ref, IslemOzeti i) async {
    if (!await iptaliGeriAlSor(context, '${i.tipAdi} · ${para(i.genelToplam)}') || !context.mounted) return;
    try {
      await ref.read(islemDeposuProvider).iptalGeriAl(islemId);
      verileriYenile(ref);
      if (context.mounted) bildir(context, 'İptal geri alındı');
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
      final id = await ref.read(islemDeposuProvider).iadeKaydet(islem.id, iade.$1, paraIadesi: iade.$2);
      verileriYenile(ref);
      if (!context.mounted) return;
      ref.read(profilProvider).value!.rol.yapar(Yetki.iptal)
          ? bildirGeriAl(context, 'İade kaydedildi', (kap) => kap.read(islemDeposuProvider).iptalEt(id, 'Hemen geri alındı'))
          : bildir(context, 'İade kaydedildi');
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
          final iadeYetkisi = rol.yapar(i.tip == 'satis' ? Yetki.satis : Yetki.depo);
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
                          child: Text('İPTAL', style: TextStyle(color: Renk.kirmizi, fontWeight: FontWeight.w700)),
                        ),
                    ]),
                    const SizedBox(height: 4),
                    Text(_tarihSaat.format(i.tarih), style: TextStyle(color: Renk.soluk)),
                    Text(i.cariAd ?? 'Perakende', style: TextStyle(color: Renk.soluk)),
                    if (i.aciklama != null) Text(i.aciklama!, style: TextStyle(color: Renk.soluk)),
                    if (i.iptal && i.iptalNedeni != null)
                      Text('İptal nedeni: ${i.iptalNedeni}', style: TextStyle(color: Renk.kirmizi)),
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
                Text('Ürünsüz işlem (sadece tutar)', style: TextStyle(color: Renk.soluk))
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
              if (i.iptal && !i.tip.endsWith('_iade') && rol.yapar(Yetki.iptal))
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  icon: const Icon(Icons.undo),
                  label: const Text('İptali Geri Al'),
                  onPressed: () => _iptalGeriAl(context, ref, i),
                ),
              if (!i.iptal && rol.yapar(Yetki.iptal)) ...[
                const SizedBox(height: 8),
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: Renk.kirmizi),
                  icon: const Icon(Icons.cancel_outlined),
                  label: const Text('İşlemi İptal Et'),
                  onPressed: () => _iptal(context, ref),
                ),
                Text(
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

  /// Tartılı üründe (ör. 2,5 kg) ya da büyük adetlerde miktar elle yazılır
  Future<void> _miktarYaz(int i) async {
    final k = widget.kalemler[i];
    final alan = TextEditingController(text: _miktarlar[i] == 0 ? '' : miktar(_miktarlar[i]));
    final girilen = await showDialog<double>(
      context: context,
      builder: (c) {
        void tamam() => Navigator.pop(c, miktarOku(alan.text, tartili: k.birim != Birim.adet) ?? 0);
        return AlertDialog(
          title: Text(k.urunAd),
          content: TextField(
            controller: alan,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'İade miktarı (${k.birim.kisa})',
              helperText: 'En fazla ${miktar(k.iadeEdilebilir)} ${k.birim.kisa}',
            ),
            onSubmitted: (_) => tamam(),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Vazgeç')),
            TextButton(onPressed: tamam, child: const Text('Tamam')),
          ],
        );
      },
    );
    if (girilen == null || !mounted) return;
    final adetli = k.birim == Birim.adet ? girilen.floorToDouble() : girilen;
    if (adetli > k.iadeEdilebilir) bildir(context, 'En fazla ${miktar(k.iadeEdilebilir)} ${k.birim.kisa} iade edilebilir');
    setState(() => _miktarlar[i] = adetli.clamp(0, k.iadeEdilebilir).toDouble());
  }

  @override
  Widget build(BuildContext context) {
    final perakende = widget.islem.cariId == null;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(_satis ? 'Müşteriden iade al' : 'Tedarikçiye iade et', style: Theme.of(context).textTheme.titleMedium),
        Text('İade edilecek miktarları seçin', style: TextStyle(color: Renk.soluk)),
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
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => _miktarYaz(i),
                    child: Tooltip(
                      message: 'Miktarı yaz',
                      child: Container(
                        width: 56,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(border: Border.all(color: Renk.cizgi), borderRadius: BorderRadius.circular(8)),
                        child: Text(miktar(_miktarlar[i]), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ),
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
          Text('Perakende satışta iade tutarı nakit olarak geri ödenir.', style: TextStyle(color: Renk.soluk)),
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
