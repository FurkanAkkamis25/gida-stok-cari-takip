// Metin tanıma (OCR). Telefonda Google ML Kit cihaz üzerinde, internetsiz ve ücretsiz
// çalışır; web'de ML Kit olmadığı için devre dışıdır (web'de irsaliye metni yapıştırılabilir).
import 'irsaliye_ayristirici.dart';
import 'ocr_web.dart' if (dart.library.io) 'ocr_mobil.dart' as platform;

/// Bu cihazda fotoğraftan metin okunabiliyor mu?
bool get ocrDestekleniyor => platform.ocrDestekleniyor;

/// Fotoğraftaki metni satır parçaları ve konumlarıyla döndürür
Future<List<OcrParcasi>> resimdenMetinOku(String dosyaYolu) => platform.resimdenMetinOku(dosyaYolu);
