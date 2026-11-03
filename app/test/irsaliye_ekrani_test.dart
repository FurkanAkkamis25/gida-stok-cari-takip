import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stok_cari/features/oturum/profil.dart';

import 'yardimci.dart';

const _irsaliye = '''
SEVK İRSALİYESİ  No: A-2026-000123
SIRA  ÜRÜN  MİKTAR  B.FİYAT  TUTAR
1  GÜNLÜK SÜT 1 LT  24 AD  30,00  720,00
2  PİRİNÇ BALDO 1 KG  10 AD  45,00  450,00
3  BEYAZ PEYNİR TAM YAĞLI  5 KG  180,00  900,00
GENEL TOPLAM  2.070,00
''';

void main() {
  testWidgets('İrsaliye metninden okunur, eşleşmeyen satır düzeltilir, mal kabule aktarılır', (tester) async {
    final irsaliye = SahteIrsaliyeDeposu();
    await uygulamayiAc(tester, rol: Rol.patron, irsaliyeDeposu: irsaliye);

    await tester.tap(find.text('Mal Geldi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('İrsaliyeden oku (yapay zeka)'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('İrsaliye metnini yapıştır'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), _irsaliye);
    await tester.tap(find.text('Oku'));
    await tester.pumpAndSettle();

    // Başlık ve dip satırları atlanır; 3 ürün satırından 2'si otomatik eşleşir
    expect(find.textContaining('Okunan 3 satırdan 2 tanesi otomatik eşleşti'), findsOneWidget);
    expect(find.text('öğrenildi'), findsOneWidget); // Pirinç
    expect(find.text('%71'), findsOneWidget); // Süt
    expect(find.text('eşleşmedi'), findsOneWidget); // Peynir (%30, eşik altı)
    expect(find.text('Ürün seçin (öneri: Beyaz Peynir) ▾'), findsOneWidget);

    // Eşleşmeyen satır varken aktarılamaz
    await tester.tap(find.text('Onayla ve Mal Kabule Aktar'));
    await tester.pumpAndSettle();
    expect(irsaliye.ogrenilenler, isEmpty);

    // Kullanıcı öneriyi onaylar: ürünü listeden seçer
    await tester.tap(find.text('Ürün seçin (öneri: Beyaz Peynir) ▾'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Beyaz Peynir').last);
    await tester.pumpAndSettle();
    expect(find.text('elle seçildi'), findsOneWidget);

    await tester.tap(find.text('Onayla ve Mal Kabule Aktar'));
    await tester.pumpAndSettle();

    // Üç eşleşme de öğrenilir (bir dahaki irsaliyede doğrudan eşleşir)
    expect(irsaliye.ogrenilenler.map((e) => (e.$1, e.$2)), containsAll([
      ('GUNLUK SUT 1 LT', 'u1'),
      ('PIRINC BALDO 1 KG', 'u3'),
      ('BEYAZ PEYNIR TAM YAGLI', 'u2'),
    ]));
    // Mal kabul ekranı irsaliyedeki miktar ve fiyatlarla dolu açılır: 720 + 450 + 900
    expect(find.text('Mal Geldi'), findsOneWidget);
    expect(find.text('Devam · 2.070,00 ₺'), findsOneWidget);
  });

  testWidgets('İstenmeyen satır çıkarılabilir', (tester) async {
    await uygulamayiAc(tester, rol: Rol.depo);
    await tester.tap(find.text('İrsaliye Okut'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('İrsaliye metnini yapıştır'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), _irsaliye);
    await tester.tap(find.text('Oku'));
    await tester.pumpAndSettle();

    // Peynir satırını çıkar (3. kart)
    await tester.tap(find.byType(Checkbox).at(2));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Onayla ve Mal Kabule Aktar'));
    await tester.pumpAndSettle();
    expect(find.text('Devam · 1.170,00 ₺'), findsOneWidget); // 720 + 450
  });
}
