import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config.dart';
import '../../core/tercihler.dart';
import '../../core/theme.dart';
import '../oturum/oturum.dart';
import '../oturum/profil.dart';

/// Turda gösterilebilen yerler
enum Hedef { kart, hizli, uyari, yeniIslem, zil, gecmis, cariler, urunler, raporlar, hesap }

/// Bir öğeyi turda gösterilebilir yapar; görünüşünü değiştirmez
class RehberHedefi extends StatefulWidget {
  const RehberHedefi(this.hedef, {super.key, required this.child});

  final Hedef hedef;
  final Widget child;

  static final _acik = <Hedef, _RehberHedefiState>{};

  static BuildContext? bul(Hedef h) {
    final s = _acik[h];
    if (s == null || !s.mounted) return null;
    final kutu = s.context.findRenderObject();
    return kutu is RenderBox && kutu.hasSize && !kutu.size.isEmpty ? s.context : null;
  }

  @override
  State<RehberHedefi> createState() => _RehberHedefiState();
}

class _RehberHedefiState extends State<RehberHedefi> {
  @override
  void initState() {
    super.initState();
    RehberHedefi._acik[widget.hedef] = this;
  }

  @override
  void didUpdateWidget(RehberHedefi eski) {
    super.didUpdateWidget(eski);
    if (eski.hedef != widget.hedef) {
      if (RehberHedefi._acik[eski.hedef] == this) RehberHedefi._acik.remove(eski.hedef);
      RehberHedefi._acik[widget.hedef] = this;
    }
  }

