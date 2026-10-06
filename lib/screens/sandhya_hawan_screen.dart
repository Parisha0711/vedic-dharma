import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';

class SandhyaHawanScreen extends StatelessWidget {
  const SandhyaHawanScreen({super.key});

  static const title = 'Sandhya and Hawan – Second Edition';
  static const assetPath = 'assets/pdfs/sandhya_and_hawan_second_edition.pdf';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text(title)),
      body: SfPdfViewer.asset(
        assetPath,
        canShowScrollHead: true,
        canShowScrollStatus: true,
        onDocumentLoadFailed: (details) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Unable to open PDF: ${details.description}'),
            ),
          );
        },
      ),
    );
  }
}
