import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import '../oturum/oturum.dart';
import '../oturum/profil.dart';
import '../urun/urun.dart';
import '../urun/urun_deposu.dart';
import 'analiz.dart';

final _tarih = DateFormat('dd.MM.yyyy');

/// Tahmine dayalı analiz: SKT riskleri ve sipariş önerileri.
/// Satış hızı son 30 günün üstel ağırlıklı ortalamasıdır; FEFO varsayımıyla
/// her partinin SKT'sine kadar satılıp satılamayacağı tahmin edilir.
class SktRiskleriEkrani extends ConsumerWidget {
  const SktRiskleriEkrani({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Akıllı Öneriler'),
          bottom: const TabBar(tabs: [Tab(text: 'SKT Riskleri'), Tab(text: 'Sipariş Önerisi')]),
        ),
        body: const TabBarView(children: [_Riskler(), _Siparisler()]),
      ),
    );
  }
}

class _Riskler extends ConsumerStatefulWidget {
  const _Riskler();

  @override
  ConsumerState<_Riskler> createState() => _RisklerState();
}

class _RisklerState extends ConsumerState<_Riskler> {
  bool _dusukleriGoster = false;

  @override
  Widget build(BuildContext context) {
    final alisFiyatlari = {
      for (final u in ref.watch(urunListesiProvider).value ?? const <Urun>[]) u.id: u.alisFiyati,
    };
    final birimler = {for (final u in ref.watch(urunListesiProvider).value ?? const <Urun>[]) u.id: u.birim};
    final rol = ref.watch(profilProvider).value?.rol;
    final maliyetGorur = rol?.alisFiyatiGorur ?? false;

    return AsyncGorunum(
      deger: ref.watch(sktRiskleriProvider),
      tekrarDene: () => ref.invalidate(sktRiskleriProvider),
      veri: (liste) {
        final gorunen = liste.where((r) => _dusukleriGoster || r.seviye != RiskSeviyesi.dusuk).toList();
        return RefreshIndicator(
          onRefresh: () => ref.refresh(sktRiskleriProvider.future),
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Text(
              'Satış hızına göre SKT\'si dolmadan satılamayacağı tahmin edilen partiler. '
              'Önce SKT\'si yakın parti satılır varsayımıyla hesaplanır.',
              style: TextStyle(color: Renk.soluk),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Düşük riskli partileri de göster'),
              value: _dusukleriGoster,
              onChanged: (v) => setState(() => _dusukleriGoster = v),
            ),
            if (gorunen.isEmpty)
              const BosDurum(
                ikon: Icons.verified_outlined,
                baslik: 'Riskli parti yok',
                aciklama: 'SKT\'si yaklaşan partiler satış hızına göre zamanında tükeniyor.',
              ),
            for (final r in gorunen) _RiskKarti(
                risk: r,
                birim: birimler[r.urunId] ?? Birim.adet,
                fireYazar: rol?.yapar(Yetki.depo) ?? false,
                birimMaliyet: maliyetGorur ? alisFiyatlari[r.urunId] : null,
              ),
          ]),
        );
      },
    );
  }
}

class _RiskKarti extends StatelessWidget {
  const _RiskKarti({required this.risk, required this.birim, required this.fireYazar, this.birimMaliyet});

  final Birim birim;
  final bool fireYazar;

  final SktRiski risk;
  final double? birimMaliyet;

