import 'dart:math';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/hata.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import '../../shared/geri_don.dart';
import '../../shared/yenile.dart';
import '../cari/cari.dart';
import '../islem/islem_deposu.dart';
import '../urun/urun.dart';
import '../urun/urun_deposu.dart';
import 'aktarim.dart';
import 'kurulum_deposu.dart';
import 'tablo_oku.dart';

/// Testlerde değiştirilebilen dosya seçici: (dosya adı, içerik)
final dosyaSeciciProvider = Provider<Future<(String, Uint8List)?> Function()>((_) => () async {
      final dosya = await openFile(acceptedTypeGroups: const [
        XTypeGroup(
          label: 'Excel veya CSV',
          extensions: ['xlsx', 'csv', 'txt'],
          // Android dosyaları uzantıyla değil türle süzer; CSV türü telefondan telefona değişir
          mimeTypes: [
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            'application/vnd.ms-excel',
            'text/*',
            'application/csv',
            'application/octet-stream',
          ],
          uniformTypeIdentifiers: ['org.openxmlformats.spreadsheetml.sheet', 'public.comma-separated-values-text', 'public.plain-text'],
        ),
      ]);
      return dosya == null ? null : (dosya.name, await dosya.readAsBytes());
    });

/// Tek istekte gönderilen kayıt sayısı (sunucunun süre sınırına takılmamak için)
const aktarimParcasi = 200;

/// Excel / CSV dosyasından ya da yapıştırılan tablodan toplu kayıt:
/// dosya seç -> sütunları ve hataları gör -> aktar
class AktarimEkrani extends ConsumerStatefulWidget {
  const AktarimEkrani({super.key, required this.tur});
  final AktarimTuru tur;

  @override
  ConsumerState<AktarimEkrani> createState() => _AktarimEkraniState();
}

class _AktarimEkraniState extends ConsumerState<AktarimEkrani> {
  List<List<String>>? _tablo;
  Esleme _esleme = (baslikSatiri: 0, sutunlar: {});

  /// Dosyada "Tür" sütunu yoksa tüm satırların türü
  CariTip _tip = CariTip.musteri;
  bool _calisiyor = false;
  double _ilerleme = 0;
  AktarimOzeti? _ozet;

  bool get _urun => widget.tur == AktarimTuru.urun;

  void _tabloAl(List<List<String>> tablo) {
    if (tablo.length < 2) return bildir(context, 'Dosyada başlık ve en az bir satır olmalı', hata: true);
    setState(() {
      _tablo = tablo;
      _esleme = basliklariTani(tablo, widget.tur);
    });
  }

  Future<void> _dosyaSec() async {
    try {
      final secilen = await ref.read(dosyaSeciciProvider)();
      if (secilen == null || !mounted) return;
      _tabloAl(dosyaOku(secilen.$1, secilen.$2));
    } on TabloHatasi catch (e) {
      if (mounted) bildir(context, e.mesaj, hata: true);
    } catch (_) {
      if (mounted) bildir(context, 'Dosya açılamadı', hata: true);
    }
  }

  Future<void> _yapistir() async {
    final metin = await showDialog<String>(context: context, builder: (_) => const _YapistirPenceresi());
    if (metin != null && metin.trim().isNotEmpty && mounted) _tabloAl(metinOku(metin));
  }

  Future<void> _sablon() async {
    final sablon = widget.tur.sablon;
    if (kIsWeb) {
      final dosya = XFile.fromData(
        xlsxYaz(sablon),
        name: 'terazi-${widget.tur.name}-sablon.xlsx',
        mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      );
      await dosya.saveTo('terazi-${widget.tur.name}-sablon.xlsx');
      return;
    }
    // Telefonda dosya kaydetme yerine başlıklar panoya alınır; tabloya yapıştırılır
    await Clipboard.setData(ClipboardData(text: sablon.map((s) => s.join('\t')).join('\n')));
    if (mounted) bildir(context, 'Şablon kopyalandı. Boş bir Excel / E-Tablolar dosyasına yapıştırın.');
  }

  AktarimSonucu _hazirla() {
    final tablo = _tablo!;
    final s = _urun ? urunleriHazirla(tablo, _esleme) : carileriHazirla(tablo, _esleme, varsayilanTip: _tip);
    // Şablondaki örnek satırlar silinmemişse aktarılmaz
    return AktarimSonucu(s.kayitlar.where((k) => !(k['ad']! as String).startsWith('ÖRNEK ')).toList(), s.hatalar);
  }

  Future<void> _aktar(AktarimSonucu s) async {
    setState(() {
      _calisiyor = true;
      _ilerleme = 0;
    });
    var ozet = const AktarimOzeti();
    final depo = ref.read(kurulumDeposuProvider);
    try {
      for (var i = 0; i < s.kayitlar.length; i += aktarimParcasi) {
        final parca = s.kayitlar.sublist(i, min(i + aktarimParcasi, s.kayitlar.length));
        ozet += await (_urun ? depo.urunAktar(parca) : depo.cariAktar(parca));
        if (mounted) setState(() => _ilerleme = (i + parca.length) / s.kayitlar.length);
      }
      if (mounted) setState(() => _ozet = ozet);
    } catch (e) {
      if (mounted) {
        bildir(context, '${hataMesaji(e)} Yeniden deneyin; aktarılanlar iki kez yazılmaz.', hata: true);
      }
    } finally {
      ref
        ..invalidate(kurulumDurumuProvider)
        ..invalidate(kategorilerProvider)
        ..invalidate(barkodHaritasiProvider);
      verileriYenile(ref);
      if (mounted) setState(() => _calisiyor = false);
    }
  }

