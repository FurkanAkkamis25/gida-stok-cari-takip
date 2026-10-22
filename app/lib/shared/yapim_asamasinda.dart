import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Henüz geliştirilmemiş ekranlar için yer tutucu; iş planındaki haftayı gösterir.
class YapimAsamasinda extends StatelessWidget {
  const YapimAsamasinda({
    super.key,
    required this.baslik,
    required this.hafta,
    this.geriVar = true,
  });

  final String baslik;
  final int hafta;
  final bool geriVar;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(baslik), automaticallyImplyLeading: geriVar),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.construction, size: 48, color: Renk.soluk),
            const SizedBox(height: 12),
            Text('$baslik ekranı', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text('İş planına göre $hafta. haftada geliştirilecek',
                style: const TextStyle(color: Renk.soluk)),
          ],
        ),
      ),
    );
  }
}