  @override
  Widget build(BuildContext context) {
    final r = risk;
    final (renk, zemin) = switch (r.seviye) {
      RiskSeviyesi.suresiGecti || RiskSeviyesi.yuksek => (Renk.kirmizi, Renk.kirmiziAcik),
      RiskSeviyesi.orta => (Renk.sari, Renk.sariAcik),
      RiskSeviyesi.dusuk => (Renk.ana, Renk.anaAcik),
    };
    final gunMetni = r.kalanGun < 0
        ? '${-r.kalanGun} gün önce doldu'
        : (r.kalanGun == 0 ? 'bugün doluyor' : '${r.kalanGun} gün kaldı');
    final oneri = switch (r.seviye) {
      RiskSeviyesi.suresiGecti => 'Satışa sunmayın; fire olarak kaydedin veya tedarikçiye iade edin.',
      RiskSeviyesi.yuksek => 'İndirime alın, rafta öne çıkarın ya da tedarikçiye iade etmeyi düşünün.',
      RiskSeviyesi.orta => 'Rafta öne çıkarın.',
      RiskSeviyesi.dusuk => 'Zamanında satılması bekleniyor.',
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(r.urunAd, style: const TextStyle(fontWeight: FontWeight.w700))),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: zemin, borderRadius: BorderRadius.circular(6)),
              child: Text(r.seviye.etiket, style: TextStyle(color: renk, fontWeight: FontWeight.w700, fontSize: 12)),
            ),
          ]),
          Text('Parti ${r.lotNo} · ${miktar(r.kalan)} ${birim.kisa} · SKT ${_tarih.format(r.skt)} ($gunMetni)',
              style: TextStyle(color: Renk.soluk)),
          Text(
            r.gunlukHiz > 0 ? 'Günde ortalama ${miktar(r.gunlukHiz)} satılıyor' : 'Son 30 günde satış yok',
            style: TextStyle(color: Renk.soluk),
          ),
          if (r.tahminiFire > 0) ...[
            const SizedBox(height: 6),
            Text.rich(TextSpan(children: [
              const TextSpan(text: 'Tahmini fire: '),
              TextSpan(text: '${miktar(r.tahminiFire)} ${birim.kisa}', style: TextStyle(fontWeight: FontWeight.w700, color: renk)),
              if (birimMaliyet != null && birimMaliyet! > 0)
                TextSpan(text: ' (${para(r.tahminiFire * birimMaliyet!)})', style: TextStyle(color: renk)),
            ])),
          ],
          const SizedBox(height: 6),
          Text(oneri),
          const SizedBox(height: 4),
          Wrap(spacing: 8, children: [
            TextButton(onPressed: () => context.push('/urun/${r.urunId}'), child: const Text('Ürün kartı')),
            if (r.seviye == RiskSeviyesi.suresiGecti && fireYazar)
              TextButton(
                style: TextButton.styleFrom(foregroundColor: Renk.kirmizi),
                onPressed: () => context.push('/fire?urun=${r.urunId}${r.lotId == null ? '' : '&parti=${r.lotId}'}'),
                child: const Text('Fire kaydet'),
              ),
          ]),
        ]),
      ),
    );
  }
}

class _Siparisler extends ConsumerWidget {
  const _Siparisler();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AsyncGorunum(
      deger: ref.watch(siparisOnerileriProvider),
      tekrarDene: () => ref.invalidate(siparisOnerileriProvider),
      veri: (liste) => RefreshIndicator(
        onRefresh: () => ref.refresh(siparisOnerileriProvider.future),
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Text(
            '7 gün içinde bitmesi beklenen veya kritik seviyenin altındaki ürünler. '
            'Önerilen miktar 14 günlük satışı karşılar.',
            style: TextStyle(color: Renk.soluk),
          ),
          const SizedBox(height: 8),
          if (liste.isEmpty)
            const BosDurum(ikon: Icons.inventory_2_outlined, baslik: 'Şu an sipariş gereken ürün yok'),
          for (final s in liste)
            ListTile(
              contentPadding: EdgeInsets.zero,
              onTap: () => context.push('/urun/${s.urunId}'),
              title: Text(s.ad, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text([
                'Stok ${miktar(s.stok)}',
                if (s.kacGunYeter != null) '~${miktar(s.kacGunYeter!)} gün yeter' else 'kritik seviyede',
                if (s.gunlukHiz > 0) 'günde ${miktar(s.gunlukHiz)}',
              ].join(' · ')),
              trailing: s.onerilenMiktar > 0
                  ? Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text('Öneri', style: TextStyle(color: Renk.soluk, fontSize: 12)),
                      Text('+${miktar(s.onerilenMiktar)}', style: TextStyle(fontWeight: FontWeight.w700, color: Renk.ana)),
                    ])
                  : Text('Satış yok', style: TextStyle(color: Renk.soluk, fontSize: 12)),
            ),
        ]),
      ),
    );
  }
}
