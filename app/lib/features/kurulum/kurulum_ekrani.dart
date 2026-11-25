import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/hata.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import '../../shared/geri_don.dart';
import '../../shared/yenile.dart';
import '../oturum/oturum.dart';
import '../uretim/uretim.dart';
import 'kurulum_deposu.dart';

/// Var olan işletmenin uygulamaya geçişi. Her adımda işletmeye uyan yol seçilir;
/// hiçbir adım zorunlu değildir, sonradan da dönülebilir.
class KurulumEkrani extends ConsumerWidget {
  const KurulumEkrani({super.key});

  Future<void> _dene(BuildContext context, WidgetRef ref, Future<void> Function() is_, String mesaj) async {
    try {
      await is_();
      ref.invalidate(kurulumDurumuProvider);
      verileriYenile(ref);
      if (context.mounted) bildir(context, mesaj);
    } catch (e) {
      if (context.mounted) bildir(context, hataMesaji(e), hata: true);
    }
  }

  Future<void> _stoksuz(BuildContext context, WidgetRef ref, bool acik) async {
    final firma = ref.read(profilProvider).value!.firmaId;
    final depo = ref.read(kurulumDeposuProvider);
    if (acik) {
      return _dene(context, ref, () => depo.eksiStokIzni(firma, izin: false), 'Stokta olmayan ürün artık satılamaz');
    }
    final onay = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Stok girmeden başlansın mı?'),
        content: const Text(
          'Stokta görünmeyen ürünler de satılabilir; stok eksiye düşer. Vaktiniz olunca Sayım ekranından '
          'ürünleri sayın, stok kendiliğinden düzelir. Sayım bitince bu izni buradan kapatın.\n\n'
          'Sayıma kadar stok miktarları ve SKT uyarıları doğru olmaz.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Başla')),
        ],
      ),
    );
    if (onay == true && context.mounted) {
      await _dene(context, ref, () => depo.eksiStokIzni(firma, izin: true), 'Stok girmeden satış yapılabilir');
    }
  }

  Future<void> _kasa(BuildContext context, WidgetRef ref, KurulumDurumu d) async {
    final sonuc = await showDialog<(double, double)>(context: context, builder: (_) => _KasaPenceresi(durum: d));
    if (sonuc == null || !context.mounted) return;
    await _dene(
      context,
      ref,
      () => ref.read(kurulumDeposuProvider).acilisKasa(nakit: sonuc.$1, havale: sonuc.$2),
      'Kasa açılışı kaydedildi',
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('İlk Kurulum')),
      body: AsyncGorunum(
        deger: ref.watch(kurulumDurumuProvider),
        tekrarDene: () => ref.invalidate(kurulumDurumuProvider),
        veri: (d) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'İşletmenizin bugünkü durumunu girin. Buradaki tutarlar satış, alış veya gelir sayılmaz. '
              'Geçmiş işlemleri girmenize gerek yok; son durum yeterli.',
              style: TextStyle(color: Renk.soluk),
            ),
            const SizedBox(height: 16),
            Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: SwitchListTile(
                title: const Text('Kendi ürettiğimiz ürünleri satıyoruz', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: const Text('Pastane, fırın, kafe gibi. Un, krema gibi malzemeler ayrı izlenir; reçete girmeniz gerekmez.'),
                value: d.uretimYapar,
                onChanged: (v) => _dene(
                  context,
                  ref,
                  () async {
                    await ref.read(uretimDeposuProvider).uretimAyarla(ref.read(profilProvider).value!.firmaId, yapar: v);
                    ref.invalidate(uretimYaparProvider);
                  },
                  v ? 'Ürün kartlarına tür seçimi eklendi' : 'Üretim kapatıldı',
                ),
              ),
            ),
            _Adim(
              no: 1,
              baslik: 'Ürünler ve stok',
              durum: d.urun == 0
                  ? null
                  : '${d.urun} ürün · ${d.eksiStok && d.stoklu == 0 ? 'stok girilmeden başlandı' : '${d.stoklu} ürünün stoğu girildi'}',
              hazir: d.urunHazir,
              secenekler: [
                _Secenek(
                  ikon: Icons.table_view_outlined,
                  baslik: 'Excel\'den aktar',
                  aciklama: 'Listeniz veya eski programınız varsa. En hızlı yol.',
                  onerilen: true,
                  onTap: () => context.push('/kurulum/aktar/urun'),
                ),
                _Secenek(
                  ikon: Config.telefonOzellikleri ? Icons.qr_code_scanner : Icons.edit_outlined,
                  baslik: Config.telefonOzellikleri ? 'Raf raf okutarak gir' : 'Tek tek gir',
                  aciklama: Config.telefonOzellikleri
                      ? 'Liste yoksa: barkodu okut, fiyat ve stoğu yaz, sıradakine geç.'
                      : 'Liste yoksa: ad, fiyat ve stoğu yaz, sıradakine geç.',
                  onTap: () => context.push('/kurulum/hizli-urun'),
                ),
                if (d.urun > 0)
                  _Secenek(
                    ikon: Icons.inventory_2_outlined,
                    baslik: 'Kayıtlı ürünlerin stoğunu gir',
                    aciklama: 'Ürünleri eklediniz, eldeki miktar ve SKT\'ler kaldı.',
                    onTap: () => context.push('/kurulum/stok'),
                  ),
                _Secenek(
                  ikon: d.eksiStok ? Icons.lock_outline : Icons.bolt_outlined,
                  baslik: d.eksiStok ? 'Stoksuz satışı kapat' : 'Stok girmeden başla',
                  aciklama: d.eksiStok
                      ? 'Sayımı bitirdiyseniz kapatın; olmayan ürün satılamaz.'
                      : 'Sayacak vaktiniz yoksa: hemen satın, stoğu sonra sayın.',
                  onTap: () => _stoksuz(context, ref, d.eksiStok),
                ),
              ],
            ),
            _Adim(
              no: 2,
              baslik: 'Veresiye ve borçlar',
              durum: d.cariHazir ? '${d.musteri} müşteri · ${d.tedarikci} tedarikçi' : null,
              hazir: d.cariHazir,
              secenekler: [
                _Secenek(
                  ikon: Icons.table_view_outlined,
                  baslik: 'Excel\'den aktar',
                  aciklama: 'Müşteri listesi ve bakiyeler bir dosyadaysa.',
                  onTap: () => context.push('/kurulum/aktar/cari'),
                ),
                _Secenek(
                  ikon: Icons.menu_book_outlined,
                  baslik: 'Veresiye defterinden gir',
                  aciklama: 'Her kişinin defterdeki son borcunu yazın.',
                  onTap: () => context.push('/kurulum/bakiye'),
                ),
              ],
            ),
            _Adim(
              no: 3,
              baslik: 'Kasadaki para',
              durum: d.kasaHazir ? 'Nakit ${para(d.nakit)} · Banka ${para(d.havale)}' : null,
              hazir: d.kasaHazir,
              secenekler: [
                _Secenek(
                  ikon: Icons.account_balance_wallet_outlined,
                  baslik: d.kasaHazir ? 'Tutarı düzelt' : 'Kasa ve bankadaki parayı gir',
                  aciklama: 'İsterseniz geçin; kasa sıfırdan başlar.',
                  onTap: () => _kasa(context, ref, d),
                ),
              ],
            ),
            _Adim(
              no: 4,
              baslik: 'Çalışanlar',
              durum: d.calisan > 1 ? '${d.calisan} kullanıcı' : null,
              hazir: d.calisan > 1,
              secenekler: [
                _Secenek(
                  ikon: Icons.group_add_outlined,
                  baslik: 'Çalışan ekle',
                  aciklama: 'Tek başınıza kullanacaksanız geçin.',
                  onTap: () => context.push('/calisanlar'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (d.tamam)
              Text('Kurulum tamamlandı. Eksik kalan varsa yukarıdan ekleyebilirsiniz.', style: TextStyle(color: Renk.soluk))
            else
              FilledButton(
                onPressed: () async {
                  await _dene(context, ref, () => ref.read(kurulumDeposuProvider).bitir(tamam: true), 'Kurulum tamamlandı');
                  if (context.mounted) context.geriDon();
                },
                child: const Text('Kurulumu Bitir'),
              ),
          ],
        ),
      ),
    );
  }
}

