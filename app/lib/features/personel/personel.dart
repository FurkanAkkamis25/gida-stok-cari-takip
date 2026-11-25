import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/sayfala.dart';
import '../../core/supabase.dart';
import '../kasa/kasa.dart';
import '../oturum/oturum.dart';

enum OdemeTuru {
  maas('Maaş'),
  avans('Avans'),
  prim('Prim');

  const OdemeTuru(this.etiket);
  final String etiket;
}

/// Ayın ilk günü; maaş dönemi
DateTime ayBasi(DateTime t) => DateTime(t.year, t.month);

class MaasKaydi {
  const MaasKaydi(this.gecerli, this.tutar);

  /// Bu aydan itibaren geçerli
  final DateTime gecerli;
  final double tutar;
}

class PersonelOdemesi {
  const PersonelOdemesi({
    required this.id,
    required this.personelId,
    required this.tarih,
    required this.donem,
    required this.tur,
    required this.tutar,
    required this.yontem,
    this.iptal = false,
  });

  final String id;
  final String personelId;
  final DateTime tarih;
  final DateTime donem;
  final OdemeTuru tur;
  final double tutar;
  final KasaYontemi yontem;
  final bool iptal;

  factory PersonelOdemesi.json(Map<String, dynamic> j) => PersonelOdemesi(
        id: j['id'] as String,
        personelId: j['personel_id'] as String,
        tarih: DateTime.parse(j['tarih'] as String).toLocal(),
        donem: ayBasi(DateTime.parse(j['personel_donem'] as String)),
        tur: OdemeTuru.values.byName(j['personel_tur'] as String),
        tutar: (j['tutar'] as num).toDouble(),
        yontem: KasaYontemi.values.byName(j['yontem'] as String),
        iptal: j['durum'] == 'iptal',
      );
}

class Personel {
  const Personel({
    this.id,
    required this.ad,
    this.gorev,
    this.telefon,
    this.iseGiris,
    this.aktif = true,
    this.maaslar = const [],
    this.odemeler = const [],
  });

  final String? id;
  final String ad;
  final String? gorev;
  final String? telefon;
  final DateTime? iseGiris;
  final bool aktif;
  final List<MaasKaydi> maaslar;
  final List<PersonelOdemesi> odemeler;

  /// O ay geçerli maaş. İşe girişten önceki aylarda 0; ay ortasında girenin
  /// ilk maaşı tam görünür, eksik ödenecekse ödeme tutarı elle yazılır.
  double maas(DateTime donem) {
    final ay = ayBasi(donem);
    if (iseGiris != null && ay.isBefore(ayBasi(iseGiris!))) return 0;
    MaasKaydi? son;
    for (final m in maaslar) {
      if (!m.gecerli.isAfter(ay) && (son == null || m.gecerli.isAfter(son.gecerli))) son = m;
    }
    return son?.tutar ?? 0;
  }

  Iterable<PersonelOdemesi> donemOdemeleri(DateTime donem) =>
      odemeler.where((o) => !o.iptal && o.donem == ayBasi(donem));

  /// Maaştan düşülen ödemeler; prim maaşa ektir, düşülmez
  double odenen(DateTime donem) =>
      donemOdemeleri(donem).where((o) => o.tur != OdemeTuru.prim).fold(0, (t, o) => t + o.tutar);

  double prim(DateTime donem) => donemOdemeleri(donem).where((o) => o.tur == OdemeTuru.prim).fold(0, (t, o) => t + o.tutar);

  /// Eksi: maaşından fazla avans almış
  double kalan(DateTime donem) => ((maas(donem) - odenen(donem)) * 100).round() / 100;

  factory Personel.json(Map<String, dynamic> j, List<PersonelOdemesi> odemeler) => Personel(
        id: j['id'] as String,
        ad: j['ad'] as String,
        gorev: j['gorev'] as String?,
        telefon: j['telefon'] as String?,
        iseGiris: j['ise_giris'] == null ? null : DateTime.parse(j['ise_giris'] as String),
        aktif: j['aktif'] as bool,
        maaslar: [
          for (final m in (j['personel_maas'] as List).cast<Map<String, dynamic>>())
            MaasKaydi(DateTime.parse(m['gecerli'] as String), (m['tutar'] as num).toDouble()),
        ]..sort((a, b) => b.gecerli.compareTo(a.gecerli)),
        odemeler: odemeler.where((o) => o.personelId == j['id']).toList(),
      );
}

final personelDeposuProvider = Provider((ref) => PersonelDeposu(ref.watch(supabaseProvider)));

final personelProvider = FutureProvider<List<Personel>>((ref) {
  ref.watch(oturumAcikProvider);
  return ref.watch(personelDeposuProvider).personeller();
});

String _gun(DateTime t) => '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

class PersonelDeposu {
  PersonelDeposu(this._db);
  final SupabaseClient _db;

  Future<List<Personel>> personeller() async {
    final (satirlar, odemeler) = await (
      _db.from('personel').select('*, personel_maas(tutar, gecerli)').order('ad'),
      tumSatirlar((b, s) => _db
          .from('kasa_hareket')
          .select('id, personel_id, tarih, personel_donem, personel_tur, tutar, yontem, durum')
          .not('personel_id', 'is', null)
          .order('tarih', ascending: false)
          .order('id')
          .range(b, s)),
    ).wait;
    final liste = odemeler.map(PersonelOdemesi.json).toList();
    return [for (final p in satirlar) Personel.json(p, liste)];
  }

  Future<String> kaydet(String firmaId, Personel p) async {
    String? dolu(String? s) => s == null || s.trim().isEmpty ? null : s.trim();
    final veri = {
      'firma_id': firmaId,
      'ad': p.ad.trim(),
      'gorev': dolu(p.gorev),
      'telefon': dolu(p.telefon),
      'ise_giris': p.iseGiris == null ? null : _gun(p.iseGiris!),
    };
    if (p.id == null) return (await _db.from('personel').insert(veri).select('id').single())['id'] as String;
    await _db.from('personel').update(veri).eq('id', p.id!);
    return p.id!;
  }

  Future<void> aktifligiDegistir(String id, {required bool aktif}) => _db.from('personel').update({'aktif': aktif}).eq('id', id);

  /// Aynı aya ikinci kez yazılırsa tutar değişir; önceki ayların maaşı korunur
  Future<void> maasYaz(String firmaId, String personelId, DateTime gecerli, double tutar) => _db.from('personel_maas').upsert(
        {'firma_id': firmaId, 'personel_id': personelId, 'gecerli': _gun(ayBasi(gecerli)), 'tutar': tutar},
        onConflict: 'personel_id,gecerli',
      );

  Future<void> maasSil(String personelId, DateTime gecerli) =>
      _db.from('personel_maas').delete().eq('personel_id', personelId).eq('gecerli', _gun(ayBasi(gecerli)));

  /// [id] pencerede bir kez üretilir; yeniden denemede ikinci kez yazılmaz
  Future<void> odemeYap({
    required String id,
    required String firmaId,
    required String personelId,
    required OdemeTuru tur,
    required DateTime donem,
    required double tutar,
    required KasaYontemi yontem,
    required String aciklama,
  }) async {
    try {
      await _db.from('kasa_hareket').insert({
        'id': id,
        'firma_id': firmaId,
        'tur': 'gider',
        'tutar': tutar,
        'yontem': yontem.name,
        'personel_id': personelId,
        'personel_tur': tur.name,
        'personel_donem': _gun(ayBasi(donem)),
        'aciklama': aciklama,
      });
    } on PostgrestException catch (e) {
      if (e.code != '23505') rethrow;
    }
  }
}
