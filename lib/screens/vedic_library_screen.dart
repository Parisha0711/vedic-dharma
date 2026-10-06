import 'package:flutter/material.dart';
import 'package:vedic_dharma/screens/sandhya_hawan_screen.dart';
import 'package:vedic_dharma/models/pdf_resource.dart';
import 'package:vedic_dharma/screens/pdf_resource_detail_screen.dart';
import 'package:vedic_dharma/screens/vedic_text_detail_screen.dart';
import 'package:vedic_dharma/services/pdf_resource_service.dart';
import 'package:vedic_dharma/theme/app_text_styles.dart';

class VedicLibraryScreen extends StatelessWidget {
  const VedicLibraryScreen({super.key});

  Widget buildLibraryCard({
    required BuildContext context,
    required IconData icon,
    required String title,
    required String subtitle,
    required String overview,
    required String contents,
  }) {
    return Card(
      elevation: 0,
      child: ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => VedicTextDetailScreen(
                title: title,
                subtitle: subtitle,
                overview: overview,
                contents: contents,
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Vedic Library')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const Text(
              'Explore the four Vedas and verified reading resources.',
            ),

            const SizedBox(height: 20),

            buildLibraryCard(
              context: context,
              icon: Icons.menu_book_rounded,
              title: 'Rigveda',
              subtitle: 'Vedic scripture overview',
              overview:
                  'The Rigveda is one of the oldest Vedic collections and contains hymns concerned with wisdom, nature, cosmic order and spiritual understanding.',
              contents:
                  'The text is organised into mandalas containing Vedic hymns and mantras. Related verified mantra records can be explored separately through the Mantra Library.',
            ),

            buildLibraryCard(
              context: context,
              icon: Icons.menu_book_rounded,
              title: 'Samaveda',
              subtitle: 'Vedic scripture overview',
              overview:
                  'The Samaveda is closely associated with melodic chanting and the recitation of Vedic verses.',
              contents:
                  'Its verses are arranged for recitation and chanting. Reference recordings available in Vedic Dharma can be accessed through the relevant mantra and audio learning features.',
            ),

            buildLibraryCard(
              context: context,
              icon: Icons.menu_book_rounded,
              title: 'Yajurveda',
              subtitle: 'Vedic scripture overview',
              overview:
                  'The Yajurveda contains material associated with yajna and the performance of Vedic ritual actions.',
              contents:
                  'It contains mantra and prose material associated with ceremonies, hawan and structured ritual practice.',
            ),

            buildLibraryCard(
              context: context,
              icon: Icons.menu_book_rounded,
              title: 'Atharvaveda',
              subtitle: 'Vedic scripture overview',
              overview:
                  'The Atharvaveda contains hymns, reflections, prayers and teachings connected with daily life and spiritual thought.',
              contents:
                  'Its material includes teachings and mantras concerning household life, wellbeing, protection and philosophical reflection.',
            ),

            const SizedBox(height: 28),

            Text('PDF Resources', style: AppTextStyles.sectionTitle),

            const SizedBox(height: 8),

            const Text('Books and documents available for reading in the app.'),

            const SizedBox(height: 12),

            Card(
              elevation: 0,
              child: ListTile(
                leading: const Icon(Icons.picture_as_pdf_rounded),
                title: const Text(SandhyaHawanScreen.title),
                subtitle: const Text(
                  'Pandit Yaswantlall Chooromonay\nRead in app • Available offline',
                ),
                isThreeLine: true,
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const SandhyaHawanScreen(),
                    ),
                  );
                },
              ),
            ),

            const SizedBox(height: 12),

            StreamBuilder<List<PdfResource>>(
              stream: PdfResourceService.watchPdfResources(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (snapshot.hasError) {
                  return const Text('Unable to load PDF resources');
                }

                final List<PdfResource> resources = snapshot.data ?? [];

                if (resources.isEmpty) {
                  return const Card(
                    elevation: 0,
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Text('No additional PDF resources uploaded yet.'),
                    ),
                  );
                }

                return ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: resources.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final PdfResource resource = resources[index];

                    return Card(
                      elevation: 0,
                      child: ListTile(
                        leading: const Icon(Icons.picture_as_pdf_rounded),
                        title: Text(resource.title),
                        subtitle: Text(
                          resource.category.trim().isEmpty
                              ? 'PDF Resource'
                              : resource.category,
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  PdfResourceDetailScreen(resource: resource),
                            ),
                          );
                        },
                      ),
                    );
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
