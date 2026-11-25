import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/format.dart';
import '../../core/hata.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import '../../shared/geri_al.dart';
import '../../shared/geri_don.dart';
import '../../shared/yenile.dart';
import '../oturum/oturum.dart';
import '../oturum/profil.dart';
import '../urun/urun.dart';
import '../urun/urun_deposu.dart';
import 'stok.dart';
import 'stok_deposu.dart';
import 'urun_arama_alani.dart';

final _tarih = DateFormat('dd.MM.yyyy');

/// Fire / zayi kaydı: ürün, parti (varsayılan: SKT'si en yakın), miktar ve sebep.
class FireEkrani extends ConsumerStatefulWidget {
  const FireEkrani({super.key, this.urunId, this.lotId});

  /// SKT riskinden gelindiyse ürün ve parti yeniden sorulmaz
  final String? urunId;
  final String? lotId;

  @override
  ConsumerState<FireEkrani> createState() => _FireEkraniState();
}

class _FireEkraniState extends ConsumerState<FireEkrani> {
  Urun? _urun;
  String? _lotId; // null = otomatik (FEFO)
  FireNeden? _neden;
  final _miktar = TextEditingController(text: '1');
  final _aciklama = TextEditingController();
  bool _kaydediliyor = false;

  /// Hazır gelen ürün yüklenirken arama alanı görünüp kaybolmasın
  late bool _yukleniyor = widget.urunId != null;

  @override
  void initState() {
    super.initState();
    if (widget.urunId != null) _hazirUrun();
  }

  Future<void> _hazirUrun() async {
    try {
      final urunler = await ref.read(urunListesiProvider.future);
      final lotlar = (await ref.read(acikLotlarProvider.future))[widget.urunId] ?? const <Lot>[];
      if (!mounted) return;
      final urun = urunler.where((u) => u.id == widget.urunId).firstOrNull;
      if (urun == null) return;
      _urunSec(urun, null, lotlar);
      final lot = lotlar.where((l) => l.id == widget.lotId).firstOrNull;
      if (lot == null) return;
      setState(() {
        _lotId = lot.id;
        _miktar.text = sayiYaz(lot.kalan);
        _neden = lot.sktGecti ? FireNeden.sktGecti : null;
      });
    } catch (e) {
      if (mounted) bildir(context, hataMesaji(e), hata: true);
    } finally {
      if (mounted) setState(() => _yukleniyor = false);
    }
  }

  @override
  void dispose() {
    _miktar.dispose();
    _aciklama.dispose();
    super.dispose();
  }

  void _urunSec(Urun u, double? m, List<Lot> lotlar) {
    setState(() {
      _urun = u;
      _miktar.text = sayiYaz(m ?? 1);
      // SKT'si geçmiş parti varsa onu öner ve sebebi "SKT geçti" yap
      final gecmis = lotlar.where((l) => l.sktGecti).firstOrNull;
      _lotId = gecmis?.id;
      if (gecmis != null) _neden = FireNeden.sktGecti;
    });
  }

  double? get _girilen => miktarOku(_miktar.text, tartili: _urun?.birim != Birim.adet);

  String? _hata(List<Lot> lotlar) {
    final m = _girilen;
    if (_urun == null) return 'Ürün seçin';
    if (m == null || m <= 0) return 'Miktar girin';
    if (_neden == null) return 'Fire sebebini seçin';
    final lot = lotlar.where((l) => l.id == _lotId).firstOrNull;
    if (lot != null && m > lot.kalan) return 'Bu partide ${miktar(lot.kalan)} ${_urun!.birim.kisa} var';
    return null;
  }

