/// Sunucu bir sorguda en çok 1000 satır döndürür; büyük listeler sayfa sayfa okunur.
/// [sorgu] sıralı olmalı ki sayfalar arasında satır kaymasın.
Future<List<Map<String, dynamic>>> tumSatirlar(
  Future<List<Map<String, dynamic>>> Function(int bas, int son) sorgu,
) async {
  const sayfa = 1000;
  final hepsi = <Map<String, dynamic>>[];
  while (true) {
    final gelen = await sorgu(hepsi.length, hepsi.length + sayfa - 1);
    hepsi.addAll(gelen);
    if (gelen.length < sayfa) return hepsi;
  }
}