  @override
  void dispose() {
    if (RehberHedefi._acik[widget.hedef] == this) RehberHedefi._acik.remove(widget.hedef);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class RehberAdimi {
  const RehberAdimi(this.hedef, this.baslik, this.metin);
  final Hedef hedef;
  final String baslik;
  final String metin;
}

/// Role göre anlatılacaklar; ekranda olmayan öğe atlanır
List<RehberAdimi> rehberAdimlari(Rol rol) {
  final depo = rol.yapar(Yetki.depo), satis = rol.yapar(Yetki.satis);
  return [
    RehberAdimi(
      Hedef.kart,
      rol.yonetici ? 'Kasanız bir bakışta' : 'Bugünün özeti',
      rol.yonetici
          ? 'Nakit, kart ve havale ayrı görünür. Alacak ve borcunuz da burada. Dokununca kasa defteri açılır.'
          : 'Bugün yapılan satış ve alınan tahsilat burada görünür.',
    ),
    RehberAdimi(
      Hedef.hizli,
      'Günlük işleriniz tek dokunuşta',
      [
        if (satis) 'Satış: ürünü okutun ya da listeden seçin. Müşteri seçmezseniz perakende olur, veresiyede müşteri seçersiniz.',
        if (depo) 'Mal Geldi: gelen ürünleri son kullanma tarihiyle stoğa ekleyin.',
        if (!satis && !depo) 'Yapabileceğiniz işlemler burada.',
      ].join('\n'),
    ),
    const RehberAdimi(Hedef.yeniIslem, 'Yeni işlem', 'Satış, mal kabul, tahsilat ve diğer işlemleri buradan başlatın.'),
    const RehberAdimi(
      Hedef.uyari,
      'Bugünün uyarıları',
      'Tarihi yaklaşan ürün, geciken borç ve azalan stok. Dokununca ilgili liste açılır, çarpıyla o gün gizlenir.',
    ),
    const RehberAdimi(Hedef.zil, 'Bildirimler', 'Dikkat isteyen her şey burada toplanır. Sayı, bekleyen bildirim adedidir.'),
    const RehberAdimi(
      Hedef.gecmis,
      'İşlem geçmişi',
      'Yapılan tüm işlemler. Bir işlemi açıp iade alabilir, yetkiniz varsa iptal edebilirsiniz.',
    ),
    RehberAdimi(
      Hedef.cariler,
      satis ? 'Müşteriler ve veresiye' : 'Tedarikçiler',
      satis
          ? 'Kimin ne kadar borcu olduğunu görün, tahsilat alın, hesap dökümünü PDF olarak gönderin.'
          : 'Mal aldığınız firmalar ve iletişim bilgileri.',
    ),
    const RehberAdimi(Hedef.urunler, 'Ürünler ve stok', 'Ürünleri, barkodları, stokları ve son kullanma tarihlerini buradan yönetin.'),
    const RehberAdimi(Hedef.raporlar, 'Raporlar', 'Kâr, nakit akışı, KDV, vadeler ve stok değeri. İstediğiniz tarih aralığını seçebilirsiniz.'),
    RehberAdimi(
      Hedef.hesap,
      'Hesabınız ve ayarlar',
      rol.yonetici
          ? 'İlk kurulum, çalışanlar, personel maaşları ve koyu görünüm burada. Bu rehberi de buradan yeniden açabilirsiniz.'
          : 'Şifrenizi ve görünümü değiştirin. Bu rehberi de buradan yeniden açabilirsiniz.',
    ),
  ];
}

/// Bu cihazda, bu kullanıcı için tur daha önce gösterildi mi? Tercih saklanamıyorsa gösterilmez.
bool rehberGerekli(WidgetRef ref, Profil p) => ref.read(tercihDeposuProvider)?.getBool('rehber_${p.id}') == null &&
    ref.read(tercihDeposuProvider) != null;

Future<void> rehberiAc(BuildContext context, WidgetRef ref) async {
  final profil = ref.read(profilProvider).value;
  if (profil == null) return;
  // Yarıda kesilse de her açılışta yeniden çıkmasın
  ref.read(tercihDeposuProvider)?.setBool('rehber_${profil.id}', true);
  final yonlendir = GoRouter.of(context);
  final yol = await showGeneralDialog<String>(
    context: context,
    useRootNavigator: true,
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 250),
    transitionBuilder: (_, a, _, c) => FadeTransition(opacity: a, child: c),
    pageBuilder: (_, _, _) => _Tur(rol: profil.rol, ad: profil.adSoyad.split(' ').first),
  );
  if (yol != null) yonlendir.push(yol);
}

/// Profil ve ana sayfa hazır olunca turu bir kez başlatır
class RehberBaslatici extends ConsumerStatefulWidget {
  const RehberBaslatici({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<RehberBaslatici> createState() => _RehberBaslaticiState();
}

class _RehberBaslaticiState extends ConsumerState<RehberBaslatici> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final p = ref.read(profilProvider).value;
      if (p != null && rehberGerekli(ref, p) && (ModalRoute.of(context)?.isCurrent ?? true)) rehberiAc(context, ref);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _Tur extends StatefulWidget {
  const _Tur({required this.rol, required this.ad});
  final Rol rol;
  final String ad;

  @override
  State<_Tur> createState() => _TurState();
}

class _TurState extends State<_Tur> {
  late final _adimlar = rehberAdimlari(widget.rol).where((a) => RehberHedefi.bul(a.hedef) != null).toList();

  /// -1: karşılama, adım sayısı: bitiş
  int _sira = -1;

  bool get _karsilama => _sira < 0;
  bool get _bitis => _sira >= _adimlar.length;

  Future<void> _git(int yon) async {
    var i = _sira + yon;
    // Tur sürerken ekrandan kalkan öğe atlanır
    while (i >= 0 && i < _adimlar.length && RehberHedefi.bul(_adimlar[i].hedef) == null) {
      i += yon;
    }
    i = i.clamp(-1, _adimlar.length);
    if (i >= 0 && i < _adimlar.length) {
      final c = RehberHedefi.bul(_adimlar[i].hedef)!;
      if (Scrollable.maybeOf(c) != null) {
        await Scrollable.ensureVisible(c, alignment: .2, duration: const Duration(milliseconds: 250));
      }
    }
    if (mounted) setState(() => _sira = i);
  }

  Rect? _yer(Size ekran) {
    if (_karsilama || _bitis) return null;
    final c = RehberHedefi.bul(_adimlar[_sira].hedef);
    final kutu = c?.findRenderObject() as RenderBox?;
    if (kutu == null) return null;
    final r = (kutu.localToGlobal(Offset.zero) & kutu.size).inflate(6);
    // Ekranı kaplayan öğede de balona yer kalsın
    return r.intersect(Rect.fromLTWH(4, 4, ekran.width - 8, ekran.height - 8));
  }

  @override
  Widget build(BuildContext context) {
    final ekran = MediaQuery.sizeOf(context);
    final yer = _yer(ekran);
    return Material(
      type: MaterialType.transparency,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _bitis || _karsilama ? null : () => _git(1),
        child: yer == null
            ? ColoredBox(
                color: const Color(0xE0081510),
                child: SafeArea(child: Center(child: _karsilama ? _karsilamaKarti() : _bitisKarti())),
              )
            : TweenAnimationBuilder<Rect?>(
                tween: RectTween(end: yer),
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeInOutCubic,
                builder: (_, r, _) => _isikli(ekran, r ?? yer),
              ),
      ),
    );
  }

  Widget _isikli(Size ekran, Rect r) {
    const ok = 56.0;
    final guvenli = MediaQuery.paddingOf(context);
    final altBosluk = ekran.height - r.bottom - guvenli.bottom, ustBosluk = r.top - guvenli.top;
    final altta = altBosluk >= ustBosluk;
    final bosluk = max(altta ? altBosluk : ustBosluk, 0.0);
    final genislik = min(ekran.width - 32, 400.0);
    final double sol = (r.center.dx - genislik / 2).clamp(16.0, max(16.0, ekran.width - genislik - 16)).toDouble();
    // Öğe çok büyükse balon üzerine biner; ok çizilmez
    final sigar = bosluk >= 220;
    final balon = SizedBox(width: genislik, child: _Balon(
      adim: _adimlar[_sira],
      sira: _sira,
      toplam: _adimlar.length,
      enFazla: sigar ? bosluk - ok - 16 : ekran.height * .5,
      onGeri: () => _git(-1),
      onIleri: () => _git(1),
      onAtla: () => Navigator.pop(context),
    ));
    final balonUcu = Offset(
      (r.center.dx < ekran.width / 2 ? sol + genislik * .62 : sol + genislik * .38),
      altta ? r.bottom + ok : r.top - ok,
    );
    return Stack(children: [
      Positioned.fill(
        child: CustomPaint(
          painter: _Isik(r, ok: sigar ? (balonUcu, Offset(r.center.dx, altta ? r.bottom + 6 : r.top - 6)) : null),
        ),
      ),
      if (!sigar)
        Positioned(left: sol, bottom: guvenli.bottom + 16, child: balon)
      else if (altta)
        Positioned(left: sol, top: r.bottom + ok, child: balon)
      else
        Positioned(left: sol, bottom: ekran.height - r.top + ok, child: balon),
    ]);
  }

  /// Metin sığmazsa kayar, düğmeler hep görünür
  Widget _kart(List<Widget> c, List<Widget> dugmeler) => Container(
        constraints: const BoxConstraints(maxWidth: 420),
        margin: const EdgeInsets.all(20),
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(color: Renk.yuzey, borderRadius: BorderRadius.circular(28)),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Flexible(
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: c),
            ),
          ),
          ...dugmeler,
        ]),
      );

  Widget _madde(IconData ikon, String baslik, String metin) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(color: Renk.anaAcik, borderRadius: BorderRadius.circular(12)),
            child: Icon(ikon, color: Renk.ana, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(baslik, style: TextStyle(fontWeight: FontWeight.w800, color: Renk.yazi)),
              Text(metin, style: TextStyle(color: Renk.soluk, fontSize: 13)),
            ]),
          ),
        ]),
      );

  Widget _karsilamaKarti() => _kart([
        Center(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Image.asset('assets/gorseller/logo.png', width: 72, height: 72),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          '${Config.uygulamaAdi}\'ye hoş geldiniz, ${widget.ad}',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: Renk.yazi),
        ),
        const SizedBox(height: 18),
        if (widget.rol.yapar(Yetki.satis) || widget.rol.paraGorur)
          _madde(Icons.menu_book_outlined, 'Veresiye defteriniz cebinizde', 'Kim ne kadar borçlu, vadesi ne zaman; hepsi güncel.'),
        _madde(Icons.inventory_2_outlined, 'Stok ve son kullanma tarihi', 'Biten ve tarihi yaklaşan ürünü önceden görün.'),
        if (widget.rol.yapar(Yetki.rapor))
          _madde(Icons.insights_outlined, 'Kâr ve raporlar', 'Ne kazandığınızı hesap yapmadan öğrenin.'),
      ], [
        FilledButton(onPressed: () => _git(1), child: const Text('1 dakikada tanıyalım')),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Atla')),
      ]);

  Widget _bitisKarti() => _kart([
        Icon(Icons.check_circle, color: Renk.ana, size: 56),
        const SizedBox(height: 10),
        Text('Hazırsınız', textAlign: TextAlign.center, style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: Renk.yazi)),
        const SizedBox(height: 18),
        _madde(
          Icons.undo,
          'Yanlış yapmaktan korkmayın',
          widget.rol.yapar(Yetki.iptal)
              ? 'Kayıttan sonra altta çıkan GERİ AL ile hemen düzeltin. Sonradan da iptal edebilirsiniz.'
              : 'Yanlış kayıt olursa yöneticinize söyleyin, geri alabilir.',
        ),
        _madde(Icons.arrow_back, 'Geri dönmek kolay', 'Sol üstteki ok bir önceki sayfaya döner; girdiğiniz bilgi varsa önce sorulur.'),
        if (widget.rol.yonetici)
          _madde(Icons.rocket_launch_outlined, 'Sırada ilk kurulum', 'Ürünlerinizi, veresiyelerinizi ve kasanızı Excel\'den ya da elle girin.'),
      ], [
        if (widget.rol.yonetici) ...[
          FilledButton(onPressed: () => Navigator.pop(context, '/kurulum'), child: const Text('İlk kuruluma geç')),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Sonra')),
        ] else
          FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Başla')),
      ]);
}

