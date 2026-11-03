import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'irsaliye_ayristirici.dart';

const ocrDestekleniyor = true;

Future<List<OcrParcasi>> resimdenMetinOku(String dosyaYolu) async {
  final tanima = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final sonuc = await tanima.processImage(InputImage.fromFilePath(dosyaYolu));
    return [
      for (final blok in sonuc.blocks)
        for (final satir in blok.lines)
          OcrParcasi(satir.text, sol: satir.boundingBox.left, ust: satir.boundingBox.top, alt: satir.boundingBox.bottom),
    ];
  } finally {
    await tanima.close();
  }
}
