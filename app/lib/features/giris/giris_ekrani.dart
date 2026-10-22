import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';

/// Giriş ekranı. Kayıt ekranı yoktur; hesapları firma yöneticisi açar.
/// Supabase Auth bağlantısı 5. haftada yapılacak.
class GirisEkrani extends StatelessWidget {
  const GirisEkrani({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: Renk.ana, borderRadius: BorderRadius.circular(20)),
                    child: const Icon(Icons.storefront, color: Colors.white, size: 38),
                  ),
                  const SizedBox(height: 12),
                  Text('Stok ve Cari Takip',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                  const Text('Gıda işletmeleri için',
                      textAlign: TextAlign.center, style: TextStyle(color: Renk.soluk)),
                  const SizedBox(height: 32),
                  const TextField(
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: [AutofillHints.email],
                    decoration: InputDecoration(labelText: 'E-posta'),
                  ),
                  const SizedBox(height: 12),
                  const TextField(
                    obscureText: true,
                    autofillHints: [AutofillHints.password],
                    decoration: InputDecoration(labelText: 'Şifre'),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(onPressed: () => context.go('/'), child: const Text('Giriş Yap')),
                  TextButton(onPressed: () {}, child: const Text('Şifremi unuttum')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
