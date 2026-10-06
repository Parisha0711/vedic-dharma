import 'dart:typed_data';
import 'dart:io';
import 'package:vedic_dharma/services/offline_download_service.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';
import 'package:vedic_dharma/models/pdf_resource.dart';

class PdfReaderScreen extends StatelessWidget {
  const PdfReaderScreen({super.key, required this.resource});

  final PdfResource resource;

  Future<Uint8List> loadPdfBytes() async {
    final String localPath = await OfflineDownloadService.getLocalPdfPath(
      resource.id,
    );

    final File localFile = File(localPath);

    if (await localFile.exists()) {
      return localFile.readAsBytes();
    }

    final Reference reference = FirebaseStorage.instance.refFromURL(
      resource.pdfUrl,
    );

    final Uint8List? bytes = await reference.getData(50 * 1024 * 1024);

    if (bytes == null) {
      throw Exception('Unable to load PDF file');
    }

    return bytes;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(resource.title)),
      body: FutureBuilder<Uint8List>(
        future: loadPdfBytes(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Unable to load PDF: ${snapshot.error}',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          final Uint8List bytes = snapshot.data!;

          return SfPdfViewer.memory(
            bytes,
            canShowScrollHead: true,
            canShowScrollStatus: true,
            onDocumentLoadFailed: (details) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('PDF failed: ${details.description}')),
              );
            },
          );
        },
      ),
    );
  }
}
