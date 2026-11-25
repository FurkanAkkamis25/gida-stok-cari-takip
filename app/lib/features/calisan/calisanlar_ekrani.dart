import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/hata.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import '../../shared/geri_al.dart';
import '../oturum/oturum.dart';
import '../oturum/profil.dart';
import 'calisan.dart';
import 'roller_ekrani.dart';

/// Yönetici: çalışan ekleme, rol değiştirme, kapatma, şifre sıfırlama ve silme.
class CalisanlarEkrani extends ConsumerWidget {
  const CalisanlarEkrani({super.key});

  Future<void> _calistir(BuildContext context, WidgetRef ref, Future<void> Function() is_, String basari,
      {Future<void> Function(ProviderContainer)? geriAl}) async {
    try {
      await is_();
      ref.invalidate(calisanlarProvider);
      if (!context.mounted) return;
      geriAl == null ? bildir(context, basari) : bildirGeriAl(context, basari, geriAl);
    } catch (e) {
      if (context.mounted) bildir(context, hataMesaji(e), hata: true);
    }
  }

  Future<void> _ekle(BuildContext context, WidgetRef ref) async {
    final sonuc = await showModalBottomSheet<(String, String, String, Rol)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _EklemePenceresi(),
    );
    if (sonuc == null || !context.mounted) return;
    final (ad, eposta, sifre, rol) = sonuc;
    await _calistir(
      context,
      ref,
      () => ref.read(calisanDeposuProvider).ekle(adSoyad: ad, eposta: eposta, sifre: sifre, rol: rol),
      '$ad eklendi. Giriş bilgilerini kendisine iletin.',
    );
  }

  Future<void> _sifreSifirla(BuildContext context, WidgetRef ref, Calisan c) async {
    final sifre = await sifreSor(context, baslik: '${c.adSoyad} için yeni şifre');
    if (sifre == null || !context.mounted) return;
    await _calistir(context, ref, () => ref.read(calisanDeposuProvider).sifreSifirla(c.id, sifre),
        'Şifre değiştirildi. Yeni şifreyi kendisine iletin.');
  }

  Future<void> _aktifDegistir(BuildContext context, WidgetRef ref, Calisan c) async {
    if (c.aktif) {
      final onay = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text('${c.adSoyad} kapatılsın mı?'),
          content: const Text('Uygulamaya erişimi hemen sona erer. Yaptığı işlemler kayıtlarda kalır. '
              'İstediğiniz zaman yeniden açabilirsiniz.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Vazgeç')),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Renk.kirmizi),
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Kapat'),
            ),
          ],
        ),
      );
      if (onay != true || !context.mounted) return;
    }
    await _calistir(context, ref, () => ref.read(calisanDeposuProvider).aktifligiDegistir(c.id, aktif: !c.aktif),
        c.aktif ? 'Erişim kapatıldı' : 'Erişim açıldı',
        geriAl: (kap) => kap.read(calisanDeposuProvider).aktifligiDegistir(c.id, aktif: c.aktif));
  }

  Future<void> _sil(BuildContext context, WidgetRef ref, Calisan c) async {
    final onay = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('${c.adSoyad} silinsin mi?'),
        content: const Text('Hesabı kalıcı olarak silinir, bir daha giriş yapamaz ve listeden kalkar. '
            'Yaptığı satış ve diğer işlemler kayıtlarda kalır. Bu işlem geri alınamaz.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Vazgeç')),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Renk.kirmizi),
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
    if (onay != true || !context.mounted) return;
    await _calistir(context, ref, () => ref.read(calisanDeposuProvider).sil(c.id), '${c.adSoyad} silindi');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roller = [...Rol.hazir, ...?ref.watch(rollerProvider).value];
    final benim = ref.watch(profilProvider).value?.id;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Çalışanlar'),
        actions: [TextButton(onPressed: () => context.push('/roller'), child: const Text('Roller'))],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _ekle(context, ref),
        icon: const Icon(Icons.person_add_alt),
        label: const Text('Çalışan Ekle'),
      ),
      body: AsyncGorunum(
        deger: ref.watch(calisanlarProvider),
        tekrarDene: () => ref.invalidate(calisanlarProvider),
        veri: (liste) => ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 96), children: [
          for (final c in liste)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(
                      child: Text(
                        c.id == benim ? '${c.adSoyad} (siz)' : c.adSoyad,
                        style: TextStyle(fontWeight: FontWeight.w700, color: c.aktif ? null : Renk.soluk),
                      ),
                    ),
                    if (!c.aktif) Text('Kapalı', style: TextStyle(color: Renk.kirmizi, fontWeight: FontWeight.w600)),
                  ]),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<Rol>(
                    key: ValueKey((c.id, c.rol)),
                    initialValue: c.rol,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: 'Rol', helperText: c.rol.ozet, helperMaxLines: 2),
                    items: [
                      for (final r in {...roller, c.rol}) DropdownMenuItem(value: r, child: Text(r.etiket, overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: !c.aktif
                        ? null
                        : (r) {
                            if (r != null && r != c.rol) {
                              _calistir(context, ref, () => ref.read(calisanDeposuProvider).rolDegistir(c.id, r), 'Rol değiştirildi',
                                  geriAl: (kap) => kap.read(calisanDeposuProvider).rolDegistir(c.id, c.rol));
                            }
                          },
                  ),
                  if (c.id != benim)
                    Wrap(spacing: 8, children: [
                      TextButton(onPressed: () => _sifreSifirla(context, ref, c), child: const Text('Şifre sıfırla')),
                      TextButton(
                        style: c.aktif ? TextButton.styleFrom(foregroundColor: Renk.kirmizi) : null,
                        onPressed: () => _aktifDegistir(context, ref, c),
                        child: Text(c.aktif ? 'Erişimi kapat' : 'Erişimi aç'),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(foregroundColor: Renk.kirmizi),
                        onPressed: () => _sil(context, ref, c),
                        child: const Text('Çalışanı sil'),
                      ),
                    ]),
                ]),
              ),
            ),
        ]),
      ),
    );
  }
}

