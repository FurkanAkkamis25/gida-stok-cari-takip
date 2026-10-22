import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stok_cari/app.dart';
import 'package:stok_cari/core/format.dart';

/// Testleri tipik bir Android telefon ekranında (dikey, 412×915) çalıştırır.
Future<void> uygulamayiAc(WidgetTester tester) async {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const ProviderScope(child: StokCariApp()));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Ana sayfa özeti ve hızlı işlemleri gösterir', (tester) async {
    await uygulamayiAc(tester);

    expect(find.text('Alacak'), findsOneWidget);
    expect(find.text('3 ürünün SKT riski yüksek'), findsOneWidget);
    for (final islem in ['Satış', 'Mal Geldi', 'Tahsilat', 'Ödeme', 'Gider', 'Fire']) {
      expect(find.text(islem), findsOneWidget);
    }
  });

  testWidgets('Hızlı işlem ve alt menü doğru ekranlara gider', (tester) async {
    await uygulamayiAc(tester);

    await tester.tap(find.text('Satış'));
    await tester.pumpAndSettle();
    expect(find.text('İş planına göre 6. haftada geliştirilecek'), findsOneWidget);

    await tester.tap(find.byTooltip('Geri'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.people_outline));
    await tester.pumpAndSettle();
    expect(find.text('Cariler ekranı'), findsOneWidget);
  });

  test('Para Türk biçiminde yazılır', () {
    expect(para(1234.5), '1.234,50 ₺');
    expect(paraKisa(12450), '12.450 ₺');
  });
}