class _Balon extends StatelessWidget {
  const _Balon({
    required this.adim,
    required this.sira,
    required this.toplam,
    required this.enFazla,
    required this.onGeri,
    required this.onIleri,
    required this.onAtla,
  });

  final RehberAdimi adim;
  final int sira;
  final int toplam;
  final double enFazla;
  final VoidCallback onGeri, onIleri, onAtla;

  @override
  Widget build(BuildContext context) => Container(
        constraints: BoxConstraints(maxHeight: max(enFazla, 140)),
        decoration: BoxDecoration(color: Renk.yuzey, borderRadius: BorderRadius.circular(22)),
        padding: const EdgeInsets.fromLTRB(18, 16, 12, 8),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(adim.baslik, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Renk.yazi)),
          const SizedBox(height: 4),
          Flexible(child: SingleChildScrollView(child: Text(adim.metin, style: TextStyle(color: Renk.soluk)))),
          const SizedBox(height: 6),
          Row(children: [
            Text('${sira + 1} / $toplam', style: TextStyle(color: Renk.soluk, fontSize: 12, fontWeight: FontWeight.w700)),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                // Dar ekranda veya büyük yazıda taşmasın
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(children: [
                    TextButton(onPressed: onAtla, child: const Text('Atla')),
                    if (sira > 0) IconButton(tooltip: 'Önceki adım', onPressed: onGeri, icon: const Icon(Icons.arrow_back, size: 20)),
                    TextButton(onPressed: onIleri, child: Text(sira + 1 == toplam ? 'Bitir' : 'İleri')),
                  ]),
                ),
              ),
            ),
          ]),
        ]),
      );
}