class _Adim extends StatelessWidget {
  const _Adim({required this.no, required this.baslik, required this.hazir, required this.secenekler, this.durum});

  final int no;
  final String baslik;
  final bool hazir;
  final String? durum;
  final List<Widget> secenekler;

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ListTile(
              leading: CircleAvatar(
                backgroundColor: hazir ? Renk.anaZemin : Renk.anaAcik,
                child: hazir
                    ? const Icon(Icons.check, color: Colors.white)
                    : Text('$no', style: TextStyle(color: Renk.ana, fontWeight: FontWeight.w700)),
              ),
              title: Text(baslik, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: durum == null ? null : Text(durum!),
            ),
            ...secenekler,
          ]),
        ),
      );
}

class _Secenek extends StatelessWidget {
  const _Secenek({required this.ikon, required this.baslik, required this.aciklama, required this.onTap, this.onerilen = false});

  final IconData ikon;
  final String baslik;
  final String aciklama;
  final VoidCallback onTap;
  final bool onerilen;

  @override
  Widget build(BuildContext context) => ListTile(
        leading: Icon(ikon, color: Renk.ana),
        title: Text(onerilen ? '$baslik (önerilen)' : baslik),
        subtitle: Text(aciklama),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      );
}

class _KasaPenceresi extends StatefulWidget {
  const _KasaPenceresi({required this.durum});
  final KurulumDurumu durum;

