import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:vedic_dharma/screens/sandhya_hawan_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Sandhya and Hawan is bundled as a readable 161-page PDF', () async {
    final data = await rootBundle.load(SandhyaHawanScreen.assetPath);
    final document = PdfDocument(
      inputBytes: data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      ),
    );
    try {
      expect(document.pages.count, 161);
      final text = PdfTextExtractor(document).extractText();
      expect(text.toLowerCase(), contains('sandhya'));
      expect(text.toLowerCase(), contains('hawan'));
    } finally {
      document.dispose();
    }
  });
}