class _EklemePenceresi extends ConsumerStatefulWidget {
  const _EklemePenceresi();

  @override
  ConsumerState<_EklemePenceresi> createState() => _EklemePenceresiState();
}

class _EklemePenceresiState extends ConsumerState<_EklemePenceresi> {
  final _form = GlobalKey<FormState>();
  final _ad = TextEditingController();
  final _eposta = TextEditingController();
  final _sifre = TextEditingController();
  Rol _rol = Rol.satis;

  @override
  void dispose() {
    _ad.dispose();
    _eposta.dispose();
    _sifre.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Çalışan ekle', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            TextFormField(
              controller: _ad,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Ad soyad'),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Ad soyad gerekli' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _eposta,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'E-posta (giriş için)'),
              validator: (v) => (v ?? '').contains('@') ? null : 'Geçerli bir e-posta girin',
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _sifre,
              decoration: const InputDecoration(labelText: 'Şifre', helperText: 'En az 8 karakter. Çalışan sonra değiştirebilir.'),
              validator: (v) => (v ?? '').length < 8 ? 'En az 8 karakter olmalı' : null,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<Rol>(
              key: ValueKey(_rol),
              initialValue: _rol,
              isExpanded: true,
              decoration: InputDecoration(labelText: 'Rol', helperText: _rol.ozet, helperMaxLines: 3),
              items: [
                for (final r in [...Rol.hazir, ...?ref.watch(rollerProvider).value])
                  DropdownMenuItem(value: r, child: Text(r.etiket, overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (r) => setState(() => _rol = r ?? _rol),
            ),
            TextButton.icon(
              onPressed: () async {
                final yeni = await rolDuzenle(context, ref);
                if (yeni == null) return;
                final roller = await ref.read(rollerProvider.future);
                final r = roller.where((r) => metinSade(r.etiket) == metinSade(yeni)).firstOrNull;
                if (r != null && mounted) setState(() => _rol = r);
              },
              icon: const Icon(Icons.add),
              label: const Text('Yeni rol oluştur'),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () {
                if (!_form.currentState!.validate()) return;
                Navigator.pop(context, (_ad.text.trim(), _eposta.text.trim(), _sifre.text, _rol));
              },
              child: const Text('Ekle'),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Yeni şifreyi iki kez sorar; geçerliyse döndürür
Future<String?> sifreSor(BuildContext context, {required String baslik}) =>
    showDialog<String>(context: context, builder: (_) => _SifrePenceresi(baslik: baslik));

class _SifrePenceresi extends StatefulWidget {
  const _SifrePenceresi({required this.baslik});
  final String baslik;

  @override
  State<_SifrePenceresi> createState() => _SifrePenceresiState();
}

class _SifrePenceresiState extends State<_SifrePenceresi> {
  final _form = GlobalKey<FormState>();
  final _sifre = TextEditingController();
  final _tekrar = TextEditingController();

  @override
  void dispose() {
    _sifre.dispose();
    _tekrar.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.baslik),
      content: Form(
        key: _form,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextFormField(
            controller: _sifre,
            autofocus: true,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Yeni şifre'),
            validator: (v) => (v ?? '').length < 8 ? 'En az 8 karakter olmalı' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _tekrar,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Yeni şifre (tekrar)'),
            validator: (v) => v != _sifre.text ? 'Şifreler aynı değil' : null,
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
        TextButton(
          onPressed: () {
            if (_form.currentState!.validate()) Navigator.pop(context, _sifre.text);
          },
          child: const Text('Değiştir'),
        ),
      ],
    );
  }
}
