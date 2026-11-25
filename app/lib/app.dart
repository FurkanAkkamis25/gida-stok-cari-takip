import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/config.dart';
import 'core/router.dart';
import 'core/tercihler.dart';
import 'core/theme.dart';

class StokCariApp extends ConsumerStatefulWidget {
  const StokCariApp({super.key});

  @override
  ConsumerState<StokCariApp> createState() => _StokCariAppState();
}

class _StokCariAppState extends ConsumerState<StokCariApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Renk.koyu = _koyu(ref.read(temaProvider));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() => _uygula(ref.read(temaProvider));

  bool _koyu(ThemeMode m) => switch (m) {
        ThemeMode.light => false,
        ThemeMode.dark => true,
        ThemeMode.system => WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark,
      };

  /// Renkler tek yerden okunduğu için görünüm değişince tüm ekran yeniden çizilir.
  /// Durum korunur: sepet, form ve açık sayfalar kaybolmaz.
  void _uygula(ThemeMode m) {
    if (!mounted || Renk.koyu == _koyu(m)) return;
    Renk.koyu = _koyu(m);
    void yenile(Element e) {
      e.markNeedsBuild();
      e.visitChildren(yenile);
    }

    yenile(context as Element);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(temaProvider, (_, m) => WidgetsBinding.instance.addPostFrameCallback((_) => _uygula(m)));
    return MaterialApp.router(
      title: Config.uygulamaAdi,
      debugShowCheckedModeBanner: false,
      theme: uygulamaTemasi(),
      routerConfig: ref.watch(routerProvider),
      locale: const Locale('tr', 'TR'),
      supportedLocales: const [Locale('tr', 'TR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
    );
  }
}
