import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

extension GeriDon on BuildContext {
  /// Bir önceki sayfaya döner. Sayfa adresle veya yenilenerek açıldıysa altında sayfa
  /// yoktur (web); o zaman pop hata verir, bu yüzden [yedek] adrese gidilir.
  void geriDon({String yedek = '/'}) => canPop() ? pop() : go(yedek);
}
