import 'package:flutter/material.dart';
import 'package:flutter_contacts/flutter_contacts.dart' as rehber;
import 'package:flutter_native_contact_picker/flutter_native_contact_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../shared/async_gorunum.dart';

/// Telefonun arama ve rehber ekranları; testlerde değiştirilir.
final telefonEylemleriProvider = Provider((ref) => TelefonEylemleri());

/// Sistem ekranlarını kullanır: rehberin tamamını okuma izni istenmez, yalnızca
/// kullanıcının seçtiği kişi uygulamaya gelir. Arama da numarayı çevirici ekranında
/// yazılı açar, aramayı kullanıcı başlatır.
class TelefonEylemleri {
  Future<bool> ara(String numara) => launchUrl(Uri(scheme: 'tel', path: numara));

  Future<({String? ad, String? telefon})?> rehberdenSec() async {
    final kisi = await FlutterNativeContactPicker().selectPhoneNumber();
    if (kisi == null) return null;
    return (ad: kisi.fullName?.trim(), telefon: (kisi.selectedPhoneNumber ?? kisi.phoneNumbers?.firstOrNull)?.trim());
  }

  Future<void> rehbereKaydet(String ad, String telefon) => rehber.FlutterContacts.native.showCreator(
        contact: rehber.Contact(
          name: rehber.Name(first: ad),
          phones: [rehber.Phone(number: telefon)],
        ),
      );
}

Future<void> telefonuAra(BuildContext context, WidgetRef ref, String numara) async {
  var acildi = false;
  try {
    acildi = await ref.read(telefonEylemleriProvider).ara(numara);
  } catch (_) {
    // Aşağıda aynı mesaj gösterilir
  }
  if (!acildi && context.mounted) bildir(context, 'Arama ekranı açılamadı', hata: true);
}

Future<void> rehbereKaydet(BuildContext context, WidgetRef ref, String ad, String telefon) async {
  try {
    await ref.read(telefonEylemleriProvider).rehbereKaydet(ad, telefon);
  } catch (_) {
    if (context.mounted) bildir(context, 'Rehber açılamadı', hata: true);
  }
}
