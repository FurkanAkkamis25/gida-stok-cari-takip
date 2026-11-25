import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/hata.dart';
import '../../shared/async_gorunum.dart';
import '../../shared/geri_al.dart';
import '../../shared/iptal_penceresi.dart';
import '../../shared/yenile.dart';
import 'kasa_deposu.dart';

/// Yanlış girilen tahsilat / ödeme / gideri neden sorarak iptal eder. Kayıt silinmez,
/// üstü çizili görünür; cari bakiyesi ve kasa eski haline döner.
Future<void> kasaKaydiniIptalEt(BuildContext context, WidgetRef ref, String kasaId, String ozet) async {
  final neden = await iptalNedeniSor(
    context,
    baslik: 'Kayıt iptal edilsin mi?',
    aciklama: '$ozet\nİptal edilen kayıt bakiyeden ve kasadan düşülür.',
  );
  if (neden == null) return;
  try {
    await ref.read(kasaDeposuProvider).iptalEt(kasaId, neden);
    verileriYenile(ref);
    if (context.mounted) {
      bildirGeriAl(context, 'Kayıt iptal edildi', (kap) => kap.read(kasaDeposuProvider).iptalGeriAl(kasaId), basari: 'İptal geri alındı');
    }
  } catch (e) {
    if (context.mounted) bildir(context, hataMesaji(e), hata: true);
  }
}

/// Yanlışlıkla iptal edilen kaydı yeniden geçerli yapar
Future<void> kasaIptaliniGeriAl(BuildContext context, WidgetRef ref, String kasaId, String ozet) async {
  if (!await iptaliGeriAlSor(context, ozet) || !context.mounted) return;
  try {
    await ref.read(kasaDeposuProvider).iptalGeriAl(kasaId);
    verileriYenile(ref);
    if (context.mounted) bildir(context, 'İptal geri alındı');
  } catch (e) {
    if (context.mounted) bildir(context, hataMesaji(e), hata: true);
  }
}
