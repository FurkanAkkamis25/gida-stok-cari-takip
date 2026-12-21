import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/hata.dart';
import '../../core/tercihler.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import '../calisan/calisanlar_ekrani.dart';
import '../rehber/rehber.dart';
import 'oturum.dart';
import 'profil.dart';

/// Hesap menüsü: çalışanlar, şifre değiştirme, çıkış.
/// [dugme] verilmezse baş harfli yuvarlak simge gösterilir.
class ProfilMenusu extends ConsumerWidget {
  const ProfilMenusu({super.key, required this.profil, this.dugme});

  final Profil profil;
  final Widget? dugme;

  Future<void> _sifreDegistir(BuildContext context, WidgetRef ref) async {
    final sifre = await sifreSor(context, baslik: 'Şifremi değiştir');
    if (sifre == null) return;
    try {
      await ref.read(oturumServisiProvider).sifreDegistir(sifre);
      if (context.mounted) bildir(context, 'Şifreniz değiştirildi');
    } catch (e) {
      if (context.mounted) bildir(context, hataMesaji(e), hata: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopupMenuButton<void>(
      tooltip: 'Hesap',
      icon: dugme == null ? ProfilSimgesi(profil: profil) : null,
      child: dugme,
      itemBuilder: (_) => [
        PopupMenuItem(
          enabled: false,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(profil.adSoyad, style: TextStyle(color: Renk.yazi)),
            subtitle: Text(profil.rol.etiket),
          ),
        ),
        const PopupMenuDivider(),
        if (profil.rol.yonetici)
          PopupMenuItem(
            onTap: () => context.push('/kurulum'),
            child: const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.rocket_launch_outlined),
              title: Text('İlk kurulum'),
            ),
          ),
        if (profil.rol.yonetici)
          PopupMenuItem(
            onTap: () => context.push('/calisanlar'),
            child: const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.group_outlined),
              title: Text('Çalışanlar'),
            ),
          ),
        if (profil.rol.yapar(Yetki.personel))
          PopupMenuItem(
            onTap: () => context.push('/personel'),
            child: const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.badge_outlined),
              title: Text('Personel ve maaş'),
            ),
          ),
        PopupMenuItem(
          onTap: () => showDialog<void>(context: context, builder: (_) => const _GorunumPenceresi()),
          child: const ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.dark_mode_outlined),
            title: Text('Görünüm'),
          ),
        ),
        PopupMenuItem(
          onTap: () {
            context.go('/');
            // Menü kapanıp ana sayfa çizilsin
            Future.delayed(const Duration(milliseconds: 400), () {
              if (context.mounted) rehberiAc(context, ref);
            });
          },
          child: const ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.school_outlined),
            title: Text('Kullanım rehberi'),
          ),
        ),
        PopupMenuItem(
          onTap: () => _sifreDegistir(context, ref),
          child: const ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.lock_outline),
            title: Text('Şifremi değiştir'),
          ),
        ),
        PopupMenuItem(
          onTap: () => ref.read(oturumServisiProvider).cikisYap(),
          child: const ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.logout),
            title: Text('Çıkış yap'),
          ),
        ),
      ],
    );
  }
}

class _GorunumPenceresi extends ConsumerWidget {
  const _GorunumPenceresi();

  @override
  Widget build(BuildContext context, WidgetRef ref) => AlertDialog(
        title: const Text('Görünüm'),
        content: RadioGroup<ThemeMode>(
          groupValue: ref.watch(temaProvider),
          onChanged: (m) => ref.read(temaProvider.notifier).sec(m!),
          child: const Column(mainAxisSize: MainAxisSize.min, children: [
            RadioListTile(value: ThemeMode.system, title: Text('Telefonun ayarı'), contentPadding: EdgeInsets.zero),
            RadioListTile(value: ThemeMode.light, title: Text('Açık'), contentPadding: EdgeInsets.zero),
            RadioListTile(value: ThemeMode.dark, title: Text('Koyu'), contentPadding: EdgeInsets.zero),
          ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Tamam'))],
      );
}

class ProfilSimgesi extends StatelessWidget {
  const ProfilSimgesi({super.key, required this.profil});
  final Profil profil;

  @override
  Widget build(BuildContext context) => CircleAvatar(
        radius: 16,
        backgroundColor: Renk.anaAcik,
        child: Text(
          profil.adSoyad.characters.first.toUpperCase(),
          style: TextStyle(color: Renk.ana, fontWeight: FontWeight.w700),
        ),
      );
}
