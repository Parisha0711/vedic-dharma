import 'package:flutter/material.dart';
import 'package:vedic_dharma/models/pdf_resource.dart';
import 'package:vedic_dharma/services/offline_download_service.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:vedic_dharma/screens/pdf_reader_screen.dart';
import 'package:vedic_dharma/services/bookmark_service.dart';

class PdfResourceDetailScreen extends StatelessWidget {
  const PdfResourceDetailScreen({super.key, required this.resource});

  final PdfResource resource;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(resource.title),
        actions: [
          StreamBuilder<bool>(
            stream: BookmarkService.isBookmarked(
              type: 'pdf_resource',
              resourceId: resource.id,
            ),
            builder: (context, snapshot) {
              final bool isSaved = snapshot.data ?? false;

              return IconButton(
                onPressed: () async {
                  if (isSaved) {
                    await BookmarkService.removeBookmark(
                      type: 'pdf_resource',
                      resourceId: resource.id,
                    );
                  } else {
                    await BookmarkService.savePdfResourceBookmark(resource);
                  }

                  if (!context.mounted) return;

                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        isSaved
                            ? 'Removed from bookmarks'
                            : 'Saved to bookmarks',
                      ),
                    ),
                  );
                },
                icon: Icon(
                  isSaved
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_border_rounded,
                ),
                tooltip: isSaved ? 'Remove bookmark' : 'Save bookmark',
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              resource.title,
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 12),

            Text(resource.description),

            const SizedBox(height: 20),

            Card(
              elevation: 0,
              child: ListTile(
                leading: const Icon(Icons.picture_as_pdf_rounded),
                title: Text(resource.fileName),
                subtitle: Text(resource.category),
              ),
            ),

            const SizedBox(height: 20),

            FilledButton.icon(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => PdfReaderScreen(resource: resource),
                  ),
                );
              },
              icon: const Icon(Icons.menu_book_rounded),
              label: const Text('Read in App'),
            ),

            const SizedBox(height: 12),

            FilledButton.icon(
              onPressed: () async {
                final Uri pdfUri = Uri.parse(resource.pdfUrl);

                final bool opened = await launchUrl(
                  pdfUri,
                  mode: LaunchMode.externalApplication,
                );

                if (!opened && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Unable to open PDF')),
                  );
                }
              },
              icon: const Icon(Icons.open_in_new_rounded),
              label: const Text('Open Original PDF'),
            ),

            const SizedBox(height: 12),

            if (resource.isDownloadable)
              StreamBuilder<bool>(
                stream: OfflineDownloadService.isDownloaded(
                  type: 'pdf_resource',
                  resourceId: resource.id,
                ),
                builder: (context, snapshot) {
                  final bool isDownloaded = snapshot.data ?? false;

                  return OutlinedButton.icon(
                    onPressed: () async {
                      final ScaffoldMessengerState messenger =
                          ScaffoldMessenger.of(context);

                      try {
                        if (isDownloaded) {
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text('Removing offline PDF...'),
                            ),
                          );

                          await OfflineDownloadService.removeDownload(
                            type: 'pdf_resource',
                            resourceId: resource.id,
                          );

                          messenger.hideCurrentSnackBar();
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text('Removed from offline downloads'),
                            ),
                          );
                        } else {
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Downloading PDF for offline use...',
                              ),
                            ),
                          );

                          await OfflineDownloadService.downloadPdfResource(
                            resource,
                          );

                          messenger.hideCurrentSnackBar();
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text('PDF saved for offline use'),
                            ),
                          );
                        }
                      } catch (error) {
                        messenger.hideCurrentSnackBar();
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text('Offline update failed: $error'),
                          ),
                        );
                      }
                    },
                    icon: Icon(
                      isDownloaded
                          ? Icons.download_done_rounded
                          : Icons.download_for_offline_outlined,
                    ),
                    label: Text(
                      isDownloaded ? 'Remove Offline' : 'Download Offline',
                    ),
                  );
                },
              ),

            const SizedBox(height: 20),

            Text('Source: ${resource.source}'),
          ],
        ),
      ),
    );
  }
}
