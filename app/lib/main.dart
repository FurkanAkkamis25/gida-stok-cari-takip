import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/config.dart';
import 'core/tercihler.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Web'de açılan her sayfa adres çubuğuna yazılır; yenileyince aynı sayfa açılır
  GoRouter.optionURLReflectsImperativeAPIs = true;
  await initializeDateFormatting('tr_TR'); // Türkçe ay ve gün adları (raporlar)

  // Supabase bilgileri verilmemişse uygulama demo verilerle açılır.
  if (Config.supabaseHazir) {
    await Supabase.initialize(
      url: Config.supabaseUrl,
      publishableKey: Config.supabaseKey,
    );
  }

  // Tercihler okunamazsa uygulama varsayılanlarla açılır
  SharedPreferences? tercihler;
  try {
    tercihler = await SharedPreferences.getInstance();
  } catch (_) {}

  runApp(ProviderScope(
    // Riverpod 3 hatalı sorguları arka planda sessizce tekrar dener; bu sırada ekran
    // "yükleniyor"da takılı kalır. Hatayı hemen gösterip "Tekrar dene"yi kullanıcıya bırakıyoruz.
    retry: (_, _) => null,
    overrides: [tercihDeposuProvider.overrideWithValue(tercihler)],
    child: const StokCariApp(),
  ));
}