  @override
  State<_KasaPenceresi> createState() => _KasaPenceresiState();
}

class _KasaPenceresiState extends State<_KasaPenceresi> {
  late final _nakit = TextEditingController(text: widget.durum.nakit == 0 ? '' : sayiYaz(widget.durum.nakit));
  late final _havale = TextEditingController(text: widget.durum.havale == 0 ? '' : sayiYaz(widget.durum.havale));
  String? _hata;

  @override
  void dispose() {
    _nakit.dispose();
    _havale.dispose();
    super.dispose();
  }

  void _kaydet() {
    double? oku(TextEditingController c) => c.text.trim().isEmpty ? 0 : sayiOku(c.text);
    final n = oku(_nakit), h = oku(_havale);
    if (n == null || h == null || n < 0 || h < 0) return setState(() => _hata = 'Geçerli bir tutar girin');
    Navigator.pop(context, (n, h));
  }

  @override
  Widget build(BuildContext context) {
    const klavye = TextInputType.numberWithOptions(decimal: true);
    return AlertDialog(
      title: const Text('Kasadaki para'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: _nakit, keyboardType: klavye, decoration: const InputDecoration(labelText: 'Kasadaki nakit (₺)')),
        const SizedBox(height: 12),
        TextField(
          controller: _havale,
          keyboardType: klavye,
          decoration: InputDecoration(labelText: 'Bankadaki para (₺)', errorText: _hata),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
        FilledButton(onPressed: _kaydet, child: const Text('Kaydet')),
      ],
    );
  }
}

/// Ana sayfada, kurulum bitene kadar yalnızca yöneticiye görünen kart
class KurulumKarti extends ConsumerWidget {
  const KurulumKarti({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(kurulumDurumuProvider).value;
    if (d == null || d.tamam) return const SizedBox.shrink();
    final kalan = [
      if (!d.urunHazir) 'ürünler ve stok',
      if (!d.cariHazir) 'veresiye ve borçlar',
      if (!d.kasaHazir) 'kasa',
    ];
    return Card(
      color: Renk.maviAcik,
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        leading: Icon(Icons.rocket_launch_outlined, color: Renk.mavi),
        title: const Text('İlk kurulumu tamamlayın', style: TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(kalan.isEmpty ? 'Her şey hazır, kurulumu bitirin.' : 'Kalan: ${kalan.join(', ')}'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.push('/kurulum'),
      ),
    );
  }
}
