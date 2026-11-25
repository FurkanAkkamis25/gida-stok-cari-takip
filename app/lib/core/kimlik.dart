import 'dart:math';

final _rastgele = Random.secure();

/// Rastgele UUID (v4). Kayıt formları bununla bir "istek kimliği" üretir; bağlantı
/// koptuğu için aynı kayıt iki kez gönderilirse veritabanı ikincisini yok sayar.
String yeniKimlik() {
  final b = List<int>.generate(16, (_) => _rastgele.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}
