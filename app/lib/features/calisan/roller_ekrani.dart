import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/hata.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import '../../shared/geri_al.dart';
import '../oturum/oturum.dart';
import '../oturum/profil.dart';
import 'calisan.dart';

/// Rolü açar / değiştirir; kaydedilirse adını döndürür
Future<String?> rolDuzenle(BuildContext context, WidgetRef ref, {Rol? rol}) async {
  final sonuc = await showDialog<(String, Set<Yetki>)>(
    context: context,
    builder: (_) => _RolPenceresi(rol: rol, mevcutAdlar: [
      ...Rol.hazir.map((r) => r.etiket),
      ...?ref.read(rollerProvider).value?.where((r) => r.id != rol?.id).map((r) => r.etiket),
    ]),
  );
  if (sonuc == null || !context.mounted) return null;
  try {
    await ref.read(calisanDeposuProvider).rolKaydet(
          firmaId: ref.read(profilProvider).value!.firmaId,
          id: rol?.id,
          ad: sonuc.$1,
          yetkiler: sonuc.$2,
        );
    ref
      ..invalidate(rollerProvider)
      ..invalidate(calisanlarProvider);
    if (context.mounted) {
      final firmaId = ref.read(profilProvider).value!.firmaId;
      rol == null
          ? bildir(context, 'Rol kaydedildi')
          : bildirGeriAl(context, 'Rol değiştirildi',
              (kap) => kap.read(calisanDeposuProvider).rolKaydet(firmaId: firmaId, id: rol.id, ad: rol.etiket, yetkiler: rol.yetkiler));
    }
    return sonuc.$1;
  } catch (e) {
    if (context.mounted) bildir(context, hataMesaji(e), hata: true);
    return null;
  }
}

/// Yönetici: işletmeye özel roller (garson, usta, müdür...) ve yetkileri
class RollerEkrani extends ConsumerWidget {
  const RollerEkrani({super.key});

  Future<void> _sil(BuildContext context, WidgetRef ref, Rol rol) async {
    final calisanlar = await ref.read(calisanlarProvider.future);
    if (!context.mounted) return;
    final kullanan = calisanlar.where((c) => c.rol == rol).map((c) => c.adSoyad).toList();
    if (kullanan.isNotEmpty) {
      return bildir(context, 'Bu rol kullanılıyor: ${kullanan.join(', ')}. Önce rollerini değiştirin.', hata: true);
    }
    final onay = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('${rol.etiket} rolü silinsin mi?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Vazgeç')),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Renk.kirmizi),
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Rolü sil'),
          ),
        ],
      ),
    );
    if (onay != true || !context.mounted) return;
    try {
      await ref.read(calisanDeposuProvider).rolSil(rol.id!);
      ref.invalidate(rollerProvider);
      if (context.mounted) {
        final firmaId = ref.read(profilProvider).value!.firmaId;
        bildirGeriAl(context, 'Rol silindi',
            (kap) => kap.read(calisanDeposuProvider).rolKaydet(firmaId: firmaId, ad: rol.etiket, yetkiler: rol.yetkiler));
      }
    } catch (e) {
      // Silinmiş bir çalışanın kaydı bu role bağlı kalmış olabilir
      final mesaj = hataMesaji(e).contains('bağlı') ? 'Bu rol kullanılmış bir hesaba bağlı, silinemez' : hataMesaji(e);
      if (context.mounted) bildir(context, mesaj, hata: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        appBar: AppBar(title: const Text('Roller')),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => rolDuzenle(context, ref),
          icon: const Icon(Icons.add),
          label: const Text('Rol Ekle'),
        ),
        body: AsyncGorunum(
          deger: ref.watch(rollerProvider),
          tekrarDene: () => ref.invalidate(rollerProvider),
          veri: (ozeller) => ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 96), children: [
            Text(
              'Garson, usta, şube müdürü gibi kendi rollerinizi oluşturun ve ne yapabileceklerini seçin. '
              'Çalışan yönetimi, ilk kurulum ve silme yalnızca yöneticidedir.',
              style: TextStyle(color: Renk.soluk),
            ),
            const SizedBox(height: 12),
            for (final r in ozeller)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text(r.etiket, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(r.ozet),
                  onTap: () => rolDuzenle(context, ref, rol: r),
                  trailing: IconButton(
                    tooltip: 'Rolü sil',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _sil(context, ref, r),
                  ),
                ),
              ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('Hazır roller', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
            for (final r in Rol.hazir)
              ListTile(contentPadding: EdgeInsets.zero, title: Text(r.etiket), subtitle: Text(r.ozet)),
          ]),
        ),
      );
}

class _RolPenceresi extends StatefulWidget {
  const _RolPenceresi({this.rol, required this.mevcutAdlar});
  final Rol? rol;
  final List<String> mevcutAdlar;

  @override
  State<_RolPenceresi> createState() => _RolPenceresiState();
}

class _RolPenceresiState extends State<_RolPenceresi> {
  late final _ad = TextEditingController(text: widget.rol?.etiket);
  late final _yetkiler = {...?widget.rol?.yetkiler};
  String? _hata;

  @override
  void dispose() {
    _ad.dispose();
    super.dispose();
  }

  void _kaydet() {
    final ad = _ad.text.trim();
    if (ad.isEmpty) return setState(() => _hata = 'Rol adı girin');
    if (widget.mevcutAdlar.any((m) => metinSade(m) == metinSade(ad))) return setState(() => _hata = 'Bu adda bir rol var');
    if (_yetkiler.isEmpty) return setState(() => _hata = 'En az bir yetki seçin');
    Navigator.pop(context, (ad, _yetkiler));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.rol == null ? 'Yeni rol' : 'Rolü düzenle'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextField(
                controller: _ad,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(labelText: 'Rol adı', hintText: 'Garson, usta, müdür…', errorText: _hata),
              ),
              const SizedBox(height: 8),
              for (final y in Yetki.values)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(y.etiket),
                  subtitle: Text(y.aciklama),
                  value: _yetkiler.contains(y),
                  onChanged: (v) => setState(() {
                    _hata = null;
                    v! ? _yetkiler.add(y) : _yetkiler.remove(y);
                  }),
                ),
              if (_yetkiler.contains(Yetki.rapor))
                Text('Raporlar satılan malın maliyetini ve kârı da gösterir.', style: TextStyle(color: Renk.sari)),
              if (_yetkiler.contains(Yetki.satis) && !_yetkiler.contains(Yetki.kasa))
                Text('Kasa yetkisi olmadan veresiye bakiyeleri görünmez; tahsilat yapılamaz.', style: TextStyle(color: Renk.sari)),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
          FilledButton(onPressed: _kaydet, child: const Text('Kaydet')),
        ],
      );
}
