import 'package:flutter/material.dart';

import '../core/theme.dart';

/// İptal nedenini sorar; vazgeçilirse null döner. Neden yazılmadan iptal edilemez.
Future<String?> iptalNedeniSor(BuildContext context, {String baslik = 'İşlem iptal edilsin mi?', String? aciklama}) =>
    showDialog<String>(context: context, builder: (_) => _IptalPenceresi(baslik, aciklama));

class _IptalPenceresi extends StatefulWidget {
  const _IptalPenceresi(this.baslik, this.aciklama);
  final String baslik;
  final String? aciklama;

  @override
  State<_IptalPenceresi> createState() => _IptalPenceresiState();
}

class _IptalPenceresiState extends State<_IptalPenceresi> {
  final _neden = TextEditingController();
  String? _hata;

  @override
  void dispose() {
    _neden.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.baslik),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (widget.aciklama != null) ...[
          Text(widget.aciklama!, style: TextStyle(color: Renk.soluk)),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: _neden,
          autofocus: true,
          decoration: InputDecoration(labelText: 'İptal nedeni', hintText: 'Örn. yanlış müşteri seçildi', errorText: _hata),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: Renk.kirmizi),
          onPressed: () {
            if (_neden.text.trim().isEmpty) return setState(() => _hata = 'Neden yazın');
            Navigator.pop(context, _neden.text.trim());
          },
          child: const Text('İptal Et'),
        ),
      ],
    );
  }
}

/// İptal edilmiş kaydı yeniden geçerli yapmadan önce sorar
Future<bool> iptaliGeriAlSor(BuildContext context, String ozet) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('İptal geri alınsın mı?'),
        content: Text('$ozet\nKayıt yeniden geçerli olur; stok, bakiye ve kasa buna göre değişir.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('İptali geri al')),
        ],
      ),
    ) ??
    false;
