import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'masaustu.dart';

/// Başlangıç ve bitiş günü; ikisi de dahil
typedef TarihAraligi = (DateTime, DateTime);

final _gun = DateFormat('dd.MM.yyyy');

String aralikYaz(TarihAraligi a) =>
    a.$1 == a.$2 ? _gun.format(a.$1) : '${_gun.format(a.$1)} – ${_gun.format(a.$2)}';

bool aralikta(DateTime tarih, TarihAraligi? a) =>
    a == null || (!tarih.isBefore(a.$1) && tarih.isBefore(DateTime(a.$2.year, a.$2.month, a.$2.day + 1)));

/// Sunucu sorgusu için sınırlar: bas dahil, bit hariç (UTC)
(String, String) aralikSorgusu(TarihAraligi a) => (
      a.$1.toUtc().toIso8601String(),
      DateTime(a.$2.year, a.$2.month, a.$2.day + 1).toUtc().toIso8601String(),
    );

/// Takvimde seçilecek gün, izin verilen sınırların dışına düşerse takvim açılmaz
DateTime sinirla(DateTime t, DateTime ilk, DateTime son) => t.isBefore(ilk) ? ilk : (t.isAfter(son) ? son : t);

Future<TarihAraligi?> tarihAraligiSec(BuildContext context, {TarihAraligi? secili}) async {
  final simdi = DateTime.now();
  final bugun = DateTime(simdi.year, simdi.month, simdi.day);
  final genis = masaustu(context);
  final s = await showDateRangePicker(
    context: context,
    firstDate: DateTime(2020),
    lastDate: bugun,
    // Seçim yokken son 7 gün işaretli gelir; boş başlık dar ekrana sığmıyor
    initialDateRange: DateTimeRange(
      start: sinirla(secili?.$1 ?? DateTime(bugun.year, bugun.month, bugun.day - 6), DateTime(2020), bugun),
      end: sinirla(secili?.$2 ?? bugun, DateTime(2020), bugun),
    ),
    helpText: 'Tarih aralığı',
    saveText: 'Uygula',
    // Masaüstünde takvim tüm ekranı kaplamasın
    builder: genis
        ? (_, takvim) => Center(
              child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 480, maxHeight: 640), child: takvim),
            )
        : null,
  );
  return s == null ? null : (DateUtils.dateOnly(s.start), DateUtils.dateOnly(s.end));
}

/// "Tarih seç" etiketi; seçilince aralığı yazar, çarpıyla kaldırılır
class TarihAraligiCipi extends StatelessWidget {
  const TarihAraligiCipi({super.key, required this.secili, required this.onSecim, this.bosEtiket = 'Tarih seç'});

  final TarihAraligi? secili;
  final ValueChanged<TarihAraligi?> onSecim;
  final String bosEtiket;

  @override
  Widget build(BuildContext context) => InputChip(
        avatar: const Icon(Icons.calendar_month, size: 18),
        label: Text(secili == null ? bosEtiket : aralikYaz(secili!)),
        selected: secili != null,
        showCheckmark: false,
        onPressed: () async {
          final s = await tarihAraligiSec(context, secili: secili);
          if (s != null) onSecim(s);
        },
        onDeleted: secili == null ? null : () => onSecim(null),
        deleteButtonTooltipMessage: 'Tarihi kaldır',
      );
}

/// Elle "31.12.2027" yazılabilen alanın takvim düğmesi
class TakvimDugmesi extends StatelessWidget {
  const TakvimDugmesi({super.key, required this.alan, this.baslangic});

  final TextEditingController alan;
  final DateTime? Function(String metin)? baslangic;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'Takvimden seç',
        icon: const Icon(Icons.calendar_month),
        onPressed: () async {
          final simdi = DateTime.now();
          final ilk = DateTime(simdi.year - 1), son = DateTime(simdi.year + 10, 12, 31);
          final s = await showDatePicker(
            context: context,
            initialDate: sinirla(baslangic?.call(alan.text) ?? simdi, ilk, son),
            firstDate: ilk,
            lastDate: son,
            helpText: 'Son kullanma tarihi',
          );
          if (s != null) alan.text = _gun.format(s);
        },
      );
}
