import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/theme.dart';

/// Ana sayfa özetindeki rakamlar.
/// Şimdilik demo değerler; 10. haftada Supabase görünümlerinden
/// (cari_bakiye, kasa_durum, skt_risk) okunacak.
class AnaSayfaOzeti {
  const AnaSayfaOzeti({
    required this.alacak,
    required this.borc,
    required this.kasa,
    required this.bugunSatis,
    required this.bugunTahsilat,
    required this.sktRiskliUrun,
    required this.vadesiGecenCari,
  });

  final double alacak;
  final double borc;
  final double kasa;
  final double bugunSatis;
  final double bugunTahsilat;
  final int sktRiskliUrun;
  final int vadesiGecenCari;

  static const demo = AnaSayfaOzeti(
    alacak: 12450,
    borc: 8300,
    kasa: 3920,
    bugunSatis: 2140,
    bugunTahsilat: 900,
    sktRiskliUrun: 3,
    vadesiGecenCari: 2,
  );
}

class AnaSayfaEkrani extends StatelessWidget {
  const AnaSayfaEkrani({super.key, this.ozet = AnaSayfaOzeti.demo});

  final AnaSayfaOzeti ozet;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Demo Gıda Market'),
        actions: [
          IconButton(
            tooltip: 'Çıkış',
            icon: const Icon(Icons.logout),
            onPressed: () => context.go('/giris'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _OzetKarti(ozet: ozet),
          const SizedBox(height: 12),
          if (ozet.sktRiskliUrun > 0)
            _Uyari(
              metin: '${ozet.sktRiskliUrun} ürünün SKT riski yüksek',
              ikon: Icons.warning_amber_rounded,
              renk: Renk.kirmizi,
              zemin: Renk.kirmiziAcik,
              onTap: () => context.push('/skt-riskleri'),
            ),
          if (ozet.vadesiGecenCari > 0) ...[
            const SizedBox(height: 8),
            _Uyari(
              metin: '${ozet.vadesiGecenCari} müşterinin vadesi geçti',
              ikon: Icons.schedule,
              renk: Renk.sari,
              zemin: Renk.sariAcik,
              onTap: () => context.go('/cariler'),
            ),
          ],
          const SizedBox(height: 20),
          const Text(
            'HIZLI İŞLEMLER',
            style: TextStyle(color: Renk.soluk, fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: .8),
          ),
          const SizedBox(height: 8),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            children: const [
              _HizliIslem(etiket: 'Satış', ikon: Icons.point_of_sale, yol: '/satis'),
              _HizliIslem(etiket: 'Mal Geldi', ikon: Icons.local_shipping_outlined, yol: '/alis'),
              _HizliIslem(etiket: 'Tahsilat', ikon: Icons.south_west, yol: '/tahsilat'),
              _HizliIslem(etiket: 'Ödeme', ikon: Icons.north_east, yol: '/odeme'),
              _HizliIslem(etiket: 'Gider', ikon: Icons.receipt_long_outlined, yol: '/gider'),
              _HizliIslem(etiket: 'Fire', ikon: Icons.delete_sweep_outlined, yol: '/fire'),
            ],
          ),
        ],
      ),
    );
  }
}

class _OzetKarti extends StatelessWidget {
  const _OzetKarti({required this.ozet});

  final AnaSayfaOzeti ozet;

  @override
  Widget build(BuildContext context) {
    const etiket = TextStyle(color: Colors.white70, fontSize: 12);
    const buyuk = TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w700);
    const kalin = TextStyle(color: Colors.white, fontWeight: FontWeight.w600);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Renk.ana, borderRadius: BorderRadius.circular(16)),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Alacak', style: etiket),
                  Text(paraKisa(ozet.alacak), style: buyuk),
                ]),
              ),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                const Text('Borç', style: etiket),
                Text(paraKisa(ozet.borc), style: buyuk),
              ]),
            ],
          ),
          const Divider(color: Colors.white24, height: 24),
          Row(children: [
            const Expanded(child: Text('Kasa', style: etiket)),
            Text(paraKisa(ozet.kasa), style: kalin),
          ]),
          const SizedBox(height: 4),
          Row(children: [
            const Expanded(child: Text('Bugün satış / tahsilat', style: etiket)),
            Text('${paraKisa(ozet.bugunSatis)} / ${paraKisa(ozet.bugunTahsilat)}', style: kalin),
          ]),
        ],
      ),
    );
  }
}

class _Uyari extends StatelessWidget {
  const _Uyari({
    required this.metin,
    required this.ikon,
    required this.renk,
    required this.zemin,
    required this.onTap,
  });

  final String metin;
  final IconData ikon;
  final Color renk;
  final Color zemin;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: zemin,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(children: [
            Icon(ikon, color: renk, size: 20),
            const SizedBox(width: 8),
            Expanded(child: Text(metin, style: TextStyle(color: renk, fontWeight: FontWeight.w500))),
            Icon(Icons.chevron_right, color: renk),
          ]),
        ),
      ),
    );
  }
}

class _HizliIslem extends StatelessWidget {
  const _HizliIslem({required this.etiket, required this.ikon, required this.yol});

  final String etiket;
  final IconData ikon;
  final String yol;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => context.push(yol),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: Renk.anaAcik, borderRadius: BorderRadius.circular(10)),
              child: Icon(ikon, color: Renk.ana),
            ),
            const SizedBox(height: 8),
            Text(etiket, style: const TextStyle(fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}
