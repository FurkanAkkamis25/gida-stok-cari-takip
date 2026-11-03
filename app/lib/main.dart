import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/config.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('tr_TR'); // Türkçe ay ve gün adları (raporlar)

  // Supabase bilgileri verilmemişse uygulama demo verilerle açılır.
  if (Config.supabaseHazir) {
    await Supabase.initialize(
      url: Config.supabaseUrl,
      publishableKey: Config.supabaseKey,
    );
  }

  runApp(ProviderScope(
    // Riverpod 3 hatalı sorguları arka planda sessizce tekrar dener; bu sırada ekran
    // "yükleniyor"da takılı kalır. Hatayı hemen gösterip "Tekrar dene"yi kullanıcıya bırakıyoruz.
    retry: (_, _) => null,
    child: const StokCariApp(),
  ));
}