/// Karartma, aydınlatılan öğe ve balondan öğeye kıvrımlı ok
class _Isik extends CustomPainter {
  _Isik(this.yer, {this.ok});
  final Rect yer;
  final (Offset, Offset)? ok;

  @override
  void paint(Canvas canvas, Size size) {
    final delik = RRect.fromRectAndRadius(yer, const Radius.circular(20));
    canvas.drawPath(
      Path.combine(PathOperation.difference, Path()..addRect(Offset.zero & size), Path()..addRRect(delik)),
      Paint()..color = const Color(0xD9081510),
    );
    canvas.drawRRect(
      delik,
      Paint()
        ..color = const Color(0xFF3CCB9F)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
    if (ok case (final bas, final uc)) {
      final cizgi = Paint()
        ..color = const Color(0xFF3CCB9F)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 3;
      final kontrol = Offset(bas.dx, (bas.dy + uc.dy) / 2);
      canvas.drawPath(Path()..moveTo(bas.dx, bas.dy)..quadraticBezierTo(kontrol.dx, kontrol.dy, uc.dx, uc.dy), cizgi);
      final aci = atan2(uc.dy - kontrol.dy, uc.dx - kontrol.dx);
      for (final s in [-1, 1]) {
        canvas.drawLine(uc, uc - Offset(cos(aci + s * .55), sin(aci + s * .55)) * 13, cizgi);
      }
    }
  }

  @override
  bool shouldRepaint(_Isik eski) => eski.yer != yer || eski.ok != ok;
}
