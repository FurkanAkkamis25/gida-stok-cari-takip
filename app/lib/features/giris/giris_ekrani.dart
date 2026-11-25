import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';
import '../../core/hata.dart';
import '../../core/theme.dart';
import '../../shared/masaustu.dart';
import '../oturum/oturum.dart';

/// Giriş ekranı. Kayıt ekranı yoktur; hesapları firma yöneticisi açar.
/// Başarılı girişte yönlendirme router'daki oturum kontrolüyle otomatik olur.
class GirisEkrani extends ConsumerStatefulWidget {
  const GirisEkrani({super.key});

  @override
  ConsumerState<GirisEkrani> createState() => _GirisEkraniState();
}

class _GirisEkraniState extends ConsumerState<GirisEkrani> {
  final _form = GlobalKey<FormState>();
  final _eposta = TextEditingController();
  final _sifre = TextEditingController();
  bool _bekliyor = false;
  bool _sifreGizli = true;
  String? _hata;

  @override
  void dispose() {
    _eposta.dispose();
    _sifre.dispose();
    super.dispose();
  }

  Future<void> _girisYap() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _bekliyor = true;
      _hata = null;
    });
    try {
      await ref.read(oturumServisiProvider).girisYap(_eposta.text, _sifre.text);
    } catch (e) {
      if (mounted) setState(() => _hata = hataMesaji(e));
    } finally {
      if (mounted) setState(() => _bekliyor = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final form = SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: AutofillGroup(
                child: Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Sütun içeriği genişliğe yaydığı için logo ortalanarak sabit boyutta tutulur
                      Center(child: Image.asset('assets/gorseller/logo.png', width: 80, height: 80)),
                      const SizedBox(height: 12),
                      Text(Config.uygulamaAdi,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                      Text('Stok ve Veresiye Defteri',
                          textAlign: TextAlign.center, style: TextStyle(color: Renk.soluk)),
                      const SizedBox(height: 32),
                      if (!Config.supabaseHazir)
                        const _Uyari('Sunucu ayarları eksik. Uygulama env.json ile derlenmeli.'),
                      if (_hata != null) _Uyari(_hata!),
                      TextFormField(
                        controller: _eposta,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(labelText: 'E-posta'),
                        validator: (v) => (v == null || !v.contains('@')) ? 'Geçerli bir e-posta girin' : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _sifre,
                        obscureText: _sifreGizli,
                        autofillHints: const [AutofillHints.password],
                        onFieldSubmitted: (_) => _girisYap(),
                        decoration: InputDecoration(
                          labelText: 'Şifre',
                          suffixIcon: IconButton(
                            tooltip: _sifreGizli ? 'Şifreyi göster' : 'Şifreyi gizle',
                            icon: Icon(_sifreGizli ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                            onPressed: () => setState(() => _sifreGizli = !_sifreGizli),
                          ),
                        ),
                        validator: (v) => (v == null || v.isEmpty) ? 'Şifrenizi girin' : null,
                      ),
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: _bekliyor ? null : _girisYap,
                        child: _bekliyor
                            ? const SizedBox(
                                width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                            : const Text('Giriş Yap'),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Hesabınız yoksa veya şifrenizi unuttuysanız işletme yöneticinize başvurun.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Renk.soluk, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
    );
    return Scaffold(
      backgroundColor: masaustu(context) ? Renk.yuzey : null,
      body: masaustu(context)
          ? Row(children: [
              const Expanded(child: _TanitimPaneli()),
              Expanded(child: form),
            ])
          : form,
    );
  }
}

/// Masaüstü giriş ekranının sol yarısı
class _TanitimPaneli extends StatelessWidget {
  const _TanitimPaneli();

  @override
  Widget build(BuildContext context) {
    Widget madde(IconData ikon, String metin) => Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Row(children: [
            Icon(ikon, color: Colors.white70, size: 22),
            const SizedBox(width: 12),
            Expanded(child: Text(metin, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600))),
          ]),
        );
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Renk.anaKoyu, Renk.anaZemin]),
      ),
      padding: const EdgeInsets.all(48),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text(
          'İşletmenin stoğu ve veresiye defteri tek yerde',
          style: TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w800, height: 1.2),
        ),
        const SizedBox(height: 16),
        madde(Icons.inventory_2_outlined, 'Stok, parti ve son kullanma tarihi takibi'),
        madde(Icons.people_outline, 'Müşteri ve tedarikçi hesapları'),
        madde(Icons.bar_chart_outlined, 'Kâr, fire ve nakit akışı raporları'),
      ]),
    );
  }
}

class _Uyari extends StatelessWidget {
  const _Uyari(this.metin);
  final String metin;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Renk.kirmiziAcik, borderRadius: BorderRadius.circular(12)),
      child: Text(metin, style: TextStyle(color: Renk.kirmizi)),
    );
  }
}
