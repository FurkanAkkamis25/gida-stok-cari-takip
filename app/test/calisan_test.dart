import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stok_cari/core/hata.dart';
import 'package:stok_cari/features/oturum/profil.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FunctionException;

import 'yardimci.dart';

Future<void> _menuyuAc(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Hesap'));
  await tester.pumpAndSettle();
}

Future<void> _calisanlariAc(WidgetTester tester) async {
  await _menuyuAc(tester);
  await tester.tap(find.text('Çalışanlar'));
  await tester.pumpAndSettle();
}

void main() {
  test('Sunucu fonksiyonunun Türkçe hatası kullanıcıya gösterilir', () {
    expect(
      hataMesaji(const FunctionException(status: 400, details: {'hata': 'Lisanstaki kullanıcı limitine ulaşıldı'})),
      'Lisanstaki kullanıcı limitine ulaşıldı',
    );
    expect(hataMesaji(const FunctionException(status: 500)), contains('tamamlanamadı'));
  });

  group('Çalışanlar ekranı', () {
    testWidgets('Listede roller görünür; kendi hesabında kapatma ve şifre sıfırlama yok', (tester) async {
      await uygulamayiAc(tester, rol: Rol.patron);
      await _calisanlariAc(tester);
      expect(find.text('Test Kullanıcı (siz)'), findsOneWidget);
      expect(find.text('Ali Satış'), findsOneWidget);
      expect(find.text('Kapalı'), findsOneWidget); // Veli Depo
      // Ali için kapat, Veli için aç; kendisi için yok
      expect(find.text('Erişimi kapat'), findsOneWidget);
      expect(find.text('Erişimi aç'), findsOneWidget);
      expect(find.text('Şifre sıfırla'), findsNWidgets(2));
    });

    testWidgets('Çalışan onayla silinir; kendi hesabında silme yok', (tester) async {
      final depo = SahteCalisanDeposu();
      await uygulamayiAc(tester, rol: Rol.patron, calisanDeposu: depo);
      await _calisanlariAc(tester);
      expect(find.text('Çalışanı sil'), findsNWidgets(2)); // Ali ve Veli; kendisi için yok

      await tester.tap(find.text('Çalışanı sil').first);
      await tester.pumpAndSettle();
      expect(find.text('Ali Satış silinsin mi?'), findsOneWidget);
      expect(find.textContaining('kayıtlarda kalır'), findsOneWidget);
      await tester.tap(find.text('Vazgeç'));
      await tester.pumpAndSettle();
      expect(depo.silinenler, isEmpty);

      await tester.tap(find.text('Çalışanı sil').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sil'));
      await tester.pumpAndSettle();
      expect(depo.silinenler, ['k2']);
      expect(find.text('Ali Satış silindi'), findsOneWidget);
    });

    testWidgets('Çalışan eklenir; eksik bilgi ve kısa şifre engellenir', (tester) async {
      final depo = SahteCalisanDeposu();
      await uygulamayiAc(tester, rol: Rol.patron, calisanDeposu: depo);
      await _calisanlariAc(tester);
      await tester.tap(find.text('Çalışan Ekle'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ekle'));
      await tester.pumpAndSettle();
      expect(find.text('Ad soyad gerekli'), findsOneWidget);
      expect(find.text('Geçerli bir e-posta girin'), findsOneWidget);
      expect(find.text('En az 8 karakter olmalı'), findsOneWidget);
      expect(depo.eklenenler, isEmpty);

      await tester.enterText(find.widgetWithText(TextFormField, 'Ad soyad'), 'Ayşe Yeni');
      await tester.enterText(find.widgetWithText(TextFormField, 'E-posta (giriş için)'), 'ayse@ornek.com');
      await tester.enterText(find.widgetWithText(TextFormField, 'Şifre'), 'test-sifresi');
      await tester.tap(find.text('Ekle'));
      await tester.pumpAndSettle();
      expect(depo.eklenenler.single, ('Ayşe Yeni', 'ayse@ornek.com', Rol.satis));
      expect(find.textContaining('Ayşe Yeni eklendi'), findsOneWidget);
    });

    testWidgets('Erişim onayla kapatılır, kapalı çalışan açılır', (tester) async {
      final depo = SahteCalisanDeposu();
      await uygulamayiAc(tester, rol: Rol.patron, calisanDeposu: depo);
      await _calisanlariAc(tester);

      await tester.tap(find.text('Erişimi kapat'));
      await tester.pumpAndSettle();
      expect(find.textContaining('erişimi hemen sona erer'), findsOneWidget);
      await tester.tap(find.text('Kapat'));
      await tester.pumpAndSettle();
      expect(depo.aktiflikler.single, ('k2', false));

      await tester.tap(find.text('Erişimi aç'));
      await tester.pumpAndSettle();
      expect(depo.aktiflikler.last, ('k3', true));
    });

    testWidgets('Şifre sıfırlanır; şifreler aynı olmalı', (tester) async {
      final depo = SahteCalisanDeposu();
      await uygulamayiAc(tester, rol: Rol.patron, calisanDeposu: depo);
      await _calisanlariAc(tester);
      await tester.tap(find.text('Şifre sıfırla').first);
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextFormField, 'Yeni şifre'), 'yeni-sifre-1');
      await tester.enterText(find.widgetWithText(TextFormField, 'Yeni şifre (tekrar)'), 'farkli-sifre');
      await tester.tap(find.text('Değiştir'));
      await tester.pumpAndSettle();
      expect(find.text('Şifreler aynı değil'), findsOneWidget);
      expect(depo.sifreler, isEmpty);

      await tester.enterText(find.widgetWithText(TextFormField, 'Yeni şifre (tekrar)'), 'yeni-sifre-1');
      await tester.tap(find.text('Değiştir'));
      await tester.pumpAndSettle();
      expect(depo.sifreler.single, ('k2', 'yeni-sifre-1'));
    });
  });

  group('Hesap menüsü', () {
    testWidgets('Çalışan, Çalışanlar menüsünü görmez ama şifresini değiştirebilir', (tester) async {
      final oturum = SahteOturumServisi();
      await uygulamayiAc(tester, rol: Rol.depo, oturumServisi: oturum);
      await _menuyuAc(tester);
      expect(find.text('Çalışanlar'), findsNothing);

      await tester.tap(find.text('Şifremi değiştir'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextFormField, 'Yeni şifre'), 'kisa');
      await tester.tap(find.text('Değiştir'));
      await tester.pumpAndSettle();
      expect(find.text('En az 8 karakter olmalı'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextFormField, 'Yeni şifre'), 'uzun-sifre-1');
      await tester.enterText(find.widgetWithText(TextFormField, 'Yeni şifre (tekrar)'), 'uzun-sifre-1');
      await tester.tap(find.text('Değiştir'));
      await tester.pumpAndSettle();
      expect(oturum.yeniSifreler.single, 'uzun-sifre-1');
      expect(find.text('Şifreniz değiştirildi'), findsOneWidget);
    });
  });
}