  Future<void> _kaydet(List<Lot> lotlar) async {
    final hata = _hata(lotlar);
    if (hata != null) return bildir(context, hata, hata: true);
    setState(() => _kaydediliyor = true);
    try {
      await ref.read(stokDeposuProvider).fireKaydet(
            urunId: _urun!.id!,
            miktar: _girilen!,
            neden: _neden!,
            lotId: _lotId,
            aciklama: _aciklama.text,
          );
      verileriYenile(ref);
      if (!mounted) return;
      final mesaj = 'Fire kaydedildi · ${_urun!.ad} ${miktar(_girilen!)} ${_urun!.birim.kisa}';
      final urunId = _urun!.id!;
      ref.read(profilProvider).value!.rol.yapar(Yetki.iptal)
          ? bildirGeriAl(context, mesaj, (kap) async {
              final depo = kap.read(stokDeposuProvider);
              final son = (await depo.fireler()).where((f) => f.urunId == urunId && !f.geriAlindi).firstOrNull;
              if (son != null) await depo.fireGeriAl(son.id);
            })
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
    final tumLotlar = ref.watch(acikLotlarProvider);
    final lotlar = _urun == null ? const <Lot>[] : (tumLotlar.value?[_urun!.id] ?? const <Lot>[]);

    return Scaffold(
      appBar: AppBar(title: const Text('Fire')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Bozulan, SKT\'si geçen, kırılan veya kaybolan ürünleri stoktan düşer. '
              'Fire tutarı raporlarda ayrıca gösterilir.', style: TextStyle(color: Renk.soluk)),
          const SizedBox(height: 16),
          if (_yukleniyor)
            const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
          else if (_urun == null) ...[
            UrunAramaAlani(
              ipucu: 'Fire verilecek ürünü ara veya okut',
              onSec: (u, m) => _urunSec(u, m, tumLotlar.value?[u.id] ?? const []),
            ),
            const SizedBox(height: 20),
            const _SonFireler(),
          ] else ...[
            Card(
              child: ListTile(
                title: Text(_urun!.ad, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('Stok ${miktar(_urun!.stok)} ${_urun!.birim.kisa}'),
                trailing: TextButton(onPressed: () => setState(() => _urun = null), child: const Text('Değiştir')),
              ),
            ),
            if (lotlar.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Text('Parti', style: TextStyle(fontWeight: FontWeight.w600)),
              RadioGroup<String?>(
                groupValue: _lotId,
                onChanged: (v) => setState(() => _lotId = v),
                child: Column(children: [
                  const RadioListTile<String?>(
                    contentPadding: EdgeInsets.zero,
                    value: null,
                    title: Text('Otomatik'),
                    subtitle: Text('Önce SKT\'si en yakın partiden düşülür'),
                  ),
                  for (final l in lotlar)
                    RadioListTile<String?>(
                      contentPadding: EdgeInsets.zero,
                      value: l.id,
                      title: Text('${l.lotNo} · ${miktar(l.kalan)} ${_urun!.birim.kisa}'),
                      subtitle: Text(
                        l.skt == null ? 'SKT yok' : '${l.sktGecti ? 'SKT geçti' : 'SKT'} ${_tarih.format(l.skt!)}',
                        style: TextStyle(color: l.sktGecti ? Renk.kirmizi : null),
                      ),
                    ),
                ]),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _miktar,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: 'Miktar (${_urun!.birim.kisa})'),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            const Text('Sebep', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final n in FireNeden.values)
                ChoiceChip(label: Text(n.etiket), selected: _neden == n, onSelected: (_) => setState(() => _neden = n)),
            ]),
            const SizedBox(height: 16),
            TextField(controller: _aciklama, decoration: const InputDecoration(labelText: 'Açıklama (isteğe bağlı)')),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Renk.kirmiziZemin, foregroundColor: Colors.white),
            onPressed: (_kaydediliyor || _urun == null) ? null : () => _kaydet(lotlar),
            child: _kaydediliyor
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                : const Text('Fireyi Kaydet'),
          ),
        ),
      ),
    );
  }
}

/// Son fireler; yanlış girilen geri alınabilir
class _SonFireler extends ConsumerWidget {
  const _SonFireler();

  Future<void> _geriAl(BuildContext context, WidgetRef ref, FireKaydi f) async {
    final onay = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Fire geri alınsın mı?'),
        content: Text('${f.urunAd} ${miktar(f.miktar)} ${f.birim.kisa} stoğa geri konur.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Geri al')),
        ],
      ),
    );
    if (onay != true || !context.mounted) return;
    try {
      await ref.read(stokDeposuProvider).fireGeriAl(f.id);
      verileriYenile(ref);
      if (context.mounted) bildir(context, 'Fire geri alındı');
    } catch (e) {
      if (context.mounted) bildir(context, hataMesaji(e), hata: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final liste = ref.watch(fireListesiProvider).value ?? const <FireKaydi>[];
    final geriAlir = ref.watch(profilProvider).value!.rol.yapar(Yetki.iptal);
    if (liste.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('Son fireler', style: TextStyle(fontWeight: FontWeight.w700)),
      for (final f in liste.take(20))
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(
            '${f.urunAd} · ${miktar(f.miktar)} ${f.birim.kisa}',
            style: f.geriAlindi ? TextStyle(decoration: TextDecoration.lineThrough, color: Renk.soluk) : null,
          ),
          subtitle: Text('${_tarih.format(f.tarih)} · ${f.neden.etiket}${f.geriAlindi ? ' · geri alındı' : ''}'),
          trailing: f.geriAlindi || !geriAlir ? null : TextButton(onPressed: () => _geriAl(context, ref, f), child: const Text('Geri al')),
        ),
    ]);
  }
}
