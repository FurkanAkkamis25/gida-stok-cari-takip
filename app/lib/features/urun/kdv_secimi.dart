import 'package:flutter/material.dart';

import '../../core/format.dart';

const _hazirOranlar = [0.0, 1.0, 10.0, 20.0];

/// Yaygın KDV oranları ve kullanıcının kendi yazdığı oran
class KdvSecimi extends StatelessWidget {
  const KdvSecimi({super.key, required this.oran, required this.onSecim});

  final double oran;

  /// null ise değiştirilemez
  final ValueChanged<double>? onSecim;

  @override
  Widget build(BuildContext context) {
    final ozel = !_hazirOranlar.contains(oran);
    return Wrap(spacing: 8, children: [
      for (final o in _hazirOranlar)
        ChoiceChip(
          label: Text('%${sayiYaz(o)}'),
          selected: oran == o,
          onSelected: onSecim == null ? null : (_) => onSecim!(o),
        ),
      ChoiceChip(
        avatar: const Icon(Icons.edit, size: 16),
        showCheckmark: false,
        label: Text(ozel ? '%${sayiYaz(oran)}' : 'Diğer'),
        selected: ozel,
        onSelected: onSecim == null
            ? null
            : (_) async {
                final o = await showDialog<double>(context: context, builder: (_) => _OranPenceresi(baslangic: ozel ? oran : null));
                if (o != null) onSecim!(o);
              },
      ),
    ]);
  }
}

class _OranPenceresi extends StatefulWidget {
  const _OranPenceresi({this.baslangic});
  final double? baslangic;

  @override
  State<_OranPenceresi> createState() => _OranPenceresiState();
}

class _OranPenceresiState extends State<_OranPenceresi> {
  late final _oran = TextEditingController(text: sayiYaz(widget.baslangic));
  String? _hata;

  @override
  void dispose() {
    _oran.dispose();
    super.dispose();
  }

  void _tamam() {
    final o = miktarOku(_oran.text.replaceAll('%', ''), tartili: true);
    if (o == null || o < 0 || o > 100) return setState(() => _hata = '0 ile 100 arasında bir oran yazın');
    // Veritabanı iki ondalık tutar
    Navigator.pop(context, double.parse(o.toStringAsFixed(2)));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('KDV oranı'),
        content: TextField(
          controller: _oran,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: 'Oran (%)', errorText: _hata),
          onSubmitted: (_) => _tamam(),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
          FilledButton(onPressed: _tamam, child: const Text('Tamam')),
        ],
      );
}
