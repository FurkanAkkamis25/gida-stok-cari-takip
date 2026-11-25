import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Geniş ekran düzeni bu genişlikten itibaren açılır. Telefon yan çevrilince
/// genişlik yeterli olsa da yükseklik kalmadığı için telefon düzeni korunur.
const _masaustuGenislik = 760.0;
const _masaustuYukseklik = 500.0;

/// Yan menü bu genişliğin altında yalnızca simgelerle gösterilir.
const yanMenuTamGenislik = 1100.0;

bool masaustu(BuildContext context) {
  final boyut = MediaQuery.sizeOf(context);
  return boyut.width >= _masaustuGenislik && boyut.height >= _masaustuYukseklik;
}

/// Masaüstünde başlıklar içerikle aynı hizada, düğmeler içeriği kadar geniş olur.
ThemeData masaustuTemasi(ThemeData tema) => tema.copyWith(
  appBarTheme: tema.appBarTheme.copyWith(
    titleSpacing: 24,
    toolbarHeight: 72,
    actionsPadding: const EdgeInsets.only(right: 16),
    titleTextStyle: tema.appBarTheme.titleTextStyle?.copyWith(fontSize: 24),
  ),
  filledButtonTheme: FilledButtonThemeData(
    style: tema.filledButtonTheme.style?.copyWith(
      minimumSize: const WidgetStatePropertyAll(Size(64, 48)),
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 20)),
    ),
  ),
);

/// Sayfa geçişleri: masaüstünde yan menü sabit kalsın diye yalnızca içerik belirir,
/// telefonda platformun kendi geçişi kullanılır.
class UyarlanirGecis extends PageTransitionsBuilder {
  const UyarlanirGecis();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (masaustu(context)) return FadeTransition(opacity: animation, child: child);
    return const PageTransitionsTheme().buildTransitions(route, context, animation, secondaryAnimation, child);
  }
}

/// Masaüstünde liste ve panoların içerik alanı: sola yaslı, çok geniş ekranda sınırlı.
class IcerikAlani extends StatelessWidget {
  const IcerikAlani({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 32),
      children: [
        Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1320),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ),
      ],
    );
  }
}

/// Form ve tek adımlı işlem sayfaları masaüstünde ekrana yayılmaz, ortada okunur genişlikte durur.
class DarSayfa extends StatelessWidget {
  const DarSayfa({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!masaustu(context)) return child;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 820), child: child),
    );
  }
}

class TabloSutunu {
  const TabloSutunu(this.baslik, {this.esnek = 1, this.sagda = false, this.genislik});

  final String baslik;
  final int esnek;
  final bool sagda;

  /// Doluysa sütun sabit genişliktedir (eylem düğmeleri için)
  final double? genislik;
}

class TabloSatiri {
  const TabloSatiri(this.hucreler, {this.onTap});

  final List<Widget> hucreler;
  final VoidCallback? onTap;
}

/// Fareyle kullanıma uygun tablo: başlık satırı, üzerine gelince vurgulanan satırlar.
class VeriTablosu extends StatelessWidget {
  const VeriTablosu({super.key, required this.sutunlar, required this.satirlar});

  final List<TabloSutunu> sutunlar;
  final List<TabloSatiri> satirlar;

  Widget _satir(List<Widget> hucreler) => Row(
    children: [
      for (final (i, s) in sutunlar.indexed)
        _hucre(s, Align(alignment: s.sagda ? Alignment.centerRight : Alignment.centerLeft, child: hucreler[i])),
    ],
  );

  Widget _hucre(TabloSutunu s, Widget icerik) {
    final kenarli = Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: icerik);
    return s.genislik != null ? SizedBox(width: s.genislik, child: kenarli) : Expanded(flex: s.esnek, child: kenarli);
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: Renk.tabloBasligi,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: _satir([
              for (final s in sutunlar)
                Text(
                  s.baslik,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Renk.soluk, fontSize: 12, fontWeight: FontWeight.w700),
                ),
            ]),
          ),
          for (final satir in satirlar) ...[
            Divider(height: 1, color: Renk.cizgi),
            InkWell(
              onTap: satir.onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), child: _satir(satir.hucreler)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Tablo hücresinde tek satır yazı
class TabloMetni extends StatelessWidget {
  const TabloMetni(this.metin, {super.key, this.kalin = false, this.renk, this.cizili = false});

  final String metin;
  final bool kalin;
  final Color? renk;
  final bool cizili;

  @override
  Widget build(BuildContext context) => Text(
    metin,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      fontSize: 14,
      fontWeight: kalin ? FontWeight.w700 : FontWeight.w500,
      color: renk,
      decoration: cizili ? TextDecoration.lineThrough : null,
    ),
  );
}

/// Bölüm başlığı ve sağında isteğe bağlı eylem
class BolumBasligi extends StatelessWidget {
  const BolumBasligi(this.baslik, {super.key, this.eylem});

  final String baslik;
  final Widget? eylem;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: SizedBox(
      height: 36,
      child: Row(
        children: [
          Expanded(
            child: Text(baslik, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ),
          ?eylem,
        ],
      ),
    ),
  );
}

/// Pano rakamı: başlık, değer ve kısa açıklama
class OzetKutusu extends StatelessWidget {
  const OzetKutusu({super.key, required this.baslik, required this.deger, this.alt, this.ikon, this.renk, this.vurgulu = false});

  final String baslik;
  final String deger;
  final String? alt;
  final IconData? ikon;
  final Color? renk;

  /// Yeşil zeminli ana rakam
  final bool vurgulu;

  @override
  Widget build(BuildContext context) {
    final soluk = vurgulu ? Colors.white70 : Renk.soluk;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: vurgulu ? null : Renk.yuzey,
        gradient: vurgulu
            ? LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Renk.anaKoyu, Renk.anaZemin])
            : null,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  baslik,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: soluk, fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
              if (ikon != null) Icon(ikon, size: 18, color: soluk),
            ],
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                deger,
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.3,
                  color: vurgulu ? Colors.white : (renk ?? Renk.yazi),
                ),
              ),
            ),
          ),
          if (alt != null) ...[
            const SizedBox(height: 2),
            Text(
              alt!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: soluk, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}

/// Eşit genişlikte, eşit yükseklikte yan yana kutular
class EsitSatir extends StatelessWidget {
  const EsitSatir({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, c) in children.indexed) ...[if (i > 0) const SizedBox(width: 14), Expanded(child: c)],
      ],
    ),
  );
}