  Future<void> _geriAl(AktarimOzeti o) async {
    final onay = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Aktarım geri alınsın mı?'),
        content: Text('Yeni eklenen ${o.idler.length} kayıt silinir. Bu arada işlem görenler ve önceden var olanlar kalır.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Geri al')),
        ],
      ),
    );
    if (onay != true || !mounted) return;
    setState(() => _calisiyor = true);
    try {
      final depo = ref.read(kurulumDeposuProvider);
      final (silinen, kalan) = await (_urun ? depo.aktarimGeriAl(urunler: o.idler) : depo.aktarimGeriAl(cariler: o.idler));
      verileriYenile(ref);
      if (!mounted) return;
      bildir(context, '$silinen kayıt silindi${kalan > 0 ? ', $kalan kayıt işlem gördüğü için kaldı' : ''}');
      setState(() {
        _ozet = null;
        _tablo = null;
      });
    } catch (e) {
      if (mounted) bildir(context, hataMesaji(e), hata: true);
    } finally {
      if (mounted) setState(() => _calisiyor = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_calisiyor,
      child: Scaffold(
        appBar: AppBar(title: Text(widget.tur.baslik)),
        body: _ozet != null ? _sonuc(_ozet!) : (_tablo == null ? _giris() : _onizleme()),
      ),
    );
  }

  Widget _giris() => ListView(padding: const EdgeInsets.all(16), children: [
        Text(
          _urun
              ? 'Ürün adı dışındaki sütunlar isteğe bağlıdır. Aynı ürünün farklı son kullanma tarihleri varsa her birini ayrı satıra yazın.'
              : 'Bakiye sütununa borcu artı yazın: müşterinin size, sizin tedarikçiye olan borcunuz.',
          style: TextStyle(color: Renk.soluk),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(onPressed: _dosyaSec, icon: const Icon(Icons.upload_file), label: const Text('Excel veya CSV dosyası seç')),
        const SizedBox(height: 12),
        OutlinedButton.icon(onPressed: _yapistir, icon: const Icon(Icons.content_paste), label: const Text('Excel\'den kopyalayıp yapıştır')),
        const SizedBox(height: 12),
        TextButton.icon(
          onPressed: _sablon,
          icon: const Icon(kIsWeb ? Icons.download : Icons.copy),
          label: const Text(kIsWeb ? 'Boş şablonu indir' : 'Boş şablonu kopyala'),
        ),
        const SizedBox(height: 16),
        Text(
          'Eski programınızın dışa aktardığı listeyi de seçebilirsiniz; sütun adları tanınır, tanınmayanı siz seçersiniz. '
          'Kaydetmeden önce sonucu görürsünüz.',
          style: TextStyle(color: Renk.soluk),
        ),
      ]);

  Widget _onizleme() {
    final tablo = _tablo!;
    final s = _hazirla();
    final basliklar = tablo[_esleme.baslikSatiri];
    final adVar = _esleme.sutunlar.containsKey(Alan.ad);
    return Column(children: [
      Expanded(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Text(
            '${s.kayitlar.length} ${_urun ? 'ürün' : 'kişi / firma'} aktarılacak',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          if (s.hatalar.isNotEmpty) ...[
            const SizedBox(height: 8),
            Card(
              color: Renk.kirmiziAcik,
              child: ExpansionTile(
                initiallyExpanded: s.hatalar.length <= 5,
                shape: const Border(),
                leading: Icon(Icons.error_outline, color: Renk.kirmizi),
                title: Text('${s.hatalar.length} satır aktarılmayacak'),
                subtitle: const Text('Dosyada düzeltip yeniden seçebilirsiniz'),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final h in s.hatalar.take(50)) Text('• $h'),
                  if (s.hatalar.length > 50) Text('… ve ${s.hatalar.length - 50} satır daha'),
                ],
              ),
            ),
          ],
          if (!_urun && !_esleme.sutunlar.containsKey(Alan.tip)) ...[
            const SizedBox(height: 12),
            const Text('Bu listedekiler kim?', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Wrap(spacing: 8, children: [
              for (final t in CariTip.values)
                ChoiceChip(label: Text(t.cogul), selected: _tip == t, onSelected: (_) => setState(() => _tip = t)),
            ]),
          ],
          const SizedBox(height: 16),
          const Text('Sütunlar', style: TextStyle(fontWeight: FontWeight.w600)),
          Text('Yanlış eşleşen varsa değiştirin.', style: TextStyle(color: Renk.soluk)),
          for (final alan in widget.tur.alanlar)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: DropdownButtonFormField<int?>(
                key: ValueKey(alan),
                isExpanded: true,
                initialValue: _esleme.sutunlar[alan],
                decoration: InputDecoration(labelText: alan == Alan.ad ? '${alan.etiket} (zorunlu)' : alan.etiket),
                items: [
                  const DropdownMenuItem(child: Text('Yok')),
                  for (final (i, b) in basliklar.indexed)
                    DropdownMenuItem(value: i, child: Text(b.isEmpty ? '${i + 1}. sütun' : b, overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => setState(() {
                  final yeni = {..._esleme.sutunlar}..remove(alan);
                  if (v != null) yeni[alan] = v;
                  _esleme = (baslikSatiri: _esleme.baslikSatiri, sutunlar: yeni);
                }),
              ),
            ),
          const SizedBox(height: 16),
          if (s.kayitlar.isNotEmpty) const Text('İlk kayıtlar', style: TextStyle(fontWeight: FontWeight.w600)),
          for (final k in s.kayitlar.take(5))
            ListTile(contentPadding: EdgeInsets.zero, title: Text(k['ad']! as String), subtitle: Text(_kayitOzeti(k))),
        ]),
      ),
      SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: _calisiyor
              ? Column(mainAxisSize: MainAxisSize.min, children: [
                  LinearProgressIndicator(value: _ilerleme),
                  const SizedBox(height: 8),
                  const Text('Aktarılıyor, ekranı kapatmayın…'),
                ])
              : Row(children: [
                  Expanded(child: OutlinedButton(onPressed: () => setState(() => _tablo = null), child: const Text('Başka dosya'))),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: !adVar || s.kayitlar.isEmpty ? null : () => _aktar(s),
                      child: const Text('Aktar'),
                    ),
                  ),
                ]),
        ),
      ),
    ]);
  }

  String _kayitOzeti(Map<String, Object?> k) {
    if (_urun) {
      final partiler = k['partiler']! as List;
      final toplam = partiler.fold<double>(0, (t, p) => t + ((p as Map)['miktar'] as num));
      return [
        if (k['satis_fiyati'] != null) 'satış ${para(k['satis_fiyati']! as num)}',
        if (k['alis_fiyati'] != null) 'alış ${para(k['alis_fiyati']! as num)}',
        'stok ${miktar(toplam)} ${Birim.values.byName(k['birim']! as String).kisa}',
        if (partiler.length > 1) '${partiler.length} parti',
        for (final p in partiler.take(1))
          if ((p as Map)['skt'] != null) 'SKT ${(p['skt'] as String).split('-').reversed.join('.')}',
      ].join(' · ');
    }
    final b = k['bakiye']! as double;
    return [
      CariTip.values.byName(k['tip']! as String).etiket,
      if (k['telefon'] != null) k['telefon'],
      if (b > 0) 'size borcu ${para(b)}' else if (b < 0) 'borcunuz ${para(-b)}',
    ].join(' · ');
  }

  Widget _sonuc(AktarimOzeti o) => ListView(padding: const EdgeInsets.all(16), children: [
        Icon(Icons.check_circle, color: Renk.ana, size: 56),
        const SizedBox(height: 12),
        Text('Aktarım tamamlandı', textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 16),
        Text('${o.yeni} yeni ${_urun ? 'ürün' : 'kayıt'} eklendi'),
        if (o.mevcut > 0) Text('${o.mevcut} kayıt zaten vardı, bilgileri değiştirilmedi'),
        Text('${o.acilis} kaydın ${_urun ? 'açılış stoğu' : 'açılış bakiyesi'} yazıldı'),
        if (o.atlanan.isNotEmpty) ...[
          const SizedBox(height: 12),
          Card(
            color: Renk.sariAcik,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                '${o.atlanan.length} kayıt hareket gördüğü için ${_urun ? 'stoğu' : 'bakiyesi'} değiştirilmedi'
                '${_urun ? '; farkı Sayım ekranından düzeltin' : ''}: ${o.atlanan.take(20).join(', ')}',
              ),
            ),
          ),
        ],
        const SizedBox(height: 24),
        FilledButton(onPressed: () => context.geriDon(yedek: '/kurulum'), child: const Text('Tamam')),
        if (o.idler.isNotEmpty)
          TextButton.icon(
            onPressed: _calisiyor ? null : () => _geriAl(o),
            icon: const Icon(Icons.undo),
            label: const Text('Aktarımı geri al'),
          ),
      ]);
}

class _YapistirPenceresi extends StatefulWidget {
  const _YapistirPenceresi();

  @override
  State<_YapistirPenceresi> createState() => _YapistirPenceresiState();
}

class _YapistirPenceresiState extends State<_YapistirPenceresi> {
  final _metin = TextEditingController();

  @override
  void dispose() {
    _metin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Tabloyu yapıştırın'),
        content: SizedBox(
          width: 480,
          child: TextField(
            controller: _metin,
            minLines: 5,
            maxLines: 8,
            decoration: const InputDecoration(
              hintText: 'Excel\'de başlıklarla birlikte hücreleri seçip kopyalayın, buraya yapıştırın',
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(context, _metin.text), child: const Text('Devam')),
        ],
      );
}
