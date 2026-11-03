import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/format.dart';
import '../../core/hata.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import '../ana_sayfa/ozet.dart';
import '../urun/urun.dart';
import '../urun/urun_deposu.dart';
import 'stok.dart';
import 'stok_deposu.dart';
import 'urun_arama_alani.dart';

final _tarih = DateFormat('dd.MM.yyyy');

/// Fire / zayi kaydı: ürün, parti (varsayılan: SKT'si en yakın), miktar ve sebep.
class FireEkrani extends ConsumerStatefulWidget {
  const FireEkrani({super.key});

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

  String? _hata(List<Lot> lotlar) {
    final m = sayiOku(_miktar.text);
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
            miktar: sayiOku(_miktar.text)!,
            neden: _neden!,
            lotId: _lotId,
            aciklama: _aciklama.text,
          );
      ref.invalidate(urunListesiProvider);
      ref.invalidate(acikLotlarProvider);
      ref.invalidate(anaSayfaOzetiProvider);
      if (!mounted) return;
      bildir(context, 'Fire kaydedildi · ${_urun!.ad} ${_miktar.text} ${_urun!.birim.kisa}');
      context.pop();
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
          const Text('Bozulan, SKT\'si geçen, kırılan veya kaybolan ürünleri stoktan düşer. '
              'Fire tutarı raporlarda ayrıca gösterilir.', style: TextStyle(color: Renk.soluk)),
          const SizedBox(height: 16),
          if (_urun == null)
            UrunAramaAlani(
              ipucu: 'Fire verilecek ürünü ara veya okut',
              onSec: (u, m) => _urunSec(u, m, tumLotlar.value?[u.id] ?? const []),
            )
          else ...[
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
            style: FilledButton.styleFrom(backgroundColor: Renk.kirmizi),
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
