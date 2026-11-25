import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'format.dart';

/// İnternet yok ya da sunucuya ulaşılamıyor
bool baglantiHatasi(Object hata) {
  // dart:io web'de kullanılamadığı için bağlantı hataları adından tanınır
  final ad = hata.runtimeType.toString();
  return hata is TimeoutException ||
      hata is AuthRetryableFetchException ||
      ad.contains('SocketException') ||
      ad.contains('ClientException');
}

/// Sunucu sayıları "5.000" (beş) veya "12.0" diye yazar; Türkçe okunuşa çevrilir: "5", "12", "2,5".
/// Tarih gibi birden çok noktalı metinlere dokunulmaz.
String sayilariDuzelt(String mesaj) => mesaj.replaceAllMapped(
      RegExp(r'(?<![\d.,])-?\d+\.\d+(?!\.?\d)'),
      (m) => miktar(double.parse(m[0]!)),
    );

/// Teknik hataları kullanıcının anlayacağı Türkçe mesaja çevirir.
String hataMesaji(Object hata) {
  // AuthRetryableFetchException aynı zamanda AuthException olduğu için önce bakılır
  if (baglantiHatasi(hata)) return 'İnternet bağlantınızı kontrol edin.';
  if (hata is AuthException) {
    return switch (hata.code) {
      'invalid_credentials' => 'E-posta veya şifre hatalı.',
      'same_password' => 'Yeni şifre eskisiyle aynı olamaz.',
      'weak_password' => 'Bu şifre çok zayıf. Daha güçlü bir şifre seçin.',
      'email_not_confirmed' => 'E-posta adresi henüz onaylanmamış.',
      'over_request_rate_limit' || 'over_email_send_rate_limit' =>
        'Çok fazla deneme yapıldı. Biraz bekleyip tekrar deneyin.',
      _ => 'İşlem yapılamadı. Lütfen tekrar deneyin.',
    };
  }
  if (hata is FunctionException) {
    // Sunucu fonksiyonunun Türkçe mesajı
    final detay = hata.details;
    if (detay is Map && detay['hata'] is String) return detay['hata'] as String;
    return 'İşlem tamamlanamadı. Lütfen tekrar deneyin.';
  }
  if (hata is PostgrestException) {
    return switch (hata.code) {
      '23505' => 'Bu kayıt zaten var (aynı ad veya barkod kullanılıyor olabilir).',
      '23503' => 'Bu kayda bağlı işlemler olduğu için silinemez. Arşivleyebilirsiniz.',
      '42501' => 'Bu işlem için yetkiniz yok.',
      // Veritabanı fonksiyonlarının kendi Türkçe mesajları (raise exception)
      'P0001' => sayilariDuzelt(hata.message),
      _ => 'İşlem tamamlanamadı. Lütfen tekrar deneyin.',
    };
  }
  return 'Beklenmeyen bir hata oluştu.';
}
