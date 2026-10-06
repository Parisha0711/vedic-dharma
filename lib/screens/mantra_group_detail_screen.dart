import 'package:flutter/material.dart';
import 'package:vedic_dharma/models/mantra.dart';
import 'package:vedic_dharma/models/mantra_group.dart';
import 'package:vedic_dharma/screens/mantra_detail_screen.dart';
import 'package:vedic_dharma/services/mantra_service.dart';
import 'package:vedic_dharma/theme/app_text_styles.dart';

// Displays one mantra group and all mantras linked to it.
class MantraGroupDetailScreen extends StatelessWidget {
  const MantraGroupDetailScreen({super.key, required this.group});

  final MantraGroup group;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(group.title)),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(group.title, style: AppTextStyles.sectionTitle),

              const SizedBox(height: 8),

              if (group.description.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(group.description),
              ],

              if (group.category.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('${group.category} • ${group.mantraIds.length} mantras'),
              ] else ...[
                const SizedBox(height: 8),
                Text('${group.mantraIds.length} mantras'),
              ],

              const SizedBox(height: 20),

              Expanded(
                child: group.mantraIds.isEmpty
                    ? const Center(
                        child: Text('No mantras added to this group yet.'),
                      )
                    : ListView.separated(
                        itemCount: group.mantraIds.length,
                        separatorBuilder: (context, index) =>
                            const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final String mantraId = group.mantraIds[index];

                          return FutureBuilder<Mantra?>(
                            future: MantraService.getMantraById(mantraId),
                            builder: (context, snapshot) {
                              if (snapshot.connectionState ==
                                  ConnectionState.waiting) {
                                return const Card(
                                  child: ListTile(
                                    title: Text('Loading mantra...'),
                                  ),
                                );
                              }

                              final Mantra? mantra = snapshot.data;

                              if (mantra == null) {
                                return Card(
                                  child: ListTile(
                                    leading: const Icon(Icons.error_outline),
                                    title: Text(mantraId),
                                    subtitle: const Text(
                                      'This mantra could not be loaded.',
                                    ),
                                  ),
                                );
                              }

                              return Card(
                                elevation: 0,
                                child: ListTile(
                                  leading: CircleAvatar(
                                    child: Text('${index + 1}'),
                                  ),
                                  title: Text(mantra.displayTitle),
                                  subtitle: Text(mantra.category),
                                  trailing: const Icon(
                                    Icons.chevron_right_rounded,
                                  ),
                                  onTap: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (context) =>
                                            MantraDetailScreen(mantra: mantra),
                                      ),
                                    );
                                  },
                                ),
                              );
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
