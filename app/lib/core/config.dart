/// Supabase bilgileri koda yazılmaz, derleme sırasında verilir:
///
///   flutter run --dart-define-from-file=env.json
///
/// env.json dosyası env.example.json kopyalanarak oluşturulur ve git'e eklenmez.
abstract final class Config {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  // Supabase panelindeki "publishable" (eski adıyla "anon") anahtar; uygulamada bulunması güvenlidir.
  static const supabaseKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  static bool get supabaseHazir =>
      supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty;
}
