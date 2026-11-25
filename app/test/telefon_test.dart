import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stok_cari/features/cari/telefon_eylemleri.dart';
import 'package:stok_cari/features/oturum/profil.dart';

import 'yardimci.dart';

class SahteTelefon implements TelefonEylemleri {
  SahteTelefon({this.acilir = true, this.secilen});
  final bool acilir;
  final ({String? ad, String? telefon})? secilen;
  final arananlar = <String>[];
  final kaydedilenler = <(String, String)>[];

  @override
  Future<bool> ara(String numara) async {
    arananlar.add(numara);
    return acilir;
  }

  @override
  Future<({String? ad, String? telefon})?> rehberdenSec() async => secilen;

  @override
  Future<void> rehbereKaydet(String ad, String telefon) async => kaydedilenler.add((ad, telefon));
}

void main() {
  testWidgets('Listedeki ara düğmesi numarayla arama ekranını açar; numarası olmayanda düğme yok', (tester) async {
    final t = SahteTelefon();
    await uygulamayiAc(tester, rol: Rol.patron, telefonEylemleri: t);
    await tester.tap(find.text('Cariler'));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Köşe Kafe ara'), findsNothing);
    await tester.tap(find.byTooltip('Ahmet Yılmaz ara'));
    await tester.pumpAndSettle();
    expect(t.arananlar, ['05553333333']);
    expect(find.text('Cariler'), findsWidgets); // detaya geçmedi
  });

  testWidgets('Arama ekranı açılamazsa kullanıcıya söylenir', (tester) async {
    await uygulamayiAc(tester, rol: Rol.patron, telefonEylemleri: SahteTelefon(acilir: false));
    await tester.tap(find.text('Cariler'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Ahmet Yılmaz ara'));
    await tester.pumpAndSettle();
    expect(find.text('Arama ekranı açılamadı'), findsOneWidget);
  });

  testWidgets('Detaydan aranır ve rehbere kaydedilir', (tester) async {
    final t = SahteTelefon();
    await uygulamayiAc(tester, rol: Rol.patron, telefonEylemleri: t);
    await tester.tap(find.text('Cariler'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ahmet Yılmaz'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Ara'));
    await tester.tap(find.text('Rehbere Kaydet'));
    await tester.pumpAndSettle();
    expect(t.arananlar, ['05553333333']);
    expect(t.kaydedilenler, [('Ahmet Yılmaz', '0555 333 33 33')]);
  });

  testWidgets('Rehberden seçilen kişi boş adı ve telefonu doldurur, yazılı adı ezmez', (tester) async {
    await uygulamayiAc(tester, rol: Rol.patron, telefonEylemleri: SahteTelefon(secilen: (ad: 'Ayşe Demir', telefon: '0532 111 22 33')));
    await tester.tap(find.text('Cariler'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Müşteri Ekle'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Rehberden seç'));
    await tester.pumpAndSettle();
    expect(find.text('Ayşe Demir'), findsOneWidget);
    expect(find.text('0532 111 22 33'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextFormField, 'Ad soyad / işletme adı *'), 'Demir Market');
    await tester.tap(find.byTooltip('Rehberden seç'));
    await tester.pumpAndSettle();
    expect(find.text('Demir Market'), findsOneWidget);
    expect(find.text('Ayşe Demir'), findsNothing);
  });
}
