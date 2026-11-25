import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase.dart';
import 'profil.dart';

/// Supabase oturum değişiklikleri (giriş, çıkış, token yenileme).
final _authDurumuProvider = StreamProvider<AuthState>(
  (ref) => ref.watch(supabaseProvider).auth.onAuthStateChange,
);

/// Kullanıcı giriş yapmış mı?
final oturumAcikProvider = Provider<bool>((ref) {
  ref.watch(_authDurumuProvider);
  return ref.watch(supabaseProvider).auth.currentSession != null;
});

/// Giriş yapan kullanıcının profili. Kullanıcı bir firmaya bağlı değilse null.
final profilProvider = FutureProvider<Profil?>((ref) async {
  if (!ref.watch(oturumAcikProvider)) return null;
  final istemci = ref.watch(supabaseProvider);
  final satir = await istemci
      .from('kullanici')
      .select('id, ad_soyad, rol, firma:firma_id(id, ad)')
      .eq('id', istemci.auth.currentUser!.id)
      .maybeSingle();
  if (satir == null) return null;
  if (satir['rol'] != 'ozel') return Profil.json(satir);
  final ozel = await istemci
      .from('kullanici')
      .select('rol:rol_id(id, ad, yetkiler)')
      .eq('id', satir['id'] as String)
      .single();
  return Profil.json(satir, ozelRol: Rol.ozelJson(ozel['rol'] as Map<String, dynamic>));
});

final oturumServisiProvider = Provider((ref) => OturumServisi(ref.watch(supabaseProvider)));

class OturumServisi {
  OturumServisi(this._istemci);
  final SupabaseClient _istemci;

  Future<void> girisYap(String eposta, String sifre) =>
      _istemci.auth.signInWithPassword(email: eposta.trim(), password: sifre);

  Future<void> cikisYap() => _istemci.auth.signOut();

  Future<void> sifreDegistir(String yeniSifre) => _istemci.auth.updateUser(UserAttributes(password: yeniSifre));
}
